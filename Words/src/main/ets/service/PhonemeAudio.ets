import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { common } from '@kit.AbilityKit';
import { resourceManager } from '@kit.LocalizationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { phonemeAudioFile } from '../data/PhonemeData';
import { AUDIO_OWNER_PHONEME, markAudioBusy } from '../common/AudioState';
import { acquireAudioFocus } from '../common/AudioFocus';
import { reportError } from '../common/ErrorReporter';

const DOMAIN = 0x0100;
const TAG = 'MemorizePhonemeAudio';
// 创建播放器/取 fd 无回调时按超时释放；播放中途卡住按固定上限兜底，避免音频锁永久占用
const CREATE_TIMEOUT_MS = 3000;
const PLAY_TIMEOUT_MS = 15000;

// 一次播放请求持有的全部资源；released 保证释放幂等（完成/出错/被新请求抢占可能重复触发）
interface PlaySession {
  seq: number;
  player: media.AVPlayer;
  resMgr: resourceManager.ResourceManager;
  file: string;
  released: boolean;
  // 播放倍速：与设置里的朗读速度一致，词音与音标录音都跟随
  rate: number;
}

// 只播放 rawfile 里的音标录音；没有录音的音标保持不可播放
export class PhonemeAudio {
  private static instance: PhonemeAudio | null = null;

  static get(): PhonemeAudio {
    if (PhonemeAudio.instance === null) {
      PhonemeAudio.instance = new PhonemeAudio();
    }
    return PhonemeAudio.instance;
  }

  private session: PlaySession | null = null;
  // 播放序号：并发 play() 时只有最新的请求负责持有忙碌状态与最终解锁
  private seq: number = 0;
  private guard: number = -1;

  play(context: common.Context, symbol: string, rate: number = 1): void {
    const file = phonemeAudioFile(symbol);
    if (file.length === 0) {
      return;
    }
    this.playPath(context, file, rate);
  }

  // 播放 rawfile 下的任意音频文件：音标录音与随包词音共用同一套播放时序。
  // rate 是设置里的朗读速度，不传时按原速播
  playPath(context: common.Context, file: string, rate: number = 1): void {
    if (file.length === 0) {
      return;
    }
    this.seq += 1;
    const seq = this.seq;
    markAudioBusy(AUDIO_OWNER_PHONEME, true);
    this.armGuard(seq, CREATE_TIMEOUT_MS);
    this.playFile(context.resourceManager, file, rate, seq).catch((error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'raw audio failed %{public}s', `${error.code}`);
      this.abort(seq);
    });
  }

  // 录音前停掉正在播放的音标/词音，并释放音频锁
  stop(): void {
    this.seq += 1;
    this.clearGuard();
    const session = this.session;
    this.session = null;
    markAudioBusy(AUDIO_OWNER_PHONEME, false);
    this.releaseSession(session).catch((): void => {});
  }

  // 释放当前会话；忙碌状态由最新请求的结束路径统一解除
  private async stopCurrent(): Promise<void> {
    const session = this.session;
    this.session = null;
    await this.releaseSession(session);
  }

  private async playFile(resMgr: resourceManager.ResourceManager, file: string,
    rate: number, seq: number): Promise<void> {
    let player: media.AVPlayer | null = null;
    let raw: resourceManager.RawFileDescriptor | null = null;
    let session: PlaySession | null = null;
    try {
      await this.stopCurrent();
      if (seq !== this.seq) {
        // 等待释放期间已有更新的请求接手，本次直接放弃
        return;
      }
      await acquireAudioFocus();
      if (seq !== this.seq) {
        return;
      }
      player = await media.createAVPlayer();
      raw = await resMgr.getRawFd(file);
      if (seq !== this.seq) {
        await this.releaseDetached(player, raw, resMgr, file);
        return;
      }
      session = {
        seq: seq,
        player: player,
        resMgr: resMgr,
        file: file,
        released: false,
        rate: rate
      };
      this.session = session;
      this.bind(session);
      player.fdSrc = { fd: raw.fd, offset: raw.offset, length: raw.length };
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'phoneme audio init failed');
      reportError('media', 'phoneme-init', `${error}`);
      if (session !== null) {
        if (this.session === session) {
          this.session = null;
        }
        await this.releaseSession(session);
      } else {
        await this.releaseDetached(player, raw, resMgr, file);
      }
      this.abort(seq);
    }
  }

  private bind(session: PlaySession): void {
    const player = session.player;
    player.on('stateChange', (state: media.AVPlayerState) => {
      if (state === 'initialized') {
        player.prepare().catch((error: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'prepare failed %{public}d', error.code);
          this.finish(session);
        });
      } else if (state === 'prepared') {
        // 倍速只能在 prepared 之后设置；不支持变速的文件按原速继续播，不打断
        try {
          player.audioInterruptMode = audio.InterruptMode.SHARE_MODE;
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'set audioInterruptMode failed');
        }
        try {
          player.setPlaybackRate(session.rate);
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'setPlaybackRate failed');
        }
        player.play().then(() => {
          // 真正出声后换成播放上限，覆盖“开始播了但一直不结束”的场景
          // 被抢占的旧会话不能覆盖新请求的计时
          if (session.seq === this.seq) {
            this.armGuard(session.seq, PLAY_TIMEOUT_MS);
          }
        }).catch((error: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'play failed %{public}d', error.code);
          this.finish(session);
        });
      } else if (state === 'completed' || state === 'stopped' || state === 'paused') {
        // completed 为正常播完；stopped/paused 通常是来电或其他应用抢占，短音标直接收尾释放
        this.finish(session);
      }
    });
    player.on('error', (error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'player error %{public}d', error.code);
      reportError('media', 'phoneme-play', `${error.code} ${error.message}`);
      this.finish(session);
    });
  }

  // 会话自然结束或出错：清空引用、释放资源，并只由最新请求解除忙碌状态
  private finish(session: PlaySession): void {
    if (this.session === session) {
      this.session = null;
    }
    this.abort(session.seq);
    this.releaseSession(session);
  }

  private abort(seq: number): void {
    if (seq === this.seq) {
      this.clearGuard();
      markAudioBusy(AUDIO_OWNER_PHONEME, false);
    }
  }

  // 兜底计时：只对最新一次请求生效，被抢占的请求不改锁也不碰新请求的计时
  private armGuard(seq: number, ms: number): void {
    this.clearGuard();
    this.guard = setTimeout(() => {
      this.guard = -1;
      if (seq !== this.seq) {
        return;
      }
      hilog.warn(DOMAIN, TAG, 'phoneme audio timeout %{public}d', ms);
      reportError('media', 'phoneme-timeout', `playback timeout ${ms}ms`);
      const session = this.session;
      this.session = null;
      this.abort(seq);
      // 推进序号：让仍在创建中的迟到结果被后面的 seq 复检判为过期，不会在解锁后又突然出声
      this.seq += 1;
      this.releaseSession(session).catch((): void => {});
    }, ms);
  }

  private clearGuard(): void {
    if (this.guard !== -1) {
      clearTimeout(this.guard);
      this.guard = -1;
    }
  }

  // 幂等释放：会话已标记 released 时直接返回
  private async releaseSession(session: PlaySession | null): Promise<void> {
    if (session === null || session.released) {
      return;
    }
    session.released = true;
    await this.releasePlayer(session.player);
    await this.closeRawFd(session.resMgr, session.file);
  }

  // 释放创建过程中被抢占、尚未挂到会话上的资源
  private async releaseDetached(player: media.AVPlayer | null, raw: resourceManager.RawFileDescriptor | null,
    resMgr: resourceManager.ResourceManager, file: string): Promise<void> {
    if (player !== null) {
      await this.releasePlayer(player);
    }
    if (raw !== null) {
      await this.closeRawFd(resMgr, file);
    }
  }

  private async releasePlayer(player: media.AVPlayer): Promise<void> {
    try {
      if (player.state !== 'released') {
        await player.release();
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'release failed');
    }
  }

  // getRawFd 与 closeRawFd 成对调用，避免 fd 泄漏
  private async closeRawFd(resMgr: resourceManager.ResourceManager, file: string): Promise<void> {
    try {
      await resMgr.closeRawFd(file);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'closeRawFd failed');
    }
  }
}

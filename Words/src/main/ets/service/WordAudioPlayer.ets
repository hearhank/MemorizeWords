import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AUDIO_OWNER_VOICE, markAudioBusy } from '../common/AudioState';
import { acquireAudioFocus } from '../common/AudioFocus';
import { reportError } from '../common/ErrorReporter';

const DOMAIN = 0x0100;
const TAG = 'MemorizeWordAudio';
// 网络流首帧慢，给 30 秒；本地文件按 15 秒兜底，避免音频锁一直占着
const STREAM_TIMEOUT_MS = 30000;
const FILE_TIMEOUT_MS = 15000;

// 单词真人发音播放器：音源可能是在线流（试听）或已下载的本地文件。
// 与音标录音分开实现：音标走 resourceManager 的 rawfile fd，这里要处理普通文件与 http 流。
export class WordAudioPlayer {
  private static instance: WordAudioPlayer | null = null;

  static get(): WordAudioPlayer {
    if (WordAudioPlayer.instance === null) {
      WordAudioPlayer.instance = new WordAudioPlayer();
    }
    return WordAudioPlayer.instance;
  }

  private player: media.AVPlayer | null = null;
  private fd: number = -1;
  private seq: number = 0;
  private guard: number = -1;

  playUrl(url: string, rate: number = 1): void {
    if (url.length === 0) {
      return;
    }
    this.begin(url, '', rate, STREAM_TIMEOUT_MS);
  }

  playFile(path: string, rate: number = 1): void {
    if (path.length === 0) {
      return;
    }
    this.begin('', path, rate, FILE_TIMEOUT_MS);
  }

  stop(): void {
    this.seq += 1;
    this.clearGuard();
    markAudioBusy(AUDIO_OWNER_VOICE, false);
    const player = this.player;
    const fd = this.fd;
    this.player = null;
    this.fd = -1;
    this.release(player, fd).catch((): void => {});
  }

  private begin(url: string, path: string, rate: number, timeoutMs: number): void {
    this.seq += 1;
    const seq = this.seq;
    markAudioBusy(AUDIO_OWNER_VOICE, true);
    this.armGuard(seq, timeoutMs);
    this.run(seq, url, path, rate, timeoutMs).catch((error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'word audio failed %{public}s', `${error.code}`);
      reportError('media', 'word-audio', `${error.code}`);
      this.finish(seq);
    });
  }

  private async run(seq: number, url: string, path: string, rate: number,
    timeoutMs: number): Promise<void> {
    let created: media.AVPlayer | null = null;
    let fd = -1;
    try {
      await this.stopCurrent();
      if (seq !== this.seq) {
        return;
      }
      await acquireAudioFocus();
      if (seq !== this.seq) {
        return;
      }
      created = await media.createAVPlayer();
      if (seq !== this.seq) {
        await this.release(created, -1);
        return;
      }
      if (path.length > 0) {
        fd = fs.openSync(path, fs.OpenMode.READ_ONLY).fd;
        const size = fs.statSync(path).size;
        this.fd = fd;
        created.fdSrc = { fd: fd, offset: 0, length: size };
      } else {
        created.url = url;
      }
      this.player = created;
      this.bind(created, seq, timeoutMs, rate);
    } catch (error) {
      if (this.player !== null && this.player === created) {
        this.player = null;
      }
      await this.release(created, fd);
      this.finish(seq);
    }
  }

  private bind(player: media.AVPlayer, seq: number, timeoutMs: number, rate: number): void {
    player.on('stateChange', (state: media.AVPlayerState) => {
      if (state === 'initialized') {
        player.prepare().catch((error: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'prepare failed %{public}d', error.code);
          this.finish(seq);
        });
      } else if (state === 'prepared') {
        // 倍速只能在 prepared 之后设置；个别文件不支持变速时按原速继续播，不打断
        try {
          player.audioInterruptMode = audio.InterruptMode.SHARE_MODE;
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'set audioInterruptMode failed');
        }
        try {
          player.setPlaybackRate(rate);
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'setPlaybackRate failed');
        }
        player.play().then(() => {
          if (seq === this.seq) {
            // 真正出声后重新计时，覆盖「开始播了但一直不结束」
            this.armGuard(seq, timeoutMs);
          }
        }).catch((error: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'play failed %{public}d', error.code);
          this.finish(seq);
        });
      } else if (state === 'completed' || state === 'stopped' || state === 'paused') {
        this.finish(seq);
      }
    });
    player.on('error', (error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'player error %{public}d', error.code);
      reportError('media', 'word-audio-play', `${error.code} ${error.message}`);
      this.finish(seq);
    });
  }

  private async stopCurrent(): Promise<void> {
    const player = this.player;
    const fd = this.fd;
    this.player = null;
    this.fd = -1;
    await this.release(player, fd);
  }

  private finish(seq: number): void {
    this.clearGuard();
    if (seq !== this.seq) {
      return;
    }
    markAudioBusy(AUDIO_OWNER_VOICE, false);
    const player = this.player;
    const fd = this.fd;
    this.player = null;
    this.fd = -1;
    this.release(player, fd).catch((): void => {});
  }

  private armGuard(seq: number, ms: number): void {
    this.clearGuard();
    this.guard = setTimeout(() => {
      this.guard = -1;
      if (seq !== this.seq) {
        return;
      }
      hilog.warn(DOMAIN, TAG, 'word audio timeout %{public}d', ms);
      this.seq += 1;
      this.finish(seq);
    }, ms);
  }

  private clearGuard(): void {
    if (this.guard !== -1) {
      clearTimeout(this.guard);
      this.guard = -1;
    }
  }

  private async release(player: media.AVPlayer | null, fd: number): Promise<void> {
    if (player !== null) {
      try {
        if (player.state !== 'released') {
          await player.release();
        }
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'release failed');
      }
    }
    if (fd >= 0) {
      try {
        fs.closeSync(fd);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'close fd failed');
      }
    }
  }
}

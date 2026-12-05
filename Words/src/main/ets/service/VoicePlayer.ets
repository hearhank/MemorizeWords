import { media } from '@kit.MediaKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AUDIO_OWNER_VOICE, markAudioBusy } from '../common/AudioState';
import { reportError } from '../common/ErrorReporter';

const DOMAIN = 0x0100;
const TAG = 'MemorizeVoicePlayer';
const PLAY_LIMIT_MS = 12000;

// 播放录音卡里的临时 WAV：只服务于跟读回放，和 rawfile 播放器分开，避免 fd 语义混用
export class VoicePlayer {
  private static instance: VoicePlayer | null = null;

  static get(): VoicePlayer {
    if (VoicePlayer.instance === null) {
      VoicePlayer.instance = new VoicePlayer();
    }
    return VoicePlayer.instance;
  }

  private player: media.AVPlayer | null = null;
  private fd: number = -1;
  private timer: number = -1;
  private seq: number = 0;

  play(path: string): void {
    if (path.length === 0) {
      return;
    }
    this.stop();
    this.seq += 1;
    const seq = this.seq;
    markAudioBusy(AUDIO_OWNER_VOICE, true);
    this.arm(seq);
    media.createAVPlayer().then((player: media.AVPlayer) => {
      if (seq !== this.seq) {
        player.release();
        return;
      }
      this.player = player;
      this.bind(player, seq);
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const stat = fs.statSync(path);
      this.fd = file.fd;
      player.fdSrc = { fd: file.fd, offset: 0, length: stat.size };
    }).catch((error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'create failed %{public}d', error.code);
      reportError('media', 'voice-player-create', `${error.code}`);
      this.finish(seq);
    });
  }

  stop(): void {
    this.seq += 1;
    this.clearTimer();
    const player = this.player;
    const fd = this.fd;
    this.player = null;
    this.fd = -1;
    markAudioBusy(AUDIO_OWNER_VOICE, false);
    if (fd >= 0) {
      try {
        fs.closeSync(fd);
      } catch (error) {
      }
    }
    if (player !== null) {
      try {
        player.release();
      } catch (error) {
      }
    }
  }

  private bind(player: media.AVPlayer, seq: number): void {
    player.on('stateChange', (state: media.AVPlayerState) => {
      if (state === 'initialized') {
        player.prepare().catch((error: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'prepare failed %{public}d', error.code);
          this.finish(seq);
        });
      } else if (state === 'prepared') {
        player.play().catch((error: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'play failed %{public}d', error.code);
          this.finish(seq);
        });
      } else if (state === 'completed' || state === 'stopped' || state === 'paused') {
        this.finish(seq);
      }
    });
    player.on('error', (error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'player error %{public}d', error.code);
      this.finish(seq);
    });
  }

  private arm(seq: number): void {
    this.clearTimer();
    this.timer = setTimeout(() => {
      this.timer = -1;
      if (seq !== this.seq) {
        return;
      }
      this.finish(seq);
    }, PLAY_LIMIT_MS);
  }

  private clearTimer(): void {
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private finish(seq: number): void {
    if (seq !== this.seq) {
      return;
    }
    this.stop();
  }
}

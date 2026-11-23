import { media } from '@kit.MediaKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { phonemeAudioFile } from '../data/PhonemeData';
import { AUDIO_OWNER_PHONEME, markAudioBusy } from '../common/AudioState';

const DOMAIN = 0x0100;
const TAG = 'MemorizePhonemeAudio';

// 只播放 rawfile 里的音标录音；没有录音的音标保持不可播放
export class PhonemeAudio {
  private static instance: PhonemeAudio | null = null;

  static get(): PhonemeAudio {
    if (PhonemeAudio.instance === null) {
      PhonemeAudio.instance = new PhonemeAudio();
    }
    return PhonemeAudio.instance;
  }

  private player: media.AVPlayer | null = null;

  play(context: common.Context, symbol: string): void {
    const file = phonemeAudioFile(symbol);
    if (file.length === 0) {
      return;
    }
    this.playFile(context, file).catch((error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'phoneme audio failed %{public}s', `${error.code}`);
      markAudioBusy(AUDIO_OWNER_PHONEME, false);
    });
  }

  private async stopCurrent(): Promise<void> {
    const player = this.player;
    this.player = null;
    if (player === null) {
      return;
    }
    try {
      if (player.state !== 'released') {
        await player.release();
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'release failed');
    }
  }

  private async playFile(context: common.Context, file: string): Promise<void> {
    await this.stopCurrent();
    markAudioBusy(AUDIO_OWNER_PHONEME, true);
    const player = await media.createAVPlayer();
    this.player = player;
    const raw = await context.resourceManager.getRawFd(file);
    player.on('stateChange', (state: media.AVPlayerState, reason: media.StateChangeReason) => {
      if (state === 'initialized') {
        player.prepare().catch((error: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'prepare failed %{public}d', error.code);
        });
      } else if (state === 'prepared') {
        player.play().catch((error: BusinessError) => {
          hilog.warn(DOMAIN, TAG, 'play failed %{public}d', error.code);
        });
      } else if (state === 'completed') {
        this.releasePlayer(player);
      }
    });
    player.on('error', (error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'player error %{public}d', error.code);
      this.releasePlayer(player);
    });
    player.fdSrc = { fd: raw.fd, offset: raw.offset, length: raw.length };
  }

  private releasePlayer(player: media.AVPlayer): void {
    if (this.player === player) {
      this.player = null;
      markAudioBusy(AUDIO_OWNER_PHONEME, false);
    }
    try {
      if (player.state !== 'released') {
        player.release();
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'release failed');
    }
  }
}

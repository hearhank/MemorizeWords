// 全局播放状态：正在播放音频时，所有 Listen 按钮都应置灰并禁止重复点击
// 按音源分持有者计数，避免 TTS 与音标录音互相解锁
import { AudioLock } from './AudioLock';
import { acquireAudioFocus, releaseAudioFocus, resetAudioFocus } from './AudioFocus';

export const AUDIO_BUSY_KEY: string = 'audioBusy';
export const AUDIO_OWNER_TTS: string = 'tts';
export const AUDIO_OWNER_PHONEME: string = 'phoneme';
export const AUDIO_OWNER_VOICE: string = 'voice';
// 语音引擎不可用：界面据此给出提示，而不是让按钮“点了没反应”
export const AUDIO_TTS_UNAVAILABLE_KEY: string = 'ttsUnavailable';

const lock: AudioLock = new AudioLock();

export function markAudioBusy(owner: string, busy: boolean): void {
  const wasBusy = lock.isBusy();
  const nowBusy = lock.mark(owner, busy);
  AppStorage.setOrCreate<boolean>(AUDIO_BUSY_KEY, nowBusy);
  if (!wasBusy && nowBusy) {
    acquireAudioFocus().catch((): void => {});
  } else if (wasBusy && !nowBusy) {
    releaseAudioFocus();
  }
}

export function markTtsUnavailable(unavailable: boolean): void {
  AppStorage.setOrCreate<boolean>(AUDIO_TTS_UNAVAILABLE_KEY, unavailable);
}

// 播放器异常时强制解锁
export function resetAudioBusy(): void {
  AppStorage.setOrCreate<boolean>(AUDIO_BUSY_KEY, lock.reset());
  resetAudioFocus();
}

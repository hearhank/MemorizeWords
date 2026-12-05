// 全局播放状态：正在播放音频时，所有 Listen 按钮都应置灰并禁止重复点击
// 按音源分持有者计数，避免 TTS 与音标录音互相解锁
import { AudioLock } from './AudioLock';

export const AUDIO_BUSY_KEY: string = 'audioBusy';
export const AUDIO_OWNER_TTS: string = 'tts';
export const AUDIO_OWNER_PHONEME: string = 'phoneme';
export const AUDIO_OWNER_VOICE: string = 'voice';

const lock: AudioLock = new AudioLock();

export function markAudioBusy(owner: string, busy: boolean): void {
  AppStorage.setOrCreate<boolean>(AUDIO_BUSY_KEY, lock.mark(owner, busy));
}

// 播放器异常时强制解锁
export function resetAudioBusy(): void {
  AppStorage.setOrCreate<boolean>(AUDIO_BUSY_KEY, lock.reset());
}

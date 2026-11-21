// 全局播放状态：正在播放音频时，所有 Listen 按钮都应置灰并禁止重复点击
export const AUDIO_BUSY_KEY: string = 'audioBusy';

export function markAudioBusy(busy: boolean): void {
  AppStorage.setOrCreate<boolean>(AUDIO_BUSY_KEY, busy);
}

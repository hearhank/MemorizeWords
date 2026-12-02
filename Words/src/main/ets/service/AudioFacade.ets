import { common } from '@kit.AbilityKit';
import { TtsService } from './TtsService';
import { PhonemeAudio } from './PhonemeAudio';
import { TtsVoice } from '../logic/VoiceOrder';

// 视图层唯一的发声入口：视图不再直接 import TtsService / PhonemeAudio。
// 这里只做转发与空串守卫，不改变播放时序——音频锁与 watchdog 的时序在
// TtsService / PhonemeAudio 内部，挪到这里只会制造第二套时序。
// 是否可播（canPlayPhoneme、audioBusy）仍由调用方判断：那是 UI 状态，不是音频服务状态。
export class AudioFacade {
  static ensure(): void {
    TtsService.get().ensure();
  }

  static configure(rate: number, person: number, language: string): void {
    TtsService.get().configure(rate, person, language);
  }

  // 空白文本不发声：拼写题的题干在少数题型里可能是空串
  static speak(text: string): void {
    const trimmed = text.trim();
    if (trimmed.length === 0) {
      return;
    }
    TtsService.get().speak(text);
  }

  static playPhoneme(context: common.Context, symbol: string): void {
    PhonemeAudio.get().play(context, symbol);
  }

  static installEnglishVoice(): Promise<boolean> {
    return TtsService.get().installEnglishVoice();
  }

  static installVoice(person: number): Promise<boolean> {
    return TtsService.get().installVoice(person);
  }

  static englishVoices(): Promise<TtsVoice[]> {
    return TtsService.englishVoices();
  }

  // 设置页试听：先按当前滑杆值配一次音色，再读一句固定文本
  static previewVoice(rate: number, person: number, text: string): void {
    TtsService.get().configure(rate, person);
    TtsService.get().speak(text);
  }
}

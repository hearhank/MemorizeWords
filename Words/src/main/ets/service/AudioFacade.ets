import { common } from '@kit.AbilityKit';
import { TtsService } from './TtsService';
import { PhonemeAudio } from './PhonemeAudio';
import { VoicePlayer } from './VoicePlayer';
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
  // 返回 false 表示引擎不可用、本次根本没发出去
  static speak(text: string): boolean {
    const trimmed = text.trim();
    if (trimmed.length === 0) {
      return false;
    }
    return TtsService.get().speak(text);
  }

  // 用户主动点播放：跳过 30 秒冷却，立即重新创建一次引擎
  static speakUser(text: string): boolean {
    const trimmed = text.trim();
    if (trimmed.length === 0) {
      return false;
    }
    return TtsService.get().speak(text, true);
  }

  // 回前台/切页时重新武装引擎：一次失败不再意味着本进程永久静音
  static rearm(): void {
    TtsService.get().rearm();
  }

  static ttsUnavailable(): boolean {
    return TtsService.get().isUnavailable();
  }

  static playPhoneme(context: common.Context, symbol: string): void {
    PhonemeAudio.get().play(context, symbol);
  }

  // 随包词音（rawfile 路径由 data/WordAudioFiles 给）：与音标录音共用一套播放时序
  static playRawFile(context: common.Context, file: string): void {
    PhonemeAudio.get().playPath(context, file);
  }

  // 录音前统一静音：TTS、音标/词音、录音回放三者都停
  static stopAll(): void {
    TtsService.get().stopAll();
    PhonemeAudio.get().stop();
    VoicePlayer.get().stop();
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

  // 设备缺当前口音的语音包时，用实际语言与目标语言不一致来暴露
  static accentMismatch(): boolean {
    return TtsService.get().accentMismatch();
  }

  static currentLanguage(): string {
    return TtsService.get().currentLanguage();
  }

  static installVoiceFor(language: string): Promise<boolean> {
    return TtsService.get().installVoiceFor(language);
  }
}

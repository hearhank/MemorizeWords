import { common } from '@kit.AbilityKit';
import { TtsService } from './TtsService';
import { PhonemeAudio } from './PhonemeAudio';
import { VoicePlayer } from './VoicePlayer';
import { WordAudioPlayer } from './WordAudioPlayer';
import { downloadLocalAudio, existingAudioPath, hasLocalAudio, removeLocalAudio, youdaoAudioUrl } from './WordAudioCache';
import { wordAudioFile } from '../data/WordAudioFiles';
import { phonemeAudioFile } from '../data/PhonemeData';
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

  // 单词发声：已下载的真人录音 > 随包录音 > 系统 TTS
  // 系统 TTS 对个别词的读音不准（如 now → no），下载一次后就用录音代替
  // 录音按口音分开存，英式不会播到之前下载的美式录音
  static playWord(context: common.Context, word: string, accent: string, force: boolean = false): string {
    const trimmed = word.trim();
    if (trimmed.length === 0) {
      return 'none';
    }
    const local = existingAudioPath(context, trimmed, accent);
    if (local.length > 0) {
      WordAudioPlayer.get().playFile(local);
      return 'local';
    }
    const raw = wordAudioFile(context, trimmed, accent);
    if (raw.length > 0) {
      AudioFacade.playRawFile(context, raw);
      return 'raw';
    }
    if (force) {
      TtsService.get().speak(trimmed, true);
    } else {
      TtsService.get().speak(trimmed);
    }
    return 'tts';
  }

  // 在线查词里的「试听」：直接流式播有道发音，不落盘
  static previewWord(word: string, accent: string): void {
    WordAudioPlayer.get().playUrl(youdaoAudioUrl(word, accent));
  }

  // 下载真人发音到本机，之后这个单词优先用它
  static downloadWord(context: common.Context, word: string, accent: string): Promise<boolean> {
    return downloadLocalAudio(context, word, accent);
  }

  static hasWordRecording(context: common.Context, word: string, accent: string): boolean {
    return hasLocalAudio(context, word, accent);
  }

  // 只播放已下载到本机的真人发音；没有录音时不回退到 TTS
  static playSavedRecording(context: common.Context, word: string, accent: string): void {
    const trimmed = word.trim();
    if (trimmed.length === 0) {
      return;
    }
    const path = existingAudioPath(context, trimmed, accent);
    if (path.length === 0) {
      return;
    }
    WordAudioPlayer.get().playFile(path);
  }

  // 删除已保存的真人发音：给了 accent 只删该口音，不给则两个口音一起删
  static removeWordRecording(context: common.Context, word: string, accent?: string): void {
    removeLocalAudio(context, word, accent);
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

  // 这次发声是不是放音频文件（本机录音或随包录音）；false 表示会交给 TTS。
  // 与 playWord 的优先级保持同一口径，否则按钮描边会和实际音源对不上。
  static wordPlaysFromFile(context: common.Context, word: string, accent: string): boolean {
    const trimmed = word.trim();
    if (trimmed.length === 0) {
      return false;
    }
    if (hasLocalAudio(context, trimmed, accent)) {
      return true;
    }
    return wordAudioFile(context, trimmed, accent).length > 0;
  }

  // 音标录音是随包 aac，没有文件时由调用方退回 TTS
  static phonemePlaysFromFile(symbol: string): boolean {
    return phonemeAudioFile(symbol).length > 0;
  }

  // 随包词音（rawfile 路径由 data/WordAudioFiles 给）：与音标录音共用一套播放时序
  static playRawFile(context: common.Context, file: string): void {
    PhonemeAudio.get().playPath(context, file);
  }

  // 录音前统一静音：TTS、音标/词音、录音回放三者都停
  static stopAll(): void {
    TtsService.get().stopAll();
    PhonemeAudio.get().stop();
    WordAudioPlayer.get().stop();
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

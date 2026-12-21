import { common } from '@kit.AbilityKit';
import { TtsService } from './TtsService';
import { PhonemeAudio } from './PhonemeAudio';
import { VoicePlayer } from './VoicePlayer';
import { WordAudioPlayer } from './WordAudioPlayer';
import { downloadLocalAudio, existingAudioPath, hasLocalAudio, removeLocalAudio, youdaoAudioUrl } from './WordAudioCache';
import { wordAudioFile } from '../data/WordAudioFiles';
import { phonemeAudioFile } from '../data/PhonemeData';
import { TtsVoice } from '../logic/VoiceOrder';
import { isBasicOnly } from '../logic/RuntimeMode';
import { clampTtsRate } from '../model/Models';

// 视图层唯一的发声入口：视图不再直接 import TtsService / PhonemeAudio。
// 这里只做转发与空串守卫，不改变播放时序——音频锁与 watchdog 的时序在
// TtsService / PhonemeAudio 内部，挪到这里只会制造第二套时序。
// 是否可播（canPlayPhoneme、audioBusy）仍由调用方判断：那是 UI 状态，不是音频服务状态。
// 本次运行里每个对象（词 / 音标 + 口音）播了几次：
// 播放按钮据此区分「没听过」与「听过」，卡片进入时的自动播放也算，所以必须在发声入口记账。
const playCounts: Map<string, number> = new Map<string, number>();
// 每个播放键上一次实际用的音源（local / raw / tts）：播放按钮的实线/虚线环按它画，
// 不再只靠「预判」，否则随包录音读不到而退化成 TTS 时图标会和实际发声对不上
const playSources: Map<string, string> = new Map<string, string>();
// 播放计数变化通知：SpeakerButton 监听它重绘图标（普通 Map 改了不会触发刷新）
export const AUDIO_PLAY_REV: string = 'audioPlayRev';

function wordPlayKey(word: string, accent: string): string {
  return `w|${word.trim().toLowerCase()}|${accent}`;
}

function phonemePlayKey(symbol: string): string {
  return `p|${symbol}`;
}

// 单个英文字母（A–Z / a–z）：字母卡朗读的是字母名，不能用词典里的单词录音
function isSingleLetter(text: string): boolean {
  if (text.length !== 1) {
    return false;
  }
  const code = text.charCodeAt(0);
  return (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
}

function markPlayed(key: string): void {
  if (key.length === 0) {
    return;
  }
  playCounts.set(key, (playCounts.get(key) || 0) + 1);
  AppStorage.setOrCreate<number>(AUDIO_PLAY_REV, (AppStorage.get<number>(AUDIO_PLAY_REV) || 0) + 1);
}

export class AudioFacade {
  // 当前朗读倍速：configure 时缓存下来，供真人录音（AVPlayer）复用同一个设置
  private static rate: number = 1;

  static playKeyWord(word: string, accent: string): string {
    return wordPlayKey(word, accent);
  }

  static playKeyPhoneme(symbol: string): string {
    return phonemePlayKey(symbol);
  }

  static playCountOf(key: string): number {
    return key.length === 0 ? 0 : (playCounts.get(key) || 0);
  }

  // 这个播放键上一次真正用了哪种音源；没播过返回空串（调用方回退到预判）
  static playedSourceOf(key: string): string {
    return key.length === 0 ? '' : (playSources.get(key) || '');
  }

  static ensure(): void {
    TtsService.get().ensure();
  }

  static configure(rate: number, person: number, language: string): void {
    AudioFacade.rate = clampTtsRate(rate);
    TtsService.get().configure(rate, person, language);
  }

  // 当前播放倍速：与设置里的朗读速度完全一致（0.5–2.0），录音也按这个值连续变速
  static playbackRate(): number {
    return clampTtsRate(AudioFacade.rate);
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
    const key = wordPlayKey(trimmed, accent);
    // 单个字母一律走 TTS：词典里的「a」是冠词读音 /ə/，念字母名应为 /eɪ/，
    // 已下载的同名录音同样不能用，所以这里直接跳过两种录音
    if (isSingleLetter(trimmed)) {
      if (force) {
        TtsService.get().speak(trimmed, true);
      } else {
        TtsService.get().speak(trimmed);
      }
      playSources.set(key, 'tts');
      markPlayed(key);
      return 'tts';
    }
    const local = existingAudioPath(context, trimmed, accent);
    let used: string = 'tts';
    if (local.length > 0) {
      WordAudioPlayer.get().playFile(local, AudioFacade.playbackRate());
      used = 'local';
    } else {
      const raw = wordAudioFile(context, trimmed, accent);
      if (raw.length > 0) {
        AudioFacade.playRawFile(context, raw);
        used = 'raw';
      } else if (force) {
        TtsService.get().speak(trimmed, true);
      } else {
        TtsService.get().speak(trimmed);
      }
    }
    // 先登记音源再记账：markPlayed 会推进 playRev，按钮那时读到的就是这次实际用的音源
    playSources.set(key, used);
    markPlayed(key);
    return used;
  }

  // 在线查词里的「试听」：直接流式播有道发音，不落盘。仅本地模式下不发网络请求
  static previewWord(word: string, accent: string): void {
    if (isBasicOnly()) {
      return;
    }
    WordAudioPlayer.get().playUrl(youdaoAudioUrl(word, accent), AudioFacade.playbackRate());
  }

  // 下载真人发音到本机，之后这个单词优先用它。仅本地模式下不下载
  static downloadWord(context: common.Context, word: string, accent: string): Promise<boolean> {
    if (isBasicOnly()) {
      return Promise.resolve(false);
    }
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
    WordAudioPlayer.get().playFile(path, AudioFacade.playbackRate());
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
    markPlayed(phonemePlayKey(symbol));
    PhonemeAudio.get().play(context, symbol, AudioFacade.playbackRate());
  }

  // 这次发声用哪种音源：local 本机下载的录音 / raw 随包录音 / tts 系统朗读。
  // 与 playWord 的优先级保持同一口径，否则按钮上的音源标签会和实际发声对不上。
  static wordAudioSource(context: common.Context, word: string, accent: string): string {
    const trimmed = word.trim();
    if (trimmed.length === 0) {
      return '';
    }
    if (hasLocalAudio(context, trimmed, accent)) {
      return 'local';
    }
    return wordAudioFile(context, trimmed, accent).length > 0 ? 'raw' : 'tts';
  }

  // 音标录音是随包 aac，没有文件时由调用方退回 TTS
  static phonemePlaysFromFile(symbol: string): boolean {
    return phonemeAudioFile(symbol).length > 0;
  }

  // 随包词音（rawfile 路径由 data/WordAudioFiles 给）：与音标录音共用一套播放时序。
  // 词音与音标录音都按设置里的朗读速度播放
  static playRawFile(context: common.Context, file: string): void {
    PhonemeAudio.get().playPath(context, file, AudioFacade.playbackRate());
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

  // 该语言是否有已安装的语音包：缺英式音色时设置页提前给出提示
  static voiceInstalled(language: string): Promise<boolean> {
    return TtsService.voiceInstalled(language);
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

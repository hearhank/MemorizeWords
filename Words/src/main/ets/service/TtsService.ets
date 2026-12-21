import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { diagLog } from './Diagnostics';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { reportError } from '../common/ErrorReporter';
import { AUDIO_OWNER_TTS, markAudioBusy, markTtsUnavailable } from '../common/AudioState';
import { acquireAudioFocus } from '../common/AudioFocus';
import { DeadlineQueue } from '../common/DeadlineQueue';
import { clampTtsRate } from '../model/Models';
import { TtsVoice } from '../logic/VoiceOrder';

const DOMAIN = 0x0100;
const TAG = 'MemorizeTts';
// 朗读时长估算：按字符数 + 固定启动开销；余量用于吸收引擎起播延迟
const SPEECH_MS_PER_CHAR = 180;
const SPEECH_BASE_MS = 3000;
const WATCHDOG_MARGIN_MS = 4000;
// 列音色 + 创建引擎的总超时，超时按"引擎不可用"降级
const ENGINE_CREATE_TIMEOUT_MS = 8000;
// 语音包下载的总超时：下载卡住时按失败处理，避免排队请求的锁一直被占着
const VOICE_INSTALL_TIMEOUT_MS = 15000;
// 引擎判死后的重试冷却：失败可能是瞬时的（录音抢焦点、语音包后来才装上），
// 冷却结束再允许一次重建；完全不重试会让整场会话从此静音
const ENGINE_RETRY_COOLDOWN_MS = 30000;
// 同一个词在这么短时间内重复请求，视为「同一张卡被触发了两次」：
// 后一次会打断前一次，短词的尾音（如 now 的 /aʊ/）被截掉，听起来就像 no
const DUPLICATE_WINDOW_MS = 1500;

// 一次朗读请求：token 在 speak() 时创建，收到终态回调后释放
interface SpeechRequest {
  requestId: string;
  text: string;
}

function estimateSpeechMs(text: string): number {
  return text.length * SPEECH_MS_PER_CHAR + SPEECH_BASE_MS;
}

export class TtsService {
  private static instance: TtsService | null = null;

  static get(): TtsService {
    if (TtsService.instance === null) {
      TtsService.instance = new TtsService();
    }
    return TtsService.instance;
  }

  private engine: textToSpeech.TextToSpeechEngine | null = null;
  // 引擎代次：迟到的创建结果与旧引擎的请求都不允许影响当前引擎
  private engineGen: number = 0;
  private creating: boolean = false;
  private createAttempt: number = 0;
  private createTimer: number = -1;
  private unavailable: boolean = false;
  private unavailableReported: boolean = false;
  private unavailableAt: number = 0;
  // 最近一次建引擎失败的原因：只有彻底放弃时才写消息中心，
  // 口音回退这类「失败一次但随即接上」的情况不该让用户以为没声音
  private lastFailure: string = '';
  private autoTried: boolean = false;
  // 创建引擎/下载语音包期间暂停 watchdog：这段耗时由创建定时器与下载超时兜底
  private suspended: boolean = false;
  private sequence: number = 0;
  private pending: SpeechRequest[] = [];
  // 已持有 audioBusy、但还没收到 onComplete/onStop/onError 的请求
  private active: Set<string> = new Set<string>();
  // 已交给引擎的请求 → 所属引擎代次；超时时只有仍属当前引擎才停引擎
  private submitted: Map<string, number> = new Map<string, number>();
  private watch: DeadlineQueue = new DeadlineQueue(WATCHDOG_MARGIN_MS);
  private timer: number = -1;
  // 判死后到点自动重试，避免一次失败让整场会话从此静音
  private retryTimer: number = -1;
  // 上一次提交的文本与时间：用于滤掉同一张卡的重复触发
  private lastText: string = '';
  private lastAt: number = 0;
  private preferredPerson: number = 8;
  // requestedPerson 为 0 表示自动选择；activePerson 是当前引擎实际使用的音色
  private requestedPerson: number = 0;
  private activePerson: number = -1;
  // 口音跟随设置：音标是英式体系，发音也优先英式；设备没 en-GB 才回退 en-US
  private requestedLanguage: string = 'en-GB';
  // 回退重试时实际用于创建的语言；不覆盖 requestedLanguage，否则用户的英式选择会被永久抛掉
  private createLanguage: string = '';
  private activeLanguage: string = '';
  private rate: number = 1.0;

  isReady(): boolean {
    return this.engine !== null;
  }

  // 引擎不可用（创建失败或语音包缺失）：界面据此显示提示
  isUnavailable(): boolean {
    return this.unavailable;
  }

  // 引擎恢复可用：顺带允许下一次不可用重新上报
  private markAvailable(): void {
    this.unavailable = false;
    this.unavailableReported = false;
    markTtsUnavailable(false);
  }

  // 重新武装引擎：手动点播放、回前台、到点自动重试都走这里
  rearm(): void {
    this.clearRetry();
    if (this.creating) {
      return;
    }
    if (this.engine !== null && !this.unavailable) {
      return;
    }
    this.markAvailable();
    this.autoTried = false;
    this.createAttempt += 1;
    this.ensure();
  }

  private scheduleRetry(): void {
    if (this.retryTimer !== -1) {
      return;
    }
    this.retryTimer = setTimeout(() => {
      this.retryTimer = -1;
      this.rearm();
    }, ENGINE_RETRY_COOLDOWN_MS);
  }

  private clearRetry(): void {
    if (this.retryTimer !== -1) {
      clearTimeout(this.retryTimer);
      this.retryTimer = -1;
    }
  }

  private suspendWatchdog(): void {
    this.suspended = true;
    this.cancelWatchdog();
  }

  // 创建结束后恢复计时：从当前时刻重新起算，避免创建耗时把排队请求判成超时
  private resumeWatchdog(): void {
    this.suspended = false;
    const head = this.watch.firstId();
    if (head.length > 0) {
      this.watch.restartFrom(head, Date.now());
    }
    this.armWatchdog();
  }

  // 切换用户或修改设置后调用：语速立即生效，音色或口音变化时重建引擎
  configure(rate: number, person: number, language: string = 'en-GB'): void {
    this.rate = clampTtsRate(rate);
    const target = person > 0 ? person : 0;
    const lang = language.length > 0 ? language : 'en-GB';
    if (target === this.requestedPerson && lang === this.requestedLanguage) {
      if (this.engine === null && !this.creating) {
        this.markAvailable();
        this.ensure();
      }
      return;
    }
    this.requestedPerson = target;
    this.requestedLanguage = lang;
    // 用户重新选了口音：清掉之前的回退，重新试一次目标语言
    this.createLanguage = '';
    const engine = this.engine;
    this.engine = null;
    this.activePerson = -1;
    this.activeLanguage = '';
    this.creating = false;
    this.markAvailable();
    // 换音色会打断旧引擎的朗读，旧请求收不到回调，直接放弃并解锁
    this.pending = [];
    this.releaseAll();
    if (engine !== null) {
      // 换音色/口音时旧引擎不再复用：必须 shutdown 释放实例，只 stop 会一直占名额
      this.discardEngine(engine);
    }
    this.ensure();
  }

  // 当前引擎实际使用的音色语言；空串表示尚未创建
  currentLanguage(): string {
    return this.activeLanguage;
  }

  // 用户选的不是这个语言：设备上缺该口音的语音包，引擎拿别的英文音色顶替了
  accentMismatch(): boolean {
    if (this.activeLanguage.length === 0 || this.requestedLanguage.length === 0) {
      return false;
    }
    return !this.activeLanguage.toLowerCase().startsWith(this.requestedLanguage.toLowerCase());
  }

  // 创建设备时优先用的语言：回退期间用回退值，否则用用户选的
  private effectiveLanguage(): string {
    return this.createLanguage.length > 0 ? this.createLanguage : this.requestedLanguage;
  }

  // 目标语言是否已装可用语音包：设置页据此在切到英式时提前提示，
  // 不用等 createEngine 报 1002300002 才知道设备缺英式音色
  static voiceInstalled(language: string): Promise<boolean> {
    const target = language.toLowerCase();
    return textToSpeech.listVoices({
      requestId: `memorize-voices-${Date.now()}`,
      online: 1
    }).then((voices: textToSpeech.VoiceInfo[]): boolean => {
      for (const voice of voices) {
        const lang = typeof voice.language === 'string' ? voice.language.toLowerCase() : '';
        if (lang.startsWith(target) && voice.status === 'INSTALLED') {
          return true;
        }
      }
      return false;
    }).catch((): boolean => false);
  }

  // 供设置页展示可选音色；只要可用或可下载的英文音色，并按 person 去重
  static async englishVoices(): Promise<TtsVoice[]> {
    try {
      const voices = await textToSpeech.listVoices({
        requestId: `memorize-voices-${Date.now()}`,
        online: 1
      });
      const result: TtsVoice[] = [];
      for (const voice of voices) {
        if (!voice.language.toLowerCase().startsWith('en') || voice.status === 'EOM') {
          continue;
        }
        if (result.some((item: TtsVoice) => item.person === voice.person)) {
          continue;
        }
        // description 在声明里是必填 string，但老固件运行时不保证
        const description: string = typeof voice.description === 'string' ? voice.description : '';
        result.push({
          person: voice.person,
          gender: typeof voice.gender === 'string' ? voice.gender : '',
          description: description,
          installed: voice.status === 'INSTALLED'
        });
      }
      return result;
    } catch (error) {
      reportError('media', 'tts-voices', `listVoices failed: ${error}`);
      return [];
    }
  }

  ensure(): void {
    if (this.engine !== null || this.creating || this.unavailable) {
      return;
    }
    this.creating = true;
    this.suspendWatchdog();
    this.createAttempt += 1;
    const attempt = this.createAttempt;
    this.armCreateTimer(attempt);
    // 统一先列音色：只有拿到音色才知道口音对应的 language，
    // 否则创建时只能写死 en-US，选了英式也白选
    textToSpeech.listVoices({ requestId: 'memorize-voices', online: 1 })
      .then((voices: textToSpeech.VoiceInfo[]) => {
        if (attempt !== this.createAttempt) {
          return;
        }
        const chosen = this.pickVoice(voices);
        this.logVoiceInventory(voices);
        if (chosen !== null) {
          this.preferredPerson = chosen.person;
          this.createWithPerson(chosen.person, chosen.language, attempt);
        } else {
          this.createWithPerson(this.preferredPerson, this.effectiveLanguage(), attempt);
        }
      })
      .catch((error: BusinessError) => {
        if (attempt !== this.createAttempt) {
          return;
        }
        this.createWithPerson(this.preferredPerson, this.effectiveLanguage(), attempt);
      });
  }

  // 口音优先：目标语言已安装 → 目标语言可下载 → 任意英文已安装 → 任意英文
  // 设备上到底有哪些英文音色：缺口音时靠这条日志判断是「可以下载」还是「根本没有」
  private logVoiceInventory(voices: textToSpeech.VoiceInfo[]): void {
    for (const voice of voices) {
      const language = typeof voice.language === 'string' ? voice.language : '';
      if (!language.toLowerCase().startsWith('en')) {
        continue;
      }
      hilog.info(DOMAIN, TAG, 'voice person=%{public}d lang=%{public}s status=%{public}s',
        voice.person, language, voice.status);
    }
  }

  private pickVoice(voices: textToSpeech.VoiceInfo[]): textToSpeech.VoiceInfo | null {
    const lang = this.effectiveLanguage().toLowerCase();
    if (this.requestedPerson > 0) {
      for (const voice of voices) {
        if (voice.person === this.requestedPerson &&
          voice.language.toLowerCase().startsWith(lang)) {
          return voice;
        }
      }
    }
    for (const voice of voices) {
      if (voice.language.toLowerCase().startsWith(lang) && voice.status === 'INSTALLED') {
        return voice;
      }
    }
    for (const voice of voices) {
      if (voice.language.toLowerCase().startsWith(lang)) {
        return voice;
      }
    }
    for (const voice of voices) {
      if (voice.language.toLowerCase().startsWith('en') && voice.status === 'INSTALLED') {
        return voice;
      }
    }
    for (const voice of voices) {
      if (voice.language.toLowerCase().startsWith('en')) {
        return voice;
      }
    }
    return null;
  }

  private createWithPerson(person: number, language: string, attempt: number): void {
    const params: textToSpeech.CreateEngineParams = {
      language: language,
      person: person,
      // 1 = 离线模式。0 是「在线模式」，SDK 注明当前不支持，传 0 会让 createEngine 必定失败
      online: 1
    };
    const listener: textToSpeech.SpeakListener = {
      onStart: (requestId: string, response: textToSpeech.StartResponse): void => {
        // 真正开口时重新计时，避免把引擎创建耗时算进朗读超时
        this.watch.restartFrom(requestId, Date.now());
        this.armWatchdog();
      },
      onComplete: (requestId: string, response: textToSpeech.CompleteResponse): void => {
        this.release(requestId);
      },
      onStop: (requestId: string, response: textToSpeech.StopResponse): void => {
        this.release(requestId);
      },
      onError: (requestId: string, errorCode: number, errorMessage: string): void => {
        hilog.warn(DOMAIN, TAG, 'tts error %{public}d %{public}s', errorCode, errorMessage);
        reportError('media', 'tts-play', `${errorCode} ${errorMessage}`);
        this.release(requestId);
      }
    };
    textToSpeech.createEngine(params)
      .then((engine: textToSpeech.TextToSpeechEngine) => {
        if (attempt !== this.createAttempt) {
          // 迟到的结果：直接销毁，避免覆盖当前引擎
          this.shutdownEngine(engine);
          return;
        }
        this.cancelCreateTimer();
        this.engine = engine;
        this.engineGen += 1;
        this.activePerson = person;
        this.activeLanguage = language;
        this.creating = false;
        this.markAvailable();
        hilog.info(DOMAIN, TAG, 'engine ready lang=%{public}s requested=%{public}s person=%{public}d',
          language, this.requestedLanguage, person);
        try {
          engine.setListener(listener);
        } catch (error) {
          // 收不到终态回调就永远无法释放锁，按引擎不可用处理
          hilog.warn(DOMAIN, TAG, 'setListener failed');
          this.engine = null;
          this.shutdownEngine(engine);
          this.abandon();
          return;
        }
        // 引擎就绪后重新计时：创建耗时不计入朗读超时，排队请求也不会在创建期被丢弃
        this.resumeWatchdog();
        const queued = this.pending;
        this.pending = [];
        for (const item of queued) {
          this.speakNow(item.requestId, item.text);
        }
      })
      .catch((error: BusinessError) => {
        if (attempt !== this.createAttempt) {
          return;
        }
        this.cancelCreateTimer();
        this.creating = false;
        // 回退链上的中间失败：只留 hilog，不写诊断记录，避免看起来像故障。
        // 真正的「没声音」由 abandon() 统一写一条
        hilog.info(DOMAIN, TAG, 'createEngine failed %{public}d %{public}s', error.code, error.message);
        // 先记下原因，等回退全部试完仍然没成功时由 abandon() 统一上报：
        // 英式缺包 → 美式重试成功是正常路径，不该在消息中心留一条「音频播放失败」
        this.lastFailure = `${error.code} ${error.message}`;
        // 英式音色不可用：用美式顶替重试，但保留用户选择的 requestedLanguage，
        // 下次 configure 仍会重试英式；同时把实际语言暴露出去给设置页提示
        if (this.effectiveLanguage() !== 'en-US') {
          hilog.warn(DOMAIN, TAG, 'requested accent unavailable, falling back to en-US');
          this.createLanguage = 'en-US';
          this.requestedPerson = 0;
          this.preferredPerson = 8;
          this.ensure();
          return;
        }
        if (this.requestedPerson > 0) {
          // 指定的音色不可用时退回自动选择，避免从此没有声音
          hilog.warn(DOMAIN, TAG, 'selected voice unavailable, falling back to auto');
          this.requestedPerson = 0;
          this.preferredPerson = 8;
          this.ensure();
          return;
        }
        if (!this.autoTried) {
          this.autoTried = true;
          this.installEnglishVoice().then((ok: boolean) => {
            if (!ok) {
              this.abandon();
            }
          });
        } else {
          this.abandon();
        }
      });
  }

  // force 用于用户主动点击：跳过冷却与“不再重试”的封印，立刻重建一次
  speak(text: string, force: boolean = false): boolean {
    const value = text.trim();
    if (value.length === 0) {
      return false;
    }
    // 同一次切卡会被多处触发（组件重建 + onCardChanged），重复投递会把上一句截断
    if (!force && this.isDuplicate(value)) {
      return true;
    }
    // 引擎确认不可用时，自动播可以等，用户主动点必须真试一次
    if (this.unavailable) {
      if (force) {
        this.markAvailable();
        this.autoTried = false;
        if (this.engine === null && !this.creating) {
          this.ensure();
        }
      } else if (Date.now() - this.unavailableAt < ENGINE_RETRY_COOLDOWN_MS || this.creating) {
        // 只上报一次，避免每次点击都刷消息中心
        if (!this.unavailableReported) {
          this.unavailableReported = true;
          reportError('media', 'tts-unavailable', 'speech engine unavailable, playback skipped');
        }
        this.releaseAll();
        return false;
      } else {
        this.markAvailable();
      }
    }
    this.sequence += 1;
    const requestId = `m${this.sequence}`;
    this.lastText = value;
    this.lastAt = Date.now();
    hilog.info(DOMAIN, TAG, 'speak req=%{public}s len=%{public}d', requestId, value.length);
    this.hold(requestId, value);
    if (this.engine === null) {
      this.ensure();
      this.enqueue(requestId, value);
      return true;
    }
    this.speakNow(requestId, value);
    return true;
  }

  // 录音前需要立刻静音：清空待播队列并停掉当前朗读，但保留引擎供下一题自动播放。
  // 录音会抢音频焦点，朗读可能因此失败过；这里同时把「引擎不可用」的封条撕掉，
  // 否则一次瞬时失败会让整场会话从此没声音（ensure 在 unavailable 时直接返回）
  stopAll(): void {
    this.pending = [];
    const engine = this.engine;
    if (engine !== null) {
      this.stopEngine(engine);
    }
    this.submitted.clear();
    this.releaseAll();
    if (this.unavailable && !this.creating) {
      this.markAvailable();
    }
  }

  // 同一文本仍在播放/排队，且距上次提交很近：判定为重复触发
  private isDuplicate(value: string): boolean {
    if (value !== this.lastText) {
      return false;
    }
    if (Date.now() - this.lastAt > DUPLICATE_WINDOW_MS) {
      return false;
    }
    return this.active.size > 0 || this.pending.length > 0;
  }

  private speakNow(requestId: string, value: string): void {
    const engine = this.engine;
    if (engine === null) {
      // 出队瞬间引擎已失效：放回队列等待重建，锁继续由该请求持有
      this.enqueue(requestId, value);
      return;
    }
    const extra: Record<string, Object> = {
      'speed': this.rate
    };
    const params: textToSpeech.SpeakParams = {
      requestId: requestId,
      extraParams: extra
    };
    try {
      acquireAudioFocus().catch((): void => {});
      this.submitted.set(requestId, this.engineGen);
      engine.speak(value, params);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'speak failed, rebuilding the engine');
      this.submitted.delete(requestId);
      // 先停掉并释放旧引擎，避免它仍在播的句子残留锁、也避免实例名额被占着
      this.engine = null;
      this.discardEngine(engine);
      if (!this.unavailable) {
        this.ensure();
        this.enqueue(requestId, value);
      } else {
        this.release(requestId);
      }
    }
  }

  // 队列最多保留 4 句，超出直接放弃并释放该请求的锁
  private enqueue(requestId: string, value: string): void {
    if (this.unavailable || this.pending.length >= 4) {
      this.release(requestId);
      return;
    }
    this.pending.push({ requestId: requestId, text: value });
  }

  private hold(requestId: string, text: string): void {
    this.active.add(requestId);
    markAudioBusy(this.ownerOf(requestId), true);
    this.watch.add(requestId, estimateSpeechMs(text), Date.now());
    this.armWatchdog();
  }

  // 只释放本次请求；同一时刻还有别的请求在播时不会提前解锁
  private release(requestId: string): void {
    if (!this.active.delete(requestId)) {
      return;
    }
    this.submitted.delete(requestId);
    this.watch.remove(requestId, Date.now());
    this.removePending(requestId);
    markAudioBusy(this.ownerOf(requestId), false);
    this.armWatchdog();
  }

  private releaseAll(): void {
    const ids: string[] = [];
    this.active.forEach((requestId: string) => {
      ids.push(requestId);
    });
    this.active.clear();
    this.submitted.clear();
    this.watch.clear();
    this.cancelWatchdog();
    for (const requestId of ids) {
      markAudioBusy(this.ownerOf(requestId), false);
    }
  }

  // 引擎确认不可用：放弃排队请求并释放全部持锁，避免按钮永久置灰
  private abandon(): void {
    this.unavailable = true;
    this.unavailableAt = Date.now();
    this.suspended = false;
    this.pending = [];
    this.releaseAll();
    markTtsUnavailable(true);
    diagLog(TAG, `tts unavailable: ${this.lastFailure.length > 0 ? this.lastFailure : 'engine unavailable'}`);
    // 回退全部试完仍然没有引擎：这才是真正的「没声音」，写一条消息中心给用户看
    reportError('media', 'tts-engine', this.lastFailure.length > 0 ? this.lastFailure : 'engine unavailable');
    this.scheduleRetry();
  }

  private removePending(requestId: string): void {
    const next: SpeechRequest[] = [];
    for (const item of this.pending) {
      if (item.requestId !== requestId) {
        next.push(item);
      }
    }
    this.pending = next;
  }

  // 只盯队首：队首超时视为卡死，释放它自己；后面排队的请求按各自截止时间处理
  private armWatchdog(): void {
    this.cancelWatchdog();
    if (this.suspended) {
      // 创建/下载期间不计时，恢复时按当前时刻重新起算
      return;
    }
    if (this.watch.size() === 0) {
      return;
    }
    const delay = this.watch.firstDeadline() - Date.now();
    this.timer = setTimeout(() => {
      this.onWatchdog();
    }, delay > 0 ? delay : 0);
  }

  private cancelWatchdog(): void {
    if (this.timer !== -1) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private onWatchdog(): void {
    this.timer = -1;
    const head = this.watch.firstId();
    if (head.length === 0) {
      return;
    }
    if (Date.now() < this.watch.firstDeadline()) {
      this.armWatchdog();
      return;
    }
    hilog.warn(DOMAIN, TAG, 'tts watchdog release %{public}s', head);
    const gen = this.submitted.get(head);
    const engine = this.engine;
    if (gen !== undefined && gen === this.engineGen && engine !== null) {
      // 该请求确实卡在当前引擎上：停掉并丢弃旧引擎，下次朗读重新创建；其后请求各自等到自己的截止时间
      this.discardEngine(engine);
      this.engine = null;
      this.submitted.clear();
    }
    this.release(head);
  }

  private armCreateTimer(attempt: number): void {
    this.cancelCreateTimer();
    this.createTimer = setTimeout(() => {
      this.createTimer = -1;
      if (attempt !== this.createAttempt || this.engine !== null) {
        return;
      }
      hilog.warn(DOMAIN, TAG, 'create engine timeout');
      this.creating = false;
      this.lastFailure = `create timeout ${ENGINE_CREATE_TIMEOUT_MS}ms`;
      // 超时同样按口音回退，但不动 requestedLanguage
      if (this.effectiveLanguage() !== 'en-US') {
        this.createLanguage = 'en-US';
        this.requestedPerson = 0;
        this.preferredPerson = 8;
        this.ensure();
        return;
      }
      if (this.requestedPerson > 0) {
        // 指定音色创建超时：退回自动选择再试一次
        this.requestedPerson = 0;
        this.preferredPerson = 8;
        this.ensure();
        return;
      }
      this.abandon();
    }, ENGINE_CREATE_TIMEOUT_MS);
  }

  private cancelCreateTimer(): void {
    if (this.createTimer !== -1) {
      clearTimeout(this.createTimer);
      this.createTimer = -1;
    }
  }

  private stopEngine(engine: textToSpeech.TextToSpeechEngine): void {
    try {
      engine.stop();
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'stop failed');
    }
  }

  private shutdownEngine(engine: textToSpeech.TextToSpeechEngine): void {
    try {
      engine.shutdown();
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'shutdown failed');
    }
  }

  // 丢弃引擎：stop 只停止朗读，实例仍然占着平台名额（全设备最多 3 个），
  // 攒满后 createEngine 会直接失败，所以不再复用的引擎必须 shutdown
  private discardEngine(engine: textToSpeech.TextToSpeechEngine): void {
    this.stopEngine(engine);
    this.shutdownEngine(engine);
  }

  private ownerOf(requestId: string): string {
    return `${AUDIO_OWNER_TTS}:${requestId}`;
  }

  // person 为 0 时自动选：优先已安装，其次第一个英文音色
  async installVoice(person: number): Promise<boolean> {
    try {
      const voices = await textToSpeech.listVoices({ requestId: 'memorize-voice-list', online: 1 });
      let target: textToSpeech.VoiceInfo | null = null;
      if (person > 0) {
        for (const voice of voices) {
          if (voice.person === person && voice.language.toLowerCase().startsWith('en')) {
            target = voice;
            break;
          }
        }
      }
      if (target === null) {
        for (const voice of voices) {
          if (voice.language.toLowerCase().startsWith('en') && voice.status === 'INSTALLED') {
            target = voice;
            break;
          }
        }
      }
      if (target === null) {
        for (const voice of voices) {
          if (voice.language.toLowerCase().startsWith('en')) {
            target = voice;
            break;
          }
        }
      }
      if (target === null) {
        return false;
      }
      this.preferredPerson = target.person;
      return this.installPicked(target);
    } catch (error) {
      return false;
    }
  }

  // 按口音下载语音包：设置页在 accentMismatch() 为真时用它把缺的那套装上
  async installVoiceFor(language: string): Promise<boolean> {
    try {
      const voices = await textToSpeech.listVoices({ requestId: 'memorize-voice-accent', online: 1 });
      const lang = language.toLowerCase();
      let target: textToSpeech.VoiceInfo | null = null;
      for (const voice of voices) {
        if (voice.language.toLowerCase().startsWith(lang) && voice.status === 'INSTALLED') {
          target = voice;
          break;
        }
      }
      if (target === null) {
        for (const voice of voices) {
          if (voice.language.toLowerCase().startsWith(lang)) {
            target = voice;
            break;
          }
        }
      }
      if (target === null) {
        hilog.warn(DOMAIN, TAG, 'no voice for %{public}s', language);
        return false;
      }
      this.preferredPerson = target.person;
      return this.installPicked(target);
    } catch (error) {
      return false;
    }
  }

  // 已安装则直接重建引擎，否则下载后再重建
  private async installPicked(target: textToSpeech.VoiceInfo): Promise<boolean> {
    if (target.status === 'INSTALLED') {
      this.markAvailable();
      this.ensure();
      return true;
    }
    const voice = target;
    const installed = await new Promise<boolean>((resolve: (value: boolean) => void) => {
      let timer: number = -1;
      let settled: boolean = false;
      const done = (ok: boolean): void => {
        if (settled) {
          return;
        }
        settled = true;
        if (timer !== -1) {
          clearTimeout(timer);
          timer = -1;
        }
        resolve(ok);
      };
      // 下载卡住时按失败处理，否则排队请求的锁会一直占着
      timer = setTimeout(() => {
        hilog.warn(DOMAIN, TAG, 'voice download timeout');
        done(false);
      }, VOICE_INSTALL_TIMEOUT_MS);
      textToSpeech.downloadVoice({
        requestId: 'memorize-voice-download',
        language: voice.language,
        person: voice.person,
        style: voice.style
      }, (err: BusinessError, data: textToSpeech.DownloadResponse) => {
        if (err) {
          done(false);
          return;
        }
        data.on('complete', () => {
          done(true);
        });
        data.on('error', () => {
          done(false);
        });
      });
    });
    if (installed) {
      this.markAvailable();
      this.ensure();
    }
    return installed;
  }

  // 保留旧入口：自动挑一个英文音色
  async installEnglishVoice(): Promise<boolean> {
    return this.installVoice(0);
  }
}

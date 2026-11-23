import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AUDIO_OWNER_TTS, markAudioBusy } from '../common/AudioState';
import { clampTtsRate } from '../model/Models';

const DOMAIN = 0x0100;
const TAG = 'MemorizeTts';

export interface TtsVoice {
  person: number;
  label: string;
}

// 一次朗读请求：token 在 speak() 时创建，收到终态回调后释放
interface SpeechRequest {
  requestId: string;
  text: string;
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
  private creating: boolean = false;
  private unavailable: boolean = false;
  private autoTried: boolean = false;
  private sequence: number = 0;
  private pending: SpeechRequest[] = [];
  // 已持有 audioBusy、但还没收到 onComplete/onStop/onError 的请求
  private active: Set<string> = new Set<string>();
  private preferredPerson: number = 8;
  // requestedPerson 为 0 表示自动选择；activePerson 是当前引擎实际使用的音色
  private requestedPerson: number = 0;
  private activePerson: number = -1;
  private rate: number = 1.0;

  isReady(): boolean {
    return this.engine !== null;
  }

  // 切换孩子或修改设置后调用：语速立即生效，音色变化时重建引擎
  configure(rate: number, person: number): void {
    this.rate = clampTtsRate(rate);
    const target = person > 0 ? person : 0;
    if (target === this.requestedPerson) {
      if (this.engine === null && !this.creating) {
        this.unavailable = false;
        this.ensure();
      }
      return;
    }
    this.requestedPerson = target;
    const engine = this.engine;
    this.engine = null;
    this.activePerson = -1;
    this.creating = false;
    this.unavailable = false;
    if (engine !== null) {
      try {
        engine.stop();
      } catch (error) {
      }
    }
    this.ensure();
  }

  // 供设置页展示可选音色；只保留可用的英文音色，并按 person 去重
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
        const label = voice.gender.length > 0 ? `${voice.gender} #${voice.person}` : `Voice #${voice.person}`;
        result.push({ person: voice.person, label: label });
      }
      return result;
    } catch (error) {
      return [];
    }
  }

  ensure(): void {
    if (this.engine !== null || this.creating || this.unavailable) {
      return;
    }
    this.creating = true;
    if (this.requestedPerson > 0) {
      this.createWithPerson(this.requestedPerson);
      return;
    }
    textToSpeech.listVoices({ requestId: 'memorize-voices', online: 1 })
      .then((voices: textToSpeech.VoiceInfo[]) => {
        let chosen: textToSpeech.VoiceInfo | null = null;
        for (const voice of voices) {
          if (voice.language.toLowerCase().startsWith('en') && voice.status === 'INSTALLED') {
            chosen = voice;
            break;
          }
        }
        if (chosen === null) {
          for (const voice of voices) {
            if (voice.language.toLowerCase().startsWith('en')) {
              chosen = voice;
              break;
            }
          }
        }
        if (chosen !== null) {
          this.preferredPerson = chosen.person;
        }
        this.createWithPerson(this.preferredPerson);
      })
      .catch((error: BusinessError) => {
        this.createWithPerson(this.preferredPerson);
      });
  }

  private createWithPerson(person: number): void {
    const params: textToSpeech.CreateEngineParams = {
      language: 'en-US',
      person: person,
      online: 1
    };
    const listener: textToSpeech.SpeakListener = {
      onStart: (requestId: string, response: textToSpeech.StartResponse): void => {
        // speak() 已持锁，这里保证引擎换用其他 requestId 时也能追踪到
        this.hold(requestId);
      },
      onComplete: (requestId: string, response: textToSpeech.CompleteResponse): void => {
        this.release(requestId);
      },
      onStop: (requestId: string, response: textToSpeech.StopResponse): void => {
        this.release(requestId);
      },
      onError: (requestId: string, errorCode: number, errorMessage: string): void => {
        hilog.warn(DOMAIN, TAG, 'tts error %{public}d %{public}s', errorCode, errorMessage);
        this.release(requestId);
      }
    };
    textToSpeech.createEngine(params)
      .then((engine: textToSpeech.TextToSpeechEngine) => {
        this.engine = engine;
        this.activePerson = person;
        this.creating = false;
        this.unavailable = false;
        try {
          engine.setListener(listener);
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'setListener failed');
        }
        const queued = this.pending;
        this.pending = [];
        for (const item of queued) {
          this.speakNow(item.requestId, item.text);
        }
      })
      .catch((error: BusinessError) => {
        this.creating = false;
        hilog.warn(DOMAIN, TAG, 'createEngine failed %{public}d %{public}s', error.code, error.message);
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

  speak(text: string): void {
    const value = text.trim();
    if (value.length === 0) {
      return;
    }
    // 引擎确认不可用时直接放弃，避免界面一直停留在“播放中”
    if (this.unavailable) {
      this.releaseAll();
      return;
    }
    this.sequence += 1;
    const requestId = `m${this.sequence}`;
    this.hold(requestId);
    if (this.engine === null) {
      this.ensure();
      this.enqueue(requestId, value);
      return;
    }
    this.speakNow(requestId, value);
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
      engine.speak(value, params);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'speak failed, rebuilding the engine');
      this.engine = null;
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

  private hold(requestId: string): void {
    this.active.add(requestId);
    markAudioBusy(this.ownerOf(requestId), true);
  }

  // 只释放本次请求；同一时刻还有别的请求在播时不会提前解锁
  private release(requestId: string): void {
    if (!this.active.delete(requestId)) {
      return;
    }
    markAudioBusy(this.ownerOf(requestId), false);
  }

  private releaseAll(): void {
    const ids: string[] = [];
    this.active.forEach((requestId: string) => {
      ids.push(requestId);
    });
    this.active.clear();
    for (const requestId of ids) {
      markAudioBusy(this.ownerOf(requestId), false);
    }
  }

  // 引擎确认不可用：放弃排队请求并释放全部持锁，避免按钮永久置灰
  private abandon(): void {
    this.unavailable = true;
    this.pending = [];
    this.releaseAll();
  }

  private ownerOf(requestId: string): string {
    return `${AUDIO_OWNER_TTS}:${requestId}`;
  }

  async installEnglishVoice(): Promise<boolean> {
    try {
      const voices = await textToSpeech.listVoices({ requestId: 'memorize-voice-list', online: 1 });
      let target: textToSpeech.VoiceInfo | null = null;
      for (const voice of voices) {
        if (voice.language.toLowerCase().startsWith('en') && voice.status === 'INSTALLED') {
          target = voice;
          break;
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
      if (target.status === 'INSTALLED') {
        this.unavailable = false;
        this.ensure();
        return true;
      }
      const voice = target;
      const installed = await new Promise<boolean>((resolve: (value: boolean) => void) => {
        textToSpeech.downloadVoice({
          requestId: 'memorize-voice-download',
          language: voice.language,
          person: voice.person,
          style: voice.style
        }, (err: BusinessError, data: textToSpeech.DownloadResponse) => {
          if (err) {
            resolve(false);
            return;
          }
          data.on('complete', (voiceInfo: textToSpeech.VoiceInfo) => {
            resolve(true);
          });
          data.on('error', (downloadError: BusinessError) => {
            resolve(false);
          });
        });
      });
      if (installed) {
        this.unavailable = false;
        this.ensure();
      }
      return installed;
    } catch (error) {
      return false;
    }
  }
}

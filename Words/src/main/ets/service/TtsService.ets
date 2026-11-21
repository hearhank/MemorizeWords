import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { markAudioBusy } from '../common/AudioState';

const DOMAIN = 0x0100;
const TAG = 'MemorizeTts';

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
  private pending: string[] = [];
  private preferredPerson: number = 8;

  isReady(): boolean {
    return this.engine !== null;
  }

  ensure(): void {
    if (this.engine !== null || this.creating || this.unavailable) {
      return;
    }
    this.creating = true;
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
        markAudioBusy(true);
      },
      onComplete: (requestId: string, response: textToSpeech.CompleteResponse): void => {
        markAudioBusy(false);
      },
      onStop: (requestId: string, response: textToSpeech.StopResponse): void => {
        markAudioBusy(false);
      },
      onError: (requestId: string, errorCode: number, errorMessage: string): void => {
        hilog.warn(DOMAIN, TAG, 'tts error %{public}d %{public}s', errorCode, errorMessage);
        markAudioBusy(false);
      }
    };
    textToSpeech.createEngine(params)
      .then((engine: textToSpeech.TextToSpeechEngine) => {
        this.engine = engine;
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
          this.speakNow(item);
        }
      })
      .catch((error: BusinessError) => {
        this.creating = false;
        hilog.warn(DOMAIN, TAG, 'createEngine failed %{public}d %{public}s', error.code, error.message);
        if (!this.autoTried) {
          this.autoTried = true;
          this.installEnglishVoice().then((ok: boolean) => {
            if (!ok) {
              this.unavailable = true;
              markAudioBusy(false);
            }
          });
        } else {
          this.unavailable = true;
          markAudioBusy(false);
        }
      });
  }

  speak(text: string): void {
    const value = text.trim();
    if (value.length === 0) {
      return;
    }
    markAudioBusy(true);
    if (this.engine === null) {
      this.ensure();
      if (this.pending.length < 4) {
        this.pending.push(value);
      }
      return;
    }
    this.speakNow(value);
  }

  private speakNow(value: string): void {
    const engine = this.engine;
    if (engine === null) {
      return;
    }
    this.sequence += 1;
    const params: textToSpeech.SpeakParams = { requestId: `m${this.sequence}` };
    try {
      engine.speak(value, params);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'speak failed, rebuilding the engine');
      this.engine = null;
      if (!this.unavailable) {
        this.ensure();
        if (this.pending.length < 4) {
          this.pending.push(value);
        }
      } else {
        markAudioBusy(false);
      }
    }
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

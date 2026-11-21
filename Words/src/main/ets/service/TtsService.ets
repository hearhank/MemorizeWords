import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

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
  private sequence: number = 0;
  private pending: string[] = [];

  isReady(): boolean {
    return this.engine !== null;
  }

  ensure(): void {
    if (this.engine !== null || this.creating || this.unavailable) {
      return;
    }
    this.creating = true;
    const params: textToSpeech.CreateEngineParams = {
      language: 'en-US',
      person: 8,
      online: 1
    };
    const listener: textToSpeech.SpeakListener = {
      onStart: (requestId: string, response: textToSpeech.StartResponse): void => {
      },
      onComplete: (requestId: string, response: textToSpeech.CompleteResponse): void => {
      },
      onStop: (requestId: string, response: textToSpeech.StopResponse): void => {
      },
      onError: (requestId: string, errorCode: number, errorMessage: string): void => {
        hilog.warn(DOMAIN, TAG, 'tts error %{public}d %{public}s', errorCode, errorMessage);
      }
    };
    textToSpeech.createEngine(params)
      .then((engine: textToSpeech.TextToSpeechEngine) => {
        this.engine = engine;
        this.creating = false;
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
        this.unavailable = true;
        hilog.warn(DOMAIN, TAG, 'createEngine failed %{public}d %{public}s', error.code, error.message);
      });
  }

  speak(text: string): void {
    const value = text.trim();
    if (value.length === 0) {
      return;
    }
    if (this.engine === null) {
      this.ensure();
      if (this.pending.length < 4) {
        this.pending.push(value);
      }
      return;
    }
    this.speakNow(value);
  }

  speakNow(value: string): void {
    const engine = this.engine;
    if (engine === null) {
      return;
    }
    this.sequence += 1;
    const params: textToSpeech.SpeakParams = { requestId: `m${this.sequence}` };
    try {
      engine.speak(value, params);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'speak failed');
    }
  }

  async installEnglishVoice(): Promise<boolean> {
    try {
      const voices = await textToSpeech.listVoices({ requestId: 'memorize-voices', online: 1 });
      let target: textToSpeech.VoiceInfo | null = null;
      for (const voice of voices) {
        if (voice.language.toLowerCase().startsWith('en') && voice.person === 8) {
          target = voice;
        }
      }
      if (target === null) {
        return false;
      }
      if (target.status === 'INSTALLED') {
        return true;
      }
      const voice = target;
      const installed = await new Promise<boolean>((resolve: (value: boolean) => void) => {
        textToSpeech.downloadVoice({
          requestId: 'memorize-download',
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

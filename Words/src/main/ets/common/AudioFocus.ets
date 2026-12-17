import { audio } from '@kit.AudioKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { reportError } from './ErrorReporter';

const DOMAIN = 0x0100;
const TAG = 'MemorizeAudioFocus';
const STRATEGY: audio.AudioSessionStrategy = {
  concurrencyMode: audio.AudioConcurrencyMode.CONCURRENCY_MIX_WITH_OTHERS
};

let manager: audio.AudioSessionManager | null = null;
let managerReady: boolean = false;
let desired: boolean = false;
let active: boolean = false;
let chain: Promise<void> = Promise.resolve();

function sessionManager(): audio.AudioSessionManager | null {
  if (managerReady) {
    return manager;
  }
  managerReady = true;
  try {
    const mgr = audio.getAudioManager().getSessionManager();
    manager = mgr;
    try {
      mgr.on('audioSessionDeactivated', (event: audio.AudioSessionDeactivatedEvent) => {
        active = false;
      });
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'listen session deactivated failed');
    }
  } catch (error) {
    manager = null;
    hilog.warn(DOMAIN, TAG, 'get session manager failed');
  }
  return manager;
}

function sync(): Promise<void> {
  chain = chain.then(async (): Promise<void> => {
    const mgr = sessionManager();
    if (mgr === null) {
      return;
    }
    try {
      if (desired && !active) {
        try {
          mgr.setAudioSessionScene(audio.AudioSessionScene.AUDIO_SESSION_SCENE_MEDIA);
        } catch (error) {
          hilog.warn(DOMAIN, TAG, 'set scene failed');
        }
        await mgr.activateAudioSession(STRATEGY);
        active = true;
      } else if (!desired && active) {
        await mgr.deactivateAudioSession();
        active = false;
      }
    } catch (error) {
      active = false;
      hilog.warn(DOMAIN, TAG, 'sync audio session failed');
      reportError('media', 'audio-session', `${error}`);
    }
  });
  return chain;
}

export function acquireAudioFocus(): Promise<void> {
  desired = true;
  return sync();
}

export function releaseAudioFocus(): void {
  desired = false;
  sync().catch((): void => {});
}

export function resetAudioFocus(): void {
  desired = false;
  sync().catch((): void => {});
}

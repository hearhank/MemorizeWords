import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppStore } from '../data/AppStore';
import { resetAudioBusy } from '../common/AudioState';
import { ensureStateRevision } from '../common/StateRevision';
import { CARD_LINK_CONFIG } from '../logic/Routes';

const DOMAIN = 0x0000;

export default class WordsAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
    // 全局状态版本号必须在任何视图挂载前存在，否则 @StorageProp 订阅不上
    ensureStateRevision();
    this.applyWantRoute(want);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.applyWantRoute(want);
  }

  // 桌面卡片点击通过 router 动作带 memorize_route 参数进来
  private applyWantRoute(want: Want): void {
    const params = want.parameters;
    if (!params) {
      return;
    }
    // 长按卡片点“设置”时系统会带 formId 拉起本应用，进入这张卡的设置页
    const formId = params['ohos.extra.param.key.form_identity'];
    if (typeof formId === 'string' && (formId as string).length > 0) {
      AppStorage.setOrCreate('cardRoute', CARD_LINK_CONFIG);
      AppStorage.setOrCreate('cardFormId', formId as string);
      AppStorage.setOrCreate('cardWord', '');
      this.bumpCardRoute();
      return;
    }
    const value = params['memorize_route'];
    if (typeof value !== 'string') {
      return;
    }
    const route = value as string;
    if (route.length === 0) {
      return;
    }
    AppStorage.setOrCreate('cardRoute', route);
    const wordValue = params['memorize_word'];
    AppStorage.setOrCreate('cardWord', typeof wordValue === 'string' ? wordValue as string : '');
    this.bumpCardRoute();
  }

  private bumpCardRoute(): void {
    const seq = AppStorage.get<number>('cardRouteSeq');
    AppStorage.setOrCreate('cardRouteSeq', (seq === undefined ? 0 : seq) + 1);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    AppStorage.setOrCreate('memorizeDark',
      newConfig.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }

  onDestroy(): void {
    // 进程退出前强制解锁，避免播放异常遗留下的 audioBusy 影响下次启动
    resetAudioBusy();
    AppStore.get().flushNow().catch((): void => {});
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    try {
      AppStorage.setOrCreate('memorizeDark',
        this.context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to read colorMode. Cause: %{public}s', JSON.stringify(err));
    }

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });

    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    // 回前台时结算当天作答并刷新巩固链提示
    AppStore.get().onForeground();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // 退到后台立即落盘，避免未提交的答题进度丢失
    AppStore.get().flushNow().catch((): void => {});
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
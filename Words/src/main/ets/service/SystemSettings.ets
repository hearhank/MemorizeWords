import { common, Want } from '@kit.AbilityKit';

// 本应用的 bundleName；打开「应用信息」页时要带进去
const APP_BUNDLE: string = 'com.chenhan.Memorize';
// 系统设置应用在各家 ROM 上不保证同名，按顺序尝试，全部失败就由视图提示手动路径
const SETTINGS_BUNDLE: string = 'com.huawei.hmos.settings';
const SETTINGS_ABILITY: string = 'com.huawei.hmos.settings.MainAbility';

// 跳到通知设置：提醒发布失败时最有用的落点
function notificationWant(): Want {
  return {
    bundleName: SETTINGS_BUNDLE,
    abilityName: SETTINGS_ABILITY,
    uri: 'systemui_notification_settings'
  };
}

// 跳到本应用的系统设置页：权限、存储、通知都在这一层
function appInfoWant(): Want {
  return {
    bundleName: SETTINGS_BUNDLE,
    abilityName: SETTINGS_ABILITY,
    uri: 'application_info_entry',
    parameters: { pushParams: APP_BUNDLE }
  };
}

async function tryOpen(context: common.UIAbilityContext, want: Want): Promise<boolean> {
  try {
    await context.startAbility(want);
    return true;
  } catch (error) {
    return false;
  }
}

// 返回是否真的跳走了；false 时调用方负责给出可操作的文案
export async function openNotificationSettings(context: common.UIAbilityContext): Promise<boolean> {
  if (await tryOpen(context, notificationWant())) {
    return true;
  }
  return tryOpen(context, appInfoWant());
}

import { describe, expect, it } from '@ohos/hypium';
import {
  CARD_LINK_CHART, CARD_LINK_CONFIG, CARD_LINK_SETTINGS, CARD_LINK_STUDY, CARD_LINK_WORD,
  ROUTE_BOOT, ROUTE_CARD, ROUTE_CARD_CONFIG, ROUTE_CARD_DEMO, ROUTE_DICTIONARY, ROUTE_FAVORITES,
  ROUTE_LIBRARY, ROUTE_LIBRARY_MANAGE, ROUTE_MAIN, ROUTE_MESSAGES, ROUTE_ONBOARDING, ROUTE_PIN,
  ROUTE_PRACTICE, ROUTE_REPORT, ROUTE_ROUND_WORDS, ROUTE_SETTINGS, ROUTE_SOUND_PRACTICE,
  ROUTE_STUDY, ROUTE_UNIT, ROUTE_USER, ROUTE_USER_LIBRARIES, ROUTE_WEAK_STUDY,
  settingsEntryRoute
} from '../main/ets/logic/Routes';

function routeIds(): string[] {
  return [
    ROUTE_BOOT, ROUTE_ONBOARDING, ROUTE_MAIN, ROUTE_STUDY, ROUTE_PRACTICE, ROUTE_SOUND_PRACTICE,
    ROUTE_WEAK_STUDY, ROUTE_CARD, ROUTE_CARD_DEMO, ROUTE_CARD_CONFIG, ROUTE_ROUND_WORDS,
    ROUTE_USER, ROUTE_FAVORITES, ROUTE_USER_LIBRARIES, ROUTE_LIBRARY, ROUTE_LIBRARY_MANAGE,
    ROUTE_UNIT, ROUTE_DICTIONARY, ROUTE_REPORT, ROUTE_SETTINGS, ROUTE_PIN, ROUTE_MESSAGES
  ];
}

export default function routesTest() {
  describe('Routes', () => {
    // 路由值是持久化契约：桌面卡片的 memorize_route 与 AppStorage cardRoute 可能来自旧版本
    it('keeps_wire_values_used_by_card_deep_links', 0, () => {
      expect(ROUTE_MAIN).assertEqual('main');
      expect(ROUTE_STUDY).assertEqual('study');
      expect(ROUTE_SETTINGS).assertEqual('settings');
      expect(ROUTE_PIN).assertEqual('pin');
    });

    it('keeps_card_link_values_used_by_want_params', 0, () => {
      expect(CARD_LINK_WORD).assertEqual('word');
      expect(CARD_LINK_CHART).assertEqual('chart');
      expect(CARD_LINK_SETTINGS).assertEqual('settings');
      expect(CARD_LINK_STUDY).assertEqual('study');
      expect(CARD_LINK_CONFIG).assertEqual('card-config');
    });

    // 两个 id 撞值会让 resolveBack 的分支顺序决定行为，等于隐形的路由冲突
    it('route_ids_are_unique', 0, () => {
      const ids = routeIds();
      const seen = new Set<string>();
      for (const id of ids) {
        seen.add(id);
      }
      expect(seen.size).assertEqual(ids.length);
    });

    it('route_ids_are_non_empty_and_lowercase', 0, () => {
      for (const id of routeIds()) {
        expect(id.length > 0).assertTrue();
        expect(id).assertEqual(id.toLowerCase());
      }
    });

    // 三处入口（卡片深链、设置按钮、用户页回链）共用这一条规则
    it('settings_entry_goes_through_pin_when_enabled', 0, () => {
      expect(settingsEntryRoute(true)).assertEqual(ROUTE_PIN);
      expect(settingsEntryRoute(false)).assertEqual(ROUTE_SETTINGS);
    });
  });
}

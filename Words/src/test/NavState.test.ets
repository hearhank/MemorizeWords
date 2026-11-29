import { describe, expect, it } from '@ohos/hypium';
import { BackContext, BackKind, EXIT_DOUBLE_PRESS_MS, NavState, resolveBack, resolveMainBack } from '../main/ets/logic/NavState';

const NO_CARD: BackContext = { cardDepth: 0, sectionOpen: false };
const WITH_CARD: BackContext = { cardDepth: 1, sectionOpen: false };
const SECTION_OPEN: BackContext = { cardDepth: 0, sectionOpen: true };

export default function navStateTest() {
  describe('NavState', () => {
    it('restores_previous_entry_with_its_own_back_target', 0, () => {
      const nav = new NavState();
      nav.reset('main', 1);
      nav.enter('user', 'main');
      nav.enter('user-libraries', 'user');
      nav.enter('library', 'user-libraries');
      expect(nav.backTo()).assertEqual('user-libraries');
      expect(nav.pop()).assertTrue();
      expect(nav.route()).assertEqual('user-libraries');
      expect(nav.backTo()).assertEqual('user');
      expect(nav.pop()).assertTrue();
      expect(nav.pop()).assertTrue();
      expect(nav.route()).assertEqual('main');
      expect(nav.tab()).assertEqual(1);
      expect(nav.pop()).assertFalse();
    });

    it('tracks_the_tab_the_user_picked', 0, () => {
      const nav = new NavState();
      nav.reset('main', 1);
      nav.setTab(0);
      expect(nav.tab()).assertEqual(0);
      // 进入卡片再返回，标签应回到用户当时所在的那个
      nav.enter('card', 'main');
      expect(nav.pop()).assertTrue();
      expect(nav.route()).assertEqual('main');
      expect(nav.tab()).assertEqual(0);
    });

    it('does_not_stack_same_route_and_reset_clears', 0, () => {
      const nav = new NavState();
      nav.reset('main', 1);
      nav.enter('library', 'user-libraries');
      nav.enter('library', 'settings');
      expect(nav.depth()).assertEqual(1);
      expect(nav.backTo()).assertEqual('settings');
      nav.reset('main', 2);
      expect(nav.depth()).assertEqual(0);
      expect(nav.tab()).assertEqual(2);
    });

    it('replace_keeps_the_back_stack', 0, () => {
      const nav = new NavState();
      nav.reset('main', 1);
      nav.enter('settings', 'main');
      nav.replace('pin', 'main');
      expect(nav.route()).assertEqual('pin');
      expect(nav.depth()).assertEqual(1);
      expect(nav.pop()).assertTrue();
      expect(nav.route()).assertEqual('main');
    });
  });

  describe('resolveBack', () => {
    it('sends_messages_and_user_pages_back_to_the_today_tab', 0, () => {
      expect(resolveBack('messages', '', NO_CARD).kind).assertEqual(BackKind.EXIT_MAIN);
      expect(resolveBack('messages', '', NO_CARD).tab).assertEqual(1);
      expect(resolveBack('user', '', NO_CARD).kind).assertEqual(BackKind.EXIT_MAIN);
      expect(resolveBack('round-words', '', NO_CARD).tab).assertEqual(1);
    });

    it('returns_sound_practice_to_the_card_stack_or_main', 0, () => {
      const withCard = resolveBack('sound-practice', 'card', WITH_CARD);
      expect(withCard.kind).assertEqual(BackKind.POP);
      expect(withCard.route).assertEqual('card');
      const noCard = resolveBack('sound-practice', 'card', NO_CARD);
      expect(noCard.kind).assertEqual(BackKind.ROUTE);
      expect(noCard.route).assertEqual('main');
    });

    it('delegates_playback_routes_to_their_own_commands', 0, () => {
      expect(resolveBack('card', '', NO_CARD).kind).assertEqual(BackKind.CLOSE_CARD);
      expect(resolveBack('study', '', NO_CARD).kind).assertEqual(BackKind.LEAVE_STUDY);
      expect(resolveBack('weak-study', '', NO_CARD).kind).assertEqual(BackKind.LEAVE_WEAK);
      expect(resolveBack('practice', '', NO_CARD).kind).assertEqual(BackKind.LEAVE_PRACTICE);
    });

    it('pops_nested_pages_to_their_parent', 0, () => {
      expect(resolveBack('favorites', '', NO_CARD).route).assertEqual('user');
      expect(resolveBack('user-libraries', '', NO_CARD).route).assertEqual('user');
      expect(resolveBack('library-manage', '', NO_CARD).route).assertEqual('settings');
      expect(resolveBack('unit', '', NO_CARD).route).assertEqual('library');
    });

    it('pops_library_back_to_the_page_that_opened_it', 0, () => {
      const nested = resolveBack('library', 'user-libraries', NO_CARD);
      expect(nested.kind).assertEqual(BackKind.POP);
      expect(nested.route).assertEqual('user-libraries');
      expect(resolveBack('library', 'user', NO_CARD).route).assertEqual('user');
      // 没有记录来源时退回主界面
      expect(resolveBack('library', '', NO_CARD).kind).assertEqual(BackKind.EXIT_MAIN);
    });

    it('falls_back_when_dictionary_or_report_has_no_back_target', 0, () => {
      expect(resolveBack('dictionary', 'unit', NO_CARD).route).assertEqual('unit');
      expect(resolveBack('dictionary', '', NO_CARD).route).assertEqual('main');
      expect(resolveBack('report', 'main', NO_CARD).route).assertEqual('main');
      expect(resolveBack('report', '', NO_CARD).route).assertEqual('settings');
    });

    it('collapses_the_settings_section_before_leaving', 0, () => {
      expect(resolveBack('settings', '', SECTION_OPEN).kind).assertEqual(BackKind.SECTION_BACK);
      const leave = resolveBack('settings', '', NO_CARD);
      expect(leave.kind).assertEqual(BackKind.EXIT_MAIN);
      expect(leave.tab).assertEqual(1);
    });

    it('exits_gate_and_ignores_unknown_routes', 0, () => {
      expect(resolveBack('pin', '', NO_CARD).kind).assertEqual(BackKind.EXIT_MAIN);
      expect(resolveBack('card-config', '', NO_CARD).kind).assertEqual(BackKind.EXIT_MAIN);
      expect(resolveBack('onboarding', '', NO_CARD).kind).assertEqual(BackKind.NONE);
      expect(resolveBack('boot', '', NO_CARD).kind).assertEqual(BackKind.NONE);
    });
  });

  describe('resolveMainBack', () => {
    const TODAY = 1;

    it('returns_other_tabs_to_today', 0, () => {
      const sounds = resolveMainBack(0, TODAY, 0, 0);
      expect(sounds.kind).assertEqual(BackKind.SWITCH_TAB);
      expect(sounds.tab).assertEqual(TODAY);
      expect(resolveMainBack(2, TODAY, 0, 0).kind).assertEqual(BackKind.SWITCH_TAB);
    });

    it('asks_once_before_leaving_the_app', 0, () => {
      const first = resolveMainBack(TODAY, TODAY, 0, 1000);
      expect(first.kind).assertEqual(BackKind.CONFIRM_LEAVE);
    });

    it('leaves_when_pressed_again_in_time', 0, () => {
      expect(resolveMainBack(TODAY, TODAY, 1000, 1000 + EXIT_DOUBLE_PRESS_MS).kind)
        .assertEqual(BackKind.LEAVE_APP);
      expect(resolveMainBack(TODAY, TODAY, 1000, 1500).kind).assertEqual(BackKind.LEAVE_APP);
    });

    it('asks_again_after_the_window', 0, () => {
      expect(resolveMainBack(TODAY, TODAY, 1000, 1000 + EXIT_DOUBLE_PRESS_MS + 1).kind)
        .assertEqual(BackKind.CONFIRM_LEAVE);
    });
  });
}

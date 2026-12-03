import { describe, it, expect } from '@ohos/hypium';
import {
  AppState,
  UserProfile,
  DictEntry,
  ItemState,
  Library,
  Unit,
  createEmptyState,
  todayKey
} from '../main/ets/model/Models';
import { buildCardSnapshot, buildCardSnapshotFor } from '../main/ets/logic/CardData';

function stateWithLibrary(): AppState {
  const state = createEmptyState();
  const user: UserProfile = { id: 'c1', name: 'Mia', color: '#4F7CFF', createdAt: 0 };
  state.users.push(user);
  state.activeUserId = 'c1';
  const library: Library = { id: 'l1', userId: 'c1', name: 'Basics', units: [] };
  state.libraries.push(library);
  return state;
}

function stateWithWord(): AppState {
  const state = stateWithLibrary();
  const unit: Unit = { id: 'u1', title: 'Unit 1', words: ['apple'] };
  state.libraries[0].units.push(unit);
  state.cursors.push({ userId: 'c1', libraryId: 'l1', unitId: 'u1', updatedAt: 0 });
  const entry: DictEntry = {
    word: 'apple',
    ipa: '/ˈæpəl/',
    ipaUs: '/ˈæpəl/',
    pos: 'n.',
    meaning: 'a round fruit',
    meaningCn: '苹果',
    example: '',
    builtin: true
  };
  state.dictionary.push(entry);
  return state;
}

export default function cardDataTest() {
  describe('CardData', () => {
    it('returns missing when there is no active user', 0, () => {
      const state = createEmptyState();
      const snapshot = buildCardSnapshot(state, 0);
      expect(snapshot.status).assertEqual('missing');
      expect(snapshot.maxRounds).assertEqual(0);
    });

    it('returns empty when the user has no library', 0, () => {
      const state = createEmptyState();
      const user: UserProfile = { id: 'c1', name: 'Mia', color: '#4F7CFF', createdAt: 0 };
      state.users.push(user);
      state.activeUserId = 'c1';
      expect(buildCardSnapshot(state, 0).status).assertEqual('empty');
    });

    it('returns ready with rounds and progress', 0, () => {
      const state = stateWithLibrary();
      state.days.push({
        key: `c1|${todayKey()}`,
        userId: 'c1',
        date: todayKey(),
        sessions: 3,
        rounds: 3,
        studyRounds: 3,
        newIntroduced: 0,
        phonemes: [],
        phonemesShown: [],
        phonemesSettled: 0
      });
      const snapshot = buildCardSnapshot(state, 0);
      expect(snapshot.status).assertEqual('ready');
      expect(snapshot.rounds).assertEqual(3);
      expect(snapshot.progress).assertEqual(30);
    });

    it('returns done when the daily rounds are finished', 0, () => {
      const state = stateWithLibrary();
      state.days.push({
        key: `c1|${todayKey()}`,
        userId: 'c1',
        date: todayKey(),
        sessions: 10,
        rounds: 10,
        studyRounds: 10,
        newIntroduced: 0,
        phonemes: [],
        phonemesShown: [],
        phonemesSettled: 0
      });
      const snapshot = buildCardSnapshot(state, 0);
      expect(snapshot.status).assertEqual('done');
      expect(snapshot.progress).assertEqual(100);
    });

    it('picks a daily word from the current unit', 0, () => {
      const state = stateWithWord();
      const snapshot = buildCardSnapshot(state, 0);
      expect(snapshot.word).assertEqual('apple');
      expect(snapshot.wordKey).assertEqual('apple');
      expect(snapshot.ipa).assertEqual('/ˈæpəl/');
      expect(snapshot.meaning).assertEqual('a round fruit');
    });

    it('builds three progress buckets for the chart card', 0, () => {
      const state = stateWithWord();
      const item: ItemState = {
        userId: 'c1',
        wordKey: 'apple',
        passDays: 1,
        lastPassDay: '',
        showCount: 2,
        lastAt: 1,
        createdDay: '2026-11-20',
        errorCount: 0,
        correctStreak: 0, correctCount: 0, wrongStreak: 0
      };
      state.itemStates.push(item);
      const parts = buildCardSnapshot(state).buckets.split(',');
      expect(parts.length).assertEqual(3);
      expect(parts[0]).assertEqual('1');
      expect(parts[1]).assertEqual('0');
      expect(parts[2]).assertEqual('0');
      expect(buildCardSnapshot(state).libraryName).assertEqual('Basics');
    });

    it('builds a snapshot for a bound user', 0, () => {
      const state = stateWithWord();
      const second: UserProfile = { id: 'c2', name: 'Leo', color: '#2FB380', createdAt: 0 };
      state.users.push(second);
      const snapshot = buildCardSnapshotFor(state, 'c2', 0);
      expect(snapshot.userName).assertEqual('Leo');
      expect(snapshot.status).assertEqual('empty');
    });

    it('falls back to missing for an unknown bound user', 0, () => {
      const state = stateWithWord();
      const snapshot = buildCardSnapshotFor(state, 'missing-user', 0);
      expect(snapshot.status).assertEqual('missing');
    });

    // 卡片快照的音标跟着口音设置走：切口音后重新推送就能换写法
    it('follows the accent chosen in settings', 0, () => {
      const state = stateWithWord();
      state.dictionary[0].ipa = '/ˈæpəl/';
      state.dictionary[0].ipaUs = '/ˈæpɚl/';
      state.settings.ipaAccent = 'uk';
      const uk = buildCardSnapshot(state, 0);
      expect(uk.ipa).assertEqual('/ˈæpəl/');
      state.settings.ipaAccent = 'us';
      const us = buildCardSnapshot(state, 0);
      // 快照里存的是归一后的展示串：ɚ 按 KK 写法保留
      expect(us.ipa).assertEqual('/ˈæpɚl/');
      // 轮播用的词表也一起换，否则卡片轮一圈又变回旧口音
      expect(us.wordsJson.includes('/ˈæpɚl/')).assertTrue();
      expect(us.wordsJson.includes('/ˈæpəl/')).assertFalse();
    });

    it('carries the UI language so cards can localize their text', 0, () => {
      const state = stateWithWord();
      state.settings.uiLanguage = 'zh';
      expect(buildCardSnapshot(state, 0).uiLanguage).assertEqual('zh');
      state.settings.uiLanguage = 'en';
      expect(buildCardSnapshot(state, 0).uiLanguage).assertEqual('en');
    });

    it('keeps the UI language on the empty snapshot for an unknown user', 0, () => {
      const state = stateWithWord();
      state.settings.uiLanguage = 'zh';
      const snapshot = buildCardSnapshotFor(state, 'missing-user', 0);
      expect(snapshot.status).assertEqual('missing');
      expect(snapshot.uiLanguage).assertEqual('zh');
    });
  });
}

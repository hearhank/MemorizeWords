import { describe, it, expect } from '@ohos/hypium';
import {
  AppState,
  ChildProfile,
  DictEntry,
  ItemKind,
  Library,
  ReviewState,
  Unit,
  createEmptyState,
  todayKey
} from '../main/ets/model/Models';
import { buildCardSnapshot, buildCardSnapshotFor } from '../main/ets/logic/CardData';

function stateWithLibrary(): AppState {
  const state = createEmptyState();
  const child: ChildProfile = { id: 'c1', name: 'Mia', color: '#4F7CFF', createdAt: 0 };
  state.children.push(child);
  state.activeChildId = 'c1';
  const library: Library = { id: 'l1', childId: 'c1', name: 'Basics', units: [] };
  state.libraries.push(library);
  return state;
}

function stateWithWord(): AppState {
  const state = stateWithLibrary();
  const unit: Unit = { id: 'u1', title: 'Unit 1', words: ['apple'] };
  state.libraries[0].units.push(unit);
  state.cursors.push({ childId: 'c1', libraryId: 'l1', unitId: 'u1', updatedAt: 0 });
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
    it('returns missing when there is no active child', 0, () => {
      const state = createEmptyState();
      const snapshot = buildCardSnapshot(state, 0);
      expect(snapshot.status).assertEqual('missing');
      expect(snapshot.maxRounds).assertEqual(0);
    });

    it('returns empty when the child has no library', 0, () => {
      const state = createEmptyState();
      const child: ChildProfile = { id: 'c1', name: 'Mia', color: '#4F7CFF', createdAt: 0 };
      state.children.push(child);
      state.activeChildId = 'c1';
      expect(buildCardSnapshot(state, 0).status).assertEqual('empty');
    });

    it('returns ready with rounds and progress', 0, () => {
      const state = stateWithLibrary();
      state.days.push({
        key: `c1|${todayKey()}`,
        childId: 'c1',
        date: todayKey(),
        sessions: 3,
        rounds: 3,
        newIntroduced: 0,
        lastUnmasteredRatio: 0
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
        childId: 'c1',
        date: todayKey(),
        sessions: 10,
        rounds: 10,
        newIntroduced: 0,
        lastUnmasteredRatio: 0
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

    it('builds 16 due buckets for the chart card', 0, () => {
      const state = stateWithWord();
      const review: ReviewState = {
        childId: 'c1',
        kind: ItemKind.WORD,
        key: 'apple',
        ease: 2.5,
        intervalDays: 1,
        reps: 1,
        dueAt: Date.now() - 86400000,
        lastGrade: 2,
        goodStreak: 0,
        mastered: false,
        lastAt: 0,
        lapses: 0,
        weakScore: 0
      };
      state.reviews.push(review);
      const parts = buildCardSnapshot(state).buckets.split(',');
      expect(parts.length).assertEqual(16);
      expect(parts[0]).assertEqual('1');
      expect(buildCardSnapshot(state).libraryName).assertEqual('Basics');
    });

    it('builds a snapshot for a bound child', 0, () => {
      const state = stateWithWord();
      const second: ChildProfile = { id: 'c2', name: 'Leo', color: '#2FB380', createdAt: 0 };
      state.children.push(second);
      const snapshot = buildCardSnapshotFor(state, 'c2', 0);
      expect(snapshot.childName).assertEqual('Leo');
      expect(snapshot.status).assertEqual('empty');
    });

    it('falls back to missing for an unknown bound child', 0, () => {
      const state = stateWithWord();
      const snapshot = buildCardSnapshotFor(state, 'missing-child', 0);
      expect(snapshot.status).assertEqual('missing');
    });

    it('carries the UI language so cards can localize their text', 0, () => {
      const state = stateWithWord();
      state.settings.uiLanguage = 'zh';
      expect(buildCardSnapshot(state, 0).uiLanguage).assertEqual('zh');
      state.settings.uiLanguage = 'en';
      expect(buildCardSnapshot(state, 0).uiLanguage).assertEqual('en');
    });

    it('keeps the UI language on the empty snapshot for an unknown child', 0, () => {
      const state = stateWithWord();
      state.settings.uiLanguage = 'zh';
      const snapshot = buildCardSnapshotFor(state, 'missing-child', 0);
      expect(snapshot.status).assertEqual('missing');
      expect(snapshot.uiLanguage).assertEqual('zh');
    });
  });
}

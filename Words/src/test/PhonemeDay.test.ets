import { describe, expect, it } from '@ohos/hypium';
import { AppState, DayState, createEmptyState } from '../main/ets/model/Models';
import {
  STUDY_DAYS_WRAP,
  dayRangeOf,
  ensureDailyPhonemes,
  ensurePhonemeState,
  markPhonemeShownInDay,
  nextStudyDays,
  phonemeStateOf,
  repickDailyPhonemes
} from '../main/ets/logic/PhonemePlan';
import { settlePhonemeDays } from '../main/ets/logic/PhonemePlan';

const USER = 'u1';
const DAY = '2026-01-02';
const TODAY = '2026-01-03';

function dayState(date: string, phonemes: string[] = [], shown: string[] = [],
  settled: number = 0): DayState {
  return {
    key: `${USER}|${date}`,
    userId: USER,
    date: date,
    sessions: 1,
    rounds: 1,
    studyRounds: 1,
    newIntroduced: 0,
    phonemes: phonemes,
    phonemesShown: shown,
    phonemesSettled: settled
  };
}

export default function phonemeDayTest() {
  describe('PhonemeDay', () => {
    it('wraps_study_days_at_16_bits', 0, () => {
      expect(nextStudyDays(0)).assertEqual(1);
      expect(nextStudyDays(STUDY_DAYS_WRAP - 1)).assertEqual(0);
      expect(nextStudyDays(65535)).assertEqual(0);
    });

    it('computes_day_range', 0, () => {
      const range = dayRangeOf(DAY);
      expect(range.end - range.start).assertEqual(24 * 60 * 60 * 1000);
      const d = new Date(range.start);
      expect(d.getDate()).assertEqual(2);
      expect(d.getHours()).assertEqual(0);
    });

    it('picks_lowest_study_days_first', 0, () => {
      const state: AppState = createEmptyState();
      ensurePhonemeState(state, USER, 'iː').studyDays = 3;
      ensurePhonemeState(state, USER, 'uː').studyDays = 3;
      const day = dayState(DAY);
      const picked = ensureDailyPhonemes(state, USER, day, 2, () => 0.5);
      expect(picked.length).assertEqual(2);
      expect(picked.includes('iː')).assertFalse();
      expect(picked.includes('uː')).assertFalse();
      expect(day.phonemes.length).assertEqual(2);
    });

    it('ensure_is_idempotent_within_the_day', 0, () => {
      const state: AppState = createEmptyState();
      const day = dayState(DAY);
      const first = ensureDailyPhonemes(state, USER, day, 2, () => 0.4);
      const second = ensureDailyPhonemes(state, USER, day, 2, () => 0.9);
      expect(second.join(',')).assertEqual(first.join(','));
    });

    it('settles_only_days_that_had_shown_phonemes', 0, () => {
      const state: AppState = createEmptyState();
      state.days.push(dayState(DAY, ['aɪ'], ['aɪ']));
      const counted = settlePhonemeDays(state, USER, TODAY);
      expect(counted).assertEqual(1);
      expect(phonemeStateOf(state, USER, 'aɪ') !== undefined).assertTrue();
      const row = phonemeStateOf(state, USER, 'aɪ');
      if (row) {
        expect(row.studyDays).assertEqual(1);
      }
      expect(state.days[0].phonemesSettled).assertEqual(1);
    });

    it('settle_is_idempotent', 0, () => {
      const state: AppState = createEmptyState();
      state.days.push(dayState(DAY, ['aɪ'], ['aɪ']));
      settlePhonemeDays(state, USER, TODAY);
      settlePhonemeDays(state, USER, TODAY);
      const row = phonemeStateOf(state, USER, 'aɪ');
      if (row) {
        expect(row.studyDays).assertEqual(1);
      }
    });

    it('skips_day_when_errors_not_cleared', 0, () => {
      const state: AppState = createEmptyState();
      ensurePhonemeState(state, USER, 'aɪ').errorCount = 2;
      state.days.push(dayState(DAY, ['aɪ'], ['aɪ']));
      settlePhonemeDays(state, USER, TODAY);
      const row = phonemeStateOf(state, USER, 'aɪ');
      if (row) {
        expect(row.studyDays).assertEqual(0);
      }
      // 结算标记仍要推进，避免下次重复尝试
      expect(state.days[0].phonemesSettled).assertEqual(1);
    });

    it('skips_today_and_other_users', 0, () => {
      const state: AppState = createEmptyState();
      state.days.push(dayState(TODAY, ['aɪ'], ['aɪ']));
      const other = dayState(DAY, ['iː'], ['iː']);
      other.userId = 'u2';
      other.key = 'u2|2026-01-02';
      state.days.push(other);
      const counted = settlePhonemeDays(state, USER, TODAY);
      expect(counted).assertEqual(0);
      expect(state.days[0].phonemesSettled).assertEqual(0);
      expect(state.days[1].phonemesSettled).assertEqual(0);
    });

    it('settles_skipped_days', 0, () => {
      const state: AppState = createEmptyState();
      state.days.push(dayState('2026-01-01', ['aɪ'], ['aɪ']));
      state.days.push(dayState(DAY, ['iː'], ['iː']));
      const counted = settlePhonemeDays(state, USER, TODAY);
      expect(counted).assertEqual(2);
      const first = phonemeStateOf(state, USER, 'aɪ');
      const second = phonemeStateOf(state, USER, 'iː');
      if (first && second) {
        expect(first.studyDays).assertEqual(1);
        expect(second.studyDays).assertEqual(1);
      }
    });

    it('repick_keeps_phonemes_shown_today', 0, () => {
      const state: AppState = createEmptyState();
      const range = dayRangeOf(DAY);
      ensurePhonemeState(state, USER, 'aɪ').lastAt = range.start + 100;
      const day = dayState(DAY, ['aɪ', 'iː']);
      const next = repickDailyPhonemes(state, USER, day, 3, range.start, range.end, () => 0.3);
      expect(next.includes('aɪ')).assertTrue();
      expect(next.length).assertEqual(3);
      expect(new Set<string>(next).size).assertEqual(next.length);
    });

    it('repick_shrink_keeps_shown_only', 0, () => {
      const state: AppState = createEmptyState();
      const range = dayRangeOf(DAY);
      ensurePhonemeState(state, USER, 'aɪ').lastAt = range.start + 100;
      const day = dayState(DAY, ['aɪ', 'iː']);
      const next = repickDailyPhonemes(state, USER, day, 1, range.start, range.end, () => 0.3);
      expect(next.length).assertEqual(1);
      expect(next[0]).assertEqual('aɪ');
    });

    it('marks_shown_symbols_without_duplicates', 0, () => {
      const day = dayState(DAY);
      markPhonemeShownInDay(day, ['aɪ', 'aɪ', 'iː']);
      markPhonemeShownInDay(day, ['iː', 'uː']);
      expect(day.phonemesShown.length).assertEqual(3);
      expect(day.phonemesShown.join(',')).assertEqual('aɪ,iː,uː');
    });
  });
}

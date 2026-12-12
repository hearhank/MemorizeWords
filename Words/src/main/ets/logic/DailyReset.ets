import {
  AppState,
  ConsolidationChain,
  DayScore,
  GraduatedWord,
  RoundLog
} from '../model/Models';
import { dayKeyOf, getDayState } from './Scheduler';

// 重置当日学习计划：
// - 未毕业词（含待满日词）的学习状态全部清 0：毕业分、题型分、通过天数、出场与练次、
//   当日轮次记录全部归零；item_state 保留（created_day 不变），词仍是已引入的旧词，
//   不会丢失早期单元的词，也不重新占用新词定额。
// - 待满日（graduated = 0）的毕业行删除；已毕业词只清当日练次与题型练次基准，毕业状态与抽查记录不动。
// - 音标清当日轮次与练次，分数保留。
// - 当天的学习轮次、作答记录、轮次回看、巩固链与已计数轮次键全部还原。
// 学习池标记为未生成，下次进入当天时按当前条件重新建池拉取词组。
// 只改 state，快照、进行中会话与系统提醒由调用方清理。
export function resetDailyPlan(state: AppState, userId: string, day: string): void {
  // 1. 收集未毕业词：item_state 里的词 + 待满日（graduated = 0）的词
  const pendingKeys: Set<string> = new Set<string>();
  for (const item of state.itemStates) {
    if (item.userId === userId) {
      pendingKeys.add(item.wordKey);
    }
  }
  for (const g of state.graduatedWords) {
    if (g.userId === userId && g.graduated !== 1) {
      pendingKeys.add(g.wordKey);
    }
  }
  // 2. 未毕业词的 item_state 清 0（保留行，createdDay 不动）
  for (const item of state.itemStates) {
    if (item.userId !== userId) {
      continue;
    }
    item.passDays = 0;
    item.lastPassDay = '';
    item.noPassStreak = 0;
    item.showCount = 0;
    item.lastAt = 0;
    item.errorCount = 0;
    item.correctStreak = 0;
    item.correctCount = 0;
    item.wrongStreak = 0;
    item.roundSuccess = 0;
    item.roundFail = 0;
    item.lastDecayDay = '';
    item.dayPracticeDay = '';
    item.dayPracticeCount = 0;
    item.dayPracticeMark = 0;
    item.learnStartDay = '';
    item.dayRoundDay = '';
    item.dayRoundCount = 0;
    item.dayRoundsWon = 0;
    item.dayRoundsLost = 0;
    item.dayLastRoundFailed = 0;
    item.graduationScore = 0;
    // 已引入过的词不是新词：createdDay 保留，不重新占用新词定额
    item.isNew = 0;
  }
  // 已毕业词：题型行不清分，只清「练次」这个均衡基准
  const graduatedKeys: Set<string> = new Set<string>();
  for (const g of state.graduatedWords) {
    if (g.userId === userId && g.graduated === 1) {
      graduatedKeys.add(g.wordKey);
    }
  }
  // 3. 未毕业词的题型分清 0（保留行，避免 N/A 判定把词锁死）
  for (const score of state.typeScores) {
    if (score.userId !== userId) {
      continue;
    }
    if (graduatedKeys.has(score.wordKey)) {
      // 抽查词每天只清 passCount：pickRoundType 按 passCount 最少选题型，
      // 不清零的话跨天累计的偏差会让同一题型反复被抽；passDay/score 保留，毕业判定要用
      score.passCount = 0;
      continue;
    }
    if (!pendingKeys.has(score.wordKey)) {
      continue;
    }
    score.score = 0;
    score.passDay = '';
    score.passCount = 0;
    score.fallbackCount = 0;
    score.lastPassDay = '';
  }
  // 4. 待满日（graduated = 0）的毕业行删除；已毕业词只清当日练次，毕业状态与抽查记录不动
  const keptGraduated: GraduatedWord[] = [];
  for (const g of state.graduatedWords) {
    if (g.userId !== userId) {
      keptGraduated.push(g);
      continue;
    }
    if (g.graduated !== 1) {
      continue;
    }
    g.dayPracticeDay = '';
    g.dayPracticeCount = 0;
    g.dayPracticeMark = 0;
    keptGraduated.push(g);
  }
  state.graduatedWords = keptGraduated;
  // 5. 音标：清当日轮次与练次，分数保留
  for (const p of state.phonemeStates) {
    if (p.userId !== userId) {
      continue;
    }
    p.dayRoundDay = '';
    p.dayRoundCount = 0;
    p.dayPracticeDay = '';
    p.dayPracticeCount = 0;
    p.dayPracticeMark = 0;
  }
  // 6. 当天作答记录与轮次回看
  state.dayScores = state.dayScores.filter((s: DayScore) => s.userId !== userId || s.day !== day);
  state.roundLogs = state.roundLogs.filter((r: RoundLog) =>
    r.userId !== userId || dayKeyOf(r.startedAt) !== day);
  // 7. 当天巩固链
  state.consolidation = state.consolidation.filter((c: ConsolidationChain) =>
    c.userId !== userId || c.day !== day);
  // 8. 当天已计数的轮次键（格式 userId|day#round#kind#phase）
  state.countedRounds = state.countedRounds.filter((key: string) =>
    !key.startsWith(`${userId}|${day}#`));
  // 9. 当天 DayState：轮次归零、池子标记未生成（当天音标集合保留）
  const dayState = getDayState(state, userId, day);
  dayState.sessions = 0;
  dayState.rounds = 0;
  dayState.studyRounds = 0;
  dayState.newIntroduced = 0;
  dayState.poolWords = [];
  dayState.poolPhonemes = [];
  dayState.poolReady = 0;
  dayState.phonemesShown = [];
  dayState.phonemesSettled = 0;
  dayState.typeVolumes = '';
}

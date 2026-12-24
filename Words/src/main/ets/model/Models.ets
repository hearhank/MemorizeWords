import { ipaHasUnrecognized } from '../data/PhonemeData';

export enum ItemKind {
  WORD = 'word',
  PHONEME = 'phoneme',
  // 字母卡只用于浏览，不进入学习与复习队列
  LETTER = 'letter'
}

export interface UserProfile {
  id: string;
  name: string;
  color: string;
  createdAt: number;
  wordsPerSession?: number;
  maxSessionsPerDay?: number;
  // 每天新词定额；undefined 表示未设置（落库为 -1），0 是合法值
  newWordsPerDay?: number;
  // 是否学习音标；undefined 表示未设置（落库为 -1）
  phonemeEnabled?: boolean;
  // 每天音标额度；undefined 表示未设置（落库为 -1），0 是合法值
  phonemesPerDay?: number;
  // 学完后闭眼回想的倒计时秒数，默认 30
  recallSeconds?: number;
  // TTS 朗读速度，默认 1.0；ttsPerson 为 0 表示自动选择系统英文音色
  ttsRate?: number;
  ttsPerson?: number;
  // 学习卡默认状态的四项：undefined 表示未设置（落库为 -1），读取时回退设备级默认（Settings 里的同名字段）
  studyMeaningExpanded?: boolean;
  studyIpaExpanded?: boolean;
  autoSpeakOnCard?: boolean;
  showMeaningCn?: boolean;
  // 学习策略五项：undefined 表示未设置（落库为哨兵值），读取时回退设备级默认（Settings 里的同名字段）
  // 巩固范围：'full' 整轮全量 / 'sample' 抽查固定数量
  consolidationMode?: string;
  // 巩固抽查数量，3–20
  consolidationSize?: number;
  // 学习池容量倍率（3–12）
  poolMultiplier?: number;
  // 「即将毕业」的毕业分阈值（50–99）
  nearingProgress?: number;
  // 卡位不足时池子补位的抽查占比（10–90）
  refillSpotPercent?: number;
  // 固定到首页的错词，按添加顺序保存
  pinnedWords?: string[];
  // 管理模式隐藏的题型：undefined 表示未设置（落库为空串），读取时回退设备级默认
  disabledQuizTypes?: string[];
}

export const DEFAULT_RECALL_SECONDS: number = 30;
export const DEFAULT_TTS_RATE: number = 1.0;
// 家长密码的初始值：界面提示「首次使用默认密码」时按它判断，不要在视图里写死字面量
export const DEFAULT_PARENT_PIN: string = '1234';
export const MIN_TTS_RATE: number = 0.5;
export const MAX_TTS_RATE: number = 2.0;

export function recallSecondsOf(user: UserProfile | undefined): number {
  // 0 表示不做闭眼回想，直接进入练习；未设置时用默认值
  if (user && user.recallSeconds !== undefined && user.recallSeconds >= 0) {
    return user.recallSeconds;
  }
  return DEFAULT_RECALL_SECONDS;
}

export function clampTtsRate(rate: number): number {
  if (!Number.isFinite(rate) || rate <= 0) {
    return DEFAULT_TTS_RATE;
  }
  return Math.min(MAX_TTS_RATE, Math.max(MIN_TTS_RATE, Math.round(rate * 100) / 100));
}

export function ttsRateOf(user: UserProfile | undefined): number {
  if (user && user.ttsRate !== undefined && user.ttsRate > 0) {
    return clampTtsRate(user.ttsRate);
  }
  return DEFAULT_TTS_RATE;
}

export function ttsPersonOf(user: UserProfile | undefined): number {
  if (user && user.ttsPerson !== undefined && user.ttsPerson > 0) {
    return user.ttsPerson;
  }
  return 0;
}

export interface DictEntry {
  word: string;
  ipa: string;
  ipaUs: string;
  pos: string;
  meaning: string;
  meaningCn: string;
  example: string;
  builtin: boolean;
  // 考纲分级（zk / gk / zk+gk），随包词典才有，用户自建词条为空
  level?: string;
  // 未收录的变形词自动挂到的原形（如 studies -> study）；这类派生词条只用于展示，不写入词典
  formOf?: string;
  formEn?: string;
  formZh?: string;
  // 修改内置词条时生成的副本，指向被覆盖的系统词条；删除副本后恢复原词条
  origin?: string;
}

// 口音取值只认 uk / us：缺失或非法值一律按美式（旧存档只有美式）
export function accentOf(accent: string): string {
  return accent === 'uk' ? 'uk' : 'us';
}

// 口音对应的 TTS 语言；设备没装英式语音包时由 TtsService 内部回退并对外暴露
export function ttsLanguageForAccent(accent: string): string {
  return accentOf(accent) === 'uk' ? 'en-GB' : 'en-US';
}

// 音标注脚：中英文界面都统一显示 UK / US，和音标字段同一套写法
export function accentTagOf(accent: string): string {
  return accentOf(accent) === 'uk' ? 'UK' : 'US';
}

// 该口音是否有可用音标：美式要求 ipaUs 存在且整串可识别，英式看主字段
export function hasIpaFor(entry: DictEntry, accent: string): boolean {
  if (accentOf(accent) === 'us') {
    return entry.ipaUs.length > 0 && !ipaHasUnrecognized(entry.ipaUs, true);
  }
  return entry.ipa.length > 0;
}

// 实际在显示的那套音标：美式字段可用时用美式，否则退回英式。
// 卡片上的「英 / 美」注脚必须跟这个函数同一个口径，否则会出现标了美式、发的是英式
export function ipaAccentOf(entry: DictEntry, accent: string): string {
  if (accent === 'us' && entry.ipaUs.length > 0 && !ipaHasUnrecognized(entry.ipaUs, true)) {
    return 'us';
  }
  return 'uk';
}

// 音标字段用分号并列多个读音（could /kʊd; kəd/）时只保留第一份；
// 分号前会丢掉收尾斜杠，按原字段补回来，保证调用方拿到的是完整写法
function firstReading(ipa: string): string {
  const idx = ipa.indexOf(';');
  if (idx < 0) {
    return ipa;
  }
  const head = ipa.substring(0, idx).trim();
  return ipa.indexOf('/') >= 0 && !head.endsWith('/') ? `${head}/` : head;
}

// accent 为 us 时优先美式音标；美式字段不可用（如直接写了单词拼写）时退回英式
export function ipaFor(entry: DictEntry, accent: string): string {
  return firstReading(ipaAccentOf(entry, accent) === 'us' ? entry.ipaUs : entry.ipa);
}

// 分号并列的多个读音全部拆出来，供卡片上的「1/2」切换；首项与 ipaFor 保持同一写法
export function ipaReadings(entry: DictEntry, accent: string): string[] {
  const first = ipaFor(entry, accent);
  if (first.length === 0) {
    return [];
  }
  const raw = ipaAccentOf(entry, accent) === 'us' ? entry.ipaUs : entry.ipa;
  const parts = raw.split(';');
  const result: string[] = [first];
  for (let i = 1; i < parts.length; i++) {
    const one = parts[i].replace(/^\/+|\/+$/g, '').trim();
    if (one.length > 0) {
      result.push(raw.indexOf('/') >= 0 ? `/${one}/` : one);
    }
  }
  return result;
}

// 英文释义为空时退回中文释义；都没有时显示 N/A，避免卡片释义空白
export function meaningText(entry: DictEntry): string {
  if (entry.meaning.length > 0) {
    return entry.meaning;
  }
  return entry.meaningCn.length > 0 ? entry.meaningCn : 'N/A';
}

// 释义三项都缺时的占位文本。界面上要把它渲染成可点击入口，
// 否则用户只能看到一张没有释义的卡，无法去补词条。
export const MEANING_MISSING: string = 'N/A';

export function meaningMissing(text: string): boolean {
  return text.length === 0 || text === MEANING_MISSING;
}

// 卡片释义：开启中文时优先用中文释义；未开启时一律英文。
// 英文释义缺失时退回中文（短语普遍只有中文释义，直接给 N/A 等于卡片空白）
export function meaningFor(entry: DictEntry, showCn: boolean): string {
  if (showCn && entry.meaningCn.length > 0) {
    return entry.meaningCn;
  }
  if (entry.meaning.length > 0) {
    return entry.meaning;
  }
  return entry.meaningCn.length > 0 ? entry.meaningCn : MEANING_MISSING;
}

// 卡片释义是否显示中文：需同时满足“释义显示中文”已开启且界面语言为中文
export function cardShowsChinese(showMeaningCn: boolean, uiLanguage: string): boolean {
  return showMeaningCn && uiLanguage === 'zh';
}

// 卡片上的标签、按钮与提示是否用中文：与释义语言拆开，只管文案是否跟随界面语言
export function cardLabelsInChinese(followUiLanguage: boolean, uiLanguage: string): boolean {
  return followUiLanguage && uiLanguage === 'zh';
}

function userOf(state: AppState, userId: string): UserProfile | undefined {
  return state.users.find((u: UserProfile) => u.id === userId);
}

// 学习卡默认状态的四项按用户存：用户自己设置过就用用户值，
// 未设置（undefined，落库为 -1）时回退 state.settings 里的同名字段作为设备级默认。
// 这样同一台设备上多个学习者不会互相覆盖。
export function studyMeaningExpandedOf(state: AppState, userId: string): boolean {
  const user = userOf(state, userId);
  if (user && user.studyMeaningExpanded !== undefined) {
    return user.studyMeaningExpanded;
  }
  return state.settings.studyMeaningExpanded === true;
}

export function studyIpaExpandedOf(state: AppState, userId: string): boolean {
  const user = userOf(state, userId);
  if (user && user.studyIpaExpanded !== undefined) {
    return user.studyIpaExpanded;
  }
  return state.settings.studyIpaExpanded === true;
}

// 自动朗读的默认语义是「开」：只有显式关闭（false）才不朗读
export function autoSpeakOnCardOf(state: AppState, userId: string): boolean {
  const user = userOf(state, userId);
  if (user && user.autoSpeakOnCard !== undefined) {
    return user.autoSpeakOnCard;
  }
  return state.settings.autoSpeakOnCard !== false;
}

export function showMeaningCnOf(state: AppState, userId: string): boolean {
  const user = userOf(state, userId);
  if (user && user.showMeaningCn !== undefined) {
    return user.showMeaningCn;
  }
  return state.settings.showMeaningCn === true;
}

// ── 学习策略五项按用户存 ──────────────────────────────────────
// 规则与上面四项一致：用户自己设置过就用用户值，未设置（undefined，落库为哨兵值）时
// 回退 state.settings 里的同名字段作为设备级默认，多个学习者不会互相覆盖。
// 上下界在这里写成常量：logic/Scheduler、logic/Score、logic/RoundPlanner 都依赖本文件，
// 反向导入它们的常量会形成循环依赖，改动边界时必须与那三处同步。
const USER_CONSOLIDATION_SIZE_MIN: number = 3;
const USER_CONSOLIDATION_SIZE_MAX: number = 20;
const USER_POOL_MULTIPLIER_MIN: number = 3;
const USER_POOL_MULTIPLIER_MAX: number = 12;
const USER_POOL_MULTIPLIER_DEFAULT: number = 10;
const USER_NEARING_PROGRESS_MIN: number = 50;
const USER_NEARING_PROGRESS_MAX: number = 99;
const USER_NEARING_PROGRESS_DEFAULT: number = 80;
const USER_REFILL_SPOT_MIN: number = 10;
const USER_REFILL_SPOT_MAX: number = 90;
const USER_REFILL_SPOT_DEFAULT: number = 70;

function clampInt(value: number, min: number, max: number): number {
  return Math.min(max, Math.max(min, Math.floor(value)));
}

// 巩固范围：除 'sample' 之外的取值一律按 'full'，与 dailySettings 的既有口径一致
export function consolidationModeOfUser(state: AppState, userId: string): string {
  const user = userOf(state, userId);
  const raw = user !== undefined && user.consolidationMode !== undefined
    ? user.consolidationMode : state.settings.consolidationMode;
  return raw === 'sample' ? 'sample' : 'full';
}

export function consolidationSizeOfUser(state: AppState, userId: string): number {
  const user = userOf(state, userId);
  const value = user !== undefined && user.consolidationSize !== undefined
    ? user.consolidationSize : state.settings.consolidationSize;
  return clampInt(value, USER_CONSOLIDATION_SIZE_MIN, USER_CONSOLIDATION_SIZE_MAX);
}

export function poolMultiplierOfUser(state: AppState, userId: string): number {
  const user = userOf(state, userId);
  const value = user !== undefined && user.poolMultiplier !== undefined
    ? user.poolMultiplier : state.settings.poolMultiplier;
  if (value === undefined) {
    return USER_POOL_MULTIPLIER_DEFAULT;
  }
  return clampInt(value, USER_POOL_MULTIPLIER_MIN, USER_POOL_MULTIPLIER_MAX);
}

// 「即将毕业」阈值：与 logic/Score 的 clampNearingProgress 同口径，越界夹到 50–99
export function nearingProgressOfUser(state: AppState, userId: string): number {
  const user = userOf(state, userId);
  const value = user !== undefined && user.nearingProgress !== undefined
    ? user.nearingProgress : state.settings.nearingProgress;
  if (value === undefined) {
    return USER_NEARING_PROGRESS_DEFAULT;
  }
  if (!(value >= USER_NEARING_PROGRESS_MIN)) {
    return USER_NEARING_PROGRESS_MIN;
  }
  if (value > USER_NEARING_PROGRESS_MAX) {
    return USER_NEARING_PROGRESS_MAX;
  }
  return Math.floor(value);
}

export function refillSpotPercentOfUser(state: AppState, userId: string): number {
  const user = userOf(state, userId);
  const value = user !== undefined && user.refillSpotPercent !== undefined
    ? user.refillSpotPercent : state.settings.refillSpotPercent;
  if (value === undefined) {
    return USER_REFILL_SPOT_DEFAULT;
  }
  return clampInt(value, USER_REFILL_SPOT_MIN, USER_REFILL_SPOT_MAX);
}

// ── 隐藏题型按用户存 ──────────────────────────────────────
// 用户自己设过（数组，允许空数组表示一个都没隐藏）就用用户值，
// 未设置（undefined，落库为空串）时回退 state.disabledQuizTypes 作为设备级默认。
// 两种分支都返回副本：调用方常把结果当可变数组用（如 withShadowDisabled 的追加），
// 返回内部引用会让隐藏题型被就地改坏。
export function disabledQuizTypesOf(state: AppState, userId: string): string[] {
  const user = userOf(state, userId);
  if (user !== undefined && user.disabledQuizTypes !== undefined) {
    return user.disabledQuizTypes.slice();
  }
  return state.disabledQuizTypes.slice();
}

export interface Unit {
  id: string;
  title: string;
  words: string[];
}

export interface Library {
  id: string;
  userId: string;
  name: string;
  units: Unit[];
}

export interface DayState {
  key: string;
  userId: string;
  date: string;
  // 兼容旧数据：历史完成次数，用于连续天数与周/月统计
  sessions: number;
  // 今日已完成的总轮次（普通轮 + 巩固），仅用于统计
  rounds: number;
  // 今日已完成的普通轮次，受每日上限约束
  studyRounds: number;
  newIntroduced: number;
  // 当天选中的音标集合（每天第一次 beginDay 时随机确定）
  phonemes: string[];
  // 当天实际排进普通轮的音标，次日据此结算 study_days
  phonemesShown: string[];
  // 该日音标集合是否已参与学习天数结算
  phonemesSettled: number;
  // 当天固定学习池：第一次进入当天时生成，当天不再变（词与音标分开存）
  poolWords?: string[];
  poolPhonemes?: string[];
  // 1 表示池子已生成；音标池与词池都空时需要它区分「没生成」与「生成后为空」
  poolReady?: number;
  // 当天各题型的完成量，格式 "audio:5;spelling:2"。
  // 结算会把 day_score 的 correct/wrong 清零，结算页只能从这里读今日累计。
  typeVolumes?: string;
}

// 未毕业词的队列状态
export interface ItemState {
  userId: string;
  wordKey: string;
  // 有题型结算通过的自然日天数，同一天只算一次
  passDays: number;
  lastPassDay: string;
  // 连续「没答对」的完整天数：答对清零。衰减靠它实现「宽容一天」
  noPassStreak?: number;
  // 被排进普通轮的次数；答错不加
  showCount: number;
  lastAt: number;
  // 首次被排进学习的自然日，用于新词定额与第 2 轮复现
  createdDay: string;
  // 出错净计数：错 +1、对 −1，连续答对 3 次清零
  errorCount: number;
  // 连续答对次数，达到 3 时清零 errorCount
  correctStreak: number;
  // 累计答对次数：连对清零不影响，毕业 / 降级 / 重置时归零
  correctCount: number;
  // 连续答错次数：满 3 时清空累计答对数
  wrongStreak: number;
  // 普通轮的成功/失败轮次（轮净分 > 0 记成功），只增不减；旧数据缺失按 0
  roundSuccess?: number;
  roundFail?: number;
  // 最近一次执行天数衰减的自然日，保证同一自然日只说一次
  lastDecayDay?: string;
  // 当天已练次数（含不计轮次的练习）；跨天归零
  dayPracticeDay?: string;
  dayPracticeCount?: number;
  // 当天已经计过的那一次练习（普通轮记轮次、不计轮次的练习记会话起始时刻），
  // 同一次练习里多次作答只算一次
  dayPracticeMark?: number;
  // 本轮学习起点：退化为新词后清空，下次练习重新起算
  learnStartDay?: string;
  // 当日轮计数：本词今天被排进几轮、赢几轮、输几轮，以及上一轮是否失败（补考依据）
  dayRoundDay?: string;
  dayRoundCount?: number;
  dayRoundsWon?: number;
  dayRoundsLost?: number;
  dayLastRoundFailed?: number;
  // 毕业分数：答对加分、答错扣分，夹在 [-100, 100]；达到 100 毕业，跌到 -100 降级
  graduationScore?: number;
  // 是否新词：建行时为 1，首次作答后置 0
  isNew?: number;
}

// （词，题型）粒度的积分与通过记录
export interface TypeScore {
  userId: string;
  wordKey: string;
  type: string;
  score: number;
  // 首次通过的自然日；空串表示尚未通过
  passDay: string;
  passCount: number;
  // 素材不足的连续降级次数，累计到 3 记 N/A
  fallbackCount: number;
  // 最近一次答对的自然日：组卡据此判断「今天所有题型是否都答对」
  lastPassDay: string;
  // 入池以来的作答次数（含答错、重试）；进池时清零，出池前一直累加，结算页按它统计
  practiceCount?: number;
}

// 毕业表：graduated 为 0 表示题型已齐但未满 3 天（待满日）
export interface GraduatedWord {
  userId: string;
  wordKey: string;
  graduated: number;
  fiveTypesDoneAt: number;
  graduatedAt: number;
  // 抽查次数：等于 graduateCount - 2（首次毕业为 0 次）
  checkCount: number;
  lastCheckAt: number;
  lastCheckType: string;
  // 旧版补考标记，保留字段兼容旧存档；新流程不再使用
  pendingRecheck: number;
  failCount: number;
  // 抽查/补考的出错净计数，与 ItemState 同规则；降级时清零
  errorCount: number;
  correctStreak: number;
  correctCount: number;
  wrongStreak: number;
  // 毕业等级：首次毕业置 2，每重新毕业 +1、降级 -1；到 5 退役，减到 0 回炉重学
  graduateCount?: number;
  // 当日练次：今天在练习里出现过几次（与 ItemState 同一口径）
  dayPracticeDay?: string;
  dayPracticeCount?: number;
  dayPracticeMark?: number;
  // 抽查循环分数：毕业与重新毕业时归 0，答对加、答错减，满 100 重新毕业，跌到 -100 降级
  graduationScore?: number;
  // 最近一次作答时间：记录页按它倒序排列，与抽查冷却用的 lastCheckAt 互不影响
  lastAt?: number;
}

export interface PhonemeState {
  userId: string;
  symbol: string;
  score: number;
  showCount: number;
  lastAt: number;
  // 1 对 / 0 错 / -1 未作答
  lastResult: number;
  // 出错净计数，与 ItemState 同规则
  errorCount: number;
  correctStreak: number;
  // 累计答对次数
  correctCount: number;
  // 连续答错次数：满 3 时清空累计答对数
  wrongStreak: number;
  // 已计入的学习天数（0–65535 循环），选题时数值小的优先
  studyDays: number;
  // 当日轮计数：今天被排进几轮普通轮，用于「同一音标一天最多两轮」与真实进度
  dayRoundDay?: string;
  dayRoundCount?: number;
  // 当日练次：今天在练习里出现过几次（与词同一口径）
  dayPracticeDay?: string;
  dayPracticeCount?: number;
  // 当天已经计过的那一次练习，同一次练习里多次作答只算一次
  dayPracticeMark?: number;
}

// 当日逐次作答暂记；日终结算后 settled 置 1
export interface DayScore {
  userId: string;
  day: string;
  // 目前只有 word；音标即时生效，不落此表
  kind: string;
  itemKey: string;
  type: string;
  correct: number;
  wrong: number;
  settled: number;
  // 属于当天第几个普通轮：轮末按它聚合出「成功/失败轮次」；旧数据缺失按 0
  roundIndex?: number;
}

// 巩固包条目：冻结题型与来源，恢复会话时不再随机重建
export interface ConsolidationItem {
  kind: ItemKind;
  key: string;
  type: string;
}

// 短时巩固链：按用户隔离，存 app_meta 的 consolidation:<userId>
export interface ConsolidationChain {
  userId: string;
  day: string;
  roundEndAt: number;
  // waiting5 | waiting30 | done | expired
  stage: string;
  pack: ConsolidationItem[];
  // 第一次巩固完成时间，0 表示未完成
  firstDoneAt: number;
  // 所属学习轮次：每一轮都有自己的巩固链，同一轮重复调用时才复用
  roundIndex?: number;
  // 窗口内点「开始巩固」的时间；已开始后即使晚完成也不再判超时
  firstStartedAt?: number;
  secondStartedAt?: number;
  // 已发布的系统通知 id（锁屏可见）；0 或未定义表示没有待发的通知
  firstReminderId?: number;
  secondReminderId?: number;
}

export interface Cursor {
  userId: string;
  libraryId: string;
  unitId: string;
  updatedAt: number;
}

export interface Settings {
  wordsPerSession: number;
  maxSessionsPerDay: number;
  // 巩固范围：'full' 整轮全量 / 'sample' 抽查固定数量
  consolidationMode: string;
  // 抽查数量，4–12；仅 sample 模式生效
  consolidationSize: number;
  uiLanguage: string;
  studyMode: string;
  ipaAccent: string;
  // 卡片释义是否显示中文；关闭时全部显示英文
  showMeaningCn: boolean;
  // 卡片上的标签、按钮与提示是否跟随界面语言；关闭时固定英文，不影响释义语言
  cardFollowUiLanguage?: boolean;
  // 学习卡打开时音标与单词（含短语）默认拆成色块；关闭时点击才打散
  studyIpaExpanded?: boolean;
  // 学习卡打开时默认展开释义；关闭时释义区显示占位提示，点一下才展开
  studyMeaningExpanded?: boolean;
  // 学习池容量 = 每轮词数 × 倍率（3–12）
  poolMultiplier?: number;
  // 「即将毕业」的毕业分阈值（50–99）：达到这个百分比的词组卡时优先回收
  nearingProgress?: number;
  // 卡位不足时池子补位的抽查占比（10–90，步 10）：剩余空位按「抽查 : 新词」= 该值 : (100 − 该值) 分
  refillSpotPercent?: number;
  // 旧开关年代的取值：'new' | 'graduated'，只在迁移到 refillSpotPercent 时读，不再写入
  refillPreference?: string;
  // 打开学习卡时自动发声
  autoSpeakOnCard: boolean;
  // 每日学习提醒
  reminderEnabled: boolean;
  reminderHour: number;
  reminderMinute: number;
  // 已发布到系统的提醒 id，0 表示没有
  reminderId: number;
  // PIN 保护范围
  pinSettings: boolean;
  pinDelete: boolean;
  pinReset: boolean;
  // 总开关：开启后所有 PIN 门禁一律放行（家长自己用时免输密码）
  pinDisabled: boolean;
  // 在线查词来源：youdao（有道）/ cambridge（剑桥）/ custom（自定义地址）
  lookupSource: string;
  // 在线查词地址模板，用 {word} 作为单词占位符
  lookupUrl: string;
  // 用户显式登记的自建查词域名，逗号分隔；内置有道域名始终允许
  lookupHosts: string;
  // 跟读总开关：关闭后所有跟读入口与题型都不生效，默认开启
  shadowEnabled?: boolean;
  // 点「编辑此词条」是否直接开搜索弹窗；关着时只把词放进词条规范队列，默认关闭
  editEntrySearch?: boolean;
  // 已同意的隐私政策版本；缺省或小于当前版本时，启动会先弹同意门
  privacyConsentVersion?: number;
}

// 手动加进「词条规范」的待办：学习卡上点「编辑此词条」时排队，用户在规范页自己处理
export interface SpecQueueItem {
  word: string;
  addedAt: number;
  // 'auto' = 构建期机翻清单自动排入（待润色）；缺省/ 'user' = 用户自己排入
  source?: string;
}

// 应用内消息：不再按时间清除，只在完成/解决时删除，另有条数上限兜底
export interface AppMessage {
  id: string;
  // review / backup / progress / consolidation-done / result / error；
  // 短时巩固提醒是 consolidation|<日期>|<轮次>，详见 logic/Consolidation
  kind: string;
  // 消息归属的学习者：提醒去重与清理都按人分，空串表示与账号无关（如自动上报的异常）
  userId: string;
  title: string;
  body: string;
  createdAt: number;
  read: boolean;
}

// 自然拼读的独立分数：不参与毕业、不进今日池，只服务拼读页的进度条与练习
// 答对 +10、答错 -10，夹在 -100 ~ 100 之间
export interface PhonicsScore {
  userId: string;
  wordKey: string;
  score: number;
  updatedAt: number;
}

export interface AppState {
  version: number;
  users: UserProfile[];
  dictionary: DictEntry[];
  // 对内置词条的本地修改，启动合并时覆盖随包数据
  dictionaryEdits: DictEntry[];
  // 已在「待整理」列表确认编辑过的词，不再出现在列表里
  cleanupDone: string[];
  // 人工确认过音标的词：学习卡上持续显示「已规范」
  ipaReviewed: string[];
  // 校准页里跳过的词：用户选择"跳过"后从待校准列表里移除，可在「已跳过」过滤里找回
  calibrateSkipped: string[];
  // 音标无法修正、暂停参与抽卡的词：学习卡上显示「·冻结」
  frozenWords: string[];
  // 手动排进「词条规范」的词，按加入时间倒序展示，处理完移除
  specQueue: SpecQueueItem[];
  // 已经并入过哪一版「机翻待润色」清单（空串 = 从未并入），避免润色完又被重新塞回来
  specSeed: string;
  libraries: Library[];
  itemStates: ItemState[];
  typeScores: TypeScore[];
  graduatedWords: GraduatedWord[];
  phonemeStates: PhonemeState[];
  dayScores: DayScore[];
  days: DayState[];
  // 短时巩固链，按用户各一条
  consolidation: ConsolidationChain[];
  // 每轮学过的条目，按轮次回看用
  roundLogs: RoundLog[];
  cursors: Cursor[];
  settings: Settings;
  activeUserId: string;
  parentPin: string;
  // 最近一次导出备份的时间，0 表示从未备份
  lastBackupAt: number;
  // 导入或恢复后有新数据，提示用户导出一次备份
  dirtySinceBackup: boolean;
  // 最近一次成功写盘的时间戳，用于启动时比较 JSON 存档与数据库哪份更新
  lastSavedAt: number;
  // 已经提示过的里程碑，格式 userId|type|value
  milestones: string[];
  // 应用内消息（不按时间过期，见 MessageCenter.MESSAGE_KEEP_LIMIT）
  messages: AppMessage[];
  // 未完成学习/练习的内容快照（JSON）：同一自然日内重新进入沿用同一批内容，进度从头
  sessionSnapshot: string;
  quizSnapshot: string;
  // 学完但尚未开始练习的待练内容，避免进程退出后练习换成另一批词
  practiceSnapshot: string;
  // 管理模式里关闭的题型，落库为 app_meta 的逗号分隔字符串
  disabledQuizTypes: string[];
  // 每个题型的单次分值（1–99），缺省取默认值；落库为 app_meta 的 JSON
  quizPoints: Record<string, number>;
  // 当天已计数的轮次键（含用户与日期前缀），跨日自动清理
  countedRounds: string[];
  // 自然拼读的独立分数（不参与毕业）
  phonicsScores: PhonicsScore[];
}

export interface SessionCard {
  kind: ItemKind;
  key: string;
  word: string;
  ipa: string;
  pos: string;
  meaning: string;
}

export interface Session {
  userId: string;
  mode: string;
  cards: SessionCard[];
  index: number;
  revealed: boolean;
  results: number[];
  startedAt: number;
}

export interface QuizQuestion {
  kind: ItemKind;
  type: string;
  key: string;
  prompt: string;
  hint: string;
  options: string[];
  correctIndex: number;
  // 字母填空：'_' 表示待填位置，其余字符（含空格、连字符、撇号）原样显示
  maskedWord?: string;
  // 与 options 等长：每个选项对应的音标
  optionSymbols?: string[];
  // 与 maskedWord 等长：固定字符对应的音标，'#' 表示这串字母不发音
  maskSymbols?: string[];
  // 看音标选词：题干里的那个音标符号，用于着色与播放录音
  phoneme?: string;
}

// 一道练习题；答错后按原题型重新入队，最多出现三次
export interface QuizItem {
  question: QuizQuestion;
  attempts: number;
  // 1 表示首次答对，0 表示首次答错，-1 表示还没作答
  firstTry: number;
  resolved: boolean;
  // 跟读题因麦克风不可用等原因跳过：不写分数与练次
  skipped?: boolean;
}

export interface QuizSession {
  userId: string;
  items: QuizItem[];
  index: number;
  answered: boolean;
  picked: number;
  typed: string;
  // 答错后正在展示学习卡复习，复习完再继续
  reviewing: QuizItem | null;
  // 本轮是否已经计入今日轮次，避免重复计数
  roundDone: boolean;
  // 快捷复习：临时队列，不计入每日轮次
  noRound: boolean;
  // 是否计入当日得分；弱项练习这类「轮次外的练习」不计分，但仍保留轮次类界面文案
  scored?: boolean;
  startedAt: number;
  // 主练习才写内容快照；弱项/快捷复习每次重新出题
  resumable?: boolean;
  // 本轮序号（当天第几个普通轮，从 1 开始）与类型 normal / consolidation
  roundIndex?: number;
  roundKind?: string;
  // 所属巩固链的日期。结算时按它回链，不能从 startedAt 反推：
  // 链属于学习轮结束那天，而练习可能跨零点才开始
  chainDay?: string;
  // 本次练习的唯一标记：同一次练习里同一个词只计一次每日练次
  practiceMark?: number;
}

export interface PlanResult {
  cards: SessionCard[];
  reason: string;
}

export interface QuizPlan {
  questions: QuizQuestion[];
  reason: string;
}

export interface CardTarget {
  kind: ItemKind;
  key: string;
}

// 一轮学习/练习的条目快照：记录页按时间倒排展示，并作为卡片组的顺序
// 同时存进数据库供重启后回看；纯内存字段

export interface RoundLog {
  id: string;
  userId: string;
  startedAt: number;
  items: CardTarget[];
}

export const REASON_NONE = '';
export const REASON_NO_USER = 'no-user';
export const REASON_NO_LIBRARY = 'no-library';
export const REASON_ALL_DONE = 'all-done';
export const REASON_DAY_DONE = 'day-done';
export const REASON_ROUNDS_DONE = 'rounds-done';
export const REASON_NO_CARDS = 'no-cards';
export const REASON_NO_LEARNED = 'no-learned';

export function defaultSettings(): Settings {
  return {
    wordsPerSession: 12,
    maxSessionsPerDay: 24,
    consolidationMode: 'full',
    consolidationSize: 6,
    uiLanguage: 'zh',
    studyMode: 'mixed',
    ipaAccent: 'us',
    showMeaningCn: true,
    cardFollowUiLanguage: true,
    studyIpaExpanded: false,
    studyMeaningExpanded: false,
    poolMultiplier: 10,
    nearingProgress: 80,
    refillSpotPercent: 60,
    autoSpeakOnCard: true,
    reminderEnabled: false,
    reminderHour: 19,
    reminderMinute: 0,
    reminderId: 0,
    pinSettings: true,
    pinDelete: true,
    pinReset: true,
    pinDisabled: false,
    lookupSource: 'youdao',
    lookupUrl: 'https://dict.youdao.com/jsonapi?q={word}',
    lookupHosts: '',
    shadowEnabled: false,
    editEntrySearch: true
  };
}

// Settings 是扁平结构，浅拷贝即隔离；对外暴露活引用会让视图绕过 updateSettings 改写状态
export function copySettings(source: Settings): Settings {
  return {
    wordsPerSession: source.wordsPerSession,
    maxSessionsPerDay: source.maxSessionsPerDay,
    consolidationMode: source.consolidationMode,
    consolidationSize: source.consolidationSize,
    uiLanguage: source.uiLanguage,
    studyMode: source.studyMode,
    ipaAccent: source.ipaAccent,
    showMeaningCn: source.showMeaningCn,
    cardFollowUiLanguage: source.cardFollowUiLanguage !== false,
    studyIpaExpanded: source.studyIpaExpanded === true,
    studyMeaningExpanded: source.studyMeaningExpanded === true,
    poolMultiplier: source.poolMultiplier,
    refillSpotPercent: source.refillSpotPercent,
    refillPreference: source.refillPreference,
    autoSpeakOnCard: source.autoSpeakOnCard,
    reminderEnabled: source.reminderEnabled,
    reminderHour: source.reminderHour,
    reminderMinute: source.reminderMinute,
    reminderId: source.reminderId,
    pinSettings: source.pinSettings,
    pinDelete: source.pinDelete,
    pinReset: source.pinReset,
    pinDisabled: source.pinDisabled,
    lookupSource: source.lookupSource === undefined ? 'youdao' : source.lookupSource,
    lookupUrl: source.lookupUrl,
    lookupHosts: source.lookupHosts,
    shadowEnabled: source.shadowEnabled !== false,
    editEntrySearch: source.editEntrySearch === true,
    nearingProgress: source.nearingProgress,
    privacyConsentVersion: source.privacyConsentVersion
  };
}

export function createEmptyState(): AppState {
  return {
    version: 1,
    users: [],
    dictionary: [],
    dictionaryEdits: [],
    cleanupDone: [],
    ipaReviewed: [],
    calibrateSkipped: [],
    frozenWords: [],
    specQueue: [],
    specSeed: '',
    libraries: [],
    itemStates: [],
    typeScores: [],
    graduatedWords: [],
    phonemeStates: [],
    dayScores: [],
    days: [],
    consolidation: [],
    roundLogs: [],
    cursors: [],
    settings: defaultSettings(),
    activeUserId: '',
    parentPin: DEFAULT_PARENT_PIN,
    lastBackupAt: 0,
    dirtySinceBackup: false,
    lastSavedAt: 0,
    milestones: [],
    messages: [],
    sessionSnapshot: '',
    quizSnapshot: '',
    practiceSnapshot: '',
    disabledQuizTypes: [],
    quizPoints: {},
    countedRounds: [],
    phonicsScores: []
  };
}

// 词条规范化的单一事实来源：
//   1) trim 两端空白；
//   2) 把短语/句子里连续多个空格压成一个空格（tab、换行也算空白）；
//   3) 转小写——所有单词短语在系统里都按小写处理。
// 显示与查找都走这里，避免出现「Acid Rain」「acid  rain」「acid rain」三条词条。
export function normWord(word: string): string {
  return word.replace(/\s+/g, ' ').trim().toLowerCase();
}

export function todayKey(): string {
  const d = new Date();
  const m = d.getMonth() + 1;
  const day = d.getDate();
  const mm = m < 10 ? `0${m}` : `${m}`;
  const dd = day < 10 ? `0${day}` : `${day}`;
  return `${d.getFullYear()}-${mm}-${dd}`;
}

export function newId(prefix: string): string {
  return `${prefix}_${Date.now().toString(36)}_${Math.floor(Math.random() * 100000).toString(36)}`;
}

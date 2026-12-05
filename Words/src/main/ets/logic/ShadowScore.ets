import { SHADOW_FAIR, SHADOW_GOOD, SHADOW_POOR } from './Score';
import { ipaPhonemes } from '../data/PhonemeData';

// 录音自动评分：只判「这次有没有正常开口念完」，不评估发音准度。
// 平台没有英文 ASR、也没有发音评测 API（API 26.0.1），本地能拿到的只有
// 语音段时长、静音分布、峰值与削波比例，所以自动分是「有效作答分」。
//
// 随包 82 条词音实测全是 1.1–1.3 秒（与音素数无关，r^2=0.03），
// 是带首尾静音的整段录音，不能用来标定期望时长，因此期望时长按音素数估算。

// 无效原因码：出这些时不给自动档位，一律回落人工自评
export const SHADOW_CODE_OK: string = 'ok';
export const SHADOW_CODE_SILENT: string = 'silent';
export const SHADOW_CODE_QUIET: string = 'quiet';
export const SHADOW_CODE_CLIPPED: string = 'clipped';
export const SHADOW_CODE_SHORT: string = 'short';
export const SHADOW_CODE_UNREADABLE: string = 'unreadable';

export const SCORE_SAMPLE_RATE: number = 16000;
export const SCORE_FRAME_MS: number = 20;
export const SCORE_HOP_MS: number = 10;
const FRAME_SAMPLES: number = SCORE_SAMPLE_RATE / 1000 * SCORE_FRAME_MS;
const HOP_SAMPLES: number = SCORE_SAMPLE_RATE / 1000 * SCORE_HOP_MS;

// 峰值低于该值说明几乎没信号（麦克风没开、被静音）
export const SCORE_PEAK_DEAD_DBFS: number = -60;
// 峰值低于该值判「音量过低」，不拿孩子的分替设备背锅
export const SCORE_PEAK_MIN_DBFS: number = -40;
// 满幅样本占比超过该值判「削波/太吵」
export const SCORE_CLIP_RATIO_MAX: number = 0.01;
// 语音帧总时长低于该值视为没说话（30ms 的爆破是噪声不是词）
export const SCORE_SPEECH_MIN_MS: number = 150;
// 首个与最后一个语音帧之间的最长静音超过该值判「差」（中途停顿太久）
export const SCORE_GAP_MAX_MS: number = 1200;
// 语音时长 / 期望时长的分档线
export const SCORE_RATIO_LOW: number = 0.6;
export const SCORE_RATIO_HIGH: number = 1.4;
// 差档的绝对下限：极短词不能因为期望值小而放宽
export const SCORE_SHORT_FLOOR_MS: number = 200;
// 期望语音时长：音素数 × 单音素时长 + 起音开销
export const SCORE_EXPECT_BASE_MS: number = 240;
export const SCORE_EXPECT_PER_PHONEME_MS: number = 95;
export const SCORE_EXPECT_MIN_MS: number = 350;
export const SCORE_EXPECT_MAX_MS: number = 1800;
// 音标卡不产出档位，只用这条期望值判断「有没有出声」
export const SCORE_PHONEME_EXPECT_MS: number = 300;

export interface ShadowAnalysis {
  // false = 录音不可用（拿不到可信的语音），必须自评
  valid: boolean;
  code: string;
  // 自动档位；音标跟读与无效录音都是空串
  grade: string;
  speechMs: number;
  spanMs: number;
  maxGapMs: number;
  peakDb: number;
  clipRatio: number;
}

function emptyAnalysis(code: string): ShadowAnalysis {
  return {
    valid: false,
    code: code,
    grade: '',
    speechMs: 0,
    spanMs: 0,
    maxGapMs: 0,
    peakDb: 0,
    clipRatio: 0
  };
}

function readTag(view: DataView, offset: number): string {
  let tag = '';
  for (let i = 0; i < 4; i++) {
    tag += String.fromCharCode(view.getUint8(offset + i));
  }
  return tag;
}

// 录音器写出的是 44 字节头的标准 PCM WAV；这里按块扫描找 data，不假设头长度
export function parseWavPcm(buffer: ArrayBuffer): Int16Array | null {
  if (buffer.byteLength < 44) {
    return null;
  }
  const view = new DataView(buffer);
  if (readTag(view, 0) !== 'RIFF' || readTag(view, 8) !== 'WAVE') {
    return null;
  }
  let offset = 12;
  let dataOffset = -1;
  let dataSize = 0;
  while (offset + 8 <= buffer.byteLength) {
    const id = readTag(view, offset);
    const size = view.getUint32(offset + 4, true);
    if (id === 'data') {
      dataOffset = offset + 8;
      dataSize = size;
      break;
    }
    offset += 8 + size + size % 2;
  }
  if (dataOffset < 0 || dataOffset >= buffer.byteLength) {
    return null;
  }
  const available = Math.min(dataSize, buffer.byteLength - dataOffset);
  const count = Math.floor(available / 2);
  if (count <= 0) {
    return null;
  }
  const samples = new Int16Array(count);
  for (let i = 0; i < count; i++) {
    samples[i] = view.getInt16(dataOffset + i * 2, true);
  }
  return samples;
}

export function expectedSpeechMs(phonemeCount: number): number {
  const count = phonemeCount > 0 ? phonemeCount : 3;
  const value = SCORE_EXPECT_BASE_MS + SCORE_EXPECT_PER_PHONEME_MS * count;
  return Math.min(SCORE_EXPECT_MAX_MS, Math.max(SCORE_EXPECT_MIN_MS, value));
}

// 音素数取 IPA 切分结果；IPA 为空时按元音字母组（音节）估，一个音节两个音素
export function phonemeCountForWord(ipa: string, word: string): number {
  const list = ipaPhonemes(ipa);
  if (list.length > 0) {
    return list.length;
  }
  const groups = word.toLowerCase().match(/[aeiouy]+/g);
  if (groups === null) {
    return Math.max(2, Math.ceil(word.length / 2));
  }
  return Math.max(2, groups.length * 2);
}

function dbfsOf(rms: number): number {
  if (rms <= 0) {
    return SCORE_PEAK_DEAD_DBFS - 20;
  }
  return 20 * (Math.log(rms) / Math.LN10);
}

function frameRms(samples: Int16Array, start: number): number {
  const end = Math.min(samples.length, start + FRAME_SAMPLES);
  if (end <= start) {
    return 0;
  }
  let sum = 0;
  for (let i = start; i < end; i++) {
    const value = samples[i] / 32768;
    sum += value * value;
  }
  return Math.sqrt(sum / (end - start));
}

// 以最低 10 分位帧能量为噪声底，两倍（约 +6dB）作为语音门限，最低不低于 -45 dBFS
function speechThreshold(frames: number[]): number {
  const sorted = frames.slice();
  sorted.sort((a: number, b: number) => a - b);
  const index = Math.min(sorted.length - 1, Math.floor(sorted.length * 0.1));
  const floor = sorted[index] * 2;
  const hard = Math.pow(10, -45 / 20);
  return Math.max(floor, hard);
}

export function analyzeShadow(samples: Int16Array, expectedMs: number,
  produceGrade: boolean): ShadowAnalysis {
  if (samples.length === 0) {
    return emptyAnalysis(SHADOW_CODE_SILENT);
  }
  let peak = 0;
  let clipped = 0;
  for (let i = 0; i < samples.length; i++) {
    const value = Math.abs(samples[i]);
    if (value > peak) {
      peak = value;
    }
    if (value >= 32760) {
      clipped += 1;
    }
  }
  const peakDb = dbfsOf(peak / 32768);
  const clipRatio = clipped / samples.length;
  if (peakDb <= SCORE_PEAK_DEAD_DBFS) {
    return emptyAnalysis(SHADOW_CODE_SILENT);
  }
  if (peakDb < SCORE_PEAK_MIN_DBFS) {
    return emptyAnalysis(SHADOW_CODE_QUIET);
  }
  if (clipRatio > SCORE_CLIP_RATIO_MAX) {
    return emptyAnalysis(SHADOW_CODE_CLIPPED);
  }

  const frames: number[] = [];
  for (let start = 0; start + FRAME_SAMPLES <= samples.length; start += HOP_SAMPLES) {
    frames.push(frameRms(samples, start));
  }
  if (frames.length === 0) {
    return emptyAnalysis(SHADOW_CODE_SHORT);
  }
  const threshold = speechThreshold(frames);
  let speechFrames = 0;
  let first = -1;
  let last = -1;
  let gap = 0;
  let maxGap = 0;
  for (let i = 0; i < frames.length; i++) {
    if (frames[i] >= threshold) {
      speechFrames += 1;
      if (first < 0) {
        first = i;
      } else if (i - last - 1 > gap) {
        gap = i - last - 1;
      }
      last = i;
    }
  }
  if (first < 0) {
    return emptyAnalysis(SHADOW_CODE_SILENT);
  }
  maxGap = gap * SCORE_HOP_MS;
  const speechMs = speechFrames * SCORE_HOP_MS;
  const spanMs = (last - first) * SCORE_HOP_MS + SCORE_FRAME_MS;
  const result: ShadowAnalysis = {
    valid: true,
    code: SHADOW_CODE_OK,
    grade: '',
    speechMs: speechMs,
    spanMs: spanMs,
    maxGapMs: maxGap,
    peakDb: Math.round(peakDb),
    clipRatio: clipRatio
  };
  if (speechMs < SCORE_SPEECH_MIN_MS) {
    result.valid = false;
    result.code = SHADOW_CODE_SHORT;
    return result;
  }
  if (!produceGrade) {
    return result;
  }
  if (maxGap > SCORE_GAP_MAX_MS) {
    result.grade = SHADOW_POOR;
    return result;
  }
  const floor = Math.max(expectedMs * SCORE_RATIO_LOW, SCORE_SHORT_FLOOR_MS);
  if (speechMs < floor) {
    result.grade = SHADOW_POOR;
    return result;
  }
  result.grade = speechMs > expectedMs * SCORE_RATIO_HIGH ? SHADOW_FAIR : SHADOW_GOOD;
  return result;
}

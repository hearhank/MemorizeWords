import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { accentOf } from '../model/Models';

// 单词「真人发音」缓存：与 scripts/fetch-word-audio.py、julebu 页面同源，
// 走 dict.youdao.com/dictvoice，type=1 英音、type=2 美音，无需鉴权。
// 系统 TTS 对个别词读不准（例如 now 读成 no），下载一次后本机优先播放这份录音。
const BASE = 'https://dict.youdao.com/dictvoice';
const DIR = 'word-audio';
const MAX_BYTES = 512 * 1024;

export function youdaoAudioUrl(word: string, accent: string): string {
  const type = accent === 'uk' ? '1' : '2';
  return `${BASE}?type=${type}&audio=${encodeURIComponent(word.trim())}`;
}

// 单词可能带空格或引号，文件名直接用单词或短语本身：
// 小写、去掉两端空格、中间空格保留，反查时由单词现算路径，不需要额外索引。
// 只把文件系统不接受的字符换成下划线（斜杠会让文件落到子目录，问号冒号等导出到 PC 会出问题）。
// 文件名带口音前缀（uk_ / us_）：同一个词两个口音各存一份，切口音不会播到另一口音的录音
export function audioFileName(word: string, accent: string): string {
  const key = word.trim().toLowerCase();
  if (key.length === 0) {
    return '';
  }
  const safe = key.replace(/[\\/:*?"<>|]/g, '_');
  const clipped = safe.length > 100 ? safe.substring(0, 100) : safe;
  return `${accentOf(accent)}_${clipped}.mp3`;
}

function dirPath(context: common.Context): string {
  return `${context.filesDir}/${DIR}`;
}

export function localAudioPath(context: common.Context, word: string, accent: string): string {
  const name = audioFileName(word, accent);
  return name.length === 0 ? '' : `${dirPath(context)}/${name}`;
}

// 旧版无口音前缀的文件名（当时只会下载美式）：仅用于兼容与迁移
function legacyAudioPath(context: common.Context, word: string): string {
  const key = word.trim().toLowerCase();
  if (key.length === 0) {
    return '';
  }
  const safe = key.replace(/[\\/:*?"<>|]/g, '_');
  const clipped = safe.length > 100 ? safe.substring(0, 100) : safe;
  return `${dirPath(context)}/${clipped}.mp3`;
}

// 旧版把文件名算成 FNV-1a 哈希（now -> 28b19af7.mp3），与单词没有任何字面关联：
// 导出时无法对应词条，也看不出是哪个词。现已改成直接用单词命名。
// 下面保留旧算法，仅用于启动时把遗留的哈希文件重命名成新名。
function legacyAudioFileName(word: string): string {
  const key = word.trim().toLowerCase();
  if (key.length === 0) {
    return '';
  }
  let hash = 0x811c9dc5;
  for (let i = 0; i < key.length; i++) {
    hash = hash ^ key.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return `${hash.toString(16)}.mp3`;
}

const LEGACY_NAME_HINT = /^[0-9a-f]{7,8}\.mp3$/;
// 有口音前缀的新文件名：迁移时跳过
const PREFIXED_NAME = /^(uk|us)_.+\.mp3$/;

// 把旧命名（哈希名 / 无口音前缀的「单词.mp3」）重命名成 us_单词.mp3。
// 旧版只有美式，所以无前缀的文件一律按美式归属。返回重命名的文件数。
export function migrateLegacyAudioNames(context: common.Context, words: string[]): number {
  const dir = dirPath(context);
  let names: string[] = [];
  try {
    names = fs.listFileSync(dir);
  } catch (error) {
    return 0;
  }
  const byLegacy = new Map<string, string>();
  const byPlain = new Map<string, string>();
  for (const word of words) {
    const legacy = legacyAudioFileName(word);
    if (legacy.length > 0 && !byLegacy.has(legacy)) {
      byLegacy.set(legacy, word);
    }
    const plain = legacyAudioPath(context, word);
    if (plain.length > 0 && !byPlain.has(plain)) {
      byPlain.set(plain, word);
    }
  }
  let moved = 0;
  for (const name of names) {
    if (PREFIXED_NAME.test(name)) {
      continue;
    }
    const path = `${dir}/${name}`;
    let word: string | undefined = undefined;
    if (LEGACY_NAME_HINT.test(name)) {
      word = byLegacy.get(name);
    } else {
      word = byPlain.get(path);
    }
    if (word === undefined) {
      continue;
    }
    const target = localAudioPath(context, word, 'us');
    if (target.length === 0) {
      continue;
    }
    try {
      if (fs.accessSync(target)) {
        // 新名已经存在：旧文件是重复的，直接删掉
        fs.unlinkSync(path);
        continue;
      }
      fs.renameSync(path, target);
      moved += 1;
    } catch (error) {
      // 改不动就留着，不影响播放（下次下载会写新名）
    }
  }
  return moved;
}

// 实际可播放的录音文件：先看带口音前缀的；美式再兼容旧版无前缀文件
export function existingAudioPath(context: common.Context, word: string, accent: string): string {
  const path = localAudioPath(context, word, accent);
  if (path.length > 0) {
    try {
      if (fs.accessSync(path)) {
        return path;
      }
    } catch (error) {
      // 继续看旧文件
    }
  }
  if (accentOf(accent) === 'us') {
    const legacy = legacyAudioPath(context, word);
    try {
      if (legacy.length > 0 && fs.accessSync(legacy)) {
        return legacy;
      }
    } catch (error) {
      // 没有旧文件
    }
  }
  return '';
}

export function hasLocalAudio(context: common.Context, word: string, accent: string): boolean {
  return existingAudioPath(context, word, accent).length > 0;
}

// 删除该词的全部录音（含两个口音与旧版无前缀文件）
// 删除本机录音：给了 accent 只删该口音（美式顺带清掉旧的无前缀文件），不给则两个口音一起删
export function removeLocalAudio(context: common.Context, word: string, accent?: string): void {
  const paths: string[] = [];
  if (accent === 'uk' || accent === 'us') {
    paths.push(localAudioPath(context, word, accent));
    if (accent === 'us') {
      paths.push(legacyAudioPath(context, word));
    }
  } else {
    paths.push(localAudioPath(context, word, 'uk'));
    paths.push(localAudioPath(context, word, 'us'));
    paths.push(legacyAudioPath(context, word));
  }
  for (const path of paths) {
    if (path.length === 0) {
      continue;
    }
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (error) {
      // 删不掉不影响播放，下次下载会覆盖
    }
  }
}

export async function downloadLocalAudio(context: common.Context, word: string, accent: string): Promise<boolean> {
  const target = localAudioPath(context, word, accent);
  if (target.length === 0) {
    return false;
  }
  const dir = dirPath(context);
  try {
    if (!fs.accessSync(dir)) {
      fs.mkdirSync(dir, true);
    }
  } catch (error) {
    return false;
  }
  const request = http.createHttp();
  try {
    const response = await request.request(youdaoAudioUrl(word, accent), {
      method: http.RequestMethod.GET,
      connectTimeout: 10000,
      readTimeout: 15000,
      maxLimit: MAX_BYTES,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      header: { 'User-Agent': 'Mozilla/5.0' }
    });
    if (response.responseCode !== 200) {
      return false;
    }
    const raw = response.result;
    if (!(raw instanceof ArrayBuffer) || raw.byteLength === 0) {
      return false;
    }
    const file = fs.openSync(target,
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, raw);
    } finally {
      fs.closeSync(file);
    }
    return true;
  } catch (error) {
    return false;
  } finally {
    request.destroy();
  }
}

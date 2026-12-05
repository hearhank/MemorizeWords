import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';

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

// 单词可能带空格或引号，不能直接当文件名，用 FNV-1a 取短哈希
export function audioFileName(word: string): string {
  const key = word.trim().toLowerCase();
  let hash = 0x811c9dc5;
  for (let i = 0; i < key.length; i++) {
    hash = hash ^ key.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return `${hash.toString(16)}.mp3`;
}

function dirPath(context: common.Context): string {
  return `${context.filesDir}/${DIR}`;
}

export function localAudioPath(context: common.Context, word: string): string {
  return `${dirPath(context)}/${audioFileName(word)}`;
}

export function hasLocalAudio(context: common.Context, word: string): boolean {
  try {
    return fs.accessSync(localAudioPath(context, word));
  } catch (error) {
    return false;
  }
}

export function removeLocalAudio(context: common.Context, word: string): void {
  try {
    const path = localAudioPath(context, word);
    if (fs.accessSync(path)) {
      fs.unlinkSync(path);
    }
  } catch (error) {
    // 删不掉不影响播放，下次下载会覆盖
  }
}

export async function downloadLocalAudio(context: common.Context, word: string, accent: string): Promise<boolean> {
  if (word.trim().length === 0) {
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
    const file = fs.openSync(localAudioPath(context, word),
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

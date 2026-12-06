import { DictEntry, normWord } from '../model/Models';

// 校准结果导出：被 SettingsView（全局导出）与 CalibrateView（按级别导出）共用。
// 只负责"把数据序列化成字符串"，文件保存由调用方用 FileService 完成。

// 音频清单项：word 与本机录音文件路径
export interface AudioManifestItem {
  word: string;
  path: string;
}

// 把校准副本（dictionaryEdits）序列化成 pep_dictionary.json 同结构的 JSON 数组。
// 与 merge-calibrated.py 的读取端字段对齐：保留 level/pos/meaning/example 等，
// 附 calibratedFrom（原始内置词）与 normWord 便于匹配合并。
export function buildCalibrationJson(edits: DictEntry[]): string {
  const arr: string[] = [];
  for (const e of edits) {
    const word = normWord(e.word);
    const origin = e.origin !== undefined ? e.origin : '';
    const obj: string = `{
  "word": ${JSON.stringify(e.word)},
  "ipa": ${JSON.stringify(e.ipa)},
  "ipaUs": ${JSON.stringify(e.ipaUs)},
  "phoneticRaw": ${JSON.stringify(e.ipa.replace(/\//g, ''))},
  "pos": ${JSON.stringify(e.pos)},
  "level": ${JSON.stringify(e.level !== undefined && e.level.length > 0 ? e.level : '')},
  "tags": [],
  "meaningCn": ${JSON.stringify(e.meaningCn)},
  "meaning": ${JSON.stringify(e.meaning)},
  "exchange": "",
  "collins": "",
  "oxford": "",
  "bnc": 0,
  "frq": 0,
  "example": ${JSON.stringify(e.example)},
  "builtin": true,
  "calibratedFrom": ${JSON.stringify(origin)},
  "normWord": ${JSON.stringify(word)}
}`;
    arr.push(obj);
  }
  return `[\n${arr.join(',\n')}\n]`;
}

// 音频清单：列出所有给定词条里已下载到本机的录音路径。
// 电脑端 merge-calibrated.py 按此清单把 .mp3 打包进 rawfile/words/。
export function buildAudioManifest(items: AudioManifestItem[]): string {
  const lines: string[] = [];
  for (const item of items) {
    lines.push(`  { "word": ${JSON.stringify(item.word)}, "path": ${JSON.stringify(item.path)} }`);
  }
  return `[\n${lines.join(',\n')}\n]`;
}

// 过滤出"内置词条的校准副本"（origin 非空），排除用户自己新增的词条。
export function calibrationEdits(edits: DictEntry[]): DictEntry[] {
  return edits.filter((e: DictEntry) => e.origin !== undefined && e.origin.length > 0);
}

import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { normWord } from '../model/Models';
import { reportError } from '../common/ErrorReporter';

// 随包词音：只有易混音对比页和音标例词里出现的那批词带录音，
// 其余 6 万词仍走 TTS。清单由 scripts/fetch-word-audio.py 生成。
const MANIFEST_FILE: string = 'words/audio-words.json';

export interface WordAudioRow {
  w: string;
  us: string;
  uk: string;
}

let table: Map<string, WordAudioRow> | null = null;

function ensure(context: common.Context): Map<string, WordAudioRow> {
  if (table !== null) {
    return table;
  }
  const map: Map<string, WordAudioRow> = new Map<string, WordAudioRow>();
  table = map;
  try {
    const bytes = context.resourceManager.getRawFileContentSync(MANIFEST_FILE);
    const text = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(bytes);
    const rows = JSON.parse(text) as WordAudioRow[];
    if (rows !== null && rows !== undefined) {
      for (const row of rows) {
        map.set(row.w, row);
      }
    }
  } catch (error) {
    reportError('word-audio', 'manifest', String(error));
  }
  return map;
}

// 有随包录音返回 rawfile 路径，没有返回空串，调用方退回 TTS
export function wordAudioFile(context: common.Context, word: string, accent: string): string {
  const map = ensure(context);
  const row = map.get(normWord(word));
  if (row === undefined) {
    return '';
  }
  const name = accent === 'us' ? row.us : row.uk;
  return name.length === 0 ? '' : `words/${name}`;
}

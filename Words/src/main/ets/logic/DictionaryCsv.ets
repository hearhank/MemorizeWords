import { DictEntry } from '../model/Models';

export interface DictionaryImportResult {
  added: number;
  skipped: number;
  invalid: number;
}

export const DICTIONARY_CSV_HEADER: string = 'word,ipa,ipaUs,pos,meaning,meaningCn,example';

function escapeCell(value: string): string {
  if (value.includes('"') || value.includes(',') || value.includes('\n') || value.includes('\r')) {
    return `"${value.split('"').join('""')}"`;
  }
  return value;
}

// 导出为带 BOM 的 CSV，Excel 打开中文不乱码
export function toCsv(entries: DictEntry[]): string {
  const lines: string[] = [DICTIONARY_CSV_HEADER];
  for (const entry of entries) {
    const cells: string[] = [
      escapeCell(entry.word),
      escapeCell(entry.ipa),
      escapeCell(entry.ipaUs),
      escapeCell(entry.pos),
      escapeCell(entry.meaning),
      escapeCell(entry.meaningCn),
      escapeCell(entry.example)
    ];
    lines.push(cells.join(','));
  }
  return '\uFEFF' + lines.join('\r\n');
}

// 支持引号包裹、字段内逗号 / 换行、转义双引号
export function parseCsv(text: string): string[][] {
  const source = text.length > 0 && text.charCodeAt(0) === 0xFEFF ? text.substring(1) : text;
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = '';
  let quoted = false;
  for (let i = 0; i < source.length; i++) {
    const ch = source.charAt(i);
    if (quoted) {
      if (ch === '"') {
        if (i + 1 < source.length && source.charAt(i + 1) === '"') {
          cell += '"';
          i += 1;
        } else {
          quoted = false;
        }
      } else {
        cell += ch;
      }
    } else if (ch === '"') {
      quoted = true;
    } else if (ch === ',') {
      row.push(cell);
      cell = '';
    } else if (ch === '\n') {
      row.push(cell);
      cell = '';
      rows.push(row);
      row = [];
    } else if (ch !== '\r') {
      cell += ch;
    }
  }
  if (cell.length > 0 || row.length > 0) {
    row.push(cell);
    rows.push(row);
  }
  return rows;
}

export function isHeaderRow(row: string[]): boolean {
  return row.length > 0 && row[0].trim().toLowerCase() === 'word';
}

export function cellValue(row: string[], index: number): string {
  return index < row.length ? row[index].trim() : '';
}

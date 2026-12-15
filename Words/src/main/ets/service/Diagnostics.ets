import { hilog } from '@kit.PerformanceAnalysisKit';
import { pasteboard } from '@kit.BasicServicesKit';

// 应用内诊断记录：内存环形缓冲，只保留最近 300 条（30 条/页 × 10 页）。
// 不进 AppState、不进备份；进程退出即清空，用于「出问题时当场看、当场复制反馈」。
export const DIAG_PAGE_SIZE: number = 30;
export const DIAG_MAX_PAGES: number = 10;
const MAX_RECORDS: number = DIAG_PAGE_SIZE * DIAG_MAX_PAGES;
const DOMAIN = 0x0100;

export interface DiagRecord {
  at: number;
  tag: string;
  text: string;
}

const records: DiagRecord[] = [];

// 同时写 HiLog：界面看不到的长文本仍可用 hilog 按同一个 tag 过滤
export function diagLog(tag: string, text: string): void {
  records.push({ at: Date.now(), tag: tag, text: text });
  if (records.length > MAX_RECORDS) {
    records.splice(0, records.length - MAX_RECORDS);
  }
  hilog.info(DOMAIN, tag, '%{public}s', text);
}

export function diagCount(): number {
  return records.length;
}

export function diagTotalPages(): number {
  const pages = Math.ceil(records.length / DIAG_PAGE_SIZE);
  return pages < 1 ? 1 : pages;
}

// page 从 1 开始，第 1 页是最新的一批；页内倒序，最新一条排在最上面
export function diagPage(page: number): DiagRecord[] {
  const end = records.length - (page - 1) * DIAG_PAGE_SIZE;
  const start = Math.max(0, end - DIAG_PAGE_SIZE);
  const slice = records.slice(start, Math.max(start, end));
  slice.reverse();
  return slice;
}

function stamp(at: number): string {
  const date = new Date(at);
  const mm = date.getMonth() + 1;
  const dd = date.getDate();
  const hh = date.getHours() < 10 ? `0${date.getHours()}` : `${date.getHours()}`;
  const mi = date.getMinutes() < 10 ? `0${date.getMinutes()}` : `${date.getMinutes()}`;
  const ss = date.getSeconds() < 10 ? `0${date.getSeconds()}` : `${date.getSeconds()}`;
  return `${mm}-${dd} ${hh}:${mi}:${ss}`;
}

function lineOf(record: DiagRecord): string {
  return `${stamp(record.at)} [${record.tag}] ${record.text}`;
}

// 反馈文本：按时间正序，直接粘贴即可阅读
export function diagExport(recordsToExport: DiagRecord[]): string {
  const lines: string[] = [];
  const ordered = recordsToExport.slice();
  ordered.sort((a: DiagRecord, b: DiagRecord): number => a.at - b.at);
  for (const record of ordered) {
    lines.push(lineOf(record));
  }
  return lines.join('\n');
}

export function diagAll(): DiagRecord[] {
  return records.slice();
}

// 复制到系统剪贴板；失败时返回 false，由界面提示而不是静默成功
export async function diagCopy(text: string): Promise<boolean> {
  if (text.length === 0) {
    return false;
  }
  try {
    const board = pasteboard.getSystemPasteboard();
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    await board.setData(data);
    return true;
  } catch (error) {
    return false;
  }
}

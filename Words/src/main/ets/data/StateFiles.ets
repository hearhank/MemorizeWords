import { fileIo as fs } from '@kit.CoreFileKit';
import { AppState } from '../model/Models';
import { normalizeState } from '../logic/StateNormalize';

const PENDING_MERGE_SUFFIX: string = '.pending-merge';
const LEGACY_STATE_FILE: string = 'memorize-state.migrated.json';

// 读取单文件存档；不存在或解析失败都返回 null，由调用方决定回退顺序
export function readStateFile(path: string): AppState | null {
  try {
    if (!fs.accessSync(path)) {
      return null;
    }
    const raw = fs.readTextSync(path);
    if (raw.length === 0) {
      return null;
    }
    return normalizeState(JSON.parse(raw) as AppState);
  } catch (error) {
    return null;
  }
}

export function readLegacyState(statePath: string): AppState | null {
  const primary = readStateFile(statePath);
  if (primary !== null) {
    return primary;
  }
  return readStateFile(`${statePath}.bak`);
}

function pendingMergePath(statePath: string): string {
  return `${statePath}${PENDING_MERGE_SUFFIX}`;
}

export function hasPendingMerge(statePath: string): boolean {
  if (statePath.length === 0) {
    return false;
  }
  try {
    return fs.accessSync(pendingMergePath(statePath));
  } catch (error) {
    return false;
  }
}

// JSON 存档可能比数据库新：留标记，下次启动按时间戳决定用哪份
export function markPendingMerge(statePath: string): void {
  try {
    const file = fs.openSync(pendingMergePath(statePath), fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY |
      fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, `${Date.now()}`);
    } finally {
      fs.closeSync(file);
    }
  } catch (error) {
  }
}

export function clearPendingMerge(statePath: string): void {
  if (statePath.length === 0) {
    return;
  }
  try {
    if (fs.accessSync(pendingMergePath(statePath))) {
      fs.unlinkSync(pendingMergePath(statePath));
    }
  } catch (error) {
  }
}

// 数据库已是最新时删掉 JSON 存档，避免以后读库失败又从过期文件恢复
export function discardStateFile(statePath: string): void {
  for (const path of [statePath, `${statePath}.bak`]) {
    try {
      if (path.length > 0 && fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (error) {
    }
  }
}

// 迁移完成后把旧 JSON 存档改名保留，避免下次启动重复迁移
export function archiveLegacyState(statePath: string, filesDir: string): void {
  try {
    if (!fs.accessSync(statePath)) {
      return;
    }
    const target = `${filesDir}/${LEGACY_STATE_FILE}`;
    if (fs.accessSync(target)) {
      fs.unlinkSync(target);
    }
    fs.renameSync(statePath, target);
    const backupPath = `${statePath}.bak`;
    if (fs.accessSync(backupPath)) {
      fs.unlinkSync(backupPath);
    }
  } catch (error) {
  }
}

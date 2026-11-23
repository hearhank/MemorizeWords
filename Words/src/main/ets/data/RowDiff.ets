// 行级差异：纯函数，数据库层只负责按结果执行 SQL
export interface RowDiff {
  upsertKeys: string[];
  deleteKeys: string[];
}

// previous/next 都是 key -> 内容签名；签名不同的 key 需要写入，消失的 key 需要删除
export function diffRows(previous: Map<string, string>, next: Map<string, string>): RowDiff {
  const upsertKeys: string[] = [];
  const deleteKeys: string[] = [];
  next.forEach((signature: string, key: string): void => {
    if (previous.get(key) !== signature) {
      upsertKeys.push(key);
    }
  });
  previous.forEach((signature: string, key: string): void => {
    if (!next.has(key)) {
      deleteKeys.push(key);
    }
  });
  return { upsertKeys: upsertKeys, deleteKeys: deleteKeys };
}

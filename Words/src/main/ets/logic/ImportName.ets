// 粘贴导入的内容没有文件名：优先用首个「### 单元标题」当新词库名，
// 找不到就退到固定名。纯规则，单独放这里便于单测。
export function pastedLibraryName(text: string): string {
  for (const rawLine of text.replace(/\r/g, '').split('\n')) {
    const line = rawLine.trim();
    if (line.length === 0) {
      continue;
    }
    if (line.startsWith('###') && line.substring(3).trim().length > 0) {
      return line.substring(3).trim();
    }
    break;
  }
  return 'Pasted';
}

// 音频持有者计数：多个音源（TTS、音标录音）可同时持有，全部释放后才解除忙碌
// 纯逻辑实现，不依赖 ArkUI，便于单元测试
export class AudioLock {
  private holders: Set<string> = new Set<string>();

  // 返回当前是否仍有人持有
  mark(owner: string, busy: boolean): boolean {
    if (busy) {
      this.holders.add(owner);
    } else {
      this.holders.delete(owner);
    }
    return this.holders.size > 0;
  }

  // 强制清空，用于播放器异常兜底
  reset(): boolean {
    this.holders.clear();
    return false;
  }

  isBusy(): boolean {
    return this.holders.size > 0;
  }

  holdersOf(): string[] {
    const list: string[] = [];
    this.holders.forEach((owner: string) => {
      list.push(owner);
    });
    return list;
  }
}

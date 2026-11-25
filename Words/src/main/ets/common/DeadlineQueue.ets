// 朗读请求的截止时间队列：按提交顺序为每个请求分配绝对截止时间
// 截止时间 = 当前时刻 + 前面所有请求的估算时长之和 + 自身估算 + 余量
// 这样排队在长句后面的短句不会被自己的短估算提前判超时（D1.2 评审第 3 轮的失败点）
// 纯逻辑实现，不依赖 ArkUI，便于单元测试
export class DeadlineQueue {
  private ids: string[] = [];
  private estimates: number[] = [];
  private deadlines: number[] = [];
  private margin: number;

  constructor(margin: number) {
    this.margin = margin;
  }

  add(id: string, estimate: number, now: number): void {
    this.ids.push(id);
    this.estimates.push(estimate);
    // 只排在队尾，不重算已有请求：否则每次新请求都会把前序截止时间整体顺延，真卡死时 watchdog 迟迟不触发
    const last = this.deadlines.length > 0 ? this.deadlines[this.deadlines.length - 1] : 0;
    const base = last > 0 ? Math.max(now, last - this.margin) : now;
    this.deadlines.push(base + estimate + this.margin);
  }

  remove(id: string, now: number): boolean {
    const index = this.ids.indexOf(id);
    if (index < 0) {
      return false;
    }
    this.ids.splice(index, 1);
    this.estimates.splice(index, 1);
    this.deadlines.splice(index, 1);
    this.recalc(now);
    return true;
  }

  clear(): void {
    this.ids = [];
    this.estimates = [];
    this.deadlines = [];
  }

  size(): number {
    return this.ids.length;
  }

  // 队首（最早提交、应当在播）的请求 id，空队列返回空字符串
  firstId(): string {
    return this.ids.length > 0 ? this.ids[0] : '';
  }

  firstDeadline(): number {
    return this.deadlines.length > 0 ? this.deadlines[0] : 0;
  }

  deadlineOf(id: string): number {
    const index = this.ids.indexOf(id);
    return index < 0 ? 0 : this.deadlines[index];
  }

  // 该请求真正开始播放时，从它起重新计时（不把引擎创建耗时算进朗读超时）
  restartFrom(id: string, now: number): void {
    const index = this.ids.indexOf(id);
    if (index < 0) {
      return;
    }
    let at = now;
    for (let i = index; i < this.ids.length; i++) {
      at += this.estimates[i];
      this.deadlines[i] = at + this.margin;
    }
  }

  // 队列变化后按当前时刻整体重算，保证剩余请求的等待时间随进度收窄
  private recalc(now: number): void {
    let at = now;
    for (let i = 0; i < this.ids.length; i++) {
      at += this.estimates[i];
      this.deadlines[i] = at + this.margin;
    }
  }
}

// 密码门禁的三种结果。三处入口（打开设置 / 删除词库 / 重置进度）共用这一处判定，
// 避免每个入口自己写一遍「总开关 → 单项开关 → 弹什么」而漏掉一种组合。
export const GATE_NONE: string = 'none';
export const GATE_PIN: string = 'pin';
export const GATE_CONFIRM: string = 'confirm';

// scopeEnabled：这个入口自己的密码开关
// masterDisabled：家长密码区的总开关「不要求密码」
export function gateMode(scopeEnabled: boolean, masterDisabled: boolean): string {
  if (masterDisabled) {
    return GATE_NONE;
  }
  // 不需要密码时不是静默通过，而是退成一次操作确认：防止误触不可逆的操作
  return scopeEnabled ? GATE_PIN : GATE_CONFIRM;
}

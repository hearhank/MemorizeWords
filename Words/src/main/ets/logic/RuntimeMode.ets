// 运行模式：未同意隐私政策时只保留本地基本功能（关闭在线查词与在线发音）。
// 只由 Index 在启动与同意状态变化时写入，其它模块只读。
let basicOnly: boolean = false;

export function setBasicOnly(value: boolean): void {
  basicOnly = value;
}

export function isBasicOnly(): boolean {
  return basicOnly;
}

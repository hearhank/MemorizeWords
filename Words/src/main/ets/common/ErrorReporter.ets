// 统一异常出口：控制台只保留 error 级，消息中心由 AppStore 注入的 sink 负责（去重、24 小时）
export type ErrorSink = (scope: string, code: string, detail: string) => void;

interface PendingError {
  scope: string;
  code: string;
  detail: string;
}

let sink: ErrorSink | null = null;
// sink 注入前（AppStore 初始化阶段）的异常先排队，注入后补报，避免启动失败对用户不可见
let pending: PendingError[] = [];
const PENDING_LIMIT: number = 20;

export function setErrorSink(next: ErrorSink | null): void {
  sink = next;
  if (next === null) {
    pending = [];
    return;
  }
  const queued = pending;
  pending = [];
  for (const item of queued) {
    next(item.scope, item.code, item.detail);
  }
}

export function reportError(scope: string, code: string, detail: string): void {
  console.error(`[${scope}] ${code}: ${detail}`);
  const active = sink;
  if (active !== null) {
    active(scope, code, detail);
    return;
  }
  if (pending.length < PENDING_LIMIT) {
    pending.push({ scope: scope, code: code, detail: detail });
  }
}

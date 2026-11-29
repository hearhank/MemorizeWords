// 全局状态版本号：任何真正的状态写入都自增一次，视图用 @StorageProp('stateRev') 订阅。
//
// 取代原先「谁改状态谁记得调 Index.bump()」的手工约定。那套约定漏调一次就是界面停在旧数据
// （TodayView 在 aboutToAppear 里改当天状态却没人通知，已经出过一次现网问题，见 B3-2）。
// 现在数据层的标脏动作会自己推版本号，调用方不需要知道有这回事。
const STATE_REV_KEY = 'stateRev';

let pending = false;

// 必须在任何 @StorageProp('stateRev') 的组件挂载前调用：
// 键不存在时子组件拿的是自己的初始值，可能不会订阅后续变化。
export function ensureStateRevision(): void {
  if (AppStorage.get<number>(STATE_REV_KEY) === undefined) {
    AppStorage.setOrCreate<number>(STATE_REV_KEY, 0);
  }
}

// 同一批写操作合并成一次通知：一次答题会连着标 2–3 个脏域，
// 逐个通知会让记录页这类重页面重复全量重算。降到一个宏任务只通知一次。
export function bumpStateRevision(): void {
  if (pending) {
    return;
  }
  pending = true;
  setTimeout(() => {
    pending = false;
    const current = AppStorage.get<number>(STATE_REV_KEY);
    AppStorage.setOrCreate<number>(STATE_REV_KEY, (current === undefined ? 0 : current) + 1);
  }, 0);
}

export function stateRevision(): number {
  const current = AppStorage.get<number>(STATE_REV_KEY);
  return current === undefined ? 0 : current;
}

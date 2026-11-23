// 写库失败重试策略：指数退避，达到上限后改用单文件存档
export const SAVE_RETRY_LIMIT: number = 5;
export const SAVE_RETRY_BASE_MS: number = 400;
export const SAVE_RETRY_MAX_MS: number = 3200;

// failures 为已失败次数（从 1 开始）：400 → 800 → 1600 → 3200，达到上限后封顶
export function retryDelayMs(failures: number): number {
  if (failures <= 1) {
    return SAVE_RETRY_BASE_MS;
  }
  const delay = SAVE_RETRY_BASE_MS * Math.pow(2, failures - 1);
  return delay > SAVE_RETRY_MAX_MS ? SAVE_RETRY_MAX_MS : delay;
}

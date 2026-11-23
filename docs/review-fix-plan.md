# 未提交代码 Review 修改计划

依据：对当前未提交改动（保存节流、卡片刷新解耦、备份提醒修复）的审查结论
目标：让"备份完成 → 提醒消失"在所有路径成立，同时避免新的性能回退
约束：不拆分 AppStore，不引入 Fs 抽象；改动保持小步、可回滚、每步构建与单测通过

---

## 1. 任务总览

| 编号 | 对应问题 | 主题 | 优先级 |
|---|---|---|---|
| F1 | 中 1 | 备份文件记录正确的备份时间 | 高 |
| F2 | 中 2 | 导出结果区分成功 / 取消 / 失败 | 高 |
| F3 | 中 3 | 设置类保存走合并，卡片按需推送 | 中 |
| F4 | 中 4 | 退后台与销毁只落盘一次 | 中 |
| F5 | 中 5 | 快捷复习结束时推送卡片 | 中 |
| F6 | 低 3 | 补备份序列化单测与文档 | 中 |
| F7 | 低 5 | 仓库卫生与提交 | 低 |
| V1 | 设备确认 | 真机验证导出与提醒路径 | 高 |

执行顺序：F1 + F2 → F3 + F4 → F5 → F6 → F7 → V1。

---

## 2. F1：备份文件记录正确的备份时间

现状：`Index.exportBackup` 先 `exportJson()` 再写文件，成功后才 `markBackupExported()`，导致备份文件里仍是旧的 `lastBackupAt` 和 `dirtySinceBackup: true`。

方案：序列化时给备份文件盖上导出时间，但不改动实时状态。

- 在 `Scheduler.ets` 的备份工具区新增纯函数：

```ts
export function serializeBackup(state: AppState, now: number): string {
  const prevAt = state.lastBackupAt;
  const prevDirty = state.dirtySinceBackup;
  state.lastBackupAt = now;
  state.dirtySinceBackup = false;
  const text = JSON.stringify(state, null, 2);
  state.lastBackupAt = prevAt;
  state.dirtySinceBackup = prevDirty;
  return text;
}
```

- `Index.exportBackup` 改用 `serializeBackup(this.store.state, Date.now())`
- 导出成功后才调用 `markBackupExported()`；取消或失败不改状态

验收：
- 导出文件里的 `lastBackupAt` 等于导出时间，`dirtySinceBackup` 为 false
- 用该文件恢复后不会立刻出现备份提醒
- 取消导出时，应用内 `lastBackupAt` 不变

风险：序列化期间临时改状态，依赖单线程同步执行；函数内不调用异步 API，成立。

---

## 3. F2：导出三态

现状：`FileService.saveText` 把所有异常折叠为 `false`，调用方统一提示 "Export cancelled"。

方案：改为三态返回值，并记录失败原因。

- `FileService.saveText` 返回 `'saved' | 'cancelled' | 'failed'`
  - 未选文件 → `cancelled`
  - 打开/写入异常 → `failed`，用 `hilog` 记录错误码
- `Index.exportBackup` 按三态分别处理：
  - `saved`：标记 + 刷新 + "Backup saved"
  - `cancelled`：不提示错误
  - `failed`：提示 "Could not export the backup"，保留提醒
- 检查其他 `saveText` 调用方（CSV 导出等），同步适配返回值

验收：
- 取消选择时无错误提示，提醒保留
- 写入失败时提示失败且日志可查
- 成功时提醒立即消失，杀进程重进仍消失

---

## 4. F3：设置保存合并与卡片按需推送

现状：`updateSettings` 每次调用 `saveNow()` + `publishCard()`，主题、语言等与卡片无关的变更也会全量写盘并推卡。

方案：

- `updateSettings` 改回 `save()`（400ms 合并）
- 推送卡片前比较影响快照的字段（当前卡片依赖 `maxRounds`、词库与词量相关设置）
- 仅当相关字段变化时调用 `publishCard()`
- `switchChild`、孩子增删改保持 `saveNow()` + `publishCard()`

验收：
- 连续切换主题/语言不产生同步全量写盘
- 修改每轮最大轮次后，卡片轮次信息在保存合并窗口内更新
- 切后台仍会落盘，不依赖设置页停留

---

## 5. F4：退出时只落盘一次

现状：`onBackground` 与 `onDestroy` 都调用 `flushNow()`，退出时双写并重复推卡。

方案：增加轻量脏标记。

- `AppStore` 新增 `private pendingFlush: boolean = false`
- `save()` 调度时置 true；`flushState()` 成功后置 false
- `flushNow()` 在 `saveTimer < 0 && !pendingFlush` 时直接返回
- 保留 `onBackground` 与 `onDestroy` 两处调用，靠标记去重

验收：
- 退后台再销毁，`memorize-state.json` 只写一次（可通过日志或写入计数确认）
- 退后台后仍有未落盘修改时会写入

风险：若有状态变更路径未调用 `save()`，标记可能不准确；本次不扩大范围，后续在 Q1 存储层测试中统一校验。

---

## 6. F5：快捷复习结束时推送卡片

现状：`finalizeQuiz` 的 `noRound` 分支只 `save()`，卡片到期数要等退后台才更新。

方案：在 `noRound` 分支结束处补 `publishCard()`（不加 `saveNow`，保持合并保存）。

验收：
- 完成一次快捷复习返回图表页，桌面卡片的到期数在合并窗口内更新
- 快捷复习仍不计入每日轮次与里程碑

---

## 7. F6：测试与文档

- 为 `serializeBackup` 增加单测：
  - 导出时间写入正确
  - `dirtySinceBackup` 为 false
  - 调用后原状态字段未被修改
- 保留已有 `backup_reminder_clears_after_export` 用例
- 更新 `architecture-review.md` 与 `architecture-remediation-plan.md`：
  - 补充"崩溃最多丢失 400ms 状态变更"
  - 标记 P1、P2 已完成
  - 记录备份提醒修复的根因与行为
- 说明 `saveNow` 与 `save` 的使用边界，避免后续误用

验收：单测数量只增不减，文档与行为一致。

---

## 8. F7：仓库卫生

- 将 `.trae-html-share-packages/` 加入 `.gitignore` 或删除
- 提交顺序建议：
  1. 保存节流与卡片刷新解耦
  2. 备份提醒修复
  3. 评审与计划文档
- 每笔提交前执行构建与单测

---

## 9. V1：真机验证清单

| 场景 | 预期 |
|---|---|
| 正常导出并保存 | 提醒立即消失，重启后仍消失 |
| 导出时取消 | 提醒保留，无失败提示 |
| 导出到不可写位置 | 提示失败，日志有记录，提醒保留 |
| 导出后立即杀进程 | 重启后提醒不出现 |
| 用旧备份恢复 | 提醒出现（数据未备份） |
| 用带新时间戳的备份恢复 | 提醒不立即出现 |
| 设置里连续切换主题/语言 | 无卡顿，无多余卡片刷新 |
| 快捷复习结束 | 卡片到期数更新，轮次不变 |

---

## 10. 每步验证方式

| 步骤 | 命令 / 手段 | 通过标准 |
|---|---|---|
| F1-F6 | `assembleHap` | 构建成功 |
| F1-F6 | `hvigorw test` | 基线 85 项 + 新增用例全部通过 |
| F4 | 日志/计数 | 退出只写一次 |
| V1 | 真机 | 8 项清单全部通过 |

---

## 11. 本计划不做

- 不拆分 `AppStore`，不引入文件系统抽象（留给阶段 3 / Q1）
- 不改动卡片布局与刷新触发范围之外的卡片逻辑
- 不为设置项单独维护第二套持久化

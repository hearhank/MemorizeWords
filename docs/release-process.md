# 鸿蒙应用发布流程说明（Memorize）

> 更新日期：2026-11-24
> 适用对象：本项目开发与发布负责人
> 适用范围：通过 AppGallery Connect（AGC）上架到华为应用市场，目标市场为中国大陆

## 1. 项目发布信息

| 项目 | 当前值 |
| --- | --- |
| 应用名称 | Memorize（应用内显示名 `app_name`） |
| 包名 bundleName | `com.chenhan.Memorize` |
| 模块 | `Words`（entry，phone） |
| 版本 | versionName `0.2.1` / versionCode `1005` |
| 兼容 SDK | `6.1.0(23)`，target `26` |
| 开发工具 | DevEco Studio `26.0.1.290`（Release 版） |
| 签名配置 | 当前为调试证书（`debugKey`），不可用于正式上架 |
| 数据形态 | 纯本地存储（SQLite）；内置 7892 条考纲词库随包以 JSON 分发、启动时重建，库中只存用户自建词与学习记录；无账号、无自有服务器；仅在线查词会访问第三方接口 |

> 说明：本文同时覆盖 DevEco Studio 26.0.0 及以上版本的「云管理证书自动重签名」流程，以及传统的手动发布证书流程。AGC 界面会随版本调整，具体以实际界面和官方文档为准。

## 2. 发布总览

```
开发与自测
   ↓
发布前自查（版本号 / 签名 / 合规 / 素材）
   ↓
AGC 注册开发者账号并创建 HarmonyOS 应用
   ↓
准备签名（云管理证书 或 发布证书 + 发布 Profile）
   ↓
构建 Release 类型的 .app 包
   ↓
上传软件包到 AGC
   ↓
填写上架资料（素材 / 隐私 / 资质 / 备案 / 分级 / 审核信息）
   ↓
提交审核 → 审核通过 → 发布（立即 / 定时 / 分阶段）
   ↓
后续版本迭代
```

## 3. 发布前自查

### 3.1 代码与配置

| 检查项 | 要求 | 本项目状态 |
| --- | --- | --- |
| versionCode | 每次上架必须大于历史版本，且同一版本号不可重复上传 | 当前为 `1005`（尚未上架） |
| versionName | 面向用户的版本号，建议语义化 | ✅ `0.2.1` |
| bundleName | 必须与 AGC 创建应用时填写的包名完全一致 | ⚠ 待创建 AGC 应用 |
| bundleType | `app.json5` 中为 `app`（或不配置） | ✅ |
| installationFree | 必须为 `false`（非免安装） | ✅ |
| API 版本 | 不得低于 API 10 | ✅ API 23 |
| label | `app.json5` 的 label 不能为空 | ✅ |
| debug 信息 | API 11+ 的包内 `module.json` 不得含 `debug: true` | ✅ Release 构建 |
| 包体大小 | .app 不超过 4GB；手机 HAP 不超过 4GB | ✅ |
| 混淆 | 建议开启并维护 keep 规则（当前关闭） | ⚠ 可选项 |
| 签名 | 必须使用发布证书与发布 Profile（或云管理证书重签） | ❌ 当前为调试签名 |

### 3.2 权限与隐私（本项目重点）

当前 `Words/src/main/module.json5` 声明的权限：

| 权限 | 用途 | 上架要求 |
| --- | --- | --- |
| `ohos.permission.INTERNET` | 在线查词（有道词典接口） | 需在 AGC 填写权限使用说明，并在隐私政策中披露第三方接口 |
| `ohos.permission.PUBLISH_AGENT_REMINDER` | 每日学习提醒（本地提醒） | 需说明仅用于本地学习提醒，不涉及个人信息 |
| `ohos.permission.MICROPHONE` | 练习卡跟读录音 | 需说明仅用于跟读发音评测，录音在本地处理、不上传 |

合规要求：

1. 必须有可访问的隐私政策 URL（可自建，也可使用 AGC 隐私声明托管服务）。
2. 隐私政策需说明：应用数据默认本地存储；使用在线查词时，用户输入的单词会发送至第三方词典服务；提醒为本地系统提醒；备份导入导出由用户主动触发。
3. 首次启动或首次使用联网功能前，应展示隐私政策并取得用户同意；设置页需保留隐私政策入口。
4. 涉及个人信息或敏感权限时，AGC 会要求逐项填写使用场景与必要性说明。
5. 当前代码中未检索到隐私政策页面与首启同意逻辑（`隐私/privacy` 无匹配），属于上架前必须补齐的阻塞项。

### 3.3 素材与资质

| 素材/资质 | 规格或说明 | 状态 |
| --- | --- | --- |
| 应用图标 | 216×216 或 1024×1024，PNG ≤3MB，正方形 | ⚠ 待导出 |
| 应用截图 | 3~5 张，竖屏 1080×1920（9:16），PNG/JPG ≤5MB | ⚠ 待准备 |
| 应用介绍 | 默认语言必填，可配置多语言 | ⚠ 待撰写 |
| 隐私政策 | URL 可访问，内容与实际行为一致 | ❌ 待编写 |
| 电子版权证书（软著） | 中国大陆上架必需 | ❌ 待准备 |
| APP 备案 | 中国大陆上架必需，备案平台需选择「鸿蒙」 | ❌ 待办理 |
| 类目资质 | 按 AGC《应用资质审核要求》确认是否需要额外材料 | ⚠ 待确认 |

## 4. 注册开发者账号并创建应用

1. 注册华为开发者账号并完成实名认证（个人或企业）。正式商用、教育工具类应用建议使用企业主体。
2. 登录 [AppGallery Connect](https://developer.huawei.com/consumer/cn/service/josp/agc/index.html)，进入「我的项目」，创建项目。
3. 在项目下「添加应用」，选择 HarmonyOS，填写：
   - 应用名称：Memorize
   - 应用包名：`com.chenhan.Memorize`
   - 应用分类、默认语言、支持设备类型（手机）
4. 包名创建后不可修改。若必须更换包名，需要新建应用并重新走完整发布流程。
5. 记录 AGC 中的 APP ID，后续发布证书 / Profile 需与其绑定。

## 5. 签名准备

### 5.1 方案 A：云管理证书（DevEco Studio 26.0.0+，推荐）

从 DevEco Studio 26.0.0 开始，可在上传阶段由工具自动使用 AGC 云管理证书与 Profile 重新签名，无需提前在本地配置发布证书：

1. 使用 Release 版 DevEco Studio（Beta 版构建的应用不能上架）。
2. 构建 `.app` 包（见第 6 节）。
3. 菜单栏 `Build > Upload Product`，登录华为开发者账号。
4. 选择已构建的 App 包，上传类型选择 `AppGallery Connect`。
5. 按向导创建或关联 AGC 应用，工具会自动完成重签名并生成 `re-signed.app` 后上传。
6. 上传完成后可在 AGC 查看校验结果。

优点：无需管理本地证书，适合个人开发者与小团队快速上架。

### 5.2 方案 B：手动发布证书 + 发布 Profile

适用于需要在 CI 中构建、或需要长期固定签名的场景。

1. **生成密钥与证书请求文件**
   - DevEco Studio：`Build > Generate Key and CSR`。
   - 生成 `.p12` 密钥库与 `.csr` 请求文件；密钥库密码至少 8 位且包含两类以上字符；证书有效期建议 25 年以上。
2. **申请发布证书**
   - AGC →「证书、APP ID 和 Profile」→「证书管理」→ 新增证书，上传 `.csr`，下载 `.cer`。
3. **申请发布 Profile**
   - AGC →「Profile 管理」→ 新增 Profile，类型选 Release，绑定应用与发布证书，下载 `.p7b`。
   - Release 类型 Profile 不包含调试设备列表。
4. **配置签名**
   - IDE：`File > Project Structure > Signing Configs`，取消自动签名，填写 Store File（`.p12`）、Store Password、Key Alias、Key Password、Profile（`.p7b`）、Certpath（`.cer`）。
   - 或写入根目录 `build-profile.json5` 的 `signingConfigs`（本仓库当前引用名为 `default` 的签名配置，实际内容见 `.sign/sign-config.json5`，该目录已被 `.gitignore` 忽略）。
5. **注意事项**
   - 发布证书、Profile 与包名必须匹配；Profile 需与证书成对使用。
   - `.p12`、`.cer`、`.p7b` 与密码属于敏感凭据，不得提交 Git 仓库，需离线备份。
   - 已上架应用必须使用同一发布证书持续更新；证书丢失可能导致无法覆盖升级，只能重新上架。
   - 证书/Profile 到期前需在 AGC 续期或重新创建，并重新签名发布新版本。

### 5.3 当前项目签名状态

`build-profile.json5` 的 product 引用了名为 `default` 的签名配置，实际指向调试证书（`keyAlias: debugKey`），只能用于本地调试安装。正式上架前必须：

- 使用方案 A 在上传时自动重签名；或
- 使用方案 B 替换为发布证书与发布 Profile 后重新构建。

## 6. 构建发布包

### 6.1 IDE 构建

1. 确认代码已提交、版本号已更新。
2. 菜单栏 `Build > Build Hap(s)/APP(s) > Build APP(s)`。
3. 未指定构建模式时，构建 APP 包默认使用 Release 模式，符合上架要求。
4. 产物位于工程目录 `build/outputs/{product}/`，本项目为：

```
build/outputs/default/Memorize-default-signed.app
build/outputs/default/Memorize-default-unsigned.app
build/outputs/default/symbol/release/app-symbol.zip
```

### 6.2 命令行构建（已验证）

```powershell
$env:DEVECO_SDK_HOME='C:\Program Files\Huawei\DevEco Studio\sdk'
$env:JAVA_HOME='C:\Program Files\Huawei\DevEco Studio\jbr'
$env:Path="$env:JAVA_HOME\bin;C:\Program Files\Huawei\DevEco Studio\tools\ohpm\bin;$env:Path"

& 'C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat' `
  assembleApp --mode project -p product=default -p buildMode=release --no-daemon
```

### 6.3 构建后校验

1. 查看 `build/outputs/default/pack.info`，确认：
   - `bundleName` 为 `com.chenhan.Memorize`
   - `version.code` / `version.name` 正确
   - `deviceType` 为 `phone`
   - `installationFree` 为 `false`
2. 确认包内不含调试信息（`debug: true`）。
3. 确认 `.app` 与各 HAP 大小未超限。
4. 保留 `app-symbol.zip`，上传 AGC 后可用于崩溃堆栈还原。

## 7. 上传软件包

### 7.1 方式一：DevEco Studio 上传（26.0.0+）

1. `Build > Upload Product`，登录并确认团队信息。
2. 选择 `.app` 包，上传类型选 `AppGallery Connect`。
3. 应用已在 AGC 创建时直接关联；未创建时在向导中填写应用名称、包名、分类、设备类型、默认语言。
4. 等待自动重签名与上传完成，在 AGC 查看软件包校验结果。

### 7.2 方式二：AGC 网页上传

1. AGC → 我的应用 → 选择 Memorize → 上架 → 版本信息。
2. 进入「软件包管理」，上传 `.app` 文件。
3. 上传时必须使用发布证书签名，AGC 会校验：
   - 包名与 AGC 应用一致
   - 签名有效且为发布版本
   - 版本号未被占用
   - HAP 大小满足设备类型要求
4. 校验失败时按错误码修正后重新上传。

> 注意：`Testing Only` 类型仅用于测试分发，不能直接作为正式上架包；正式发布请选择 `AppGallery Connect` 或网页的正式软件包上传。

## 8. 填写上架资料

在 AGC 的「应用信息」与「版本信息」中完成以下内容：

| 板块 | 需要填写的内容 |
| --- | --- |
| 基础信息 | 应用名称、图标、简介、应用分类与标签 |
| 本地化信息 | 默认语言（中文/英文）、支持语言、对应素材 |
| 素材 | 3~5 张 1080×1920 竖屏截图；可选介绍视频 |
| 服务信息 | 开发者名称、客服邮箱、官网/支持页面 |
| 发布国家/地区 | 中国大陆（如需海外上架需分别配置） |
| 内容分级 | 完成年龄分级问卷，生成分级结果 |
| 隐私 | 权限使用说明、隐私政策 URL、隐私标签（手机应用必填） |
| 版权与资质 | 电子版权证书（软著）、类目要求的其他资质 |
| 备案信息 | APP 备案号、主办单位、证件号，并点击校验 |
| 审核信息 | 测试说明；本项目无登录，注明「无需账号，全部功能本地可用」，并说明查词需联网 |
| 发布时间 | 审核通过后立即发布，或设置定时发布 |

资料填写不完整会直接导致无法提交审核或审核驳回。

## 9. 提交审核与发布

1. 在「版本信息」页确认版本号、软件包与资料无误后，点击「提交审核」。
2. 常规审核时效约 1 个工作日（官方口径约 24 小时，节假日顺延）。
3. 被驳回时：
   - 按审核报告逐条修改；
   - 重新构建并上传软件包（若提示版本号重复，需递增 versionCode）；
   - 再次提交审核。
4. 审核通过后：
   - 选择立即发布，或按设置的定时时间自动发布；
   - 可配置分阶段发布（按比例放量）；出现严重问题时停止放量并下架问题版本，再提交修复版本。

## 10. 版本迭代流程

1. 修改 `AppScope/app.json5`：`versionCode` 递增，`versionName` 按语义化版本更新。
2. 若签名配置、证书未变化，可直接复用方案 A/B 的签名方式。
3. 重新构建 `.app`，上传时确认版本号未被占用。
4. 填写更新说明；如界面有变化，同步更新截图。
5. 复核数据兼容性：
   - 旧版 JSON 存档 → SQLite 的迁移逻辑仍可用；
   - SQLite 表结构变更需提供迁移或兜底重建；
   - 桌面卡片绑定关系与快照文件兼容；
   - 备份导入导出格式保持向后兼容。
6. 提交审核并发布，观察崩溃率与用户反馈，必要时进行分阶段回滚。

## 11. 常见驳回原因与处理

| 常见原因 | 处理方式 |
| --- | --- |
| 包名与 AGC 应用不一致 | 统一 `bundleName`，必要时重建 AGC 应用 |
| 使用调试证书或签名不匹配 | 改用发布证书/发布 Profile，或使用云管理证书重签 |
| 上传的是 Debug 包或含调试信息 | 使用 Release 模式构建 APP 包 |
| 缺少隐私政策或首启未取得同意 | 补齐隐私政策 URL、应用内入口与首启同意流程 |
| 权限用途说明缺失或超出必要范围 | 在 AGC 填写权限场景说明，删除非必要权限 |
| 图标/截图尺寸或数量不合格 | 按 216×216 图标、1080×1920 截图规格重新导出 |
| 缺少备案信息 | 完成 APP 备案（平台选择鸿蒙）并在 AGC 填写校验 |
| 缺少软著等资质 | 上传电子版权证书及类目所需资质 |
| 应用内存在无法访问的页面或明显缺陷 | 提审前完成真机回归测试 |

## 12. 本项目上架待办清单

- [ ] 在 AGC 创建项目与 HarmonyOS 应用（包名 `com.chenhan.Memorize`）
- [ ] 选择签名方案：云管理证书（推荐）或申请发布证书 + 发布 Profile
- [ ] 替换调试签名，构建并校验 Release `.app`
- [ ] 导出应用图标（216×216 / 1024×1024）与 3~5 张竖屏截图
- [ ] 编写隐私政策并在应用内提供入口，补充首次启动同意流程
- [ ] 完成 APP 备案（备案平台选择鸿蒙）
- [ ] 准备软件著作权电子版权证书
- [ ] 确认应用分类与所需类目资质
- [ ] 在 AGC 填写权限说明、隐私标签、内容分级、审核说明
- [ ] 提交审核，通过后发布首个版本

## 13. 参考文档

- [DevEco Studio 发布应用](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-publish-app)
- [AGC 发布 HarmonyOS 应用（英文）](https://developer.huawei.com/consumer/en/doc/app/agc-help-release-app-0000002271695230)
- [AGC 发布前准备与包体要求（英文）](https://developer.huawei.com/consumer/en/doc/app/agc-help-release-app-prepare-0000002306311921)
- [AGC 素材规格（英文）](https://developer.huawei.com/consumer/en/doc/app/agc-help-app-visual-asset-spec-0000002277607976)
- [APP 核准（APP 备案）指引](https://developer.huawei.com/consumer/cn/doc/app/50130-FAQ)

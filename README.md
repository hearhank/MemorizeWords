# Memorize

面向小学阶段自学者的 HarmonyOS 英语学习应用。以**音标**和**背词**两条线，用题型积分与递增抽查安排每天的学习卡与练习卡，全部数据保存在本机。

- 应用名：Memorize　包名：`com.chenhan.Memorize`　版本：0.2.5（1009）
- 平台：HarmonyOS（ArkTS / ArkUI），compatibleSdkVersion 6.1.0(23)，targetSdkVersion 26.0.0
- 架构：本地优先，无后端、无账号体系，见 [ADR 0001](docs/adr/0001-local-first-no-backend.md)

## 功能

**音标线**：48 个音标按发声方式分 10 组，点开可听示范、看口型要领与例词；练习只有「音标辨词」一种题型。另有字母表、自然拼读、音标规范说明。

**背词线**

- 学习卡：拼写、音标、释义、例句，只记录呈现时间不计分；打开时的默认状态（显示释义 / 释义中文 / 打散音标 / 朗读）可配
- 练习卡：听音选义、看义选词、看义拼词、音标辨词、听音选词、听音拼词六种客观题
- 积分：按（词条，题型）累计，答对加分、答错扣分，只决定该词下次出哪个题型
- 毕业：毕业分满 100 即毕业（选择题 ±40、拼写题 ±60，夹在 −100..100）
- 抽查：毕业词进入 0→100 循环，满 100 升一级并冷却 7 天，5 级退役
- 巩固：一轮结束后按 5 分钟 / 30 分钟两次提醒回看本轮内容
- 报告：今日进度环、四档分布、按天与按题型的准确率

**词库与发音**

- 内置 7892 条考纲分级词（小学到六级 + 常用短语），只读；编辑时生成副本，不改内置数据
- 可导入词库、自建词库、管理单元；用户词库支持在线补英/中文释义、音标、词性、例句
- 发音优先用随包真人录音，缺失时走系统 TTS；可在线下载英式 / 美式录音覆盖本机发音，随时可删

**数据与家长控制**

- 多用户档案，进度互相隔离；备份可只带配置，也可整包导出
- 家长密码：默认开启「打开设置」「删除词库」「重置进度」三项验密，初始密码 `1234`；各项可分别关闭，总开关可关闭全部密码保护
- 清理数据、重新生成今天的学习池等不可逆操作另有二次确认；含诊断与反馈、消息中心

## 界面与使用流程

底部三个页签，加顶部「设置」与当前用户入口：

1. **音标**：音标分组表、字母表、自然拼读、音标规范
2. **今天**：今日学习进度与三档数字（点「待学习」开新一轮、点「待复习」打开**学习报告**、点「薄弱项」开一轮弱项学习），加消息与备份入口
3. **记录**：学习记录、词库管理、词典与词条规范

首次使用：

1. 启动后先创建第一个用户档案（会自动挂一个「第 1 级」词库与 10 个单元）
2. 在「设置 › 词库 / 每日学习节奏」里选择词库、每轮词数、每天轮数、每天新词与音标额度
3. 在「今天」点开始学习：学习卡看内容 → 练习卡作答 → 一轮结束结算积分
4. 一轮结束后会收到巩固提醒（5 分钟 / 30 分钟），按提示回看本轮内容
5. 词条毕业分满 100 进入毕业池，之后按抽查循环不定期回顾

设置页分节：隐私设置、语言、用户档案、词库、每日学习节奏、短时巩固、抽查与补位、练习题型、音标与发音、数据、家长密码、词典、学习卡、练习卡、其它卡片（卡片示例）。进度类开关集中在「用户档案」页：朗读速度、学习卡打开时的默认状态（显示释义 / 释义中文 / 打散音标 / 朗读）。

## 构建与运行

需要 DevEco Studio（含 HarmonyOS SDK 6.1.0 及以上）与已配置的签名。仓库不带 `hvigorw` 包装器，构建用 DevEco Studio 自带的 hvigor，等价于在 IDE 里点 Build / Run。

```powershell
# 安装依赖
ohpm install

# 构建 HAP（产物在 Words/build/default/outputs）
hvigorw --mode module -p product=default -p module=Words@default assembleHap --no-daemon

# 跑单元测试
scripts\run-tests.ps1
```

上面的 `hvigorw` 指 `<DevEco Studio 安装目录>\tools\hvigor\bin\hvigorw.bat`；`scripts\run-tests.ps1` 会自动探测该目录（可用环境变量 `DEVECO_HOME` 覆盖），并设置 `DEVECO_SDK_HOME` 与 `JAVA_HOME`。

当前单测 715 例，其中 12 例为历史遗留失败（分数、轮次、释义语言、音标归一化等断言与实现漂移），与音标对齐、卡片渲染等主链路无关。

`scripts/` 下另有维护脚本，只在改数据时需要：词库构建（`build-dictionary.mjs`、`gen-libraries.mjs`）、发音抓取（`fetch-word-audio.py`、`pack-youdao-audio.mjs`）、音标审计（`audit-ipa.py`、`verify-ipa-online.py`）、中英文案成对检查（`check-i18n.ps1`）。

## 目录结构

```
AppScope/   应用级配置（包名、版本、图标）
Words/      唯一模块；src/main/ets 按 pages / view / logic / data / model / service 分层，
            src/test 为单元测试（hypium）
docs/       CONTEXT、TODO、ADR、架构图与实现参考、隐私政策、发版流程
scripts/    词库构建、音频抓取、音标校对、测试脚本
```

## 文档

| 文档 | 内容 |
|---|---|
| [docs/CONTEXT.md](docs/CONTEXT.md) | 领域术语与业务口径（词条、题型、积分、毕业、抽查、巩固） |
| [docs/architecture/](docs/architecture/README.md) | 架构图 [v2](docs/architecture/memorize-architecture-v2.html) 与实现参考：模块、表结构、关键流程 |
| [docs/adr/](docs/adr/) | 15 篇架构决策记录（本地优先、只读词库、积分制毕业、抽查循环、TTS 兜底等） |
| [docs/TODO.md](docs/TODO.md) | 待办与已知问题 |
| [docs/privacy-policy.md](docs/privacy-policy.md)、[docs/release-process.md](docs/release-process.md) | 隐私政策（含儿童条款）、发版流程与版本号同步 |
| [docs/音标.csv](docs/音标.csv)、[docs/ipa-uk-us.md](docs/ipa-uk-us.md) | 48 音标对照表、英式 DJ 与美式 K.K. 差异 |

## 数据与隐私

应用不上传学习数据，全部内容存放在本机；在线查词与在线发音是唯一的外网访问，可在设置中关闭（仅本地模式）。备份文件由用户自行导出与保管。详见 [隐私政策](docs/privacy-policy.md)。

## 仓库说明

仓库 `.git` 约 217 MiB（打包后 191 MiB），其中 13,231 个 mp3 是随包发音与示范音频，用于离线可用；克隆较慢属正常。单文件最大为内置词库 `pep_dictionary.json`（约 6 MB），未触及 GitHub 100 MB 限制。`docs/` 只留现行文档，一次性评审快照、音标审计报告与历史计划已清理（仍可从 git 历史找回）。

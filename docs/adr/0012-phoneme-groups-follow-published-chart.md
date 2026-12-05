# 音标分组改按 julebu 的 48 音标表，录音整套换成 symboldb

## 背景

原分组沿用的是 KK 美式表：前元音 / 后元音 / 卷舌元音 / 双元音 / 爆破 / 摩擦 / 破擦 / 鼻 /
「边音 + 卷舌 + 半元音」九组。学习者看到的分组与国内教材常见的 48 音标表对不上：

| 教材（DJ 48） | 我们原来的 |
|---|---|
| 长单元音、短单元音分开 | 前元音、后元音按舌位分 |
| 合口双元音、集中双元音分开 | 合并成「双元音」 |
| `r` 归摩擦音 | `r` 放在「边音 + 卷舌 + 半元音」 |
| 舌边音 `l`、半元音 `j w` 分开 | 合并成一组 |

## 决策

### 一、分组与顺序

对照 `julebu.co/learn/phonetics/` 的表，重排为 11 组（顺序即页面顺序）：

| 组 | 中文 | 数量 | 音标 |
|---|---|---|---|
| Long Vowels | 长单元音 | 5 | `iː ɜː ɑː ɔː uː` |
| Short Vowels | 短单元音 | 6 | `ɪ e æ ə ʌ ʊ` |
| Closing Diphthongs | 合口双元音 | 5 | `eɪ aɪ ɔɪ əʊ aʊ` |
| Centring Diphthongs | 集中双元音 | 3 | `ɪə eə ʊə` |
| R-colored Vowels | 卷舌元音 | 1 | `ɚ` |
| Plosives | 爆破音 | 6 | `p b t d k ɡ` |
| Fricatives | 摩擦音 | 10 | `f v θ ð s z ʃ ʒ h r` |
| Affricates | 破擦音 | 6 | `tʃ dʒ tr dr ts dz` |
| Nasals | 鼻音 | 3 | `m n ŋ` |
| Lateral | 舌边音 | 1 | `l` |
| Glides | 半元音 | 2 | `j w` |

**与教材表的唯一差异**：教材把 `ɒ`（hot）算作短单元音之一，没有 `ɚ`。
我们保留 `ɚ`（better 的卷舌 ə）并单列一组，原因是它承载美式弱读音；
换成 `ɒ` 要改音标归一规则（现在 `ɒ → ɑː` 是硬合并）、迁移 `phoneme_state` 里的旧行、
重生成索引，收益不抵成本。

### 二、录音

整套换成 symboldb.org 的 48 音录（提交 `dd220ad` 里那批 `vowel-* / consonant-* / diphthong-*`）：

- 47 段可用，文件仍按位次命名（`phoneme-01 … phoneme-46` + `phoneme-tr/dr/ts/dz`），
  只有内容被替换，`PHONEME_AUDIO` 的映射不变
- `ɚ` 没有 symboldb 版本，保留 pronounceonline 的原音，是目前唯一"外来"的一段
- 旧的第 43 段（`ŋ`）在替换时被编辑器占用，改用「改名 → 写新文件 → 删旧名」的写法落地

实测时长 811–2921 ms，不再有之前那种 0.3–0.4 s 的短剪辑。
`julebu` 自己的音频走 `api/audio`，未登录返回 401 / 登录页，拿不到，因此没按页面原声下载。

## 结果

- 音标 Tab 的分组、顺序与国内教材一致，学生按「长 / 短 / 合口 / 集中」的框架记
- 十一组各有独立配色（明暗两套），新增 `Centring Diphthongs`、`Lateral`、`Glides` 三组色板
- `phonemeGroupColor` / `phonemeGroupBg` 从 9 个 if 分支改成 3 张 `Map` 表，加组只改数据

## 代价

- 卡片变窄后 `/əʊ/ /oʊ/` 这类双字符主符号 + 双字符美式写法会顶到格子边缘：
  主符号 21 → 20，美式写法 18 → 16，并补 `TextOverflow.Ellipsis`
- 旧分组名（`Front/Back Vowels`、`Diphthongs`、`Liquids & Glides`）在
  `Scheduler.confusableSymbols` 里也用到，已同步改成新的元音组集合

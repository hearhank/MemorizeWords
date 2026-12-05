# 音标分组收成教材十组，单音录音整批换成 julebu 静态音源

> 部分取代 [0012](0012-phoneme-groups-follow-published-chart.md) 的「11 组」与「symboldb 录音」两节。

## 背景

0012 把分组改成 julebu 的 48 音标表顺序，但多留了一个 `R-colored Vowels` 组放 `ɚ`，
变成 11 组；录音用的是 symboldb，`ɚ` 还是外来的一段。

0012 里写着「julebu 自己的音频走 `api/audio`，未登录返回 401，拿不到」。这条结论是错的：
页面上的音标单音不走 TTS 接口，而是静态文件。

## 决策

### 一、分组回到十组

`ɚ` 归入 `Short Vowels` 末位（`typeCn` 记作「卷舌短元音」，配色沿用短元音），
`PHONEME_GROUPS` 与四张配色表去掉 `R-colored Vowels`。
现在分组、顺序与 julebu 页面完全一致：

| 组 | 数量 | 音标 |
|---|---|---|
| 长单元音 | 5 | `iː ɜː ɑː ɔː uː` |
| 短单元音 | 7 | `ɪ e æ ə ʌ ʊ ɚ` |
| 合口双元音 | 5 | `eɪ aɪ ɔɪ əʊ aʊ` |
| 集中双元音 | 3 | `ɪə eə ʊə` |
| 爆破音 | 6 | `p b t d k ɡ` |
| 摩擦音 | 10 | `f v θ ð s z ʃ ʒ h r` |
| 破擦音 | 6 | `tʃ dʒ tr dr ts dz` |
| 鼻音 | 3 | `m n ŋ` |
| 舌边音 | 1 | `l` |
| 半元音 | 2 | `j w` |

`ɒ` 仍并入 `ɑː`，不单独建条目（理由见下）。

### 二、录音换成 julebu 静态单音

页面播放器把音标归一成文件名后取 `<base>/<name>.aac`，实际地址是
`https://julebu.co/audio/phonemes/<name>.aac`（ADTS AAC，FFmpeg 编码，6–23 KB）。

- 按网页顺序重编号并带上音标符号（`phoneme-01-iː.aac` … `phoneme-48-w.aac`），扩展名随内容改成 `.aac`
- 页面自带的三个别名必须照抄：`ɔɪ → ɒɪ.aac`、`ɡ → g.aac`、`ɚ → ə.aac`
- `ɚ` 不采用页面的别名（那等于把 `ɚ` 读成 `ə`），保留原有 `phoneme-12.mp3`
- 旧的 `phoneme-*.mp3` 全部删除，`PHONEME_CLIP_EXTRA` 那四个特例一并去掉，
  `phonemeAudioFile()` 直接返回完整相对路径

### 三、音标 Tab 的格子只显示音标本身

取消格子里的美式写法小字（`/i/ /ɝ/ /ɑ/ …`）。`ɡ` 的「美式写法」其实就是同一个字母的
另一种字形，纯噪音。只有美式专用音 `ɚ` 继续带 `US`。

卡片（`CardView`）与练习浮层（`SoundPracticeView`）的美式对照保留，那里字够、也不挤。

## 代价

- `AVPlayer` 播 ADTS AAC 需要真机/模拟器验证；已在模拟器实测：无 `phoneme-play` 报错，
  媒体管线走 `FFmpegDemuxer + FFmpegAudioDecoders`，音频流正常创建与释放
- 单测里所有 `phonemeAudioFile()` 的期望值随编号变化，已同步
- `ɚ` 仍是唯一非 julebu 音源

## 为什么不加 `ɒ`

- `pep_dictionary.json` 里有 1920 处 `ɒ`，现在靠 `ipaSegments` 的 `.replace(/ɒ/g, 'ɑː')`
  一刀归一到 `ɑː`；拆开要同时改 `scripts/build-phoneme-index.py` 的映射表、
  重生成 `phoneme_index.json`、迁移 `phoneme_state` 里按符号记分的旧行
- 界面统一显示美式写法（hot 显示 `/hɑt/`），再给学生一个英式专用卡片会造成
  「卡片上是 `ɒ`、单词里是 `ɑ`」的错位
- 收益只是与教材表多一条对齐，成本是索引 + 计分 + 例词对齐三条链路

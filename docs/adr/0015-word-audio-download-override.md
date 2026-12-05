# 单词发音改用可下载的真人录音，TTS 只做兜底

## 背景

系统 TTS 对个别英文词读得不准（Han 报的是 `now` 听起来像 `no`）。应用传给引擎的文本是
`now`，词典 IPA 也是 `/ˈnaʊ/`，语音包是 `en_US person 8`，所以问题在音色本身，改文本无用。

之前的排序是「随包录音（只覆盖 82 个易混音词）→ TTS」，其余 6000+ 词全靠系统 TTS。

## 决策

### 一、在线查词弹窗加「试听 / 保存发音」

`WordLookupDialog` 顶部加两个动作：

- **试听**：直接流式播 `dict.youdao.com/dictvoice?type=2&audio=<word>`（与
  `scripts/fetch-word-audio.py`、julebu 页面同源），不落盘
- **保存发音**：把同一份音频下载到 `filesDir/word-audio/<fnv1a>.mp3`，之后这个词永久用录音

文件名用 FNV-1a 哈希，因为单词可能带空格、引号、斜杠。

### 二、播放优先级

新增 `AudioFacade.playWord(context, word, accent, force)`：

```
已下载的真人录音 → 随包录音（rawfile/words） → 系统 TTS
```

用在：单词卡自动朗读与喇叭、学习卡、音标卡的例词行。其他浏览类界面（词典、记录、单位详情）
仍是 TTS，等遇到具体问题再逐个接。

### 三、播放器

新增 `service/WordAudioPlayer`：一个极简 AVPlayer 封装，支持

- `playUrl(url)`：在线流（试听）
- `playFile(path)`：本地文件（`fs.openSync` + `fdSrc`，播放完关 fd）

不复用 `PhonemeAudio`：后者只处理 `resourceManager` 的 rawfile fd，混进去会把
「出问题换一段音频导致释放路径错」的风险带进音标播放。两者共用 `audioBusy` 的
`AUDIO_OWNER_VOICE` 锁，`AudioFacade.stopAll()` 一起停。

## 代价

- 首次保存需要联网（约 10 KB），失败时弹窗提示「下载失败，请检查网络」
- 缓存只增不减：删词条不会回收音频，换用户在设置里清数据会一并清掉
- 7892 个库词全部随包约 80 MB，所以不做预置，只能按需缓存

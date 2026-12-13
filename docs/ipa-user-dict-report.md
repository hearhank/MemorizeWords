# 用户词库音标审查报告（对照系统词库）

- 审查对象：**用户词库 = 补丁写入用户侧的 3636 条修正项**（`Words/src/main/resources/rawfile/ipa_patch.json`）
- 对照对象：系统词库 `Words/src/main/resources/rawfile/pep_dictionary.json`（7892 条，只读，未改动）
- 判定依据：`docs/ipa-uk-us.md`（DJ / K.K. 差异表）、`docs/ipa-audit.md`（历史审计）
- 审查方式：两名审查者分别负责英式（561 条）与美式（3192 条），逐条与系统词库原值对齐 + 规则前向重算 + 字符集与结构全量扫描 + 英美两栏交叉比对
- 明细报告：[ipa-report-uk.md](ipa-report-uk.md)、[ipa-report-us.md](ipa-report-us.md)
- 统计时间：2026-12-13

> 说明：仓库内没有设备上的 SQLite 用户库，本报告的「用户词库」指补丁生成、将被写入 `dict_edit` 的修正项；每条都能通过 `ipaBefore` / `ipaUsBefore` 与系统词条一一对应。

---

## 1. 总体结论

| 校验项 | 结果 |
| --- | --- |
| 改前值与系统词库一致（无过期、无漂移） | 英 561/561、美 3192/3192 |
| 改后值与规则函数输出逐字符一致（无手改） | 英 561/561、美 3192/3192 |
| 规则本身是否制造错误 | 英式 **3 条**、美式 **0 条** |
| 其余问题来源 | 均为**系统词库原有缺陷**，规则只是原样搬过来 |
| 英美两栏硬矛盾 | 0（重音冲突 0、儿化违规 0、`ɒ→ɑ/ɔ` 对应错 0） |

**一句话**：这批修正的「替换动作」是干净的；错的词主要是**词库原本就错**，以及英式有 3 条被规则误伤。

问题盘点（去重后按词计）：

| 判定 | 条数 | 说明 |
| --- | --- | --- |
| 确定错误 | **49** | 英式 23、美式 26（含 3 条规则误伤） |
| 需人工确认 | **73** | 英式 14、美式 59 |
| 记法/结构遗留（非单条错，属批量缺陷） | 约 500 | 短语连写 486、整条无重音 133、音标截断 7 等 |

---

## 2. 确定错误：英式（23 条）

### 2.1 本轮规则新引入（3 条，已按下表正确值写入补丁）

| 单词 | 当前值 | 应为 | 为什么错 |
| --- | --- | --- | --- |
| Grand Prix | `/ɡrɑːn ˈprɪ/` | `/ˌɡrɒn ˈpriː/` | 法语词尾 `-x` 不发音，末尾是 `/iː/`；「裸 i→ɪ」规则不该作用于此处 |
| i.e. | `/ˌaɪˈɪ:/` | `/ˌaɪˈiː/` | 原数据用了半角冒号 `:`，被当成短 i 改写成 `ɪ`；半角冒号本身也不是合法 IPA 符号 |
| National curriculum | `/ˈnæʃənəlkəˈrɪkjʊləm/` | `/ˈnæʃənəl kəˈrɪkjələm/` | `curriculum` 该处是 schwa `/ə/`，不是 `/ʊ/`；同库独立条目 `curriculum /kəˈrɪkjələm/` 可证 |

### 2.2 原数据本就错（20 条；其中 `social services`、`emergency services`、`vacuum cleaner` 已按本表写入补丁）

| 单词 | 当前值 | 应为 | 为什么错 |
| --- | --- | --- | --- |
| ice hockey | `/aɪs ˈhɔkɪ/` | `/ˈaɪs ˌhɒki/` | 英式 `hockey` 为 `/ˈhɒki/`；`ɔ` 无长音符号不成立 |
| comic book | `/ˈkɔmɪk bʊk/` | `/ˈkɒmɪk bʊk/` | `comic` 英式 `/ˈkɒmɪk/` |
| betting shop | `/ˈbetɪŋ ʃɔp/` | `/ˈbetɪŋ ʃɒp/` | `shop` 英式 `/ʃɒp/` |
| by-product | `/ˈbaɪprɔdʌkt/` | `/ˈbaɪ prɒdʌkt/` | `product` 英式 `/ˈprɒdʌkt/`，且缺词边界 |
| code of conduct | `/kəʊdɒvˈkɔndʌkt/` | `/ˌkəʊd əv ˈkɒndʌkt/` | 名词 `conduct` 英式 `/ˈkɒndʌkt/`；`ɒv` 应为 `əv` |
| op. cit. | `/ˈɔpsɪt/` | `/ˌɒp ˈsɪt/` | 读作 opere citato，首元音为 `ɒ` |
| status quo | `/steɪtəs ˈkwəj/` | `/ˌsteɪtəs ˈkwəʊ/` | `quo`=`/kwəʊ/`；原库把 `ʊ` 误抄成 `j` |
| de facto | `/deɪˈfæktəj/` | `/ˌdeɪ ˈfæktəʊ/` | 同上，`-o` 是 `/əʊ/` 不是 `əj` |
| bona fide | `/bəjnə ˈfaɪdɪ/` | `/ˌbəʊnə ˈfaɪdi/` | `bo-` 为 `/bəʊ/`（原库误抄 `әj`）；词尾 `-e` 读 `/i/` |
| fallopian tube | `/fəˈləjpɪən/` | `/fəˈləʊpiən tjuːb/` | `-llo-` 为 `/ləʊ/`，且整条漏了 `tube` |
| upside down | `/ʌpsaɪdˈdajn/` | `/ˌʌpsaɪd ˈdaʊn/` | `down` 是 `/daʊn/`；同库 `upside-down` 写法正确，两条自相矛盾 |
| fiscal year | `/ˈfɪskəl jɜː/` | `/ˈfɪskəl jɪə/` | `year` 是 `/jɪə/`；`əː→ɜː` 把原本就错的 `jəː` 固化成 `jɜː` |
| wishful thinking | `/ˈwɪʃfjl/` | `/ˈwɪʃfl ˈθɪŋkɪŋ/` | `fjl` 不是合法辅音串，且漏了 `thinking` |
| social services | `/ˈsəʊʃəl /ˈsɜːvɪsɪs//` | `/ˌsəʊʃəl ˈsɜːvɪsɪz/` | 双斜杠 `//`、词内又出现 `/`，词尾应为 `ɪz` |
| emergency services | `/ɪˈmɚdʒənsɪ /ˈsɜːvɪsɪs//` | `/ɪˈmɜːdʒənsi ˈsɜːvɪsɪz/` | 英式栏混入 K.K. 专符 `ɚ`；`-cy` 是 happy 元音不应变 `ɪ`；斜杠同上 |
| vacuum cleaner | `/ˈˈvækjʊəmˈkliːnə/` | `/ˈvækjuːm ˈkliːnə/` | 词首连续两个 `ˈ`；`-uum` 为 `/juːm/` |
| track record | `/trækrɪˈkɔːd/` | `/ˈtræk rekɔːd/` | `record` 作名词重音在首音节，且缺词边界 |
| White Paper | `/hwaɪtˈpeɪpə/` | `/ˌwaɪt ˈpeɪpə/` | `hw` 是 K.K. 写法，DJ 用 `/w/` |
| black and white | `/blækændhwaɪt/` | `/ˌblæk ən ˈwaɪt/` | 同上；`and` 弱读为 `ən` |
| man date | `/mændeɪt/` | 词条应为 `mandate` `/ˈmændeɪt/` | 词条断词错误，音标对应的是 `mandate` |

同类断词问题（词条字段而非音标）：`main land`、`new found`、`high lands`、`head way`、`ground work`、`break down`、`school boy`。

---

## 3. 确定错误：美式（26 条）

### 3.1 重音符号落在音节内部（17 条，已按下表写入补丁）

判定依据：`ˈ` / `ˌ` 必须站在音节首；夹在元音与其后韵尾辅音之间（如 `ə ˈ m`、`ʊ ˌ t`）在任何方案里都不成立。

| 单词 | 当前值 | 应为 |
| --- | --- | --- |
| computer game | `/kəˈmpjutɚˈɡeɪm/` | `/kəmˈpjutɚ ˈɡeɪm/` |
| personal computer | `/ˈpɝsɪnəlkəˈmpjutɚ/` | `/ˈpɝsɪnəl kəmˈpjutɚ/` |
| consumer goods | `/kəˈnsumɚˈɡʊdz/` | `/kənˈsumɚ ˈɡʊdz/` |
| Conservative Party | `/kəˈnsɝvətɪvˈpɑrti/` | `/kənˈsɝvətɪv ˈpɑrti/` |
| constituent assembly | `/kəˈnstɪtʃuəntəˈsembli/` | `/kənˈstɪtʃuənt əˈsembli/` |
| concentration camp | `/ˌkɑnsəˈntreɪʃənˈkæmp/` | `/ˌkɑnsənˈtreɪʃən ˈkæmp/` |
| quality control | `/ˈkwɑlətikəˈntroʊl/` | `/ˈkwɑləti kənˈtroʊl/` |
| aircraft carrier | `/ˈeˌrkræftˈkæriɚ/` | `/ˈerkræft ˈkæriɚ/` |
| American football | `/əˈmerəkənˈfʊˌtbɔl/` | `/əˈmerəkən ˈfʊtbɔl/` |
| contact lens | `/ˈkɑˌntæktˈlenz/` | `/ˈkɑntækt ˈlenz/` |
| greenhouse effect | `/ˈɡriˌnhaʊsɪˈfekt/` | `/ˈɡrinhaus ɪˈfekt/` |
| greenhouse gas | `/ˈɡriˌnhaʊsˈɡæs/` | `/ˈɡrinhaus ˈɡæs/` |
| income support | `/ˈɪˌnkʌmsəˈpɔrt/` | `/ˈɪnkʌm səˈpɔrt/` |
| Inland Revenue | `/ˈɪˌnlændˈrevəˌnu/` | `/ˈɪnlænd ˈrevənu/` |
| father-in-law | `/ˈfɑðɚɪˌnlɔ/` | `/ˈfɑðɚ ɪn lɔ/` |
| Sunday school | `/ˈsʌˌndeɪˈskul/` | `/ˈsʌndeɪ ˈskul/` |
| artificial intelligence | `/ˌɑrtəˈfɪʃəlˌɪˈntelədʒəns/` | `/ˌɑrtəˈfɪʃəl ɪnˈtelədʒəns/` |

### 3.2 两个读音被 `ˌ` 拼进同一条（5 条，已按下表写入补丁）

一条音标只能有一个读音；多读音应另设字段或分号，不能用 `ˌ` 当分隔符。

| 单词 | 当前值 | 应为 |
| --- | --- | --- |
| disservice | `/dɪsˈsɝvɪsˌdɪˈsɝvɪs/` | `/dɪsˈsɝvɪs/` |
| ion | `/ˈaɪənˌˈaɪɑn/` | `/ˈaɪən/` |
| playroom | `/ˈpleɪrumˌˈpleɪrʊm/` | `/ˈpleɪrum/` |
| researcher | `/ˈrisɝtʃərˌrɪˈsɝtʃər/` | `/ˈrisɝtʃɚ/` |
| unusually | `/ʌnˈjuʒuəliˌʌnˈjuʒəli/` | `/ʌnˈjuʒuəli/` |

### 3.3 词条与音标不符（2 条，已按下表写入补丁）

| 单词 | 当前值 | 问题 |
| --- | --- | --- |
| Dr | `/ˈdraɪv/` | 该词是 doctor 的缩写（应为 `/ˈdɑktɚ/` 或按字母读），读音却写成 `drive` |
| first-rate | `/ˌfɝˈstreɪt/` | 丢了 `s` 后的 `t` 结构，且重音位置错（应为 `/ˌfɝstˈreɪt/`） |

### 3.4 拼写有 r、美式缺 r（2 条，均在补丁范围外）

| 单词 | 当前值 | 应为 |
| --- | --- | --- |
| comfortable | `/ˈkʌmftəbl/` | `/ˈkʌmftɚbl/` |
| uncomfortable | `/ʌnˈkʌmftəbəl/` | `/ʌnˈkʌmftɚbəl/` |

### 3.5 非 K.K. 写法残留（2 条，已按 Cambridge 补入）

`drawing board`、`drawing room`：`ɔː+ɪ` 删长音会与二合元音 `ɔɪ` 同形，原本被工具刻意排除、美式栏仍带 `ː`。现按 Cambridge 发音页核定为 `/ˈdrɔɪŋ ˌbɔːd/`、`/ˈdrɔɪŋ ˌbɔrd/`（room 同理），与库内单条 `drawing /ˈdrɔɪŋ/` 写法一致，已在补丁中整条替换。

---

## 4. 需要你拍板的口径问题（不是硬错误）

| 议题 | 影响面 | 说明 |
| --- | --- | --- |
| `/ju/` 被一律转成 `/jʊ/` | 英式 14 条 | `further education`、`fossil fuel`、`sexual harassment`、`vacuum cleaner`、`mutual fund`、`virtual reality` 等。DJ 惯例多写 `/ju/` 或 `/juː/`，属取向差异 |
| DRESS 元音仍写 `e` | 美式 1439 条（1286 处） | K.K. 规范应写 `ɛ`，但 `e` 与 `eɪ` 同符，不能盲替换；另有 13 条同一条内 `e` 一符两音（`compensate /ˈkɑmpenseɪt/`） |
| 短语连写、无词边界 | 英式 486 条 | `acid rain /ˈæsɪdreɪn/`，无法逐词对齐与标注词重音 |
| 整条没有 `ˈ` | 英式 133 条 | `cold war /kəʊldwɔː/`，复合短语应有重音 |
| ASCII `g` 与 `ɡ` 并存 | 英式 37 条（全库 53） | `big deal /bɪgdiːl/`，纯字形不统一 |
| `j` 被当作 `ʊ` | 英式 7 条 | `status quo`、`de facto`、`upside down` 等，源自原库误抄 |
| 音标截断 | 英式 7 条 | `answering machine` 只有前半段；`sleeping bag`、`steering wheel` 同类 |

---

## 5. 建议的修复顺序

1. ~~先修 3 条规则误伤~~（已完成）：`Grand Prix`、`i.e.`、`National curriculum` 已改为按人工指定值写入（脚本 `UK_OVERRIDE`，规则标签 `uk_manual`），补丁内取值为 `/ˌɡrɒn ˈpriː/`、`/ˌaɪˈiː/`、`/ˈnæʃənəl kəˈrɪkjələm/`；补丁条目 3497 → 3500。
2. **修结构性错误**（已完成 27 条）：美式 17 条重音错位 + 5 条双读音（第 3.1、3.2 节）；英式 2 条双斜杠与 1 条连续双 `ˈ`（第 2.2 节的 `social services`、`emergency services`、`vacuum cleaner`）；词条读音错 2 条（第 3.3 节 `Dr`、`first-rate`）。全部走 `uk_manual` / `us_manual` 人工指定值，补丁 3500 → 3502 条。
3. **定 `/jʊ/` 与 DRESS `e` 的口径**：这两项决定后可以批量处理，影响面最大（14 + 1439）。
4. **短语层面单独一轮**：分词、补重音、补截断（约 500 条），不适合脚本盲改，建议按词条清单人工或半自动处理。
5. 每轮改完复跑同一套校验：改前值对齐、规则前向重算、残留扫描三项都应为 0 偏差。

---

## 6. 复核时容易误判的点（已排除）

- `courage /ˈkɝɪdʒ/` 并非「吞掉 r」：K.K. 的 `ɝ` 自带卷舌，`hurry/worry/current` 类主流写法就是 `/ˈhɝɪ/`、`/ˈwɝɪ/`、`/ˈkɝənt/`。
- `abroad /əˈbrɔd/` 并不缺 r：r 属 `br` 音节首。
- 词尾 `-i → -ɪ`（`big city /bɪgˈsɪtɪ/`，61 条）库内本就以 `-ɪ` 为主（828 vs 61），属统一而非改错。
- `aɪə` / `aʊə` / `eɪə` 是合法序列，不是拆错（`science fiction /ˈsaɪəns/`）。
- 美式 329 条含两个 `ˈ` 的条目绝大多数是多词短语（`all right /ˈɔlˈraɪt/`），属常规写法。

---

## 7. 在线核对补齐缺失音标（216 条）

### 7.1 范围与做法

系统词库里有 216 条词条缺音标：英式缺、美式有 8 条；英式有、美式缺 109 条；两栏都缺 99 条（含 `drawing board`、`drawing room`）。按你的要求逐词到在线词典核对，结果落到脚本的独立输入文件，再由脚本写入补丁：

| 环节 | 文件 | 说明 |
| --- | --- | --- |
| 在线核对结果 | `tools/ipa-online.json` | 216 条，字段 `word` / `ipa` / `ipaUs` / `source` / `confidence` |
| 规则脚本 | `tools/ipa-normalize.js` | `loadOnline()` 载入上表；只填**空字段**，已有值一律不覆盖 |
| 例外 | `ONLINE_REPLACE` | `drawing board`、`drawing room` 原值是错的（不是缺失），整条替换 |
| App 侧读取 | `DictionaryStore.applyIpaPatch()`（已于 2026-12-13 随补丁机制移除） | 补丁文件外层是 `{ note, generatedAt, total, items }`，读取时取 `items`；改前值为空字符串表示「原词库该字段为空」，照样按当前值相等校验后写入用户词库副本 |

来源以 Cambridge 发音页为主，Oxford Learner's、Collins、Merriam-Webster、dictionary.com 补充。四批共 218 条核对记录，可信度 high 193、medium 21、low 1、none 3；medium 多为词典无独立条目的短语（`sold out`、`standing ovation`、`wrought iron`），按词条组合并标注来源。

### 7.2 结果

| 指标 | 补丁前 | 补丁后 |
| --- | --- | --- |
| 补丁条目 | 3502 | **3636** |
| 含英式修正 | 561 | **674** |
| 含美式修正 | 3192 | **3403** |
| 需要人工复核（apply=no） | 2 | **0** |

### 7.3 校验

| 校验项 | 结果 |
| --- | --- |
| `ipaBefore` / `ipaUsBefore` 与系统词库逐条一致 | 3636 / 3636 |
| 在线核对值是否真的写入（空字段补值） | 216 / 216 |
| 应用后美式残留 `ː` / `ɒ` / 闪音符 / 音节点 | 0 |
| 应用后英式残留 `ɝ` / `ɚ` | 0 |
| `ɝ` / `ɚ` 后仍紧跟 `r` | 0 |
| 斜杠结构异常（非正好一对） | 0 |
| `hvigorw assembleHap` | BUILD SUCCESSFUL |

### 7.4 复查：逐条比对 216 条（2026-12-13）

对写入的 311 个字段（英 105、美 206）做了逐条比对，结论如下。

| 类别 | 条数 | 处理 |
| --- | --- | --- |
| 断词错误（`amino acid` 美式 `/əˌmi noʊ/` 空格插进 amino 内部） | 1 | 已改为 `/əˌminoʊ ˈæsɪd/`（Cambridge） |
| 非空字段仍是错值（截断 7 条 + 结构错 6 条） | 13 | 已按 `uk_manual` / `us_manual` 写入，见下表 |
| 词边界/次重音与词典原样略有出入（读音不错） | 6 | 已按库内「词间空格 + 次重音」口径统一，见下表 |
| 仍为空 | 2 | `cance`、`equipe` |
| 正常 | 其余全部 | — |

已修 13 条（Cambridge 均逐条核实）：

| 词条 | 原值 | 改为 |
| --- | --- | --- |
| answering machine（英） | `/ˈɑːnsərɪŋ/` | `/ˈɑːnsərɪŋ məˌʃiːn/` |
| sleeping bag（英） | `/ˈsliːpɪŋ/` | `/ˈsliːpɪŋ ˌbæɡ/` |
| steering wheel（英） | `/ˈstɪərɪŋ/` | `/ˈstɪərɪŋ ˌwiːl/` |
| vested interest（英） | `/ˈvestɪd/` | `/ˌvestɪd ˈɪntrest/` |
| wishful thinking（英） | `/ˈwɪʃfjl/` | `/ˌwɪʃfəl ˈθɪŋkɪŋ/` |
| fallopian tube（英） | `/fəˈləjpɪən/` | `/fəˌləʊpiən ˈtʃuːb/` |
| Alzheimer's Disease（英/美） | `/ˈæltshaɪməz/`、`/ˈɔltsˌhɑɪmərz/` | `/ˈæltshaɪməz dɪˈziːz/`、`/ˈɔltsˌhɑɪmərz dɪˈziz/` |
| high tech（英） | `/tek/` | `/ˌhaɪ ˈtek/` |
| ad hoc（英） | `/ˈædˈhɔk/` | `/ˌæd ˈhɒk/` |
| de facto（英） | `/deɪˈfæktəj/` | `/ˌdeɪ ˈfæktəʊ/` |
| status quo（英） | `/steɪtəs ˈkwəj/` | `/ˌsteɪtəs ˈkwəʊ/` |
| upside down（英） | `/ʌpsaidˈdajn/` | `/ˌʌpsaɪd ˈdaʊn/` |
| well-known（美） | `/ˈweˈlnoʊn/` | `/ˌwel ˈnoʊn/` |

词边界 6 条已统一（音素不动，只改词间切分与次重音）：

| 词条 | 原值 | 改为 |
| --- | --- | --- |
| best seller | `/ˌbestˈselə/`、`/ˌbestˈselɚ/` | `/ˌbest ˈselə/`、`/ˌbest ˈselɚ/` |
| comic book（美） | `/ˈkɑmɪkˌbʊk/` | `/ˈkɑmɪk ˌbʊk/` |
| show jumping | 英 `/ʃəʊ ˈdʒʌmpɪŋ/`、美 `/ˈʃoʊdʒʌmpɪŋ/` | `/ˈʃəʊ ˌdʒʌmpɪŋ/`、`/ˈʃoʊ ˌdʒʌmpɪŋ/` |
| trade unionist | 英 `/treɪd ˈjuːnjənɪst/`、美 `/ˌtreɪdˈjuniənɪst/` | `/ˌtreɪd ˈjuːnjənɪst/`、`/ˌtreɪd ˈjuniənɪst/` |
| unheard of（美） | `/ʌnˈhɝdˌʌv/` | `/ʌnˈhɝd əv/` |
| uh huh | `/ʌˈhʌ/` | `/ʌ ˈhʌ/` |

英式裸 `ɔ` 共处理 11 条：其中 10 条归一为 `ɒ`（`ad hoc`、`betting shop`、`by-product`、`CD-ROM`、`code of conduct`、`comic book`、`death squad`、`ice hockey`、`op. cit.`、`unheard of`）；`food processor` 按 Cambridge 是 `əʊ`（`/ˈfuːd ˌprəʊsesə/`），不做 ɔ→ɒ。改完补丁内英式裸 `ɔ`（非 `ɔː`/`ɔɪ`）残留为 0。

### 7.5 仍未解决

| 项 | 说明 |
| --- | --- |
| `cance`、`equipe` | Cambridge / Oxford / Collins 均无条目（疑似词条本身拼写有误），音标仍为空；补丁不写空值 |
| 其余批量口径问题 | 第 4 节各项（DRESS `e`、短语连写、整条无重音等）本轮未动 |
# 英式音标修正审查报告（`ipa_patch.json` · 561 条）

- 审查对象：`Words/src/main/resources/rawfile/ipa_patch.json` 中带 `ipa` / `ipaBefore` 的 **561** 条英式修正
- 对照源：系统词库 `pep_dictionary.json`（7892 条，只读）、`docs/ipa-uk-us.md`（DJ / K.K. 对照）、`docs/ipa-audit.md`（历史审计）
- 审查方式：脚本读 JSON 做规则前向重算 + 字符集/结构全量扫描 + 词族与英/美字段交叉比对（临时脚本只读，未改动任何数据文件）
- 统计时间：2026-12-13

> 口径说明：本报告的数字（3500 / 561 / 3192）是**在线补齐音标之前**的快照。当前补丁为 3636 条（英式 674、美式 3403），在线补齐的 216 条见 `docs/ipa-user-dict-report.md`，本报告未重算。

---

## 1. 概览

### 1.1 规模与规则命中

| 指标 | 数值 |
| --- | --- |
| 补丁条目总数 | 3500（含 `ipaUs` 的 3192 条，其中 253 条英、美两栏同时修正） |
| 本次审查的英式条目 | **561** |
| `ipaBefore` 与系统词库 `ipa` 不一致 | **0**（before 未漂移，可信任） |
| 按规则集前向重算 `after` 与文件实际值不一致 | **0**（561 条全部由规则生成，无人手改写痕迹） |
| 规则替换命中总次数 | 1112 次（同一条可命中多条规则） |

### 1.2 按规则分布

| 规则 | 命中条数 | 典型例证 |
| --- | --- | --- |
| 裸 `i` → `ɪ` | 472 | `acid rain /ˈæsidrein/ → /ˈæsɪdreɪn/` |
| 裸 `u` → `ʊ` | 156 | `American football …ˈfutbɔːl/ → …ˈfʊtbɔːl/` |
| `ei` → `eɪ` | 128 | `A level /eiˈlevl/ → /eɪˈlevl/` |
| `ai` → `aɪ` | 105 | `air strike /eəstraik/ → /eəstraɪk/` |
| `əu` → `əʊ` | 78 | `amino acid /…nəu ˈæsid/ → /…nəʊ ˈæsɪd/` |
| `əː` → `ɜː` | 58 | `ground work /…wəːk/ → /…wɜːk/` |
| `au` → `aʊ` | 54 | `air power /eəˈpauə/ → /eəˈpaʊə/` |
| `iə` → `ɪə` | 29 | `answering machine /ˈɑːnsəriŋ/ → /ˈɑːnsərɪŋ/` |
| `uə` → `ʊə` | 19 | `rush hour /rʌʃauə/ → /rʌʃaʊə/` |
| `ɔi` / `ɒi` → `ɔɪ` | 13 | `oil slick /ɔil slik/ → /ɔɪl slɪk/` |

### 1.3 转换彻底性（全库英式字段）

| 残留项 | 修正前 | 修正后 |
| --- | --- | --- |
| 旧 ASCII 记法（`ei/ai/au/əu/ɔi/ɒi/iə/uə/əː`） | 399 条 | **0 条** |
| 裸 `i`（非 iː） | 474 条 | **2 条**（`drawing board`、`drawing room`，不在本补丁范围内） |
| 裸 `u`（非 uː） | 156 条 | **0 条** |
| ASCII `g`（回尾） | 53 条 | 53 条（本轮未处理） |
| 无任何主重音 `ˈ` | 2046 条 | 2046 条（本轮未处理） |

结论：**记法替换这一步做得干净且完整**，未见漏替换、半替换。

### 1.4 问题总数

| 判定 | 条数 |
| --- | --- |
| 完全无问题 | 58 |
| **由本次规则引入的确定错误** | **3** |
| **由本次规则引入、需人工确认** | **14** |
| 记法/结构遗留（ASCII g、j 当 ʊ、ɔ/ɒ 混用、K.K. 符号等，与本轮规则无关） | 174（含与上重叠者） |
| 多词短语音标连写（系统词库继承缺陷，规则不涉及） | 486 |

---

## 2. 问题分类表

| # | 类别 | 条数 | 代表性例证（word \| before → after \| 为什么错） |
| --- | --- | --- | --- |
| 1 | 规则误伤（单字读音被改坏） | 3 | `Grand Prix` \| `/ɡrɑːn ˈpri/ → /ɡrɑːn ˈprɪ/` \| 法语词尾 `-x` 不发音，`i` 是 `/iː/`，被"裸 i→ɪ"误改；且 `ɑː` 应为 `ɒ` |
| | | | `i.e.` \| `/ˌaɪˈi:/ → /ˌaɪˈɪ:/` \| 原数据用 ASCII 冒号 `:` 而非 `ː`，规则把 `i` 当短音改成 `ɪ`，应为 `/ˌaɪˈiː/` |
| | | | `National curriculum` \| `/…kəˈrikjuləm/ → /…kəˈrɪkjʊləm/` \| `curriculum` 该处是 schwa `/ə/`（同库单条 `curriculum /kəˈrɪkjələm/` 可证），不是 `/ʊ/` |
| 2 | 规则可疑：`/ju/` 序列一律转成 `/jʊ/` | 14 | `further education` \| `…ˌedjuˈkeiʃən/ → …ˌedjʊˈkeɪʃən/` \| DJ 惯例是 `/ju/` 或 `/juː/`；同类：`sex education`、`mutual fund`、`fossil fuel`、`sexual harassment/intercourse`、`vacuum cleaner`、`constituent assembly`、`communism`、`security guard`、`social security`、`virtual reality`、`molecular biology`、`musical instrument`（`ɪnstrʊmənt`，该词原库 raw 有 ʊ 变体，故仅作待确认） |
| 3 | 字形不统一：ASCII `g` 与 IPA `ɡ` | 37 | `big deal` \| `/bigdiːl/ → /bɪgdiːl/` \| 同批内 `global warming` 用 `ɡ`，两套并存（全库 `g` 53 条 / `ɡ` 480 条） |
| 4 | `j` 当作 `ʊ`（原数据缺陷，规则照着保留） | 7 | `status quo` \| `/steitəs ˈkwəj/ → /steɪtəs ˈkwəj/` \| 应为 `/ˈkwəʊ/`，`j` 是从 `ʊ` 误抄；同类 `de facto`、`bona fide`、`fallopian tube`、`upside down`、`wishful thinking`、`fiscal year` |
| 5 | `ɔ` 与 `ɒ` 混用（英式该用 `ɒ` 却写 `ɔ`，且无长音符号） | 6 | `ice hockey` \| `/ais ˈhɔki/ → /aɪs ˈhɔkɪ/` \| 应为 `ˈhɒkɪ`；同类 `betting shop`(`ʃɔp`)、`comic book`(`ˈkɔmɪk`)、`by-product`(`prɔdʌkt`)、`code of conduct`(`kɔndʌkt`)、`op. cit.`(`ˈɔpsɪt`) |
| 6 | K.K. 特征混进英式栏 | 3 | `White Paper` \| `/hwaitˈpeipə/ → /hwaɪtˈpeɪpə/` \| `hw` 是 K.K. 写法，DJ 应为 `/waɪt/`；`black and white` 同。`emergency services` 的 `/ɪˈmɚdʒənsi/` 混入 K.K. 专符 `ɚ` |
| 7 | 斜杠/结构异常 | 2 | `social services` \| `/ˈsəuʃəl /ˈsɜːvɪsis// → /ˈsəʊʃəl /ˈsɜːvɪsɪs//` \| 一条里塞了两个斜杠对，`//` 结尾；`emergency services` 同样 |
| 8 | 整条无主重音 `ˈ` | 133 | `cold war` \| `/kəuldwɔː/ → /kəʊldwɔː/` \| 复合短语应有重音，如 `/ˌkəʊld ˈwɔː/`；同类 `air base`、`first aid`、`head of state`、`some day`… |
| 9 | 主重音过多/重复 | 3 | `vacuum cleaner` \| `/ˈˈvækjuəmˈkliːnə/ → /ˈˈvækjʊəmˈkliːnə/` \| 词首连续两个 `ˈ`，明显录入错误；`National Health Service` 出现 3 个 `ˈ` |
| 10 | 多词短语连写、无词边界 | 486 | `acid rain` \| `/ˈæsidrein/ → /ˈæsɪdreɪn/` \| 两个词粘成一串，无法逐词对齐；`balance of power`、`artificial intelligence` 等同 |
| 11 | 音标被截断（只录了前半段） | 7 | `answering machine` \| `/ˈɑːnsəriŋ/ → /ˈɑːnsərɪŋ/` \| 缺 `machine`；同类 `sleeping bag`、`steering wheel`、`vested interest`、`wishful thinking`、`fallopian tube`、`Alzheimer's Disease` |
| 12 | 与美式字段矛盾 | **0** | 253 条同时含两栏的条目中：重音位置冲突 0、`ɒ` 对应错 0、英式带卷舌 r 0、美式残留 `ː/ɒ/ɜ/əʊ` 0。仅 `communism` 一处音素数不齐（英 `/ˈkɒmjʊnɪzm/` 少了 schwa，美 `/ˈkɑmjənɪzəm/`） |
| 13 | 词条与音标不匹配 | 1 | `man date` \| `/mændeit/ → /mændeɪt/` \| 这是 `mandate` 被错误断词（同类断词：`main land`、`new found`、`high lands`、`head way`、`ground work`、`break down`、`school boy`） |

### 复核时排除的假阳性（不计错）

1. 词尾 `-i` → `-ɪ` 共 61 条（`big city /bɪgˈsɪtɪ/`）**不算错**：本库英式字段本来就以 `-ɪ` 为主（828 条 `-ɪ` vs 61 条 `-i`），本批恰好把这 61 条统一了；与 Oxford 的 `/i/` 写法不同，但库内一致。
2. `aɪə` / `aʊə` / `eɪə`（`science fiction /ˈsaɪənsˈfɪkʃən/`、`rush hour /rʌʃaʊə/`）是合法序列，不是拆错。
3. `ɪə` / `ʊə` 多数由 `i+ə` / `u+ə` 转来，符号本身仍成立（`grand jury /grændˈdʒʊərɪ/`、`life assurance /laɪfəˈʃʊərəns/`）。
4. 英式栏未出现"该没有 r 却有 r"的非儿化违规（0 条）。
5. `oil tanker /ɒil…/ → /ɔɪl…/` 属正确的 `ɒi→ɔɪ`，不是误伤。

---

## 3. 「确定错误」清单

| # | word | 当前值 | 应为 | 依据 |
| --- | --- | --- | --- | --- |
| 1 | `Grand Prix` | `/ɡrɑːn ˈprɪ/` | `/ˌɡrɒn ˈpriː/` | 词尾 `x` 不发音，英式元音为 `/iː/`；`i→ɪ` 规则不应作用于此处 |
| 2 | `i.e.` | `/ˌaɪˈɪ:/` | `/ˌaɪˈiː/` | 原数据用了 ASCII 冒号 `:`，规则误判 `i` 为短音；半角冒号本身也不是合法 IPA 符号 |
| 3 | `National curriculum` | `/ˈnæʃənəlkəˈrɪkjʊləm/` | `/ˈnæʃənəl kəˈrɪkjələm/` | 同库独立条目 `curriculum /kəˈrɪkjələm/`；词族自查证该处为 schwa |
| 4 | `ice hockey` | `/aɪs ˈhɔkɪ/` | `/ˈaɪs ˌhɒki/` | `hockey` 英式为 `/ˈhɒki/`，`ɔ` 无长音符号不成立 |
| 5 | `comic book` | `/ˈkɔmɪk bʊk/` | `/ˈkɒmɪk bʊk/` | `comic` 英式 `/ˈkɒmɪk/` |
| 6 | `betting shop` | `/ˈbetɪŋ ʃɔp/` | `/ˈbetɪŋ ʃɒp/` | `shop` 英式 `/ʃɒp/` |
| 7 | `by-product` | `/ˈbaɪprɔdʌkt/` | `/ˈbaɪ prɒdʌkt/` | `product` 英式 `/ˈprɒdʌkt/`；另缺词边界与第二重音 |
| 8 | `code of conduct` | `/kəʊdɒvˈkɔndʌkt/` | `/ˌkəʊd əv ˈkɒndʌkt/` | `conduct`（名词）英式 `/ˈkɒndʌkt/`；`ɒv` 应为 `əv` |
| 9 | `op. cit.` | `/ˈɔpsɪt/` | `/ˌɒp ˈsɪt/` | 缩写读作 opere citato，首元音为 `ɒ` |
| 10 | `status quo` | `/steɪtəs ˈkwəj/` | `/ˌsteɪtəs ˈkwəʊ/` | `quo` = `/kwəʊ/`；原库 raw `steitәs 'kwәj` 就把 `ʊ` 抄成了 `j` |
| 11 | `de facto` | `/deɪˈfæktəj/` | `/ˌdeɪ ˈfæktəʊ/` | 同上，`-o` 为 `/əʊ/`，不是 `əj` |
| 12 | `bona fide` | `/bəjnə ˈfaɪdɪ/` | `/ˌbəʊnə ˈfaɪdi/` | `bo-` 为 `/bəʊ/`（raw 误抄 `әj`）；词尾 `-e` 读 `/i/` |
| 13 | `fallopian tube` | `/fəˈləjpɪən/` | `/fəˈləʊpiən tjuːb/` | `-llo-` 为 `/ləʊ/`；且整条漏了 `tube` |
| 14 | `upside down` | `/ʌpsaɪdˈdajn/` | `/ˌʌpsaɪd ˈdaʊn/` | `down` 为 `/daʊn/`；同库 `upside-down /ˈʌpsaɪdˈdaʊn/` 写法正确，两条自相矛盾 |
| 15 | `fiscal year` | `/ˈfɪskəl jɜː/` | `/ˈfɪskəl jɪə/` | `year` 是 `/jɪə/`；`əː→ɜː` 把原本就错的 `jəː` 固化成了 `jɜː` |
| 16 | `wishful thinking` | `/ˈwɪʃfjl/` | `/ˈwɪʃfl ˈθɪŋkɪŋ/` | `fjl` 不是合法辅音串；且漏了 `thinking` |
| 17 | `social services` | `/ˈsəʊʃəl /ˈsɜːvɪsɪs//` | `/ˌsəʊʃəl ˈsɜːvɪsɪz/` | 双斜杠 `//`、词内又出现 `/`；词尾应为 `ɪz` |
| 18 | `emergency services` | `/ɪˈmɚdʒənsɪ /ˈsɜːvɪsɪs//` | `/ɪˈmɜːdʒənsi ˈsɜːvɪsɪz/` | 英式栏混入 K.K. 专符 `ɚ`；`i` 是 `-cy` 的 happy 元音不应变 `ɪ`；同 #17 的斜杠问题 |
| 19 | `vacuum cleaner` | `/ˈˈvækjʊəmˈkliːnə/` | `/ˈvækjuːm ˈkliːnə/` | 词首连续两个 `ˈ`；`vacuum` 元音为 `/juː/`；`cleaner` 应带重音 |
| 20 | `track record` | `/trækrɪˈkɔːd/` | `/ˈtræk rekɔːd/` | `record` 作名词重音在首音节，且缺词边界 |
| 21 | `White Paper` | `/hwaɪtˈpeɪpə/` | `/ˌwaɪt ˈpeɪpə/` | `hw` 是 K.K. 写法，英式统一用 `/w/` |
| 22 | `black and white` | `/blækændhwaɪt/` | `/ˌblæk ən ˈwaɪt/` | 同上 `hw`；`and` 弱读为 `ən` |
| 23 | `man date` | `/mændeɪt/` | 词条应为 `mandate`，`/ˈmændeɪt/` | 词条本身断词错误（与 `mændeɪt` 才对得上） |

> 说明：#1–#3 是本轮规则**新引入**的；#4–#23 是原数据错误，本轮规则未修复（部分还随规则一并变化），因此不能算作"这批修正造成的错"。

---

## 4. 「需人工确认」清单

| # | word | 当前值 | 疑点 |
| --- | --- | --- | --- |
| 1 | `further education` | `/ˈfɜːðəˌedjʊˈkeɪʃən/` | `/ju/` 写成 `/jʊ/` 是否接受；`DJ/EPD` 通常作 `ˌedjuˈkeɪʃn` |
| 2 | `sex education` | `/seksˌedjʊˈkeɪʃən/` | 同上 |
| 3 | `mutual fund` | `/ˈmjuːtʃʊəlfʌnd/` | `mutual` 通常 `/ˈmjuːtʃuəl/`，`ʊ` 是否保留 |
| 4 | `fossil fuel` | `/ˈfɒsəlˈfjʊəl/` | `fuel` 通常 `/ˈfjuːəl/`；同库美式为 `/ˈfjuːəl/` |
| 5 | `sexual harassment` | `/ˈseksjʊəl ˈhærəsmənt/` | `sexual` 通常 `/ˈsekʃuəl/`，用 `ʊ` 属另派写法 |
| 6 | `sexual intercourse` | `/ˈsekʃʊəlˈɪntəkɔːs/` | 同上 |
| 7 | `vacuum cleaner` | `…ˈvækjʊəm…` | 同 #3（`-uum` 通常 `/juːm/`） |
| 8 | `constituent assembly` | `/kənˈstɪtjʊəntəˈsemblɪ/` | `constituent` 通常 `/kənˈstɪtjuənt/`，`ʊ` 可否接受 |
| 9 | `communism` | `/ˈkɒmjʊnɪzm/` | `-ism` 一般带 schwa `/ɪzəm/`，当前省略；`jʊ` 亦待定 |
| 10 | `security guard` / `social security` | `/sɪˈkjʊrɪtɪ/` | `security` 通常 `/sɪˈkjʊərəti/`，缺 `ə`；`ʊ` 写法可否保留 |
| 11 | `virtual reality` | `/ˈvɜːtʃʊəlrɪˈælɪtɪ/` | `virtual` 通常 `/ˈvɜːtʃuəl/`；且与 `reality` 之间缺词边界与次重音 |
| 12 | `molecular biology` | `/məˈlekjʊləbaɪˈɒlədʒɪ/` | `molecule` 中 `u` 为 schwa 还是 `/ju/`，两种写法都见于教材 |
| 13 | `musical instrument` | `/ˈmjuːzɪklˈɪnstrʊmənt/` | `instrument` 原库 `phoneticRaw` 标了 `ˈɪnstrʊmənt` 变体，`ʊ` 不算错，但与同库 `ipaUs /…ɪnstrəmənt/` 不一致 |
| 14 | `video recorder` | `/ˈvɪdɪəʊrɪˈkɔːdə/` | `video` 通常 `/ˈvɪdiəʊ/`（`i` 为 `/i/`），转成 `ɪ` 后与 `əʊ` 连成 `ɪəʊ`，读法会有歧义 |
| 15 | `National Health Service` | `/ˈnæʃənəlˈhelθˈsɜːvɪs/` | 词首有 3 个主重音；NHS 通常按字母读 `/ˌen eɪtʃ ˈes/`，需确认词库要"按字母"还是"按词" |
| 16 | `artificial intelligence` | `/ˌɑːtɪˈfɪʃəlɪnˈtelɪdʒəns/` | 两词之间无边界；`artificial` 通常 `/ˌɑːtɪˈfɪʃl/`，多出的 `ə` 是否保留 |
| 17 | `Iron Curtain` | `/ˈaɪənˈkɜːtən/` | `curtain` 通常 `/ˈkɜːtn/`，`ɜːtən` 多一个 `ə` |
| 18 | `Home Secretary` | `/həʊmˈsekrətərɪ/` | `secretary` 英式常作 `/ˈsekrətri/`，`ə` 数量待定 |
| 19 | `acid rain` 等 486 条短语 | 如 `/ˈæsɪdreɪn/` | 是否统一补词间空格与各词重音，属批量决策，不适合脚本盲改 |
| 20 | `main land` / `new found` / `high lands` / `head way` / `ground work` / `break down` / `school boy` | 见补丁 | 词条本身被拆成两个词（应为 `mainland`/`newfound`/`highlands`/`headway`/`groundwork`/`breakdown`/`schoolboy`），属词条字段问题 |

---

## 5. 结论

1. **规则实现正确**：561 条与规则集的前向模拟结果**逐条一致（0 条偏差）**，说明脚本没有乱改、也没有手工补丁；`əː→ɜː`、`əu→əʊ`、`ei→eɪ`、`ai→aɪ`、`au→aʊ`、`ɔi/ɒi→ɔɪ`、`iə→ɪə`、`uə→ʊə` 八条替换**未发现跨音节误并**（检查了全部 561 条与所有三元元音序列）。全库英式栏的旧记法从 399 条清到 0 条、裸 `i` 474→2、裸 `u` 156→0，**覆盖完整**。
2. **真正由规则造成的错只有 3 条**：`Grand Prix`、`i.e.`、`National curriculum`。另有 14 条属"`/ju/` 一律转 `/jʊ/`"的写法取向问题，建议人工拍板后统一，而不是保留现状。
3. **最容易踩坑的不是替换规则，而是原数据**：486 条短语连写无分词、133 条整条没有重音符号、7 条音标被截断（`answering machine` 只有前半段）、7 条把 `ʊ` 抄成 `j`、6 条 `ɔ/ɒ` 混用、2 条双斜杠 + `ɚ` 混入。这些规则改不到，必须另做一轮数据修复。
4. **英/美两栏之间没有硬矛盾**：253 条双栏条目中重音位置冲突 0、儿化违规 0、`ɒ→ɑ/ɔ` 对应错 0，仅 `communism` 音素数不齐。说明这批修正在"不破坏英美对照"上是安全的。
5. **建议**：这批英式修正**可以继续应用**（记法层面质量良好，99.5% 规则应用正确）；但应用前建议先手工改掉第 3 节的 3 条规则误伤，并同步决定第 4 节的 `/jʊ/` 与 486 条短语分词口径。若目标是"音标可用于教学展示"，则连写、无重音、截断这三类共约 500 条仍需单独一轮修复，不能靠本补丁收尾。

---

### 附：复核用的临时脚本（未纳入仓库）

`%LOCALAPPDATA%\Temp\ipa_audit.js`、`ipa_struct.js`、`ipa_deep.js`、`ipa_cross.js`、`ipa_stats.js`、`ipa_final.js`、`ipa_pair.js`、`ipa_union.js`、`ipa_residual2.js`，均为只读分析，未修改 `pep_dictionary.json` 与 `ipa_patch.json`。
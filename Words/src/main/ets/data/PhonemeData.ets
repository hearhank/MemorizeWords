import { PHONEME_SITE_TIPS } from './PhonemeTipData';

export interface PhonemeInfo {
  // 国际音标写法，也是卡片与列表的主展示
  symbol: string;
  // 小字备注用的美式写法；与主符号相同时留空
  symbolUs?: string;
  // 首页音标 Tab 分组：按 48 音标表的十类（卷舌 ɚ 归入短元音）
  group: string;
  // 发音类型：与 group 同值，供详情卡显示与配色
  type: string;
  typeCn: string;
  // 内部匹配用的常见拼写：例词索引与字母-音素对齐都靠它，宁可宽
  spellings: string[];
  // 展示给学习者的常见拼写：人工整理过，比 spellings 窄；缺省时回退到 spellings
  displaySpellings?: string[];
  description: string;
  fallback: string[];
  // 专用例词：人工逐条核对过词典音标的清单，只放宽「每拼写配额」，
  // 用于破擦音这类容易按拼写误判的音标；运行时仍会按词库过滤掉已删词条
  examples?: string[];
}

// 分组顺序与 julebu.co 的 48 音标表一致：20 元音在前（长、短、合口、集中），
// 28 辅音在后（爆破、摩擦、破擦、鼻、舌边、半元音）。
// 表里同时保留英式 ɒ 与美式 ɚ：按设置口音只展示其中一套，每套仍是 48 个音位。
export const PHONEME_GROUPS: string[] = ['Long Vowels', 'Short Vowels', 'Closing Diphthongs',
  'Centring Diphthongs', 'Plosives', 'Fricatives', 'Affricates', 'Nasals', 'Lateral', 'Glides'];

export const PHONEMES: PhonemeInfo[] = [
  // ── 长单元音 5 ──
  { symbol: 'iː', symbolUs: 'i', group: 'Long Vowels', type: 'Long Vowels', typeCn: '长单元音', spellings: ['ee', 'ea', 'e', 'ie', 'ei', 'ey', 'y', 'eo', 'i'], displaySpellings: ['ee', 'ea', 'e', 'ie'], description: 'as in green', fallback: ['green', 'three', 'teacher'] },
  { symbol: 'ɜː', symbolUs: 'ɝ', group: 'Long Vowels', type: 'Long Vowels', typeCn: '长单元音', spellings: ['er', 'ir', 'ur', 'ear', 'or', 'our'], displaySpellings: ['ir', 'ur', 'er', 'ear', 'or'], description: 'as in bird', fallback: ['bird', 'girl', 'nurse'] },
  { symbol: 'ɑː', symbolUs: 'ɑ', group: 'Long Vowels', type: 'Long Vowels', typeCn: '长单元音', spellings: ['ar', 'a', 'o', 'al', 'au', 'ear', 'ou'], displaySpellings: ['ar', 'a', 'ear', 'au', 'o'], description: 'as in car', fallback: ['car', 'father', 'star'] },
  { symbol: 'ɔː', symbolUs: 'ɔ', group: 'Long Vowels', type: 'Long Vowels', typeCn: '长单元音', spellings: ['or', 'aw', 'au', 'al', 'ar', 'o', 'oor', 'our', 'oar', 'ore', 'ough', 'a', 'oa'], displaySpellings: ['or', 'al', 'au', 'aw', 'oor'], description: 'as in horse', fallback: ['horse', 'door', 'tall'] },
  { symbol: 'uː', symbolUs: 'u', group: 'Long Vowels', type: 'Long Vowels', typeCn: '长单元音', spellings: ['oo', 'u', 'ue', 'ui', 'ew', 'ou', 'o', 'eu'], displaySpellings: ['oo', 'u', 'ue', 'ui', 'ou'], description: 'as in moon', fallback: ['moon', 'school', 'room'] },

  // ── 短单元音 7（末位是美式卷舌 ɚ）──
  { symbol: 'ɪ', group: 'Short Vowels', type: 'Short Vowels', typeCn: '短单元音', spellings: ['i', 'y', 'e', 'u', 'o', 'a', 'ui'], displaySpellings: ['i', 'y', 'e', 'ey'], description: 'as in fish', fallback: ['fish', 'milk', 'big'] },
  { symbol: 'e', symbolUs: 'ɛ', group: 'Short Vowels', type: 'Short Vowels', typeCn: '短单元音', spellings: ['e', 'ea', 'a', 'ai'], displaySpellings: ['e', 'ea'], description: 'as in pen', fallback: ['pen', 'red', 'desk'] },
  { symbol: 'æ', group: 'Short Vowels', type: 'Short Vowels', typeCn: '短单元音', spellings: ['a'], displaySpellings: ['a'], description: 'as in cat', fallback: ['cat', 'bag', 'hand'] },
  { symbol: 'ə', group: 'Short Vowels', type: 'Short Vowels', typeCn: '短单元音', spellings: ['a', 'e', 'o', 'u', 'i', 'er', 'or', 'ar'], displaySpellings: ['a', 'e', 'o', 'u', 'er', 'or', 'ar'], description: 'as in about', fallback: ['about', 'banana', 'sofa'] },
  { symbol: 'ʌ', group: 'Short Vowels', type: 'Short Vowels', typeCn: '短单元音', spellings: ['u', 'o', 'ou', 'oo', 'a'], displaySpellings: ['u', 'o', 'ou', 'oo', 'a'], description: 'as in sun', fallback: ['sun', 'bus', 'run'] },
  { symbol: 'ɒ', group: 'Short Vowels', type: 'Short Vowels', typeCn: '短单元音', spellings: ['o', 'a', 'ou'], displaySpellings: ['o', 'a', 'ou'], description: 'as in hot', fallback: ['hot', 'dog', 'box'] },
  { symbol: 'ʊ', group: 'Short Vowels', type: 'Short Vowels', typeCn: '短单元音', spellings: ['oo', 'u', 'o', 'ou'], displaySpellings: ['oo', 'u', 'ou'], description: 'as in book', fallback: ['book', 'foot', 'good'] },
  { symbol: 'ɚ', symbolUs: 'ɚ', group: 'Short Vowels', type: 'Short Vowels', typeCn: '卷舌短元音', spellings: ['er', 'or', 'ar', 'ure', 'r'], description: 'as in better', fallback: ['better', 'teacher', 'water'] },

  // ── 合口双元音 5 ──
  { symbol: 'eɪ', group: 'Closing Diphthongs', type: 'Closing Diphthongs', typeCn: '合口双元音', spellings: ['a', 'ai', 'ay', 'ei', 'ey', 'eigh', 'ea'], displaySpellings: ['a', 'ai', 'ay', 'ey'], description: 'as in cake', fallback: ['cake', 'train', 'play'] },
  { symbol: 'aɪ', group: 'Closing Diphthongs', type: 'Closing Diphthongs', typeCn: '合口双元音', spellings: ['i', 'y', 'igh', 'ie', 'uy', 'i-e'], displaySpellings: ['i', 'y', 'igh', 'ie'], description: 'as in five', fallback: ['five', 'bike', 'tiger'] },
  { symbol: 'ɔɪ', group: 'Closing Diphthongs', type: 'Closing Diphthongs', typeCn: '合口双元音', spellings: ['oi', 'oy'], displaySpellings: ['oy', 'oi'], description: 'as in boy', fallback: ['boy', 'toy', 'coin'] },
  { symbol: 'əʊ', symbolUs: 'oʊ', group: 'Closing Diphthongs', type: 'Closing Diphthongs', typeCn: '合口双元音', spellings: ['o', 'oa', 'ow', 'oe', 'ou', 'ough'], displaySpellings: ['o', 'oa', 'ow', 'oe'], description: 'as in nose', fallback: ['nose', 'home', 'snow'] },
  { symbol: 'aʊ', group: 'Closing Diphthongs', type: 'Closing Diphthongs', typeCn: '合口双元音', spellings: ['ou', 'ow'], displaySpellings: ['ou', 'ow'], description: 'as in house', fallback: ['house', 'mouth', 'flower'] },

  // ── 集中双元音 3 ──
  { symbol: 'ɪə', symbolUs: 'ɪr', group: 'Centring Diphthongs', type: 'Centring Diphthongs', typeCn: '集中双元音', spellings: ['eer', 'ere', 'ear', 'ier', 'eir', 'iar', 'io'], displaySpellings: ['ear', 'eer', 'ere'], description: 'as in ear', fallback: ['ear', 'near', 'idea'] },
  { symbol: 'eə', symbolUs: 'ɛr', group: 'Centring Diphthongs', type: 'Centring Diphthongs', typeCn: '集中双元音', spellings: ['air', 'are', 'ear', 'eir', 'ar'], displaySpellings: ['air', 'ear', 'are', 'ere'], description: 'as in chair', fallback: ['chair', 'pear', 'bear'] },
  { symbol: 'ʊə', symbolUs: 'ʊr', group: 'Centring Diphthongs', type: 'Centring Diphthongs', typeCn: '集中双元音', spellings: ['oor', 'our', 'ure'], displaySpellings: ['our', 'oor', 'ure'], description: 'as in tour', fallback: ['tour', 'sure', 'poor'] },


  // ── 爆破音 6 ──
  { symbol: 'p', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['p', 'pp'], displaySpellings: ['p', 'pp'], description: 'as in pen', fallback: ['pen', 'apple', 'panda'] },
  { symbol: 'b', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['b', 'bb'], displaySpellings: ['b', 'bb'], description: 'as in book', fallback: ['book', 'bag', 'big'] },
  { symbol: 't', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['t', 'tt', 'ed', 'th'], displaySpellings: ['t', 'tt'], description: 'as in tiger', fallback: ['tiger', 'cat', 'ten'] },
  { symbol: 'd', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['d', 'dd', 'ed'], displaySpellings: ['d', 'dd'], description: 'as in dog', fallback: ['dog', 'desk', 'door'] },
  { symbol: 'k', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['k', 'c', 'ck', 'ch', 'q', 'que', 'x', 'cc'], displaySpellings: ['k', 'c', 'ck', 'ch'], description: 'as in cat', fallback: ['cat', 'cake', 'school'] },
  { symbol: 'ɡ', symbolUs: 'g', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['g', 'gg', 'gu', 'gh', 'x'], displaySpellings: ['g', 'gg', 'gu'], description: 'as in good', fallback: ['good', 'green', 'dog'] },

  // ── 摩擦音 10 ──
  { symbol: 'f', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['f', 'ff', 'ph', 'gh', 'lf'], displaySpellings: ['f', 'ff', 'ph', 'gh'], description: 'as in fish', fallback: ['fish', 'five', 'foot'] },
  { symbol: 'v', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['v', 've', 'f'], displaySpellings: ['v', 've'], description: 'as in five', fallback: ['five', 'river', 'love'] },
  { symbol: 'θ', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['th'], displaySpellings: ['th'], description: 'as in three', fallback: ['three', 'mouth', 'thank you'] },
  { symbol: 'ð', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['th', 'the'], displaySpellings: ['th'], description: 'as in father', fallback: ['father', 'mother', 'brother'] },
  { symbol: 's', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['s', 'ss', 'c', 'sc', 'ps', 'ce'], displaySpellings: ['s', 'ss', 'c', 'sc'], description: 'as in sun', fallback: ['sun', 'school', 'bus'] },
  { symbol: 'z', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['z', 's', 'zz', 'se', 'x'], displaySpellings: ['z', 'zz', 's', 'se'], description: 'as in nose', fallback: ['nose', 'zoo', 'zero'] },
  { symbol: 'ʃ', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['sh', 'ti', 'ci', 'ch', 's', 'ssi', 'ss'], displaySpellings: ['sh', 'ti', 'ci', 's', 'ch'], description: 'as in fish', fallback: ['fish', 'ship', 'she'] },
  { symbol: 'ʒ', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['si', 's', 'ge', 'gi'], displaySpellings: ['s', 'si', 'ge'], description: 'as in measure', fallback: ['measure', 'television', 'usually'] },
  { symbol: 'h', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['h', 'wh'], displaySpellings: ['h', 'wh'], description: 'as in hand', fallback: ['hand', 'happy', 'horse'] },
  { symbol: 'r', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['r', 'rr', 'wr', 'rh'], displaySpellings: ['r', 'rr', 'wr'], description: 'as in red', fallback: ['red', 'run', 'rain'] },

  // ── 破擦音 6 ──
  // 破擦音靠拼写很难判断（ch/tch/t 都能发 /tʃ/，s 结尾要看是否词尾），下面的 examples
  // 是逐条比过系统词库音标的专用例词：只收这个词库里真实存在、音标里确实有该音的词
  { symbol: 'tʃ', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['ch', 'tch', 't'], displaySpellings: ['ch', 'tch', 'tu'], description: 'as in chair', fallback: ['chair', 'teacher', 'lunch'],
    examples: ['each', 'inch', 'much', 'rich', 'such', 'beach', 'catch', 'chair', 'chalk', 'chant',
      'cheap', 'cheat', 'check', 'cheer', 'chess', 'chest', 'child', 'coach', 'fetch', 'lunch',
      'march', 'match', 'reach', 'teach'] },
  { symbol: 'dʒ', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['j', 'g', 'ge', 'dge'], displaySpellings: ['j', 'g', 'ge', 'dge'], description: 'as in juice', fallback: ['juice', 'jump', 'orange'],
    examples: ['age', 'gym', 'job', 'joy', 'edge', 'huge', 'join', 'joke', 'jump', 'just',
      'page', 'enjoy', 'jeans', 'juice', 'large', 'magic', 'bridge', 'danger', 'energy', 'fridge',
      'jacket', 'manage', 'object', 'orange'] },
  { symbol: 'tr', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['tr'], displaySpellings: ['tr'], description: 'as in tree', fallback: ['tree', 'train', 'try'],
    examples: ['try', 'tree', 'trip', 'true', 'trade', 'train', 'truck', 'trust', 'truth', 'stream',
      'street', 'strict', 'strong', 'travel', 'control', 'country', 'factory', 'history', 'strange', 'traffic',
      'trouble', 'electric', 'industry', 'interest'] },
  { symbol: 'dr', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['dr'], displaySpellings: ['dr'], description: 'as in draw', fallback: ['draw', 'drink', 'dress'],
    examples: ['dry', 'draw', 'drop', 'drug', 'drum', 'dream', 'dress', 'drink', 'drive', 'drawer',
      'driver', 'address', 'bedroom', 'hundred', 'drag', 'draft', 'drill', 'drown', 'drunk', 'drawing',
      'laundry', 'boundary', 'withdraw', 'drip'] },
  // /ts/、/dz/ 只收「词尾」读成破擦音的词：outset /ˈaʊtset/、footstep 这类 t+s 分属两段的不算
  { symbol: 'ts', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['ts', 'tes'], displaySpellings: ['ts', 'tes'], description: 'as in cats', fallback: ['cats', 'hats', 'sits'],
    examples: ['its', 'pants', 'shorts', 'quartz', 'grants', 'grandparents', 'refreshments'] },
  { symbol: 'dz', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['ds'], displaySpellings: ['ds', 'des'], description: 'as in beds', fallback: ['beds', 'hands', 'birds'],
    examples: ['goods', 'regards', 'towards', 'upwards', 'outwards', 'eastwards', 'westwards', 'crossroads',
      'northwards', 'onwards', 'southwards', 'amends', 'besides'] },

  // ── 鼻音 3 ──
  { symbol: 'm', group: 'Nasals', type: 'Nasals', typeCn: '鼻音', spellings: ['m', 'mm', 'mb'], displaySpellings: ['m', 'mm', 'mb'], description: 'as in monkey', fallback: ['monkey', 'milk', 'mouth'] },
  { symbol: 'n', group: 'Nasals', type: 'Nasals', typeCn: '鼻音', spellings: ['n', 'nn', 'kn', 'gn', 'pn'], displaySpellings: ['n', 'nn', 'kn'], description: 'as in nose', fallback: ['nose', 'night', 'sun'] },
  { symbol: 'ŋ', group: 'Nasals', type: 'Nasals', typeCn: '鼻音', spellings: ['ng', 'n', 'nk'], displaySpellings: ['ng', 'n'], description: 'as in sing', fallback: ['sing', 'morning', 'evening'] },

  // ── 舌边音 1 ──
  { symbol: 'l', group: 'Lateral', type: 'Lateral', typeCn: '舌边音', spellings: ['l', 'll', 'le'], displaySpellings: ['l', 'll', 'le'], description: 'as in lion', fallback: ['lion', 'milk', 'school'] },

  // ── 半元音 2 ──
  { symbol: 'j', group: 'Glides', type: 'Glides', typeCn: '半元音', spellings: ['y', 'i', 'u'], displaySpellings: ['y', 'u', 'ew'], description: 'as in yellow', fallback: ['yellow', 'yes', 'you'] },
  { symbol: 'w', group: 'Glides', type: 'Glides', typeCn: '半元音', spellings: ['w', 'wh', 'u'], displaySpellings: ['w', 'wh'], description: 'as in water', fallback: ['water', 'wind', 'window'] },
];


const SORTED_SYMBOLS: string[] = PHONEMES.map((p: PhonemeInfo) => p.symbol).sort((a: string, b: string) => b.length - a.length);

// 匹配用符号表：ɒ 已是 PHONEMES 的独立音位，分词与识别直接按符号表匹配。
const MATCH_SYMBOLS: string[] = SORTED_SYMBOLS.slice();

// 发音技巧：口型与舌位 + 中国学习者最常见的错读。与 PHONEMES 一一对应
const PHONEME_TIPS: string[][] = [
  ['ɪ', '嘴唇微张放松，比发 /iː/ 时开口略大、舌尖略低，声音短促轻快地从口腔前中部发出。\n易错：最常见误区是发成缩短版的“衣”(/iː/)；/ɪ/ 的音色更放松低沉，带一点接近“诶”的质感。', 'Short relaxed "i": the front of the tongue mid-high, no tension, never stretched into /iː/.'],
  ['e', '嘴唇向两侧微展，上下齿间留约一根食指尖的空隙，舌尖抵住下齿，短促干脆发音。\n易错：不要张得太大变成 /æ/（如把 bed 读成 bad），也不要嘴唇不张发成“ei”。', 'Short "e": jaw half open, tongue front mid-high, keep it a pure vowel.'],
  ['æ', '嘴张得很大，嘴角向两边用力拉开，上下齿间可容纳两指宽度，舌尖紧抵下齿龈发出扁平“哎”音。\n易错：嘴巴如果张不够大，就会混成 /e/；发这个音时能感觉到脸颊两侧轻微用劲。', 'Wide "a": drop the jaw and spread the lips; much more open than /e/.'],
  ['ɛ', '比 /e/ 口型再大一点的「哎」：舌位略低，下巴更开（bed、said）。美式里 /e/ 与 /ɛ/ 是同一个音的两种写法。', 'A slightly opener "e": lower tongue, more jaw; US uses /e/ and /ɛ/ for the same sound.'],
  ['ʌ', '口型半开放松，舌身平放中部偏后，短促有力地从口腔中后部吐出一个短“啊”音。\n易错：不要读得过重过长变成 /ɑː/，也不要混成嘴闭太小的“阿/额”。', 'Short central "u": relaxed lips, tongue in the middle, unrounded and brief.'],
  ['ɑː', '张大嘴巴、下巴自然下垂，舌身放平并略向后缩，从喉部发出低沉浑厚的长“啊”音。\n易错：口腔后部要充分打开，不要把嘴张太窄而发得像“挨”或发得太短。\n英式短 o 词（hot）是另一个短音 /ɒ/，不要把两个音混在一起。', 'Open "ah": jaw down, tongue low and back, unrounded; UK uses it for car and father. US also uses it for UK /ɒ/ words like hot.'],
  ['ɒ', '/ɒ/ 是一个短音。稍微圆润嘴唇，舌头前部低并朝向嘴巴后部。', 'A short vowel: slightly round the lips, with the front of the tongue low and toward the back of the mouth.'],
  ['ʊ', '双唇微微收圆放松、不向前用力撅起，舌后部微抬，短促发声。\n易错：常有人误发成汉语“乌”或长音 /uː/；/ʊ/ 的嘴唇松得多、音也短得多。', 'Short "oo": loosely rounded lips, tongue back and high but slacker than /uː/.'],
  ['ə', '整个口腔和舌头完全放松，嘴唇微开不费力，极轻极短地吐出一个模糊中音。\n易错：这是英语出现频率最高的弱读元音，切忌用力或拉长成清晰的“鹅”。', 'The schwa: completely relaxed lips and tongue, light and short, only in unstressed syllables.'],
  ['ɚ', '卷舌的「尔」：舌身放松、舌尖轻轻卷起，只用在轻读音节（teacher、better）。', 'R-colored schwa: relaxed tongue with a light curl, only in unstressed syllables.'],
  ['iː', '嘴角向两侧微微拉扁像微笑，舌尖轻抵下齿背，舌前部尽量抬高，气息拉长饱满。\n易错：避免只发短促的“衣”，读长元音时肌肉要保持紧张并拉足长度，注意与短音 /ɪ/ 区分。', 'Long "ee": lips spread, front of the tongue high, hold it long and steady.'],
  ['ɔː', '双唇明显收圆并略微向前突出，舌后部抬高，发出深沉饱满的长“奥”音。\n易错：口型不能太大或咧开，嘴唇一定要收圆定型，注意与短音 /ɒ/ 的长短和圆唇度区别。', 'Rounded "aw": lips rounded, tongue back; US door and law both use it.'],
  ['o', '圆唇的「欧」：双唇收圆、舌后部抬起，比双元音 /oʊ/ 更短更纯（go）。', 'Rounded "o": lips rounded, back of the tongue high; shorter and purer than /oʊ/.'],
  ['uː', '双唇收得圆而小并明显向前突出，舌后部高高抬起，声音饱满拉长。\n易错：嘴唇不能松垮摊平，不要偷懒发成短音 /ʊ/ 或汉语平唇的“乌”。', 'Long "oo": lips firmly rounded and forward, back of the tongue high.'],
  ['ɜː', '双唇微张呈自然扁平状，舌身平放中央、中部微隆，美式发音需同步轻卷舌尖。\n易错：不要撅嘴读成汉语“饿”，发音全程口型保持稳定不动。', 'Long central vowel: neutral lips, mid tongue, held long; rhotic in US.'],
  ['eɪ', '从 /e/ 的口型出发，平滑向上滑向 /ɪ/，口型由半开逐渐收窄，前重后轻一气呵成。\n易错：不要拆成“诶-衣”两个断音，也不要懒滑成单一的长“诶”或汉语字母“A”的硬声。', 'Glide from /e/ to /ɪ/: strong first half, light second half.'],
  ['aɪ', '从开口较大的前“啊”起始，迅速滑向 /ɪ/，嘴巴从大变小，尾音轻收。\n易错：避免起音嘴巴打不开而读得发闷，或结尾停在过于生硬的“衣”。', 'Glide from open /a/ to /ɪ/; the second element is short and weak.'],
  ['ɔɪ', '先收圆嘴唇发 /ɔ/ 的音位，紧接着嘴角微展滑向 /ɪ/，口型由圆变扁、前重后轻。\n易错：起点嘴唇要收圆饱满，不要直接发成平唇的“奥衣”。', 'Glide from rounded /ɔ/ to /ɪ/; start rounded.'],
  ['əʊ', '英音从放松的 /ə/ 起音、美音从圆唇 /o/ 起音，随后嘴唇迅速收小圆拢滑向 /ʊ/。\n易错：中国学习者常发成不滑动的单音汉语“欧”，一定记得结尾嘴唇收小收圆。', 'Glide from /ə/ to /ʊ/, lips closing into a round shape; US /oʊ/ starts further back.'],
  ['aʊ', '张大嘴从响亮的“啊”起音，很快收圆双唇滑向 /ʊ/，像自然发出感叹词“嗷”。\n易错：起音嘴要张大、尾音嘴要收圆；很多人结尾嘴没收圆，听起来像直发“啊”。', 'Glide from open /a/ to /ʊ/, mouth going from wide to round.'],
  ['ɪə', '从轻松的短音 /ɪ/ 起音，舌身回落中央滑向 /ə/（美式带明显卷舌 /r/ 尾音）。\n易错：不要发得太像“衣-鹅”两个断开音节，要连贯自然滑过。', 'Glide from /ɪ/ down to /ə/; US adds an r-colour.'],
  ['eə', '从略开阔的 /e/ 起音，自然放松滑向中央 /ə/（美式舌尖轻卷带 /r/ 尾音）。\n易错：注意与 /ɪə/ 区分，起音开口明显比 /ɪə/ 大，不要把 bear 读成 beer。', 'Glide from /e/ to /ə/; US uses /ɛr/.'],
  ['ʊə', '从圆唇放松的 /ʊ/ 起音，快速松开口型滑向中央 /ə/（美式带卷舌 /r/ 尾音）。\n易错：起音不用把嘴撅得像长音 /uː/ 那么紧，滑到后半段口腔要完全放松。', 'Glide from /ʊ/ to /ə/, lips relaxing; US uses /ʊr/.'],
  ['p', '双唇紧闭蓄气，随后突然放开冲出强气流，声带完全不振动。\n易错：单音示范本身不带“泼”的韵母，放单词末尾时轻送气即可，别额外拖出一个“呃”尾音。', 'Close both lips, then release with a strong puff; no extra vowel at the end.'],
  ['b', '口型与 /p/ 相同先紧闭双唇，爆破时声带明显振动、向外吐气远弱于 /p/。\n易错：别直接读成带响亮元音的汉语拼音“波”，感受喉咙振动而非嘴前吹风。', 'Same lip closure as /p/, but unaspirated with vocal-cord vibration.'],
  ['t', '舌尖紧抵上齿龈憋住气流，然后猛然弹开送出强气流，声带不振动。\n易错：处于词尾（如 cat）时只需要轻弹舌尖，不要重读出“特”字的韵母。', 'Tongue tip on the ridge behind the teeth, then release with a puff.'],
  ['d', '舌尖抵上齿龈后弹开，同时振动声带发声，送气很弱。\n易错：不要当成汉语“得”拖泥带水，词尾只轻轻做舌位弹动即可。', 'Same place as /t/, unaspirated and voiced.'],
  ['k', '舌后部隆起紧贴软腭堵住气流，随后突然放开送出较强气流，声带不振动。\n易错：结尾读 book / milk 时不要在 /k/ 后硬加一个“克”字拖尾音。', 'Back of the tongue against the soft palate, then release with a puff.'],
  ['ɡ', '舌后部紧贴软腭，弹开的同时振动声带，气流很轻。\n易错：不要混同为汉语轻清音“哥”，词尾 /ɡ/ 收得干净利落、别多出元音。', 'Same place as /k/, unaspirated and voiced.'],
  ['f', '上齿轻轻咬住或轻触下唇内侧，留出细缝让气流持续擦出，声带不振动。\n易错：一定要用上齿轻触下唇发声，不要用双唇吹气代替。', 'Top teeth lightly on the lower lip, air hissing through the gap.'],
  ['v', '上齿轻抵下唇保持明显接触，让气流与声带振动同时从唇齿缝擦出，下唇会有麻麻的震动感。\n易错：高频错音是把 /v/ 读成圆唇不咬唇的 /w/（如 very 读成 wery）；发 /v/ 必须上齿触下唇！', 'Same as /f/ with voicing; not a /w/.'],
  ['θ', '舌尖轻轻伸出、夹在上下门牙之间，留一丝空隙持续吹出清气流，声带不振动。\n易错：绝对不能用平舌 /s/ 替代（否则 think 会变成 sink）；舌尖必须轻微接触门牙边缘。', 'Tongue tip lightly between the teeth, air escaping; never /s/ or /t/.'],
  ['ð', '舌尖同样轻夹在上下门牙之间，吹气的同时强力振动声带，能感觉到舌尖微震。\n易错：避免缩回舌头读成 /z/ 或 /d/（如把 this 读成 zis / dis）。', 'Same as /θ/ with voicing; never /z/ or /d/.'],
  ['s', '舌尖接近上齿龈（不咬舌），嘴唇微咧，让清凉的气流从窄缝稳定丝丝吹出。\n易错：发单音时保持单纯气流摩擦声，不要夹带出 /θ/ 的咬舌音或汉语“思”的尾元音。', 'Tongue tip near the ridge with a narrow groove, voiceless hiss.'],
  ['z', '舌位与 /s/ 完全相同，收在齿龈后不咬舌，同时振动声带发出“嗡嗡”的持续浊摩擦音。\n易错：不要像汉语拼音 z 那样先堵住舌头再爆发，而是像蜜蜂扇翅一样持续吹气震声带。', 'Same as /s/ but voiced; many plural -s endings are /z/.'],
  ['ʃ', '舌尖与舌叶抬起靠近硬腭前部，双唇微微收圆向外翻出，发出清朗的“嘘—”声。\n易错：区别于汉语“师”：英语 /ʃ/ 嘴唇更圆略前突、舌尖不卷翘后缩。', 'Front of the tongue near the hard palate with slightly rounded lips.'],
  ['ʒ', '口型和舌位与 /ʃ/ 一致微圆唇，同时充分振动声带，发出柔润的持续浊摩擦音。\n易错：不要读成卷舌很重的汉语“日”，它更接近带声带振动的持续 /ʃ/ 音。', 'Same as /ʃ/ but voiced.'],
  ['h', '嘴唇自然张开，舌头保持后续元音的准备位置，直接从声门轻柔地“哈”出一口气。\n易错：英语 /h/ 是纯呼吸送气音，舌根不靠近软腭摩擦，绝不能读成汉语很重的“喝”。', 'A light breath of air from the throat; do not over-constrict.'],
  ['tʃ', '舌端抵住上齿龈后部堵气，双唇略收圆向前突，随后像 /ʃ/ 一样有力冲出强气流。\n易错：口型要略微嘟唇，别用嘴角扁平的汉语“吃”代替，词尾别拖带“呃”音。', 'Block with /t/, then release straight into /ʃ/.'],
  ['dʒ', '口型与 /tʃ/ 相同双唇微圆突出，堵气后在释放的瞬间清晰振动声带。\n易错：注意与汉语翘舌“知”和舌面“鸡”区分，双唇微前突、发声位置更靠前且声带强烈振动。', 'Block with /d/, then release into /ʒ/ with voicing.'],
  ['tr', '双唇收圆略突出，舌尖向上齿龈后部顶紧蓄气，放开时随 /r/ 的口型呼出强气流。\n易错：不是分开读“t-r”，也不是汉语“戳”，气流冲出时保持 /r/ 的微翘舌态。', 'Blend /t/ straight into /r/ with slightly rounded lips.'],
  ['dr', '舌位与 /tr/ 相同双唇略圆、舌尖翘抵齿龈后部，释放气流同时清晰振动声带。\n易错：不要拆开念“得-弱”，也别念成汉语扁口的“桌”，收圆嘴唇会立刻变地道。', 'Blend /d/ straight into /r/.'],
  ['ts', '舌尖紧抵上齿龈憋气，瞬间微松形成缝隙，向齿缝干脆送出一股短促清气流。\n易错：不要像汉语“次”一样后面拖长声，发英语名词复数词尾时短促清亮即可。', 'Blend /t/ into /s/.'],
  ['dz', '舌位同 /ts/ 抵上齿龈后瞬间开缝，全程保持声带浑厚振动，常见于浊辅音后加 s。\n易错：注意结尾声带要振动，不要把 beds 听起来像 bets。', 'Blend /d/ into /z/ with voicing.'],
  ['m', '双唇轻闭成一条直线，振动声带让全部声音从鼻腔共鸣传出。\n易错：当 /m/ 在词尾（如 home）时，读完最后一定要把上下嘴唇闭严实！', 'Lips closed, air through the nose; it can be hummed.'],
  ['n', '嘴巴微张，舌尖用力抵紧上齿龈堵住口腔通道，让声音振动从鼻腔流出。\n易错：词尾（如 sun）一定要让舌尖顶到上齿龈才算完成，避免只发元音鼻化偷懒。', 'Tongue tip on the ridge, air through the nose.'],
  ['ŋ', '舌尖保持放平在口腔底部不抬起，舌后部高高抬起贴紧软腭，发出共鸣强烈的后鼻音。\n易错：常与前鼻音 /n/ 混淆或误加 /ɡ/；注意 /ŋ/ 全程舌尖不碰上齿龈，且词尾通常不带爆破“哥”。', 'Back of the tongue on the soft palate, air through the nose; no /ɡ/ after it.'],
  ['l', '在元音前，舌尖清晰抵住上齿龈让气流从舌头两侧流出；在词尾或辅音前，舌尖轻顶齿龈同时舌后微隆。\n易错：南方学习者注意别和鼻音 /n/ 混淆（捂住鼻子能清晰发出声就是 /l/）；词尾 ball 的 /l/ 别丢掉成“包”。', 'Tongue tip on the ridge, air over the sides; the dark l at the end lifts the back of the tongue.'],
  ['r', '舌尖向上齿龈后部微微翘起（不接触上腭），双唇自然略收圆，振动声带滑向后面的元音。\n易错：舌尖千万不要抵死上腭摩擦成汉语“日”；如果发现声音很粗糙，多半是舌头挤得太紧了。', 'Tip curled back without touching the palate; silent after a vowel in British.'],
  ['j', '嘴唇扁平微张，舌前部向硬腭大幅抬高近似 /iː/，然后声带振动迅速滑向后面的元音。\n易错：切记这不是字母 j 的 /dʒ/，读音近似轻快的汉语“耶/衣”滑动声。', 'Front of the tongue close to the hard palate, gliding into the vowel.'],
  ['w', '先像吹小蜡烛一样把双唇收得很小很圆向前突，绝不让上齿碰下唇，随后声带振动立刻展开滑向元音。\n易错：切勿让上齿碰到下唇（否则就变成 /v/ 了），嘴唇全程是纯双唇动作。', 'Lips rounded and pushed forward, gliding into the vowel.']
];

export function phonemeTip(symbol: string, zh: boolean): string {
  for (const row of PHONEME_TIPS) {
    if (row[0] === symbol) {
      return zh ? row[1] : row[2];
    }
  }
  return '';
}

// 音标卡问号弹层：站点文案优先，未收录的音标回退手写技巧
export function phonemeCardTip(symbol: string, zh: boolean, accent: string): string {
  const us = accent !== 'uk';
  for (const row of PHONEME_SITE_TIPS) {
    if (row[0] === symbol) {
      if (zh) {
        return us ? row[2] : row[1];
      }
      return us ? row[4] : row[3];
    }
  }
  return phonemeTip(symbol, zh);
}

// 音标 Tab 的一项：key 是内部规范符号，掌握状态、录音与练习都按它取；
// symbol 是按当前设置口音展示的写法，两套列表共用同一份进度
export interface PhonemeTile {
  key: string;
  symbol: string;
  info: PhonemeInfo;
}

// 编辑页键盘里单独成组的体系专有符号：美式 hw。
// 它在 48 音标表里没有独立音位，也没有独立录音与进度，
// 所以 key 指向对应的规范符号（hw→h），点开的是那张音标卡，听的是它的录音。
const EXTRA_TILES: PhonemeTile[] = [
  {
    key: 'h',
    symbol: 'hw',
    info: { symbol: 'hw', group: 'Glides', type: 'Glides', typeCn: '半元音',
      spellings: ['wh'], description: 'as in when', fallback: ['when', 'white', 'why'] }
  }
];

// 按设置里的音标口音给出整张音标表的展示写法：英式用 symbol、美式用 symbolUs。
// 只跳对口音里不存在的音（英式无 ɚ、美式无 ɒ），每套都是 48 个音位；
// hw 只在美式列表里作为额外符号。
export function phonemeTilesForAccent(accent: string): PhonemeTile[] {
  const us = accent === 'us';
  const tiles: PhonemeTile[] = [];
  for (const info of PHONEMES) {
    if (!phonemeAvailableForAccent(info.symbol, accent)) {
      continue;
    }
    tiles.push({
      key: info.symbol,
      symbol: us ? symbolUsOf(info.symbol) : info.symbol,
      info: info
    });
  }
  if (us) {
    for (const extra of EXTRA_TILES) {
      tiles.push(extra);
    }
  }
  return tiles;
}

export function displayPhoneme(symbol: string): string {
  return `/${symbol}/`;
}

// 只在单一体系里存在的音：ɚ 仅美式，ɒ 仅英式。
const US_ONLY_SYMBOLS: string[] = ['ɚ'];
const UK_ONLY_SYMBOLS: string[] = ['ɒ'];

export function phonemeUsOnly(symbol: string): boolean {
  return US_ONLY_SYMBOLS.includes(symbol);
}

export function phonemeUkOnly(symbol: string): boolean {
  return UK_ONLY_SYMBOLS.includes(symbol);
}

export function phonemeAvailableForAccent(symbol: string, accent: string): boolean {
  if (accent === 'us') {
    return !phonemeUkOnly(symbol);
  }
  return !phonemeUsOnly(symbol);
}

export function phonemeAccentOf(symbol: string): string {
  if (phonemeUsOnly(symbol)) {
    return 'us';
  }
  if (phonemeUkOnly(symbol)) {
    return 'uk';
  }
  return '';
}

export function phonemeAccentTag(symbol: string): string {
  if (phonemeUsOnly(symbol)) {
    return 'US';
  }
  if (phonemeUkOnly(symbol)) {
    return 'UK';
  }
  return '';
}

// 跨口音出现的专属音标：例词查询与显示固定用它所属的口音
export function exampleAccentFor(symbol: string, accent: string): string {
  if (phonemeUsOnly(symbol)) {
    return 'us';
  }
  if (phonemeUkOnly(symbol)) {
    return 'uk';
  }
  return accent === 'uk' ? 'uk' : 'us';
}

// 音标卡上只印一个音标：按设置口音取写法；专属音标跨口音出现时仍显示自身符号。
// 音标标签页的网格过滤走 phonemeTilesForAccent，不依赖本函数。
export function phonemeSymbolFor(symbol: string, accent: string): string {
  if (phonemeUsOnly(symbol) || phonemeUkOnly(symbol)) {
    return symbol;
  }
  return accent === 'us' ? symbolUsOf(symbol) : symbol;
}

// 把词典里的任意音标写法归一成内部音标，再按美式写法输出。
// 只用于确知是美式的场景（在线查询、随包录音）；按设置口音展示请用 displayIpaByAccent。
// 界面直接打印原始 ipa 会出现 /kloz/、/o/ 这类与音标表不一致的写法
export function displayIpa(ipa: string): string {
  return segmentsText(ipa, true);
}

// 英式音标展示：保留 eə / ɪə / ʊə / ɜː / əʊ / iː 等英式符号，不套 KK 写法
export function displayUkIpa(ipa: string): string {
  return segmentsText(ipa, false);
}

// 按设置口音展示：美式套 KK 字形，英式保留英式符号。
// 音标旁的 UK / US 注脚必须与本函数同一口径，否则会出现标着英式、印的是美式
export function displayIpaByAccent(ipa: string, accent: string): string {
  return segmentsText(ipa, accent !== 'uk');
}

// 分词结果拼回字符串，顺手消掉卷舌音叠出来的重复 r：
// aeroplane 的 eə+r、assurance 的 ʊə+r、deterrent 的 ɜː+r
function segmentsText(ipa: string, usStyle: boolean = true): string {
  let text = '';
  for (const segment of ipaSegments(ipa, usStyle)) {
    text += segment.text;
  }
  return text.replace(/rr/g, 'r').replace(/ɝr/g, 'ɝ');
}

// 词典的美式字段是英式字段的简写产物（name /nem/、see /si/），
// 裸 e / 裸 i 必须借英式字段判断该不该展开；逗号是次重音符。
export function canonicalUsIpa(ipaUs: string, ipaUk: string): string {
  const us = ipaUs.trim();
  const useUs = us.length > 0;
  let text = useUs ? us : ipaUk;
  if (useUs) {
    const ukTokens = ipaPhonemes(ipaUk);
    if (ukTokens.includes('eɪ') && !ukTokens.includes('e')) {
      text = text.replace(/e(?!ɪ)/g, 'eɪ');
    }
    if (ukTokens.includes('iː') && !ukTokens.includes('ɪ')) {
      text = text.replace(/i(?![:ː])/g, 'iː');
    }
    // 词典的 SQUARE 写作 er（chair /tʃer/），KK 记作 ɛr；
    // 英式字段确认是 eə 才换，避免把 teacher 的 ə 当成 SQUARE
    if (ukTokens.includes('eə')) {
      text = text.replace(/er/g, 'eə');
    }
  }
  return text.replace(/,(?!\s)/g, 'ˌ');
}

// 例词的音标展示：用归一后的美式串，与音标卡标题的符号体系一致
export function displayUsIpa(ipaUs: string, ipaUk: string): string {
  return segmentsText(canonicalUsIpa(ipaUs, ipaUk));
}

// KK 音标把同一个音并列成两种写法（e/ɛ、o/oʊ），
// 例词判定时统一归到应用内部真正能从词典匹配到的那个音
export function matchSymbolOf(symbol: string): string {
  if (symbol === 'ɛ') {
    return 'e';
  }
  if (symbol === 'o') {
    return 'əʊ';
  }
  return symbol;
}

// 美式展示串里真的看得到这个符号吗。卷舌双元音额外要求美式字段里真有那个 r：
// 英式的 uə（actual /ˈæktʃuəl/）不是卷舌音，只有 ʊə / ɪə / eə 才是；
// aʊr 是 /aʊ/ + r（flour /ˈflaʊr/），同样不算。
export function usDisplayHasSymbol(ipaUk: string, ipaUs: string, symbol: string): boolean {
  const target = matchSymbolOf(symbol);
  const us = symbolUsOf(target);
  const rawUs = ipaUs.trim();
  const needsR = target === 'ʊə' || target === 'ɪə' || target === 'eə';
  // 词典美式字段的原始拼写：SQUARE 写作 er（chair /tʃer/），KK 展示成 ɛr
  const rawSpelling = target === 'eə' ? 'er' : us;
  if (needsR && rawUs.length > 0 && !rawUs.replace(/aʊr/g, '').includes(rawSpelling)) {
    return false;
  }
  return displayUsIpa(ipaUs, ipaUk).includes(us);
}

// 音标卡的例词查找，两步：先看美式字段里有没有这个符号，
// 美式一个都找不到时才退回英式字段确认音素身份。
// 标题现在展示国际写法，但录音只有美式，所以美式命中优先。
export function exampleMatchesUs(ipaUk: string, ipaUs: string, symbol: string): boolean {
  return usDisplayHasSymbol(ipaUk, ipaUs, symbol);
}

// 第二步兜底：英式字段里有这个音素
export function exampleMatchesUk(ipaUk: string, symbol: string): boolean {
  return ipaPhonemes(ipaUk).includes(matchSymbolOf(symbol));
}

// 对应的美式符号；没有差异时返回英式本身
export function symbolUsOf(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  if (info && info.symbolUs !== undefined && info.symbolUs.length > 0) {
    return info.symbolUs;
  }
  return symbol;
}

// 双字符音标（iː / eɪ / əʊ / ɪə …）在大字展示时缩一档，避免溢出
export function phonemeFontSize(symbol: string, base: number): number {
  return symbol.length > 1 ? Math.floor(base * 0.62) : base;
}

// TTS 无法朗读音标字符，用该音标的代表例词来代替发音
export function phonemeSampleWord(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  if (!info || info.fallback.length === 0) {
    return '';
  }
  return info.fallback[0];
}

// 展示用的常见拼写：优先人工整理的那份，没有时退回内部匹配表
export function spellingChips(symbol: string): string[] {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  if (info === undefined) {
    return [];
  }
  const listed = info.displaySpellings;
  return listed !== undefined && listed.length > 0 ? listed : info.spellings;
}

interface PhonemeAudioItem {
  symbol: string;
  file: string;
}

// 音标录音整套取自 julebu.co 的 /audio/phonemes/（ADTS AAC），
// 文件名为「序号-音标符号」（phoneme-01-iː.aac），既能排序又一眼看出是哪个音。
// 例外：`ɚ` 是美式卷舌音，那套里没有（网页把它当 ə），保留原录音 phoneme-12-ɚ.mp3。
const PHONEME_AUDIO: PhonemeAudioItem[] = [
  { symbol: 'iː', file: 'audio/phoneme-01-iː.aac' }, { symbol: 'ɜː', file: 'audio/phoneme-02-ɜː.aac' },
  { symbol: 'ɑː', file: 'audio/phoneme-03-ɑː.aac' }, { symbol: 'ɔː', file: 'audio/phoneme-04-ɔː.aac' },
  { symbol: 'uː', file: 'audio/phoneme-05-uː.aac' }, { symbol: 'ɪ', file: 'audio/phoneme-06-ɪ.aac' },
  { symbol: 'e', file: 'audio/phoneme-07-e.aac' }, { symbol: 'æ', file: 'audio/phoneme-08-æ.aac' },
  { symbol: 'ə', file: 'audio/phoneme-09-ə.aac' }, { symbol: 'ʌ', file: 'audio/phoneme-10-ʌ.aac' },
  { symbol: 'ʊ', file: 'audio/phoneme-11-ʊ.aac' }, { symbol: 'ɚ', file: 'audio/phoneme-12-ɚ.mp3' },
  { symbol: 'eɪ', file: 'audio/phoneme-13-eɪ.aac' }, { symbol: 'aɪ', file: 'audio/phoneme-14-aɪ.aac' },
  { symbol: 'ɔɪ', file: 'audio/phoneme-15-ɔɪ.aac' }, { symbol: 'əʊ', file: 'audio/phoneme-16-əʊ.aac' },
  { symbol: 'aʊ', file: 'audio/phoneme-17-aʊ.aac' }, { symbol: 'ɪə', file: 'audio/phoneme-18-ɪə.aac' },
  { symbol: 'eə', file: 'audio/phoneme-19-eə.aac' }, { symbol: 'ʊə', file: 'audio/phoneme-20-ʊə.aac' },
  { symbol: 'p', file: 'audio/phoneme-21-p.aac' }, { symbol: 'b', file: 'audio/phoneme-22-b.aac' },
  { symbol: 't', file: 'audio/phoneme-23-t.aac' }, { symbol: 'd', file: 'audio/phoneme-24-d.aac' },
  { symbol: 'k', file: 'audio/phoneme-25-k.aac' }, { symbol: 'ɡ', file: 'audio/phoneme-26-ɡ.aac' },
  { symbol: 'f', file: 'audio/phoneme-27-f.aac' }, { symbol: 'v', file: 'audio/phoneme-28-v.aac' },
  { symbol: 'θ', file: 'audio/phoneme-29-θ.aac' }, { symbol: 'ð', file: 'audio/phoneme-30-ð.aac' },
  { symbol: 's', file: 'audio/phoneme-31-s.aac' }, { symbol: 'z', file: 'audio/phoneme-32-z.aac' },
  { symbol: 'ʃ', file: 'audio/phoneme-33-ʃ.aac' }, { symbol: 'ʒ', file: 'audio/phoneme-34-ʒ.aac' },
  { symbol: 'h', file: 'audio/phoneme-35-h.aac' }, { symbol: 'r', file: 'audio/phoneme-36-r.aac' },
  { symbol: 'tʃ', file: 'audio/phoneme-37-tʃ.aac' }, { symbol: 'dʒ', file: 'audio/phoneme-38-dʒ.aac' },
  { symbol: 'tr', file: 'audio/phoneme-39-tr.aac' }, { symbol: 'dr', file: 'audio/phoneme-40-dr.aac' },
  { symbol: 'ts', file: 'audio/phoneme-41-ts.aac' }, { symbol: 'dz', file: 'audio/phoneme-42-dz.aac' },
  { symbol: 'm', file: 'audio/phoneme-43-m.aac' }, { symbol: 'n', file: 'audio/phoneme-44-n.aac' },
  { symbol: 'ŋ', file: 'audio/phoneme-45-ŋ.aac' }, { symbol: 'l', file: 'audio/phoneme-46-l.aac' },
  { symbol: 'j', file: 'audio/phoneme-47-j.aac' }, { symbol: 'w', file: 'audio/phoneme-48-w.aac' },
  { symbol: 'ɒ', file: 'audio/phoneme-49-ɒ.mp3' }
];

export function phonemeAudioFile(symbol: string): string {
  const item = PHONEME_AUDIO.find((p: PhonemeAudioItem) => p.symbol === symbol);
  return item ? item.file : '';
}

// 没有录音的音标不可播放，界面上的 Listen 应保持灰色
export function canPlayPhoneme(symbol: string): boolean {
  return phonemeAudioFile(symbol).length > 0;
}

let darkTheme = false;

export function setPhonemeTheme(dark: boolean): void {
  darkTheme = dark;
}

// 10 组 × 明暗两套配色：键与 PHONEME_GROUPS 一致
const GROUP_BG_LIGHT: Map<string, string> = new Map<string, string>([
  ['Long Vowels', '#FFF0E8'], ['Short Vowels', '#E9F1FF'],
  ['Closing Diphthongs', '#FFF6DE'], ['Centring Diphthongs', '#DDEFE9'],
  ['Plosives', '#FFECEA'],
  ['Fricatives', '#E4F6F8'], ['Affricates', '#F3EAFB'],
  ['Nasals', '#E7F7EF'], ['Lateral', '#E9EEFB'], ['Glides', '#FCE8F1']
]);
const GROUP_BG_DARK: Map<string, string> = new Map<string, string>([
  ['Long Vowels', '#3A2418'], ['Short Vowels', '#1C2A4A'],
  ['Closing Diphthongs', '#382F14'], ['Centring Diphthongs', '#123028'],
  ['Plosives', '#3A1A16'],
  ['Fricatives', '#122F33'], ['Affricates', '#2B1A3A'],
  ['Nasals', '#16302A'], ['Lateral', '#1A2340'], ['Glides', '#3A1A2C']
]);
const GROUP_FG_LIGHT: Map<string, string> = new Map<string, string>([
  ['Long Vowels', '#C4501E'], ['Short Vowels', '#2F5FD0'],
  ['Closing Diphthongs', '#A97400'], ['Centring Diphthongs', '#15806B'],
  ['Plosives', '#C0392B'],
  ['Fricatives', '#0F7B8A'], ['Affricates', '#7A3FB0'],
  ['Nasals', '#1B8A5E'], ['Lateral', '#3B5BA5'], ['Glides', '#B0367A']
]);
const GROUP_FG_DARK: Map<string, string> = new Map<string, string>([
  ['Long Vowels', '#F2A97A'], ['Short Vowels', '#9DBBFF'],
  ['Closing Diphthongs', '#E5C97A'], ['Centring Diphthongs', '#6FD3A8'],
  ['Plosives', '#FF9B8A'],
  ['Fricatives', '#6FD8E6'], ['Affricates', '#C9A6F0'],
  ['Nasals', '#7FE0B4'], ['Lateral', '#A8BCE8'], ['Glides', '#F09BC8']
]);

export function phonemeGroupBg(group: string): string {
  const table = darkTheme ? GROUP_BG_DARK : GROUP_BG_LIGHT;
  const value = table.get(group);
  return value === undefined ? (darkTheme ? '#1A2340' : '#E9EEFB') : value;
}

export function phonemeGroupColor(group: string): string {
  const table = darkTheme ? GROUP_FG_DARK : GROUP_FG_LIGHT;
  const value = table.get(group);
  return value === undefined ? (darkTheme ? '#A8BCE8' : '#3B5BA5') : value;
}

export function phonemeColorFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeGroupColor(info.group) : '#17203A';
}

export function phonemeBgFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeGroupBg(info.group) : '#EEF1F8';
}

// 按发音类型着色：type 与 group 同值，直接复用分组配色
 export function phonemeTypeBg(type: string): string {
  return phonemeGroupBg(type);
}

export function phonemeTypeColor(type: string): string {
  return phonemeGroupColor(type);
}

export function phonemeTypeColorFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeTypeColor(info.type) : '#17203A';
}

export function phonemeTypeBgFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeTypeBg(info.type) : '#EEF1F8';
}

// 词典用括号表示可省略的音，也会夹带 (for v.)、(be) 这类说明；
// 纯音标的括注只去掉括号，说明性括注整段删除
function unwrapOptionalSounds(ipa: string): string {
  let result = '';
  let i = 0;
  while (i < ipa.length) {
    const ch = ipa.charAt(i);
    if (ch !== '(') {
      result += ch;
      i += 1;
      continue;
    }
    const end = ipa.indexOf(')', i + 1);
    if (end < 0) {
      result += ipa.substring(i);
      break;
    }
    const text = ipa.substring(i + 1, end).trim();
    // (r) 是英式非卷舌的可选连读 r，沿用原有约定直接去掉
    if (text.length > 0 && text !== 'r' && isPhonemeSequence(text)) {
      result += text;
    }
    i = end + 1;
  }
  return result;
}

function isPhonemeSequence(text: string): boolean {
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of MATCH_SYMBOLS) {
      const chunk = text.substring(i, i + symbol.length);
      if (chunk.length === symbol.length && fluentChunk(chunk) === symbol) {
        matched = symbol;
        break;
      }
    }
    if (matched.length === 0) {
      return false;
    }
    i += matched.length;
  }
  return true;
}

// 在线查词会把同一词的多个读音用分号并列存进同一字段（could /kʊd; kəd/）。
// 分号不是音标字符，保留会让整条音标被判定为不可识别；展示与分词都只取第一份读音。
// 空格或逗号拼接的多读音仍交给「音标待规范」人工判断，不做自动择一。
function firstReading(ipa: string): string {
  const idx = ipa.indexOf(';');
  return idx < 0 ? ipa : ipa.substring(0, idx);
}

// 词典里混用了美式和简写音标，统一成应用的音标写法，避免双字符音标被拆开。
// usField 标记串是否来自美式字段：美式把长音写成裸 i（he /hi/），
// 英式把短音写成裸 i（-ing / -ed / happy 元音），两侧归一方向相反。
function normalizeNotation(ipa: string, usField: boolean = false): string {
  return firstReading(unwrapOptionalSounds(ipa))
    // 双元音的简写 / 美式写法
    .replace(/oʊ/g, 'əʊ')
    .replace(/əu/g, 'əʊ')
    .replace(/ei/g, 'eɪ')
    .replace(/ai/g, 'aɪ')
    // widespread 等个别词把 /aɪ/ 写成 ʌɪ，不归一会拆成 ʌ + ɪ
    .replace(/ʌɪ/g, 'aɪ')
    .replace(/au/g, 'aʊ')
    .replace(/oi/g, 'ɔɪ')
    .replace(/ɔi/g, 'ɔɪ')
    // 词典里的 boy /bɒɪ/ 系列写法，不归一会拆成 ɒ + ɪ，导致 /ɔɪ/ 漏词、loyal 误算进 /ɪə/
    .replace(/ɒɪ/g, 'ɔɪ')
    // 词典把 toy 的美式 /tɔɪ/ 写成 /tɔːɪ/，不归一会拆成 ɔː + ɪ
    .replace(/ɔːɪ/g, 'ɔɪ')
    // 英式的 ɒ 是独立音位与独立卡片，全程保留原符号；美式字段不含 ɒ。
    // 美式文本里的 ɒ 只在显示/出题时按口音映射到 ɑː。
    .replace(/iə/g, 'iːə')
    // uə 是 u + ə（actual /ˈæktʃuəl/、annual /ˈænjuəl/），卷舌双元音在本词典一律写作 ʊə，
    // 合并会凭空造出 ʊr：actual 就会显示成 /ˈæktʃʊrl/
    // 词典里大量 -ing / -ed / -ly 与词尾 happy 元音把 /ɪ/ 写成裸 i；
    // 不归一会在分词时被当成未知字符丢掉，导致该词匹配不到任何音标。
    // 美式字段反过来：裸 i 是长音的简写（he /hi/、see /si/），归一为 iː。
    // 守卫要同时排除 : 与 ː：normalizeNotation 跑在冒号转长音符之前。
    .replace(/i(?![:ː])/g, usField ? 'iː' : 'ɪ')
    // 其他元音 / 卷舌写法
    .replace(/əː/g, 'ɜː')
    .replace(/aː/g, 'ɑː')
    // 美式字段常用裸 ɑ 表示 ɑː（grandpa /ˈgændpɑ/）
    .replace(/ɑ(?!ː)/g, 'ɑː')
    // 美式系统把 ɔː 写成裸 ɔ（draw /drɔ/）；英式裸 ɔ 含义不明，保持原样交人工修订
    .replace(/ɔ(?!ː|ɪ)/g, usField ? 'ɔː' : 'ɔ')
    .replace(/ɛː/g, 'eə')
    .replace(/ɔr/g, 'ɔːr')
    .replace(/ɑr/g, 'ɑːr')
    .replace(/ou/g, 'aʊ')
    // 美式词典写法的裸 u 就是 /uː/（computer /kəmˈpjutə/、absolutely /ˈæbsəlutli/）；
    // 必须在 ou→aʊ 之后，否则音标 audio /ˈɔːdiou/ 会被拆成 aʊ + uː
    .replace(/u(?![:ː])/g, 'uː')
    .replace(/o(?![uʊː])/g, 'əʊ')
    .replace(/ɛ/g, 'e')
    .replace(/ɝ/g, 'ɜː')
    .replace(/ɜ(?!ː)/g, 'ɜː')
    .replace(/y/g, 'j')
    // 双字符辅音的连写形式
    .replace(/ʧ/g, 'tʃ')
    .replace(/ʤ/g, 'dʒ')
    .replace(/ʦ/g, 'ts')
    .replace(/ʣ/g, 'dz')
    .replace(/ʳ/g, '')
    // 源数据编码缺字：^ 是 ɡ（greatest /ˈ^reɪtist/）、\\ 是 ɜː（quirky /ˈkw\\ːki/）
    .replace(/\^/g, 'ɡ')
    .replace(/\\\\/g, 'ɜː')
    // 个别词条用 ' 当主重音、= 当杂符
    .replace(/'/g, 'ˈ')
    .replace(/=/g, '')
    .replace(/[\u0300-\u036F]/g, '')
    .replace(/[\u200B-\u200D\uFEFF]/g, '');
}

// 词典里还有少量未纳入自动归一化的写法：裸 ɔ（不带 ː、不是 ɔɪ），
// 如 Boston /ˈbɔstən/、Hong Kong /hɔŋ/、washed /wɔʃt/、Florida /ˈflɔridə/。
// 它既可能是英式短音 /ɒ/，也可能是英式长音 /ɔː/，自动映射容易改错，因此保持原样；
// 词典页的「音标待规范」过滤会列出这些词条，供人工修订。
// ɔr 混了美式卷舌 r（英式应为 ɔː），美式符号 oʊ / ɝ / ɚ 混进英式，同样无法自动判定，一并列出。
// 词典把多份读音拼在同一字段：/tʃænt tʃɑːnt/、/əˈɡen, əˈɡen/。
// 选哪一份是语义判断，自动归一只能择一，因此交给人工修订。
function hasConcatenatedReadings(ipa: string, word: string): boolean {
  let text = '';
  let i = 0;
  while (i < ipa.length) {
    const ch = ipa.charAt(i);
    if (ch === '(') {
      const end = ipa.indexOf(')', i + 1);
      if (end < 0) {
        break;
      }
      i = end + 1;
      continue;
    }
    if (ch !== '/' && ch !== '[' && ch !== ']') {
      text += ch;
    }
    i += 1;
  }
  text = text.trim();
  if (text.length === 0) {
    return false;
  }
  // 分号、句点、逗号后跟空格：多个读音串在一起
  if (/[,;.]\s/.test(text)) {
    return true;
  }
  if (!/\s/.test(text) || word.length === 0) {
    return false;
  }
  // 单个小写单词的音标里不该出现空格；全大写缩写（TV、RSVP）是按字母念的，例外
  for (let k = 0; k < word.length; k++) {
    const code = word.charCodeAt(k);
    if (code < 97 || code > 122) {
      return false;
    }
  }
  return true;
}

// 音素数量远超字母数量：要么拼了多份读音，要么是别人家词的音标（kruger /ˈstefənjsjəj.../）
// 先用字符数做便宜的前置闸门，避免 6 万词每次过滤都跑一遍分词
function hasOverlongTranscription(ipa: string, word: string, usField: boolean = false): boolean {
  if (word.length < 3) {
    return false;
  }
  for (let i = 0; i < word.length; i++) {
    const code = word.charCodeAt(i);
    if (code < 97 || code > 122) {
      return false;
    }
  }
  let marks = 0;
  for (let i = 0; i < ipa.length; i++) {
    const ch = ipa.charAt(i);
    if (ch === '/' || ch === 'ˈ' || ch === 'ˌ' || ch === ' ' || ch === '(' || ch === ')') {
      continue;
    }
    marks += 1;
  }
  if (marks < word.length * 2) {
    return false;
  }
  return ipaPhonemes(ipa, usField).length >= word.length * 2.2;
}

export function ipaNeedsNotationReview(ipa: string, word: string = '', usField: boolean = false): boolean {
  if (ipa.trim().length === 0) {
    return false;
  }
  if (hasConcatenatedReadings(ipa, word)) {
    return true;
  }
  if (hasOverlongTranscription(ipa, word, usField)) {
    return true;
  }
  if (usField) {
    return false;
  }
  if (/ɔ(?!ː|ɪ)/.test(ipa)) {
    return true;
  }
  return /oʊ|ɝ|ɚ/.test(ipa);
}

function normalizeIpa(ipa: string, usField: boolean = false): string {
  // 保留 ˈ ˌ 和空格：它们是音节 / 词与词之间的边界，不能让双字符音标跨过去匹配。
  // 例如 outside /ˌaʊtˈsaɪd/ 去掉重音后会变成 aʊtsaɪd，t + s 会被误判成 /ts/。
  return normalizeNotation(ipa, usField)
    .replace(/\//g, '')
    .replace(/:/g, 'ː')
    .replace(/g/g, 'ɡ');
}

// ipaPhonemes 的结果缓存：同一个音标串会被反复解析（分词、音标题构建、卡片展示），
// 每次都要跑 ~35 条正则；按原始串缓存，超过上限整体清空。
const IPA_CACHE_LIMIT: number = 4000;
const ipaTokenCache: Map<string, string[]> = new Map<string, string[]>();

export function ipaPhonemes(ipa: string, usField: boolean = false): string[] {
  const cacheKey = `${usField ? 'us' : 'uk'}|${ipa}`;
  const cached = ipaTokenCache.get(cacheKey);
  if (cached !== undefined) {
    return cached.slice();
  }
  const text = normalizeIpa(ipa, usField);
  const result: string[] = [];
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of MATCH_SYMBOLS) {
      if (text.startsWith(symbol, i)) {
        matched = symbol;
        break;
      }
    }
    if (matched.length === 0) {
      i += 1;
    } else {
      result.push(matched);
      i += matched.length;
    }
  }
  if (ipaTokenCache.size >= IPA_CACHE_LIMIT) {
    ipaTokenCache.clear();
  }
  ipaTokenCache.set(cacheKey, result);
  return result.slice();
}

export function containsPhoneme(ipa: string, symbol: string, usField: boolean = false): boolean {
  return ipaPhonemes(ipa, usField).includes(symbol);
}

// 词典美式字段偶尔把单词拼写直接当音标（grandpa 写作 /grandpa/）。
// 归一后仍有未识别字符，说明这一栏不能用，调用方应回退到另一个音标字段
export function ipaHasUnrecognized(ipa: string, usField: boolean = false): boolean {
  const text = normalizeIpa(ipa, usField);
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of MATCH_SYMBOLS) {
      if (text.startsWith(symbol, i)) {
        matched = symbol;
        break;
      }
    }
    if (matched.length > 0) {
      i += matched.length;
      continue;
    }
    const ch = text.charAt(i);
    if (ch !== 'ˈ' && ch !== 'ˌ' && ch !== ' ') {
      return true;
    }
    i += 1;
  }
  return false;
}

export interface IpaSegment {
  text: string;
  symbol: string;
}

function fluentChunk(chunk: string): string {
  return chunk.replace(/g/g, 'ɡ').replace(/:/g, 'ː');
}

// 按已分好的音素序列切分：重音、斜杠、空格等标记按原位保留。
// 序列与原文对不上（字形归一差异）时返回空数组，调用方退回最长匹配
function segmentsBySymbols(text: string, symbols: string[], usStyle: boolean): IpaSegment[] {
  const segments: IpaSegment[] = [];
  let i = 0;
  let k = 0;
  while (i < text.length) {
    if (k < symbols.length) {
      const token = symbols[k];
      const chunk = text.substring(i, i + token.length);
      if (chunk.length === token.length && fluentChunk(chunk) === token) {
        if (token === 'ɒ') {
          segments.push({ text: usStyle ? 'ɑ' : 'ɒ', symbol: usStyle ? 'ɑː' : 'ɒ' });
        } else {
          segments.push({ text: usStyle ? symbolUsOf(token) : token, symbol: token });
        }
        i += token.length;
        k += 1;
        continue;
      }
    }
    // 不是下一个音素，就当标记字符（重音、斜杠、词间空格）原样保留
    const ch = text.charAt(i);
    const last: IpaSegment | undefined = segments.length > 0 ? segments[segments.length - 1] : undefined;
    if (last !== undefined && last.symbol.length === 0) {
      last.text += ch;
    } else {
      segments.push({ text: ch, symbol: '' });
    }
    i += 1;
  }
  if (k < symbols.length) {
    return [];
  }
  return segments;
}

export function ipaSegments(ipa: string, usStyle: boolean = true, symbols: string[] = []): IpaSegment[] {
  // usStyle 同时表示「这是美式字段」：字形用 KK 写法，裸 i 也按长音归一
  const text = normalizeNotation(ipa, usStyle);
  // 调用方已经按词素边界分好词（phonemesForWord）时优先照它的序列切，
  // 避免 footstep 的 t|s 被最长匹配吃成破擦音 /ts/
  if (symbols.length > 0) {
    const bySymbols = segmentsBySymbols(text, symbols, usStyle);
    if (bySymbols.length > 0) {
      return bySymbols;
    }
  }
  const segments: IpaSegment[] = [];
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of MATCH_SYMBOLS) {
      const chunk = text.substring(i, i + symbol.length);
      if (chunk.length === symbol.length && fluentChunk(chunk) === symbol) {
        matched = symbol;
        break;
      }
    }
    if (matched.length > 0) {
      if (matched === 'ɒ') {
        // 英式 ɒ 是独立音位与独立卡片；美式文本并入 ɑː
        segments.push({ text: usStyle ? 'ɑ' : 'ɒ', symbol: usStyle ? 'ɑː' : 'ɒ' });
      } else {
        // text 只决定字形：美式套 KK（əʊ→oʊ、eə→ɛr、ɜː→ɝ），英式保留原符号。
        // symbol 始终是内部音标，着色与跳转都按它走，不受 usStyle 影响
        segments.push({ text: usStyle ? symbolUsOf(matched) : matched, symbol: matched });
      }
      i += matched.length;
    } else {
      const ch = text.charAt(i);
      const last = segments.length > 0 ? segments[segments.length - 1] : undefined;
      if (last && last.symbol.length === 0) {
        last.text += ch;
      } else {
        segments.push({ text: ch, symbol: '' });
      }
      i += 1;
    }
  }
  return segments;
}

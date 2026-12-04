export interface PhonemeInfo {
  symbol: string;
  // 展示用的美式符号（KK 音标）；与内部符号相同时留空
  symbolUs?: string;
  // 首页音标 Tab 分组：按 KK 音标的九类
  group: string;
  // 发音类型：与 group 同值，供详情卡显示与配色
  type: string;
  typeCn: string;
  // 常见字母拼写形式
  spellings: string[];
  description: string;
  fallback: string[];
}

// KK 美式音标的分组顺序：22 个元音在前，28 个辅音在后
export const PHONEME_GROUPS: string[] = ['Front Vowels', 'Back Vowels', 'R-colored Vowels', 'Diphthongs',
  'Plosives', 'Fricatives', 'Affricates', 'Nasals', 'Liquids & Glides'];

export const PHONEMES: PhonemeInfo[] = [
  // ── 前元音 6 ──
  { symbol: 'iː', symbolUs: 'i', group: 'Front Vowels', type: 'Front Vowels', typeCn: '前元音', spellings: ['ee', 'ea', 'e', 'ie', 'ei', 'ey', 'y'], description: 'as in green', fallback: ['green', 'three', 'teacher'] },
  { symbol: 'ɪ', group: 'Front Vowels', type: 'Front Vowels', typeCn: '前元音', spellings: ['i', 'y', 'e', 'u', 'o', 'ui'], description: 'as in fish', fallback: ['fish', 'milk', 'big'] },
  { symbol: 'e', symbolUs: 'ɛ', group: 'Front Vowels', type: 'Front Vowels', typeCn: '前元音', spellings: ['e', 'ea', 'a', 'ai'], description: 'as in pen', fallback: ['pen', 'red', 'desk'] },
  { symbol: 'æ', group: 'Front Vowels', type: 'Front Vowels', typeCn: '前元音', spellings: ['a'], description: 'as in cat', fallback: ['cat', 'bag', 'hand'] },
  { symbol: 'ɑː', symbolUs: 'ɑ', group: 'Front Vowels', type: 'Front Vowels', typeCn: '前元音', spellings: ['ar', 'a', 'o', 'al', 'au', 'ear', 'ou'], description: 'as in car', fallback: ['car', 'hot', 'father'] },

  // ── 后元音 6 ──
  { symbol: 'ɔː', symbolUs: 'ɔ', group: 'Back Vowels', type: 'Back Vowels', typeCn: '后元音', spellings: ['or', 'aw', 'au', 'al', 'ar', 'o', 'oor', 'our', 'oar', 'ore', 'ough'], description: 'as in horse', fallback: ['horse', 'door', 'tall'] },
  { symbol: 'ʊ', group: 'Back Vowels', type: 'Back Vowels', typeCn: '后元音', spellings: ['oo', 'u', 'o', 'ou'], description: 'as in book', fallback: ['book', 'foot', 'good'] },
  { symbol: 'uː', symbolUs: 'u', group: 'Back Vowels', type: 'Back Vowels', typeCn: '后元音', spellings: ['oo', 'u', 'ue', 'ui', 'ew', 'ou', 'o', 'eu'], description: 'as in moon', fallback: ['moon', 'school', 'room'] },
  { symbol: 'ʌ', group: 'Back Vowels', type: 'Back Vowels', typeCn: '后元音', spellings: ['u', 'o', 'ou', 'oo'], description: 'as in sun', fallback: ['sun', 'bus', 'run'] },
  { symbol: 'ə', group: 'Back Vowels', type: 'Back Vowels', typeCn: '后元音', spellings: ['a', 'e', 'o', 'u', 'i', 'er', 'or', 'ar'], description: 'as in about', fallback: ['about', 'banana', 'sofa'] },

  // ── 卷舌元音 2 ──
  { symbol: 'ɚ', symbolUs: 'ɚ', group: 'R-colored Vowels', type: 'R-colored Vowels', typeCn: '卷舌元音', spellings: ['er', 'or', 'ar', 'ure'], description: 'as in better', fallback: ['better', 'teacher', 'water'] },
  { symbol: 'ɜː', symbolUs: 'ɝ', group: 'R-colored Vowels', type: 'R-colored Vowels', typeCn: '卷舌元音', spellings: ['er', 'ir', 'ur', 'ear', 'or', 'our'], description: 'as in bird', fallback: ['bird', 'girl', 'nurse'] },

  // ── 双元音 8 ──
  { symbol: 'eɪ', group: 'Diphthongs', type: 'Diphthongs', typeCn: '双元音', spellings: ['a', 'ai', 'ay', 'ei', 'ey', 'eigh', 'ea'], description: 'as in cake', fallback: ['cake', 'train', 'play'] },
  { symbol: 'aɪ', group: 'Diphthongs', type: 'Diphthongs', typeCn: '双元音', spellings: ['i', 'y', 'igh', 'ie', 'uy', 'i-e'], description: 'as in five', fallback: ['five', 'bike', 'tiger'] },
  { symbol: 'ɔɪ', group: 'Diphthongs', type: 'Diphthongs', typeCn: '双元音', spellings: ['oi', 'oy'], description: 'as in boy', fallback: ['boy', 'toy', 'coin'] },
  { symbol: 'aʊ', group: 'Diphthongs', type: 'Diphthongs', typeCn: '双元音', spellings: ['ou', 'ow'], description: 'as in house', fallback: ['house', 'mouth', 'flower'] },
  { symbol: 'əʊ', symbolUs: 'oʊ', group: 'Diphthongs', type: 'Diphthongs', typeCn: '双元音', spellings: ['o', 'oa', 'ow', 'oe', 'ou', 'ough'], description: 'as in nose', fallback: ['nose', 'home', 'snow'] },
  { symbol: 'ɪə', symbolUs: 'ɪr', group: 'Diphthongs', type: 'Diphthongs', typeCn: '双元音', spellings: ['eer', 'ere', 'ear', 'ier', 'eir'], description: 'as in ear', fallback: ['ear', 'near', 'idea'] },
  { symbol: 'eə', symbolUs: 'ɛr', group: 'Diphthongs', type: 'Diphthongs', typeCn: '双元音', spellings: ['air', 'are', 'ear', 'eir'], description: 'as in chair', fallback: ['chair', 'pear', 'bear'] },
  { symbol: 'ʊə', symbolUs: 'ʊr', group: 'Diphthongs', type: 'Diphthongs', typeCn: '双元音', spellings: ['oor', 'our', 'ure'], description: 'as in tour', fallback: ['tour', 'sure', 'poor'] },

  // ── 爆破音 6 ──
  { symbol: 'p', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['p', 'pp'], description: 'as in pen', fallback: ['pen', 'apple', 'panda'] },
  { symbol: 'b', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['b', 'bb'], description: 'as in book', fallback: ['book', 'bag', 'big'] },
  { symbol: 't', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['t', 'tt', 'ed', 'th'], description: 'as in tiger', fallback: ['tiger', 'cat', 'ten'] },
  { symbol: 'd', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['d', 'dd', 'ed'], description: 'as in dog', fallback: ['dog', 'desk', 'door'] },
  { symbol: 'k', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['k', 'c', 'ck', 'ch', 'q', 'que', 'x', 'cc'], description: 'as in cat', fallback: ['cat', 'cake', 'school'] },
  { symbol: 'ɡ', symbolUs: 'g', group: 'Plosives', type: 'Plosives', typeCn: '爆破音', spellings: ['g', 'gg', 'gu', 'gh', 'x'], description: 'as in good', fallback: ['good', 'green', 'dog'] },

  // ── 摩擦音 9 ──
  { symbol: 'f', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['f', 'ff', 'ph', 'gh', 'lf'], description: 'as in fish', fallback: ['fish', 'five', 'foot'] },
  { symbol: 'v', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['v', 've'], description: 'as in five', fallback: ['five', 'river', 'love'] },
  { symbol: 's', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['s', 'ss', 'c', 'sc', 'ps', 'ce'], description: 'as in sun', fallback: ['sun', 'school', 'bus'] },
  { symbol: 'z', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['z', 's', 'zz', 'se', 'x'], description: 'as in nose', fallback: ['nose', 'zoo', 'zero'] },
  { symbol: 'θ', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['th'], description: 'as in three', fallback: ['three', 'mouth', 'thank you'] },
  { symbol: 'ð', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['th', 'the'], description: 'as in father', fallback: ['father', 'mother', 'brother'] },
  { symbol: 'ʃ', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['sh', 'ti', 'ci', 'ch', 's', 'ssi', 'ss'], description: 'as in fish', fallback: ['fish', 'ship', 'she'] },
  { symbol: 'ʒ', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['si', 's', 'ge', 'gi'], description: 'as in measure', fallback: ['measure', 'television', 'usually'] },
  { symbol: 'h', group: 'Fricatives', type: 'Fricatives', typeCn: '摩擦音', spellings: ['h', 'wh'], description: 'as in hand', fallback: ['hand', 'happy', 'horse'] },

  // ── 破擦音 6 ──
  { symbol: 'tʃ', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['ch', 'tch', 't'], description: 'as in chair', fallback: ['chair', 'teacher', 'lunch'] },
  { symbol: 'dʒ', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['j', 'g', 'ge', 'dge'], description: 'as in juice', fallback: ['juice', 'jump', 'orange'] },
  // 站点音标表没有这四个塞擦音，因此没有录音；练习与示例词照旧，只是 Listen 不可点
  { symbol: 'tr', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['tr'], description: 'as in tree', fallback: ['tree', 'train', 'try'] },
  { symbol: 'dr', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['dr'], description: 'as in draw', fallback: ['draw', 'drink', 'dress'] },
  { symbol: 'ts', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['ts', 'tes'], description: 'as in cats', fallback: ['cats', 'hats', 'sits'] },
  { symbol: 'dz', group: 'Affricates', type: 'Affricates', typeCn: '破擦音', spellings: ['ds'], description: 'as in beds', fallback: ['beds', 'hands', 'birds'] },

  // ── 鼻音 3 ──
  { symbol: 'm', group: 'Nasals', type: 'Nasals', typeCn: '鼻音', spellings: ['m', 'mm', 'mb'], description: 'as in monkey', fallback: ['monkey', 'milk', 'mouth'] },
  { symbol: 'n', group: 'Nasals', type: 'Nasals', typeCn: '鼻音', spellings: ['n', 'nn', 'kn', 'gn', 'pn'], description: 'as in nose', fallback: ['nose', 'night', 'sun'] },
  { symbol: 'ŋ', group: 'Nasals', type: 'Nasals', typeCn: '鼻音', spellings: ['ng', 'n', 'nk'], description: 'as in sing', fallback: ['sing', 'morning', 'evening'] },

  // ── 边音 / 卷舌音 / 半元音 4 ──
  { symbol: 'l', group: 'Liquids & Glides', type: 'Liquids & Glides', typeCn: '边音/卷舌/半元音', spellings: ['l', 'll', 'le'], description: 'as in lion', fallback: ['lion', 'milk', 'school'] },
  { symbol: 'r', group: 'Liquids & Glides', type: 'Liquids & Glides', typeCn: '边音/卷舌/半元音', spellings: ['r', 'rr', 'wr', 'rh'], description: 'as in red', fallback: ['red', 'run', 'rain'] },
  { symbol: 'j', group: 'Liquids & Glides', type: 'Liquids & Glides', typeCn: '边音/卷舌/半元音', spellings: ['y', 'i', 'u'], description: 'as in yellow', fallback: ['yellow', 'yes', 'you'] },
  { symbol: 'w', group: 'Liquids & Glides', type: 'Liquids & Glides', typeCn: '边音/卷舌/半元音', spellings: ['w', 'wh', 'u'], description: 'as in water', fallback: ['water', 'wind', 'window'] }
];

const SORTED_SYMBOLS: string[] = PHONEMES.map((p: PhonemeInfo) => p.symbol).sort((a: string, b: string) => b.length - a.length);

// 发音技巧：口型与舌位 + 中国学习者最常见的错读。与 PHONEMES 一一对应
const PHONEME_TIPS: string[][] = [
  ['ɪ', '短促「衣」：嘴角微展，舌前部略抬但不紧张，别拉成 /iː/（sit 不是 seat）。', 'Short relaxed "i": the front of the tongue mid-high, no tension, never stretched into /iː/.'],
  ['e', '短促「哎」：上下齿间约一根手指，舌前部半抬，别滑成双元音。', 'Short "e": jaw half open, tongue front mid-high, keep it a pure vowel.'],
  ['æ', '张大嘴的「啊」：下巴放低、嘴角向两边拉，比 /e/ 更开（cat 不是 ket）。', 'Wide "a": drop the jaw and spread the lips; much more open than /e/.'],
  ['ɛ', '比 /e/ 口型再大一点的「哎」：舌位略低，下巴更开（bed、said）。美式里 /e/ 与 /ɛ/ 是同一个音的两种写法。', 'A slightly opener "e": lower tongue, more jaw; US uses /e/ and /ɛ/ for the same sound.'],
  ['ʌ', '短促「阿」：嘴唇放松、舌位居中，既不圆唇也不拉长。', 'Short central "u": relaxed lips, tongue in the middle, unrounded and brief.'],
  ['ɑː', '张大嘴的「啊」：下巴放低、舌身后缩、不圆唇；美式 car、hot、father 都是它。', 'Open "ah": jaw down, tongue low and back, unrounded; US car, hot and father all use it.'],
  ['ʊ', '短促「乌」：圆唇但不前突，舌后部抬起，比 /uː/ 低而松（book 不是 boo）。', 'Short "oo": loosely rounded lips, tongue back and high but slacker than /uː/.'],
  ['ə', '弱读的「呃」：唇舌完全放松、又轻又短，只在非重读音节出现。', 'The schwa: completely relaxed lips and tongue, light and short, only in unstressed syllables.'],
  ['ɚ', '卷舌的「尔」：舌身放松、舌尖轻轻卷起，只用在轻读音节（teacher、better）。', 'R-colored schwa: relaxed tongue with a light curl, only in unstressed syllables.'],
  ['iː', '长「衣」：嘴角向两边拉开，舌前部抬高，音要长而稳（seat）。', 'Long "ee": lips spread, front of the tongue high, hold it long and steady.'],
  ['ɔː', '圆唇的「哦」：双唇收圆、舌身后缩，美式 door、law 都用它。', 'Rounded "aw": lips rounded, tongue back; US door and law both use it.'],
  ['o', '圆唇的「欧」：双唇收圆、舌后部抬起，比双元音 /oʊ/ 更短更纯（go）。', 'Rounded "o": lips rounded, back of the tongue high; shorter and purer than /oʊ/.'],
  ['uː', '长「乌」：嘴唇用力收圆前突，舌后部高抬（moon）。', 'Long "oo": lips firmly rounded and forward, back of the tongue high.'],
  ['ɜː', '长「呃」：唇形中性、舌位居中，音要长；英式不卷舌，美式要卷。', 'Long central vowel: neutral lips, mid tongue, held long; rhotic in US.'],
  ['eɪ', '从 /e/ 滑到 /ɪ/：前重后轻，别读成单音「哎」（cake）。', 'Glide from /e/ to /ɪ/: strong first half, light second half.'],
  ['aɪ', '从张大的 /a/ 滑到 /ɪ/：第二个音又轻又短（five）。', 'Glide from open /a/ to /ɪ/; the second element is short and weak.'],
  ['ɔɪ', '从圆唇 /ɔ/ 滑到 /ɪ/：起点要圆，别从「呃」开始（boy）。', 'Glide from rounded /ɔ/ to /ɪ/; start rounded.'],
  ['əʊ', '从 /ə/ 滑到 /ʊ/：嘴唇由松到圆；美式 /oʊ/ 起点更靠后。', 'Glide from /ə/ to /ʊ/, lips closing into a round shape; US /oʊ/ starts further back.'],
  ['aʊ', '从张大的 /a/ 滑到 /ʊ/：口型从开到圆（house）。', 'Glide from open /a/ to /ʊ/, mouth going from wide to round.'],
  ['ɪə', '从 /ɪ/ 滑到 /ə/：第二个音很轻；美式读 /ɪr/ 带卷舌。', 'Glide from /ɪ/ down to /ə/; US adds an r-colour.'],
  ['eə', '从 /e/ 滑到 /ə/：开口逐渐变小；美式读 /ɛr/ 卷舌。', 'Glide from /e/ to /ə/; US uses /ɛr/.'],
  ['ʊə', '从 /ʊ/ 滑到 /ə/：嘴唇由圆到松；美式读 /ʊr/ 卷舌。', 'Glide from /ʊ/ to /ə/, lips relaxing; US uses /ʊr/.'],
  ['p', '双唇紧闭再突然放开，送气要强；词尾不要额外加「普」的元音。', 'Close both lips, then release with a strong puff; no extra vowel at the end.'],
  ['b', '位置同 /p/，但不送气、声带振动。', 'Same lip closure as /p/, but unaspirated with vocal-cord vibration.'],
  ['t', '舌尖抵上齿龈后弹开，送气；美式词中常淡化成弹音（water）。', 'Tongue tip on the ridge behind the teeth, then release with a puff.'],
  ['d', '位置同 /t/，但不送气、声带振动（bed）。', 'Same place as /t/, unaspirated and voiced.'],
  ['k', '舌后部抵住软腭再放开，送气；/sk/ 后不送气（sky）。', 'Back of the tongue against the soft palate, then release with a puff.'],
  ['ɡ', '位置同 /k/，不送气、声带振动；注意 /ɡz/ 里的 x（exam）。', 'Same place as /k/, unaspirated and voiced.'],
  ['f', '上齿轻触下唇，气流从缝隙擦出；别读成 /h/。', 'Top teeth lightly on the lower lip, air hissing through the gap.'],
  ['v', '位置同 /f/，但声带振动；别读成 /w/（very 不是 wery）。', 'Same as /f/ with voicing; not a /w/.'],
  ['θ', '舌尖轻放在上下齿之间送气；别读成 /s/、/t/ 或 /f/。', 'Tongue tip lightly between the teeth, air escaping; never /s/ or /t/.'],
  ['ð', '位置同 /θ/，但声带振动；别读成 /z/ 或 /d/（this）。', 'Same as /θ/ with voicing; never /z/ or /d/.'],
  ['s', '舌尖靠近齿龈留窄缝，气流细细挤出，声带不动。', 'Tongue tip near the ridge with a narrow groove, voiceless hiss.'],
  ['z', '位置同 /s/，声带振动；复数 -s 很多读 /z/（dogs）。', 'Same as /s/ but voiced; many plural -s endings are /z/.'],
  ['ʃ', '舌前部靠近硬腭、嘴唇略圆，气流摩擦而出（ship）。', 'Front of the tongue near the hard palate with slightly rounded lips.'],
  ['ʒ', '位置同 /ʃ/，但声带振动（measure）。', 'Same as /ʃ/ but voiced.'],
  ['h', '纯气流从喉部呼出，声带不动，别摩擦太重。', 'A light breath of air from the throat; do not over-constrict.'],
  ['tʃ', '/t/ 堵住后立刻转 /ʃ/，先堵后擦（chair）。', 'Block with /t/, then release straight into /ʃ/.'],
  ['dʒ', '/d/ 堵住后转 /ʒ/，声带振动（jump）。', 'Block with /d/, then release into /ʒ/ with voicing.'],
  ['tr', '/t/ 紧跟 /r/，两个音几乎同时，嘴唇略圆（tree）。', 'Blend /t/ straight into /r/ with slightly rounded lips.'],
  ['dr', '/d/ 紧跟 /r/（draw）。', 'Blend /d/ straight into /r/.'],
  ['ts', '/t/ 紧跟 /s/，像汉语「次」的尾音（cats）。', 'Blend /t/ into /s/.'],
  ['dz', '/d/ 紧跟 /z/，声带振动（beds）。', 'Blend /d/ into /z/ with voicing.'],
  ['m', '双唇闭合、气流从鼻出，可以持续哼鸣。', 'Lips closed, air through the nose; it can be hummed.'],
  ['n', '舌尖抵上齿龈、气流从鼻出（no）。', 'Tongue tip on the ridge, air through the nose.'],
  ['ŋ', '舌后部抵软腭、气流从鼻出，后面的 g 不发音（sing）。', 'Back of the tongue on the soft palate, air through the nose; no /ɡ/ after it.'],
  ['l', '舌尖抵上齿龈，气流从舌两侧出；词尾的 l 舌后部要抬起（milk）。', 'Tongue tip on the ridge, air over the sides; the dark l at the end lifts the back of the tongue.'],
  ['r', '舌尖卷起但不碰上腭；英式只在元音前发音，美式都要卷（car）。', 'Tip curled back without touching the palate; silent after a vowel in British.'],
  ['j', '舌前部抬近硬腭，快速滑向后面的元音（yes）。', 'Front of the tongue close to the hard palate, gliding into the vowel.'],
  ['w', '双唇收紧前突，快速滑向后面的元音（we）。', 'Lips rounded and pushed forward, gliding into the vowel.']
];

export function phonemeTip(symbol: string, zh: boolean): string {
  for (const row of PHONEME_TIPS) {
    if (row[0] === symbol) {
      return zh ? row[1] : row[2];
    }
  }
  return '';
}

export function displayPhoneme(symbol: string): string {
  // 统一展示 KK 美式写法：əʊ→oʊ、ɪə→ɪr、eə→ɛr、ɜː→ɝ、ɒ→ɑ 等
  return `/${symbolUsOf(symbol)}/`;
}

// 英式（DJ）写法：只登记与美式写法真的不同的音。
// ɑ 在英式里分两个音（car 的 ɑː 与 hot 的 ɒ），美式都用 ɑ，因此两个都标出来。
// ɚ 是美式卷舌，英式记作 ə。
const UK_SYMBOLS: Map<string, string> = new Map<string, string>([
  ['iː', '/iː/'], ['ɔː', '/ɔː/'], ['uː', '/uː/'], ['ɑː', '/ɑː/ /ɒ/'],
  ['ɜː', '/ɜː/'], ['e', '/e/'], ['əʊ', '/əʊ/'],
  ['ɪə', '/ɪə/'], ['eə', '/eə/'], ['ʊə', '/ʊə/'], ['ɚ', '/ə/']
]);

// 英式写法，展示串；没有差异的音返回空串
export function phonemeUkText(symbol: string): string {
  const item = UK_SYMBOLS.get(symbol);
  return item === undefined ? '' : item;
}

// 把词典里的任意音标写法归一成内部音标，再按美式写法输出。
// 界面直接打印原始 ipa 会出现 /kloz/、/o/ 这类与音标表不一致的写法
export function displayIpa(ipa: string): string {
  return segmentsText(ipa);
}

// 分词结果拼回字符串，顺手消掉卷舌音叠出来的重复 r：
// aeroplane 的 eə+r、assurance 的 ʊə+r、deterrent 的 ɜː+r
function segmentsText(ipa: string): string {
  let text = '';
  for (const segment of ipaSegments(ipa)) {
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

// 音标卡的例词判定：英式字段确认音素身份，展示串里再确认符号，两条都要满足。
// 只查英式字段会出现标题 /ʊr/ 而例词 usually /ˈjuːʒʊəlɪ/ 的情况；
// 只查美式会出现 actual /ˈæktʃuəl/ 被当成卷舌音。
// ʊə 例外：英式把 sure /ˈʃɔː(r)/、poor /ˈpɔː(r)/ 记成 ɔː，身份校验交给美式那一侧。
export function exampleFitsSymbol(ipaUk: string, ipaUs: string, symbol: string): boolean {
  const target = matchSymbolOf(symbol);
  // ʊə 与 ɚ 在英式里没有对应写法（sure /ʃɔː/、better /ˈbetə/），身份校验交给美式那一侧
  const byUsOnly = target === 'ʊə' || target === 'ɚ';
  if (!byUsOnly && !ipaPhonemes(ipaUk).includes(target)) {
    return false;
  }
  return usDisplayHasSymbol(ipaUk, ipaUs, symbol);
}

// 对应的美式符号；没有差异时返回英式本身
export function symbolUsOf(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  if (info && info.symbolUs !== undefined && info.symbolUs.length > 0) {
    return info.symbolUs;
  }
  return symbol;
}

// 双字符音标（oʊ / ɪr / ɛr / ʊr / eɪ …）在大字展示时缩一档，避免溢出
export function phonemeFontSize(symbol: string, base: number): number {
  return symbolUsOf(symbol).length > 1 ? Math.floor(base * 0.62) : base;
}

// TTS 无法朗读音标字符，用该音标的代表例词来代替发音
export function phonemeSampleWord(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  if (!info || info.fallback.length === 0) {
    return '';
  }
  return info.fallback[0];
}

interface PhonemeAudioItem {
  symbol: string;
  file: string;
}

// 音标录音来自 pronounceonline.com/usa-pronounce 的美式音标表，
// 文件以站点表的序号命名（phoneme-01 … phoneme-46），由
// scripts/fetch-phoneme-audio.py 下载。站点没有 tr / dr / ts / dz，
// 这四个音保留在音标表里但没有录音（canPlayPhoneme 返回 false，Listen 置灰）。
const PHONEME_AUDIO: PhonemeAudioItem[] = [
  { symbol: 'iː', file: 'phoneme-01' }, { symbol: 'ɪ', file: 'phoneme-02' },
  { symbol: 'ə', file: 'phoneme-03' }, { symbol: 'e', file: 'phoneme-04' },
  { symbol: 'æ', file: 'phoneme-05' }, { symbol: 'ɑː', file: 'phoneme-06' },
  { symbol: 'ɔː', file: 'phoneme-07' }, { symbol: 'uː', file: 'phoneme-08' },
  { symbol: 'ʊ', file: 'phoneme-09' }, { symbol: 'ʌ', file: 'phoneme-10' },
  { symbol: 'ɜː', file: 'phoneme-11' }, { symbol: 'ɚ', file: 'phoneme-12' },
  { symbol: 'eɪ', file: 'phoneme-13' }, { symbol: 'əʊ', file: 'phoneme-14' },
  { symbol: 'aɪ', file: 'phoneme-15' }, { symbol: 'aʊ', file: 'phoneme-16' },
  { symbol: 'ɔɪ', file: 'phoneme-17' }, { symbol: 'ɪə', file: 'phoneme-18' },
  { symbol: 'ʊə', file: 'phoneme-19' }, { symbol: 'eə', file: 'phoneme-20' },
  { symbol: 'p', file: 'phoneme-23' }, { symbol: 't', file: 'phoneme-24' },
  { symbol: 'k', file: 'phoneme-25' }, { symbol: 'f', file: 'phoneme-26' },
  { symbol: 's', file: 'phoneme-27' }, { symbol: 'θ', file: 'phoneme-28' },
  { symbol: 'ʃ', file: 'phoneme-29' }, { symbol: 'h', file: 'phoneme-30' },
  { symbol: 'tʃ', file: 'phoneme-31' }, { symbol: 'b', file: 'phoneme-32' },
  { symbol: 'd', file: 'phoneme-33' }, { symbol: 'ɡ', file: 'phoneme-34' },
  { symbol: 'v', file: 'phoneme-35' }, { symbol: 'z', file: 'phoneme-36' },
  { symbol: 'ð', file: 'phoneme-37' }, { symbol: 'ʒ', file: 'phoneme-38' },
  { symbol: 'r', file: 'phoneme-39' }, { symbol: 'dʒ', file: 'phoneme-40' },
  { symbol: 'm', file: 'phoneme-41' }, { symbol: 'n', file: 'phoneme-42' },
  { symbol: 'ŋ', file: 'phoneme-43' }, { symbol: 'w', file: 'phoneme-44' },
  { symbol: 'j', file: 'phoneme-45' }, { symbol: 'l', file: 'phoneme-46' }
];

// 站点音标表没有 tr / dr / ts / dz 的单音示范（它的 api/audio 要登录令牌），
// 这四段从 wxaiway 的音标表补，静态文件无需鉴权
const PHONEME_CLIP_EXTRA: Map<string, string> = new Map<string, string>([
  ['tr', 'audio/phoneme-tr.mp3'],
  ['dr', 'audio/phoneme-dr.mp3'],
  ['ts', 'audio/phoneme-ts.mp3'],
  ['dz', 'audio/phoneme-dz.mp3']
]);

export function phonemeAudioFile(symbol: string): string {
  const extra = PHONEME_CLIP_EXTRA.get(symbol);
  if (extra !== undefined) {
    return extra;
  }
  const item = PHONEME_AUDIO.find((p: PhonemeAudioItem) => p.symbol === symbol);
  return item ? `audio/${item.file}.mp3` : '';
}

// 没有录音的音标不可播放，界面上的 Listen 应保持灰色
export function canPlayPhoneme(symbol: string): boolean {
  return phonemeAudioFile(symbol).length > 0;
}

let darkTheme = false;

export function setPhonemeTheme(dark: boolean): void {
  darkTheme = dark;
}

export function phonemeGroupBg(group: string): string {
  if (darkTheme) {
    if (group === 'Front Vowels') {
      return '#3A2418';
    }
    if (group === 'Back Vowels') {
      return '#1C2A4A';
    }
    if (group === 'R-colored Vowels') {
      return '#332414';
    }
    if (group === 'Diphthongs') {
      return '#382F14';
    }
    if (group === 'Plosives') {
      return '#3A1A16';
    }
    if (group === 'Fricatives') {
      return '#122F33';
    }
    if (group === 'Affricates') {
      return '#2B1A3A';
    }
    if (group === 'Nasals') {
      return '#16302A';
    }
    return '#1A2340';
  }
  if (group === 'Front Vowels') {
    return '#FFF0E8';
  }
  if (group === 'Back Vowels') {
    return '#E9F1FF';
  }
  if (group === 'R-colored Vowels') {
    return '#F7EEDF';
  }
  if (group === 'Diphthongs') {
    return '#FFF6DE';
  }
  if (group === 'Plosives') {
    return '#FFECEA';
  }
  if (group === 'Fricatives') {
    return '#E4F6F8';
  }
  if (group === 'Affricates') {
    return '#F3EAFB';
  }
  if (group === 'Nasals') {
    return '#E7F7EF';
  }
  return '#E9EEFB';
}

export function phonemeGroupColor(group: string): string {
  if (darkTheme) {
    if (group === 'Front Vowels') {
      return '#F2A97A';
    }
    if (group === 'Back Vowels') {
      return '#9DBBFF';
    }
    if (group === 'R-colored Vowels') {
      return '#D8B07A';
    }
    if (group === 'Diphthongs') {
      return '#E5C97A';
    }
    if (group === 'Plosives') {
      return '#FF9B8A';
    }
    if (group === 'Fricatives') {
      return '#6FD8E6';
    }
    if (group === 'Affricates') {
      return '#C9A6F0';
    }
    if (group === 'Nasals') {
      return '#7FE0B4';
    }
    return '#A8BCE8';
  }
  if (group === 'Front Vowels') {
    return '#C4501E';
  }
  if (group === 'Back Vowels') {
    return '#2F5FD0';
  }
  if (group === 'R-colored Vowels') {
    return '#8A5A1B';
  }
  if (group === 'Diphthongs') {
    return '#A97400';
  }
  if (group === 'Plosives') {
    return '#C0392B';
  }
  if (group === 'Fricatives') {
    return '#0F7B8A';
  }
  if (group === 'Affricates') {
    return '#7A3FB0';
  }
  if (group === 'Nasals') {
    return '#1B8A5E';
  }
  return '#3B5BA5';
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
    for (const symbol of SORTED_SYMBOLS) {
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

// 词典里混用了美式和简写音标，统一成应用的音标写法，避免双字符音标被拆开
function normalizeNotation(ipa: string): string {
  return unwrapOptionalSounds(ipa)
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
    // KK 只有一个 /ɑ/，英式的 ɒ 全部归到 ɑː
    .replace(/ɒ/g, 'ɑː')
    .replace(/iə/g, 'ɪə')
    // uə 是 u + ə（actual /ˈæktʃuəl/、annual /ˈænjuəl/），卷舌双元音在本词典一律写作 ʊə，
    // 合并会凭空造出 ʊr：actual 就会显示成 /ˈæktʃʊrl/
    // 词典里大量 -ing / -ed / -ly 与词尾 happy 元音把 /ɪ/ 写成裸 i；
    // 不归一会在分词时被当成未知字符丢掉，导致该词匹配不到任何音标。
    // 守卫要同时排除 : 与 ː：normalizeNotation 跑在冒号转长音符之前。
    .replace(/i(?![:ː])/g, 'ɪ')
    // 其他元音 / 卷舌写法
    .replace(/əː/g, 'ɜː')
    .replace(/aː/g, 'ɑː')
    // 美式字段常用裸 ɑ 表示 ɑː（grandpa /ˈgændpɑ/）
    .replace(/ɑ(?!ː)/g, 'ɑː')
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
function hasOverlongTranscription(ipa: string, word: string): boolean {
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
  return ipaPhonemes(ipa).length >= word.length * 2.2;
}

export function ipaNeedsNotationReview(ipa: string, word: string = ''): boolean {
  if (ipa.trim().length === 0) {
    return false;
  }
  if (hasConcatenatedReadings(ipa, word)) {
    return true;
  }
  if (hasOverlongTranscription(ipa, word)) {
    return true;
  }
  if (/ɔ(?!ː|ɪ)/.test(ipa)) {
    return true;
  }
  return /oʊ|ɝ|ɚ/.test(ipa);
}

function normalizeIpa(ipa: string): string {
  // 保留 ˈ ˌ 和空格：它们是音节 / 词与词之间的边界，不能让双字符音标跨过去匹配。
  // 例如 outside /ˌaʊtˈsaɪd/ 去掉重音后会变成 aʊtsaɪd，t + s 会被误判成 /ts/。
  return normalizeNotation(ipa)
    .replace(/\//g, '')
    .replace(/:/g, 'ː')
    .replace(/g/g, 'ɡ');
}

// ipaPhonemes 的结果缓存：同一个音标串会被反复解析（分词、音标题构建、卡片展示），
// 每次都要跑 ~35 条正则；按原始串缓存，超过上限整体清空。
const IPA_CACHE_LIMIT: number = 4000;
const ipaTokenCache: Map<string, string[]> = new Map<string, string[]>();

export function ipaPhonemes(ipa: string): string[] {
  const cached = ipaTokenCache.get(ipa);
  if (cached !== undefined) {
    return cached.slice();
  }
  const text = normalizeIpa(ipa);
  const result: string[] = [];
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of SORTED_SYMBOLS) {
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
  ipaTokenCache.set(ipa, result);
  return result.slice();
}

export function containsPhoneme(ipa: string, symbol: string): boolean {
  return ipaPhonemes(ipa).includes(symbol);
}

// 词典美式字段偶尔把单词拼写直接当音标（grandpa 写作 /grandpa/）。
// 归一后仍有未识别字符，说明这一栏不能用，调用方应回退到另一个音标字段
export function ipaHasUnrecognized(ipa: string): boolean {
  const text = normalizeIpa(ipa);
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of SORTED_SYMBOLS) {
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

export function ipaSegments(ipa: string): IpaSegment[] {
  // 先统一音标写法，保证界面显示的也是应用使用的音标符号
  const text = normalizeNotation(ipa);
  const segments: IpaSegment[] = [];
  let i = 0;
  while (i < text.length) {
    let matched = '';
    for (const symbol of SORTED_SYMBOLS) {
      const chunk = text.substring(i, i + symbol.length);
      if (chunk.length === symbol.length && fluentChunk(chunk) === symbol) {
        matched = symbol;
        break;
      }
    }
    if (matched.length > 0) {
      // 界面统一美式写法：əʊ→oʊ、ɒ→ɑ、ɜː→ɝ，字形也归一（g→ɡ）
      segments.push({ text: symbolUsOf(matched), symbol: matched });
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

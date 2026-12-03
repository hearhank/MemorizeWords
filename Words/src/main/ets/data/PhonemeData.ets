export interface PhonemeInfo {
  symbol: string;
  // 美式符号；与英式相同时留空。音标卡统一按「英·美」显示
  symbolUs?: string;
  group: string;
  // 具体发音类型：短元音、爆破音、摩擦音等
  type: string;
  typeCn: string;
  // 常见字母拼写形式
  spellings: string[];
  description: string;
  fallback: string[];
}

export const PHONEME_GROUPS: string[] = ['Short Vowels', 'Long Vowels', 'Diphthongs', 'Consonants'];

export const PHONEMES: PhonemeInfo[] = [
  { symbol: 'ɪ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['i', 'y', 'e', 'u', 'o', 'ui'], description: 'short i, as in fish', fallback: ['fish', 'milk', 'big'] },
  { symbol: 'e', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['e', 'ea', 'a', 'ai'], description: 'short e, as in pen', fallback: ['pen', 'red', 'desk'] },
  { symbol: 'æ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['a'], description: 'short a, as in cat', fallback: ['cat', 'bag', 'hand'] },
  { symbol: 'ʌ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['u', 'o', 'ou', 'oo'], description: 'short u, as in sun', fallback: ['sun', 'bus', 'run'] },
  { symbol: 'ɒ', symbolUs: 'ɑ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['o', 'a', 'ou'], description: 'short o, as in dog', fallback: ['dog', 'hot', 'orange'] },
  { symbol: 'ʊ', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['oo', 'u', 'o', 'ou'], description: 'short oo, as in book', fallback: ['book', 'foot', 'good'] },
  { symbol: 'ə', group: 'Short Vowels', type: 'Short vowel', typeCn: '短元音', spellings: ['a', 'e', 'o', 'u', 'i', 'er', 'or', 'ar'], description: 'schwa, as in teacher', fallback: ['teacher', 'water', 'banana'] },

  { symbol: 'iː', symbolUs: 'i', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['ee', 'ea', 'e', 'ie', 'ei', 'ey', 'y'], description: 'long ee, as in green', fallback: ['green', 'three', 'teacher'] },
  { symbol: 'ɑː', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['ar', 'a', 'al', 'au', 'ear'], description: 'long a, as in car', fallback: ['car', 'arm', 'father'] },
  { symbol: 'ɔː', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['or', 'aw', 'au', 'al', 'ar', 'oor', 'our', 'oar', 'ore', 'ough'], description: 'long aw, as in horse', fallback: ['horse', 'door', 'tall'] },
  { symbol: 'uː', symbolUs: 'u', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['oo', 'u', 'ue', 'ui', 'ew', 'ou', 'o', 'eu'], description: 'long oo, as in moon', fallback: ['moon', 'school', 'room'] },
  { symbol: 'ɜː', symbolUs: 'ɝ', group: 'Long Vowels', type: 'Long vowel', typeCn: '长元音', spellings: ['er', 'ir', 'ur', 'ear', 'or', 'our'], description: 'long er, as in bird', fallback: ['bird', 'girl', 'nurse'] },

  { symbol: 'eɪ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['a', 'ai', 'ay', 'ei', 'ey', 'eigh', 'ea'], description: 'as in cake', fallback: ['cake', 'train', 'play'] },
  { symbol: 'aɪ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['i', 'y', 'igh', 'ie', 'uy', 'i-e'], description: 'as in bike', fallback: ['five', 'bike', 'tiger'] },
  { symbol: 'ɔɪ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['oi', 'oy'], description: 'as in boy', fallback: ['boy', 'toy', 'coin'] },
  { symbol: 'əʊ', symbolUs: 'oʊ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['o', 'oa', 'ow', 'oe', 'ou', 'ough'], description: 'as in nose', fallback: ['nose', 'home', 'snow'] },
  { symbol: 'aʊ', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['ou', 'ow'], description: 'as in house', fallback: ['house', 'mouth', 'flower'] },
  { symbol: 'ɪə', symbolUs: 'ɪr', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['eer', 'ere', 'ear', 'ier', 'eir'], description: 'as in ear', fallback: ['ear', 'near', 'idea'] },
  { symbol: 'eə', symbolUs: 'er', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['air', 'are', 'ear', 'eir'], description: 'as in chair', fallback: ['chair', 'pear', 'bear'] },
  { symbol: 'ʊə', symbolUs: 'ʊr', group: 'Diphthongs', type: 'Diphthong', typeCn: '双元音', spellings: ['oor', 'our', 'ure'], description: 'as in tour', fallback: ['tour', 'sure', 'poor'] },

  { symbol: 'p', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['p', 'pp'], description: 'as in pen', fallback: ['pen', 'apple', 'panda'] },
  { symbol: 'b', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['b', 'bb'], description: 'as in book', fallback: ['book', 'bag', 'big'] },
  { symbol: 't', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['t', 'tt', 'ed', 'th'], description: 'as in tiger', fallback: ['tiger', 'cat', 'ten'] },
  { symbol: 'd', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['d', 'dd', 'ed'], description: 'as in dog', fallback: ['dog', 'desk', 'door'] },
  { symbol: 'k', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['k', 'c', 'ck', 'ch', 'q', 'que', 'x', 'cc'], description: 'as in cat', fallback: ['cat', 'cake', 'school'] },
  { symbol: 'ɡ', group: 'Consonants', type: 'Plosive', typeCn: '爆破音', spellings: ['g', 'gg', 'gu', 'gh', 'x'], description: 'as in good', fallback: ['good', 'green', 'dog'] },
  { symbol: 'f', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['f', 'ff', 'ph', 'gh', 'lf'], description: 'as in fish', fallback: ['fish', 'five', 'foot'] },
  { symbol: 'v', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['v', 've'], description: 'as in five', fallback: ['five', 'river', 'love'] },
  { symbol: 'θ', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['th'], description: 'as in three', fallback: ['three', 'mouth', 'thank you'] },
  { symbol: 'ð', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['th', 'the'], description: 'as in father', fallback: ['father', 'mother', 'brother'] },
  { symbol: 's', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['s', 'ss', 'c', 'sc', 'ps', 'ce'], description: 'as in sun', fallback: ['sun', 'school', 'bus'] },
  { symbol: 'z', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['z', 's', 'zz', 'se', 'x'], description: 'as in zoo', fallback: ['nose', 'zoo', 'zero'] },
  { symbol: 'ʃ', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['sh', 'ti', 'ci', 'ch', 's', 'ssi', 'ss'], description: 'as in ship', fallback: ['fish', 'ship', 'she'] },
  { symbol: 'ʒ', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['si', 's', 'ge', 'gi'], description: 'as in measure', fallback: ['measure', 'television', 'usually'] },
  { symbol: 'h', group: 'Consonants', type: 'Fricative', typeCn: '摩擦音', spellings: ['h', 'wh'], description: 'as in hand', fallback: ['hand', 'happy', 'horse'] },
  { symbol: 'tʃ', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['ch', 'tch', 't'], description: 'as in chair', fallback: ['chair', 'teacher', 'lunch'] },
  { symbol: 'dʒ', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['j', 'g', 'ge', 'dge'], description: 'as in juice', fallback: ['juice', 'jump', 'orange'] },
  { symbol: 'tr', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['tr'], description: 'as in tree', fallback: ['tree', 'train', 'try'] },
  { symbol: 'dr', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['dr'], description: 'as in draw', fallback: ['draw', 'drink', 'dress'] },
  { symbol: 'ts', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['ts', 'tes'], description: 'as in cats', fallback: ['cats', 'hats', 'sits'] },
  { symbol: 'dz', group: 'Consonants', type: 'Affricate', typeCn: '破擦音', spellings: ['ds'], description: 'as in beds', fallback: ['beds', 'hands', 'birds'] },
  { symbol: 'm', group: 'Consonants', type: 'Nasal', typeCn: '鼻音', spellings: ['m', 'mm', 'mb'], description: 'as in monkey', fallback: ['monkey', 'milk', 'mouth'] },
  { symbol: 'n', group: 'Consonants', type: 'Nasal', typeCn: '鼻音', spellings: ['n', 'nn', 'kn', 'gn', 'pn'], description: 'as in nose', fallback: ['nose', 'night', 'sun'] },
  { symbol: 'ŋ', group: 'Consonants', type: 'Nasal', typeCn: '鼻音', spellings: ['ng', 'n', 'nk'], description: 'as in sing', fallback: ['sing', 'morning', 'evening'] },
  { symbol: 'l', group: 'Consonants', type: 'Lateral', typeCn: '舌侧音', spellings: ['l', 'll', 'le'], description: 'as in lion', fallback: ['lion', 'milk', 'school'] },
  { symbol: 'r', group: 'Consonants', type: 'Approximant', typeCn: '近音', spellings: ['r', 'rr', 'wr', 'rh'], description: 'as in red', fallback: ['red', 'run', 'rain'] },
  { symbol: 'j', group: 'Consonants', type: 'Semi-vowel', typeCn: '半元音', spellings: ['y', 'i', 'u'], description: 'as in yellow', fallback: ['yellow', 'yes', 'you'] },
  { symbol: 'w', group: 'Consonants', type: 'Semi-vowel', typeCn: '半元音', spellings: ['w', 'wh', 'u'], description: 'as in water', fallback: ['water', 'wind', 'window'] }
];

const SORTED_SYMBOLS: string[] = PHONEMES.map((p: PhonemeInfo) => p.symbol).sort((a: string, b: string) => b.length - a.length);

// 发音技巧：口型与舌位 + 中国学习者最常见的错读。与 PHONEMES 一一对应
const PHONEME_TIPS: string[][] = [
  ['ɪ', '短促「衣」：嘴角微展，舌前部略抬但不紧张，别拉成 /iː/（sit 不是 seat）。', 'Short relaxed "i": the front of the tongue mid-high, no tension, never stretched into /iː/.'],
  ['e', '短促「哎」：上下齿间约一根手指，舌前部半抬，别滑成双元音。', 'Short "e": jaw half open, tongue front mid-high, keep it a pure vowel.'],
  ['æ', '张大嘴的「啊」：下巴放低、嘴角向两边拉，比 /e/ 更开（cat 不是 ket）。', 'Wide "a": drop the jaw and spread the lips; much more open than /e/.'],
  ['ʌ', '短促「阿」：嘴唇放松、舌位居中，既不圆唇也不拉长。', 'Short central "u": relaxed lips, tongue in the middle, unrounded and brief.'],
  ['ɒ', '圆唇短「奥」：嘴唇收圆但放松，舌后部压低，美式读短音 /ɑ/（长音 /ɑː/ 是 father 的元音）。', 'Short rounded "o": loosely rounded lips, tongue low and back; US uses the short /ɑ/, the long /ɑː/ belongs to father.'],
  ['ʊ', '短促「乌」：圆唇但不前突，舌后部抬起，比 /uː/ 低而松（book 不是 boo）。', 'Short "oo": loosely rounded lips, tongue back and high but slacker than /uː/.'],
  ['ə', '弱读的「呃」：唇舌完全放松、又轻又短，只在非重读音节出现。', 'The schwa: completely relaxed lips and tongue, light and short, only in unstressed syllables.'],
  ['iː', '长「衣」：嘴角向两边拉开，舌前部抬高，音要长而稳（seat）。', 'Long "ee": lips spread, front of the tongue high, hold it long and steady.'],
  ['ɑː', '长「啊」：张大嘴、舌后部压低、不圆唇；英式 car 不卷舌。', 'Long "ah": jaw wide, tongue low and back, unrounded; keep the r silent in British.'],
  ['ɔː', '长「奥」：嘴唇收圆前突，舌后部抬起；美式常变 /ɔː/或/ɑː/ 并带 r。', 'Long rounded "aw": lips rounded and pushed forward, tongue back.'],
  ['uː', '长「乌」：嘴唇用力收圆前突，舌后部高抬（moon）。', 'Long "oo": lips firmly rounded and forward, back of the tongue high.'],
  ['ɜː', '长「呃」：唇形中性、舌位居中，音要长；英式不卷舌，美式要卷。', 'Long central vowel: neutral lips, mid tongue, held long; rhotic in US.'],
  ['eɪ', '从 /e/ 滑到 /ɪ/：前重后轻，别读成单音「哎」（cake）。', 'Glide from /e/ to /ɪ/: strong first half, light second half.'],
  ['aɪ', '从张大的 /a/ 滑到 /ɪ/：第二个音又轻又短（five）。', 'Glide from open /a/ to /ɪ/; the second element is short and weak.'],
  ['ɔɪ', '从圆唇 /ɔ/ 滑到 /ɪ/：起点要圆，别从「呃」开始（boy）。', 'Glide from rounded /ɔ/ to /ɪ/; start rounded.'],
  ['əʊ', '从 /ə/ 滑到 /ʊ/：嘴唇由松到圆；美式 /oʊ/ 起点更靠后。', 'Glide from /ə/ to /ʊ/, lips closing into a round shape; US /oʊ/ starts further back.'],
  ['aʊ', '从张大的 /a/ 滑到 /ʊ/：口型从开到圆（house）。', 'Glide from open /a/ to /ʊ/, mouth going from wide to round.'],
  ['ɪə', '从 /ɪ/ 滑到 /ə/：第二个音很轻；美式读 /ɪr/ 带卷舌。', 'Glide from /ɪ/ down to /ə/; US adds an r-colour.'],
  ['eə', '从 /e/ 滑到 /ə/：开口逐渐变小；美式读 /er/ 卷舌。', 'Glide from /e/ to /ə/; US uses /er/.'],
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
  // 统一美式写法：əʊ→oʊ、ɒ→ɑ、ɜː→ɝ 等，不再并列显示
  return `/${symbolUsOf(symbol)}/`;
}

// 把词典里的任意音标写法归一成 48 音标，再按美式写法输出。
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
  }
  return text.replace(/,(?!\s)/g, 'ˌ');
}

// 例词的音标展示：用归一后的美式串，与音标卡标题的符号体系一致
export function displayUsIpa(ipaUs: string, ipaUk: string): string {
  return segmentsText(canonicalUsIpa(ipaUs, ipaUk));
}

// 美式展示串里真的看得到这个符号吗。卷舌双元音额外要求美式字段里真有那个 r：
// 英式的 uə（actual /ˈæktʃuəl/）不是卷舌音，只有 ʊə / ɪə / eə 才是；
// aʊr 是 /aʊ/ + r（flour /ˈflaʊr/），同样不算。
export function usDisplayHasSymbol(ipaUk: string, ipaUs: string, symbol: string): boolean {
  const us = symbolUsOf(symbol);
  const rawUs = ipaUs.trim();
  const needsR = symbol === 'ʊə' || symbol === 'ɪə' || symbol === 'eə';
  if (needsR && rawUs.length > 0 && !rawUs.replace(/aʊr/g, '').includes(us)) {
    return false;
  }
  return displayUsIpa(ipaUs, ipaUk).includes(us);
}

// 音标卡的例词判定：英式字段确认音素身份，展示串里再确认符号，两条都要满足。
// 只查英式字段会出现标题 /ʊr/ 而例词 usually /ˈjuːʒʊəlɪ/ 的情况；
// 只查美式会出现 actual /ˈæktʃuəl/ 被当成卷舌音。
// ʊə 例外：英式把 sure /ˈʃɔː(r)/、poor /ˈpɔː(r)/ 记成 ɔː，身份校验交给美式那一侧。
export function exampleFitsSymbol(ipaUk: string, ipaUs: string, symbol: string): boolean {
  if (symbol !== 'ʊə' && !ipaPhonemes(ipaUk).includes(symbol)) {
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

// 双音标文本比单音标长很多，大字展示时按长度缩一档，避免溢出
// 只用于英·美不同的那几个符号
export function phonemeFontSize(symbol: string, base: number): number {
  return symbolUsOf(symbol) !== symbol ? Math.floor(base * 0.62) : base;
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

// 48 个音标录音来自 symboldb.org，存放在 rawfile/audio 下
const PHONEME_AUDIO: PhonemeAudioItem[] = [
  { symbol: 'iː', file: 'vowel-i-long' }, { symbol: 'ɪ', file: 'vowel-i-short' },
  { symbol: 'e', file: 'vowel-e-short' }, { symbol: 'æ', file: 'vowel-ae-short' },
  { symbol: 'ɑː', file: 'vowel-a-long' }, { symbol: 'ɒ', file: 'vowel-o-short' },
  { symbol: 'ɔː', file: 'vowel-aw-long' }, { symbol: 'ʊ', file: 'vowel-u-short' },
  { symbol: 'uː', file: 'vowel-u-long' }, { symbol: 'ʌ', file: 'vowel-uh-short' },
  { symbol: 'ɜː', file: 'vowel-er-long' }, { symbol: 'ə', file: 'vowel-schwa-short' },
  { symbol: 'eɪ', file: 'diphthong-ei' }, { symbol: 'aɪ', file: 'diphthong-ai' },
  { symbol: 'ɔɪ', file: 'diphthong-oi' }, { symbol: 'əʊ', file: 'diphthong-ou' },
  { symbol: 'aʊ', file: 'diphthong-au' }, { symbol: 'ɪə', file: 'diphthong-ear' },
  { symbol: 'eə', file: 'diphthong-air' }, { symbol: 'ʊə', file: 'diphthong-ure' },
  { symbol: 'p', file: 'consonant-p' }, { symbol: 'b', file: 'consonant-b' },
  { symbol: 't', file: 'consonant-t' }, { symbol: 'd', file: 'consonant-d' },
  { symbol: 'k', file: 'consonant-k' }, { symbol: 'ɡ', file: 'consonant-g' },
  { symbol: 'f', file: 'consonant-f' }, { symbol: 'v', file: 'consonant-v' },
  { symbol: 'θ', file: 'consonant-th-soft' }, { symbol: 'ð', file: 'consonant-th-voice' },
  { symbol: 's', file: 'consonant-s' }, { symbol: 'z', file: 'consonant-z' },
  { symbol: 'ʃ', file: 'consonant-sh' }, { symbol: 'ʒ', file: 'consonant-zh' },
  { symbol: 'h', file: 'consonant-h' }, { symbol: 'tʃ', file: 'consonant-ch' },
  { symbol: 'dʒ', file: 'consonant-j' }, { symbol: 'tr', file: 'consonant-tr' },
  { symbol: 'dr', file: 'consonant-dr' }, { symbol: 'ts', file: 'consonant-ts' },
  { symbol: 'dz', file: 'consonant-dz' }, { symbol: 'm', file: 'consonant-m' },
  { symbol: 'n', file: 'consonant-n' }, { symbol: 'ŋ', file: 'consonant-ng' },
  { symbol: 'l', file: 'consonant-l' }, { symbol: 'r', file: 'consonant-r' },
  { symbol: 'j', file: 'consonant-y' }, { symbol: 'w', file: 'consonant-w' }
];

export function phonemeAudioFile(symbol: string): string {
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
    if (group === 'Short Vowels') {
      return '#3A2418';
    }
    if (group === 'Long Vowels') {
      return '#1C2A4A';
    }
    if (group === 'Diphthongs') {
      return '#382F14';
    }
    return '#16302A';
  }
  if (group === 'Short Vowels') {
    return '#FFF0E8';
  }
  if (group === 'Long Vowels') {
    return '#E9F1FF';
  }
  if (group === 'Diphthongs') {
    return '#FFF6DE';
  }
  return '#E7F7EF';
}

export function phonemeGroupColor(group: string): string {
  if (darkTheme) {
    if (group === 'Short Vowels') {
      return '#F2A97A';
    }
    if (group === 'Long Vowels') {
      return '#9DBBFF';
    }
    if (group === 'Diphthongs') {
      return '#E5C97A';
    }
    return '#7FE0B4';
  }
  if (group === 'Short Vowels') {
    return '#C4501E';
  }
  if (group === 'Long Vowels') {
    return '#2F5FD0';
  }
  if (group === 'Diphthongs') {
    return '#A97400';
  }
  return '#1B8A5E';
}

export function phonemeColorFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeGroupColor(info.group) : '#17203A';
}

export function phonemeBgFor(symbol: string): string {
  const info = PHONEMES.find((p: PhonemeInfo) => p.symbol === symbol);
  return info ? phonemeGroupBg(info.group) : '#EEF1F8';
}

// 按具体发音类型着色（短元音、爆破音、摩擦音等）
export function phonemeTypeBg(type: string): string {
  if (darkTheme) {
    if (type === 'Short vowel') {
      return '#3A2418';
    }
    if (type === 'Long vowel') {
      return '#1C2A4A';
    }
    if (type === 'Diphthong') {
      return '#382F14';
    }
    if (type === 'Plosive') {
      return '#3A1A16';
    }
    if (type === 'Fricative') {
      return '#122F33';
    }
    if (type === 'Affricate') {
      return '#2B1A3A';
    }
    if (type === 'Nasal') {
      return '#16302A';
    }
    if (type === 'Lateral') {
      return '#1A2340';
    }
    if (type === 'Approximant') {
      return '#332414';
    }
    return '#38182A';
  }
  if (type === 'Short vowel') {
    return '#FFF0E8';
  }
  if (type === 'Long vowel') {
    return '#E9F1FF';
  }
  if (type === 'Diphthong') {
    return '#FFF6DE';
  }
  if (type === 'Plosive') {
    return '#FFECEA';
  }
  if (type === 'Fricative') {
    return '#E4F6F8';
  }
  if (type === 'Affricate') {
    return '#F3EAFB';
  }
  if (type === 'Nasal') {
    return '#E7F7EF';
  }
  if (type === 'Lateral') {
    return '#E9EEFB';
  }
  if (type === 'Approximant') {
    return '#F7EEDF';
  }
  return '#FCE9F1';
}

export function phonemeTypeColor(type: string): string {
  if (darkTheme) {
    if (type === 'Short vowel') {
      return '#F2A97A';
    }
    if (type === 'Long vowel') {
      return '#9DBBFF';
    }
    if (type === 'Diphthong') {
      return '#E5C97A';
    }
    if (type === 'Plosive') {
      return '#FF9B8A';
    }
    if (type === 'Fricative') {
      return '#6FD8E6';
    }
    if (type === 'Affricate') {
      return '#C9A6F0';
    }
    if (type === 'Nasal') {
      return '#7FE0B4';
    }
    if (type === 'Lateral') {
      return '#A8BCE8';
    }
    if (type === 'Approximant') {
      return '#D8B07A';
    }
    return '#F2A0C4';
  }
  if (type === 'Short vowel') {
    return '#C4501E';
  }
  if (type === 'Long vowel') {
    return '#2F5FD0';
  }
  if (type === 'Diphthong') {
    return '#A97400';
  }
  if (type === 'Plosive') {
    return '#C0392B';
  }
  if (type === 'Fricative') {
    return '#0F7B8A';
  }
  if (type === 'Affricate') {
    return '#7A3FB0';
  }
  if (type === 'Nasal') {
    return '#1B8A5E';
  }
  if (type === 'Lateral') {
    return '#3B5BA5';
  }
  if (type === 'Approximant') {
    return '#8A5A1B';
  }
  return '#B03A6B';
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

// 词典里混用了美式和简写音标，统一成应用的 48 音标写法，避免双字符音标被拆开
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
    .replace(/ɛː/g, 'eə')
    .replace(/ɔr/g, 'ɔːr')
    .replace(/ɑr/g, 'ɑːr')
    .replace(/ou/g, 'aʊ')
    // 美式词典写法的裸 u 就是 /uː/（computer /kəmˈpjutə/、absolutely /ˈæbsəlutli/）；
    // 必须在 ou→aʊ 之后，否则音标 audio /ˈɔːdiou/ 会被拆成 aʊ + uː
    .replace(/u(?![:ː])/g, 'uː')
    .replace(/o(?![uʊː])/g, 'əʊ')
    .replace(/ɛ/g, 'e')
    // 美式的 ɚ 是带卷舌的 schwa，直接归成 ə 会丢掉那个 r
    .replace(/ɚ/g, 'ər')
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

export function ipaPhonemes(ipa: string): string[] {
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
  return result;
}

export function containsPhoneme(ipa: string, symbol: string): boolean {
  return ipaPhonemes(ipa).includes(symbol);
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

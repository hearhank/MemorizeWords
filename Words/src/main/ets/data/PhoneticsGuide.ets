// 易混音对比与国际音标常见问题：讲解口径参考 julebu.co/learn/phonetics，
// 音标用本应用的内部符号，界面统一走 displayPhoneme（国际写法 + 美式小字）。

export interface PairWord {
  left: string;
  right: string;
}

export interface PairIpa {
  uk: string;
  us: string;
}

// 考纲词库缺收的例词，只在本页补展示用音标；词典能查到时不走这张表
export const PAIR_WORD_IPA: Map<string, PairIpa> = new Map<string, PairIpa>([
  ['men', { uk: '/men/', us: '/men/' }],
  ['hut', { uk: '/hʌt/', us: '/hʌt/' }],
  ['forks', { uk: '/fɔːks/', us: '/fɔːrks/' }],
  ['sin', { uk: '/sin/', us: '/sɪn/' }],
  ['breeze', { uk: '/briːz/', us: '/briːz/' }],
  ['clothe', { uk: '/kləʊð/', us: '/kloʊð/' }],
  ['zen', { uk: '/zen/', us: '/zen/' }],
  ['vet', { uk: '/vet/', us: '/vet/' }],
  ['vine', { uk: '/vain/', us: '/vaɪn/' }]
]);

export interface MinimalPair {
  left: string;
  right: string;
  en: string;
  zh: string;
  words: PairWord[];
}

// 英式 ɒ 在应用里已并入 ɑː，所以 pot/port 这组按 ɑː vs ɔː 展示
export const MINIMAL_PAIRS: MinimalPair[] = [
  {
    left: 'iː', right: 'ɪ',
    en: 'Long and tense versus short and relaxed.',
    zh: '长音把嘴角拉开、肌肉保持紧张；短音嘴型放松、音调低而短。',
    words: [
      { left: 'sheep', right: 'ship' },
      { left: 'seat', right: 'sit' },
      { left: 'leave', right: 'live' }
    ]
  },
  {
    left: 'e', right: 'æ',
    en: 'One finger of jaw opening versus two.',
    zh: '齿间约一指宽；æ 下颌明显拉低、嘴角往两边拽开，可容两指宽。',
    words: [
      { left: 'bed', right: 'bad' },
      { left: 'pen', right: 'pan' },
      { left: 'men', right: 'man' }
    ]
  },
  {
    left: 'ɑː', right: 'ʌ',
    en: 'Deep long ah versus short central uh.',
    zh: 'ɑː 嘴巴张大、舌根后缩并拉足长度；ʌ 口型放松略小、干脆短促。',
    words: [
      { left: 'heart', right: 'hut' },
      { left: 'dark', right: 'duck' },
      { left: 'march', right: 'much' }
    ]
  },
  {
    left: 'ɑː', right: 'ɔː',
    en: 'Open and short versus rounded and long.',
    zh: 'ɑː 开口偏大、音短；ɔː 双唇收小收圆往前突，长度饱满。',
    words: [
      { left: 'pot', right: 'port' },
      { left: 'shot', right: 'short' },
      { left: 'fox', right: 'forks' }
    ]
  },
  {
    left: 'θ', right: 's',
    en: 'Tongue between the teeth versus behind the ridge.',
    zh: 'θ 舌尖轻夹在上下门牙之间送气；s 舌尖收在齿龈后方，不咬舌。',
    words: [
      { left: 'think', right: 'sink' },
      { left: 'thin', right: 'sin' },
      { left: 'mouth', right: 'mouse' }
    ]
  },
  {
    left: 'ð', right: 'z',
    en: 'Voiced th with the tongue out versus a buzz behind the ridge.',
    zh: 'ð 舌尖轻出牙间并振动声带；z 舌尖不伸出门牙外，只在齿龈处发嗡音。',
    words: [
      { left: 'breathe', right: 'breeze' },
      { left: 'clothe', right: 'close' },
      { left: 'then', right: 'zen' }
    ]
  },
  {
    left: 'v', right: 'w',
    en: 'Upper teeth on the lower lip versus rounded lips.',
    zh: 'v 上门牙轻触下唇摩擦；w 只用双唇噘圆向前滑，绝不咬唇。',
    words: [
      { left: 'vet', right: 'wet' },
      { left: 'vine', right: 'wine' },
      { left: 'vest', right: 'west' }
    ]
  },
  {
    left: 'n', right: 'ŋ',
    en: 'Tongue tip up at the ridge versus the back of the tongue up.',
    zh: 'n 收尾时舌尖贴住上齿龈；ŋ 舌尖放平，舌根抬起贴软腭从鼻腔共鸣。',
    words: [
      { left: 'thin', right: 'thing' },
      { left: 'sin', right: 'sing' },
      { left: 'win', right: 'wing' }
    ]
  }
];

export interface GuideFaq {
  questionEn: string;
  questionZh: string;
  answerEn: string;
  answerZh: string;
}

export const PHONETICS_FAQ: GuideFaq[] = [
  {
    questionEn: 'How are the 48 IPA sounds grouped?',
    questionZh: '48 个国际音标是怎么分类的？',
    answerEn: '48 sounds split into 20 vowels and 28 consonants. The vowels are 12 monophthongs (5 long, 7 short) plus 8 diphthongs. The consonants fall into plosives, fricatives, affricates, nasals, the lateral and the two glides, mostly in voiceless/voiced pairs.',
    answerZh: '48 个音标分 20 个元音和 28 个辅音。元音是 12 个单元音（5 长 7 短）加 8 个双元音；辅音按发音方式分爆破音、摩擦音、破擦音、鼻音、舌边音和半元音，大部分清浊成对。'
  },
  {
    questionEn: 'What is the difference between the British (DJ) and American (KK) sets?',
    questionZh: '英式音标（DJ）和词典里的美式音标（KK）有什么区别？',
    answerEn: 'They describe the same sound system, only the symbols and a few vowel or r-coloring details differ. This app shows the American symbols and prints the British spelling in small text underneath when the two differ.',
    answerZh: '两者是同一套语音体系，只是符号写法以及少数卷舌、元音细节不同。本应用显示美式符号，两者写法不同时在下方用小字标出英式写法。'
  },
  {
    questionEn: 'What order should a beginner learn in?',
    questionZh: '零基础按什么顺序练最快记住？',
    answerEn: 'Start with the voiced/voiceless plosive and fricative pairs, then the monophthongs focusing on length and jaw opening, then treat each diphthong as one sound gliding into another, and finish with the sounds Chinese does not have.',
    answerZh: '先练清浊成对的爆破音和摩擦音，再攻单元音、重点区分长短与开口大小，接着把双元音当成“前音滑向后音”的组合，最后单独练汉语里没有的几个音。'
  },
  {
    questionEn: 'Why do I keep mixing up these similar sounds?',
    questionZh: '总是把相近的音读混怎么办？',
    answerEn: 'Similar pairs differ in where the tongue and lips work. Listen to the two sides of a pair back to back, then imitate until the difference is audible before you look at the spelling.',
    answerZh: '这几组难分的根源在唇舌发力部位不同。先把一组的两侧连着听，听出差别后再跟读模仿，不要先看拼写。'
  },
  {
    questionEn: 'What comes after I know all the single sounds?',
    questionZh: '认全单个音标之后下一步练什么？',
    answerEn: 'Single sounds are only the start: in real speech words link, weaken and change pitch. Once the sounds are solid, move on to phrases and whole sentences for listening and shadowing.',
    answerZh: '单个音只是起点，真实语流里还会连读、弱读和变调。单音认准之后，尽快进入词组和整句的听写与跟读。'
  }
];

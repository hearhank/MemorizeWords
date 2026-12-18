// 自然拼读（Dolch 220 高频词）词表：按级别归档，页面与练习都只读这里。
// 词的音标与释义不在这里，统一从系统词库（state.dictionary）查，避免两套数据打架。
export interface PhonicsLevel {
  level: number;
  levelEn: string;
  levelCn: string;
  words: string[];
}

export const PHONICS_LEVELS: PhonicsLevel[] = [
  {
    level: 1,
    levelEn: 'Pre-Primer',
    levelCn: '学前',
    words: ['a', 'and', 'away', 'big', 'blue', 'can', 'come', 'down', 'find', 'for', 'funny', 'go',
      'help', 'here', 'I', 'in', 'is', 'it', 'jump', 'little', 'look', 'make', 'me', 'my', 'not', 'one',
      'play', 'red', 'run', 'said', 'see', 'the', 'three', 'to', 'two', 'up', 'we', 'where', 'yellow', 'you']
  },
  {
    level: 2,
    levelEn: 'Primer',
    levelCn: '初级',
    words: ['all', 'am', 'are', 'at', 'ate', 'be', 'black', 'brown', 'but', 'came', 'did', 'do', 'eat',
      'four', 'get', 'good', 'have', 'he', 'into', 'like', 'must', 'new', 'no', 'now', 'on', 'our', 'out',
      'please', 'pretty', 'ran', 'ride', 'saw', 'say', 'she', 'so', 'soon', 'that', 'there', 'they',
      'this', 'too', 'under', 'want', 'was', 'well', 'went', 'what', 'white', 'who', 'will', 'with', 'yes']
  },
  {
    level: 3,
    levelEn: 'Grade 1',
    levelCn: '一年级',
    words: ['after', 'again', 'an', 'any', 'as', 'ask', 'by', 'could', 'every', 'fly', 'from', 'give',
      'going', 'had', 'has', 'her', 'him', 'his', 'how', 'just', 'know', 'let', 'live', 'may', 'of', 'old',
      'once', 'open', 'over', 'put', 'round', 'some', 'stop', 'take', 'thank', 'them', 'then', 'think',
      'walk', 'were', 'when']
  },
  {
    level: 4,
    levelEn: 'Grade 2',
    levelCn: '二年级',
    words: ['always', 'around', 'because', 'been', 'before', 'best', 'both', 'buy', 'call', 'cold',
      'does', "don't", 'fast', 'first', 'five', 'found', 'gave', 'goes', 'green', 'its', 'made', 'many',
      'off', 'or', 'pull', 'read', 'right', 'sing', 'sit', 'sleep', 'tell', 'their', 'these', 'those',
      'upon', 'us', 'use', 'very', 'wash', 'which', 'why', 'wish', 'work', 'would', 'write', 'your']
  },
  {
    level: 5,
    levelEn: 'Grade 3',
    levelCn: '三年级',
    words: ['about', 'better', 'bring', 'carry', 'clean', 'cut', 'done', 'draw', 'drink', 'eight', 'fall',
      'far', 'full', 'got', 'grow', 'hold', 'hot', 'hurt', 'if', 'keep', 'kind', 'laugh', 'light', 'long',
      'much', 'myself', 'never', 'only', 'own', 'pick', 'seven', 'shall', 'show', 'six', 'small', 'start',
      'ten', 'today', 'together', 'try', 'warm']
  }
];

import { normWord } from '../model/Models';

// 美式音标字段里多出 r 的词条：机器生成时把 ə / ɪə 写成了 r
// （amphibian /æmˈfɪbɪrn/、serious /ˈsɪrɪrs/、your /ʃʊrr/）。
// 这些词的音标暂不可信，一律进「词条规范」列表等人工修订；
// 名单由 dictionary_cleanup/scan-us-r.js 以 cmudict 为基准扫出，
// 每条带上当时的美式写法：音标被改过之后就不再提示。
const SUSPECT_ROWS: string[] = [
  'aluminium|/,æljəˈmɪnɪrm/',
  'amphibian|/æmˈfɪbɪrn/',
  'amphibious|/æmˈfɪbɪrs/',
  'annoyance|/əˈnɔːɪrns/',
  'appropriate|/əˈproprɪrt/',
  'aquarium|/əˈkwerɪrm/',
  'area|/ˈerɪr/',
  'audience|/ˈɔːdɪrns/',
  'Australian|/ɑːˈstrelɪrn/',
  'bacteria|/bækˈtɪrɪr/',
  'burial|/ˈberɪrl/',
  'cafeteria|/,kæfəˈtɪrɪr/',
  'Canadian|/kəˈnedɪrn/',
  'casual|/ˈkæʒʊrl/',
  'Celsius|/ˈselsɪrs/',
  'champion|/ˈtʃæmpɪrn/',
  'championship|/ˈtʃæmpɪrnʃɪp/',
  'civilian|/səˈvɪlɪrn/',
  'companion|/kəmˈpænɪrn/',
  'convenience|/kənˈvinɪrns/',
  'courage|/ˈkɝrɪdʒ/',
  'crayon|/krern/',
  'cruelty|/ˈkrʊrlti/',
  'curious|/ˈkjʊrɪrs/',
  'curiously|/ˈkjʊrɪrsli/',
  'determination|/dɪˌtɝrmɪˈneɪʃn/',
  'encourage|/ɪnˈkɝrɪdʒ/',
  'enjoyable|/ɪnˈdʒɔːɪrbl/',
  'experience|/ɪkˈspɪrɪrns/',
  'geographical|/dʒɪrˈgræfɪkl/',
  'geological|/dʒɪrˈlɑːdʒɪkl/',
  'Germany|/ˈdʒɝrməni/',
  'gradually|/ˈgrædʒʊrli/',
  'gymnasium|/dʒɪmˈnezɪrm/',
  'heavier|/ˈhevɪrðənˈer/',
  'housewarming|/ˈhaʊs,wɔːrmɪŋ/',
  'hurry|/ˈhɝrɪ/',
  'idiom|/ˈɪdɪrm/',
  'idiomatic|/,ɪdɪrˈmætɪk/',
  'India|/ˈɪndɪr/',
  'Indian|/ˈɪndɪrn/',
  'individual|/ˌɪndəˈvɪdʒʊrl/',
  'industrial|/ɪnˈdʌstrɪrl/',
  'ingredient|/ɪnˈɡridɪrnt/',
  'invaluable|/ɪnˈvæljʊrbl/',
  'librarian|/laɪˈbrerɪrn/',
  'loyal|/ˈlɔːɪrl/',
  'Maria|/ˈmerrɪr/',
  'material|/məˈtɪrɪrl/',
  'medium|/ˈmidɪrm/',
  'memorial|/məˈmɔːrɪrl/',
  'museum|/mjuˈzɪrm/',
  'nucleus|/ˈnuklɪrs/',
  'obvious|/ˈɑːbvɪrs/',
  'Oceania|/,oʃɪˈænɪr/',
  'pedestrian|/pəˈdestrɪrn/',
  'period|/ˈpɪrɪrd/',
  'pianist|/ˈpɪrnɪst/',
  'poor|/pʊrr/',
  'previous|/ˈprivɪrs/',
  'punctual|/ˈpʌŋtʃʊrl/',
  'radium|/ˈredɪrm/',
  'royal|/ˈrɔːɪrl/',
  'serious|/ˈsɪrɪrs/',
  'seriously|/ˈsɪrɪrsli/',
  'sexual|/sekʃʊrl/',
  'squirrel|/ˈskwɝrəl/',
  'Stadium|/ˈstedɪrm/',
  'superb|/suːˈpɝrb/',
  'sure|/ʃʊrr/',
  'temperature|/ˈtempərtʃʊrr/',
  'union|/ˈjunɪrn/',
  'university|/ˌjuːnɪˈvɝrsəti/',
  'various|/ˈverɪrs/',
  'visual|/ˈvɪʒʊrl/',
  'worried|/ˈwɝrɪd/',
  'yeah|/jer/',
  'your|/jʊrr/',
];

function buildSuspects(): Map<string, string> {
  const map: Map<string, string> = new Map<string, string>();
  for (const row of SUSPECT_ROWS) {
    const sep = row.indexOf('|');
    map.set(normWord(row.substring(0, sep)), row.substring(sep + 1));
  }
  return map;
}

const SUSPECT_IPA_US: Map<string, string> = buildSuspects();

export function needsUsIpaReview(word: string, ipaUs: string): boolean {
  const expected = SUSPECT_IPA_US.get(normWord(word));
  return expected !== undefined && expected === ipaUs.trim();
}

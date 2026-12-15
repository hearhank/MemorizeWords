import { describe, it, expect } from '@ohos/hypium';
import {
  PHONEMES,
  PHONEME_GROUPS,
  canPlayPhoneme,
  containsPhoneme,
  displayPhoneme,
  displayUsIpa,
  exampleAccentFor,
  ipaHasUnrecognized,
  ipaNeedsNotationReview,
  ipaSegments,
  ipaPhonemes,
  phonemeAudioFile,
  phonemeAccentOf,
  phonemeAccentTag,
  phonemeColorFor,
  phonemeGroupBg,
  phonemeGroupColor,
  phonemeBgFor,
  phonemeSampleWord,
  phonemeCardTip,
  phonemeTip,
  phonemeSymbolFor,
  phonemeTilesForAccent,
  phonemeUkOnly,
  phonemeUsOnly
} from '../main/ets/data/PhonemeData';

import { DictEntry, ipaFor } from '../main/ets/model/Models';

export default function phonemeTest() {
  describe('phonemes', () => {
    it('splits_ipa_into_symbols', 0, () => {
      const symbols = ipaPhonemes('/kæt/');
      expect(symbols.length).assertEqual(3);
      expect(symbols.includes('k')).assertTrue();
      expect(symbols.includes('æ')).assertTrue();
      expect(symbols.includes('t')).assertTrue();
    });

    // 美式字段的简写：toy /tɔːɪ/ 归一到 /tɔɪ/，裸 ɑ 补成长音
    it('normalizes_us_ipa_shortcuts', 0, () => {
      expect(ipaPhonemes('/tɔːɪ/').join(',')).assertEqual('t,ɔɪ');
      expect(ipaPhonemes('/ˈɡrændpɑ/').includes('ɑː')).assertTrue();
      expect(ipaHasUnrecognized('/grandpa/')).assertTrue();
      expect(ipaHasUnrecognized('/tɔːɪ/')).assertFalse();
      // 美式字段的裸 ɔ 就是 ɔː（draw /drɔ/）；英式字段的裸 ɔ 保持待规范
      expect(ipaHasUnrecognized('/drɔ/')).assertTrue();
      expect(ipaHasUnrecognized('/drɔ/', true)).assertFalse();
      expect(ipaHasUnrecognized('/drɔ/', false)).assertTrue();
      expect(ipaPhonemes('/drɔ/', true).includes('ɔː')).assertTrue();
      expect(ipaPhonemes('/drɔ/').includes('ɔː')).assertFalse();
      expect(displayUsIpa('/drɔ/', '/drɔː/')).assertEqual('/drɔ/');
    });

    // 分号并列的多个读音只取第一份，不能被当成未识别字符
    it('takes_first_reading_before_semicolon', 0, () => {
      expect(ipaHasUnrecognized('/kʊd; kəd/')).assertFalse();
      expect(ipaPhonemes('/kʊd; kəd/').join(' ')).assertEqual('k ʊ d');
    });

    // 美式字段把拼写当音标时回退英式
    it('falls_back_when_us_ipa_is_a_spelling', 0, () => {
      const entry: DictEntry = {
        word: 'grandpa', ipa: '/ˈgrænpɑː/', ipaUs: '/grandpa/', pos: 'noun',
        meaning: 'grandfather', meaningCn: '', example: '', builtin: true
      };
      expect(ipaFor(entry, 'us')).assertEqual('/ˈgrænpɑː/');
      const ok: DictEntry = {
        word: 'grandpa', ipa: '/ˈgrænpɑː/', ipaUs: '/ˈgrændpɑ/', pos: 'noun',
        meaning: 'grandfather', meaningCn: '', example: '', builtin: true
      };
      expect(ipaFor(ok, 'us')).assertEqual('/ˈgrændpɑ/');
    });

    // 解析结果有进程内缓存，但必须返回副本：调用方会就地加工这个数组
    it('ipa_phonemes_cache_returns_copies', 0, () => {
      const first = ipaPhonemes('/kæt/');
      first.push('x');
      expect(ipaPhonemes('/kæt/').join(' ')).assertEqual('k æ t');
      const second = ipaPhonemes('/kæt/');
      second.splice(0, second.length);
      expect(ipaPhonemes('/kæt/').join(' ')).assertEqual('k æ t');
    });

    // 词典把 -ing / -ed / -ly 与词尾 happy 元音写成裸 i，不归一会被整段丢掉
    it('bare_i_becomes_short_i', 0, () => {
      expect(ipaPhonemes('/ˈhæpi/').join(' ')).assertEqual('h æ p ɪ');
      expect(ipaPhonemes('/əˈbrʌptli/').join(' ')).assertEqual('ə b r ʌ p t l ɪ');
      expect(ipaPhonemes('/ˈæktiŋ/').join(' ')).assertEqual('æ k t ɪ ŋ');
      expect(ipaPhonemes('/əkˈseptid/').join(' ')).assertEqual('ə k s e p t ɪ d');
    });

    // 长音不能被 i→ɪ 的规则误伤，冒号写法也要先当成长音符看
    it('long_i_survives_the_bare_i_rule', 0, () => {
      expect(ipaPhonemes('/iː/').join(' ')).assertEqual('iː');
      expect(ipaPhonemes('/i:/').join(' ')).assertEqual('iː');
      expect(ipaPhonemes('/ʃiːp/').join(' ')).assertEqual('ʃ iː p');
    });

    it('detects_a_sound', 0, () => {
      expect(containsPhoneme('/kæt/', 'æ')).assertTrue();
      expect(containsPhoneme('/kæt/', 'iː')).assertFalse();
    });

    it('maps_american_goat_notation_to_diphthong', 0, () => {
      expect(containsPhoneme('/ˈoʊˈkeɪ/', 'əʊ')).assertTrue();
      expect(containsPhoneme('/ˈoʊˈkeɪ/', 'ʊ')).assertFalse();
      let hasGoat = false;
      let hasShortU = false;
      for (const segment of ipaSegments('/ˈoʊˈkeɪ/')) {
        if (segment.symbol === 'əʊ') {
          hasGoat = true;
        }
        if (segment.symbol === 'ʊ') {
          hasShortU = true;
        }
      }
      expect(hasGoat).assertTrue();
      expect(hasShortU).assertFalse();
    });

    it('normalizes_dress_and_nurse_notation', 0, () => {
      expect(containsPhoneme('/ˈwɛkənd/', 'e')).assertTrue();
      expect(containsPhoneme('/wɜrs/', 'ɜː')).assertTrue();
      expect(containsPhoneme('/fəːst/', 'ɜː')).assertTrue();
      expect(containsPhoneme('/yir/', 'j')).assertTrue();
      expect(containsPhoneme('/inˈtʃaːdʒ/', 'ɑː')).assertTrue();
    });

    it('strips_grammar_notes_and_keeps_optional_sounds', 0, () => {
      expect(containsPhoneme('/(for v.) dɪˈzɜːt/', 'v')).assertFalse();
      expect(containsPhoneme('/(for v.) dɪˈzɜːt/', 'f')).assertFalse();
      expect(containsPhoneme('/(bi) meɪd əv/', 'b')).assertFalse();
      expect(containsPhoneme('/ˈpens(ə)l/', 'ə')).assertTrue();
      let text = '';
      for (const segment of ipaSegments('/(for v.) dɪˈzɜːt/')) {
        text += segment.text;
      }
      expect(text.includes('for')).assertFalse();
      expect(text.includes('(')).assertFalse();
    });

    it('normalizes_remaining_vowel_and_r_notation', 0, () => {
      expect(containsPhoneme('/ˈʃɔrtər/', 'ɔː')).assertTrue();
      expect(containsPhoneme('/kɑrd/', 'ɑː')).assertTrue();
      expect(containsPhoneme('/dɪˈvotɪd/', 'əʊ')).assertTrue();
      expect(containsPhoneme('/wou/', 'aʊ')).assertTrue();
      expect(containsPhoneme('/ˈtɛː/', 'eə')).assertTrue();
    });

    // 美式词典写法的裸 u 就是 /uː/：不归一会被当成未知字符，音标块里飘着不归位
    it('bare_u_becomes_long_u', 0, () => {
      expect(ipaPhonemes('/kəmˈpjutə/').join(' ')).assertEqual('k ə m p j uː t ə');
      expect(containsPhoneme('/kəmˈpjutə/', 'uː')).assertTrue();
      expect(containsPhoneme('/ˈæbsəlutli/', 'uː')).assertTrue();
      // ou 仍要先归成 aʊ，audio /ˈɔːdiou/ 不能被 u 规则抢走
      expect(containsPhoneme('/ˈɔːdiou/', 'aʊ')).assertTrue();
      // 双元音里的 u 不受影响
      expect(containsPhoneme('/ˈbəut/', 'əʊ')).assertTrue();
      // 落不到音标上的只能是斜杠 / 重音 / 空格，不能留游离字符
      for (const segment of ipaSegments('/kəmˈpjutə/')) {
        if (segment.symbol.length === 0) {
          expect(segment.text.replace(/[\/ˈˌ\s]/g, '').length).assertEqual(0);
        }
      }
    });

    it('normalizes_diphthong_notation_variants', 0, () => {
      expect(containsPhoneme('/ˈaisskeit/', 'eɪ')).assertTrue();
      expect(containsPhoneme('/rɪˈplai/', 'aɪ')).assertTrue();
      expect(containsPhoneme('/ˌsauθˈwestən/', 'aʊ')).assertTrue();
      expect(containsPhoneme('/ˈbəutiŋ/', 'əʊ')).assertTrue();
      expect(containsPhoneme('/ˈriəli/', 'ɪə')).assertTrue();
      expect(containsPhoneme('/nɔiz/', 'ɔɪ')).assertTrue();
    });

    it('normalizes_nonstandard_diphthong_spellings', 0, () => {
      // 词典里的 boy /bɒɪ/ 写法
      expect(containsPhoneme('/bɒɪ/', 'ɔɪ')).assertTrue();
      expect(containsPhoneme('/bɒɪ/', 'ɒ')).assertFalse();
      expect(containsPhoneme('/ˈlɒɪəl/', 'ɪə')).assertFalse();
      // widespread /ˈwʌɪdsprɛd/
      expect(containsPhoneme('/ˈwʌɪdsprɛd/', 'aɪ')).assertTrue();
      expect(containsPhoneme('/ˈwʌɪdsprɛd/', 'ʌ')).assertFalse();
      // actually /ˈæktʃuəli/ 的 uə 是 u + ə，不是卷舌双元音；合并会凭空造出 /ʊr/
      expect(containsPhoneme('/ˈæktʃuəli/', 'ʊə')).assertFalse();
      expect(containsPhoneme('/ˈæktʃuəli/', 'uː')).assertTrue();
    });

    it('flags_unhandled_bare_ɔ_notation', 0, () => {
      // 裸 ɔ 无法安全归一，交给词典页的「音标待规范」过滤人工处理
      expect(ipaNeedsNotationReview('/ˈbɔstən/')).assertTrue();
      expect(ipaNeedsNotationReview('/hɔŋ/')).assertTrue();
      // ɔr 混了美式的 r：英式应为 ɔː 或 ɒ，同样无法自动判定
      expect(ipaNeedsNotationReview('/ˈʃɔrtər/')).assertTrue();
      expect(ipaNeedsNotationReview('/hɔːs/')).assertFalse();
      expect(ipaNeedsNotationReview('/bɔɪ/')).assertFalse();
      // 美式专属符号混进英式
      expect(ipaNeedsNotationReview('/noʊt/')).assertTrue();
      expect(ipaNeedsNotationReview('/bɝd/')).assertTrue();
      expect(ipaNeedsNotationReview('/ˈbɚdi/')).assertTrue();
      expect(ipaNeedsNotationReview('')).assertFalse();
      // 美式字段的裸 ɔ 是合法写法，不进待规范
      expect(ipaNeedsNotationReview('/drɔ/', 'draw')).assertTrue();
      expect(ipaNeedsNotationReview('/drɔ/', 'draw', true)).assertFalse();
    });

    // 源数据编码缺字：^ 是 ɡ、\\\\ 是 ɜː，能自动修就不该进人工队列
    it('repairs_encoding_lost_symbols', 0, () => {
      expect(ipaPhonemes('/ˈ^reɪtist/').join(' ')).assertEqual('ɡ r eɪ t ɪ s t');
      expect(ipaPhonemes('/ˈæŋ^lə/').join(' ')).assertEqual('æ ŋ ɡ l ə');
      expect(ipaPhonemes('/ˈkw\\\\ːki/').join(' ')).assertEqual('k w ɜː k ɪ');
      expect(containsPhoneme("'eθɪks", 'e')).assertTrue();
      expect(ipaNeedsNotationReview('/ˈ^reɪtist/', 'greatest')).assertFalse();
    });

    // 多份读音拼在同一字段：只能人工选一份
    it('flags_concatenated_readings', 0, () => {
      expect(ipaNeedsNotationReview('/tʃænt tʃɑːnt/', 'chant')).assertTrue();
      expect(ipaNeedsNotationReview('/əˈɡen, əˈɡen/', 'again')).assertTrue();
      expect(ipaNeedsNotationReview('/ˈænti, -tai, -tə/', 'anti-')).assertTrue();
      // 全大写缩写按字母念，空格是正常的
      expect(ipaNeedsNotationReview('/ˌtiː ˈviː/', 'TV')).assertFalse();
      // 短语里的空格正常；逗号当次重音符也不报
      expect(ipaNeedsNotationReview('/ˈlɪv.ɪŋ ruːm/', 'living room')).assertFalse();
      expect(ipaNeedsNotationReview('/,æbəˈlɪʃən/', 'abolition')).assertFalse();
    });

    // 音素数量远超字母数量：串了别人的音标或堆了多份读音
    it('flags_overlong_transcription', 0, () => {
      expect(ipaNeedsNotationReview('/ˈstefənjsjəjˈhænisˈpɔːlj/', 'kruger')).assertTrue();
      expect(ipaNeedsNotationReview('/ˈkʌmpjuːtə/', 'computer')).assertFalse();
      expect(ipaNeedsNotationReview('/ˈkæt/', 'cat')).assertFalse();
    });

    it('does_not_join_sounds_across_syllable_boundaries', 0, () => {
      // 重音符号和空格是边界，多字符音标不能跨过去拼出来
      expect(containsPhoneme('/ˌaʊtˈsaɪd/', 'ts')).assertFalse();
      expect(containsPhoneme('/ɪtˈself/', 'ts')).assertFalse();
      expect(containsPhoneme('/ɑːt ruːm/', 'tr')).assertFalse();
      expect(containsPhoneme('/wʊd ˈrɑːðə/', 'dr')).assertFalse();
      expect(containsPhoneme('/ˈtɪt ʃə/', 'tʃ')).assertFalse();
      expect(containsPhoneme('/ˌkærɪˈəʊkɪ/', 'ɪə')).assertFalse();
      // 真正相邻的仍能识别
      expect(containsPhoneme('/kæts/', 'ts')).assertTrue();
      expect(containsPhoneme('/tsuːˈnɑːmɪ/', 'ts')).assertTrue();
      expect(containsPhoneme('/triː/', 'tr')).assertTrue();
      expect(containsPhoneme('/ˈtiːtʃə/', 'tʃ')).assertTrue();
    });

    it('normalizes_two_character_consonant_ligatures', 0, () => {
      expect(containsPhoneme('/ˈʧainə/', 'tʃ')).assertTrue();
      expect(containsPhoneme('/ˈʤuːs/', 'dʒ')).assertTrue();
      expect(containsPhoneme('/kæʦ/', 'ts')).assertTrue();
      expect(containsPhoneme('/beʣ/', 'dz')).assertTrue();
    });

    // 常见拼写按文章口径补齐：漏一个就会在填空中把整个字母块当成不发音
    it('lists_the_common_spellings_each_sound', 0, () => {
      const has = (symbol: string, spelling: string): boolean => {
        for (const info of PHONEMES) {
          if (info.symbol === symbol) {
            return info.spellings.includes(spelling);
          }
        }
        return false;
      };
      expect(has('ʃ', 'ssi')).assertTrue();
      expect(has('k', 'que')).assertTrue();
      expect(has('k', 'x')).assertTrue();
      expect(has('s', 'ce')).assertTrue();
      expect(has('s', 'ps')).assertTrue();
      expect(has('n', 'gn')).assertTrue();
      expect(has('n', 'pn')).assertTrue();
      expect(has('r', 'rh')).assertTrue();
      expect(has('f', 'lf')).assertTrue();
      expect(has('ɔː', 'oar')).assertTrue();
      expect(has('ɔː', 'our')).assertTrue();
      expect(has('ə', 'er')).assertTrue();
      expect(has('eɪ', 'eigh')).assertTrue();
      expect(has('eɪ', 'ei')).assertTrue();
      expect(has('aɪ', 'uy')).assertTrue();
      expect(has('ɪ', 'u')).assertTrue();
      expect(has('ʊ', 'o')).assertTrue();
    });

    // 详情页的发音技巧：每个音标中英文都要有
    it('gives_every_sound_a_pronunciation_tip', 0, () => {
      for (const info of PHONEMES) {
        expect(phonemeTip(info.symbol, true).length > 10).assertTrue();
        expect(phonemeTip(info.symbol, false).length > 10).assertTrue();
      }
      expect(phonemeTip('not-a-symbol', true)).assertEqual('');
    });

    it('uses_site_tips_for_sound_cards', 0, () => {
      expect(phonemeCardTip('ə', true, 'uk').includes('放松')).assertTrue();
      expect(phonemeCardTip('ə', true, 'us').includes('放松')).assertTrue();
      expect(phonemeCardTip('ɜː', true, 'uk').includes('/ɜː/')).assertTrue();
      expect(phonemeCardTip('ɜː', true, 'us').includes('/ɝː/')).assertTrue();
      expect(phonemeCardTip('ɜː', false, 'us').includes('/ɝː/')).assertTrue();
      expect(phonemeCardTip('əʊ', false, 'uk').includes('/əʊ/')).assertTrue();
      expect(phonemeCardTip('əʊ', false, 'us').includes('/oʊ/')).assertTrue();
      expect(phonemeCardTip('ɚ', true, 'us').includes('teacher')).assertTrue();
      expect(phonemeCardTip('tr', true, 'uk')).assertEqual(phonemeTip('tr', true));
      expect(phonemeCardTip('not-a-symbol', true, 'us')).assertEqual('');
      for (const info of PHONEMES) {
        expect(phonemeCardTip(info.symbol, true, 'uk').length > 10).assertTrue();
        expect(phonemeCardTip(info.symbol, true, 'us').length > 10).assertTrue();
        expect(phonemeCardTip(info.symbol, false, 'uk').length > 10).assertTrue();
        expect(phonemeCardTip(info.symbol, false, 'us').length > 10).assertTrue();
      }
    });

    it('keeps_ipa_punctuation_in_segments', 0, () => {
      const segments = ipaSegments('/kæt/');
      expect(segments.length).assertLarger(0);
      let joined = '';
      for (const segment of segments) {
        joined += segment.text;
      }
      expect(joined).assertEqual('/kæt/');
      let colored = 0;
      for (const segment of segments) {
        if (segment.symbol.length > 0) {
          colored += 1;
        }
      }
      expect(colored).assertEqual(3);
    });

    it('groups_get_light_theme_colors_by_default', 0, () => {
      expect(phonemeGroupColor('Short Vowels')).assertEqual('#2F5FD0');
      expect(phonemeGroupBg('Short Vowels')).assertEqual('#E9F1FF');
      expect(phonemeColorFor('uː')).assertEqual('#C4501E');
      expect(phonemeBgFor('uː')).assertEqual('#FFF0E8');
    });

    // 分组按 julebu 的 48 音标表：10 组；同时保留英式 ɒ 与美式 ɚ，总数 49，
    // 但每个口音的可见列表仍是 48 个音位
    it('matches_the_published_chart', 0, () => {
      expect(PHONEME_GROUPS.length).assertEqual(10);
      expect(PHONEMES.length).assertEqual(49);
      const counts: Map<string, number> = new Map<string, number>();
      for (const info of PHONEMES) {
        const current = counts.get(info.group);
        counts.set(info.group, current === undefined ? 1 : current + 1);
      }
      expect(counts.get('Long Vowels')).assertEqual(5);
      expect(counts.get('Short Vowels')).assertEqual(8);
      expect(counts.get('Closing Diphthongs')).assertEqual(5);
      expect(counts.get('Centring Diphthongs')).assertEqual(3);
      expect(counts.get('Plosives')).assertEqual(6);
      expect(counts.get('Fricatives')).assertEqual(10);
      expect(counts.get('Affricates')).assertEqual(6);
      expect(counts.get('Nasals')).assertEqual(3);
      expect(counts.get('Lateral')).assertEqual(1);
      expect(counts.get('Glides')).assertEqual(2);
      let sounds = 0;
      for (const group of PHONEME_GROUPS) {
        let inGroup = 0;
        for (const info of PHONEMES) {
          if (info.group === group) {
            inGroup += 1;
          }
        }
        expect(inGroup).assertLarger(0);
        sounds += inGroup;
      }
      expect(sounds).assertEqual(49);
      const shown: string[] = [];
      for (const info of PHONEMES) {
        expect(shown.includes(displayPhoneme(info.symbol))).assertFalse();
        shown.push(displayPhoneme(info.symbol));
      }
    });

    // 卡片与列表的主展示统一是国际音标写法
    it('display_phoneme_uses_international_symbols', 0, () => {
      expect(displayPhoneme('iː')).assertEqual('/iː/');
      expect(displayPhoneme('əʊ')).assertEqual('/əʊ/');
      expect(displayPhoneme('ɑː')).assertEqual('/ɑː/');
      expect(displayPhoneme('eə')).assertEqual('/eə/');
      expect(displayPhoneme('e')).assertEqual('/e/');
      expect(displayPhoneme('ɜː')).assertEqual('/ɜː/');
      expect(displayPhoneme('k')).assertEqual('/k/');
      expect(displayPhoneme('ɡ')).assertEqual('/ɡ/');
    });

    // 英式短音 ɒ 是独立音位与独立卡片；美式文本里的 ɒ 才并入 ɑː
    it('british_short_o_has_its_own_card', 0, () => {
      expect(ipaPhonemes('/hɒt/').join(' ')).assertEqual('h ɒ t');
      expect(ipaPhonemes('/dɒɡ/').join(' ')).assertEqual('d ɒ ɡ');
      // ɒɪ 是 /ɔɪ/ 的写法，必须先归一，否则拆成 ɒ + ɪ
      expect(ipaPhonemes('/bɒɪ/').join(' ')).assertEqual('b ɔɪ');
      let hasShortO = false;
      for (const info of PHONEMES) {
        if (info.symbol === 'ɒ') {
          hasShortO = true;
        }
      }
      expect(hasShortO).assertTrue();
      let ukSymbol = '';
      for (const segment of ipaSegments('/hɒt/', false)) {
        if (segment.text === 'ɒ') {
          ukSymbol = segment.symbol;
        }
      }
      let usSymbol = '';
      for (const segment of ipaSegments('/hɒt/', true)) {
        if (segment.text === 'ɑ') {
          usSymbol = segment.symbol;
        }
      }
      expect(ukSymbol).assertEqual('ɒ');
      expect(usSymbol).assertEqual('ɑː');
    });

    // 卡片上只印一个音标：按设置口音取写法；专属音标跨口音出现时仍显示自身符号
    it('prints_one_symbol_per_accent', 0, () => {
      expect(phonemeSymbolFor('iː', 'uk')).assertEqual('iː');
      expect(phonemeSymbolFor('iː', 'us')).assertEqual('i');
      expect(phonemeSymbolFor('ɑː', 'uk')).assertEqual('ɑː');
      expect(phonemeSymbolFor('ɑː', 'us')).assertEqual('ɑ');
      expect(phonemeSymbolFor('əʊ', 'us')).assertEqual('oʊ');
      expect(phonemeSymbolFor('eə', 'us')).assertEqual('ɛr');
      expect(phonemeSymbolFor('ɜː', 'us')).assertEqual('ɝ');
      // 写法相同时两套口音都返回原符号
      expect(phonemeSymbolFor('p', 'uk')).assertEqual('p');
      expect(phonemeSymbolFor('p', 'us')).assertEqual('p');
      // ɚ 只在美式里存在：英式下仍显示自身符号并标 US
      expect(phonemeSymbolFor('ɚ', 'us')).assertEqual('ɚ');
      expect(phonemeSymbolFor('ɚ', 'uk')).assertEqual('ɚ');
      expect(phonemeAccentOf('ɚ')).assertEqual('us');
      expect(phonemeAccentTag('ɚ')).assertEqual('US');
      expect(exampleAccentFor('ɚ', 'uk')).assertEqual('us');
      expect(phonemeUsOnly('ɚ')).assertTrue();
      expect(phonemeUsOnly('ə')).assertFalse();
      // ɒ 只在英式里存在：美式下仍显示自身符号并标 UK
      expect(phonemeSymbolFor('ɒ', 'uk')).assertEqual('ɒ');
      expect(phonemeSymbolFor('ɒ', 'us')).assertEqual('ɒ');
      expect(phonemeAccentOf('ɒ')).assertEqual('uk');
      expect(phonemeAccentTag('ɒ')).assertEqual('UK');
      expect(exampleAccentFor('ɒ', 'us')).assertEqual('uk');
      expect(phonemeUkOnly('ɒ')).assertTrue();
      expect(phonemeUkOnly('ɑː')).assertFalse();
      expect(phonemeAccentOf('p')).assertEqual('');
      expect(phonemeAccentTag('p')).assertEqual('');
      expect(exampleAccentFor('p', 'uk')).assertEqual('uk');
      expect(exampleAccentFor('p', 'us')).assertEqual('us');
      const ukKeys: string[] = [];
      for (const tile of phonemeTilesForAccent('uk')) {
        ukKeys.push(tile.key);
      }
      const usKeys: string[] = [];
      for (const tile of phonemeTilesForAccent('us')) {
        usKeys.push(tile.key);
      }
      expect(ukKeys.includes('ɒ')).assertTrue();
      expect(ukKeys.includes('ɚ')).assertFalse();
      expect(usKeys.includes('ɒ')).assertFalse();
      expect(usKeys.includes('ɚ')).assertTrue();
      expect(ukKeys.length).assertEqual(48);
    });

    it('every_phoneme_has_type_and_spellings', 0, () => {
      for (const info of PHONEMES) {
        expect(info.type.length).assertLarger(0);
        expect(info.typeCn.length).assertLarger(0);
        expect(info.spellings.length).assertLarger(0);
      }
    });

    // 每张音标卡都要有「as in 固定例词」，且发音读的是同一个词
    it('describes_every_sound_with_its_fixed_example', 0, () => {
      for (const info of PHONEMES) {
        expect(info.description).assertEqual(`as in ${info.fallback[0]}`);
        expect(phonemeSampleWord(info.symbol)).assertEqual(info.fallback[0]);
      }
    });
  });

  describe('phonemeAudio', () => {
    it('maps_symbols_to_audio_files', 0, () => {
      expect(phonemeAudioFile('iː')).assertEqual('audio/phoneme-01-iː.aac');
      expect(phonemeAudioFile('ɪ')).assertEqual('audio/phoneme-06-ɪ.aac');
      expect(phonemeAudioFile('ɔː')).assertEqual('audio/phoneme-04-ɔː.aac');
      expect(phonemeAudioFile('əʊ')).assertEqual('audio/phoneme-16-əʊ.aac');
      expect(phonemeAudioFile('eə')).assertEqual('audio/phoneme-19-eə.aac');
      expect(phonemeAudioFile('ʊə')).assertEqual('audio/phoneme-20-ʊə.aac');
      expect(phonemeAudioFile('ə')).assertEqual('audio/phoneme-09-ə.aac');
      expect(phonemeAudioFile('ɡ')).assertEqual('audio/phoneme-26-ɡ.aac');
      expect(phonemeAudioFile('dʒ')).assertEqual('audio/phoneme-38-dʒ.aac');
      expect(phonemeAudioFile('j')).assertEqual('audio/phoneme-47-j.aac');
      expect(phonemeAudioFile('ʒ')).assertEqual('audio/phoneme-34-ʒ.aac');
      // ɚ 是美式专用音，julebu 那套没有，保留原 mp3
      expect(phonemeAudioFile('ɚ')).assertEqual('audio/phoneme-12-ɚ.mp3');
      // ɒ 是英式专用音，独立录音，不复用 ɑː
      expect(phonemeAudioFile('ɒ')).assertEqual('audio/phoneme-49-ɒ.mp3');
    });

    it('affricates_have_their_own_clip', 0, () => {
      expect(phonemeAudioFile('tr')).assertEqual('audio/phoneme-39-tr.aac');
      expect(phonemeAudioFile('dr')).assertEqual('audio/phoneme-40-dr.aac');
      expect(phonemeAudioFile('ts')).assertEqual('audio/phoneme-41-ts.aac');
      expect(phonemeAudioFile('dz')).assertEqual('audio/phoneme-42-dz.aac');
    });

    it('covers_every_sound_with_audio', 0, () => {
      let withAudio = 0;
      for (const info of PHONEMES) {
        const file = phonemeAudioFile(info.symbol);
        if (file.length > 0) {
          withAudio += 1;
        }
      }
      expect(withAudio).assertEqual(49);
      expect(PHONEMES.length).assertEqual(49);
    });

    it('audio_paths_are_rawfile_based', 0, () => {
      const files: string[] = [];
      for (const info of PHONEMES) {
        const file = phonemeAudioFile(info.symbol);
        if (file.length === 0) {
          continue;
        }
        expect(file.startsWith('audio/phoneme-')).assertTrue();
        expect(file.endsWith('.aac') || file.endsWith('.mp3')).assertTrue();
        if (!files.includes(file)) {
          files.push(file);
        }
      }
      expect(files.length).assertEqual(49);
    });

    it('unknown_symbol_has_no_audio', 0, () => {
      expect(phonemeAudioFile('xyz')).assertEqual('');
      expect(phonemeSampleWord('xyz')).assertEqual('');
    });

    it('can_play_only_when_audio_exists', 0, () => {
      expect(canPlayPhoneme('ɪ')).assertTrue();
      expect(canPlayPhoneme('tʃ')).assertTrue();
      expect(canPlayPhoneme('tr')).assertTrue();
      expect(canPlayPhoneme('dz')).assertTrue();
      expect(canPlayPhoneme('xyz')).assertFalse();
    });
  });

  describe('phonemeAudioFallback', () => {
    it('every_phoneme_has_a_sample_word', 0, () => {
      for (const info of PHONEMES) {
        expect(phonemeSampleWord(info.symbol).length).assertLarger(0);
      }
    });

    // 固定例词只用于「as in X」的文本与链接，不再当 TTS 音源
    it('sample_words_stay_available_for_display', 0, () => {
      expect(phonemeSampleWord('tʃ')).assertEqual('chair');
      expect(phonemeSampleWord('dʒ')).assertEqual('juice');
      expect(phonemeSampleWord('e')).assertEqual('pen');
      expect(phonemeSampleWord('əʊ')).assertEqual('nose');
      // 没有录音的音标也要有例词：详情页的「as in X」靠它
      expect(phonemeSampleWord('tr')).assertEqual('tree');
      expect(phonemeSampleWord('dz')).assertEqual('beds');
    });
  });
}

import { describe, expect, it } from '@ohos/hypium';
import { DictEntry, ipaAccentOf, ipaFor } from '../main/ets/model/Models';
import { displayUsIpa, exampleFitsSymbol } from '../main/ets/data/PhonemeData';

function entryOf(ipa: string, ipaUs: string): DictEntry {
  return {
    word: 'test',
    ipa: ipa,
    ipaUs: ipaUs,
    pos: '',
    meaning: '',
    meaningCn: '',
    example: '',
    builtin: true
  };
}

export default function ipaDisplayTest() {
  describe('IpaDisplay', () => {
    // 音标与发音统一美式：有美式就取美式，缺美式才回退英式
    it('uses_american_ipa', 0, () => {
      expect(ipaFor(entryOf('/ˈbɒstən/', '/ˈbɔːstən/'), 'us')).assertEqual('/ˈbɔːstən/');
      expect(ipaFor(entryOf('/dɒɡ/', '/dɔːɡ/'), 'us')).assertEqual('/dɔːɡ/');
    });

    // 卡片上的「英 / 美」注脚必须与实际显示的音标同源
    it('accent_label_follows_the_shown_field', 0, () => {
      expect(ipaAccentOf(entryOf('/ˈbɒstən/', '/ˈbɔːstən/'), 'us')).assertEqual('us');
      // 缺美式字段 → 显示的是英式，注脚也得是英式
      expect(ipaAccentOf(entryOf('/kæt/', ''), 'us')).assertEqual('uk');
      // 美式字段直接写了拼写（/grandpa/）不可用 → 退回英式
      expect(ipaAccentOf(entryOf('/ˈgrænpɑː/', '/grandpa/'), 'us')).assertEqual('uk');
      // 用户选的是英式
      expect(ipaAccentOf(entryOf('/ˈbɒstən/', '/ˈbɔːstən/'), 'uk')).assertEqual('uk');
    });

    it('falls_back_to_british_when_american_is_missing', 0, () => {
      expect(ipaFor(entryOf('/kæt/', ''), 'us')).assertEqual('/kæt/');
      expect(ipaFor(entryOf('', '/kæt/'), 'us')).assertEqual('/kæt/');
      expect(ipaFor(entryOf('', ''), 'us')).assertEqual('');
    });

    // 例词行直接打印 displayUsIpa 的结果，不经过二次归一
    it('renders_example_ipa_in_american_notation', 0, () => {
      // 美式字段的裸 e / 裸 i 是简写，靠英式字段补长音符
      expect(displayUsIpa('/nem/', '/neɪm/')).assertEqual('/neɪm/');
      expect(displayUsIpa('/si/', '/siː/')).assertEqual('/si/');
      // 卷舌音不重复 r，ɚ 按 KK 写法保留不折成 ər
      expect(displayUsIpa('', '/ˈeərəpleɪn/')).assertEqual('/ˈɛrəpleɪn/');
      expect(displayUsIpa('/ˈkɝrɪdʒ/', '/ˈkʌrɪdʒ/')).assertEqual('/ˈkɝɪdʒ/');
      expect(displayUsIpa('/ədˈmɪnəstɚ/', '/ədˈmɪnɪstə/')).assertEqual('/ədˈmɪnəstɚ/');
      // 逗号是词典的次重音符
      // 逗号是词典的次重音符；KK 的 /g/ 用普通字母 g
      expect(displayUsIpa('/ˈæbɪ,gel/', '/ˈæbɪgeɪl/')).assertEqual('/ˈæbɪˌgeɪl/');
    });

    // 标题是美式符号，例词必须真的含这个音，而且展示串里看得到这个符号
    it('matches_examples_against_the_symbol_the_card_shows', 0, () => {
      // 卷舌双元音：美式没有 r 的不能当 /ʊr/、/ɪr/ 的例词
      expect(exampleFitsSymbol('/ˈjuːʒʊəlɪ/', '/juʒəlɪ/', 'ʊə')).assertFalse();
      expect(exampleFitsSymbol('/ˈæktʃʊəl/', '/ˈæktʃuəl/', 'ʊə')).assertFalse();
      expect(exampleFitsSymbol('/ˈdʒænjʊ(ə)rɪ/', '/ˈdʒænjʊˈeri/', 'ʊə')).assertFalse();
      expect(exampleFitsSymbol('/ˌtʊəˈpɑːn/', '/tʊrˈpɑːn/', 'ʊə')).assertTrue();
      expect(exampleFitsSymbol('/tʊə/', '/tʊr/', 'ʊə')).assertTrue();
      // 英式把 sure / poor / your 记成 ɔː，美式才是 ʊr，身份校验交给美式那一侧
      expect(exampleFitsSymbol('/ʃɔː(r)/', '/ʃʊrr/', 'ʊə')).assertTrue();
      expect(exampleFitsSymbol('/pɔː(r)/', '/pʊrr/', 'ʊə')).assertTrue();
      expect(exampleFitsSymbol('/jɔː(r)/', '/jʊrr/', 'ʊə')).assertTrue();
      // aʊr 是 /aʊ/ + r，不是卷舌双元音
      expect(exampleFitsSymbol('/ˈflaʊə/', '/ˈflaʊr/', 'ʊə')).assertFalse();
      expect(exampleFitsSymbol('/ˈaʊə/', '/ˈaʊr/', 'ʊə')).assertFalse();
      expect(exampleFitsSymbol('/nɪə/', '/nɪr/', 'ɪə')).assertTrue();
      expect(exampleFitsSymbol('/aɪˈdɪə/', '/aɪˈdiə/', 'ɪə')).assertFalse();
      expect(exampleFitsSymbol('/tʃeə/', '/tʃer/', 'eə')).assertTrue();
      expect(exampleFitsSymbol('/ˈtiːtʃə/', '/ˈtitʃə/', 'eə')).assertFalse();
      // ɚ 在英式里写作 ə，只靠美式字段认
      expect(exampleFitsSymbol('/ˈbetə/', '/ˈbetɚ/', 'ɚ')).assertTrue();
      expect(exampleFitsSymbol('/ˈtiːtʃə/', '/ˈtitʃə/', 'ɚ')).assertFalse();
      // KK 里 e/ɛ、o/oʊ 同一个音，例词共享
      expect(exampleFitsSymbol('/bed/', '/bed/', 'ɛ')).assertTrue();
      expect(exampleFitsSymbol('/ɡəʊ/', '/ɡoʊ/', 'o')).assertTrue();
      expect(exampleFitsSymbol('/kæt/', '/kæt/', 'o')).assertFalse();
      // ɒ 并入 /ɑ/（KK 只有这一个），标题就是 /ɑ/
      expect(exampleFitsSymbol('/hɒt/', '/hɑːt/', 'ɑː')).assertTrue();
      expect(exampleFitsSymbol('/dɒg/', '/dɔːɡ/', 'ɑː')).assertFalse();
      // eɪ 卡不收只有 /e/ 的词
      expect(exampleFitsSymbol('/neɪm/', '/nem/', 'eɪ')).assertTrue();
      expect(exampleFitsSymbol('/hed/', '/hed/', 'eɪ')).assertFalse();
    });
  });
}

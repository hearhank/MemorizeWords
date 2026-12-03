import { describe, expect, it } from '@ohos/hypium';
import { DictEntry, ipaFor } from '../main/ets/model/Models';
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
      // 卷舌音不重复 r，ɚ 不能丢掉 r
      expect(displayUsIpa('', '/ˈeərəpleɪn/')).assertEqual('/ˈerəpleɪn/');
      expect(displayUsIpa('/ˈkɝrɪdʒ/', '/ˈkʌrɪdʒ/')).assertEqual('/ˈkɝɪdʒ/');
      expect(displayUsIpa('/ədˈmɪnəstɚ/', '/ədˈmɪnɪstə/')).assertEqual('/ədˈmɪnəstər/');
      // 逗号是词典的次重音符
      expect(displayUsIpa('/ˈæbɪ,gel/', '/ˈæbɪgeɪl/')).assertEqual('/ˈæbɪˌɡeɪl/');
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
      // ɒ 在美式读短音 /ɑ/（标题就是 /ɑ/），上面那个 ɑː 是 father 的长音
      expect(exampleFitsSymbol('/hɒt/', '/hɑːt/', 'ɒ')).assertTrue();
      expect(exampleFitsSymbol('/dɒg/', '/dɔːɡ/', 'ɒ')).assertFalse();
      // eɪ 卡不收只有 /e/ 的词
      expect(exampleFitsSymbol('/neɪm/', '/nem/', 'eɪ')).assertTrue();
      expect(exampleFitsSymbol('/hed/', '/hed/', 'eɪ')).assertFalse();
    });
  });
}

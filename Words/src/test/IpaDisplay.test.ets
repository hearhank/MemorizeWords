import { describe, expect, it } from '@ohos/hypium';
import { DictEntry, hasIpaFor, ipaAccentOf, ipaFor, ipaReadings } from '../main/ets/model/Models';
import { displayUsIpa, exampleMatchesUk, exampleMatchesUs } from '../main/ets/data/PhonemeData';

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

    it('accepts_bare_american_ɔ_in_us_field', 0, () => {
      const draw = entryOf('/drɔː/', '/drɔ/');
      expect(hasIpaFor(draw, 'us')).assertTrue();
      expect(ipaAccentOf(draw, 'us')).assertEqual('us');
      expect(ipaFor(draw, 'us')).assertEqual('/drɔ/');
      expect(hasIpaFor(draw, 'uk')).assertTrue();
      expect(ipaFor(draw, 'uk')).assertEqual('/drɔː/');
      expect(hasIpaFor(entryOf('/ˈgrænpɑː/', '/grandpa/'), 'us')).assertFalse();
    });

    // 在线查词会把多个读音用分号并列存进同一个字段（could /kʊd; kəd/）。
    // 分号不是音标字符，不能因此把整条美式判为不可用而退回英式
    it('keeps_american_ipa_with_multiple_readings', 0, () => {
      const entry = entryOf('/kʊd/', '/kʊd; kəd/');
      expect(ipaAccentOf(entry, 'us')).assertEqual('us');
      expect(ipaFor(entry, 'us')).assertEqual('/kʊd/');
    });

    // 分号并列的读音要全部拆出来供卡片切换，首项与单读音展示一致
    it('splits_multiple_readings_for_switching', 0, () => {
      const multi = ipaReadings(entryOf('/kud/', '/kʊd; kəd/'), 'us');
      expect(multi.length).assertEqual(2);
      expect(multi[0]).assertEqual('/kʊd/');
      expect(multi[1]).assertEqual('/kəd/');
      const single = ipaReadings(entryOf('/kud/', '/kʊd/'), 'us');
      expect(single.length).assertEqual(1);
      expect(single[0]).assertEqual('/kʊd/');
      const none = ipaReadings(entryOf('', ''), 'us');
      expect(none.length).assertEqual(0);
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

    // 第一步：词的类式字段里真的看得到这个符号
    it('matches_examples_against_the_american_field_first', 0, () => {
      // 卷舌双元音：类式没有 r 的不能当 /ʊr/、/ɪr/ 的例词
      expect(exampleMatchesUs('/ˈjuːʒʊəlɪ/', '/juʒəlɪ/', 'ʊə')).assertFalse();
      expect(exampleMatchesUs('/ˈæktʃʊəl/', '/ˈæktʃuəl/', 'ʊə')).assertFalse();
      expect(exampleMatchesUs('/ˈdʒænjʊ(ə)rɪ/', '/ˈdʒænjʊˈeri/', 'ʊə')).assertFalse();
      expect(exampleMatchesUs('/ˌtʊəˈpɑːn/', '/tʊrˈpɑːn/', 'ʊə')).assertTrue();
      expect(exampleMatchesUs('/tʊə/', '/tʊr/', 'ʊə')).assertTrue();
      // 英式把 sure / poor / your 记成 ɔː，类式才是 ʊr
      expect(exampleMatchesUs('/ʃɔː(r)/', '/ʃʊrr/', 'ʊə')).assertTrue();
      expect(exampleMatchesUs('/pɔː(r)/', '/pʊrr/', 'ʊə')).assertTrue();
      expect(exampleMatchesUs('/jɔː(r)/', '/jʊrr/', 'ʊə')).assertTrue();
      // aʊr 是 /aʊ/ + r，不是卷舌双元音
      expect(exampleMatchesUs('/ˈflaʊə/', '/ˈflaʊr/', 'ʊə')).assertFalse();
      expect(exampleMatchesUs('/ˈaʊə/', '/ˈaʊr/', 'ʊə')).assertFalse();
      expect(exampleMatchesUs('/nɪə/', '/nɪr/', 'ɪə')).assertTrue();
      expect(exampleMatchesUs('/aɪˈdɪə/', '/aɪˈdiə/', 'ɪə')).assertFalse();
      expect(exampleMatchesUs('/tʃeə/', '/tʃer/', 'eə')).assertTrue();
      expect(exampleMatchesUs('/ˈtiːtʃə/', '/ˈtitʃə/', 'eə')).assertFalse();
      // ɚ 在英式里写作 ə，只靠类式字段认
      expect(exampleMatchesUs('/ˈbetə/', '/ˈbetɚ/', 'ɚ')).assertTrue();
      expect(exampleMatchesUs('/ˈtiːtʃə/', '/ˈtitʃə/', 'ɚ')).assertFalse();
      // e/ɛ、o/oʊ 在美式里是同一个音，例词共享
      expect(exampleMatchesUs('/bed/', '/bed/', 'ɛ')).assertTrue();
      expect(exampleMatchesUs('/ɡəʊ/', '/ɡoʊ/', 'o')).assertTrue();
      expect(exampleMatchesUs('/kæt/', '/kæt/', 'o')).assertFalse();
      // 美式 /ɑː/ 由美式字段确认；英式 ɒ 是独立卡片
      expect(exampleMatchesUs('/hɒt/', '/hɑːt/', 'ɑː')).assertTrue();
      expect(exampleMatchesUs('/dɒg/', '/dɔːɡ/', 'ɑː')).assertFalse();
      expect(exampleMatchesUs('/hɒt/', '/hɑːt/', 'ɒ')).assertFalse();
      expect(exampleMatchesUk('/hɒt/', 'ɒ')).assertTrue();
      // eɪ 卡不收只有 /e/ 的词
      expect(exampleMatchesUs('/neɪm/', '/nem/', 'eɪ')).assertTrue();
      expect(exampleMatchesUs('/hed/', '/hed/', 'eɪ')).assertFalse();
    });

    // 第二步：美式一个都找不到时，退回英式字段确认音素身份
    it('falls_back_to_the_british_field', 0, () => {
      // dog 的美式是 /dɔːɡ/，看不到 ɑ；英式 /dɒɡ/ 属于独立 ɒ 卡片
      expect(exampleMatchesUs('/dɒg/', '/dɔːɡ/', 'ɑː')).assertFalse();
      expect(exampleMatchesUk('/dɒg/', 'ɑː')).assertFalse();
      expect(exampleMatchesUk('/hɒt/', 'ɑː')).assertFalse();
      expect(exampleMatchesUk('/dɒg/', 'ɒ')).assertTrue();
      expect(exampleMatchesUk('/hɒt/', 'ɒ')).assertTrue();
      expect(exampleMatchesUk('/tʊə/', 'ʊə')).assertTrue();
      // ɚ 不在英式体系里，兜底也找不到
      expect(exampleMatchesUk('/ˈbetə/', 'ɚ')).assertFalse();
      expect(exampleMatchesUk('/bed/', 'e')).assertTrue();
      expect(exampleMatchesUk('/kæt/', 'e')).assertFalse();
    });
  });
}

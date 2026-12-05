import { describe, it, expect } from '@ohos/hypium';
import { lookupUrlError, lookupUrlFor, parseYoudaoJson } from '../main/ets/logic/DictionaryLookup';

const SAMPLE = '{"ec":{"word":[{"ukphone":"stænd","usphone":"stænd","trs":[{"tr":[{"l":' +
  '{"i":["v. 站，站立","n. 立场"]}}]}]}]},"ee":{"word":{"trs":[{"tr":[{"l":' +
  '{"i":"a support or foundation"}}]}]}},"blng_sents_part":{"sentence-pair":' +
  '[{"sentence":"Stand up straight."}]}}';

export default function dictionaryLookupTest() {
  describe('dictionaryLookup', () => {
    it('parses_youdao_json', 0, () => {
      const result = parseYoudaoJson(SAMPLE, 'stand');
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.word).assertEqual('stand');
        expect(result.ipa).assertEqual('/stænd/');
        expect(result.ipaUs).assertEqual('/stænd/');
        expect(result.pos).assertEqual('v.');
        expect(result.meaningCn.includes('站，站立')).assertTrue();
        expect(result.meaning).assertEqual('a support or foundation');
        expect(result.example).assertEqual('Stand up straight.');
      }
    });

    it('reads_uk_and_us_ipa_separately', 0, () => {
      const text = '{"ec":{"word":[{"ukphone":"təˈmɑːtəʊ","usphone":"təˈmeɪtoʊ","trs":' +
        '[{"tr":[{"l":{"i":["n. 西红柿"]}}]}]}]}}';
      const result = parseYoudaoJson(text, 'tomato');
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.ipa).assertEqual('/təˈmɑːtəʊ/');
        expect(result.ipaUs).assertEqual('/təˈmeɪtoʊ/');
      }
    });

    // 源数据只有英式时，美式必须留空：不能拿英式顶上，否则两栏显示一样
    it('keeps_us_ipa_empty_when_source_has_none', 0, () => {
      const text = '{"ec":{"word":[{"ukphone":"təˈmɑːtəʊ","trs":' +
        '[{"tr":[{"l":{"i":["n. 西红柿"]}}]}]}]}}';
      const result = parseYoudaoJson(text, 'tomato');
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.ipa).assertEqual('/təˈmɑːtəʊ/');
        expect(result.ipaUs).assertEqual('');
      }
    });

    it('rejects_invalid_payload', 0, () => {
      expect(parseYoudaoJson('not json', 'stand')).assertEqual(null);
      expect(parseYoudaoJson('{"simple":{}}', 'stand')).assertEqual(null);
    });

    it('rejects_insecure_or_unknown_lookup_url', 0, () => {
      // 默认与有道域名可用
      expect(lookupUrlError('', '')).assertEqual('');
      expect(lookupUrlError('https://dict.youdao.com/jsonapi?q={word}', '')).assertEqual('');
      // 明文 http 与非法地址被拒绝
      expect(lookupUrlError('http://dict.youdao.com/jsonapi?q={word}', '')).assertEqual('scheme');
      expect(lookupUrlError('ftp://dict.youdao.com/x', '')).assertEqual('scheme');
      // 未登记域名被拒绝，登记后可用（支持通配子域与端口）
      expect(lookupUrlError('https://api.example.com/v1?q={word}', '')).assertEqual('host');
      expect(lookupUrlError('https://api.example.com:8443/v1?q={word}', 'api.example.com')).assertEqual('');
      expect(lookupUrlError('https://dict.example.com/x', '*.example.com')).assertEqual('');
      // 大小写与 userinfo 不应绕过白名单
      expect(lookupUrlError('https://EXAMPLE.com/x', 'example.com')).assertEqual('');
      // 后缀相近但不同域名的站点不得放行
      expect(lookupUrlError('https://dict.youdao.com.evil.com/x', '')).assertEqual('host');
      // 通配只匹配子域，不匹配根域
      expect(lookupUrlError('https://example.com/x', '*.example.com')).assertEqual('host');
      // 反斜杠/空白可能被解析成分隔符，直接拒绝
      expect(lookupUrlError('https://evil.com\\@dict.youdao.com/x', '')).assertEqual('chars');
      expect(lookupUrlError('https://dict.youdao.com \\x', '')).assertEqual('chars');
      // userinfo 不应绕过白名单：真实主机是 evil.com
      expect(lookupUrlError('https://dict.youdao.com@evil.com/x', '')).assertEqual('host');
    });

    it('builds_lookup_url', 0, () => {
      expect(lookupUrlFor('https://dict.youdao.com/jsonapi?q={word}', 'ice cream'))
        .assertEqual('https://dict.youdao.com/jsonapi?q=ice%20cream');
      expect(lookupUrlFor('https://example.com/api', 'stand'))
        .assertEqual('https://example.com/api?q=stand');
      expect(lookupUrlFor('  ', 'stand'))
        .assertEqual('https://dict.youdao.com/jsonapi?q=stand');
    });
  });
}

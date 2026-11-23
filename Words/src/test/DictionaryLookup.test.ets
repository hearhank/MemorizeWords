import { describe, it, expect } from '@ohos/hypium';
import { lookupUrlFor, parseYoudaoJson } from '../main/ets/logic/DictionaryLookup';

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

    it('rejects_invalid_payload', 0, () => {
      expect(parseYoudaoJson('not json', 'stand')).assertEqual(null);
      expect(parseYoudaoJson('{"simple":{}}', 'stand')).assertEqual(null);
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

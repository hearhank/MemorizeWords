import { describe, expect, it } from '@ohos/hypium';
import { parseCambridgeHtml } from '../main/ets/logic/DictionaryLookup';

// 剑桥词条页的发音块：strong / weak 在同一段里并列，音标包在 class="ipa" 的 span 里
const STRONG_AND_WEAK = '<span class="uk dpron-i "><span class="region dreg">uk</span>' +
  '<span class="pron dpron"><span class="lab dlab">strong</span> /<span class="ipa dipa">ɒv</span>/</span></span>' +
  '<span class="us dpron-i "><span class="region dreg">us</span>' +
  '<span class="pron dpron"><span class="lab dlab">weak</span> /<span class="ipa dipa">əv</span>/</span></span>';

const PLAIN = '<span class="uk dpron-i "><span class="ipa dipa">hɒt</span></span>' +
  '<span class="us dpron-i "><span class="ipa dipa">hɑːt</span></span>';

const FULL = PLAIN +
  '<span class="pos dpos">adjective</span>' +
  '<span class="def ddef_d db">having a high temperature</span>' +
  '<span class="eg deg">a hot, sunny day</span>';

export default function lookupCambridgeTest() {
  describe('LookupCambridge', () => {
    // 同时有 strong 与 weak 时只取 strong
    it('prefers_strong_form', 0, () => {
      const result = parseCambridgeHtml(STRONG_AND_WEAK, 'of');
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.ipa).assertEqual('/ɒv/');
        expect(result.ipaUs).assertEqual('/əv/');
      }
    });

    // 没有 strong 时退回第一组，不能凭空丢掉音标
    it('falls_back_to_first_when_no_strong', 0, () => {
      const html = '<span class="uk dpron-i">' +
        '<span class="lab dlab">weak</span> /<span class="ipa">əv</span>/' +
        '<span class="lab dlab">weak</span> /<span class="ipa">ɒv</span>/</span>';
      const result = parseCambridgeHtml(html, 'of');
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.ipa).assertEqual('/əv/');
      }
    });

    // 英式与美式分别取；词性、释义、例句取第一条；中文释义留空
    it('reads_uk_and_us_separately', 0, () => {
      const result = parseCambridgeHtml(FULL, 'hot');
      expect(result !== null).assertTrue();
      if (result !== null) {
        expect(result.ipa).assertEqual('/hɒt/');
        expect(result.ipaUs).assertEqual('/hɑːt/');
        expect(result.pos).assertEqual('adjective');
        expect(result.meaning).assertEqual('having a high temperature');
        expect(result.example).assertEqual('a hot, sunny day');
        expect(result.meaningCn).assertEqual('');
      }
    });

    // 页面没有音标块时按解析失败处理，由调用方提示
    it('returns_null_without_ipa', 0, () => {
      expect(parseCambridgeHtml('<html><body>not a word page</body></html>', 'x') === null).assertTrue();
    });
  });
}

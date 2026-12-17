import { describe, expect, it } from '@ohos/hypium';
import { WordPiece, wordPieces } from '../main/ets/logic/PhonemeAlign';

// 把切块结果压成一行便于比对：t:t 表示字母 t 对应音标 /t/，[r] 表示 r 不发音
function render(word: string, ipa: string): string {
  const out: string[] = [];
  for (const piece of wordPieces(word, ipa)) {
    out.push(piece.silent ? `[${piece.text}]` : `${piece.text}:${piece.symbol}`);
  }
  return out.join(' ');
}

export default function phonemeAlignTest() {
  describe('PhonemeAlign', () => {
    it('splits_word_into_phoneme_chunks', 0, () => {
      expect(render('teacher', '/ˈtiːtʃə/')).assertEqual('t:t ea:iː ch:tʃ er:ə');
      expect(render('cat', '/kæt/')).assertEqual('c:k a:æ t:t');
    });

    it('marks_silent_letters', 0, () => {
      expect(render('island', '/ˈaɪlənd/')).assertEqual('i:aɪ [s] l:l a:ə n:n d:d');
      expect(render('answer', '/ˈɑːnsə/')).assertEqual('a:ɑː n:n s:s [w] er:ə');
      expect(render('listen', '/ˈlɪs(ə)n/')).assertEqual('l:l i:ɪ s:s [t] e:ə n:n');
    });

    // 多字母组合拼写要能整块吃下去，而不是逐字母拆
    it('matches_multi_letter_spellings', 0, () => {
      expect(render('permission', '/pəˈmɪʃ(ə)n/')).assertEqual('p:p er:ə m:m i:ɪ ssi:ʃ o:ə n:n');
      expect(render('antique', '/ænˈtiːk/')).assertEqual('a:æ n:n t:t i:iː que:k');
      expect(render('ice', '/aɪs/')).assertEqual('i:aɪ ce:s');
    });

    // 元音字母组合若对不上，后面的辅音会被误标成不发音（people 的第二个 p）
    it('keeps_every_written_consonant', 0, () => {
      expect(render('people', '/ˈpiːpəl/')).assertEqual('p:p eo:iː p:p le:l');
      // 词尾/词中单独出现的 i 就是 iː（police、machine、taxi 这类）
      expect(render('police', '/pəˈliːs/')).assertEqual('p:p o:ə l:l i:iː ce:s');
      // 美式卷舌 ɚ 可以由单独的 r 承载（our、teacher）
      expect(render('our', '/aʊɚ/')).assertEqual('ou:aʊ r:ɚ');
      // w 后面的 a 是 /ɔː/（water, war），of 的 f 是 /v/
      expect(render('water', '/ˈwɔːtər/')).assertEqual('w:w a:ɔː t:t e:ə r:r');
      expect(render('of', '/ʌv/')).assertEqual('o:ʌ f:v');
    });

    it('keeps_original_case', 0, () => {
      expect(render('Cambridge', '/ˈkeɪmbrɪdʒ/')).assertEqual('C:k a:eɪ m:m b:b r:r i:ɪ dge:dʒ');
    });

    // image 的 a 就发 /ɪ/，不能被当成不发音；结尾 ge 是 /dʒ/
    it('aligns_a_to_short_i', 0, () => {
      expect(render('image', '/ˈɪmɪdʒ/')).assertEqual('i:ɪ m:m a:ɪ ge:dʒ');
    });

    // x 一个字母发 /ks/，颜色跟第一个音标走
    it('maps_x_to_one_chunk', 0, () => {
      expect(render('box', '/bɒks/')).assertEqual('b:b o:ɒ x:k');
    });

    // 传入按词素边界拆好的音素，bedroom 的 dr 拆成 d + r
    it('uses_presplit_symbols_for_clusters', 0, () => {
      const pieces: WordPiece[] = wordPieces('bedroom', '/ˈbedrum/', ['b', 'e', 'd', 'r', 'uː', 'm']);
      const texts: string[] = [];
      for (const piece of pieces) {
        texts.push(piece.text);
      }
      expect(texts.includes('dr')).assertFalse();
      expect(texts.join('')).assertEqual('bedroom');
    });

    // 短语按空格逐词打散，词间保留一个空格块；
    // 音标被连读写成一段时整句对齐，但音标块不能跨词吃字母
    it('splits_phrases_word_by_word', 0, () => {
      const pieces: WordPiece[] = wordPieces('give up', '/ɡɪv ʌp/');
      expect(pieces.length > 0).assertTrue();
      let hasSpace = false;
      for (const piece of pieces) {
        if (piece.text === ' ') {
          hasSpace = true;
        }
      }
      expect(hasSpace).assertTrue();
      const joined: WordPiece[] = wordPieces('give up', '/ɡɪvʌp/');
      expect(joined.length > 0).assertTrue();
      for (const piece of joined) {
        // 空格只能是不发音的空隙，音标块不得含空格
        if (piece.text === ' ') {
          expect(piece.symbol.length).assertEqual(0);
        }
        expect(piece.text.includes(' ')).assertFalse();
      }
      expect(wordPieces('', '/kæt/').length).assertEqual(0);
      expect(wordPieces('cat', '').length).assertEqual(0);
    });
  });
}

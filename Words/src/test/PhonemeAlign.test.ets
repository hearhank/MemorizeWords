import { describe, expect, it } from '@ohos/hypium';
import { wordPieces } from '../main/ets/logic/PhonemeAlign';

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
      expect(render('antique', '/ænˈtiːk/')).assertEqual('a:æ n:n t:t [i] que:k');
      expect(render('ice', '/aɪs/')).assertEqual('i:aɪ ce:s');
    });

    it('keeps_original_case', 0, () => {
      expect(render('Cambridge', '/ˈkeɪmbrɪdʒ/')).assertEqual('C:k a:eɪ m:m b:b r:r i:ɪ dge:dʒ');
    });

    // x 一个字母发 /ks/，颜色跟第一个音标走
    it('maps_x_to_one_chunk', 0, () => {
      expect(render('box', '/bɒks/')).assertEqual('b:b o:ɑː x:k');
    });

    // 短语和缺少音标的词不拆，调用方退回整词显示
    it('skips_phrases_and_missing_ipa', 0, () => {
      expect(wordPieces('give up', '/ɡɪv ʌp/').length).assertEqual(0);
      expect(wordPieces('', '/kæt/').length).assertEqual(0);
      expect(wordPieces('cat', '').length).assertEqual(0);
    });
  });
}

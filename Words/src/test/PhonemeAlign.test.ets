import { describe, expect, it } from '@ohos/hypium';
import { WordPiece, coveredOwners, coveredSymbols, wordPieces } from '../main/ets/logic/PhonemeAlign';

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

    // 多字母组合拼写要能整块吃下去，而不是逐字母拆；词尾 e 单独标不发音
    it('matches_multi_letter_spellings', 0, () => {
      expect(render('permission', '/pəˈmɪʃ(ə)n/')).assertEqual('p:p er:ə m:m i:ɪ ssi:ʃ o:ə n:n');
      expect(render('antique', '/ænˈtiːk/')).assertEqual('a:æ n:n t:t i:iː qu:k [e]');
      expect(render('ice', '/aɪs/')).assertEqual('i:aɪ c:s [e]');
      // -ious 的 ɪə 由 io 承担，末尾 u 不发音（previous、curious、glorious）
      expect(render('previous', '/ˈpriːvɪəs/')).assertEqual('p:p r:r e:iː v:v io:ɪə [u] s:s');
      expect(render('glorious', '/ˈɡlɔːrɪəs/')).assertEqual('g:ɡ l:l o:ɔː r:r io:ɪə [u] s:s');
    });

    // 元音字母组合若对不上，后面的辅音会被误标成不发音（people 的第二个 p）
    it('keeps_every_written_consonant', 0, () => {
      expect(render('people', '/ˈpiːpəl/')).assertEqual('p:p eo:iː p:p l:l [e]');
      // 词尾/词中单独出现的 i 就是 iː（police、machine、taxi 这类）
      expect(render('police', '/pəˈliːs/')).assertEqual('p:p o:ə l:l i:iː c:s [e]');
      // 美式卷舌 ɚ 可以由单独的 r 承载（our、teacher）
      expect(render('our', '/aʊɚ/')).assertEqual('ou:aʊ r:ɚ');
      // w 后面的 a 是 /ɔː/（water, war），of 的 f 是 /v/
      expect(render('water', '/ˈwɔːtər/')).assertEqual('w:w a:ɔː t:t e:ə r:r');
      expect(render('of', '/ʌv/')).assertEqual('o:ʌ f:v');
    });

    it('keeps_original_case', 0, () => {
      expect(render('Cambridge', '/ˈkeɪmbrɪdʒ/')).assertEqual('C:k a:eɪ m:m b:b r:r i:ɪ dg:dʒ [e]');
    });

    // image 的 a 就发 /ɪ/，不能被当成不发音；结尾 ge 是 /dʒ/
    it('aligns_a_to_short_i', 0, () => {
      expect(render('image', '/ˈɪmɪdʒ/')).assertEqual('i:ɪ m:m a:ɪ g:dʒ [e]');
    });

    // x 一个字母发 /ks/，颜色跟第一个音标走
    it('maps_x_to_one_chunk', 0, () => {
      expect(render('box', '/bɒks/')).assertEqual('b:b o:ɒ x:k');
    });

    // u 在 executive 里同时发 /j/ + /ə/（use、cute 是 /j/ + /uː/）：
    // 一个字母顶两个相邻音标，第二个音标记成 extra，音标行据此画虚线
    it('one_letter_can_cover_two_symbols', 0, () => {
      expect(render('executive', '/ɪɡˈzekjətɪv/')).assertEqual('e:ɪ x:ɡ e:e c:k u:j t:t i:ɪ v:v [e]');
      expect(render('cute', '/kjuːt/')).assertEqual('c:k u:j t:t [e]');
      // 虚线格染成承担它的音标色：ɡ|2 表示 /z/ 跟 x 的 /ɡ/ 同色，j|6 表示 /ə/ 跟 u 的 /j/ 同色。
      // 右半是音标行里的下标，不是音标本身：同一个音标出现多次时只标真正被承担的那一格
      expect(coveredOwners('executive', '/ɪɡˈzekjətɪv/').join(',')).assertEqual('ɡ|2,j|6');
      // particular 的两个 ar 都发 /ə/，只有 u 那个 /ə/ 是 /j/ 顺带发的，不能整列画虚线
      expect(coveredOwners('particular', '/pəˈtɪkjələ/').join(',')).assertEqual('j|6');
    });

    // 词尾 e 被 ve / se / ce / ge 吃进辅音块时，仍旧拆出来标不发音；
    // 但 e 自己发音的词（be、cafe）最后一个音标是元音，不能拆
    it('marks_tail_silent_e', 0, () => {
      expect(render('have', '/hæv/')).assertEqual('h:h a:æ v:v [e]');
      expect(render('use', '/juːz/')).assertEqual('u:j s:z [e]');
      expect(render('orange', '/ˈɒrɪndʒ/')).assertEqual('o:ɒ r:r a:ɪ n:n g:dʒ [e]');
      expect(render('be', '/biː/')).assertEqual('b:b e:iː');
    });

    // x 同时承担 /ɡz/、/ks/：第二个音标单独记下来；u 承担 /jə/ 时 /ə/ 同理
    it('records_the_second_symbol_covered_by_x', 0, () => {
      expect(coveredSymbols('executive', '/ɪɡˈzekjətɪv/').join(',')).assertEqual('z,ə');
      expect(coveredSymbols('box', '/bɒks/').join(',')).assertEqual('s');
      expect(coveredSymbols('cat', '/kæt/').length).assertEqual(0);
    });

    // x 在 sexual /ˈsekʃuːəl/ 里发 /kʃ/：x 吃掉 k + ʃ，u 照常发 /uː/，
    // a 弱读成 /ə/，词尾 l 正常
    it('maps_x_to_k_sh_in_sexual', 0, () => {
      expect(render('sexual', '/ˈsekʃuːəl/')).assertEqual('s:s e:e x:k u:uː a:ə l:l');
      expect(coveredSymbols('sexual', '/ˈsekʃuːəl/').join(',')).assertEqual('ʃ');
    });

    // 拼读规则只做同分裁决：c/g 看后一个字母软硬、x 看位置、y 看词首还是词尾。
    // 例外词（sceptic 的 c、get 的 g）仍以词典音标为准，不会被规则拽错
    it('applies_c_g_x_y_spelling_rules', 0, () => {
      expect(render('city', '/ˈsɪtɪ/')).assertEqual('c:s i:ɪ t:t y:ɪ');
      expect(render('cat', '/kæt/')).assertEqual('c:k a:æ t:t');
      expect(render('sceptic', '/ˈskeptɪk/')).assertEqual('s:s c:k e:e p:p t:t i:ɪ c:k');
      expect(render('gem', '/dʒem/')).assertEqual('g:dʒ e:e m:m');
      expect(render('get', '/ɡet/')).assertEqual('g:ɡ e:e t:t');
      expect(render('exam', '/ɪɡˈzæm/')).assertEqual('e:ɪ x:ɡ a:æ m:m');
      expect(render('yes', '/jes/')).assertEqual('y:j e:e s:s');
      expect(render('happy', '/ˈhæpɪ/')).assertEqual('h:h a:æ pp:p y:ɪ');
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

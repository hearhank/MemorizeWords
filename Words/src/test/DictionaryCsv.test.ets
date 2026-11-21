import { describe, expect, it } from '@ohos/hypium';
import { cellValue, isHeaderRow, parseCsv, toCsv } from '../main/ets/logic/DictionaryCsv';
import { DictEntry } from '../main/ets/model/Models';

function entry(word: string, meaning: string, meaningCn: string, example: string): DictEntry {
  return {
    word: word,
    ipa: '/test/',
    ipaUs: '/test/',
    pos: 'n.',
    meaning: meaning,
    meaningCn: meaningCn,
    example: example,
    builtin: true
  };
}

export default function dictionaryCsvTest() {
  describe('dictionaryCsv', () => {
    it('exports_header_and_bom', 0, () => {
      const csv = toCsv([]);
      expect(csv.startsWith('\uFEFF')).assertTrue();
      expect(csv.includes('word,ipa,ipaUs,pos,meaning,meaningCn,example')).assertTrue();
    });

    it('escapes_commas_and_quotes', 0, () => {
      const csv = toCsv([entry('book', 'a set of pages, with "quotes"', '书，书本', '')]);
      expect(csv.includes('"a set of pages, with ""quotes"""')).assertTrue();
      // 全角逗号不是分隔符，不需要加引号
      expect(csv.includes('书，书本')).assertTrue();
    });

    it('parses_quoted_fields', 0, () => {
      const rows = parseCsv('word,meaning\nbook,"a set of pages, with ""quotes"""\n');
      expect(rows.length).assertEqual(2);
      expect(rows[1][0]).assertEqual('book');
      expect(rows[1][1]).assertEqual('a set of pages, with "quotes"');
    });

    it('parses_multiline_and_crlf', 0, () => {
      const rows = parseCsv('a,b\r\n"line1\nline2",c\r\n');
      expect(rows.length).assertEqual(2);
      expect(rows[1][0]).assertEqual('line1\nline2');
      expect(rows[1][1]).assertEqual('c');
    });

    it('strips_bom_and_detects_header', 0, () => {
      const rows = parseCsv('\uFEFFword,ipa\ncat,/kæt/\n');
      expect(isHeaderRow(rows[0])).assertTrue();
      expect(isHeaderRow(rows[1])).assertFalse();
      expect(cellValue(rows[1], 1)).assertEqual('/kæt/');
    });

    it('round_trips_entries', 0, () => {
      const rows = parseCsv(toCsv([entry('make', 'to create, or "build"', '制作', 'Make a cake.')]));
      expect(rows.length).assertEqual(2);
      expect(cellValue(rows[1], 0)).assertEqual('make');
      expect(cellValue(rows[1], 4)).assertEqual('to create, or "build"');
      expect(cellValue(rows[1], 5)).assertEqual('制作');
      expect(cellValue(rows[1], 6)).assertEqual('Make a cake.');
    });

    it('returns_empty_for_missing_columns', 0, () => {
      const rows = parseCsv('cat\n');
      expect(cellValue(rows[0], 3)).assertEqual('');
    });
  });
}

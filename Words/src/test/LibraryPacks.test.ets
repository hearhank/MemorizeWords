import { describe, it, expect } from '@ohos/hypium';
import { Library, Unit } from '../main/ets/model/Models';
import {
  FIRST_PACK_ID,
  LibraryPack,
  PackUnit,
  libraryFromPack,
  libraryNameOf,
  packFileName
} from '../main/ets/logic/LibraryPacks';

function unitOf(title: string, count: number, prefix: string): PackUnit {
  const words: string[] = [];
  for (let i = 0; i < count; i++) {
    words.push(`${prefix}${i}`);
  }
  return { title: title, words: words };
}

function packOf(): LibraryPack {
  const units: PackUnit[] = [];
  for (let i = 1; i <= 10; i++) {
    units.push(unitOf(`Unit ${i}`, 100, `w${i}_`));
  }
  return { id: FIRST_PACK_ID, nameEn: 'Level 1 · Basics', nameZh: '第 1 级 · 入门', units: units };
}

export default function libraryPacksTest() {
  describe('libraryPacks', () => {
    it('pack_file_name_maps_id_to_rawfile', 0, () => {
      expect(packFileName('level-01')).assertEqual('library_01.json');
      expect(packFileName('level-10')).assertEqual('library_10.json');
    });

    it('library_name_follows_language_and_falls_back_to_id', 0, () => {
      const pack = packOf();
      expect(libraryNameOf(pack, false)).assertEqual('Level 1 · Basics');
      expect(libraryNameOf(pack, true)).assertEqual('第 1 级 · 入门');
      const bare: LibraryPack = { id: 'level-09', nameEn: '', nameZh: '', units: [] };
      expect(libraryNameOf(bare, true)).assertEqual('level-09');
    });

    it('library_keeps_every_unit_and_word', 0, () => {
      const library: Library = libraryFromPack(packOf(), 'u1', 'lib1', false);
      expect(library.id).assertEqual('lib1');
      expect(library.userId).assertEqual('u1');
      expect(library.name).assertEqual('Level 1 · Basics');
      expect(library.units.length).assertEqual(10);
      let total = 0;
      for (const unit of library.units) {
        total += unit.words.length;
        expect(unit.words.length).assertEqual(100);
        expect(unit.id.length > 0).assertTrue();
      }
      expect(total).assertEqual(1000);
    });

    it('unit_titles_are_preserved', 0, () => {
      const library: Library = libraryFromPack(packOf(), 'u1', 'lib1', true);
      expect(library.units[0].title).assertEqual('Unit 1');
      expect(library.units[9].title).assertEqual('Unit 10');
    });

    it('empty_units_are_dropped', 0, () => {
      const units: PackUnit[] = [
        { title: 'Unit 1', words: ['a', 'b'] },
        { title: 'Unit 2', words: [] }
      ];
      const pack: LibraryPack = { id: 'level-02', nameEn: 'L2', nameZh: '第 2 级', units: units };
      const library: Library = libraryFromPack(pack, 'u1', 'lib2', false);
      expect(library.units.length).assertEqual(1);
      expect(library.units[0].words.length).assertEqual(2);
    });

    it('library_does_not_alias_the_pack_arrays', 0, () => {
      const pack = packOf();
      const library: Library = libraryFromPack(pack, 'u1', 'lib1', false);
      library.units[0].words.push('extra');
      expect(pack.units[0].words.length).assertEqual(100);
    });
  });
}

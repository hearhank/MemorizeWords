import { describe, expect, it } from '@ohos/hypium';
import {
  AppState, DictEntry, Library, Unit, UserProfile, createEmptyState, defaultSettings
} from '../main/ets/model/Models';
import {
  DOMAIN_DICTIONARY, DOMAIN_SETTINGS, DOMAIN_USERS, DOMAIN_USERWORDS,
  DictionaryBundle, UserWordsBundle, applyDictionary, applyUserWords, buildManifest, domainForFile,
  domainsFromFiles, fileForDomain, mergeUserWordsIntoSystem, parseManifest, sliceDictionary, sliceSettings,
  sliceUserWords
} from '../main/ets/logic/BackupBundle';

function entry(word: string, builtin: boolean, meaningCn: string = ''): DictEntry {
  return {
    word: word, ipa: '/x/', ipaUs: '/x/', pos: 'n.', meaning: 'm', meaningCn: meaningCn,
    example: '', builtin: builtin
  };
}

function baseState(): AppState {
  const state = createEmptyState();
  state.settings = defaultSettings();
  const user: UserProfile = { id: 'c1', name: 'Test', color: '#4F7CFF', createdAt: 0 };
  state.users = [user];
  state.activeUserId = 'c1';
  state.dictionary = [entry('cat', true), entry('dog', true), entry('zebra', false, '斑马')];
  const unit: Unit = { id: 'u1', title: 'Unit 1', words: ['cat'] };
  const library: Library = { id: 'l1', userId: 'c1', name: 'Library', units: [unit] };
  state.libraries = [library];
  return state;
}

export default function backupBundleTest() {
  describe('BackupBundle', () => {
    it('slices_are_split_by_builtin_flag', 0, () => {
      const state = baseState();
      const sys: DictionaryBundle = sliceDictionary(state, 100);
      const mine: UserWordsBundle = sliceUserWords(state, 100, ['a.mp3']);
      expect(sys.entries.length).assertEqual(2);
      expect(mine.entries.length).assertEqual(1);
      expect(mine.entries[0].word).assertEqual('zebra');
      expect(mine.audio.length).assertEqual(1);
    });

    it('apply_dictionary_keeps_local_user_words', 0, () => {
      const state = baseState();
      const bundle: DictionaryBundle = {
        version: 1, exportedAt: 0, entries: [entry('apple', true), entry('pear', true)]
      };
      applyDictionary(state, bundle);
      const words: string[] = state.dictionary.map((e: DictEntry) => e.word);
      expect(words.length).assertEqual(3);
      expect(words.includes('apple')).assertTrue();
      expect(words.includes('zebra')).assertTrue();
      expect(words.includes('cat')).assertFalse();
    });

    it('apply_user_words_keeps_system_entries', 0, () => {
      const state = baseState();
      const bundle: UserWordsBundle = {
        version: 1, exportedAt: 0, entries: [entry('whale', false)],
        edits: [entry('cat', false)], cleanupDone: ['cat'], ipaReviewed: [], calibrateSkipped: [],
        mergedWords: ['dog'], frozenWords: [], specQueue: [], specSeed: 's2', audio: []
      };
      applyUserWords(state, bundle);
      const words: string[] = state.dictionary.map((e: DictEntry) => e.word);
      expect(words.includes('cat')).assertTrue();
      expect(words.includes('dog')).assertTrue();
      expect(words.includes('whale')).assertTrue();
      expect(words.includes('zebra')).assertFalse();
      expect(state.dictionaryEdits.length).assertEqual(1);
      expect(state.specSeed).assertEqual('s2');
      expect(state.mergedWords.length).assertEqual(1);
      expect(state.mergedWords.includes('dog')).assertTrue();
    });

    it('merge_folds_edits_into_system_entries', 0, () => {
      const state = baseState();
      const edit: DictEntry = {
        word: 'cat', ipa: '/kæt/', ipaUs: '/kæt/', pos: 'n.', meaning: 'fixed', meaningCn: '猫科',
        example: '', builtin: false, origin: 'cat'
      };
      state.dictionaryEdits = [edit];
      mergeUserWordsIntoSystem(state);
      const cat = state.dictionary.find((e: DictEntry) => e.word === 'cat');
      expect(cat === undefined).assertFalse();
      expect(cat?.meaningCn).assertEqual('猫科');
      expect(cat?.builtin).assertTrue();
      expect(state.dictionaryEdits.length).assertEqual(0);
      // 合并过的词打上标记：校准页不再要求比对
      expect(state.mergedWords.includes('cat')).assertTrue();
      expect(state.mergedWords.length).assertEqual(1);
      // 用户新增的词保留，且仍是用户词
      const zebra = state.dictionary.find((e: DictEntry) => e.word === 'zebra');
      expect(zebra?.builtin).assertFalse();
    });

    it('domains_detected_from_archive_files', 0, () => {
      const domains: string[] = domainsFromFiles([
        'manifest.json', 'dictionary.json', 'audio/a.mp3', 'settings.json'
      ]);
      expect(domains.length).assertEqual(2);
      expect(domains.includes(DOMAIN_DICTIONARY)).assertTrue();
      expect(domains.includes(DOMAIN_SETTINGS)).assertTrue();
      expect(domains.includes(DOMAIN_USERS)).assertFalse();
      expect(domains.includes(DOMAIN_USERWORDS)).assertFalse();
    });

    it('file_names_round_trip', 0, () => {
      expect(domainForFile(fileForDomain(DOMAIN_USERWORDS))).assertEqual(DOMAIN_USERWORDS);
      expect(domainForFile(fileForDomain(DOMAIN_USERS))).assertEqual(DOMAIN_USERS);
      expect(domainForFile('unknown.json')).assertEqual('');
    });

    it('manifest_rejects_foreign_files', 0, () => {
      const manifest = buildManifest([DOMAIN_DICTIONARY, DOMAIN_USERS], 500);
      const parsed = parseManifest(JSON.stringify(manifest));
      expect(parsed === null).assertFalse();
      expect(parsed?.domains.length).assertEqual(2);
      expect(parseManifest('{"app":"other","domains":[]}') === null).assertTrue();
      expect(parseManifest('not json') === null).assertTrue();
    });

    it('settings_bundle_carries_config_and_messages', 0, () => {
      const state = baseState();
      state.settings.uiLanguage = 'zh';
      const bundle = sliceSettings(state, 700);
      expect(bundle.exportedAt).assertEqual(700);
      expect(bundle.settings.uiLanguage).assertEqual('zh');
      expect(bundle.settings.cardFollowUiLanguage).assertTrue();
    });
  });
}

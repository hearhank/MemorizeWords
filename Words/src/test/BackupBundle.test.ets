import { describe, expect, it } from '@ohos/hypium';
import {
  AppState, DayState, DictEntry, ItemState, Library, RoundLog, Unit, UserProfile, createEmptyState,
  defaultSettings
} from '../main/ets/model/Models';
import {
  DOMAIN_SETTINGS, DOMAIN_USERS, DOMAIN_USERWORDS,
  SettingsBundle, UserBundle, UserWordsBundle, UsersBundle, applySettings, applyUserBundle, applyUsers,
  applyUserWords, buildManifest, cleanUserFileName, domainForFile, domainsFromFiles, isUserFilePath,
  mergeUserWordsIntoSystem, parseManifest, sliceSettings, sliceUser, sliceUserWords, userNameOfFile
} from '../main/ets/logic/BackupBundle';

function entry(word: string, builtin: boolean, meaningCn: string = ''): DictEntry {
  return {
    word: word, ipa: '/x/', ipaUs: '/x/', pos: 'n.', meaning: 'm', meaningCn: meaningCn,
    example: '', builtin: builtin
  };
}

function profile(id: string, name: string): UserProfile {
  return { id: id, name: name, color: '#4F7CFF', createdAt: 0, newWordsPerDay: 7, ttsRate: 1.2 };
}

function item(userId: string, word: string): ItemState {
  return {
    userId: userId, wordKey: word, passDays: 1, lastPassDay: '2026-01-01', showCount: 2, lastAt: 5,
    createdDay: '2026-01-01', errorCount: 0, correctStreak: 1, correctCount: 3, wrongStreak: 0
  };
}

function dayState(userId: string, date: string): DayState {
  return {
    key: `${userId}|${date}`, userId: userId, date: date, sessions: 1, rounds: 1, studyRounds: 1,
    newIntroduced: 2, phonemes: ['a'], phonemesShown: ['a'], phonemesSettled: 0,
    poolWords: ['cat'], poolPhonemes: ['a'], poolReady: 1
  };
}

function roundLog(userId: string, startedAt: number): RoundLog {
  return { id: `${userId}|${startedAt}`, userId: userId, startedAt: startedAt, items: [] };
}

function baseState(): AppState {
  const state = createEmptyState();
  state.settings = defaultSettings();
  state.users = [profile('c1', 'Test')];
  state.activeUserId = 'c1';
  state.parentPin = '1234';
  state.dictionary = [entry('cat', true), entry('dog', true), entry('zebra', false, '斑马')];
  const unit: Unit = { id: 'u1', title: 'Unit 1', words: ['cat'] };
  const library: Library = { id: 'l1', userId: 'c1', name: 'Library', units: [unit] };
  state.libraries = [library];
  state.itemStates = [item('c1', 'cat')];
  state.days = [dayState('c1', '2026-01-01')];
  state.roundLogs = [roundLog('c1', 1000)];
  return state;
}

// 备份文件写出去再读回来：还原拿到的一定是全新的对象，不能和本地数据共享引用
function roundTrip(bundle: UserBundle): UserBundle {
  return JSON.parse(JSON.stringify(bundle)) as UserBundle;
}

export default function backupBundleTest() {
  describe('BackupBundle', () => {
    // 音频不再备份：用户词库只切词条与标记
    it('user_words_slice_keeps_only_user_entries', 0, () => {
      const state = baseState();
      const mine: UserWordsBundle = sliceUserWords(state, 100);
      expect(mine.entries.length).assertEqual(1);
      expect(mine.entries[0].word).assertEqual('zebra');
      expect(mine.exportedAt).assertEqual(100);
    });

    it('apply_user_words_keeps_system_entries', 0, () => {
      const state = baseState();
      const bundle: UserWordsBundle = {
        version: 1, exportedAt: 0, entries: [entry('whale', false)],
        edits: [entry('cat', false)], cleanupDone: ['cat'], ipaReviewed: [], calibrateSkipped: [],
        mergedWords: ['dog'], frozenWords: [], specQueue: [], specSeed: 's2'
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
      // 副本留在覆盖层：内置词条不入库，清掉就会在下次启动时被随包数据覆盖回去
      expect(state.dictionaryEdits.length).assertEqual(1);
      expect(state.mergedWords.includes('cat')).assertTrue();
      expect(state.mergedWords.includes('zebra')).assertTrue();
      expect(state.mergedWords.length).assertEqual(2);
      const zebra = state.dictionary.find((e: DictEntry) => e.word === 'zebra');
      expect(zebra?.builtin).assertFalse();
    });

    // 系统词库不再进备份，只剩三个域
    it('domains_detected_from_archive_files', 0, () => {
      const domains: string[] = domainsFromFiles([
        'manifest.json', 'userwords.json', 'users/Test.json', 'settings.json'
      ]);
      expect(domains.length).assertEqual(3);
      expect(domains.includes(DOMAIN_USERWORDS)).assertTrue();
      expect(domains.includes(DOMAIN_USERS)).assertTrue();
      expect(domains.includes(DOMAIN_SETTINGS)).assertTrue();
      // 老备份里的单文件用户信息仍然认得出
      expect(domainsFromFiles(['users.json']).includes(DOMAIN_USERS)).assertTrue();
      expect(domainsFromFiles(['dictionary.json']).length).assertEqual(0);
      // zip 里有顶层目录时按文件名比对，不能因为路径前缀认不出来
      expect(domainsFromFiles(['memorize/userwords.json']).includes(DOMAIN_USERWORDS)).assertTrue();
      expect(domainsFromFiles(['memorize/users/Ann.json']).includes(DOMAIN_USERS)).assertTrue();
    });

    it('user_files_are_named_after_the_user', 0, () => {
      expect(isUserFilePath('users/Ann.json')).assertTrue();
      expect(isUserFilePath('users.json')).assertFalse();
      expect(userNameOfFile('out/users/Ann.json')).assertEqual('Ann');
      // 文件名里不能出现路径分隔符与控制字符
      expect(cleanUserFileName('  a/b:c*?  ')).assertEqual('a_b_c__');
      expect(cleanUserFileName('   ')).assertEqual('user');
    });

    it('file_names_round_trip', 0, () => {
      expect(domainForFile('userwords.json')).assertEqual(DOMAIN_USERWORDS);
      expect(domainForFile('users.json')).assertEqual(DOMAIN_USERS);
      expect(domainForFile('unknown.json')).assertEqual('');
    });

    it('manifest_rejects_foreign_files', 0, () => {
      const manifest = buildManifest([DOMAIN_USERS, DOMAIN_USERWORDS], 500);
      const parsed = parseManifest(JSON.stringify(manifest));
      expect(parsed === null).assertFalse();
      expect(parsed?.domains.length).assertEqual(2);
      expect(parseManifest('{"app":"other","domains":[]}') === null).assertTrue();
      expect(parseManifest('not json') === null).assertTrue();
    });

    it('settings_bundle_carries_config_and_current_user', 0, () => {
      const state = baseState();
      state.settings.uiLanguage = 'zh';
      const bundle = sliceSettings(state, 700);
      expect(bundle.exportedAt).assertEqual(700);
      expect(bundle.settings.uiLanguage).assertEqual('zh');
      expect(bundle.activeUserId).assertEqual('c1');
      // 密码不进备份：文件会被导出到用户自选位置，明文密码跟着走就是泄露
      expect(bundle.parentPin).assertEqual('');
      // 老备份没有这两项：不能把本地的当前用户和家长密码清掉
      const legacy: SettingsBundle = {
        version: 1, exportedAt: 0, settings: defaultSettings(), messages: [], milestones: []
      };
      applySettings(state, legacy);
      expect(state.activeUserId).assertEqual('c1');
      expect(state.parentPin).assertEqual('1234');
      // 备份里密码被置空时，还原不能把本地密码抹掉
      applySettings(state, bundle);
      expect(state.parentPin).assertEqual('1234');
    });

    // 一个用户一个文件：只切这个用户的数据
    it('slice_user_keeps_only_that_learner', 0, () => {
      const state = baseState();
      state.users.push(profile('c2', 'Other'));
      state.itemStates.push(item('c2', 'dog'));
      state.days.push(dayState('c2', '2026-01-01'));
      const bundle: UserBundle = sliceUser(state, state.users[0], 300);
      expect(bundle.user.id).assertEqual('c1');
      expect(bundle.user.newWordsPerDay).assertEqual(7);
      expect(bundle.libraries.length).assertEqual(1);
      expect(bundle.itemStates.length).assertEqual(1);
      expect(bundle.itemStates[0].wordKey).assertEqual('cat');
      expect(bundle.days.length).assertEqual(1);
      expect(bundle.roundLogs.length).assertEqual(1);
    });

    // 同名用户就地覆盖：沿用本地 id，主键里的 userId 一起改写
    it('apply_user_bundle_overwrites_same_name', 0, () => {
      const state = baseState();
      const incoming: UserBundle = roundTrip(sliceUser(state, state.users[0], 300));
      incoming.user.id = 'other-device-id';
      incoming.user.name = 'Test';
      incoming.user.newWordsPerDay = 3;
      incoming.days = [dayState('other-device-id', '2026-02-02')];
      incoming.roundLogs = [roundLog('other-device-id', 2000)];
      state.itemStates.push(item('c1', 'stale'));
      const id = applyUserBundle(state, incoming);
      expect(id).assertEqual('c1');
      expect(state.users.length).assertEqual(1);
      expect(state.users[0].newWordsPerDay).assertEqual(3);
      // 本人的旧数据先整体清掉，不会与备份里的行混在一起
      expect(state.itemStates.length).assertEqual(1);
      expect(state.itemStates[0].wordKey).assertEqual('cat');
      expect(state.days.length).assertEqual(1);
      expect(state.days[0].key).assertEqual('c1|2026-02-02');
      expect(state.roundLogs.length).assertEqual(1);
      expect(state.roundLogs[0].id).assertEqual('c1|2000');
    });

    // 没有同名用户就新建；id 撞车时换一个，别的用户的数据不受影响
    it('apply_user_bundle_adds_unknown_learner', 0, () => {
      const state = baseState();
      const incoming: UserBundle = roundTrip(sliceUser(state, state.users[0], 300));
      incoming.user.name = 'Newcomer';
      const id = applyUserBundle(state, incoming);
      expect(id).assertEqual('c1-2');
      expect(state.users.length).assertEqual(2);
      expect(state.users[1].name).assertEqual('Newcomer');
      expect(state.users[1].id).assertEqual('c1-2');
      // 老用户的行原样保留
      expect(state.itemStates.length).assertEqual(2);
      expect(state.itemStates[0].userId).assertEqual('c1');
      expect(state.itemStates[1].userId).assertEqual('c1-2');
      expect(state.days[1].key).assertEqual('c1-2|2026-01-01');
    });

    // 老备份的单文件用户信息仍能整份覆盖
    it('legacy_users_bundle_still_applies', 0, () => {
      const state = baseState();
      const legacy: UsersBundle = {
        version: 1, exportedAt: 0, users: [profile('c9', 'Legacy')], activeUserId: 'c9', parentPin: '9999',
        libraries: [], itemStates: [item('c9', 'whale')], typeScores: [], graduatedWords: [],
        phonemeStates: [], dayScores: [], days: [], consolidation: [], roundLogs: [], cursors: []
      };
      applyUsers(state, legacy);
      expect(state.users.length).assertEqual(1);
      expect(state.users[0].name).assertEqual('Legacy');
      expect(state.activeUserId).assertEqual('c9');
      expect(state.parentPin).assertEqual('9999');
      expect(state.itemStates.length).assertEqual(1);
    });
  });
}

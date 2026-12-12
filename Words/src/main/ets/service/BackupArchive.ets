import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppState, DictEntry, UserProfile } from '../model/Models';
import { audioFileName } from './WordAudioCache';
import {
  DIR_AUDIO, DOMAIN_DICTIONARY, DOMAIN_SETTINGS, DOMAIN_USERS, DOMAIN_USERWORDS,
  DictionaryBundle, FILE_DICTIONARY, FILE_MANIFEST, FILE_SETTINGS, FILE_USERS, FILE_USERWORDS,
  SettingsBundle, UserWordsBundle, UsersBundle, buildManifest, domainsFromFiles, fileForDomain,
  sliceDictionary, sliceSettings, sliceUserWords, sliceUsers
} from '../logic/BackupBundle';

const DOMAIN = 0x0000;
const TAG = 'BackupArchive';

const EXPORT_DIR = 'backup-export';
const IMPORT_DIR = 'backup-import';
const ZIP_NAME = 'memorize-backup.zip';
const AUDIO_DIR = 'word-audio';

export interface BundleArchive {
  // 压缩包里实际存在的域，用来决定导入时的可选项
  domains: string[];
  exportedAt: number;
  dictionaryText: string;
  userWordsText: string;
  usersText: string;
  settingsText: string;
  // 解压出来的音频目录，空串表示备份里没有音频
  audioDir: string;
  // 各域规模，供选择弹窗展示
  dictionaryCount: number;
  userWordCount: number;
  userCount: number;
  audioCount: number;
}

// 分区备份的打包与解包：一个 zip 里按域各存一份 json，音频放 audio/ 子目录
export class BackupArchive {
  // 生成 zip 并返回沙箱内路径；调用方负责把它交给文件选择器保存
  static async build(context: common.Context, state: AppState, domains: string[], now: number): Promise<string> {
    const work = `${context.cacheDir}/${EXPORT_DIR}`;
    BackupArchive.removeTree(work);
    fs.mkdirSync(work, true);
    BackupArchive.writeText(`${work}/${FILE_MANIFEST}`, JSON.stringify(buildManifest(domains, now)));
    if (domains.includes(DOMAIN_DICTIONARY)) {
      const bundle: DictionaryBundle = sliceDictionary(state, now);
      BackupArchive.writeText(`${work}/${FILE_DICTIONARY}`, JSON.stringify(bundle));
    }
    if (domains.includes(DOMAIN_USERS)) {
      const bundle: UsersBundle = sliceUsers(state, now);
      BackupArchive.writeText(`${work}/${FILE_USERS}`, JSON.stringify(bundle));
    }
    if (domains.includes(DOMAIN_SETTINGS)) {
      const bundle: SettingsBundle = sliceSettings(state, now);
      BackupArchive.writeText(`${work}/${FILE_SETTINGS}`, JSON.stringify(bundle));
    }
    if (domains.includes(DOMAIN_USERWORDS)) {
      const audio = BackupArchive.audioFiles(context, state);
      const bundle: UserWordsBundle = sliceUserWords(state, now, audio);
      BackupArchive.writeText(`${work}/${FILE_USERWORDS}`, JSON.stringify(bundle));
      BackupArchive.copyAudio(context, work, audio);
    }
    const zipPath = `${context.cacheDir}/${ZIP_NAME}`;
    BackupArchive.removeFile(zipPath);
    const options: zlib.Options = {};
    await zlib.compressFile(work, zipPath, options);
    return zipPath;
  }

  // 把选择器给出的 zip 解到缓存目录并读回各域文本
  static async read(context: common.Context, uri: string): Promise<BundleArchive | null> {
    const base = `${context.cacheDir}/${IMPORT_DIR}`;
    BackupArchive.removeTree(base);
    const outDir = `${base}/out`;
    fs.mkdirSync(outDir, true);
    const zipPath = `${base}/${ZIP_NAME}`;
    try {
      const src = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const dst = fs.openSync(zipPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.copyFileSync(src.fd, dst.fd);
      fs.closeSync(src);
      fs.closeSync(dst);
      const options: zlib.Options = {};
      await zlib.decompressFile(zipPath, outDir, options);
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'unpack failed: %{public}d %{public}s', err.code, err.message);
      return null;
    }
    const files = BackupArchive.collectFiles(outDir, '');
    const names = files.map((rel: string) => BackupArchive.baseName(rel));
    const domains = domainsFromFiles(names);
    if (domains.length === 0) {
      return null;
    }
    const archive: BundleArchive = {
      domains: domains,
      exportedAt: 0,
      dictionaryText: BackupArchive.pickText(outDir, files, FILE_DICTIONARY),
      userWordsText: BackupArchive.pickText(outDir, files, FILE_USERWORDS),
      usersText: BackupArchive.pickText(outDir, files, FILE_USERS),
      settingsText: BackupArchive.pickText(outDir, files, FILE_SETTINGS),
      audioDir: BackupArchive.pickDir(outDir, files, `${DIR_AUDIO}/`),
      dictionaryCount: 0,
      userWordCount: 0,
      userCount: 0,
      audioCount: 0
    };
    archive.dictionaryCount = BackupArchive.countOf(archive.dictionaryText, 'entries');
    archive.userWordCount = BackupArchive.countOf(archive.userWordsText, 'entries');
    archive.userCount = BackupArchive.countOf(archive.usersText, 'users');
    archive.audioCount = BackupArchive.countOf(archive.userWordsText, 'audio');
    const manifestRel = BackupArchive.findRel(files, FILE_MANIFEST);
    if (manifestRel.length > 0) {
      try {
        const raw = JSON.parse(BackupArchive.readText(`${outDir}/${manifestRel}`)) as BundleManifestLike;
        archive.exportedAt = raw.exportedAt === undefined ? 0 : raw.exportedAt;
      } catch (error) {
        archive.exportedAt = 0;
      }
    }
    return archive;
  }

  // 把备份里的音频补进本机录音目录，同名覆盖
  static importAudio(context: common.Context, archive: BundleArchive): number {
    if (archive.audioDir.length === 0) {
      return 0;
    }
    const target = `${context.filesDir}/${AUDIO_DIR}`;
    try {
      if (!fs.accessSync(target)) {
        fs.mkdirSync(target, true);
      }
    } catch (error) {
      try {
        fs.mkdirSync(target, true);
      } catch (inner) {
        return 0;
      }
    }
    let count = 0;
    let names: string[] = [];
    try {
      names = fs.listFileSync(archive.audioDir);
    } catch (error) {
      return 0;
    }
    for (const name of names) {
      try {
        fs.copyFileSync(`${archive.audioDir}/${name}`, `${target}/${name}`);
        count += 1;
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'audio copy skipped: %{public}s', name);
      }
    }
    return count;
  }

  static clearCache(context: common.Context): void {
    BackupArchive.removeTree(`${context.cacheDir}/${EXPORT_DIR}`);
    BackupArchive.removeTree(`${context.cacheDir}/${IMPORT_DIR}`);
    BackupArchive.removeFile(`${context.cacheDir}/${ZIP_NAME}`);
  }

  // 本机已下载的发音文件清单。只认能对应到词条的文件：
  // 文件名就是单词本身，旧版哈希命名的残留文件不会被导出
  private static audioFiles(context: common.Context, state: AppState): string[] {
    let existing: string[] = [];
    try {
      existing = fs.listFileSync(`${context.filesDir}/${AUDIO_DIR}`);
    } catch (error) {
      return [];
    }
    const present = new Set<string>(existing);
    const out: string[] = [];
    for (const entry of state.dictionary) {
      // 录音按口音分开存：两个口音各算一个文件名
      for (const accent of ['uk', 'us']) {
        const name = audioFileName(entry.word, accent);
        if (name.length > 0 && present.has(name) && !out.includes(name)) {
          out.push(name);
        }
      }
    }
    return out;
  }

  private static copyAudio(context: common.Context, work: string, audio: string[]): void {
    if (audio.length === 0) {
      return;
    }
    const dir = `${work}/${DIR_AUDIO}`;
    fs.mkdirSync(dir, true);
    for (const name of audio) {
      try {
        fs.copyFileSync(`${context.filesDir}/${AUDIO_DIR}/${name}`, `${dir}/${name}`);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'audio export skipped: %{public}s', name);
      }
    }
  }

  private static writeText(path: string, text: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    fs.writeSync(file.fd, text);
    fs.closeSync(file);
  }

  private static readText(path: string): string {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    const stat = fs.statSync(file.fd);
    const buffer = new ArrayBuffer(stat.size);
    fs.readSync(file.fd, buffer);
    fs.closeSync(file);
    const decoder = util.TextDecoder.create('utf-8');
    return decoder.decodeToString(new Uint8Array(buffer));
  }

  // 解压后 zip 内的层级由系统决定，统一按相对路径查找，不假设根目录结构
  private static collectFiles(root: string, prefix: string): string[] {
    const out: string[] = [];
    let names: string[] = [];
    try {
      names = fs.listFileSync(prefix.length === 0 ? root : `${root}/${prefix}`);
    } catch (error) {
      return out;
    }
    for (const name of names) {
      const rel = prefix.length === 0 ? name : `${prefix}/${name}`;
      let isDir = false;
      try {
        isDir = fs.statSync(`${root}/${rel}`).isDirectory();
      } catch (error) {
        isDir = false;
      }
      if (isDir) {
        const inner = BackupArchive.collectFiles(root, rel);
        for (const one of inner) {
          out.push(one);
        }
        continue;
      }
      out.push(rel);
    }
    return out;
  }

  private static baseName(rel: string): string {
    const at = rel.lastIndexOf('/');
    return at < 0 ? rel : rel.substring(at + 1);
  }

  private static findRel(files: string[], name: string): string {
    for (const rel of files) {
      if (BackupArchive.baseName(rel) === name) {
        return rel;
      }
    }
    return '';
  }

  private static pickText(root: string, files: string[], name: string): string {
    const rel = BackupArchive.findRel(files, name);
    if (rel.length === 0) {
      return '';
    }
    try {
      return BackupArchive.readText(`${root}/${rel}`);
    } catch (error) {
      return '';
    }
  }

  private static pickDir(root: string, files: string[], marker: string): string {
    for (const rel of files) {
      if (rel.indexOf(marker) >= 0) {
        const dir = rel.substring(0, rel.lastIndexOf('/'));
        return `${root}/${dir}`;
      }
    }
    return '';
  }

  private static countOf(text: string, key: string): number {
    if (text.length === 0) {
      return 0;
    }
    try {
      const holder = JSON.parse(text) as CountHolder;
      if (key === 'users') {
        return holder.users === undefined ? 0 : holder.users.length;
      }
      if (key === 'audio') {
        return holder.audio === undefined ? 0 : holder.audio.length;
      }
      return holder.entries === undefined ? 0 : holder.entries.length;
    } catch (error) {
      return 0;
    }
  }

  private static removeFile(path: string): void {
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'remove file skipped: %{public}s', path);
    }
  }

  private static removeTree(path: string): void {
    try {
      if (fs.accessSync(path)) {
        fs.rmdirSync(path);
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'remove dir skipped: %{public}s', path);
    }
  }
}

interface CountHolder {
  entries?: DictEntry[];
  users?: UserProfile[];
  audio?: string[];
}

interface BundleManifestLike {
  exportedAt?: number;
}

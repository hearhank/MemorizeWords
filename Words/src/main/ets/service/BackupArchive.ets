import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppState, UserProfile } from '../model/Models';
import {
  DIR_USER_FILES, DOMAIN_SETTINGS, DOMAIN_USERS, DOMAIN_USERWORDS,
  FILE_MANIFEST, FILE_SETTINGS, FILE_USERS, FILE_USERWORDS,
  SettingsBundle, UserBundle, UserWordsBundle, buildManifest, cleanUserFileName, domainsFromFiles,
  isUserFilePath, sliceSettings, sliceUser, sliceUserWords, userNameOfFile
} from '../logic/BackupBundle';

const DOMAIN = 0x0000;
const TAG = 'BackupArchive';

const EXPORT_DIR = 'backup-export';
const IMPORT_DIR = 'backup-import';
const ZIP_NAME = 'memorize-backup.zip';

// 备份里的一个用户文件：name 是用户名（就是 zip 内的文件名），text 是文件内容
export interface UserFile {
  name: string;
  text: string;
}

export interface BundleArchive {
  // 压缩包里实际存在的域，用来决定导入时的可选项
  domains: string[];
  exportedAt: number;
  userWordsText: string;
  // 每个用户一个文件，按用户名对应到本地用户
  userFiles: UserFile[];
  // 旧版单文件的用户信息，新备份里为空
  usersText: string;
  settingsText: string;
  // 各域规模，供选择弹窗展示
  userWordCount: number;
  userCount: number;
}

// 分区备份的打包与解包：一个 zip 里按域各存一份 json，用户按用户名各存一个文件。
// 系统词库（随包词条）与已下载音频不参与备份与还原。
export class BackupArchive {
  // 生成 zip 并返回沙箱内路径；调用方负责把它交给文件选择器保存
  static async build(context: common.Context, state: AppState, domains: string[], now: number): Promise<string> {
    const work = `${context.cacheDir}/${EXPORT_DIR}`;
    BackupArchive.removeTree(work);
    fs.mkdirSync(work, true);
    BackupArchive.writeText(`${work}/${FILE_MANIFEST}`, JSON.stringify(buildManifest(domains, now)));
    if (domains.includes(DOMAIN_USERWORDS)) {
      const bundle: UserWordsBundle = sliceUserWords(state, now);
      BackupArchive.writeText(`${work}/${FILE_USERWORDS}`, JSON.stringify(bundle));
    }
    if (domains.includes(DOMAIN_USERS)) {
      BackupArchive.writeUsers(context, work, state, now);
    }
    if (domains.includes(DOMAIN_SETTINGS)) {
      const bundle: SettingsBundle = sliceSettings(state, now);
      BackupArchive.writeText(`${work}/${FILE_SETTINGS}`, JSON.stringify(bundle));
    }
    const zipPath = `${context.cacheDir}/${ZIP_NAME}`;
    BackupArchive.removeFile(zipPath);
    const options: zlib.Options = {};
    await zlib.compressFile(work, zipPath, options);
    return zipPath;
  }

  // 每个用户一个文件，文件名就是用户名；重名的后一个加序号，避免互相覆盖
  private static writeUsers(context: common.Context, work: string, state: AppState, now: number): void {
    const dir = `${work}/${DIR_USER_FILES}`;
    fs.mkdirSync(dir, true);
    const used: Set<string> = new Set<string>();
    for (const user of state.users) {
      const bundle: UserBundle = sliceUser(state, user, now);
      let base = cleanUserFileName(user.name);
      let name = base;
      let n = 2;
      while (used.has(name)) {
        name = `${base}-${n}`;
        n += 1;
      }
      used.add(name);
      BackupArchive.writeText(`${dir}/${name}.json`, JSON.stringify(bundle));
    }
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
    const domains = domainsFromFiles(files);
    if (domains.length === 0) {
      return null;
    }
    const archive: BundleArchive = {
      domains: domains,
      exportedAt: 0,
      userWordsText: BackupArchive.pickText(outDir, files, FILE_USERWORDS),
      userFiles: BackupArchive.pickUsers(outDir, files),
      usersText: BackupArchive.pickText(outDir, files, FILE_USERS),
      settingsText: BackupArchive.pickText(outDir, files, FILE_SETTINGS),
      userWordCount: 0,
      userCount: 0
    };
    archive.userWordCount = BackupArchive.countOf(archive.userWordsText, 'entries');
    archive.userCount = archive.userFiles.length > 0
      ? archive.userFiles.length
      : BackupArchive.countOf(archive.usersText, 'users');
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

  // 读出所有按用户名命名的用户文件
  private static pickUsers(root: string, files: string[]): UserFile[] {
    const out: UserFile[] = [];
    for (const rel of files) {
      if (!isUserFilePath(rel)) {
        continue;
      }
      try {
        out.push({ name: userNameOfFile(rel), text: BackupArchive.readText(`${root}/${rel}`) });
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'user file skipped: %{public}s', rel);
      }
    }
    return out;
  }

  static clearCache(context: common.Context): void {
    BackupArchive.removeTree(`${context.cacheDir}/${EXPORT_DIR}`);
    BackupArchive.removeTree(`${context.cacheDir}/${IMPORT_DIR}`);
    BackupArchive.removeFile(`${context.cacheDir}/${ZIP_NAME}`);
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

  private static countOf(text: string, key: string): number {
    if (text.length === 0) {
      return 0;
    }
    try {
      const holder = JSON.parse(text) as CountHolder;
      if (key === 'users') {
        return holder.users === undefined ? 0 : holder.users.length;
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
  entries?: DictEntryLike[];
  users?: UserProfile[];
}

interface DictEntryLike {
  word: string;
}

interface BundleManifestLike {
  exportedAt?: number;
}

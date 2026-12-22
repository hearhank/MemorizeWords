import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'FileService';

export enum SaveResult {
  SAVED,
  CANCELLED,
  FAILED
}

export interface PickedText {
  name: string;
  text: string;
  tooLarge: boolean;
}

const MAX_TEXT_BYTES = 1024 * 1024;
const MAX_CSV_BYTES = 20 * 1024 * 1024;

export class FileService {
  static async pickText(context: common.UIAbilityContext): Promise<PickedText | null> {
    return FileService.pickWithFilters(context, ['Text files|.txt'], MAX_TEXT_BYTES);
  }

  // 分区备份是一个 zip，内部按域存 json 与音频
  static async pickArchive(context: common.UIAbilityContext): Promise<string> {
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSelectOptions = {
        maxSelectNumber: 1,
        fileSuffixFilters: ['Backup files|.zip']
      };
      const uris = await documentPicker.select(options);
      return uris.length === 0 ? '' : uris[0];
    } catch (error) {
      return '';
    }
  }

  // 把沙箱里的文件（如打包好的 zip）写到用户选择的位置
  static async saveBinary(context: common.UIAbilityContext, fileName: string,
    srcPath: string): Promise<SaveResult> {
    let src: fs.File | null = null;
    let dst: fs.File | null = null;
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSaveOptions = {
        newFileNames: [fileName]
      };
      const uris = await documentPicker.save(options);
      if (uris.length === 0) {
        return SaveResult.CANCELLED;
      }
      src = fs.openSync(srcPath, fs.OpenMode.READ_ONLY);
      dst = fs.openSync(uris[0], fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.copyFileSync(src.fd, dst.fd);
      return SaveResult.SAVED;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'saveBinary failed: %{public}d %{public}s', err.code, err.message);
      return SaveResult.FAILED;
    } finally {
      // 拷贝失败时也必须释放句柄，否则反复导出会累积 fd 泄漏
      FileService.closeQuietly(dst);
      FileService.closeQuietly(src);
    }
  }

  static async pickCsv(context: common.UIAbilityContext): Promise<PickedText | null> {
    return FileService.pickWithFilters(context, ['CSV files|.csv', 'Text files|.txt'], MAX_CSV_BYTES);
  }

  private static async pickWithFilters(context: common.UIAbilityContext, filters: string[],
    maxBytes: number = Number.MAX_SAFE_INTEGER): Promise<PickedText | null> {
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSelectOptions = {
        maxSelectNumber: 1,
        fileSuffixFilters: filters
      };
      const uris = await documentPicker.select(options);
      if (uris.length === 0) {
        return null;
      }
      const uri = uris[0];
      const name = FileService.fileName(uri);
      const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const stat = fs.statSync(file.fd);
      if (stat.size > maxBytes) {
        fs.closeSync(file);
        return { name: name, text: '', tooLarge: true };
      }
      const buffer = new ArrayBuffer(stat.size);
      fs.readSync(file.fd, buffer);
      fs.closeSync(file);
      const decoder = util.TextDecoder.create('utf-8');
      const text = decoder.decodeToString(new Uint8Array(buffer));
      return { name: name, text: text, tooLarge: false };
    } catch (error) {
      return null;
    }
  }

  static async saveText(context: common.UIAbilityContext, fileName: string, content: string): Promise<SaveResult> {
    let file: fs.File | null = null;
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSaveOptions = {
        newFileNames: [fileName]
      };
      const uris = await documentPicker.save(options);
      if (uris.length === 0) {
        return SaveResult.CANCELLED;
      }
      file = fs.openSync(uris[0], fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, content);
      return SaveResult.SAVED;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'saveText failed: %{public}d %{public}s', err.code, err.message);
      return SaveResult.FAILED;
    } finally {
      FileService.closeQuietly(file);
    }
  }

  // 关闭句柄失败不影响导出结果：这里只保证异常路径也会尝试释放
  private static closeQuietly(file: fs.File | null): void {
    if (file === null) {
      return;
    }
    try {
      fs.closeSync(file);
    } catch (error) {
    }
  }

  private static fileName(uri: string): string {
    const slash = uri.lastIndexOf('/');
    const raw = slash >= 0 ? uri.substring(slash + 1) : uri;
    try {
      return decodeURIComponent(raw);
    } catch (error) {
      return raw;
    }
  }
}

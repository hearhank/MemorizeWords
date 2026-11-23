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
const MAX_BACKUP_BYTES = 4 * 1024 * 1024;
const MAX_CSV_BYTES = 20 * 1024 * 1024;

export class FileService {
  static async pickText(context: common.UIAbilityContext): Promise<PickedText | null> {
    return FileService.pickWithFilters(context, ['Text files|.txt'], MAX_TEXT_BYTES);
  }

  static async pickBackup(context: common.UIAbilityContext): Promise<PickedText | null> {
    return FileService.pickWithFilters(context, ['Backup files|.json'], MAX_BACKUP_BYTES);
  }

  static async pickCsv(context: common.UIAbilityContext): Promise<PickedText | null> {
    return FileService.pickWithFilters(context, ['CSV files|.csv', 'Text files|.txt'], MAX_CSV_BYTES);
  }

  private static async pickWithFilters(context: common.UIAbilityContext, filters: string[],
    maxBytes: number): Promise<PickedText | null> {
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
    try {
      const documentPicker = new picker.DocumentViewPicker(context);
      const options: picker.DocumentSaveOptions = {
        newFileNames: [fileName]
      };
      const uris = await documentPicker.save(options);
      if (uris.length === 0) {
        return SaveResult.CANCELLED;
      }
      const file = fs.openSync(uris[0], fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, content);
      fs.closeSync(file);
      return SaveResult.SAVED;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'saveText failed: %{public}d %{public}s', err.code, err.message);
      return SaveResult.FAILED;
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

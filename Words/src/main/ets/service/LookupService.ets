import { http } from '@kit.NetworkKit';
import { LookupResult, lookupUrlFor, parseYoudaoJson } from '../logic/DictionaryLookup';

export class LookupService {
  // 在线查词：请求配置的地址并把结果解析成可回填的词条
  static async fetchWord(word: string, template: string): Promise<LookupResult | null> {
    if (word.trim().length === 0) {
      return null;
    }
    const request = http.createHttp();
    try {
      const response = await request.request(lookupUrlFor(template, word), {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 10000,
        header: { 'User-Agent': 'Mozilla/5.0' }
      });
      if (response.responseCode !== 200) {
        return null;
      }
      let text = '';
      if (typeof response.result === 'string') {
        text = response.result;
      } else if (response.result !== undefined && response.result !== null) {
        text = JSON.stringify(response.result);
      }
      return parseYoudaoJson(text, word);
    } catch (error) {
      return null;
    } finally {
      request.destroy();
    }
  }
}

import { http } from '@kit.NetworkKit';
import { LOOKUP_MAX_BYTES, LookupResult, lookupUrlError, lookupUrlFor, parseYoudaoJson } from '../logic/DictionaryLookup';
import { ONLINE_LOOKUP_ENABLED } from '../common/FeatureFlags';

// 在线查词总门面：能力判断与网络请求都只在这里做。
// 约束：其它模块一律通过本类访问在线查词，不要直接引用 FeatureFlags。
export class OnlineLookup {
  // 是否支持在线查词：UI 的入口显隐、逻辑层的联网与否都问这里
  static available(): boolean {
    return ONLINE_LOOKUP_ENABLED;
  }

  // 查一个词：开关关闭、参数不合法或请求失败时返回 null（调用方只做展示分支）
  // 仅允许 https + 白名单域名，响应体限制 512 KB
  static async fetch(word: string, template: string, extraHosts: string = ''): Promise<LookupResult | null> {
    if (!ONLINE_LOOKUP_ENABLED) {
      return null;
    }
    if (word.trim().length === 0) {
      return null;
    }
    if (lookupUrlError(template, extraHosts).length > 0) {
      return null;
    }
    const request = http.createHttp();
    try {
      const response = await request.request(lookupUrlFor(template, word), {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 10000,
        maxLimit: LOOKUP_MAX_BYTES,
        // 不跟随重定向，避免白名单站点 302 到任意域名
        maxRedirects: 0,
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
      if (text.length > LOOKUP_MAX_BYTES) {
        return null;
      }
      return parseYoudaoJson(text, word);
    } catch (error) {
      return null;
    } finally {
      request.destroy();
    }
  }
}

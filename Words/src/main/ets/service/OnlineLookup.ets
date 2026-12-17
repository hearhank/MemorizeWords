import { http } from '@kit.NetworkKit';
import {
  CAMBRIDGE_LOOKUP_URL, DEFAULT_LOOKUP_URL, LOOKUP_MAX_BYTES, LOOKUP_MAX_BYTES_HTML,
  LOOKUP_SOURCE_CAMBRIDGE, LOOKUP_SOURCE_YOUDAO, LookupResult, lookupSourceOf, lookupUrlError, lookupUrlFor,
  parseCambridgeHtml, parseYoudaoJson
} from '../logic/DictionaryLookup';
import { ONLINE_LOOKUP_ENABLED } from '../common/FeatureFlags';
import { isBasicOnly } from '../logic/RuntimeMode';

// 在线查词总门面：能力判断与网络请求都只在这里做。
// 约束：其它模块一律通过本类访问在线查词，不要直接引用 FeatureFlags。
export class OnlineLookup {
  // 是否支持在线查词：UI 的入口显隐、逻辑层的联网与否都问这里。
  // 未同意隐私政策时（仅本地模式）一律不可用，入口自然隐藏。
  static available(): boolean {
    return ONLINE_LOOKUP_ENABLED && !isBasicOnly();
  }

  // 查一个词：开关关闭、仅本地模式、参数不合法或请求失败时返回 null（调用方只做展示分支）
  // 来源决定 URL、解析器和响应上限；自定义来源仍按有道 JSON 解析
  // 仅允许 https + 白名单域名，剑桥域名内置放行；响应体：JSON 512 KB，HTML 2 MB
  static async fetch(word: string, source: string = LOOKUP_SOURCE_YOUDAO,
    template: string = DEFAULT_LOOKUP_URL, extraHosts: string = ''): Promise<LookupResult | null> {
    if (!ONLINE_LOOKUP_ENABLED || isBasicOnly()) {
      return null;
    }
    if (word.trim().length === 0) {
      return null;
    }
    const kind = lookupSourceOf(source);
    let url = '';
    let limit = LOOKUP_MAX_BYTES;
    if (kind === LOOKUP_SOURCE_CAMBRIDGE) {
      url = lookupUrlFor(CAMBRIDGE_LOOKUP_URL, word);
      limit = LOOKUP_MAX_BYTES_HTML;
    } else {
      if (lookupUrlError(template, extraHosts).length > 0) {
        return null;
      }
      url = lookupUrlFor(template, word);
    }
    const request = http.createHttp();
    try {
      const response = await request.request(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 10000,
        readTimeout: 10000,
        maxLimit: limit,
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
      if (text.length > limit) {
        return null;
      }
      return kind === LOOKUP_SOURCE_CAMBRIDGE ? parseCambridgeHtml(text, word) : parseYoudaoJson(text, word);
    } catch (error) {
      return null;
    } finally {
      request.destroy();
    }
  }
}

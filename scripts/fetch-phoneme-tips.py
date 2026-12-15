#!/usr/bin/env python3
"""下载 ipachart.app 的发音技巧（文字 + 口腔示意图）到应用资源。

中文页面：https://ipachart.app/zh-CN/<category>/<id>
英文页面：https://ipachart.app/<category>/<id>
图片：https://cdn.ipachart.app/images/samplesounds/im<id>-<hash>.webp

生成：
  Words/src/main/resources/rawfile/phoneme_tips/<image>.webp
  Words/src/main/ets/data/PhonemeTipData.ets
  Words/src/main/ets/data/PhonemeTipImages.ets

站点没有 tr / dr / ts / dz，ɚ 页面没有示意图；这些音标由应用内
现有的 PHONEME_TIPS 兜底，图片缺失时弹层只显示文字。

本机若直连 ipachart.app 超时，脚本会自动尝试 www.ipachart.app 解析出的
IP 并复用 SNI/Host；也可用 --ip 指定可用 IP。

用法：python scripts/fetch-phoneme-tips.py [--force] [--ip <address>]
"""

import concurrent.futures
import html
import http.client
import json
import os
import re
import socket
import ssl
import sys
import time
import urllib.request

sys.stdout.reconfigure(encoding='utf-8')

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW_DIR = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'phoneme_tips')
TIP_DATA_FILE = os.path.join(ROOT, 'Words', 'src', 'main', 'ets', 'data', 'PhonemeTipData.ets')
IMAGE_DATA_FILE = os.path.join(ROOT, 'Words', 'src', 'main', 'ets', 'data', 'PhonemeTipImages.ets')
PHONEME_DATA = os.path.join(ROOT, 'Words', 'src', 'main', 'ets', 'data', 'PhonemeData.ets')
SITE_HOST = 'ipachart.app'
SITEMAP_PATH = '/sitemap.xml'
CDN_BASE = 'https://cdn.ipachart.app/images/samplesounds/'
UA = 'Mozilla/5.0'
DETAIL_RE = re.compile(r'/zh-CN/(?:vowels|diphthongs|consonants)/\d+$')
GUIDE_HEADINGS = ('如何发这个音', 'How to make the sound')


class PinnedHTTPSConnection(http.client.HTTPSConnection):
    def __init__(self, ip, host, timeout):
        super().__init__(host, timeout=timeout, context=ssl.create_default_context())
        self._ip = ip

    def connect(self):
        sock = socket.create_connection((self._ip, self.port), self.timeout)
        self.sock = self._context.wrap_socket(sock, server_hostname=self.host)


def candidate_ips(explicit):
    ips = []
    if explicit:
        ips.append(explicit)
    for host in ('www.ipachart.app', 'ipachart.app'):
        try:
            infos = socket.getaddrinfo(host, 443, type=socket.SOCK_STREAM)
        except OSError:
            continue
        for info in infos:
            ip = info[4][0]
            if ip not in ips:
                ips.append(ip)
    return ips


class SiteClient:
    def __init__(self, ips):
        self.ips = ips
        self.good = None

    def _order(self):
        if self.good and self.good in self.ips:
            return [self.good] + [ip for ip in self.ips if ip != self.good]
        return list(self.ips)

    def get(self, path, timeout=45, retries=2):
        last = None
        for attempt in range(retries + 1):
            for ip in self._order():
                conn = None
                try:
                    conn = PinnedHTTPSConnection(ip, SITE_HOST, timeout)
                    conn.request('GET', path, headers={
                        'User-Agent': UA,
                        'Accept': 'text/html,application/xml,*/*',
                        'Accept-Encoding': 'identity',
                    })
                    resp = conn.getresponse()
                    body = resp.read()
                    if resp.status == 200:
                        self.good = ip
                        return body
                    last = 'HTTP %d via %s' % (resp.status, ip)
                except Exception as exc:
                    last = '%s via %s' % (exc, ip)
                finally:
                    if conn is not None:
                        conn.close()
            if attempt < retries:
                time.sleep(1.5)
        raise RuntimeError('request failed %s: %s' % (path, last))


def strip_tags(text):
    text = re.sub(r'<br\s*/?>', '\n', text, flags=re.I)
    text = re.sub(r'<[^>]+>', '', text)
    return html.unescape(text).strip()


def parse_sound_page(page):
    h1 = re.search(r'<h1[^>]*>(.*?)</h1>', page, re.S)
    h1_text = strip_tags(h1.group(1)) if h1 else ''
    m = re.match(r'^/([^/]+)/', h1_text)
    if not m:
        return None
    symbol = m.group(1)

    guide_html = ''
    for section in re.findall(r'<section[^>]*>(.*?)</section>', page, re.S):
        h2 = re.search(r'<h2[^>]*>(.*?)</h2>', section, re.S)
        if h2 and strip_tags(h2.group(1)) in GUIDE_HEADINGS:
            guide_html = section
            break
    if not guide_html:
        for section in re.findall(r'<section[^>]*>(.*?)</section>', page, re.S):
            if 'prose-copy' in section:
                guide_html = section
                break

    paragraphs = []
    for attrs, body in re.findall(r'<p([^>]*)>(.*?)</p>', guide_html, re.S):
        layer_match = re.search(r'data-accent-layer="(\w+)"', attrs)
        layer = layer_match.group(1) if layer_match else ''
        text = strip_tags(body)
        if text:
            paragraphs.append((layer, text))

    def joined(layers):
        return '\n'.join(text for layer, text in paragraphs if layer in layers)

    zh_uk = joined(('', 'uk'))
    zh_us = joined(('', 'us'))
    if not zh_uk:
        zh_uk = zh_us
    if not zh_us:
        zh_us = zh_uk

    images = sorted(set(re.findall(
        r'images(?:/|%2F)samplesounds(?:/|%2F)(im\d+-[0-9a-f]+\.webp)', page)))
    return {
        'symbol': symbol,
        'uk': zh_uk,
        'us': zh_us,
        'image': images[0] if images else '',
    }


def fetch_image(filename, force):
    if not filename:
        return 'none'
    path = os.path.join(RAW_DIR, filename)
    if not force and os.path.exists(path) and os.path.getsize(path) > 1024:
        return 'skipped'
    url = CDN_BASE + filename
    last = None
    for attempt in range(4):
        try:
            request = urllib.request.Request(url, headers={
                'User-Agent': UA,
                'Referer': 'https://ipachart.app/zh-CN',
            })
            with urllib.request.urlopen(request, timeout=30) as resp:
                data = resp.read()
            if len(data) < 1024:
                raise ValueError('image too small: %d bytes' % len(data))
            with open(path, 'wb') as handle:
                handle.write(data)
            return 'downloaded'
        except Exception as exc:
            last = exc
            time.sleep(1.5)
    raise RuntimeError('image download failed %s: %s' % (url, last))


def js_str(value):
    escaped = (value.replace('\\', '\\\\').replace("'", "\\'")
               .replace('\r', '\\r').replace('\n', '\\n')
               .replace('\u2028', '\\u2028').replace('\u2029', '\\u2029'))
    return "'" + escaped + "'"


def app_symbols():
    try:
        source = open(PHONEME_DATA, encoding='utf-8').read()
        block = re.search(r'export const PHONEMES[^=]*=\s*\[(.*?)\n\];', source, re.S).group(1)
        return re.findall(r"\{ symbol: '([^']+)'", block)
    except Exception:
        return []


def main():
    force = '--force' in sys.argv
    explicit_ip = ''
    if '--ip' in sys.argv:
        index = sys.argv.index('--ip')
        if index + 1 < len(sys.argv):
            explicit_ip = sys.argv[index + 1]

    ips = candidate_ips(explicit_ip)
    if not ips:
        print('no ipachart.app address resolved')
        return 1
    print('site ip candidates: %s' % ', '.join(ips))
    client = SiteClient(ips)

    sitemap = client.get(SITEMAP_PATH).decode('utf-8', 'replace')
    paths = sorted(set(re.findall(r'<loc>https://ipachart\.app(/zh-CN/[^<]+)</loc>', sitemap)))
    paths = [p for p in paths if DETAIL_RE.search(p)]
    print('detail pages: %d' % len(paths))
    if not paths:
        return 1

    jobs = []
    for path in paths:
        jobs.append((path, 'zh'))
        jobs.append((path.replace('/zh-CN', '', 1), 'en'))

    pages = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        future_map = {
            pool.submit(client.get, path): (path, lang)
            for path, lang in jobs
        }
        for future in concurrent.futures.as_completed(future_map):
            path, lang = future_map[future]
            key = path if lang == 'zh' else path.replace('/zh-CN', '', 1)
            try:
                pages[(key, lang)] = future.result().decode('utf-8', 'replace')
            except Exception as exc:
                print('FAIL %s (%s): %s' % (path, lang, exc))
                return 1

    entries = {}
    for path in paths:
        key = path.replace('/zh-CN', '', 1)
        zh = parse_sound_page(pages[(path, 'zh')])
        en = parse_sound_page(pages[(key, 'en')])
        if not zh or not en:
            print('parse failed: %s' % path)
            return 1
        if zh['symbol'] != en['symbol']:
            print('symbol mismatch: %s %s != %s' % (path, zh['symbol'], en['symbol']))
            return 1
        entries[zh['symbol']] = {
            'zh_uk': zh['uk'], 'zh_us': zh['us'],
            'en_uk': en['uk'], 'en_us': en['us'],
            'image': zh['image'] or en['image'],
        }

    os.makedirs(RAW_DIR, exist_ok=True)
    image_stats = {}
    for symbol, entry in entries.items():
        if not entry['zh_uk'] or not entry['zh_us'] or not entry['en_uk'] or not entry['en_us']:
            print('empty tip text: %s' % symbol)
            return 1
        status = fetch_image(entry['image'], force)
        image_stats[status] = image_stats.get(status, 0) + 1
        if entry['image'] and status == 'downloaded':
            print('image %s -> %s' % (symbol, entry['image']))

    tip_lines = [
        '// 本表由 scripts/fetch-phoneme-tips.py 按 ipachart.app 详情页生成',
        'export const PHONEME_SITE_TIPS: string[][] = [',
    ]
    for symbol in sorted(entries):
        row = entries[symbol]
        tip_lines.append("  [%s, %s, %s, %s, %s]," % (
            js_str(symbol), js_str(row['zh_uk']), js_str(row['zh_us']),
            js_str(row['en_uk']), js_str(row['en_us'])))
    tip_lines.append('];')
    tip_lines.append('')
    with open(TIP_DATA_FILE, 'w', encoding='utf-8', newline='\n') as handle:
        handle.write('\n'.join(tip_lines))

    image_lines = [
        '// 本表由 scripts/fetch-phoneme-tips.py 按 ipachart.app 详情页生成',
        'const PHONEME_TIP_IMAGES: Record<string, Resource> = {',
    ]
    for symbol in sorted(entries):
        image = entries[symbol]['image']
        if image:
            image_lines.append("  %s: $rawfile('phoneme_tips/%s')," % (js_str(symbol), image))
    image_lines.append('};')
    image_lines.append('')
    image_lines.append('export function phonemeTipImage(symbol: string): Resource | undefined {')
    image_lines.append('  return PHONEME_TIP_IMAGES[symbol];')
    image_lines.append('}')
    image_lines.append('')
    with open(IMAGE_DATA_FILE, 'w', encoding='utf-8', newline='\n') as handle:
        handle.write('\n'.join(image_lines))

    app = app_symbols()
    missing_on_site = [symbol for symbol in app if symbol not in entries]
    no_image = [symbol for symbol in sorted(entries) if not entries[symbol]['image']]
    print('tips: %d, images: %s' % (len(entries), image_stats))
    print('app symbols: %d, missing on site: %s' % (len(app), ', '.join(missing_on_site) or '-'))
    print('no image: %s' % (', '.join(no_image) or '-'))
    print('written: %s' % os.path.relpath(TIP_DATA_FILE, ROOT))
    print('written: %s' % os.path.relpath(IMAGE_DATA_FILE, ROOT))
    return 0


if __name__ == '__main__':
    sys.exit(main())

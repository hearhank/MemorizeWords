#!/usr/bin/env python3
"""用剑桥词典（zhs 站）核对词库音标。

默认核对 ipa-changes.csv 里的变更条目；也可 --dict 全量。
只报告，不修改词库。

  python scripts/check-cambridge.py --limit 50
  python scripts/check-cambridge.py --all
"""

import argparse
import csv
import json
import os
import re
import time
import urllib.error
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from html.parser import HTMLParser

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICT = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'pep_dictionary.json')
CHANGES = os.path.join(ROOT, 'dictionary_cleanup', 'ipa-changes.csv')
OUT = os.path.join(ROOT, 'dictionary_cleanup', 'ipa-cambridge.csv')
BASE = 'https://dictionary.cambridge.org/zhs/%E8%AF%8D%E5%85%B8/%E8%8B%B1%E8%AF%AD/'
UA = ('Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0 Safari/537.36')

UK_RE = re.compile(r'class="uk dpron-i[^"]*"')
US_RE = re.compile(r'class="us dpron-i[^"]*"')


class IpaText(HTMLParser):
    """取第一段 class 含 ipa 的元素的完整文本，兼容内部的音节 span。"""

    def __init__(self):
        super().__init__()
        self.capturing = False
        self.depth = 0
        self.parts = []
        self.done = False

    def handle_starttag(self, tag, attrs):
        classes = (dict(attrs).get('class') or '').split()
        if self.done:
            return
        if self.capturing:
            self.depth += 1
            return
        if 'ipa' in classes:
            self.capturing = True
            self.depth = 1

    def handle_endtag(self, tag):
        if not self.capturing:
            return
        self.depth -= 1
        if self.depth == 0:
            self.capturing = False
            self.done = True

    def handle_data(self, data):
        if self.capturing:
            self.parts.append(data)

    def text(self):
        return ''.join(self.parts).strip()


def ipa_in(chunk):
    parser = IpaText()
    try:
        parser.feed(chunk)
    except Exception:
        return ''
    return parser.text()


def plain(ipa):
    text = re.sub(r'[/\[\]()]', '', ipa or '')
    text = text.replace('.', '')
    text = re.sub(r'[ˈˌ\s]', '', text)
    return text.replace(':', 'ː').replace('g', 'ɡ').replace('ɹ', 'r')


def loose(ipa):
    text = plain(ipa)
    for old, new in (('iː', 'i'), ('uː', 'u'), ('ɑː', 'ɑ'), ('ɔː', 'ɔ'), ('ɜː', 'ɜ')):
        text = text.replace(old, new)
    # happy 元音与短音在两家源里写法互换，比对时归一
    return text.replace('ɪ', 'i')


def fetch(word):
    url = BASE + urllib.parse.quote(word.lower())
    req = urllib.request.Request(url, headers={'User-Agent': UA, 'Accept-Language': 'zh-CN,zh;q=0.9'})
    try:
        with urllib.request.urlopen(req, timeout=25) as resp:
            html = resp.read().decode('utf-8', 'ignore')
    except urllib.error.HTTPError as exc:
        return {'uk': '', 'us': '', 'error': f'HTTP {exc.code}'}
    except Exception as exc:
        return {'uk': '', 'us': '', 'error': type(exc).__name__}
    uk = UK_RE.search(html)
    us = US_RE.search(html)
    uk_text = ''
    us_text = ''
    if uk:
        end = us.start() if us and us.start() > uk.start() else min(len(html), uk.start() + 6000)
        uk_text = ipa_in(html[uk.start():end])
    if us:
        us_text = ipa_in(html[us.start():us.start() + 6000])
    return {'uk': uk_text, 'us': us_text, 'error': ''}


def main():
    parser = argparse.ArgumentParser(description='用剑桥词典核对音标')
    parser.add_argument('--limit', type=int, default=50, help='本次最多查多少条（0 为不限）')
    parser.add_argument('--all', action='store_true', help='核对整个词库，而不是变更清单')
    parser.add_argument('--workers', type=int, default=3)
    args = parser.parse_args()

    if args.all:
        entries = json.load(open(DICT, encoding='utf-8'))
        targets = [(e.get('word'), e.get('ipa'), e.get('ipaUs')) for e in entries]
    else:
        targets = [(r['word'], r['new_uk'], r['new_us']) for r in csv.DictReader(open(CHANGES, encoding='utf-8-sig'))]
    if args.limit > 0:
        targets = targets[:args.limit]
    print(f'targets: {len(targets)}')

    results = []
    with ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        batch = []
        for word, uk, us in targets:
            batch.append((word, uk, us, pool.submit(fetch, word)))
            if len(batch) >= args.workers:
                for w, lib_uk, lib_us, future in batch:
                    results.append((w, lib_uk, lib_us, future.result()))
                batch = []
                time.sleep(0.35)
        for w, lib_uk, lib_us, future in batch:
            results.append((w, lib_uk, lib_us, future.result()))

    rows = []
    counter = {}
    for word, lib_uk, lib_us, got in results:
        cam_uk = got.get('uk', '')
        cam_us = got.get('us', '')
        if got.get('error'):
            verdict = 'error'
        elif not cam_uk:
            verdict = 'no-uk'
        elif plain(lib_uk) == plain(cam_uk):
            verdict = 'exact'
        elif loose(lib_uk) == loose(cam_uk):
            verdict = 'loose'
        else:
            verdict = 'DIFF'
        counter[verdict] = counter.get(verdict, 0) + 1
        rows.append((word, lib_uk, cam_uk, lib_us, cam_us, verdict))

    with open(OUT, 'w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['word', 'lib_uk', 'cambridge_uk', 'lib_us', 'cambridge_us', 'verdict'])
        writer.writerows(rows)

    print('verdicts:')
    for key in sorted(counter, key=lambda k: -counter[k]):
        print(f'  {key:8} {counter[key]}')
    print()
    print('DIFF samples:')
    shown = 0
    for row in rows:
        if row[5] == 'DIFF':
            print(f'  {row[0]:20} lib {row[1]:20} | cambridge {row[2]}')
            shown += 1
            if shown >= 20:
                break
    print(f'out: {OUT}')


if __name__ == '__main__':
    main()

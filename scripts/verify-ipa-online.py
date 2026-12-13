#!/usr/bin/env python3
"""用有道 jsonapi 在线核对词库里英美音标与在线值是否一致。

只核对 ipa-audit.csv 里标记为 mismatch 的词条，输出逐条对照；
在线查不到、或只给出一侧音标的，一律标 unknown，不做任何修改。

带本地缓存，可分批跑：
  python scripts/verify-ipa-online.py --limit 40
  python scripts/verify-ipa-online.py            # 跑完剩余全部
"""

import argparse
import csv
import json
import os
import re
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUDIT = os.path.join(ROOT, 'dictionary_cleanup', 'ipa-audit.csv')
CACHE = os.path.join(ROOT, 'dictionary_cleanup', '_ipa_online_cache.json')
OUT = os.path.join(ROOT, 'dictionary_cleanup', 'ipa-online-verify.csv')
API = 'https://dict.youdao.com/jsonapi?q='
UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Memorize ipa verifier'


def norm(ipa):
    if not ipa:
        return ''
    text = ipa.strip().replace('/', '').replace(':', 'ː').replace('g', 'ɡ')
    return re.sub(r'\s+', ' ', text).strip()


def query(word):
    url = API + urllib.parse.quote(word)
    req = urllib.request.Request(url, headers={'User-Agent': UA})
    with urllib.request.urlopen(req, timeout=15) as resp:
        data = json.loads(resp.read().decode('utf-8'))
    rows = (((data.get('ec') or {}).get('word')) or [])
    if not rows:
        return None
    row = rows[0]
    return {'uk': (row.get('ukphone') or '').strip(), 'us': (row.get('usphone') or '').strip()}


def load_cache():
    if os.path.exists(CACHE):
        with open(CACHE, encoding='utf-8') as f:
            return json.load(f)
    return {}


def save_cache(cache):
    with open(CACHE, 'w', encoding='utf-8') as f:
        json.dump(cache, f, ensure_ascii=False)


def status(lib, online):
    lib_n = norm(lib)
    on_n = norm(online)
    if not on_n:
        return 'unknown'
    if lib_n == on_n:
        return 'match'
    if lib_n.replace(' ', '') == on_n.replace(' ', ''):
        return 'match-space'
    return 'diff'


def main():
    parser = argparse.ArgumentParser(description='在线核对 mismatch 词条的音标')
    parser.add_argument('--limit', type=int, default=0, help='本次最多查询多少条（0 为不限）')
    parser.add_argument('--workers', type=int, default=4, help='并发数')
    parser.add_argument('--sleep', type=float, default=0.25, help='每批并发后等待秒数')
    args = parser.parse_args()

    targets = []
    with open(AUDIT, encoding='utf-8-sig') as f:
        for row in csv.DictReader(f):
            if 'mismatch' in (row.get('codes') or ''):
                targets.append((row['word'], row['ipa_uk'], row['ipa_us']))
    if not targets:
        raise SystemExit('审计报告里没有 mismatch 行，先跑 scripts/audit-ipa.py')

    cache = load_cache()
    pending = [t for t in targets if t[0].lower() not in cache]
    if args.limit > 0:
        pending = pending[:args.limit]
    print(f'mismatch: {len(targets)}  cached: {len(targets) - (len(targets) - len(pending)) - 0}  '
          f'pending-batch: {len(pending)}')

    def work(item):
        word = item[0]
        try:
            result = query(word)
        except Exception as exc:
            result = {'error': f'{type(exc).__name__}: {exc}'}
        return word.lower(), result

    done = 0
    with ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        batch = []
        for item in pending:
            batch.append(pool.submit(work, item))
            if len(batch) >= args.workers:
                for future in batch:
                    key, result = future.result()
                    cache[key] = result
                    done += 1
                batch = []
                save_cache(cache)
                time.sleep(args.sleep)
        for future in batch:
            key, result = future.result()
            cache[key] = result
            done += 1
        save_cache(cache)
    print(f'queried: {done}')

    rows = []
    counter = {}
    for word, uk, us in targets:
        online = cache.get(word.lower()) or {}
        online_uk = online.get('uk', '') if isinstance(online, dict) else ''
        online_us = online.get('us', '') if isinstance(online, dict) else ''
        uk_status = status(uk, online_uk)
        us_status = status(us, online_us)
        verdict = 'unknown'
        if 'diff' in (uk_status, us_status):
            verdict = 'diff'
        elif uk_status in ('match', 'match-space') and us_status in ('match', 'match-space'):
            verdict = 'match'
        elif 'match' in uk_status or 'match' in us_status:
            verdict = 'partial'
        rows.append((word, uk, us, online_uk, online_us, uk_status, us_status, verdict))
        counter[verdict] = counter.get(verdict, 0) + 1

    with open(OUT, 'w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['word', 'lib_uk', 'lib_us', 'online_uk', 'online_us',
                         'uk_status', 'us_status', 'verdict'])
        writer.writerows(rows)

    print(f'out: {OUT}')
    for key in sorted(counter):
        print(f'  {key:10} {counter[key]}')
    print()
    print('diff samples:')
    shown = 0
    for row in rows:
        if row[7] == 'diff':
            print(f'  {row[0]} | lib uk {row[1]} us {row[2]} | online uk {row[3]} us {row[4]}')
            shown += 1
            if shown >= 15:
                break


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""按在线核对结果修复英式字段把 ɒ 写成 ɑː 的词条。

只处理能严格确认的条目：把词库英式音标里的 ɑː 全部换成 ɒ 后，
归一序列与在线值完全一致。含多个读音（分号）或不满足该条件的都不动。

  python scripts/apply-ipa-fixes.py            # 只报告，不写文件
  python scripts/apply-ipa-fixes.py --apply    # 写入 pep_dictionary.json
"""

import argparse
import csv
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICT = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'pep_dictionary.json')
VERIFY = os.path.join(ROOT, 'dictionary_cleanup', 'ipa-online-verify.csv')
LOG = os.path.join(ROOT, 'dictionary_cleanup', 'ipa-online-fixes.csv')

SYMBOLS = [
    'tʃ', 'dʒ', 'tr', 'dr', 'ts', 'dz',
    'iː', 'ɜː', 'ɑː', 'ɔː', 'uː', 'eɪ', 'aɪ', 'ɔɪ', 'əʊ', 'aʊ', 'ɪə', 'eə', 'ʊə',
    'oʊ', 'ɝ', 'ɚ', 'ɪ', 'e', 'ɛ', 'æ', 'ɑ', 'ɒ', 'ɔ', 'u', 'ʊ', 'ʌ', 'ə', 'i', 'o',
    'p', 'b', 't', 'd', 'k', 'ɡ', 'g', 'f', 'v', 'θ', 'ð', 's', 'z', 'ʃ', 'ʒ',
    'h', 'r', 'm', 'n', 'ŋ', 'l', 'j', 'w',
]
SYMBOLS.sort(key=len, reverse=True)
LONG_BASE = {'iː': 'i', 'uː': 'u', 'ɑː': 'ɑ', 'ɔː': 'ɔ', 'ɜː': 'ɜ'}


def clean(ipa):
    text = (ipa or '').split(';')[0]
    text = re.sub(r'\([^)]*\)', '', text)
    text = re.sub(r'[ˈˌ\s/()]', '', text)
    return text.replace(':', 'ː').replace('g', 'ɡ')


def toks(ipa):
    text = clean(ipa)
    out = []
    i = 0
    while i < len(text):
        for sym in SYMBOLS:
            if text.startswith(sym, i):
                out.append(sym)
                i += len(sym)
                break
        else:
            i += 1
    return out


def loose(ipa):
    return [LONG_BASE.get(t, t) for t in toks(ipa)]


def main():
    parser = argparse.ArgumentParser(description='修复英式 ɑː → ɒ')
    parser.add_argument('--apply', action='store_true', help='写入词库')
    parser.add_argument('--extra-csv', default='', help='额外修复清单（word,old_uk,new_uk,online_uk）')
    args = parser.parse_args()

    fixes = []
    skipped = {'multi-reading': 0, 'not-confirmed': 0}
    with open(VERIFY, encoding='utf-8-sig') as f:
        for row in csv.DictReader(f):
            if row.get('uk_status') != 'diff':
                continue
            lib = row['lib_uk']
            online = row['online_uk']
            if 'ɑː' not in lib:
                continue
            if ';' in lib:
                skipped['multi-reading'] += 1
                continue
            patched = lib.replace('ɑː', 'ɒ')
            if loose(patched) == loose(online):
                fixes.append((row['word'], lib, patched, online))
            else:
                skipped['not-confirmed'] += 1

    if args.extra_csv and os.path.exists(args.extra_csv):
        seen = {item[0] for item in fixes}
        with open(args.extra_csv, encoding='utf-8-sig') as f:
            for row in csv.DictReader(f):
                word = row['word']
                if word in seen:
                    continue
                fixes.append((word, row['old_uk'], row['new_uk'], row['online_uk']))
                seen.add(word)

    print(f'confirmed: {len(fixes)}')
    print(f'skipped multi-reading: {skipped["multi-reading"]}')
    print(f'skipped not-confirmed: {skipped["not-confirmed"]}')
    for word, lib, patched, online in fixes[:20]:
        print(f'  {word:20} {lib} -> {patched}   (online {online})')

    if not args.apply:
        print('dry run, nothing written')
        return

    with open(DICT, encoding='utf-8') as f:
        lines = f.read().split('\n')

    word_line = {}
    for index, line in enumerate(lines):
        stripped = line.strip()
        if stripped.startswith('"word": '):
            word_line[stripped[len('"word": '):].rstrip(',')] = index

    applied = []
    missed = 0
    for word, lib, patched, online in fixes:
        index = word_line.get(json.dumps(word, ensure_ascii=False))
        if index is None:
            missed += 1
            continue
        line = index + 1
        ipa_key = f'"ipa": {json.dumps(lib, ensure_ascii=False)},'
        if line < len(lines) and lines[line].strip() == ipa_key:
            lines[line] = lines[line].replace(
                json.dumps(lib, ensure_ascii=False), json.dumps(patched, ensure_ascii=False))
            applied.append((word, lib, patched, online))
        else:
            missed += 1

    with open(DICT, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(lines))

    with open(DICT, encoding='utf-8') as f:
        json.load(f)

    with open(LOG, 'w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['word', 'old_uk', 'new_uk', 'online_uk'])
        writer.writerows(applied)

    print(f'applied: {len(applied)}')
    print(f'missed (old value not found): {missed}')
    print(f'log: {LOG}')


if __name__ == '__main__':
    main()

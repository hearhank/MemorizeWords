#!/usr/bin/env python3
"""导出系统词库的单词 / 短语及其英式、美式音标。

数据源是随包资产 Words/src/main/resources/rawfile/pep_dictionary.json。
输出带 BOM 的 UTF-8，Excel 直接双击即可正确显示音标，不会乱码。

用法：
  python scripts/export-ipa.py
  python scripts/export-ipa.py --out dictionary_cleanup/my-ipa.csv
  python scripts/export-ipa.py --format tsv
"""

import argparse
import csv
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICT = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'pep_dictionary.json')
DEFAULT_OUT = os.path.join(ROOT, 'dictionary_cleanup', 'ipa-export.csv')

HEADER = ['word', 'ipa_uk', 'ipa_us']
DELIMITERS = {'csv': ',', 'tsv': '\t'}


def load_entries(path):
    with open(path, encoding='utf-8') as f:
        data = json.load(f)
    if isinstance(data, dict):
        for key in ('words', 'entries'):
            if isinstance(data.get(key), list):
                return data[key]
        raise SystemExit('词库结构无法识别：顶层对象里没有 words / entries 数组')
    if not isinstance(data, list):
        raise SystemExit('词库结构无法识别：顶层应为数组')
    return data


def rows_of(entries):
    for entry in entries:
        if not isinstance(entry, dict):
            continue
        word = (entry.get('word') or '').strip()
        if not word:
            continue
        yield word, (entry.get('ipa') or '').strip(), (entry.get('ipaUs') or '').strip()


def main():
    parser = argparse.ArgumentParser(description='导出词库单词及英式 / 美式音标')
    parser.add_argument('--dict', default=DICT, help='词库 JSON 路径')
    parser.add_argument('--out', default=DEFAULT_OUT, help='输出文件路径')
    parser.add_argument('--format', choices=sorted(DELIMITERS), default='csv', help='输出格式')
    args = parser.parse_args()

    rows = list(rows_of(load_entries(args.dict)))
    if not rows:
        raise SystemExit('词库为空，未生成文件')

    out_dir = os.path.dirname(os.path.abspath(args.out))
    os.makedirs(out_dir, exist_ok=True)
    with open(args.out, 'w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f, delimiter=DELIMITERS[args.format])
        writer.writerow(HEADER)
        writer.writerows(rows)

    missing_uk = sum(1 for _, uk, _ in rows if not uk)
    missing_us = sum(1 for _, _, us in rows if not us)
    both_missing = sum(1 for _, uk, us in rows if not uk and not us)
    unique = len({word.lower() for word, _, _ in rows})

    print(f'out: {args.out}')
    print(f'entries: {len(rows)}')
    print(f'missing uk ipa: {missing_uk}')
    print(f'missing us ipa: {missing_us}')
    print(f'missing both: {both_missing}')
    print(f'duplicate names: {len(rows) - unique}')


if __name__ == '__main__':
    main()

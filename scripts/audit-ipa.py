#!/usr/bin/env python3
"""按 docs/ipa-uk-us.md 的英式（DJ）/ 美式（K.K.）对应规则，逐行校验词库音标。

两层检查：
  1. 体系检查：字段里混入另一套体系的专属符号、非法字符、结构破损、美式字段带长音符
  2. 对应检查：两侧按文档映射归一后逐音位比对（英式元音后的 r 视为美式卷舌的重复标记，
     比对时忽略），不一致的行单独列出，供人工判断是正常读音差异还是录入错误

严重度：
  error  体系混入、非法字符、结构破损
  warn   英美字段完全相同但含必须区分的音位（说明英式字段没做转换）
  info   归一后有差异（多数是 schedule / either / tomato 这类正常读音差异）、
         美式字段出现 ɪə（多表示两个音节）、音素串异常长
  ok     全部通过

用法：
  python scripts/audit-ipa.py
  python scripts/audit-ipa.py --out dictionary_cleanup/ipa-audit.csv
"""

import argparse
import csv
import json
import os
import re
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICT = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'pep_dictionary.json')
DEFAULT_OUT = os.path.join(ROOT, 'dictionary_cleanup', 'ipa-audit.csv')

SYMBOLS = [
    'tʃ', 'dʒ', 'tr', 'dr', 'ts', 'dz',
    'iː', 'ɜː', 'ɑː', 'ɔː', 'uː', 'eɪ', 'aɪ', 'ɔɪ', 'əʊ', 'aʊ', 'ɪə', 'eə', 'ʊə',
    'oʊ', 'ɝ', 'ɚ', 'ɪ', 'e', 'ɛ', 'æ', 'ɑ', 'ɒ', 'ɔ', 'u', 'ʊ', 'ʌ', 'ə', 'i', 'o',
    'p', 'b', 't', 'd', 'k', 'ɡ', 'g', 'f', 'v', 'θ', 'ð', 's', 'z', 'ʃ', 'ʒ',
    'h', 'r', 'm', 'n', 'ŋ', 'l', 'j', 'w', 'ᴜ',
]
SYMBOLS.sort(key=len, reverse=True)
LEGAL_EXTRA = set('ˈˌː ()/;,.-\'"')

DJ_ONLY = ['ɒ', 'əʊ', 'eə', 'ʊə']
KK_ONLY = ['ɝ', 'ɚ', 'oʊ']
# 英美必须区分的音位：两侧完全相同且含这些符号，说明英式字段没做转换
# 美式字段带长音符、英美完全相同：在线源（有道）也这么写，只提示不判错
DIFF_SYMBOLS = ['ɜː', 'ɑː', 'ɔː', 'uː', 'iː', 'ɒ', 'əʊ', 'eə', 'ʊə', 'ɝ', 'ɚ', 'oʊ']
ENCODING_GARBAGE = ['^', '\\', 'ʧ', 'ʤ', 'ʦ', 'ʣ', 'ʳ']
VOWELS = {'iː', 'ɜː', 'ɑː', 'ɔː', 'uː', 'eɪ', 'aɪ', 'ɔɪ', 'əʊ', 'aʊ', 'ɪə', 'eə', 'ʊə',
          'ɪ', 'e', 'æ', 'ɑ', 'ɔ', 'ʌ', 'ʊ', 'ə', 'i', 'o'}

# 与 PhonemeData.normalizeNotation 同序，但裸 i 按文档归 iː（K.K. 的 i 就是长音）
NORM_RULES = [
    (r'oʊ', 'əʊ'), (r'əu', 'əʊ'), (r'ei', 'eɪ'), (r'ai', 'aɪ'), (r'ʌɪ', 'aɪ'),
    (r'au', 'aʊ'), (r'oi', 'ɔɪ'), (r'ɔi', 'ɔɪ'), (r'ɒɪ', 'ɔɪ'), (r'ɔːɪ', 'ɔɪ'),
    (r'ɒ', 'ɑː'), (r'iə', 'iːə'), (r'i(?![:ː])', 'iː'), (r'əː', 'ɜː'),
    (r'aː', 'ɑː'), (r'ɑ(?!ː)', 'ɑː'), (r'ɛː', 'eə'), (r'ɔr', 'ɔːr'), (r'ɔ(?!ː|ɪ)', 'ɔː'),
    (r'ɑr', 'ɑːr'), (r'ou', 'aʊ'), (r'u(?![:ː])', 'uː'), (r'o(?![uʊː])', 'əʊ'),
    (r'ɛ', 'e'), (r'ɝ', 'ɜː'), (r'ɚ', 'ər'), (r'ɜ(?!ː)', 'ɜː'),
    (r'y', 'j'), (r':', 'ː'), (r'g', 'ɡ'),
]

SEVERITY = {
    'empty': 'error',
    'structure': 'error',
    'illegal-char': 'error',
    'encoding-garbage': 'error',
    'uk-has-kk': 'error',
    'us-has-dj': 'error',
    'us-long-mark': 'info',
    'same-suspect': 'info',
    'mismatch': 'info',
    'us-ɪə': 'info',
    'overlong': 'info',
    'aligned': 'ok',
    'same-ok': 'info',
    'ok': 'ok',
}
RANK = {'error': 3, 'warn': 2, 'info': 1, 'ok': 0}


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


def phoneme_tokens(ipa):
    text = re.sub(r'[\s/()]', '', ipa)
    tokens = []
    i = 0
    while i < len(text):
        for sym in SYMBOLS:
            if text.startswith(sym, i):
                tokens.append(sym)
                i += len(sym)
                break
        else:
            i += 1
    return tokens


def unknown_chars(ipa):
    bad = []
    i = 0
    while i < len(ipa):
        ch = ipa[i]
        if ch in LEGAL_EXTRA:
            i += 1
            continue
        for sym in SYMBOLS:
            if ipa.startswith(sym, i):
                i += len(sym)
                break
        else:
            bad.append(ch)
            i += 1
    return bad


def normalize(ipa):
    text = re.sub(r'[\s/()]', '', ipa)
    for pat, rep in NORM_RULES:
        text = re.sub(pat, rep, text)
    return text


def comparable(ipa):
    # 先把央元音双元音展开成美式 r 化形式，再统一去掉元音后的 r，
    # 这样 wear /weə/ 与 /wer/、here /hɪə/ 与 /hɪr/ 能落在同一比较口径
    text = normalize(ipa).replace('ɪə', 'ɪr').replace('eə', 'er').replace('ʊə', 'ʊr')
    tokens = phoneme_tokens(text)
    out = []
    for token in tokens:
        if token == 'r' and out and out[-1] in VOWELS:
            continue
        out.append(token)
    return out


def structure_broken(ipa):
    for part in ipa.split(';'):
        part = part.strip()
        if not part:
            continue
        if part.count('/') == 0:
            continue
        if part.count('/') != 2 or not part.startswith('/') or not part.endswith('/'):
            return True
    return ipa.count('(') != ipa.count(')')


def diff_text(uk, us):
    left = comparable(uk)
    right = comparable(us)
    return f'uk {" ".join(left)} > us {" ".join(right)}'


def check(word, uk, us):
    codes = []
    if not uk and not us:
        codes.append('empty')
    for ipa in (uk, us):
        if not ipa:
            continue
        if structure_broken(ipa):
            codes.append('structure')
        if any(ch in ipa for ch in ENCODING_GARBAGE):
            codes.append('encoding-garbage')
        if unknown_chars(ipa):
            codes.append('illegal-char')
    if uk and any(tok in KK_ONLY for tok in phoneme_tokens(uk)):
        codes.append('uk-has-kk')
    if us:
        us_tokens = phoneme_tokens(us)
        if any(tok in DJ_ONLY for tok in us_tokens):
            codes.append('us-has-dj')
        if 'ː' in us:
            codes.append('us-long-mark')
        if 'ɪə' in us_tokens:
            codes.append('us-ɪə')
        if len(word) >= 3 and word.isascii() and word.isalpha() and len(us_tokens) >= len(word) * 2:
            codes.append('overlong')
    if uk and us:
        if uk == us:
            if any(tok in DIFF_SYMBOLS for tok in phoneme_tokens(uk)):
                codes.append('same-suspect')
            else:
                codes.append('same-ok')
        elif comparable(uk) == comparable(us):
            codes.append('aligned')
        else:
            codes.append('mismatch')
    if not codes:
        return ['ok']
    return sorted(set(codes), key=lambda c: -RANK[SEVERITY[c]])


def main():
    parser = argparse.ArgumentParser(description='按 DJ / K.K. 对应规则校验词库音标')
    parser.add_argument('--dict', default=DICT, help='词库 JSON 路径')
    parser.add_argument('--out', default=DEFAULT_OUT, help='审计报告 CSV 路径')
    args = parser.parse_args()

    rows = []
    counter = Counter()
    patterns = Counter()
    for entry in load_entries(args.dict):
        if not isinstance(entry, dict):
            continue
        word = (entry.get('word') or '').strip()
        if not word:
            continue
        uk = (entry.get('ipa') or '').strip()
        us = (entry.get('ipaUs') or '').strip()
        codes = check(word, uk, us)
        severity = max((SEVERITY[c] for c in codes), key=lambda s: RANK[s])
        detail = diff_text(uk, us) if 'mismatch' in codes else ''
        if 'mismatch' in codes:
            patterns[detail] += 1
        rows.append((word, uk, us, severity, '|'.join(codes), detail))
        for code in codes:
            counter[code] += 1

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, 'w', encoding='utf-8-sig', newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['word', 'ipa_uk', 'ipa_us', 'severity', 'codes', 'detail'])
        writer.writerows(rows)

    levels = ['error', 'warn', 'info', 'ok']
    print(f'out: {args.out}')
    print(f'rows: {len(rows)}')
    for level in levels:
        print(f'{level}: {sum(1 for r in rows if r[3] == level)}')
    print()
    print('by code:')
    for code in sorted(counter, key=lambda c: (-RANK[SEVERITY[c]], -counter[c])):
        print(f'  {code:18} {SEVERITY[code]:5} {counter[code]}')
    print()
    print('how to read mismatch: 归一后仍不一致，多数是正常读音差异，逐条复核')
    print('top mismatch patterns:')
    for detail, count in patterns.most_common(15):
        print(f'  {count:4}  {detail}')
    print()
    print('samples:')
    for code in sorted(counter, key=lambda c: (-RANK[SEVERITY[c]], -counter[c])):
        shown = 0
        for word, uk, us, severity, codes, detail in rows:
            if code in codes.split('|'):
                print(f'  [{code}] {word} [uk {uk} | us {us}]')
                shown += 1
                if shown >= 4:
                    break


if __name__ == '__main__':
    main()

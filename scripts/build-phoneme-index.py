#!/usr/bin/env python3
"""生成音标例词索引 Words/src/main/resources/rawfile/phoneme_index.json。

索引的搬运和校验都在运行时由 logic/PhonemeIndex.ets 完成，这里只负责"粗筛"：
只要词的英式或美式音标里含该音素、且拼写命中该音标的一条常见拼写，就列为候选。
两侧都分词是必要的：运行时先按美式找例词，美式一个都没有才退英式。

粗筛故意放宽（每个拼写最多留 2x 配额），因为运行时会用
exampleMatchesUs / exampleMatchesUk / needsUsIpaReview 再做一次精确校验并按配额裁剪。
两份实现不必完全一致：偏严只会少几个例词，偏松会被运行时滤掉，都不会出错。

输入是随包资产（pep_dictionary.json + library_0N.json 分级教材词表），
其中任何一个变了都要重跑本脚本。
"""

import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAWFILE = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile')
PHONEME_DATA = os.path.join(ROOT, 'Words', 'src', 'main', 'ets', 'data', 'PhonemeData.ets')
IPA_REVIEW = os.path.join(ROOT, 'Words', 'src', 'main', 'ets', 'data', 'IpaUsReview.ets')
OUT = os.path.join(RAWFILE, 'phoneme_index.json')

PER_SPELLING_MAX = 10
# 粗筛多留一倍，运行时过滤后仍能填满配额
CANDIDATE_FACTOR = 2
# 教材层级：每 3 个级别归一档，级别低的词优先
PACKS_PER_RANK = 3

# 与 PhonemeData.normalizeNotation / normalizeIpa 同序
RULES = [
    (r'oʊ', 'əʊ'), (r'əu', 'əʊ'), (r'ei', 'eɪ'), (r'ai', 'aɪ'), (r'ʌɪ', 'aɪ'),
    (r'au', 'aʊ'), (r'oi', 'ɔɪ'), (r'ɔi', 'ɔɪ'), (r'ɒɪ', 'ɔɪ'),
    (r'iə', 'ɪə'), (r'i(?![:ː])', 'ɪ'), (r'əː', 'ɜː'), (r'aː', 'ɑː'), (r'ɑ(?!ː)', 'ɑː'),
    (r'ɛː', 'eə'), (r'ɔr', 'ɔːr'), (r'ɑr', 'ɑːr'), (r'ou', 'aʊ'),
    (r'u(?![:ː])', 'uː'), (r'o(?![uʊː])', 'əʊ'), (r'ɛ', 'e'), (r'ɝ', 'ɜː'),
    (r'ɜ(?!ː)', 'ɜː'), (r'y', 'j'), (r'ʧ', 'tʃ'), (r'ʤ', 'dʒ'),
    (r'ʦ', 'ts'), (r'ʣ', 'dz'), (r'ʳ', ''), (r'\^', 'ɡ'),
]

SYMBOL_ALIAS = {'ɛ': 'e', 'o': 'əʊ'}
VOWELS = 'aeiouy'

symbols = []
spellings_of = {}
token_symbols = []


def load_phonemes():
    text = open(PHONEME_DATA, encoding='utf-8').read()
    for sym, raw in re.findall(r"symbol: '([^']+)'.*?spellings: \[([^\]]*)\]", text):
        items = [x.strip().strip("'") for x in raw.split(',') if x.strip()]
        symbols.append(sym)
        spellings_of[sym] = items
    token_symbols.extend(sorted(set(symbols), key=len, reverse=True))


def load_suspects():
    text = open(IPA_REVIEW, encoding='utf-8').read()
    body = text[text.index('SUSPECT_ROWS'):]
    rows = re.findall(r"'([^']*\|[^']*)'", body)
    out = {}
    for row in rows:
        word, ipa = row.split('|', 1)
        out[word] = ipa
    return out


def load_ranks():
    ranks = {}
    meta = json.load(open(os.path.join(RAWFILE, 'library_packs.json'), encoding='utf-8'))
    for i, pack in enumerate(meta['packs']):
        rank = i // PACKS_PER_RANK
        tail = pack['id'].rsplit('-', 1)[-1]
        path = os.path.join(RAWFILE, 'library_%s.json' % tail)
        if not os.path.exists(path):
            continue
        data = json.load(open(path, encoding='utf-8'))
        for unit in data['units']:
            for word in unit['words']:
                ranks.setdefault(word, rank)
    return ranks


def is_index_word(word):
    if len(word) < 2 or len(word) > 20:
        return False
    if not all(97 <= ord(c) <= 122 for c in word):
        return False
    return any(c in VOWELS for c in word)


def normalize(ipa):
    text = ipa
    for pat, rep in RULES:
        text = re.sub(pat, rep, text)
    return text.replace('/', '').replace(':', 'ː').replace('g', 'ɡ')


def tokenize(text):
    out = []
    i = 0
    while i < len(text):
        for sym in token_symbols:
            if text.startswith(sym, i):
                out.append(sym)
                i += len(sym)
                break
        else:
            i += 1
    return out


def matches_spelling(word, spelling):
    if '-' not in spelling:
        return spelling in word
    at = 0
    for part in spelling.split('-'):
        found = word.find(part, at)
        if found < 0:
            return False
        at = found + len(part)
    return True


def main():
    load_phonemes()
    suspects = load_suspects()
    ranks = load_ranks()
    dictionary = json.load(open(os.path.join(RAWFILE, 'pep_dictionary.json'), encoding='utf-8'))

    limit = PER_SPELLING_MAX * CANDIDATE_FACTOR
    buckets = {sym: {sp: [] for sp in spellings_of[sym]} for sym in symbols}

    def order(word):
        return (ranks.get(word, 99), len(word), word)

    def offer(bucket, word):
        if word in bucket:
            return
        if len(bucket) >= limit:
            if order(word) >= order(bucket[-1]):
                return
            bucket.pop()
        at = len(bucket)
        for k, item in enumerate(bucket):
            if order(word) < order(item):
                at = k
                break
        bucket.insert(at, word)

    for entry in dictionary:
        word = entry['word']
        if not is_index_word(word):
            continue
        if suspects.get(word) == entry['ipaUs'].strip():
            continue
        # 两个字段都分词：运行时先查美式，美式没有时才退英式，
        # 候选池必须两侧都装，否则 ɚ / ʊə 这类只在美式出现的音永远没有例词
        present = set(tokenize(normalize(entry['ipa'])))
        present_us = set(tokenize(normalize(entry.get('ipaUs', ''))))
        # 美式把卷舌双元音写成 ʊr / ɪr / er，分词只会得到「单元音 + r」；
        # 这里补上对应音素，否则 ʊə 在索引里永远没有候选
        us_text = normalize(entry.get('ipaUs', ''))
        if 'ʊr' in us_text:
            present_us.add('ʊə')
        if 'ɪr' in us_text:
            present_us.add('ɪə')
        if 'er' in us_text:
            present_us.add('eə')
        for sym in symbols:
            target = SYMBOL_ALIAS.get(sym, sym)
            if target not in present and target not in present_us:
                continue
            for spelling in spellings_of[sym]:
                if matches_spelling(word, spelling):
                    offer(buckets[sym][spelling], word)

    rows = []
    total = 0
    for sym in symbols:
        for spelling in spellings_of[sym]:
            words = buckets[sym][spelling]
            if words:
                rows.append({'symbol': sym, 'spelling': spelling, 'words': words})
                total += len(words)

    payload = {'version': 2, 'rows': rows}
    with open(OUT, 'w', encoding='utf-8', newline='\n') as handle:
        json.dump(payload, handle, ensure_ascii=False, separators=(',', ':'))
        handle.write('\n')
    size = os.path.getsize(OUT)
    print('phonemes=%d rows=%d candidates=%d bytes=%d' % (len(symbols), len(rows), total, size))


if __name__ == '__main__':
    sys.exit(main())

#!/usr/bin/env python3
"""下载易混音对比页用到的单词录音（英音 + 美音）到 rawfile/words/。

来源链路：julebu.co/learn/phonetics 页面读单词走的是 dict.youdao.com/dictvoice，
type=1 英音、type=2 美音，无需鉴权。页面的音标单音示范走它自己的
api.julebu.co/api/audio，需要登录令牌（未登录返回 401 MISSING_TOKEN），
所以单音录音仍用 pronounceonline 那一套。

词表直接从源码解析，避免和界面上的内容漂移：
  - data/PhoneticsGuide.ets 里易混音对比的每个词对
  - data/PhonemeData.ets 里每个音标的固定例词 fallback[0]

用法：python scripts/fetch-word-audio.py [--force]
"""

import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

sys.stdout.reconfigure(encoding='utf-8')

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ETS = os.path.join(ROOT, 'Words', 'src', 'main', 'ets')
OUT_DIR = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'words')
MANIFEST = os.path.join(OUT_DIR, 'audio-words.json')
BASE = 'https://dict.youdao.com/dictvoice'
ACCENTS = {'us': '2', 'uk': '1'}


def guide_words():
    text = open(os.path.join(ETS, 'data', 'PhoneticsGuide.ets'), encoding='utf-8').read()
    words = set()
    for left, right in re.findall(r"\{\s*left:\s*'([^']+)',\s*right:\s*'([^']+)'\s*\}", text):
        words.add(left)
        words.add(right)
    return words


def phoneme_examples():
    text = open(os.path.join(ETS, 'data', 'PhonemeData.ets'), encoding='utf-8').read()
    return set(re.findall(r"fallback:\s*\['([^']+)'", text))


def fetch(word, accent, force):
    prefix = os.path.join(OUT_DIR, '%s-%s' % (word, accent))
    for ext in ('mp3', 'wav'):
        stale = '%s.%s' % (prefix, ext)
        if force and os.path.exists(stale):
            os.remove(stale)
    for ext in ('mp3', 'wav'):
        path = '%s.%s' % (prefix, ext)
        if not force and os.path.exists(path) and os.path.getsize(path) > 1024:
            return ext, os.path.getsize(path), False
    url = '%s?type=%s&audio=%s' % (BASE, ACCENTS[accent], urllib.parse.quote(word))
    request = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
    with urllib.request.urlopen(request, timeout=30) as response:
        data = response.read()
    if len(data) < 1024:
        raise RuntimeError('short payload for %s/%s: %d bytes' % (word, accent, len(data)))
    # 有道对部分词返回 WAV（RIFF）、部分返回裸 MPEG 帧（无 ID3），按真实容器命名
    if data.startswith(b'RIFF'):
        ext = 'wav'
    elif data.startswith(b'ID3') or data[0] == 0xFF:
        ext = 'mp3'
    else:
        raise RuntimeError('unknown container for %s/%s' % (word, accent))
    with open('%s.%s' % (prefix, ext), 'wb') as handle:
        handle.write(data)
    return ext, len(data), True


def main():
    force = '--force' in sys.argv
    words = sorted(w for w in (guide_words() | phoneme_examples()) if w.isalpha() and 1 < len(w) <= 20)
    os.makedirs(OUT_DIR, exist_ok=True)
    total = 0
    fetched = 0
    rows = []
    for word in words:
        entry = {'w': word, 'us': '', 'uk': ''}
        for accent in ACCENTS:
            try:
                ext, size, is_new = fetch(word, accent, force)
            except Exception as error:  # noqa: BLE001 - 单个词失败不应中断整批
                print('skip %s/%s: %s' % (word, accent, error))
                continue
            entry[accent] = '%s-%s.%s' % (word, accent, ext)
            total += size
            if is_new:
                fetched += 1
            time.sleep(0.25)
        if entry['us'] or entry['uk']:
            rows.append(entry)
    with open(MANIFEST, 'w', encoding='utf-8', newline='\n') as handle:
        json.dump(rows, handle, ensure_ascii=False, separators=(',', ':'))
        handle.write('\n')
    print('words=%d fetched=%d bytes=%d' % (len(rows), fetched, total))
    return 0


if __name__ == '__main__':
    sys.exit(main())

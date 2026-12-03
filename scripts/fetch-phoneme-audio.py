#!/usr/bin/env python3
"""下载音标读音到 Words/src/main/resources/rawfile/audio/。

来源：https://pronounceonline.com/usa-pronounce/
页面上的 46 个美式音标符号，每个符号对应 mp3/usa_pronounce/<编号>.mp3。

只下载本应用实际用到的音标。文件按站点编号命名（phoneme-<编号>.mp3），
符号到文件的映射写在 data/PhonemeData.ets 的 PHONEME_AUDIO 表里。

站点没有 tr / dr / ts / dz 四个塞擦音，这四个音已在应用里删除；
站点多出的 ɑr / ju 本应用不教，不下载。

用法：python scripts/fetch-phoneme-audio.py [--force]
"""

import os
import sys
import time
import urllib.request

sys.stdout.reconfigure(encoding='utf-8')

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'audio')
BASE = 'https://pronounceonline.com/mp3/usa_pronounce/%d.mp3'
REFERER = 'https://pronounceonline.com/usa-pronounce/'

# 站点表里没有的四个塞擦音，从 wxaiway 的音标表补：直接是静态 mp3，无需鉴权。
# 文件按音标符号命名（audio/phoneme-tr.mp3），与另一套的序号命名区分开。
WXAIWAY_BASE = 'https://wxaiway.com/ipa/audio/phoneme/%s.mp3'
WXAIWAY_REFERER = 'https://wxaiway.com/ipa/'
WXAIWAY_SYMBOLS = ['tr', 'dr', 'ts', 'dz']

# 站点编号 -> 站点符号，按 /usa-pronounce/ 页面顺序
SITE = [
    'i', 'ɪ', 'ə', 'ɛ', 'æ', 'ɑ', 'ɔ', 'u', 'ʊ', 'ʌ', 'ɝ', 'ɚ',
    'eɪ', 'oʊ', 'aɪ', 'aʊ', 'ɔɪ', 'ɪr', 'ʊr', 'ɛr', 'ɑr', 'ju',
    'p', 't', 'k', 'f', 's', 'θ', 'ʃ', 'h', 'tʃ',
    'b', 'd', 'g', 'v', 'z', 'ð', 'ʒ', 'r', 'dʒ',
    'm', 'n', 'ŋ', 'w', 'j', 'l',
]

# 应用符号 -> 站点符号；应用的 ɛ 与站点 ɛ 同音，o 与 oʊ 同音
APP_TO_SITE = {
    'iː': 'i', 'ɪ': 'ɪ', 'e': 'ɛ', 'ɛ': 'ɛ', 'æ': 'æ', 'ɑː': 'ɑ',
    'ɔː': 'ɔ', 'o': 'oʊ', 'ʊ': 'ʊ', 'uː': 'u', 'ʌ': 'ʌ', 'ə': 'ə',
    'ɚ': 'ɚ', 'ɜː': 'ɝ',
    'eɪ': 'eɪ', 'aɪ': 'aɪ', 'ɔɪ': 'ɔɪ', 'aʊ': 'aʊ', 'əʊ': 'oʊ',
    'ɪə': 'ɪr', 'eə': 'ɛr', 'ʊə': 'ʊr',
    'p': 'p', 'b': 'b', 't': 't', 'd': 'd', 'k': 'k', 'ɡ': 'g',
    'f': 'f', 'v': 'v', 's': 's', 'z': 'z', 'θ': 'θ', 'ð': 'ð',
    'ʃ': 'ʃ', 'ʒ': 'ʒ', 'h': 'h', 'tʃ': 'tʃ', 'dʒ': 'dʒ',
    'm': 'm', 'n': 'n', 'ŋ': 'ŋ', 'l': 'l', 'r': 'r', 'j': 'j', 'w': 'w',
}


def main():
    force = '--force' in sys.argv
    os.makedirs(OUT_DIR, exist_ok=True)
    index_of = {symbol: i + 1 for i, symbol in enumerate(SITE)}
    wanted = {}
    for app_symbol, site_symbol in APP_TO_SITE.items():
        number = index_of.get(site_symbol)
        if number is None:
            print('missing on site: %s (%s)' % (app_symbol, site_symbol))
            return 1
        wanted.setdefault(number, []).append(app_symbol)

    fetched = 0
    skipped = 0
    total = 0
    for number in sorted(wanted):
        path = os.path.join(OUT_DIR, 'phoneme-%02d.mp3' % number)
        if not force and os.path.exists(path) and os.path.getsize(path) > 1024:
            skipped += 1
            total += os.path.getsize(path)
            continue
        request = urllib.request.Request(BASE % number, headers={
            'User-Agent': 'Mozilla/5.0',
            'Referer': REFERER,
        })
        with urllib.request.urlopen(request, timeout=30) as response:
            data = response.read()
        if len(data) < 1024 or not data.startswith(b'ID3'):
            print('bad payload for %d (%d bytes)' % (number, len(data)))
            return 1
        with open(path, 'wb') as handle:
            handle.write(data)
        total += len(data)
        fetched += 1
        print('phoneme-%02d.mp3  %d bytes  <- %s' % (
            number, len(data), ' '.join(wanted[number])))
        time.sleep(0.4)

    for symbol in WXAIWAY_SYMBOLS:
        path = os.path.join(OUT_DIR, 'phoneme-%s.mp3' % symbol)
        if not force and os.path.exists(path) and os.path.getsize(path) > 1024:
            skipped += 1
            total += os.path.getsize(path)
            continue
        request = urllib.request.Request(WXAIWAY_BASE % symbol, headers={
            'User-Agent': 'Mozilla/5.0',
            'Referer': WXAIWAY_REFERER,
        })
        with urllib.request.urlopen(request, timeout=30) as response:
            data = response.read()
        if len(data) < 1024 or not data.startswith(b'ID3'):
            print('bad payload for %s (%d bytes)' % (symbol, len(data)))
            return 1
        with open(path, 'wb') as handle:
            handle.write(data)
        total += len(data)
        fetched += 1
        print('phoneme-%s.mp3  %d bytes' % (symbol, len(data)))
        time.sleep(0.4)

    print('files=%d fetched=%d skipped=%d bytes=%d' % (len(wanted) + len(WXAIWAY_SYMBOLS), fetched, skipped, total))
    return 0


if __name__ == '__main__':
    sys.exit(main())

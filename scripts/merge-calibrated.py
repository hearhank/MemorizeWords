#!/usr/bin/env python3
"""合并校准结果到系统词库：把 app 导出的 JSON 副本与音频清单应用回源码树。

输入（app 设置 › 数据与工具 › 词典 › 校准 › 导出）：
  1. calibrated_<level>.json   副本数组，与 rawfile/pep_dictionary.json 同结构，
                              只包含用户在当前级别下保存过的副本（dictionaryEdits）。
  2. audio_manifest_<level>.json   录音清单：[{word, path}]，path 是 app 本机路径，
                              需要先用 adb pull / 文件共享 把这些 .mp3 拉到本脚本同级的
                              audio_in/ 目录下（文件名保持原名）。

输出：
  - 合并后的 rawfile/pep_dictionary.json 直接覆盖原文件（先自动备份 .bak）
  - 音频复制到 rawfile/words/<word>-us.<ext>，并更新 rawfile/words/audio-words.json 清单

合并规则：
  - 按 normWord(word)（trim + 连续空白压成单空格 + 转小写）匹配内置词条。
  - 只覆盖 ipa / ipaUs / pos / meaning / meaningCn / example 这 6 个用户可编辑字段。
  - level / tags / collins / oxford / bnc / frq / phoneticRaw 保留内置原值。
  - 内置词典里找不到对应词条时报 warning，不静默新建（避免拼写漂移把词条翻倍）。

用法：
  python scripts/merge-calibrated.py --json path/to/calibrated_zk.json \
      --audio path/to/audio_manifest_zk.json --audio-dir path/to/audio_in
  # 加上 --dry 只打印不写盘。
"""

import argparse
import json
import os
import re
import shutil
import sys

sys.stdout.reconfigure(encoding='utf-8')

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DICT_FILE = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'pep_dictionary.json')
AUDIO_DIR = os.path.join(ROOT, 'Words', 'src', 'main', 'resources', 'rawfile', 'words')
AUDIO_MANIFEST = os.path.join(AUDIO_DIR, 'audio-words.json')

# 用户可编辑字段。其余字段（level/tags/collins/...）一律保留内置原值
EDITABLE_FIELDS = ('ipa', 'ipaUs', 'pos', 'meaning', 'meaningCn', 'example')


def norm_word(word):
    """与 Words/src/main/ets/model/Models.ets 的 normWord 保持一致：
    trim + 连续空白压成单空格 + 转小写。
    """
    return re.sub(r'\s+', ' ', word).strip().lower()


def load_json(path):
    with open(path, encoding='utf-8') as handle:
        return json.load(handle)


def write_json(path, payload, dry):
    if dry:
        print('DRY  would write %s (%d entries)' % (path, len(payload)))
        return
    if os.path.exists(path):
        shutil.copyfile(path, path + '.bak')
    # 与现有 pep_dictionary.json 保持相同缩进风格：1 空格，数组每项一行开头
    with open(path, 'w', encoding='utf-8') as handle:
        json.dump(payload, handle, ensure_ascii=False, indent=1)
        handle.write('\n')


def merge_dictionary(calibrated_path, dry):
    calibrated = load_json(calibrated_path)
    dictionary = load_json(DICT_FILE)
    by_key = {norm_word(entry['word']): entry for entry in dictionary}

    applied = 0
    missing = []
    for entry in calibrated:
        key = norm_word(entry.get('word', ''))
        if not key:
            continue
        # 优先按 calibratedFrom 匹配（用户编辑的内置原词），否则按 word 本身
        origin_key = norm_word(entry.get('calibratedFrom', '')) or key
        target = by_key.get(origin_key)
        if target is None:
            missing.append(entry.get('word', ''))
            continue
        for field in EDITABLE_FIELDS:
            if field in entry:
                target[field] = entry[field]
        # 副本里 normWord / calibratedFrom 是辅助字段，不进系统词库
        target.pop('normWord', None)
        target.pop('calibratedFrom', None)
        applied += 1

    print('dictionary: applied=%d missing=%d total=%d' % (applied, len(missing), len(dictionary)))
    if missing:
        print('  未在内置词典里找到对应词条（已跳过）：')
        for word in missing[:20]:
            print('    - %s' % word)
        if len(missing) > 20:
            print('    ... 共 %d 条' % len(missing))

    write_json(DICT_FILE, dictionary, dry)
    return applied


def detect_ext(path):
    """按文件头识别容器：RIFF → wav，ID3 / 0xFF → mp3。和 fetch-word-audio.py 同规则。"""
    with open(path, 'rb') as handle:
        head = handle.read(4)
    if head.startswith(b'RIFF'):
        return 'wav'
    if head.startswith(b'ID3') or (len(head) > 0 and head[0] == 0xFF):
        return 'mp3'
    raise RuntimeError('unknown audio container: %s' % path)


def merge_audio(manifest_path, audio_in_dir, accent, dry):
    if not os.path.exists(manifest_path):
        print('audio manifest not found, skipped: %s' % manifest_path)
        return 0
    if not os.path.isdir(audio_in_dir):
        print('audio source dir not found, skipped: %s' % audio_in_dir)
        return 0

    manifest = load_json(manifest_path)
    rows = []
    if os.path.exists(AUDIO_MANIFEST):
        rows = load_json(AUDIO_MANIFEST)
    by_word = {row['w']: row for row in rows}

    copied = 0
    missed = []
    for item in manifest:
        word = item.get('word', '').strip()
        if not word:
            continue
        # 清单里 path 是 app 本机路径，文件名是 fnv1a 哈希。用户把 .mp3 拉到 audio_in 时保持原名。
        src_name = os.path.basename(item.get('path', ''))
        src = os.path.join(audio_in_dir, src_name)
        if not os.path.exists(src):
            missed.append(word)
            continue
        ext = detect_ext(src)
        dest_name = '%s-%s.%s' % (norm_word(word), accent, ext)
        dest = os.path.join(AUDIO_DIR, dest_name)
        if dry:
            print('DRY  would copy %s -> %s' % (src, dest))
        else:
            os.makedirs(AUDIO_DIR, exist_ok=True)
            shutil.copyfile(src, dest)
        # 更新清单：保留另一口音的旧值
        row = by_word.get(word)
        if row is None:
            row = {'w': word, 'us': '', 'uk': ''}
            by_word[word] = row
            rows.append(row)
        row[accent] = dest_name
        copied += 1

    print('audio: copied=%d missed=%d accent=%s' % (copied, len(missed), accent))
    if missed:
        print('  找不到对应 .mp3 文件（请确认已把 app 录音复制到 audio_in 目录）：')
        for word in missed[:20]:
            print('    - %s' % word)

    if not dry:
        write_json(AUDIO_MANIFEST, rows, dry=False)
    return copied


def main():
    parser = argparse.ArgumentParser(description='Merge calibrated dictionary + audio into rawfile.')
    parser.add_argument('--json', required=True, help='calibrated_<level>.json from app export')
    parser.add_argument('--audio', default='', help='audio_manifest_<level>.json from app export')
    parser.add_argument('--audio-dir', default='', help='local dir holding pulled .mp3 files')
    parser.add_argument('--accent', default='us', choices=['us', 'uk'],
                        help='accent of the pulled recordings (default: us)')
    parser.add_argument('--dry', action='store_true', help='print what would change, do not write')
    args = parser.parse_args()

    if not os.path.exists(args.json):
        print('calibrated json not found: %s' % args.json)
        sys.exit(1)

    merge_dictionary(args.json, args.dry)
    if args.audio and args.audio_dir:
        merge_audio(args.audio, args.audio_dir, args.accent, args.dry)
    print('done.')


if __name__ == '__main__':
    main()

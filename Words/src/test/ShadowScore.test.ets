import { describe, expect, it } from '@ohos/hypium';
import {
  SHADOW_CODE_CLIPPED,
  SHADOW_CODE_OK,
  SHADOW_CODE_QUIET,
  SHADOW_CODE_SHORT,
  SHADOW_CODE_SILENT,
  analyzeShadow,
  expectedSpeechMs,
  parseWavPcm,
  phonemeCountForWord
} from '../main/ets/logic/ShadowScore';
import { SHADOW_FAIR, SHADOW_GOOD, SHADOW_POOR } from '../main/ets/logic/Score';

const RATE = 16000;

function silence(ms: number): Int16Array {
  return new Int16Array(Math.round(RATE * ms / 1000));
}

function tone(ms: number, amplitude: number): Int16Array {
  const count = Math.round(RATE * ms / 1000);
  const out = new Int16Array(count);
  for (let i = 0; i < count; i++) {
    out[i] = Math.round(Math.sin(2 * Math.PI * 220 * i / RATE) * amplitude * 32767);
  }
  return out;
}

function square(ms: number, amplitude: number): Int16Array {
  const count = Math.round(RATE * ms / 1000);
  const out = new Int16Array(count);
  const level = Math.round(amplitude * 32767);
  for (let i = 0; i < count; i++) {
    out[i] = i % 2 === 0 ? level : -level;
  }
  return out;
}

function joined(parts: Int16Array[]): Int16Array {
  let size = 0;
  for (const part of parts) {
    size += part.length;
  }
  const out = new Int16Array(size);
  let offset = 0;
  for (const part of parts) {
    out.set(part, offset);
    offset += part.length;
  }
  return out;
}

// 与 VoiceRecorder 写出的格式一致：44 字节标准 PCM 头 + 16bit 小端样本
function wavOf(samples: Int16Array): ArrayBuffer {
  const buffer = new ArrayBuffer(44 + samples.length * 2);
  const view = new DataView(buffer);
  const writeText = (offset: number, text: string): void => {
    for (let i = 0; i < text.length; i++) {
      view.setUint8(offset + i, text.charCodeAt(i));
    }
  };
  const dataSize = samples.length * 2;
  writeText(0, 'RIFF');
  view.setUint32(4, 36 + dataSize, true);
  writeText(8, 'WAVE');
  writeText(12, 'fmt ');
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, 1, true);
  view.setUint32(24, RATE, true);
  view.setUint32(28, RATE * 2, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  writeText(36, 'data');
  view.setUint32(40, dataSize, true);
  for (let i = 0; i < samples.length; i++) {
    view.setInt16(44 + i * 2, samples[i], true);
  }
  return buffer;
}

export default function shadowScoreTest() {
  describe('shadowScore', () => {
    it('expected_duration_follows_phoneme_count_and_clamps', 0, () => {
      expect(expectedSpeechMs(0)).assertEqual(525);
      expect(expectedSpeechMs(1)).assertEqual(350);
      expect(expectedSpeechMs(3)).assertEqual(525);
      expect(expectedSpeechMs(30)).assertEqual(1800);
    });

    it('phoneme_count_falls_back_to_syllables_without_ipa', 0, () => {
      expect(phonemeCountForWord('/ˈʌðər/', 'other') >= 2).assertTrue();
      expect(phonemeCountForWord('', 'cat')).assertEqual(2);
      expect(phonemeCountForWord('', 'banana')).assertEqual(6);
    });

    it('silence_is_unusable', 0, () => {
      const result = analyzeShadow(silence(1000), 500, true);
      expect(result.valid).assertFalse();
      expect(result.code).assertEqual(SHADOW_CODE_SILENT);
      expect(result.grade.length === 0).assertTrue();
    });

    it('thirty_millisecond_burst_is_unusable', 0, () => {
      const result = analyzeShadow(joined([silence(300), tone(30, 0.5), silence(300)]), 500, true);
      expect(result.valid).assertFalse();
      expect(result.code).assertEqual(SHADOW_CODE_SHORT);
    });

    it('quiet_recording_is_unusable', 0, () => {
      const result = analyzeShadow(joined([silence(200), tone(600, 0.004), silence(200)]), 500, true);
      expect(result.valid).assertFalse();
      expect(result.code).assertEqual(SHADOW_CODE_QUIET);
    });

    it('clipped_recording_is_unusable', 0, () => {
      const result = analyzeShadow(joined([silence(200), square(600, 1), silence(200)]), 500, true);
      expect(result.valid).assertFalse();
      expect(result.code).assertEqual(SHADOW_CODE_CLIPPED);
    });

    it('whole_word_grades_good', 0, () => {
      const result = analyzeShadow(joined([silence(200), tone(600, 0.3), silence(200)]), 550, true);
      expect(result.valid).assertTrue();
      expect(result.code).assertEqual(SHADOW_CODE_OK);
      expect(result.grade).assertEqual(SHADOW_GOOD);
    });

    it('half_spoken_word_grades_poor', 0, () => {
      const result = analyzeShadow(joined([silence(200), tone(250, 0.3), silence(200)]), 550, true);
      expect(result.valid).assertTrue();
      expect(result.grade).assertEqual(SHADOW_POOR);
    });

    it('long_pause_in_the_middle_grades_poor', 0, () => {
      const samples = joined([tone(300, 0.3), silence(1600), tone(300, 0.3), silence(200)]);
      const result = analyzeShadow(samples, 550, true);
      expect(result.valid).assertTrue();
      expect(result.grade).assertEqual(SHADOW_POOR);
    });

    it('repeated_or_stretched_speech_grades_fair', 0, () => {
      const result = analyzeShadow(joined([silence(200), tone(1200, 0.3), silence(200)]), 550, true);
      expect(result.valid).assertTrue();
      expect(result.grade).assertEqual(SHADOW_FAIR);
    });

    it('phoneme_card_gets_no_grade', 0, () => {
      const samples = joined([silence(200), tone(400, 0.3), silence(200)]);
      const result = analyzeShadow(samples, 300, false);
      expect(result.valid).assertTrue();
      expect(result.code).assertEqual(SHADOW_CODE_OK);
      expect(result.grade.length === 0).assertTrue();
    });

    it('wav_roundtrip_keeps_samples', 0, () => {
      const samples = joined([silence(100), tone(200, 0.5)]);
      const parsed = parseWavPcm(wavOf(samples));
      expect(parsed === null).assertFalse();
      if (parsed === null) {
        return;
      }
      expect(parsed.length).assertEqual(samples.length);
      let mismatches = 0;
      for (let i = 0; i < samples.length; i++) {
        if (parsed[i] !== samples[i]) {
          mismatches += 1;
        }
      }
      expect(mismatches).assertEqual(0);
    });

    it('broken_wav_returns_null', 0, () => {
      const buffer = new ArrayBuffer(64);
      const view = new DataView(buffer);
      view.setUint8(0, 78);
      expect(parseWavPcm(buffer) === null).assertTrue();
      expect(parseWavPcm(new ArrayBuffer(8)) === null).assertTrue();
    });
  });
}

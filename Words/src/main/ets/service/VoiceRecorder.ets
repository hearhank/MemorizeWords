import { audio } from '@kit.AudioKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { reportError } from '../common/ErrorReporter';

const SAMPLE_RATE: number = 16000;
const CHANNELS: number = 1;
const BITS: number = 16;

function wavHeader(dataSize: number): ArrayBuffer {
  const buffer = new ArrayBuffer(44);
  const view = new DataView(buffer);
  const writeText = (offset: number, text: string): void => {
    for (let i = 0; i < text.length; i++) {
      view.setUint8(offset + i, text.charCodeAt(i));
    }
  };
  const byteRate = SAMPLE_RATE * CHANNELS * BITS / 8;
  const blockAlign = CHANNELS * BITS / 8;
  writeText(0, 'RIFF');
  view.setUint32(4, 36 + dataSize, true);
  writeText(8, 'WAVE');
  writeText(12, 'fmt ');
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
  view.setUint16(22, CHANNELS, true);
  view.setUint32(24, SAMPLE_RATE, true);
  view.setUint32(28, byteRate, true);
  view.setUint16(32, blockAlign, true);
  view.setUint16(34, BITS, true);
  writeText(36, 'data');
  view.setUint32(40, dataSize, true);
  return buffer;
}

function concatChunks(chunks: ArrayBuffer[]): ArrayBuffer {
  let size = 0;
  for (const chunk of chunks) {
    size += chunk.byteLength;
  }
  const all = new ArrayBuffer(size);
  const target = new Uint8Array(all);
  let offset = 0;
  for (const chunk of chunks) {
    target.set(new Uint8Array(chunk), offset);
    offset += chunk.byteLength;
  }
  return all;
}

export class VoiceRecorder {
  private capturer: audio.AudioCapturer | null = null;
  private chunks: ArrayBuffer[] = [];
  private cacheDir: string = '';
  private active: boolean = false;

  isRecording(): boolean {
    return this.active;
  }

  async start(context: common.Context): Promise<void> {
    if (this.active) {
      return;
    }
    this.cacheDir = context.cacheDir;
    this.chunks = [];
    const options: audio.AudioCapturerOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      capturerInfo: {
        source: audio.SourceType.SOURCE_TYPE_MIC,
        capturerFlags: 0
      }
    };
    const capturer = await audio.createAudioCapturer(options);
    this.capturer = capturer;
    capturer.on('readData', (buffer: ArrayBuffer) => {
      if (!this.active) {
        return;
      }
      const copy = new ArrayBuffer(buffer.byteLength);
      new Uint8Array(copy).set(new Uint8Array(buffer));
      this.chunks.push(copy);
    });
    this.active = true;
    await capturer.start();
  }

  async stop(): Promise<string> {
    if (!this.active) {
      return '';
    }
    this.active = false;
    const capturer = this.capturer;
    this.capturer = null;
    if (capturer !== null) {
      try {
        await capturer.stop();
      } catch (error) {
        reportError('media', 'record-stop', `${(error as BusinessError).code}`);
      }
      try {
        await capturer.release();
      } catch (error) {
        reportError('media', 'record-release', `${(error as BusinessError).code}`);
      }
    }
    const pcm = concatChunks(this.chunks);
    this.chunks = [];
    if (pcm.byteLength === 0 || this.cacheDir.length === 0) {
      return '';
    }
    try {
      const path = `${this.cacheDir}/shadow-${Date.now()}.wav`;
      const file = fs.openSync(path,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, wavHeader(pcm.byteLength));
      fs.writeSync(file.fd, pcm);
      fs.closeSync(file.fd);
      return path;
    } catch (error) {
      reportError('media', 'record-write', `${(error as BusinessError).code}`);
      return '';
    }
  }

  async cancel(): Promise<void> {
    this.active = false;
    const capturer = this.capturer;
    this.capturer = null;
    this.chunks = [];
    if (capturer !== null) {
      try {
        await capturer.stop();
      } catch (error) {
      }
      try {
        await capturer.release();
      } catch (error) {
      }
    }
  }
}

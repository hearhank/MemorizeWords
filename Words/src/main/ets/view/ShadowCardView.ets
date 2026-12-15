import { AppStore } from '../data/AppStore';
import { DictEntry, ItemKind, accentTagOf, ipaAccentOf, ipaFor, normWord } from '../model/Models';
import { canPlayPhoneme, displayIpa, displayIpaByAccent, displayPhoneme, phonemeAccentTag, phonemeSampleWord,
  phonemeSymbolFor } from '../data/PhonemeData';
import { findEntry } from '../logic/Scheduler';
import { SHADOW_EXCELLENT, SHADOW_FAIR, SHADOW_GOOD, SHADOW_POOR, shadowDelta } from '../logic/Score';
import { AudioFacade } from '../service/AudioFacade';
import { VoicePlayer } from '../service/VoicePlayer';
import { VoiceRecorder } from '../service/VoiceRecorder';
import {
  SHADOW_CODE_OK,
  SHADOW_CODE_CLIPPED,
  SHADOW_CODE_QUIET,
  SHADOW_CODE_SHORT,
  SHADOW_CODE_SILENT,
  SHADOW_CODE_UNREADABLE,
  SCORE_PHONEME_EXPECT_MS,
  analyzeShadow,
  expectedSpeechMs,
  parseWavPcm,
  phonemeCountForWord
} from '../logic/ShadowScore';
import { AppButton, Chip, Palette } from '../common/Ui';
import { tr } from '../common/I18n';
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';

const MAX_RECORD_SECONDS: number = 10;

@Component
export struct ShadowCardView {
  store: AppStore = AppStore.get();
  @StorageProp('audioBusy') audioBusy: boolean = false;
  kind: ItemKind = ItemKind.WORD;
  itemKey: string = '';
  scored: boolean = true;
  points: number = 60;
  currentScore: number = 0;
  @Prop @Watch('onResetKey') resetKey: string = '';
  // 计分卡底部同一格：未作答显示「跳过」，作答后显示「下一个」，两者不会同时出现
  @Prop showNext: boolean = false;
  @Prop canNext: boolean = true;
  @Prop nextLabel: string = '';
  onAdvance: (grade: string) => void = () => {};
  onRated: (grade: string) => void = () => {};
  onSkip: () => void = () => {};
  onClose: () => void = () => {};

  @State recording: boolean = false;
  @State hasRecording: boolean = false;
  @State recordedPath: string = '';
  @State grade: string = '';
  @State delta: number = 0;
  @State recordMs: number = 0;
  @State error: string = '';
  @State denied: boolean = false;
  // 录音自动评分的预览结果：只展示，不落库；点四档或点「下一个」才定格
  @State autoGrade: string = '';
  @State autoCode: string = '';
  @State autoChecked: boolean = false;

  private recorder: VoiceRecorder = new VoiceRecorder();
  private timer: number = -1;

  private t(en: string, zh: string): string {
    return tr(this.store, en, zh);
  }

  aboutToAppear(): void {
    this.playModel();
  }

  aboutToDisappear(): void {
    this.cleanup();
  }

  private onResetKey(): void {
    this.cleanup();
    this.grade = '';
    this.delta = 0;
    this.error = '';
    this.denied = false;
    this.resetAuto();
    this.playModel();
  }

  private wordCard(): string {
    if (this.kind === ItemKind.PHONEME) {
      return displayPhoneme(this.itemKey);
    }
    const card = this.store.cardFor(ItemKind.WORD, this.itemKey);
    return card ? card.word : this.itemKey;
  }

  private ipaText(): string {
    if (this.kind === ItemKind.PHONEME) {
      const symbol = phonemeSymbolFor(this.itemKey, this.store.settings().ipaAccent);
      if (symbol.length === 0) {
        return '';
      }
      const tag = phonemeAccentTag(this.itemKey);
      return tag.length > 0 ? `${displayPhoneme(symbol)} ${tag}` : displayPhoneme(symbol);
    }
    const entry: DictEntry | undefined = findEntry(this.store.state, normWord(this.itemKey));
    if (entry !== undefined) {
      const accent = this.store.settings().ipaAccent;
      const shown = ipaAccentOf(entry, accent);
      const ipa = displayIpaByAccent(ipaFor(entry, accent), shown);
      if (ipa.length === 0) {
        return '';
      }
      // 音标旁标出实际显示的是英式还是美式
      return `${ipa} ${accentTagOf(shown)}`;
    }
    const card = this.store.cardFor(ItemKind.WORD, this.itemKey);
    return card ? displayIpa(card.ipa) : '';
  }

  private noteText(): string {
    if (this.kind === ItemKind.PHONEME) {
      return phonemeSampleWord(this.itemKey);
    }
    return '';
  }

  private playModel(): void {
    const context = this.getUIContext().getHostContext() as common.Context;
    AudioFacade.stopAll();
    if (this.kind === ItemKind.PHONEME) {
      if (canPlayPhoneme(this.itemKey)) {
        AudioFacade.playPhoneme(context, this.itemKey);
      } else {
        const sample = phonemeSampleWord(this.itemKey);
        if (sample.length > 0) {
          AudioFacade.playWord(context, sample, this.store.settings().ipaAccent);
        }
      }
      return;
    }
    const word = this.wordCard();
    AudioFacade.playWord(context, word, this.store.settings().ipaAccent);
  }

  private playOwn(): void {
    if (this.recordedPath.length === 0) {
      return;
    }
    VoicePlayer.get().play(this.recordedPath);
  }

  private resetAuto(): void {
    this.autoGrade = '';
    this.autoCode = '';
    this.autoChecked = false;
  }

  // 期望语音时长：单词按 IPA 音素数估；音标卡只用固定值判「有没有出声」
  private expectedMs(): number {
    if (this.kind === ItemKind.PHONEME) {
      return SCORE_PHONEME_EXPECT_MS;
    }
    const entry: DictEntry | undefined = findEntry(this.store.state, normWord(this.itemKey));
    const ipa = entry !== undefined ? ipaFor(entry, this.store.settings().ipaAccent) : '';
    return expectedSpeechMs(phonemeCountForWord(ipa, this.wordCard()));
  }

  // 录音一停就算：只出预览、不写数据；音标跟读不产档位（孤立音素本地判不出对错）
  private analyzeAuto(): void {
    this.resetAuto();
    if (this.recordedPath.length === 0) {
      return;
    }
    let samples: Int16Array | null = null;
    try {
      const file = fs.openSync(this.recordedPath, fs.OpenMode.READ_ONLY);
      const size = fs.statSync(this.recordedPath).size;
      const buffer = new ArrayBuffer(size);
      fs.readSync(file.fd, buffer);
      fs.closeSync(file.fd);
      samples = parseWavPcm(buffer);
    } catch (error) {
      samples = null;
    }
    if (samples === null) {
      this.autoChecked = true;
      this.autoCode = SHADOW_CODE_UNREADABLE;
      return;
    }
    const result = analyzeShadow(samples, this.expectedMs(), this.kind === ItemKind.WORD);
    this.autoChecked = true;
    this.autoCode = result.code;
    this.autoGrade = result.grade;
  }

  private autoInvalidText(): string {
    if (this.autoCode === SHADOW_CODE_QUIET) {
      return this.t('Recording unusable: too quiet. Try again closer to the mic.',
        '录音无效：音量太低，请靠近麦克风重录。');
    }
    if (this.autoCode === SHADOW_CODE_CLIPPED) {
      return this.t('Recording unusable: too loud or too noisy. Try again.',
        '录音无效：声音过大或环境太吵，请重录。');
    }
    if (this.autoCode === SHADOW_CODE_SHORT) {
      return this.t('Recording unusable: too short. Speak the whole word.',
        '录音无效：语音太短，请把词念完整。');
    }
    if (this.autoCode === SHADOW_CODE_SILENT) {
      return this.t('Recording unusable: no voice detected.', '录音无效：没检测到人声。');
    }
    if (this.autoCode === SHADOW_CODE_UNREADABLE) {
      return this.t('Recording unusable: cannot read the file.', '录音无效：无法读取录音文件。');
    }
    return '';
  }

  // 预览档位存在时就该出现「下一个」；点下去才把档位落库
  private nextVisible(): boolean {
    return this.showNext || this.grade.length > 0 || this.autoGrade.length > 0;
  }

  private commitGrade(): string {
    return this.grade.length > 0 ? this.grade : this.autoGrade;
  }

  private async ensurePermission(): Promise<boolean> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      const manager = abilityAccessCtrl.createAtManager();
      const result = await manager.requestPermissionsFromUser(context, ['ohos.permission.MICROPHONE']);
      return result.authResults.length > 0 && result.authResults[0] === 0;
    } catch (error) {
      return false;
    }
  }

  private async toggleRecord(): Promise<void> {
    if (this.grade.length > 0) {
      return;
    }
    if (this.recording) {
      await this.stopRecording();
      return;
    }
    this.error = '';
    this.denied = false;
    const allowed = await this.ensurePermission();
    if (!allowed) {
      this.denied = true;
      this.error = this.t('Microphone access is off. Allow it in system settings, or skip this card.',
        '麦克风权限未开启，请到系统设置里允许，或跳过这张卡。');
      return;
    }
    const context = this.getUIContext().getHostContext() as common.Context;
    AudioFacade.stopAll();
    this.removeRecording();
    try {
      await this.recorder.start(context);
      this.recording = true;
      this.recordMs = 0;
      this.hasRecording = false;
      this.grade = '';
      this.delta = 0;
      this.resetAuto();
      this.clearTimer();
      this.timer = setInterval(() => {
        this.recordMs += 100;
        if (this.recordMs >= MAX_RECORD_SECONDS * 1000) {
          this.recordMs = MAX_RECORD_SECONDS * 1000;
          this.stopRecording();
        }
      }, 100);
    } catch (error) {
      this.error = this.t('Could not start recording. Try again.', '无法开始录音，请重试。');
    }
  }

  private async stopRecording(): Promise<void> {
    this.clearTimer();
    this.recording = false;
    const path = await this.recorder.stop();
    if (path.length === 0) {
      this.error = this.t('Nothing was recorded. Try again.', '没有录到声音，请重试。');
      return;
    }
    this.recordedPath = path;
    this.hasRecording = true;
    this.analyzeAuto();
    this.playOwn();
  }

  private removeRecording(): void {
    if (this.recordedPath.length === 0) {
      return;
    }
    try {
      fs.unlinkSync(this.recordedPath);
    } catch (error) {
    }
    this.recordedPath = '';
  }

  private recordedSeconds(): string {
    return (this.recordMs / 1000).toFixed(1);
  }

  private recordProgress(): number {
    return Math.min(MAX_RECORD_SECONDS, this.recordMs / 1000);
  }

  private clearTimer(): void {
    if (this.timer !== -1) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  private canRate(): boolean {
    return this.grade.length === 0 && (this.hasRecording || !this.scored);
  }

  private rate(grade: string): void {
    if (!this.canRate()) {
      return;
    }
    AudioFacade.stopAll();
    this.grade = grade;
    this.delta = this.scored ? shadowDelta(this.points, grade) : 0;
    if (this.scored) {
      this.onRated(grade);
    }
  }

  private gradeLabel(grade: string): string {
    if (grade === SHADOW_EXCELLENT) {
      return this.t('Excellent', '优');
    }
    if (grade === SHADOW_GOOD) {
      return this.t('Good', '良');
    }
    if (grade === SHADOW_FAIR) {
      return this.t('Fair', '中');
    }
    return this.t('Poor', '差');
  }

  private nextScore(): number {
    const value = this.currentScore + this.delta;
    return Math.min(100, Math.max(-100, value));
  }

  private statusText(): string {
    if (this.recording) {
      return this.t(`Recording ${this.recordedSeconds()}s / ${MAX_RECORD_SECONDS}s`,
        `录音中 ${this.recordedSeconds()} 秒 / 最多 ${MAX_RECORD_SECONDS} 秒`);
    }
    if (this.error.length > 0) {
      return this.error;
    }
    if (this.hasRecording && this.grade.length === 0) {
      if (this.autoChecked && this.autoCode !== SHADOW_CODE_OK && this.autoCode.length > 0) {
        return this.autoInvalidText();
      }
      if (this.autoGrade.length > 0) {
        return this.t(`Auto score: ${this.gradeLabel(this.autoGrade)} · tap a grade to change it`,
          `自动评分：${this.gradeLabel(this.autoGrade)} · 点档位可修改`);
      }
      return this.t('Recorded. Tap the round button to record again.', '已录完。点中间圆形按钮可重新录音。');
    }
    if (!this.scored) {
      return this.t('Self-practice only. Nothing here is scored.', '仅自练，本次不计分。');
    }
    return '';
  }

  private statusColor(): string {
    if (this.recording || this.error.length > 0) {
      return Palette.warning;
    }
    if (this.hasRecording && this.grade.length === 0 && this.autoChecked &&
      this.autoCode !== SHADOW_CODE_OK && this.autoCode.length > 0) {
      return Palette.warning;
    }
    return Palette.sub;
  }

  private scoreText(): string {
    if (this.grade.length === 0) {
      return '';
    }
    if (!this.scored) {
      return this.t(`${this.gradeLabel(this.grade)} · not scored`,
        `${this.gradeLabel(this.grade)} · 本次不计分`);
    }
    return this.t(`${this.gradeLabel(this.grade)} · +${this.delta} · ${this.nextScore()}/100`,
      `${this.gradeLabel(this.grade)} · +${this.delta} · 当前 ${this.nextScore()} 分`);
  }

  // 与「下一个」互斥：有录音就至少有一个按钮，要么跳过、要么预览档位后的「下一个」
  private canSkip(): boolean {
    return this.scored && this.grade.length === 0 && this.autoGrade.length === 0 &&
      !this.recording && !this.showNext;
  }

  private async cleanup(): Promise<void> {
    this.clearTimer();
    this.recording = false;
    await this.recorder.cancel();
    VoicePlayer.get().stop();
    if (this.recordedPath.length > 0) {
      try {
        fs.unlinkSync(this.recordedPath);
      } catch (error) {
      }
      this.recordedPath = '';
    }
  }

  @Builder
  gradeChip(grade: string) {
    Chip({
      label: this.gradeLabel(grade),
      // 自动分的预览档位也点亮，让用户知道系统给了哪一档
      active: this.grade === grade || (this.grade.length === 0 && this.autoGrade === grade),
      onTap: () => this.rate(grade)
    })
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column({ space: 4 }) {
          // 标题/音标/例词都常驻占位：换词、换状态都不能让卡片长高或变矮
          Text(this.wordCard())
            .fontSize(34)
            .fontWeight(FontWeight.Bold)
            .fontColor(Palette.ink)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .height(84)
          Column({ space: 4 }) {
            Text(this.ipaText())
              .fontSize(15)
              .fontColor(Palette.sub)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .visibility(this.ipaText().length > 0 ? Visibility.Visible : Visibility.Hidden)
            Text(this.noteText())
              .fontSize(13)
              .fontColor(Palette.sub)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .visibility(this.noteText().length > 0 ? Visibility.Visible : Visibility.Hidden)
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .height(46)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (!this.scored) {
          Text('✕')
            .fontSize(18)
            .fontColor(Palette.sub)
            .padding(6)
            .onClick(() => {
              this.cleanup();
              this.onClose();
            })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Row({ space: 10 }) {
        Column() {
          AppButton({
            label: this.t('Hear the model', '听原音'),
            bg: Palette.primarySoft,
            fg: Palette.primary,
            buttonHeight: 44,
            onTap: () => this.playModel()
          })
        }
        .layoutWeight(1)

        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width(84)
            .height(84)
            .borderRadius(42)
            .backgroundColor(Palette.primary)
            .opacity(this.recording ? 0.18 : 0)
            .scale({ x: this.recording ? 1.22 : 1, y: this.recording ? 1.22 : 1 })
            .animation({ duration: 700, curve: Curve.EaseInOut, iterations: -1, playMode: PlayMode.Alternate })
          Circle()
            .width(84)
            .height(84)
            .fillOpacity(0)
            .stroke(Palette.primarySoft)
            .strokeWidth(6)
          Progress({ value: this.recordProgress(), total: MAX_RECORD_SECONDS, type: ProgressType.Ring })
            .width(84)
            .height(84)
            .color(Palette.primary)
            .style({ strokeWidth: 6, enableSmoothEffect: true })
          Column() {
            Image($r('app.media.ic_mic'))
              .width(26)
              .height(26)
              .fillColor(Palette.onPrimary)
          }
          .width(62)
          .height(62)
          .borderRadius(31)
          .backgroundColor(this.recording ? Palette.warning : Palette.primary)
          .justifyContent(FlexAlign.Center)
          .opacity(this.grade.length > 0 ? 0.45 : 1)
          .onClick(() => {
            this.toggleRecord();
          })
        }
        .width(84)
        .height(84)

        Column() {
          AppButton({
            label: this.t('Hear mine', '听我的'),
            bg: Palette.primarySoft,
            fg: Palette.primary,
            buttonHeight: 44,
            isEnabled: this.hasRecording,
            onTap: () => this.playOwn()
          })
        }
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 状态行常驻占位（固定两行高），只切可见性：录音开始/结束/评级时卡片高度不能变
      Text(this.statusText())
        .fontSize(12)
        .fontColor(this.statusColor())
        .width('100%')
        .height(34)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .visibility(this.statusText().length > 0 ? Visibility.Visible : Visibility.Hidden)

      Row({ space: 8 }) {
        this.gradeChip(SHADOW_EXCELLENT)
        this.gradeChip(SHADOW_GOOD)
        this.gradeChip(SHADOW_FAIR)
        this.gradeChip(SHADOW_POOR)
      }
      .width('100%')
      .enabled(this.canRate())

      // 计分行与跳过按钮只在计分卡内有意义；scored 是常量，整块不渲染不会造成抖动
      if (this.scored) {
        Text(this.scoreText())
          .fontSize(14)
          .fontColor(this.scored ? Palette.primary : Palette.sub)
          .width('100%')
          .height(20)
          .maxLines(1)
          .visibility(this.grade.length > 0 ? Visibility.Visible : Visibility.Hidden)

        // 「跳过此题」与「下一个」共用同一位：二者不会同时出现，也不会把卡片高矮换来换去
        Stack({ alignContent: Alignment.Center }) {
          Column() {
            AppButton({
              label: this.t('Skip this question', '跳过此题'),
              bg: Palette.chipBg,
              fg: Palette.sub,
              buttonHeight: 40,
              isEnabled: this.canSkip(),
              onTap: () => {
                this.cleanup();
                this.onSkip();
              }
            })
          }
          .width('100%')
          .height(40)
          .visibility(this.canSkip() ? Visibility.Visible : Visibility.Hidden)

          Column() {
            AppButton({
              label: this.nextLabel,
              isEnabled: this.canNext,
              buttonHeight: 40,
              onTap: () => this.onAdvance(this.commitGrade())
            })
          }
          .width('100%')
          .height(40)
          .visibility(this.nextVisible() ? Visibility.Visible : Visibility.Hidden)
        }
        .width('100%')
        .height(40)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Palette.surface)
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }
}

import { Palette } from '../common/Ui';
import { IpaLine } from './IpaLine';
import { WordLine } from './WordLine';
import { ScoreRing } from './ScoreRing';
import { WordKindTag } from './WordKindTag';
import { PrivacyPolicyContent } from './PrivacyPolicyContent';

@Preview({ title: 'IpaLinePreview' })
@Component
export struct IpaLinePreview {
  build() {
    Column({ space: 16 }) {
      IpaLine({ ipa: '/ˈdrɔː/', accentLabel: 'UK', usStyle: false })
      IpaLine({ ipa: '/drɔ/', accentLabel: 'US', usStyle: true })
      IpaLine({ ipa: '/ˈdrɔː/', accentLabel: 'UK', usStyle: false, expanded: true })
      IpaLine({ ipa: '/ˈkʊd; kəd/', accentLabel: 'US', usStyle: true, readingTotal: 2 })
    }
    .width('100%')
    .padding(20)
    .backgroundColor(Palette.bg)
  }
}

@Preview({ title: 'WordLinePreview' })
@Component
export struct WordLinePreview {
  build() {
    Column({ space: 20 }) {
      WordLine({ word: 'draw', ipa: '/drɔː/', symbols: ['dr', 'ɔː'], lines: 2 })
      WordLine({ word: 'draw', ipa: '/drɔ/', symbols: ['dr', 'ɔː'], expanded: true })
    }
    .width('100%')
    .padding(20)
    .backgroundColor(Palette.surface)
  }
}

@Preview({ title: 'ScoreRingPreview' })
@Component
export struct ScoreRingPreview {
  build() {
    Row({ space: 20 }) {
      ScoreRing({ score: 0 })
      ScoreRing({ score: 60 })
      ScoreRing({ score: 100, diameter: 36 })
    }
    .width('100%')
    .padding(20)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Palette.surface)
  }
}

@Preview({ title: 'WordKindTagPreview' })
@Component
export struct WordKindTagPreview {
  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        WordKindTag({ kinds: ['new'], zh: true })
        WordKindTag({ kinds: ['review'], zh: true })
        WordKindTag({ kinds: ['spot', 'review'], zh: true })
        WordKindTag({ kinds: ['recheck'], zh: true })
      }
      Row({ space: 8 }) {
        WordKindTag({ kinds: ['new'], zh: false })
        WordKindTag({ kinds: ['review'], zh: false })
        WordKindTag({ kinds: ['spot', 'review'], zh: false })
        WordKindTag({ kinds: ['recheck'], zh: false })
      }
    }
    .width('100%')
    .padding(20)
    .backgroundColor(Palette.surface)
  }
}

@Preview({ title: 'PrivacyPolicyPreview' })
@Component
export struct PrivacyPolicyPreview {
  build() {
    Scroll() {
      PrivacyPolicyContent()
    }
    .width('100%')
    .height(640)
    .padding(20)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .backgroundColor(Palette.bg)
  }
}

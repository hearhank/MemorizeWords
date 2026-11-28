// TTS 音色：gender 只有 Male / Female / 空；description 是设备给的角属性描述，可能为空
export interface TtsVoice {
  person: number;
  gender: string;
  description: string;
  installed: boolean;
}

// 女 → 男 → 未知
export function genderRank(gender: string): number {
  const value = gender.toLowerCase();
  if (value === 'female') {
    return 0;
  }
  if (value === 'male') {
    return 1;
  }
  return 2;
}

// 已安装在前 → 性别 → person 升序；不改动入参
export function sortVoices(list: TtsVoice[]): TtsVoice[] {
  const sorted = list.slice();
  sorted.sort((a: TtsVoice, b: TtsVoice) => {
    if (a.installed !== b.installed) {
      return a.installed ? -1 : 1;
    }
    const ga = genderRank(a.gender);
    const gb = genderRank(b.gender);
    if (ga !== gb) {
      return ga - gb;
    }
    return a.person - b.person;
  });
  return sorted;
}

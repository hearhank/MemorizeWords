import { describe, expect, it } from '@ohos/hypium';
import { GATE_CONFIRM, GATE_NONE, GATE_PIN, gateMode } from '../main/ets/logic/PinGate';

export default function pinGateTest() {
  describe('PinGate', () => {
    // 总开关优先于单项：家长自己用时不需要密码，也不该被确认框拦住
    it('master_switch_skips_every_gate', 0, () => {
      expect(gateMode(true, true)).assertEqual(GATE_NONE);
      expect(gateMode(false, true)).assertEqual(GATE_NONE);
    });

    it('enabled_scope_asks_for_the_pin', 0, () => {
      expect(gateMode(true, false)).assertEqual(GATE_PIN);
    });

    // 不需要密码不等于静默通过：不可逆的操作还要一次确认
    it('disabled_scope_falls_back_to_a_confirmation', 0, () => {
      expect(gateMode(false, false)).assertEqual(GATE_CONFIRM);
    });
  });
}

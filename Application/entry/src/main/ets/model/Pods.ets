// SPDX-License-Identifier: GPL-3.0-or-later
export class PodState {
  source: string = 'none';
  id: string = '';
  name: string = 'AirPods';
  model: number = 0;
  rssi: number = -100;
  seenAt: number = 0;
  // Timestamp of actual battery data, independent of other AACP settings.
  batteryAt: number = 0;
  left: number = -1;
  right: number = -1;
  caseBattery: number = -1;
  leftCharging: boolean = false;
  rightCharging: boolean = false;
  caseCharging: boolean = false;
  leftInEar: boolean = false;
  rightInEar: boolean = false;
  lid: string = '未知';
  wearKnown: boolean = false;
  single: boolean = false;
}
export class PairedPod {
  connected: boolean = false;
  id: string = '';
  name: string = '';
  // Battery reported by the HarmonyOS Bluetooth connection service. Unlike the
  // AACP battery report this is available while the system audio link is up,
  // even when the app's control channel is not connected. -1 means unknown.
  left: number = -1;
  right: number = -1;
  caseBattery: number = -1;
  leftCharging: boolean = false;
  rightCharging: boolean = false;
  caseCharging: boolean = false;
  batteryAt: number = 0;
  single: boolean = false;
}
export function modelName(model: number): string {
  switch (model) {
    case 0x0220: return 'AirPods 第 1 代';
    case 0x0f20: return 'AirPods 第 2 代';
    case 0x1320: return 'AirPods 第 3 代';
    case 0x1920: return 'AirPods 第 4 代';
    case 0x1b20: return 'AirPods 第 4 代（降噪）';
    case 0x0e20: return 'AirPods Pro';
    case 0x1420: return 'AirPods Pro 第 2 代';
    case 0x2420: return 'AirPods Pro 第 2 代 USB-C';
    case 0x2720: return 'AirPods Pro 第 3 代';
    case 0x0a20: return 'AirPods Max';
    case 0x1f20: return 'AirPods Max USB-C';
    case 0x2d20: return 'AirPods Max 第 2 代';
    case 0x3620: return 'AirPods 第 5 代';
    case 0x3020: return 'AirPods 第 5 代（无线充电盒）';
    default: return 'Apple 耳机';
  }
}
export function hasAnc(model: number): boolean {
  return [0x0e20, 0x1420, 0x2420, 0x2720, 0x1b20, 0x0a20, 0x1f20, 0x2d20, 0x3620, 0x3020].includes(model);
}
export function hasAdaptive(model: number): boolean {
  return [0x1420, 0x2420, 0x2720, 0x1b20, 0x3620, 0x3020].includes(model);
}
export function modelFromNumber(number: string): number {
  switch (number) {
    case 'A1523': case 'A1722': return 0x0220;
    case 'A2031': case 'A2032': return 0x0f20;
    case 'A2564': case 'A2565': return 0x1320;
    case 'A3050': case 'A3053': case 'A3054': return 0x1920;
    case 'A3055': case 'A3056': case 'A3057': return 0x1b20;
    case 'A2083': case 'A2084': return 0x0e20;
    case 'A2698': case 'A2699': case 'A2931': return 0x1420;
    case 'A3047': case 'A3048': case 'A3049': return 0x2420;
    case 'A3063': case 'A3064': case 'A3065': return 0x2720;
    case 'A3454': return 0x2d20;
    case 'A3531': case 'A3532': case 'A3533': return 0x3620;
    case 'A3439': case 'A3440': case 'A3441': return 0x3020;
    case 'A2096': return 0x0a20;
    case 'A3184': return 0x1f20;
    default: return 0;
  }
}

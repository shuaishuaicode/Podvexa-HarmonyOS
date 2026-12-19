// SPDX-License-Identifier: GPL-3.0-or-later
// Port of CAPod ApplePods / DualApplePods / ProximityPairing public fields.
import { PodState, modelName } from '../model/Pods';

export class Continuity {
  private static battery(n: number): number {
    return n === 15 ? -1 : Math.min(n, 10) * 10;
  }
  static decodeAdvertisement(raw: Uint8Array, id: string, rssi: number): PodState | undefined {
    // BLE AD structures: length, type, data. Never search arbitrary payload bytes.
    let offset = 0;
    while (offset < raw.length) {
      const length = raw[offset];
      if (length === 0) break;
      if (offset + length >= raw.length) return undefined;
      if (raw[offset + 1] === 0xff && length >= 4 && raw[offset + 2] === 0x4c && raw[offset + 3] === 0) {
        return Continuity.decodeManufacturer(raw.slice(offset + 4, offset + length + 1), id, rssi);
      }
      offset += length + 1;
    }
    return undefined;
  }
  static decodeManufacturer(raw: Uint8Array, id: string, rssi: number): PodState | undefined {
    let offset = 0;
    while (offset + 2 <= raw.length) {
      const type = raw[offset];
      const length = raw[offset + 1];
      if (offset + 2 + length > raw.length) return undefined;
      if (type === 7 && length === 25 && raw[offset + 2] === 1) {
        const p = raw.slice(offset + 2, offset + 2 + length);
        const pod = new PodState(); pod.source = 'broadcast';
        pod.id = id;
        pod.model = (p[1] << 8) | p[2];
        pod.name = modelName(pod.model);
        pod.rssi = rssi;
        pod.seenAt = Date.now();
        pod.batteryAt = pod.seenAt;
        const status = p[3];
        const flip = (status & 0x20) === 0;
        const flags = p[5] >> 4;
        pod.single = [0x0a20, 0x1f20, 0x2d20].includes(pod.model);
        pod.left = Continuity.battery(pod.single || !flip ? p[4] & 15 : p[4] >> 4);
        pod.right = pod.single ? -1 : Continuity.battery(flip ? p[4] & 15 : p[4] >> 4);
        pod.caseBattery = pod.single ? -1 : Continuity.battery(p[5] & 15);
        pod.leftCharging = (flags & (pod.single || !flip ? 1 : 2)) !== 0;
        pod.rightCharging = !pod.single && (flags & (flip ? 1 : 2)) !== 0;
        pod.caseCharging = !pod.single && (flags & 4) !== 0;
        const inCase = (status & 0x40) !== 0;
        const earFlip = flip !== inCase;
        pod.wearKnown = true;
        pod.leftInEar = pod.single ? (pod.model === 0x2d20 ? (status & 0x0a) !== 0 : (status & 0x20) !== 0) : (status & (earFlip ? 8 : 2)) !== 0;
        pod.rightInEar = !pod.single && (status & (earFlip ? 2 : 8)) !== 0;
        // CAPod fix: an out-of-case bud's lid byte is stale; bit4 alone is unreliable.
        pod.lid = (inCase || (status & 4) !== 0) ? ((p[6] & 8) === 0 ? '已打开' : '已关闭') : '未知';
        return pod;
      }
      offset += length + 2;
    }
    return undefined;
  }
}

// SPDX-License-Identifier: GPL-3.0-or-later
// LibrePods AACPManager / Packets wire format; classic L2CAP PSM 0x1001.
export class BatteryReport {
  component: number = 0;
  level: number = -1;
  charging: boolean = false;
}
export class AacpEvent {
  opcode: number = 0;
  command: number = 0;
  value: number = 0;
  second: number = 0;
  batteries: BatteryReport[] = [];
  modelNumber: string = "";
}
export class Aacp {
  static handshake(): Uint8Array {
    return new Uint8Array([0, 0, 4, 0, 1, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
  }
  static subscribe(): Uint8Array {
    return new Uint8Array([4, 0, 4, 0, 15, 0, 255, 255, 255, 255]);
  }
  static features(): Uint8Array {
    return new Uint8Array([4, 0, 4, 0, 0x4d, 0, 0xd7, 0, 0, 0, 0, 0, 0, 0]);
  }
  static control(command: number, value: number, second: number = 0): Uint8Array {
    return new Uint8Array([4, 0, 4, 0, 9, 0, command, value, second, 0, 0]);
  }
  static decode(p: Uint8Array): AacpEvent | undefined {
    if (p.length < 6 || p[0] !== 4 || p[1] !== 0 || p[2] !== 4 || p[3] !== 0 || p[5] !== 0) return undefined;
    const event = new AacpEvent();
    event.opcode = p[4];
    if (p[4] === 9 && p.length === 11) {
      event.command = p[6]; event.value = p[7]; event.second = p[8];
    } else if (p[4] === 6 && p.length === 8) {
      event.value = p[6]; event.second = p[7];
    } else if (p[4] === 4 && p.length >= 12 && p[6] >= 1 && p[6] <= 3 && p.length === 7 + p[6] * 5) {
      for (let i = 7; i < p.length - 4; i += 5) {
        const b = new BatteryReport();
        b.component = p[i];
        b.level = p[i + 3] === 4 || p[i + 2] > 100 ? -1 : p[i + 2];
        b.charging = p[i + 3] === 1;
        event.batteries.push(b);
      }
    } else if (p[4] === 0x1d) {
      let field = '';
      for (let i = 6; i <= p.length; i++) {
        if (i === p.length || p[i] === 0) {
          if (/^A[0-9]{4}$/.test(field)) event.modelNumber = field;
          field = '';
        } else field += String.fromCharCode(p[i]);
      }
    } else return undefined;
    return event;
  }
}

// Preserve partial known reports and split multiple reports in one read callback.
export class AacpStream {
  private buffer: Uint8Array = new Uint8Array(0);
  reset(): void { this.buffer = new Uint8Array(0); }
  feed(chunk: Uint8Array): AacpEvent[] {
    if (chunk.length + this.buffer.length > 8192) { this.reset(); return []; }
    const combined = new Uint8Array(this.buffer.length + chunk.length);
    combined.set(this.buffer); combined.set(chunk, this.buffer.length); this.buffer = combined;
    const events: AacpEvent[] = [];
    while (this.buffer.length >= 6) {
      const p = this.buffer;
      if (p[0] !== 4 || p[1] !== 0 || p[2] !== 4 || p[3] !== 0 || p[5] !== 0) {
        this.buffer = p.slice(1); continue;
      }
      let length = 0;
      if (p[4] === 9) length = 11;
      else if (p[4] === 6) length = 8;
      else if (p[4] === 4) {
        if (p.length < 7) break;
        if (p[6] < 1 || p[6] > 3) { this.buffer = p.slice(1); continue; }
        length = 7 + p[6] * 5;
      } else {
        // Variable length device info and unknown opcodes end at the next header / SDU boundary.
        length = p.length;
        for (let i = 6; i + 5 < p.length; i++) {
          if (p[i] === 4 && p[i + 1] === 0 && p[i + 2] === 4 && p[i + 3] === 0) { length = i; break; }
        }
      }
      if (p.length < length) break;
      const event = Aacp.decode(p.slice(0, length));
      if (event) events.push(event);
      this.buffer = p.slice(length);
    }
    return events;
  }
}

// SPDX-License-Identifier: GPL-3.0-or-later
// CAPod PopUpReaction: first fresh OPEN, 10s cooldown, CLOSED reset, 4s stale hide.
import { PodState } from '../model/Pods';
export class PopupDecision {
  action: string = 'none';
  pod?: PodState;
  constructor(action: string, pod?: PodState) { this.action = action; this.pod = pod; }
}
export class PopupEngine {
  private last?: PodState;
  private lastShown: number = -1;
  private visible: boolean = false;
  private wasFresh: boolean = false;
  reset(): void { this.last = undefined; this.lastShown = -1; this.visible = false; this.wasFresh = false; }
  dismiss(): void { this.visible = false; }
  accept(pod: PodState, target: string, now: number): PopupDecision {
    if (!target || pod.id !== target || pod.single) return new PopupDecision('none');
    const fresh = pod.lid === '已打开' && now - pod.seenAt >= 0 && now - pod.seenAt <= 4000;
    const previousFresh = this.wasFresh && this.last !== undefined && now - this.last.seenAt <= 4000;
    const newOpen = fresh && (!previousFresh || this.last?.lid !== pod.lid);
    this.last = pod; this.wasFresh = fresh;
    if (pod.lid === '已关闭') this.lastShown = -1;
    if (!fresh) { const hide = this.visible; this.visible = false; return new PopupDecision(hide ? 'hide' : 'none'); }
    if (newOpen && (this.lastShown < 0 || now - this.lastShown >= 10000)) {
      this.lastShown = now; this.visible = true; return new PopupDecision('show', pod);
    }
    return new PopupDecision(this.visible ? 'update' : 'none', pod);
  }
  tick(now: number): PopupDecision {
    if (this.last && now - this.last.seenAt > 4000) {
      this.wasFresh = false;
      if (this.visible) { this.visible = false; return new PopupDecision('hide'); }
    }
    return new PopupDecision('none');
  }
}

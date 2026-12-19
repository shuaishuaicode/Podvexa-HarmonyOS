// SPDX-License-Identifier: GPL-3.0-or-later
import { Want } from '@kit.AbilityKit';

class CardParams {
  showPopup: boolean = false;
  displayEntry: string = '';
}

export class DisplayEntry {
  static shouldOpen(want: Want): boolean {
    if (want.parameters?.showPopup === true) return true;
    // Service card router actions encode params as a JSON string in Want.
    const encoded = want.parameters?.params;
    if (typeof encoded !== 'string') return false;
    try {
      const params = JSON.parse(encoded) as CardParams;
      return params.showPopup === true && params.displayEntry === 'widget';
    } catch (_) { return false; }
  }
}

// SPDX-License-Identifier: GPL-3.0-or-later
import { PartnerAgentExtensionAbility, PartnerAgentExtensionContext, partnerAgent } from '@kit.ConnectivityKit';
import { DisplayStore } from './DisplayStore';
import { PodsNotifications } from './PodsNotifications';

export default class PodsPartnerAbility extends PartnerAgentExtensionAbility {
  // The bundled 26.0.1 SDK omits the inherited context from its default export.
  // HarmonyOS injects this documented property when attaching the extension.
  context?: PartnerAgentExtensionContext;
  private destroyed: boolean = false;
  private publishing: boolean = false;
  onDeviceDiscovered(address: partnerAgent.PartnerDeviceAddress): void {
    this.discovered(address).catch(() => {});
  }
  private async discovered(address: partnerAgent.PartnerDeviceAddress): Promise<void> {
    const context = this.context;
    if (!context) return;
    const id = address.bluetoothAddress?.address;
    if (!id || this.destroyed || this.publishing || !DisplayStore.consented(context)) return;
    const config = DisplayStore.shared(context, 'pod_partner');
    const name = config.getSync('name_' + id, '') as string;
    if (!name || config.getSync('enabled', false) !== true) return;
    const events = DisplayStore.shared(context, 'pod_partner_events');
    const last = events.getSync('last_' + id, 0) as number;
    if (Date.now() - last < 60000) return;
    this.publishing = true;
    try {
      const sent = await PodsNotifications.publish(context, DisplayStore.read(context), false, name, () => {
        if (this.destroyed) return false;
        return DisplayStore.shared(context, 'pod_partner').getSync('enabled', false) === true;
      });
      if (sent) { events.putSync('last_' + id, Date.now()); }
    } finally { this.publishing = false; }
  }
  onDestroyWithReason(_reason: partnerAgent.PartnerAgentExtensionAbilityDestroyReason): void { this.destroyed = true; }
  // Basic public mode: no scan loop, background task or silent startAbility.
}

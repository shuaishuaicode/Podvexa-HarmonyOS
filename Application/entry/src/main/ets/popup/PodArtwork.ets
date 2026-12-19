// Model -> artwork mapping mirrors CAPod PodModel.iconRes / PopupArtworkResolver.
// Large hero assets are used for the popup; compact device artwork is used in widgets.

function isPro(model: number): boolean {
  return model === 0x0e20 || model === 0x1420 || model === 0x2420 || model === 0x2720;
}
function isGen5(model: number): boolean {
  return model === 0x3620 || model === 0x3020;
}
function isMax(model: number): boolean {
  return model === 0x0a20 || model === 0x1f20 || model === 0x2d20;
}
function isGen4Anc(model: number): boolean {
  return model === 0x1b20;
}
function isGen3Or4(model: number): boolean {
  return model === 0x1320 || model === 0x1920;
}
function isGen1Or2(model: number): boolean {
  return model === 0x0220 || model === 0x0f20;
}

export class PodArtwork {
  static popup(model: number): Resource {
    if (isPro(model)) return $r('app.media.popup_airpods_pro_buds');
    if (isGen5(model)) return $r('app.media.popup_airpods_gen5_buds');
    if (isMax(model)) return $r('app.media.device_airpods_max');
    if (isGen4Anc(model)) return $r('app.media.device_airpods_gen4anc_both');
    if (isGen3Or4(model)) return $r('app.media.device_airpods_gen3_both');
    if (isGen1Or2(model)) return $r('app.media.device_airpods_gen1_both');
    return $r('app.media.device_earbuds_generic_both');
  }
  static device(model: number): Resource {
    if (isPro(model)) return $r('app.media.device_airpods_pro2_both');
    if (isGen5(model) || isGen4Anc(model)) return $r('app.media.device_airpods_gen4anc_both');
    if (isGen3Or4(model)) return $r('app.media.device_airpods_gen3_both');
    if (isGen1Or2(model)) return $r('app.media.device_airpods_gen1_both');
    if (isMax(model)) return $r('app.media.device_airpods_max');
    return $r('app.media.device_earbuds_generic_both');
  }
}

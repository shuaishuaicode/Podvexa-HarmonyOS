// SPDX-License-Identifier: GPL-3.0-or-later
// All 11 CAPod PopupSkinCatalog entries; stable IDs, colors and geometry preserved.
export class PopupSkin {
  id: string = ''; name: string = ''; description: string = '';
  surface: string = ''; foreground: string = ''; secondary: string = ''; accent: string = ''; decorationColor: string = ''; warning: string = ''; critical: string = '';
  batteryStyle: string = 'BAR'; radius: number = 30; scale: number = 1; offset: number = 0;
  decoration: Resource = $r('app.media.popup_decoration_mint');
  background?: Resource;
}
export class PopupSkins {
  static readonly DEFAULT_ID: string = 'douya.mint.v1';
  static readonly all: PopupSkin[] = [
    { id: "douya.mint.v1", name: "经典", description: "纯白卡片与轻盈的绿色飘带。", surface: '#FDFDFD', foreground: '#1C1E1D', secondary: '#707570', accent: '#188344', decorationColor: '#55C86A', warning: '#AE720F', critical: '#BA1A1A', batteryStyle: 'BAR', radius: 30, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_mint') },
    { id: "douya.midnight.v1", name: "午夜星河", description: "深蓝卡片与细腻的星轨。", surface: '#151D2B', foreground: '#F1F6FD', secondary: '#A8B9CE', accent: '#9DD7FA', decorationColor: '#599AD9', warning: '#FFCB79', critical: '#FF9292', batteryStyle: 'PILL', radius: 26, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_midnight') },
    { id: "douya.cream.v1", name: "暖杏奶油", description: "暖杏卡片与柔和的光晕。", surface: '#FFF7EA', foreground: '#31241C', secondary: '#7A6758', accent: '#895129', decorationColor: '#E2B37F', warning: '#985D00', critical: '#BA1A1A', batteryStyle: 'RING', radius: 36, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_cream') },
    { id: "douya.apple.v1", name: "苹果极简", description: "纯白留白与清晰电量圆环。", surface: '#FFFFFF', foreground: '#161617', secondary: '#66666B', accent: '#228341', decorationColor: '#D8EDE0', warning: '#AE720F', critical: '#BA1A1A', batteryStyle: 'RING', radius: 34, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_apple') },
    { id: "douya.dark.v1", name: "暗夜极简", description: "深黑底色与克制的绿色光晕。", surface: '#0B1018', foreground: '#F4F7FC', secondary: '#9AA8B8', accent: '#96F652', decorationColor: '#61DC2C', warning: '#FFD06A', critical: '#FF7A81', batteryStyle: 'PILL', radius: 28, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_dark') },
    { id: "douya.dragon.v1", name: "金鳞龙刃", description: "金龙云海与金色刀锋线条。", surface: '#21150C', foreground: '#FFF1C5', secondary: '#D8B58A', accent: '#F5C966', decorationColor: '#E3A62B', warning: '#FFAE57', critical: '#FF7A70', batteryStyle: 'RING', radius: 18, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_dragon'), background: $r('app.media.popup_skin_dragon') },
    { id: "douya.radar.v1", name: "幽影战术", description: "绿色雷达与精密战术网格。", surface: '#071B14', foreground: '#E7FFF2', secondary: '#9CC5AD', accent: '#6BF0A0', decorationColor: '#26C975', warning: '#FFD36D', critical: '#FF7B79', batteryStyle: 'PILL', radius: 12, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_radar') },
    { id: "douya.red.v1", name: "赤焰特工", description: "赤红 HUD 边框与利落几何。", surface: '#1E0C10', foreground: '#FFF1F2', secondary: '#D8A7AE', accent: '#FF8C94', decorationColor: '#F05264', warning: '#FFD36D', critical: '#FF6868', batteryStyle: 'BAR', radius: 12, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_red') },
    { id: "douya.kitten.v1", name: "软萌猫咪", description: "粉色云朵里的软萌白猫。", surface: '#FFF0F5', foreground: '#582B43', secondary: '#8E6179', accent: '#A83D70', decorationColor: '#F3A9C8', warning: '#B46A00', critical: '#BA1A1A', batteryStyle: 'RING', radius: 36, scale: 0.68, offset: -0.18, decoration: $r('app.media.popup_decoration_kitten'), background: $r('app.media.popup_skin_kitten') },
    { id: "douya.cyber.v1", name: "赛博幻音", description: "深色舞台上的青紫霓虹声波。", surface: '#0D1229', foreground: '#EEF2FF', secondary: '#ACB2DD', accent: '#7FEAFF', decorationColor: '#A777FF', warning: '#FFD36D', critical: '#FF8AAB', batteryStyle: 'PILL', radius: 20, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_cyber') },
    { id: "douya.ink.v1", name: "水墨山河", description: "远山留白、墨色笔触与静水。", surface: '#F5F5F1', foreground: '#222A2B', secondary: '#626B6C', accent: '#385755', decorationColor: '#9FA8A3', warning: '#976300', critical: '#AC2929', batteryStyle: 'BAR', radius: 18, scale: 1, offset: 0, decoration: $r('app.media.popup_decoration_ink'), background: $r('app.media.popup_skin_ink') },
  ];
  static resolve(id: string): PopupSkin { return PopupSkins.all.find((skin: PopupSkin) => skin.id === id) || PopupSkins.all[0]; }
}

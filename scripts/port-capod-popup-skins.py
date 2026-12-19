import os,re,pathlib,shutil,xml.etree.ElementTree as E,math
root=pathlib.Path(__file__).resolve().parents[1]
src=pathlib.Path(os.environ.get('CAPOD_SOURCE',root/'reference'/'capod'/'app'/'src'/'main'))
dest=root/'Application'/'entry'/'src'/'main'/'resources'/'base'/'media'
kt=(src/'java/eu/darken/capod/reaction/core/popup/PopupSkin.kt').read_text()
strings={e.attrib['name']:e.text for e in E.parse(src/'res/values-zh-rCN/strings.xml').getroot() if e.tag=='string'}
blocks=re.findall(r'PopupSkin\(\s*id = (.*?)(?=\n        \),)',kt,re.S)
rows=[]
for b in blocks:
 id=re.search(r'"(douya\.[^"]+)"',b);id=id[1] if id else 'douya.mint.v1'
 slug=id.split('.')[1]
 key=re.search(r'nameRes = R.string.(\w+)',b)[1];desc=re.search(r'descriptionRes = R.string.(\w+)',b)[1]
 colors=re.search(r'PopupSkinColors\((.*?)\)',b)[1];cols=re.findall('0xFF([A-Fa-f0-9]{6})',colors)
 dec=re.search(r'PopupDecoration.(\w+)',b)[1]
 style=re.search(r'PopupBatteryStyle.(\w+)',b);style=style[1] if style else 'BAR'
 radius=re.search(r'cornerRadiusDp = (\d+)',b);radius=radius[1] if radius else '30'
 bg=re.search(r'backgroundRes = R.drawable.(\w+)',b);bg=bg[1] if bg else None
 scale=re.search(r'artworkScale = ([0-9.]+)f',b);scale=scale[1] if scale else '1'
 offset=re.search(r'artworkOffsetXFraction = ([-0-9.]+)f',b);offset=offset[1] if offset else '0'
 rows.append((id,strings[key],strings[desc],cols,dec,style,radius,bg,scale,offset,slug))
# Preserve upstream bitmap assets. No source project is modified.
for p in (src/'res/drawable-nodpi').glob('popup_*.png'):shutil.copy2(p,dest/p.name)
for p in (src/'res/drawable-xxxhdpi').glob('device_*.png'):
 if p.stem.endswith('_both') or p.stem in ['device_airpods_max','device_beats_headphones','device_beats_studio3','device_beats_x','device_powerbeats_3','device_powerbeats_4','device_beats_earbuds']:shutil.copy2(p,dest/p.name)
# Port Canvas decoration geometry to native vector assets (400 x 276).
for id,name,desc,cols,dec,style,radius,bg,scale,offset,slug in rows:
 c='#'+cols[4];parts=[]
 def path(d,alpha=.3,width=1):parts.append(f'<path d="{d}" fill="none" stroke="{c}" stroke-opacity="{alpha}" stroke-width="{width}"/>')
 def circle(x,y,r,alpha=.3):parts.append(f'<circle cx="{x}" cy="{y}" r="{r}" fill="none" stroke="{c}" stroke-opacity="{alpha}"/>')
 if dec in ['HALO','GLOW']:
  parts.append(f'<defs><radialGradient id="g"><stop stop-color="{c}" stop-opacity="0.32"/><stop offset="1" stop-color="{c}" stop-opacity="0"/></radialGradient></defs><circle cx="200" cy="138" r="138" fill="url(#g)"/>');circle(200,138,116,.22 if dec=='HALO' else .6)
 elif dec=='RIBBON':
  d='M-20 199 C96 50 260 8 420 77 C252 -17 80 119 -20 243Z'
  parts.append(f'<defs><linearGradient id="r"><stop stop-color="{c}" stop-opacity="0.04"/><stop offset=".5" stop-color="{c}" stop-opacity="0.24"/><stop offset="1" stop-color="{c}" stop-opacity="0.03"/></linearGradient></defs><path d="{d}" fill="url(#r)"/><path d="{d}" fill="{c}" fill-opacity="0.12" transform="rotate(180 200 138)"/>')
 elif dec=='ORBIT':
  for i in range(3):parts.append(f'<ellipse cx="200" cy="{276*(.47+i*.055)}" rx="{200-400*(.04+i*.055)}" ry="74.52" fill="none" stroke="{c}" stroke-opacity="{.3-i*.06}" transform="rotate(-24 200 138)"/>')
  for i in range(9):parts.append(f'<circle cx="{400*((i*37%89+5)/100)}" cy="{276*((i*23%79+10)/100)}" r="{2 if i%3==0 else 1}" fill="{c}" fill-opacity="0.6"/>')
 elif dec=='DRAGON':
  for x in [16,384]:path(f'M{x} 33 V243',1,2)
 elif dec=='RADAR':
  for i in range(1,13):path(f'M{400*i/12} 0 V276 M0 {276*i/12} H400',.12)
  for i in range(1,5):circle(200,138,276*i/8,.28)
  parts.append(f'<path d="M200 138 L247 8 A138 138 0 0 1 328 86Z" fill="{c}" fill-opacity="0.16"/>')
  for x,y in [(80,193),(328,88)]:parts.append(f'<circle cx="{x}" cy="{y}" r="8" fill="{c}" fill-opacity=".18"/><circle cx="{x}" cy="{y}" r="2" fill="{c}"/>')
 elif dec=='TACTICAL':
  path('M12 69 L52 19 H160 M240 19 H348 L388 69 M388 207 L348 257 H240 M160 257 H52 L12 207',.85,2)
  for i in range(16):path(f'M{400*(.2+i*.04)} 36 V44',.35)
  path('M0 138 H400',.25)
 elif dec=='CYBER':
  for band in range(5):
   d=' '.join(('M' if i==0 else 'L')+f'{400*i/120:.2f} {138+math.sin(i*.13+band*.5)*276*(.12+band*.025)*math.sin(math.pi*i/120):.2f}' for i in range(121));path(d,.65 if band%2==0 else .55)
   if band%2==0:parts[-1]=parts[-1].replace(c,'#'+cols[3])
  circle(200,138,110,.35)
 (dest/f'popup_decoration_{slug}.svg').write_text('<svg xmlns="http://www.w3.org/2000/svg" width="400" height="276" viewBox="0 0 400 276">'+''.join(parts)+'</svg>')
lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// All 11 CAPod PopupSkinCatalog entries; stable IDs, colors and geometry preserved.','export class PopupSkin {',"  id: string = ''; name: string = ''; description: string = '';", "  surface: string = ''; foreground: string = ''; secondary: string = ''; accent: string = ''; decorationColor: string = ''; warning: string = ''; critical: string = '';", "  batteryStyle: string = 'BAR'; radius: number = 30; scale: number = 1; offset: number = 0;", '  decoration: Resource = $r(\'app.media.popup_decoration_mint\');','  background?: Resource;','}', 'export class PopupSkins {',"  static readonly DEFAULT_ID: string = 'douya.mint.v1';",'  static readonly all: PopupSkin[] = [']
for id,name,desc,cols,dec,style,radius,bg,scale,offset,slug in rows:
 import json
 fields=['id: '+json.dumps(id),'name: '+json.dumps(name,ensure_ascii=False),'description: '+json.dumps(desc,ensure_ascii=False)]
 fields += [f"{key}: '#{v}'" for key,v in zip(['surface','foreground','secondary','accent','decorationColor','warning','critical'],cols)]
 fields += [f"batteryStyle: '{style}'",f'radius: {radius}',f'scale: {scale}',f'offset: {offset}',f"decoration: $r('app.media.popup_decoration_{slug}')"]
 if bg:fields += [f"background: $r('app.media.{bg}')"]
 lines.append('    { '+', '.join(fields)+' },')
lines+=['  ];', '  static resolve(id: string): PopupSkin { return PopupSkins.all.find((skin: PopupSkin) => skin.id === id) || PopupSkins.all[0]; }','}']
(root/'Application'/'entry'/'src'/'main'/'ets'/'popup'/'PopupSkins.ets').write_text('\n'.join(lines)+'\n')
print('Ported skins:',len(rows))

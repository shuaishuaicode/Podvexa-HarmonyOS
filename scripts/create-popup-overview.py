"""Assemble actual simulator captures; never generates device state or edits card content."""
from pathlib import Path
import json
import re
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parent.parent / 'Application/screenshots/popup-skins'
items = [('mint', '经典'), ('midnight', '午夜星河'), ('cream', '暖杏奶油'), ('apple', '苹果极简'),
         ('dark', '暗夜极简'), ('dragon', '金鳞龙刃'), ('radar', '幽影战术'), ('red', '赤焰特工'),
         ('kitten', '软萌猫咪'), ('cyber', '赛博幻音'), ('ink', '水墨山河')]
font = ImageFont.truetype('/System/Library/Fonts/STHeiti Medium.ttc', 22)
canvas = Image.new('RGB', (1280, 1810), '#101013')
draw = ImageDraw.Draw(canvas)
draw.text((24, 18), 'Podvexa · 11 款皮肤 · 模拟器截图 / 示例电量', font=font, fill='white')
for index, (slug, name) in enumerate(items):
    capture = Image.open(root / (slug + '.jpeg')).convert('RGB')
    nodes = json.loads((root / (slug + '.json')).read_text())
    heading = next(node for node in nodes if node.get('text', '').startswith('11 款原版皮肤'))
    brand = next(node for node in nodes if node.get('text') == 'Podvexa')
    bounds = lambda node: list(map(int, re.findall(r'-?\d+', node['bounds'])))
    card = capture.crop((70, bounds(brand)[1] - 62, 1210, bounds(heading)[1] - 56))
    card.thumbnail((294, 510))
    x, y = index % 4 * 320 + 13, index // 4 * 580 + 80
    canvas.paste(card, (x + (294 - card.width) // 2, y))
    draw.text((x, y + 520), name, font=font, fill='white')
canvas.save(root.parent / 'popup-skins-overview.png')

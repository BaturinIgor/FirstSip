#!/usr/bin/env python3
"""Puts the caption above each raw screenshot: compose.py <raw dir> <out dir>. Output 1320 x 2868, the 6.9-inch size."""
import json, os, sys
from PIL import Image, ImageDraw, ImageFont

W, H = 1320, 2868
INK = (20, 34, 46)
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")

def font(size):
    for path, index in [("/System/Library/Fonts/HelveticaNeue.ttc", 1), ("/System/Library/Fonts/Helvetica.ttc", 1),
                        ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 0)]:
        try: return ImageFont.truetype(path, size, index=index)
        except OSError: continue
    return ImageFont.load_default()

def wrap(draw, text, f, width):
    lines, line = [], ""
    for word in text.split():
        trial = (line + " " + word).strip()
        if draw.textlength(trial, font=f) <= width or not line: line = trial
        else: lines.append(line); line = word
    return lines + [line]

def compose(raw, caption, out):
    shot = Image.open(raw).convert("RGB")
    page = shot.getpixel((8, shot.height // 2))
    canvas = Image.new("RGB", (W, H), page)
    draw = ImageDraw.Draw(canvas)
    size = 108
    while True:
        f = font(size); lines = wrap(draw, caption, f, W - 160)
        if len(lines) <= 2 or size <= 72: break
        size -= 6
    y = 170 if len(lines) > 1 else 230
    for line in lines:
        draw.text(((W - draw.textlength(line, font=f)) / 2, y), line, font=f, fill=INK)
        y += int(size * 1.18)
    w = 1040; h = round(shot.height * w / shot.width)
    shot = shot.resize((w, h), Image.LANCZOS)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w, h), radius=96, fill=255)
    x, top = (W - w) // 2, 540
    ImageDraw.Draw(canvas).rounded_rectangle((x - 6, top - 6, x + w + 6, top + h + 6), radius=102, fill=(203, 210, 217))
    canvas.paste(shot, (x, top), mask)
    canvas.save(out)

def main():
    raw, out = sys.argv[1], sys.argv[2]
    captions = json.load(open(os.path.join(ROOT, "store", "captions.json"), encoding="utf-8"))
    os.makedirs(out, exist_ok=True)
    for lang, texts in captions.items():
        for i, caption in enumerate(texts, 1):
            src = os.path.join(raw, f"store-{lang}-{i}.png")
            if os.path.exists(src): compose(src, caption, os.path.join(out, f"{lang}-{i}.png")); print("made", lang, i)
            else: print("missing", src)

main()

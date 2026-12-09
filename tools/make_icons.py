#!/usr/bin/env python3
"""Draws the app icon + splash logo. Run: python3 tools/make_icons.py (needs Pillow).
Then:  dart run flutter_launcher_icons  &&  dart run flutter_native_splash:create"""
from PIL import Image, ImageDraw, ImageFilter
import os

S = 2048  # draw big, scale down for smooth edges
ACCENT = (91, 115, 240)
MINT = (77, 191, 157)
INK = (31, 42, 68)

def gradient(size, top, bottom):
    img = Image.new('RGB', (size, size))
    px = img.load()
    for y in range(size):
        t = y / (size - 1)
        c = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        for x in range(size):
            px[x, y] = c
    return img

def glyph(canvas_size, scale):
    """Frosted calendar card with a check mark, on a transparent layer."""
    layer = Image.new('RGBA', (canvas_size, canvas_size), (0, 0, 0, 0))
    w = int(canvas_size * scale)
    x0 = (canvas_size - w) // 2
    y0 = (canvas_size - w) // 2 + int(w * 0.02)
    r = int(w * 0.20)

    shadow = Image.new('RGBA', (canvas_size, canvas_size), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([x0, y0 + int(w * 0.035), x0 + w, y0 + w + int(w * 0.035)],
                         r, fill=(31, 42, 68, 70))
    shadow = shadow.filter(ImageFilter.GaussianBlur(int(w * 0.035)))
    layer = Image.alpha_composite(layer, shadow)

    d = ImageDraw.Draw(layer)
    d.rounded_rectangle([x0, y0, x0 + w, y0 + w], r, fill=(255, 255, 255, 255))
    # header band
    band = Image.new('RGBA', (canvas_size, canvas_size), (0, 0, 0, 0))
    bd = ImageDraw.Draw(band)
    bd.rounded_rectangle([x0, y0, x0 + w, y0 + w], r, fill=ACCENT + (255,))
    mask = Image.new('L', (canvas_size, canvas_size), 0)
    ImageDraw.Draw(mask).rectangle([x0, y0, x0 + w, y0 + int(w * 0.30)], fill=255)
    layer.paste(band, (0, 0), mask)
    d = ImageDraw.Draw(layer)
    # rings
    for fx in (0.30, 0.70):
        cx = x0 + int(w * fx)
        d.rounded_rectangle([cx - int(w * 0.03), y0 - int(w * 0.05),
                             cx + int(w * 0.03), y0 + int(w * 0.11)],
                            int(w * 0.03), fill=(255, 255, 255, 255))
    # dots grid
    gx0, gy0 = x0 + int(w * 0.17), y0 + int(w * 0.40)
    step = int(w * 0.165)
    for row in range(3):
        for col in range(5):
            if row == 2 and col > 1:
                continue
            cx, cy = gx0 + col * step, gy0 + row * step
            rr = int(w * 0.034)
            d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=(210, 218, 245, 255))
    # check mark
    cw = int(w * 0.018)
    pts = [(x0 + int(w * 0.52), y0 + int(w * 0.80)),
           (x0 + int(w * 0.61), y0 + int(w * 0.89)),
           (x0 + int(w * 0.80), y0 + int(w * 0.66))]
    d.line(pts, fill=MINT + (255,), width=int(w * 0.07), joint='curve')
    for p in (pts[0], pts[2]):
        rr = int(w * 0.035)
        d.ellipse([p[0] - rr, p[1] - rr, p[0] + rr, p[1] + rr], fill=MINT + (255,))
    return layer

def save(img, path, size):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)
    print('wrote', path)

root = os.path.join(os.path.dirname(__file__), '..', 'assets', 'icon')

# full icon: gradient background + glyph
bg = gradient(S, (244, 247, 255), (214, 222, 255)).convert('RGBA')
blob = Image.new('RGBA', (S, S), (232, 237, 255, 0))
bd = ImageDraw.Draw(blob)
bd.ellipse([-int(S * .2), -int(S * .25), int(S * .6), int(S * .55)], fill=(211, 219, 255, 200))
bd.ellipse([int(S * .45), int(S * .55), int(S * 1.2), int(S * 1.25)], fill=(210, 244, 232, 200))
blob = blob.filter(ImageFilter.GaussianBlur(int(S * .08)))
bg = Image.alpha_composite(bg, blob)
save(Image.alpha_composite(bg, glyph(S, 0.56)), os.path.join(root, 'icon.png'), 1024)

# adaptive foreground (transparent, inside the 66% safe zone)
save(glyph(S, 0.46), os.path.join(root, 'icon_fg.png'), 1024)

# splash logo
save(glyph(S, 0.62), os.path.join(root, 'splash.png'), 512)

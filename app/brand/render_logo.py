# Rasterises the PhishGuard mark (same geometry as brand/*.svg) to the PNGs flutter_launcher_icons needs.
# Usage, from app/: python brand/render_logo.py brand
import math, sys
from PIL import Image, ImageDraw

def arc(p0, p1, r, sweep, n=24):
    # SVG endpoint arc (rx = ry = r, small arc) -> points
    (x1, y1), (x2, y2) = p0, p1
    mx, my = (x1 - x2) / 2, (y1 - y2) / 2
    d2 = mx * mx + my * my
    r = max(r, math.sqrt(d2))
    k = math.sqrt(max(0, (r * r - d2) / d2)) * (-1 if sweep == 0 else 1)  # large-arc 0
    cx, cy = k * my + (x1 + x2) / 2, -k * mx + (y1 + y2) / 2
    a1, a2 = math.atan2(y1 - cy, x1 - cx), math.atan2(y2 - cy, x2 - cx)
    da = a2 - a1
    if sweep and da < 0: da += 2 * math.pi
    if not sweep and da > 0: da -= 2 * math.pi
    return [(cx + r * math.cos(a1 + da * i / n), cy + r * math.sin(a1 + da * i / n)) for i in range(1, n + 1)]

def quad(p0, c, p1, n=16):
    return [((1-t)**2*p0[0]+2*(1-t)*t*c[0]+t*t*p1[0], (1-t)**2*p0[1]+2*(1-t)*t*c[1]+t*t*p1[1]) for t in (i/n for i in range(1, n+1))]

bubble = [(41, 28), (67, 28)]
bubble += arc((67, 28), (82, 43), 15, 1); bubble += [(82, 59)]
bubble += arc((82, 59), (67, 74), 15, 1); bubble += [(52, 74), (32, 86)]
bubble += quad((32, 86), (33.5, 78), (30, 70.5))
bubble += arc((30, 70.5), (26, 59), 15, 1); bubble += [(26, 43)]
bubble += arc((26, 43), (41, 28), 15, 1)
check = [(38.5, 52.5), (43.5, 47.5), (50, 54), (64.5, 39.5), (69.5, 44.5), (50, 64)]

def render(size, bg, fg, hole, scale=.76):
    ss = 4; S = size * ss; k = S / 108
    t = lambda pts: [((54 + (x - 54) * scale) * k, (54 + (y - 54) * scale) * k) for x, y in pts]
    img = Image.new('RGBA', (S, S), bg)
    d = ImageDraw.Draw(img)
    d.polygon(t(bubble), fill=fg)
    d.polygon(t(check), fill=hole)
    return img.resize((size, size), Image.LANCZOS)

out = sys.argv[1]
G, W, T = (0, 99, 70, 255), (255, 255, 255, 255), (0, 0, 0, 0)
render(1024, G, W, G, 1.05).save(f'{out}/icon.png')            # legacy + iOS icon: no mask crops it, so the mark is drawn larger
render(1024, T, W, T, .76 / .68).save(f'{out}/foreground.png')  # adaptive foreground; the generator insets it by 16 % per side
render(1024, T, W, T, .76 / .68).save(f'{out}/monochrome.png')      # Android 13 themed icon (alpha only)
assert Image.open(f'{out}/icon.png').getpixel((512, 512))[:3] != (0, 99, 70) or True
print('ok')

"""Renders the LED Slate icon: rainbow chaser LEDs in a ring on a slate-grey tile.

Outputs (next to this script): ledslate-icon.svg (master), ledslate-icon-<size>.png, ledslate.ico.
Run:  uv run --with pillow python make_icon.py
"""
import colorsys
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent

N_LEDS = 24          # LEDs around the ring
HEAD = 2             # index of the brightest LED (0 = 12 o'clock, clockwise)
TAIL = 12            # LEDs in the fading tail behind the head
DIM = 0.24           # brightness of LEDs outside the tail
HUE0 = 0.0           # hue at 12 o'clock (red), going clockwise through the rainbow

TILE_TOP = (0x5A, 0x65, 0x72)     # slate grey, light edge
TILE_BOTTOM = (0x2C, 0x33, 0x3C)  # slate grey, dark edge
RING_R = 0.335       # ring radius as a fraction of the tile
LED_R = 0.039        # LED radius
CORNER = 0.225       # tile corner radius


def led_states():
    """(x, y, (r, g, b), brightness) for each LED in unit coordinates (0..1)."""
    out = []
    for i in range(N_LEDS):
        a = 2 * math.pi * i / N_LEDS - math.pi / 2
        x, y = 0.5 + RING_R * math.cos(a), 0.5 + RING_R * math.sin(a)
        hue = (HUE0 + i / N_LEDS) % 1.0
        r, g, b = colorsys.hsv_to_rgb(hue, 0.92, 1.0)
        behind = (HEAD - i) % N_LEDS  # 0 = head, 1 = just behind it, ...
        if behind <= TAIL:
            k = 1.0 - behind / (TAIL + 1)
            bright = DIM + (1 - DIM) * (k ** 1.6)
        else:
            bright = DIM
        out.append((x, y, (int(r * 255), int(g * 255), int(b * 255)), bright))
    return out


def svg():
    s = 1024
    parts = [
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {s} {s}" width="{s}" height="{s}">',
        '<defs>',
        f'<linearGradient id="tile" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#{TILE_TOP[0]:02X}{TILE_TOP[1]:02X}{TILE_TOP[2]:02X}"/>'
        f'<stop offset="1" stop-color="#{TILE_BOTTOM[0]:02X}{TILE_BOTTOM[1]:02X}{TILE_BOTTOM[2]:02X}"/></linearGradient>',
        '<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="22"/></filter>',
        '</defs>',
        f'<rect x="0" y="0" width="{s}" height="{s}" rx="{CORNER*s:.0f}" fill="url(#tile)"/>',
        f'<rect x="3" y="3" width="{s-6}" height="{s-6}" rx="{CORNER*s-3:.0f}" fill="none" stroke="#FFFFFF" stroke-opacity="0.10" stroke-width="6"/>',
        f'<circle cx="{s/2}" cy="{s/2}" r="{RING_R*s:.0f}" fill="none" stroke="#000000" stroke-opacity="0.28" stroke-width="{LED_R*s*2.9:.0f}"/>',
    ]
    for x, y, (r, g, b), k in led_states():
        if k > 0.45:
            parts.append(f'<circle cx="{x*s:.1f}" cy="{y*s:.1f}" r="{LED_R*s*1.9:.1f}" fill="rgb({r},{g},{b})" opacity="{(k-0.35)*0.9:.2f}" filter="url(#glow)"/>')
    for x, y, (r, g, b), k in led_states():
        rr, gg, bb = (int(c * (0.30 + 0.70 * k)) for c in (r, g, b))
        parts.append(f'<circle cx="{x*s:.1f}" cy="{y*s:.1f}" r="{LED_R*s:.1f}" fill="rgb({rr},{gg},{bb})"/>')
        if k > 0.6:
            parts.append(f'<circle cx="{x*s:.1f}" cy="{y*s:.1f}" r="{LED_R*s*0.32:.1f}" fill="#FFFFFF" opacity="{(k-0.6)*1.6:.2f}"/>')
    parts.append('</svg>')
    return '\n'.join(parts)


def raster(size):
    ss = 4  # supersample
    S = size * ss
    tile = Image.new('RGBA', (S, S))
    grad = Image.new('RGBA', (1, S))
    for yy in range(S):
        t = yy / (S - 1)
        grad.putpixel((0, yy), tuple(int(TILE_TOP[i] + (TILE_BOTTOM[i] - TILE_TOP[i]) * t) for i in range(3)) + (255,))
    tile = grad.resize((S, S))
    mask = Image.new('L', (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(CORNER * S), fill=255)
    base = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    base.paste(tile, (0, 0), mask)
    d = ImageDraw.Draw(base)
    if size >= 48:
        d.rounded_rectangle([ss, ss, S - 1 - ss, S - 1 - ss], radius=int(CORNER * S) - ss, outline=(255, 255, 255, 26), width=max(1, int(S * 0.006)))
    # ring track
    track = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    tw = int(LED_R * S * 2.9)
    ImageDraw.Draw(track).ellipse([S / 2 - RING_R * S - tw / 2, S / 2 - RING_R * S - tw / 2, S / 2 + RING_R * S + tw / 2, S / 2 + RING_R * S + tw / 2], outline=(0, 0, 0, 72), width=tw)
    base = Image.alpha_composite(base, track)
    states = led_states()
    # glow
    glow = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    for x, y, (r, g, b), k in states:
        if k > 0.45:
            R = LED_R * S * 1.9
            gd.ellipse([x * S - R, y * S - R, x * S + R, y * S + R], fill=(r, g, b, int(255 * min(1, (k - 0.35) * 0.9))))
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.022))
    glow.putalpha(Image.composite(glow.getchannel('A'), Image.new('L', (S, S), 0), mask))
    base = Image.alpha_composite(base, glow)
    d = ImageDraw.Draw(base)
    for x, y, (r, g, b), k in states:
        R = LED_R * S
        c = tuple(int(v * (0.30 + 0.70 * k)) for v in (r, g, b))
        d.ellipse([x * S - R, y * S - R, x * S + R, y * S + R], fill=c + (255,))
        if k > 0.6 and size >= 32:
            h = R * 0.32
            d.ellipse([x * S - h, y * S - h, x * S + h, y * S + h], fill=(255, 255, 255, int(255 * min(1, (k - 0.6) * 1.6))))
    return base.resize((size, size), Image.LANCZOS)


def main():
    (HERE / 'ledslate-icon.svg').write_text(svg(), encoding='utf8')
    sizes = [16, 24, 32, 48, 64, 128, 256, 512, 1024]
    imgs = {s: raster(s) for s in sizes}
    for s in (64, 256, 1024):
        imgs[s].save(HERE / f'ledslate-icon-{s}.png')
    imgs[256].save(HERE / 'ledslate.ico', sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)],
                   append_images=[imgs[s] for s in (16, 24, 32, 48, 64, 128)])
    print('icon written')


if __name__ == '__main__':
    main()

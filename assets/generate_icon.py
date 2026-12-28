#!/usr/bin/env python3
"""Generate the custom jelly avatar / package icon for 控制中心果冻弹跳.

Outputs (relative to the repository root):
  assets/jelly.png                                  512x512  (repo + Sileo icon)
  CCJellyBouncePreferences/Resources/icon.png        29x29
  CCJellyBouncePreferences/Resources/icon@2x.png     58x58
  CCJellyBouncePreferences/Resources/icon@3x.png     87x87

Requires Pillow:  pip install pillow
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

S = 1024  # supersampled canvas, downscaled for every output
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def diagonal_gradient(size, stops):
    """stops: list of (position 0..1, (r, g, b)) along the diagonal."""
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
                if p0 <= t <= p1:
                    px[x, y] = lerp(c0, c1, (t - p0) / max(p1 - p0, 1e-6))
                    break
            else:
                px[x, y] = stops[-1][1]
    return img


def vertical_gradient(size, top, bottom):
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        color = lerp(top, bottom, y / (size - 1))
        for x in range(size):
            px[x, y] = color
    return img


def jelly_points(cx, cy, w, h):
    """A plump jelly blob: round top, slightly wavy squashed bottom."""
    points = []
    for i in range(240):
        t = i / 240 * 2 * math.pi
        # superellipse-ish exponent makes the sides plump instead of oval
        ct, st = math.cos(t), math.sin(t)
        x = cx + (w / 2) * math.copysign(abs(ct) ** 0.78, ct)
        y = cy + (h / 2) * math.copysign(abs(st) ** 0.86, st)
        if st > 0.55:  # wavy bottom edge, like jelly settling
            y += 14 * math.sin(t * 5) * (st - 0.55)
        points.append((x, y))
    return points


def draw_icon():
    # Control-Center-at-dusk backdrop: indigo -> violet -> pink.
    img = diagonal_gradient(S, [
        (0.0, (64, 84, 196)),
        (0.45, (128, 92, 214)),
        (1.0, (244, 114, 182)),
    ]).convert("RGBA")

    # Faint control-center tiles behind the jelly.
    tiles = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    td = ImageDraw.Draw(tiles)
    tile, gap, radius = 196, 44, 56
    origin = (S - (tile * 3 + gap * 2)) // 2
    for row in range(3):
        for col in range(3):
            x = origin + col * (tile + gap)
            y = origin + row * (tile + gap)
            td.rounded_rectangle([x, y, x + tile, y + tile], radius,
                                 fill=(255, 255, 255, 34),
                                 outline=(255, 255, 255, 52), width=3)
    img.alpha_composite(tiles.filter(ImageFilter.GaussianBlur(2)))

    cx, cy, w, h = S // 2, 540, 560, 500

    # Soft shadow the jelly is bouncing on.
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse(
        [cx - 250, cy + 215, cx + 250, cy + 300], fill=(40, 16, 70, 110))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(26)))

    # Jelly body: pink gradient clipped to the blob, slightly translucent.
    points = jelly_points(cx, cy, w, h)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).polygon(points, fill=235)
    body = vertical_gradient(S, (255, 183, 213), (255, 92, 160)).convert("RGBA")
    body.putalpha(mask)
    img.alpha_composite(body)

    # All translucent details go on an overlay layer and are composited,
    # otherwise ImageDraw would punch semi-transparent holes in the icon.
    overlay = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    d.line(points + [points[0]], fill=(214, 51, 120, 200), width=10, joint="curve")

    # Bubbles trapped inside the jelly.
    for bx, by, br, alpha in [(cx - 165, cy + 105, 34, 90), (cx + 185, cy + 60, 24, 80),
                              (cx + 120, cy + 150, 17, 90), (cx - 95, cy - 150, 15, 70)]:
        d.ellipse([bx - br, by - br, bx + br, by + br],
                   fill=(255, 255, 255, alpha), outline=(255, 255, 255, 130), width=4)

    # Glossy highlight, top-left.
    gloss = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(gloss).ellipse([cx - 215, cy - 225, cx - 35, cy - 105],
                                  fill=(255, 255, 255, 165))
    gloss = gloss.rotate(18, center=(cx - 125, cy - 165), resample=Image.BICUBIC)
    overlay.alpha_composite(gloss.filter(ImageFilter.GaussianBlur(10)))
    d = ImageDraw.Draw(overlay)
    d.ellipse([cx - 205, cy - 185, cx - 160, cy - 140], fill=(255, 255, 255, 220))

    # Face: sparkly eyes, smile, blush.
    for ex in (cx - 105, cx + 105):
        d.ellipse([ex - 30, cy - 45, ex + 30, cy + 45], fill=(74, 25, 60, 255))
        d.ellipse([ex - 14, cy - 34, ex + 8, cy - 10], fill=(255, 255, 255, 255))
        d.ellipse([ex + 6, cy + 12, ex + 20, cy + 28], fill=(255, 255, 255, 200))
    d.arc([cx - 58, cy + 5, cx + 58, cy + 95], start=18, end=162,
          fill=(74, 25, 60, 255), width=15)
    for bx in (cx - 190, cx + 190):
        d.ellipse([bx - 52, cy + 28, bx + 52, cy + 78], fill=(255, 80, 140, 110))

    # Bounce motion arcs at both sides.
    for side in (-1, 1):
        for i, r in enumerate((330, 392)):
            box = [cx - r, cy - r + 40, cx + r, cy + r + 40]
            start, end = (-38, 38) if side > 0 else (142, 218)
            d.arc(box, start=start, end=end,
                  fill=(255, 255, 255, 150 - i * 55), width=13)

    # Sparkles.
    for sx, sy, sr in [(168, 205, 30), (862, 168, 24), (828, 812, 20)]:
        d.polygon([(sx, sy - sr), (sx + sr * 0.28, sy - sr * 0.28),
                   (sx + sr, sy), (sx + sr * 0.28, sy + sr * 0.28),
                   (sx, sy + sr), (sx - sr * 0.28, sy + sr * 0.28),
                   (sx - sr, sy), (sx - sr * 0.28, sy - sr * 0.28)],
                  fill=(255, 255, 255, 225))
    img.alpha_composite(overlay)
    return img.convert("RGB").convert("RGBA")  # fully opaque square icon


def main():
    icon = draw_icon()
    outputs = {
        os.path.join(ROOT, "assets", "jelly.png"): 512,
        os.path.join(ROOT, "CCJellyBouncePreferences", "Resources", "icon.png"): 29,
        os.path.join(ROOT, "CCJellyBouncePreferences", "Resources", "icon@2x.png"): 58,
        os.path.join(ROOT, "CCJellyBouncePreferences", "Resources", "icon@3x.png"): 87,
        os.path.join(ROOT, "CCJellyBouncePreferences", "Resources", "jelly.png"): 512,
    }
    for path, size in outputs.items():
        os.makedirs(os.path.dirname(path), exist_ok=True)
        icon.resize((size, size), Image.LANCZOS).save(path, "PNG", optimize=True)
        print("wrote", os.path.relpath(path, ROOT), f"{size}x{size}")


if __name__ == "__main__":
    main()

# Draws the Inspector app icon: the mountain and campfire artwork from René's Vector app icon
# (without its Bézier curves), the PCB tracks and gold vias of the earlier PCB Review icon,
# and the letters IN in the Space Age font in the center.
# Usage: python3 Icon/make-icon.py <output folder> [font .ttf] [text]  (default: the bundled Space Age, "In")
#   writes foreground.png (for Icon/AppIcon.icon), full.png (square artwork) and
#   AppIcon.png (legacy macOS tile, for Sources/Inspector/Resources/AppIcon.png).
import sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ARTWORK = os.path.join(HERE, "..", "Sources", "Inspector", "Resources", "About", "AboutArtwork.jpg")
S = 4            # supersampling
N = 1024
out = sys.argv[1]
font_path = sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "..", "Sources", "Inspector", "Resources", "Fonts", "SpaceAge.ttf")
# Typed "In": in Space Age the lowercase n is the diagonal N shape, so this reads as IN.
TEXT = sys.argv[3] if len(sys.argv) > 3 else "In"

TRACK = (255, 255, 255, 215)
GOLD = (226, 184, 96, 255)
HOLE = (24, 30, 42, 255)
LETTER = (255, 255, 255, 255)


def s(v):
    return int(round(v * S))


def artwork():
    # The same framing as Vector's icon: a 522 px square of the 640×800 artwork, from the
    # mountain down to the campfire.
    art = Image.open(ARTWORK).convert("RGB")
    return art.crop((63, 172, 585, 694)).resize((N, N), Image.LANCZOS).convert("RGBA")


def foreground():
    W = N * S
    im = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def line(pts, color, w):
        pts = [(s(x), s(y)) for x, y in pts]
        d.line(pts, fill=color, width=s(w), joint="curve")
        for p in pts:
            d.ellipse([p[0] - s(w / 2), p[1] - s(w / 2), p[0] + s(w / 2), p[1] + s(w / 2)], fill=color)

    def via(x, y, r=24, hole=10):
        d.ellipse([s(x - r), s(y - r), s(x + r), s(y + r)], fill=GOLD)
        d.ellipse([s(x - hole), s(y - hole), s(x + hole), s(y + hole)], fill=HOLE)

    # The PCB tracks of the earlier icon, with 45° bends, running off the edges: one coming
    # down from the top, and three coming up from the bottom.
    T = 20
    line([(470, -20), (470, 164)], TRACK, T); via(470, 164)

    def up(pts):
        # The earlier icon's left-hand tracks, turned to come up from the bottom edge, left of
        # the campfire.
        return [(y - 230, N - x) for x, y in pts]

    line(up([(-20, 300), (150, 300), (210, 360), (210, 420)]), TRACK, T); via(*up([(210, 420)])[0])
    line(up([(-20, 390), (100, 390), (140, 430), (140, 600)]), TRACK, T); via(*up([(140, 600)])[0])
    line(up([(-20, 740), (170, 740), (230, 680)]), TRACK, T); via(*up([(230, 680)])[0])

    # A soft shadow under the tracks and the letter, so they stand out from the artwork.
    letter = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ld = ImageDraw.Draw(letter)
    # Size the font so the text is at most 460 px tall and 640 px wide.
    probe = ImageFont.truetype(font_path, 1000)
    pb = ld.textbbox((0, 0), TEXT, font=probe)
    k = min(s(460) / (pb[3] - pb[1]), s(600) / (pb[2] - pb[0]))
    font = ImageFont.truetype(font_path, int(1000 * k))
    box = ld.textbbox((0, 0), TEXT, font=font)
    x = (W - (box[2] - box[0])) / 2 - box[0]
    y = (W - (box[3] - box[1])) / 2 - box[1]
    ld.text((x, y), TEXT, font=font, fill=LETTER)
    im.alpha_composite(letter)

    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    shadow.putalpha(im.getchannel("A").point(lambda a: int(a * 0.55)))
    small = shadow.resize((N // 2, N // 2), Image.LANCZOS).filter(ImageFilter.GaussianBlur(6))
    result = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    result.alpha_composite(small.resize((W, W)), (0, s(6)))
    result.alpha_composite(im)
    return result.resize((N, N), Image.LANCZOS)


def squircle_mask(size, n=4.2):
    W = size * S
    m = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(m)
    h = W / 2
    for y in range(W):
        v = abs((y + 0.5 - h) / h) ** n
        if v >= 1:
            continue
        xr = (1 - v) ** (1 / n) * h
        d.line([(int(h - xr), y), (int(h + xr), y)], fill=255)
    return m.resize((size, size), Image.LANCZOS)


bg = artwork()
fg = foreground()
os.makedirs(out, exist_ok=True)
# The .icon gets the artwork and the drawing as one layer (the system adds its own shape and light).
full = bg.copy(); full.alpha_composite(fg)
full.save(os.path.join(out, "foreground.png"))
full.save(os.path.join(out, "full.png"))
# Legacy .icns artwork: the macOS squircle on Apple's grid (824 pt in 1024), no frame, no border.
tile = full.resize((824, 824), Image.LANCZOS)
tile.putalpha(squircle_mask(824))
canvas = Image.new("RGBA", (N, N), (0, 0, 0, 0))
canvas.alpha_composite(tile, (100, 100))
canvas.save(os.path.join(out, "AppIcon.png"))

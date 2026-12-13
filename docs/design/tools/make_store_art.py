"""Build the store images from the Ribbon B (same geometry as make_app_icon.py).

Run from the repo root:  python3 docs/design/tools/make_store_art.py
Needs rsvg-convert (librsvg) and Pillow. Writes docs/store/art/:

- play-icon-512.png: Google Play's high-res icon, 512 x 512, 32-bit PNG, full
  square (Play rounds the corners itself) - support.google.com/googleplay/
  android-developer/answer/9866151
- appstore-icon-1024.png: the App Store icon, 1024 x 1024, no transparency -
  developer.apple.com/design/human-interface-guidelines/app-icons
- play-feature-graphic.png: Play's feature graphic, 1024 x 500, no transparency
  (same Play help page). Key content sits away from the edges, as Play may crop.
"""

import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from make_app_icon import ROOT, VIOLET, logo, render, tile  # noqa: E402

OUT = ROOT / "docs/store/art"
FONTS = ROOT / "app/assets/fonts"


def mark(px):
    """The B alone, white on transparent, on the 100-unit grid."""
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">{logo()}</svg>"""
    return render(svg, px)


def font(name, size, variation=None):
    f = ImageFont.truetype(str(FONTS / name), size)
    if variation:
        f.set_variation_by_name(variation)
    return f


def feature_graphic():
    w, h = 1024, 500
    img = Image.new("RGB", (w, h), VIOLET)
    draw = ImageDraw.Draw(img)
    # Soft rings, as on the Home header (FOUNDATIONS "soft glow").
    for r, a in ((260, 22), (200, 30), (140, 38)):
        ring = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(ring).ellipse(
            (w - 120 - r, -60 - r, w - 120 + r, -60 + r),
            outline=(255, 255, 255, a),
            width=3,
        )
        img.paste(ring, (0, 0), ring)
    b = mark(300).convert("RGBA")
    img.paste(b, (80, 100), b)
    word = font("Sora-Variable.ttf", 128, b"Bold")
    draw.text((410, 118), "Bota", font=word, fill="#FFFFFF")
    line = font("Inter-SemiBold.ttf", 38)
    draw.text((416, 290), "Book appointments", font=line, fill="#FFFFFF")
    draw.text((416, 336), "in Addis Ababa", font=line, fill="#EBE1FB")
    img.save(OUT / "play-feature-graphic.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    render(tile(), 512).convert("RGBA").save(OUT / "play-icon-512.png")
    render(tile(), 1024).convert("RGB").save(OUT / "appstore-icon-1024.png")
    feature_graphic()
    print("Store art written to", OUT)

"""Frame the raw phone screenshots for the stores.

Run from the repo root:  python3 docs/design/tools/make_store_screens.py
Reads docs/store/screens/raw/NN_name.png (from docs/store/capture.sh) and
writes docs/store/screens/play/ and docs/store/screens/appstore/.

- Google Play phone screenshots: 1080 x 1920 here (16:9). Play refuses a long
  side more than twice the short side, which the A06's 720 x 1600 breaks.
  support.google.com/googleplay/android-developer/answer/9866151
- App Store: 1320 x 2868 (6.9-inch iPhone), the size Apple asks for first.
  developer.apple.com/help/app-store-connect/reference/screenshot-specifications
- The Android status and navigation bars are cropped off, so nothing shows
  another platform (App Review Guideline 2.3.3).
"""

import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from make_app_icon import ROOT, VIOLET  # noqa: E402

RAW = ROOT / "docs/store/screens/raw"
FONTS = ROOT / "app/assets/fonts"
SIZES = {"play": (1080, 1920), "appstore": (1320, 2868)}

CAPTIONS = {
    "01_home": "Book any appointment\nin Addis Ababa",
    "02_business": "See prices, photos\nand reviews",
    "03_time": "Pick a free time\nthat suits you",
    "04_pay": "Hold it with a\nsmall deposit",
    "05_bookings": "All your bookings\nin one place",
    "06_business_today": "Run your business\nfrom your phone",
}

# Share of the raw height taken by Android's status bar and the 3-button
# navigation bar on the A06 (720 x 1600: 24 dp and 48 dp at 2x).
TOP_CROP = 0.034
BOTTOM_CROP = 0.06


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, *img.size), radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def frame(raw, caption, size):
    w, h = size
    shot = raw.convert("RGB")
    sw, sh = shot.size
    shot = shot.crop((0, round(sh * TOP_CROP), sw, round(sh * (1 - BOTTOM_CROP))))
    canvas = Image.new("RGB", size, VIOLET)
    draw = ImageDraw.Draw(canvas)
    title = ImageFont.truetype(str(FONTS / "Inter-Bold.ttf"), round(w * 0.066))
    draw.multiline_text(
        (w / 2, h * 0.045), caption, font=title, fill="#FFFFFF", anchor="ma",
        align="center", spacing=round(w * 0.012),
    )
    top = round(h * 0.17)
    max_w, max_h = round(w * 0.84), h - top - round(h * 0.03)
    scale = min(max_w / shot.width, max_h / shot.height)
    shot = shot.resize((round(shot.width * scale), round(shot.height * scale)), Image.LANCZOS)
    shot = rounded(shot, round(w * 0.045))
    canvas.paste(shot, ((w - shot.width) // 2, top), shot)
    return canvas


def main():
    raws = sorted(RAW.glob("*.png"))
    if not raws:
        sys.exit(f"No screenshots in {RAW}. Run docs/store/capture.sh first.")
    for store, size in SIZES.items():
        out = ROOT / "docs/store/screens" / store
        out.mkdir(parents=True, exist_ok=True)
        for p in raws:
            caption = CAPTIONS.get(p.stem, "")
            frame(Image.open(p), caption, size).save(out / p.name)
    print(f"Framed {len(raws)} screenshots for {', '.join(SIZES)}.")


if __name__ == "__main__":
    main()

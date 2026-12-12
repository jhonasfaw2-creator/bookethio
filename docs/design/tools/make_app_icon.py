"""Build BOTA's app icon (the Ribbon B on violet) for Android and iOS.

Run from the repo root:  python3 docs/design/tools/make_app_icon.py
Needs rsvg-convert (librsvg) and Pillow.

The logo geometry is the one in docs/design/FOUNDATIONS.md ("Logo: the
Ribbon B"), on its 100-unit grid, with the colours for the violet tile.

Android uses an adaptive icon (developer.android.com/develop/ui/views/
launch/icon_design_adaptive): a 108 dp foreground over a violet background,
where only the middle 72 dp is sure to show, plus a monochrome layer for
Android 13 themed icons. Older Android gets a plain rounded square.
"""

import io
import json
import pathlib
import subprocess

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[3]
RES = ROOT / "app/android/app/src/main/res"
IOS = ROOT / "app/ios/Runner/Assets.xcassets/AppIcon.appiconset"

VIOLET = "#914DE6"


def logo(front="#FFFFFF", loop="#D9C4F7", fold="#EBE1FB", loop_opacity=1.0):
    """The Ribbon B on the 100-unit grid."""
    return f"""
  <defs>
    <clipPath id="cl"><rect x="36.5" y="0" width="70" height="100"/></clipPath>
    <clipPath id="ca"><rect x="24.8" y="0" width="80" height="100"/></clipPath>
    <clipPath id="cb"><rect x="24.8" y="0" width="11.8" height="100"/></clipPath>
  </defs>
  <g clip-path="url(#cl)" opacity="{loop_opacity}">
    <path d="M36 51H58.25A11.25 11.25 0 0 1 58.25 73.5H36" fill="none"
          stroke="{loop}" stroke-width="11"/>
  </g>
  <path d="M30.7 79V36.2A9 9 0 0 1 39.7 27.2H52.75A12.05 12.05 0 0 1 52.75 51.3H46"
        fill="none" stroke="{front}" stroke-width="11.8" stroke-linejoin="round"/>
  <path d="M52.75 51.3H46C39 51.3 31 54.5 23 61" clip-path="url(#ca)" fill="none"
        stroke="{front}" stroke-width="11.8"/>
  <path d="M52.75 51.3H46C39 51.3 31 54.5 23 61" clip-path="url(#cb)" fill="none"
        stroke="{fold}" stroke-width="11.8"/>"""


def tile(radius=0):
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <rect width="100" height="100" rx="{radius}" fill="{VIOLET}"/>{logo()}
</svg>"""


def round_tile():
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <circle cx="50" cy="50" r="50" fill="{VIOLET}"/>{logo()}
</svg>"""


def adaptive(mono=False):
    """108-unit canvas; the 100 grid is scaled into the middle 72."""
    k = 0.72
    off = 54 - 50 * k
    body = (
        logo("#FFFFFF", "#FFFFFF", "#FFFFFF", loop_opacity=0.55)
        if mono
        else logo()
    )
    return f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108">
  <g transform="translate({off} {off}) scale({k})">{body}</g>
</svg>"""


def render(svg, px):
    png = subprocess.run(
        ["rsvg-convert", "-w", str(px), "-h", str(px)],
        input=svg.encode(),
        capture_output=True,
        check=True,
    ).stdout
    return Image.open(io.BytesIO(png))


DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def android():
    for name, scale in DENSITIES.items():
        d = RES / f"mipmap-{name}"
        d.mkdir(parents=True, exist_ok=True)
        render(tile(radius=22), round(48 * scale)).save(d / "ic_launcher.png")
        render(round_tile(), round(48 * scale)).save(d / "ic_launcher_round.png")
        fg = round(108 * scale)
        render(adaptive(), fg).save(d / "ic_launcher_foreground.png")
        render(adaptive(mono=True), fg).save(d / "ic_launcher_monochrome.png")

    any_dpi = RES / "mipmap-anydpi-v26"
    any_dpi.mkdir(exist_ok=True)
    xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
"""
    (any_dpi / "ic_launcher.xml").write_text(xml)
    (any_dpi / "ic_launcher_round.xml").write_text(xml)
    (RES / "values/ic_launcher_background.xml").write_text(
        f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{VIOLET}</color>
</resources>
"""
    )


def ios():
    contents = json.loads((IOS / "Contents.json").read_text())
    big = render(tile(), 1024).convert("RGB")  # App Store icons have no alpha.
    for image in contents["images"]:
        name = image.get("filename")
        if not name:
            continue
        side = float(image["size"].split("x")[0]) * int(image["scale"][0])
        big.resize((round(side), round(side)), Image.LANCZOS).save(IOS / name)


if __name__ == "__main__":
    android()
    ios()
    print("App icons written.")

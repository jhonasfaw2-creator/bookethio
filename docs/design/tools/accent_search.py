"""Find the brand accent that stays distinct from the status colours for everyone.

For every hue (5 degree steps) it takes the most vivid OKLCH colour whose white text passes
4.6:1 (WCAG AA is 4.5:1), simulates normal vision, protanopia, deuteranopia and tritanopia
(Machado et al. 2009, severity 1.0), and scores the hue by its smallest OKLab distance to the
error, success, warning and ink colours. Highest score wins.

Run: python3 docs/design/tools/accent_search.py
"""

import math

STATUS = {"error": "#D92D20", "success": "#0E8345", "warning": "#B25E09", "ink": "#222222"}
MIN_WHITE_TEXT = 4.6
CHROMAS = (0.22, 0.20, 0.18, 0.16)

# Machado, Oliveira and Fernandes (2009), severity 1.0, applied to linear sRGB.
VISION = {
    "normal": [[1, 0, 0], [0, 1, 0], [0, 0, 1]],
    "protan": [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
    "deutan": [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]],
    "tritan": [[1.255528, -0.076749, -0.178779], [-0.078411, 0.930809, 0.147602], [0.004733, 0.691367, 0.303900]],
}


def to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def to_srgb(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def linear_rgb(hex_colour):
    return [to_linear(int(hex_colour[i : i + 2], 16) / 255) for i in (1, 3, 5)]


def oklab(lin):
    r, g, b = lin
    l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (
        0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    )


def oklch_to_hex(lightness, chroma, hue):
    """The sRGB hex for an OKLCH colour, or None when it is outside sRGB."""
    a = chroma * math.cos(math.radians(hue))
    b = chroma * math.sin(math.radians(hue))
    l = (lightness + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (lightness - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (lightness - 0.0894841775 * a - 1.2914855480 * b) ** 3
    rgb = [
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    ]
    if any(x < -1e-4 or x > 1 + 1e-4 for x in rgb):
        return None
    return "#" + "".join(f"{round(max(0, min(1, to_srgb(x))) * 255):02X}" for x in rgb)


def contrast(a, b):
    def lum(h):
        r, g, bl = linear_rgb(h)
        return 0.2126 * r + 0.7152 * g + 0.0722 * bl

    hi, lo = sorted((lum(a), lum(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def seen_as(hex_colour, vision):
    v = linear_rgb(hex_colour)
    matrix = VISION[vision]
    return [max(0, min(1, sum(matrix[i][j] * v[j] for j in range(3)))) for i in range(3)]


def worst_distance(hex_colour):
    return min(
        math.dist(oklab(seen_as(hex_colour, k)), oklab(seen_as(other, k)))
        for other in STATUS.values()
        for k in VISION
    )


def candidate(hue):
    for chroma in CHROMAS:
        for step in range(75, 35, -1):
            hx = oklch_to_hex(step / 100, chroma, hue)
            if hx and contrast("#FFFFFF", hx) >= MIN_WHITE_TEXT:
                return hx
    return None


if __name__ == "__main__":
    results = []
    for hue in range(0, 360, 5):
        hx = candidate(hue)
        if hx:
            results.append((worst_distance(hx), hue, hx))
    results.sort(reverse=True)
    for score, hue, hx in results[:8]:
        print(f"hue {hue:3}  {hx}  white text {contrast('#FFFFFF', hx):.2f}:1  worst distance {score:.3f}")
    for name, hx in (("Airbnb Rausch", "#FF385C"), ("terracotta", "#C8441F")):
        print(f"{name:13} {hx}  white text {contrast('#FFFFFF', hx):.2f}:1  worst distance {worst_distance(hx):.3f}")

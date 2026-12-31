"""Builds the home screen widgets' artwork from the Home artwork.

    python tool/build_widget_art.py

Needs Pillow and NumPy. Writes res/drawable-nodpi/widget_<size>_<sky>.webp, plus
a _front layer for the wide widget holding only the Kaaba, palms and mountains,
which the widget draws over the time and the prayer arc.

PrayerWidgetArt.kt places each picture by its centre column and ground line, so
CENTRE_DP, GROUND_DP and PX_PER_DP below must match the constants there.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'android/app/src/main/res/drawable-nodpi'
SKIES = {'dawn': 'dawn', 'day': 'daytime', 'evening': 'evening', 'night': 'night'}
PX_PER_DP = 3

# Positions in the 1254 px artwork, measured on a 400 unit grid.
PALM_END, KAABA_START, KAABA_CENTRE, KAABA_END, PALM_START, GROUND = 66, 143, 199.7, 256, 304, 322


def compose(art, left_gap, right_gap, dp_per_unit, half_dp, above_dp, below_dp):
    """Centres the Kaaba, resizing only the empty desert between it and the palms."""
    unit = art.width / 400
    height = art.height

    def piece(start, end, width=None):
        part = art.crop((round(start * unit), 0, round(end * unit), height))
        return part if width is None else part.resize((round(width * unit), height), Image.LANCZOS)

    left = [piece(0, PALM_END), piece(PALM_END, KAABA_START, left_gap)]
    right = [piece(KAABA_END, PALM_START, right_gap), piece(PALM_START, 400)]
    # Continue the desert past the artwork's edges with its mirror image.
    parts = ([ImageOps.mirror(part) for part in reversed(left)] + left +
             [piece(KAABA_START, KAABA_END)] + right +
             [ImageOps.mirror(part) for part in reversed(right)])
    full = Image.new('RGB', (sum(part.width for part in parts), height))
    x = 0
    for part in parts:
        full.paste(part, (x, 0))
        x += part.width
    centre = (2 * (PALM_END + left_gap) + KAABA_CENTRE - KAABA_START) * unit
    px = unit / dp_per_unit
    box = (centre - half_dp * px, GROUND * unit - above_dp * px,
           centre + half_dp * px, GROUND * unit + below_dp * px)
    assert box[0] >= 0 and box[1] >= 0 and box[2] <= full.width and box[3] <= height, box
    size = (2 * half_dp * PX_PER_DP, (above_dp + below_dp) * PX_PER_DP)
    return full.resize(size, Image.LANCZOS, box=box)


def foreground(scene, night, above_dp):
    """Everything that is not sky, by comparing each pixel with its row's sky colour."""
    pixels = np.asarray(scene).astype(float)
    height, width, _ = pixels.shape
    # Nothing but sky and stars is this far above the ground.
    first = (above_dp - 78) * PX_PER_DP
    step = np.abs(pixels[6:] - pixels[:-6]).sum(2)
    ridge = np.full(width, height)
    for x in range(width):
        hits = np.nonzero(step[first:, x] > (18 if night else 40))[0]
        if len(hits):
            ridge[x] = first + hits[0]
    alpha = np.ones((height, width))
    alpha[:first] = 0
    low, high = (9, 20) if night else (22, 55)
    for y in range(first, height):
        sky = pixels[y][ridge > y + 9]
        if len(sky) > 40:
            difference = np.abs(pixels[y] - np.median(sky, 0)).sum(1)
            alpha[y] = np.clip((difference - low) / (high - low), 0, 1)
    pixels[alpha == 0] = 0
    layer = Image.fromarray(pixels.astype('uint8'))
    layer.putalpha(Image.fromarray((alpha * 255).astype('uint8')))
    return layer


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for sky, name in SKIES.items():
        art = Image.open(ROOT / f'Images/homepage-{name}.png').convert('RGB')
        wide = compose(art, 162, 158, 340 / 568, 304, 186, 9)
        small = compose(art, 77, 78, 160 / 252, 126, 200, 16)
        wide.save(OUT / f'widget_wide_{sky}.webp', quality=86, method=6)
        foreground(wide, sky == 'night', 186).save(
            OUT / f'widget_wide_{sky}_front.webp', quality=86, method=6)
        small.save(OUT / f'widget_small_{sky}.webp', quality=86, method=6)


if __name__ == '__main__':
    main()

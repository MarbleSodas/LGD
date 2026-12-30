#!/usr/bin/env python3
"""Generate cohesive pastel pixel-art placeholder PNGs from assets/palette/master_palette.json.

Produces:
- 32x32 item icons in assets/placeholders/
- Building & resource node sprites matching their footprint proportions
- 32x48 NPC sprites and 64x64 NPC portraits
"""

from __future__ import annotations

import json
import math
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
PALETTE_PATH = ROOT / "assets" / "palette" / "master_palette.json"
OUT_DIR = ROOT / "assets" / "placeholders"


def load_palette() -> tuple[tuple[int, int, int, int], dict[str, list[tuple[int, int, int, int]]]]:
    data = json.loads(PALETTE_PATH.read_text(encoding="utf-8"))

    def hex_to_rgba(h: str) -> tuple[int, int, int, int]:
        h = h.lstrip("#")
        return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), 255)

    outline = hex_to_rgba(data["outline"])
    ramps = {
        name: [hex_to_rgba(c) for c in info["steps"]]
        for name, info in data["ramps"].items()
    }
    return outline, ramps


OUTLINE, R = load_palette()
CLEAR = (0, 0, 0, 0)


def new_img(w: int, h: int) -> Image.Image:
    return Image.new("RGBA", (w, h), CLEAR)


def add_outline(img: Image.Image, color: tuple[int, int, int, int] = OUTLINE) -> Image.Image:
    """Apply a crisp 1px 4-neighbor colored outline around opaque pixels."""
    w, h = img.size
    src = img.load()
    out = img.copy()
    dst = out.load()
    for y in range(h):
        for x in range(w):
            if src[x, y][3] > 0:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and src[nx, ny][3] > 0:
                    dst[x, y] = color
                    break
    return out


def save(img: Image.Image, name: str, outline: bool = True) -> None:
    if outline:
        img = add_outline(img)
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    img.save(OUT_DIR / f"{name}.png", "PNG")


def px(img: Image.Image, x: int, y: int, c: tuple[int, int, int, int]) -> None:
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), c)


def rect(draw: ImageDraw.ImageDraw, x0: int, y0: int, x1: int, y1: int, fill) -> None:
    draw.rectangle([x0, y0, x1, y1], fill=fill)


def sparkle(img: Image.Image, cx: int, cy: int, color) -> None:
    px(img, cx, cy, color)
    px(img, cx - 1, cy, color)
    px(img, cx + 1, cy, color)
    px(img, cx, cy - 1, color)
    px(img, cx, cy + 1, color)


def draw_face_base(draw: ImageDraw.ImageDraw, cx: int, cy: int, rx: int, ry: int, skin_ramp) -> None:
    draw.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=skin_ramp[2])
    draw.ellipse([cx - rx + 2, cy - ry + 2, cx + rx - 2, cy + ry - 4], fill=skin_ramp[1])
    draw.ellipse([cx - rx + 5, cy - ry + 4, cx, cy - 2], fill=skin_ramp[0])


# ==============================================================================
# ITEM ICONS (32x32)
# ==============================================================================

def make_item_icons() -> None:
    # dandelion_fiber: braided golden-cream rope/spool
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.ellipse([6, 8, 25, 24], fill=R["parchment"][2])
    d.ellipse([8, 10, 23, 21], fill=R["parchment"][1])
    for i in range(0, 14, 3):
        d.arc([7, 8 + i // 2, 24, 18 + i // 2], 15, 165, fill=R["gold"][3], width=1)
        d.arc([7, 7 + i // 2, 24, 17 + i // 2], 15, 165, fill=R["parchment"][0], width=1)
    d.ellipse([12, 13, 19, 18], fill=R["wood"][3])
    d.line([21, 18, 26, 23], fill=R["gold"][2], width=2)
    d.line([22, 17, 27, 22], fill=R["parchment"][0], width=1)
    save(im, "dandelion_fiber")

    # scrap_ore: rough stone chunk with metallic veins
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.polygon([(7, 20), (10, 10), (19, 7), (26, 14), (24, 24), (13, 26)], fill=R["stone"][3])
    d.polygon([(10, 10), (19, 7), (22, 14), (12, 17)], fill=R["stone"][1])
    d.polygon([(10, 10), (19, 7), (15, 12)], fill=R["stone"][0])
    d.polygon([(13, 14), (17, 12), (18, 16), (14, 18)], fill=R["metal"][2])
    d.polygon([(19, 17), (23, 16), (22, 20), (18, 20)], fill=R["metal"][3])
    px(im, 14, 14, R["metal"][0])
    px(im, 20, 17, R["metal"][0])
    px(im, 12, 22, R["russet"][3])
    px(im, 13, 22, R["russet"][2])
    save(im, "scrap_ore")

    # metal_parts: tidy gear + bolt
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    cx, cy = 15, 16
    for i in range(8):
        ang = i * math.pi / 4
        tx = int(round(cx + math.cos(ang) * 9))
        ty = int(round(cy + math.sin(ang) * 9))
        rect(d, tx - 2, ty - 2, tx + 2, ty + 2, R["metal"][3])
    d.ellipse([cx - 8, cy - 8, cx + 8, cy + 8], fill=R["metal"][2])
    d.ellipse([cx - 7, cy - 7, cx + 6, cy + 6], fill=R["metal"][1])
    d.ellipse([cx - 3, cy - 3, cx + 3, cy + 3], fill=CLEAR)
    d.ellipse([cx - 4, cy - 4, cx + 4, cy + 4], outline=R["metal"][4])
    # bolt accent
    rect(d, 21, 7, 25, 10, R["metal"][0])
    rect(d, 22, 10, 24, 14, R["metal"][3])
    sparkle(im, 11, 12, R["metal"][0])
    save(im, "metal_parts")

    # wish_shard: glowing crystal shard
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.polygon([(16, 4), (24, 14), (19, 27), (12, 27), (8, 15)], fill=R["gold"][3])
    d.polygon([(16, 4), (16, 26), (12, 27), (8, 15)], fill=R["gold"][1])
    d.polygon([(16, 4), (19, 13), (16, 20), (12, 14)], fill=R["gold"][0])
    d.polygon([(20, 14), (24, 14), (19, 27), (16, 26)], fill=R["water"][2])
    sparkle(im, 23, 8, R["gold"][0])
    save(im, "wish_shard")

    # wish_fertilizer: cozy pouch of golden soil
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.polygon([(11, 9), (21, 9), (18, 12), (14, 12)], fill=R["parchment"][2])
    d.rounded_rectangle([7, 11, 24, 27], radius=5, fill=R["wood"][2])
    d.rounded_rectangle([9, 13, 22, 25], radius=4, fill=R["wood"][1])
    d.line([11, 11, 20, 11], fill=R["meadow"][3], width=2)
    d.ellipse([12, 16, 19, 23], fill=R["meadow"][2])
    d.ellipse([14, 18, 17, 21], fill=R["gold"][1])
    px(im, 15, 19, R["gold"][0])
    save(im, "wish_fertilizer")

    # super_wish_nectar: glowing teardrop bottle
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    rect(d, 13, 5, 18, 9, R["wood"][2])
    rect(d, 12, 9, 19, 11, R["metal"][1])
    d.ellipse([7, 11, 24, 27], fill=R["water"][1])
    d.ellipse([9, 14, 22, 25], fill=R["gold"][2])
    d.ellipse([10, 16, 21, 24], fill=R["gold"][0])
    d.ellipse([10, 14, 13, 18], fill=R["parchment"][0])
    sparkle(im, 24, 9, R["gold"][0])
    sparkle(im, 8, 9, R["water"][0])
    save(im, "super_wish_nectar")

    # wish_block: compressed golden tuft cube
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    # top
    d.polygon([(16, 6), (26, 12), (16, 18), (6, 12)], fill=R["gold"][0])
    # left
    d.polygon([(6, 12), (16, 18), (16, 27), (6, 21)], fill=R["gold"][2])
    # right
    d.polygon([(16, 18), (26, 12), (26, 21), (16, 27)], fill=R["gold"][3])
    # soft tuft stripes
    d.line([10, 15, 10, 22], fill=R["parchment"][0], width=1)
    d.line([20, 16, 20, 24], fill=R["gold"][4], width=1)
    sparkle(im, 16, 11, R["parchment"][0])
    save(im, "wish_block")

    # dandelion_infusion_tea: warm teacup with golden tea & steam
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    # saucer
    d.ellipse([6, 22, 25, 27], fill=R["parchment"][2])
    # handle
    d.arc([20, 14, 27, 22], -70, 90, fill=R["parchment"][1], width=2)
    # cup body
    d.rounded_rectangle([8, 13, 22, 24], radius=3, fill=R["parchment"][1])
    d.rounded_rectangle([9, 14, 16, 23], radius=2, fill=R["parchment"][0])
    # tea surface
    d.ellipse([9, 12, 21, 16], fill=R["gold"][2])
    d.ellipse([11, 13, 19, 15], fill=R["gold"][1])
    # leaf/petal
    d.line([12, 9, 12, 6], fill=R["parchment"][0], width=1)
    d.line([16, 9, 17, 5], fill=R["parchment"][0], width=1)
    d.line([19, 10, 20, 7], fill=R["parchment"][0], width=1)
    save(im, "dandelion_infusion_tea")

    # chamomile_dandelion_tea: teacup with chamomile flower
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.ellipse([6, 22, 25, 27], fill=R["berry"][1])
    d.arc([20, 14, 27, 22], -70, 90, fill=R["parchment"][1], width=2)
    d.rounded_rectangle([8, 13, 22, 24], radius=3, fill=R["parchment"][0])
    d.ellipse([9, 12, 21, 16], fill=R["gold"][3])
    # chamomile blossom beside cup
    d.ellipse([5, 19, 13, 26], fill=R["parchment"][0])
    d.ellipse([8, 21, 10, 23], fill=R["gold"][2])
    d.line([13, 9, 14, 5], fill=R["parchment"][0], width=1)
    d.line([17, 9, 18, 6], fill=R["parchment"][0], width=1)
    save(im, "chamomile_dandelion_tea")

    # willow_wrench: wooden handle wrench with leafy vine
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.line([8, 24, 21, 11], fill=R["metal"][2], width=5)
    d.line([8, 24, 21, 11], fill=R["metal"][1], width=3)
    d.ellipse([17, 5, 27, 15], fill=R["metal"][2])
    d.polygon([(22, 6), (28, 6), (26, 12), (21, 11)], fill=CLEAR)
    d.ellipse([5, 21, 12, 27], fill=R["wood"][2])
    # willow leaf wrap
    d.polygon([(12, 16), (17, 15), (15, 20)], fill=R["meadow"][2])
    d.polygon([(13, 20), (18, 22), (14, 23)], fill=R["meadow"][1])
    save(im, "willow_wrench")

    # echo_petals: delicate translucent plum/berry petals
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.ellipse([8, 6, 18, 18], fill=R["plum"][1])
    d.ellipse([14, 9, 25, 21], fill=R["berry"][0])
    d.ellipse([9, 14, 20, 26], fill=R["plum"][0])
    d.ellipse([15, 16, 22, 24], fill=R["berry"][1])
    sparkle(im, 16, 12, R["parchment"][0])
    sparkle(im, 23, 7, R["gold"][0])
    save(im, "echo_petals")

    # bicycle: cute mint/wood bicycle
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.ellipse([4, 16, 13, 25], outline=R["ink"][2], width=2)
    d.ellipse([18, 16, 27, 25], outline=R["ink"][2], width=2)
    d.line([8, 20, 14, 14], fill=R["water"][3], width=2)
    d.line([14, 14, 21, 14], fill=R["water"][3], width=2)
    d.line([14, 14, 15, 21], fill=R["water"][2], width=2)
    d.line([8, 20, 15, 21], fill=R["water"][2], width=2)
    d.line([22, 20, 20, 10], fill=R["water"][3], width=2)
    d.line([18, 10, 23, 9], fill=R["russet"][3], width=2)  # handlebar
    rect(d, 11, 12, 16, 14, R["russet"][2])  # seat
    save(im, "bicycle")

    # nurses_thermos: cozy cream & berry thermos
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([10, 8, 22, 27], radius=3, fill=R["parchment"][1])
    rect(d, 10, 13, 22, 22, R["berry"][2])
    rect(d, 11, 6, 21, 9, R["metal"][1])
    # little heart/cross emblem
    rect(d, 15, 15, 17, 20, R["parchment"][0])
    rect(d, 13, 17, 19, 18, R["parchment"][0])
    save(im, "nurses_thermos")

    # refactor_patch: iron-on fabric patch with neat code braces
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([6, 8, 26, 24], radius=4, fill=R["forest"][2])
    d.rounded_rectangle([8, 10, 24, 22], radius=3, outline=R["gold"][1], width=1)
    d.line([11, 16, 13, 13], fill=R["parchment"][0], width=1)
    d.line([11, 16, 13, 19], fill=R["parchment"][0], width=1)
    d.line([21, 16, 19, 13], fill=R["parchment"][0], width=1)
    d.line([21, 16, 19, 19], fill=R["parchment"][0], width=1)
    d.line([15, 19, 17, 13], fill=R["gold"][1], width=1)
    save(im, "refactor_patch")

    # paper_crown: folded golden paper crown
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.polygon([(6, 23), (6, 11), (11, 16), (16, 8), (21, 16), (26, 11), (26, 23)], fill=R["gold"][2])
    d.polygon([(7, 22), (7, 13), (11, 17), (16, 10), (16, 22)], fill=R["gold"][1])
    rect(d, 7, 20, 25, 22, R["gold"][3])
    sparkle(im, 16, 14, R["berry"][1])
    save(im, "paper_crown")

    # developer_duck: cute yellow rubber ducky
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.ellipse([6, 15, 24, 26], fill=R["gold"][2])
    d.ellipse([8, 17, 21, 24], fill=R["gold"][1])
    d.ellipse([14, 7, 25, 18], fill=R["gold"][1])
    d.polygon([(24, 12), (29, 14), (24, 16)], fill=R["russet"][2])  # beak
    d.ellipse([11, 18, 18, 22], fill=R["gold"][0])  # wing
    px(im, 21, 11, R["ink"][3])  # eye
    save(im, "developer_duck")

    # stethoscope_charm: tiny silver/berry stethoscope
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.arc([8, 6, 20, 18], 0, 180, fill=R["metal"][2], width=2)
    d.line([9, 6, 11, 6], fill=R["berry"][2], width=2)
    d.line([17, 6, 19, 6], fill=R["berry"][2], width=2)
    d.line([14, 18, 14, 23], fill=R["metal"][2], width=2)
    d.line([14, 23, 21, 22], fill=R["metal"][2], width=2)
    d.ellipse([19, 17, 26, 24], fill=R["metal"][1])
    d.ellipse([21, 19, 24, 22], fill=R["berry"][1])
    save(im, "stethoscope_charm")

    # mouse_hat: tiny cozy acorn-cap / meadow hat
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.ellipse([5, 18, 27, 25], fill=R["wood"][2])
    d.ellipse([9, 10, 23, 22], fill=R["berry"][2])
    d.ellipse([11, 12, 18, 18], fill=R["berry"][1])
    rect(d, 10, 17, 22, 19, R["gold"][1])
    d.line([16, 10, 17, 6], fill=R["wood"][3], width=2)
    save(im, "mouse_hat")

    # mouse_scarf: soft knitted striped scarf
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([6, 11, 25, 17], radius=3, fill=R["berry"][2])
    rect(d, 10, 11, 12, 17, R["parchment"][0])
    rect(d, 18, 11, 20, 17, R["parchment"][0])
    d.rounded_rectangle([18, 15, 24, 26], radius=2, fill=R["berry"][1])
    rect(d, 18, 20, 24, 22, R["parchment"][0])
    save(im, "mouse_scarf")

    # wish_lantern: warm hanging paper lantern
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.line([16, 4, 16, 8], fill=R["wood"][3], width=2)
    rect(d, 12, 8, 20, 10, R["wood"][2])
    d.rounded_rectangle([9, 10, 23, 23], radius=5, fill=R["gold"][2])
    d.rounded_rectangle([11, 12, 21, 21], radius=4, fill=R["gold"][0])
    rect(d, 12, 23, 20, 25, R["wood"][2])
    d.line([16, 25, 16, 28], fill=R["berry"][2], width=2)
    save(im, "wish_lantern")

    # mushroom_stool: spotted red-berry toadstool seat
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([12, 16, 20, 27], radius=2, fill=R["parchment"][1])
    d.ellipse([6, 9, 26, 20], fill=R["berry"][2])
    d.ellipse([8, 10, 22, 16], fill=R["berry"][1])
    d.ellipse([10, 11, 13, 14], fill=R["parchment"][0])
    d.ellipse([19, 12, 22, 15], fill=R["parchment"][0])
    d.ellipse([14, 14, 16, 16], fill=R["parchment"][0])
    save(im, "mushroom_stool")

    # wooden_fence: two-post picket fence
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    rect(d, 5, 14, 27, 17, R["wood"][1])
    rect(d, 5, 20, 27, 23, R["wood"][2])
    rect(d, 8, 9, 12, 26, R["wood"][2])
    rect(d, 9, 9, 10, 25, R["wood"][0])
    rect(d, 20, 9, 24, 26, R["wood"][2])
    rect(d, 21, 9, 22, 25, R["wood"][0])
    save(im, "wooden_fence")

    # stepping_stones: cluster of flat meadow stones
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.ellipse([6, 13, 18, 22], fill=R["stone"][2])
    d.ellipse([8, 14, 16, 19], fill=R["stone"][0])
    d.ellipse([16, 9, 26, 16], fill=R["stone"][2])
    d.ellipse([18, 10, 24, 14], fill=R["stone"][1])
    d.ellipse([15, 20, 25, 26], fill=R["stone"][3])
    d.ellipse([17, 21, 23, 24], fill=R["stone"][1])
    save(im, "stepping_stones")

    # flower_barrel: wooden barrel overflowing with dandelions
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([8, 14, 24, 27], radius=3, fill=R["wood"][2])
    rect(d, 8, 17, 24, 19, R["metal"][3])
    rect(d, 8, 23, 24, 24, R["metal"][3])
    d.ellipse([8, 11, 24, 17], fill=R["meadow"][3])
    d.ellipse([9, 8, 15, 14], fill=R["gold"][1])
    d.ellipse([16, 7, 22, 13], fill=R["gold"][0])
    d.ellipse([13, 11, 18, 16], fill=R["parchment"][0])
    save(im, "flower_barrel")

    # park_bench: cozy wooden park bench with stone legs
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    rect(d, 7, 20, 10, 26, R["stone"][3])
    rect(d, 22, 20, 25, 26, R["stone"][3])
    rect(d, 5, 10, 27, 14, R["wood"][1])
    rect(d, 5, 15, 27, 18, R["wood"][2])
    rect(d, 4, 19, 28, 22, R["wood"][0])
    save(im, "park_bench")

    # welcome_crib: cozy wooden crib with pastel blanket
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    rect(d, 5, 10, 8, 26, R["wood"][2])
    rect(d, 24, 10, 27, 26, R["wood"][2])
    rect(d, 7, 21, 25, 24, R["wood"][1])
    for x in range(10, 24, 3):
        rect(d, x, 13, x + 1, 21, R["wood"][0])
    rect(d, 8, 16, 24, 20, R["water"][1])
    rect(d, 8, 15, 14, 18, R["parchment"][0])
    save(im, "welcome_crib")

    # restful_cushion: plump plum/parchment floor pillow
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([5, 12, 27, 24], radius=6, fill=R["plum"][2])
    d.rounded_rectangle([7, 13, 24, 21], radius=5, fill=R["plum"][1])
    d.rounded_rectangle([9, 14, 19, 18], radius=3, fill=R["plum"][0])
    d.ellipse([14, 16, 18, 20], fill=R["gold"][1])  # button
    save(im, "restful_cushion")

    # wooden_chess_set: mini checkered board + two pieces
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.polygon([(16, 11), (28, 17), (16, 24), (4, 17)], fill=R["wood"][3])
    for r in range(4):
        for c in range(4):
            cx = 16 + (c - r) * 3
            cy = 13 + (c + r) * 1.5
            col = R["parchment"][0] if (r + c) % 2 == 0 else R["wood"][2]
            d.polygon([(cx, cy), (cx + 3, cy + 1.5), (cx, cy + 3), (cx - 3, cy + 1.5)], fill=col)
    # tiny pieces
    rect(d, 11, 8, 13, 14, R["parchment"][0])
    d.ellipse([10, 6, 14, 9], fill=R["parchment"][1])
    rect(d, 19, 9, 21, 15, R["wood"][4])
    d.ellipse([18, 7, 22, 10], fill=R["wood"][3])
    save(im, "wooden_chess_set")

    # field_note: folded parchment with green leaf clip
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.polygon([(7, 6), (21, 6), (25, 10), (25, 26), (7, 26)], fill=R["parchment"][1])
    d.polygon([(21, 6), (21, 10), (25, 10)], fill=R["parchment"][3])
    for y in (12, 15, 18, 21):
        d.line([10, y, 21, y], fill=R["ink"][1], width=1)
    d.ellipse([17, 19, 23, 24], fill=R["meadow"][2])
    save(im, "field_note")

    # dads_note: cream sticky note with tiny keyboard doodle
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    rect(d, 6, 7, 25, 25, R["gold"][0])
    rect(d, 6, 7, 25, 10, R["water"][2])  # tape/header
    for y in (13, 16, 19):
        d.line([9, y, 22, y], fill=R["ink"][1], width=1)
    rect(d, 10, 21, 21, 23, R["metal"][2])
    save(im, "dads_note")

    # tide_bottle: glass bottle with rolled message & cork
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    rect(d, 13, 6, 18, 10, R["wood"][2])
    d.rounded_rectangle([9, 11, 22, 26], radius=4, fill=R["water"][1])
    d.rounded_rectangle([11, 13, 20, 24], radius=3, fill=R["water"][0])
    # rolled parchment inside
    d.line([12, 21, 19, 15], fill=R["parchment"][2], width=4)
    d.line([12, 21, 19, 15], fill=R["parchment"][0], width=2)
    sparkle(im, 23, 8, R["gold"][0])
    save(im, "tide_bottle")

    # bob_unit: cute boxy little harvester bot
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    d.line([16, 5, 16, 9], fill=R["metal"][3], width=2)
    d.ellipse([14, 4, 18, 7], fill=R["gold"][1])
    d.rounded_rectangle([8, 9, 24, 22], radius=3, fill=R["metal"][2])
    rect(d, 10, 12, 22, 18, R["forest"][3])
    rect(d, 12, 14, 14, 16, R["gold"][0])
    rect(d, 18, 14, 20, 16, R["gold"][0])
    rect(d, 10, 22, 14, 26, R["russet"][3])
    rect(d, 18, 22, 22, 26, R["russet"][3])
    save(im, "bob_unit")

    # mycelial_relay: glowing mushroom pylon
    im = new_img(32, 32)
    d = ImageDraw.Draw(im)
    rect(d, 13, 15, 19, 26, R["wood"][2])
    d.ellipse([7, 8, 25, 19], fill=R["plum"][2])
    d.ellipse([9, 10, 23, 16], fill=R["plum"][0])
    d.ellipse([14, 12, 18, 15], fill=R["gold"][0])
    rect(d, 9, 24, 23, 27, R["stone"][2])
    sparkle(im, 24, 7, R["gold"][0])
    save(im, "mycelial_relay")


# ==============================================================================
# BUILDING & RESOURCE NODE SPRITES
# ==============================================================================

def make_building_sprites() -> None:
    # fabricator_sprite (96x64 for 3x2)
    im = new_img(96, 64)
    d = ImageDraw.Draw(im)
    # base slab
    rect(d, 6, 42, 89, 58, R["stone"][3])
    rect(d, 8, 44, 87, 56, R["stone"][2])
    # main body
    d.rounded_rectangle([10, 16, 85, 48], radius=4, fill=R["metal"][3])
    d.rounded_rectangle([12, 18, 83, 46], radius=3, fill=R["metal"][2])
    # wooden trim roof
    d.polygon([(6, 20), (16, 10), (79, 10), (89, 20)], fill=R["wood"][2])
    d.polygon([(12, 19), (19, 12), (76, 12), (83, 19)], fill=R["wood"][1])
    # chimney pipe
    rect(d, 68, 3, 78, 14, R["metal"][3])
    rect(d, 69, 4, 74, 14, R["metal"][1])
    # glass viewing window
    d.rounded_rectangle([20, 24, 44, 38], radius=2, fill=R["water"][2])
    d.rounded_rectangle([22, 26, 36, 34], radius=1, fill=R["gold"][0])
    # press gear & spout
    d.ellipse([52, 24, 68, 40], fill=R["metal"][4])
    d.ellipse([55, 27, 65, 37], fill=R["gold"][2])
    rect(d, 40, 42, 56, 52, R["wood"][3])
    save(im, "fabricator_sprite")

    # dandelion_seedbed_sprite (64x64 for 2x2)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([4, 8, 59, 56], radius=4, fill=R["wood"][3])
    d.rounded_rectangle([7, 11, 56, 53], radius=3, fill=R["russet"][4])
    # neat soil rows
    for y in (16, 28, 40):
        d.rounded_rectangle([11, y, 52, y + 7], radius=2, fill=R["russet"][3])
    # sprouting dandelions
    for cx, cy in ((18, 18), (32, 18), (46, 18), (22, 30), (38, 30), (18, 42), (32, 42), (46, 42)):
        d.ellipse([cx - 4, cy - 2, cx + 4, cy + 3], fill=R["meadow"][2])
        d.ellipse([cx - 2, cy - 5, cx + 2, cy - 1], fill=R["gold"][1])
        px(im, cx, cy - 3, R["parchment"][0])
    save(im, "dandelion_seedbed_sprite")

    # water_pump_sprite (64x64)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    d.ellipse([12, 40, 52, 56], fill=R["stone"][3])
    d.ellipse([15, 42, 49, 53], fill=R["stone"][2])
    d.rounded_rectangle([22, 14, 42, 48], radius=4, fill=R["metal"][3])
    d.rounded_rectangle([25, 16, 36, 46], radius=3, fill=R["metal"][1])
    # spout
    rect(d, 38, 28, 52, 34, R["metal"][2])
    d.ellipse([48, 34, 54, 46], fill=R["water"][1])
    # pump handle
    d.line([24, 24, 10, 18], fill=R["wood"][2], width=4)
    d.ellipse([27, 8, 37, 16], fill=R["wood"][1])
    save(im, "water_pump_sprite")

    # fungal_aqueduct_sprite (64x64)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    rect(d, 6, 22, 58, 42, R["plum"][3])
    rect(d, 6, 26, 58, 38, R["water"][2])
    rect(d, 6, 29, 58, 33, R["water"][0])
    rect(d, 22, 6, 42, 58, R["plum"][3])
    rect(d, 26, 6, 38, 58, R["water"][2])
    rect(d, 29, 6, 33, 58, R["water"][0])
    # glowing spore node center
    d.ellipse([24, 24, 40, 40], fill=R["plum"][1])
    d.ellipse([27, 27, 37, 37], fill=R["gold"][0])
    save(im, "fungal_aqueduct_sprite")

    # mycelial_relay_sprite (64x64)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    d.ellipse([16, 44, 48, 58], fill=R["stone"][3])
    rect(d, 26, 26, 38, 50, R["wood"][2])
    d.ellipse([12, 10, 52, 32], fill=R["plum"][2])
    d.ellipse([16, 13, 46, 27], fill=R["plum"][1])
    d.ellipse([26, 16, 38, 25], fill=R["gold"][1])
    d.ellipse([29, 18, 35, 23], fill=R["gold"][0])
    sparkle(im, 48, 10, R["gold"][0])
    sparkle(im, 14, 14, R["water"][0])
    save(im, "mycelial_relay_sprite")

    # bob_harvester_sprite (64x64 for 2x2)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    # base dock
    d.rounded_rectangle([8, 42, 56, 56], radius=4, fill=R["stone"][3])
    # legs/treads
    d.rounded_rectangle([14, 38, 24, 52], radius=3, fill=R["russet"][4])
    d.rounded_rectangle([40, 38, 50, 52], radius=3, fill=R["russet"][4])
    # body
    d.rounded_rectangle([16, 16, 48, 42], radius=6, fill=R["metal"][2])
    d.rounded_rectangle([19, 19, 44, 38], radius=4, fill=R["metal"][1])
    # visor
    d.rounded_rectangle([22, 22, 42, 32], radius=2, fill=R["forest"][3])
    rect(d, 25, 25, 29, 29, R["gold"][0])
    rect(d, 35, 25, 39, 29, R["gold"][0])
    # antenna
    d.line([32, 8, 32, 16], fill=R["metal"][3], width=2)
    d.ellipse([28, 5, 36, 11], fill=R["gold"][2])
    # harvesting claw
    d.line([48, 30, 57, 24], fill=R["wood"][2], width=3)
    save(im, "bob_harvester_sprite")

    # dandeloon_sprite (128x128 for 4x4 grand monument!)
    im = new_img(128, 128)
    d = ImageDraw.Draw(im)
    # stone & meadow pedestal
    d.ellipse([22, 92, 106, 120], fill=R["stone"][3])
    d.ellipse([26, 94, 102, 114], fill=R["stone"][1])
    d.ellipse([36, 96, 92, 110], fill=R["meadow"][2])
    # wooden gondola basket
    d.rounded_rectangle([48, 78, 80, 102], radius=4, fill=R["wood"][2])
    rect(d, 50, 82, 78, 86, R["wood"][1])
    rect(d, 50, 92, 78, 95, R["wood"][3])
    # suspension ropes
    d.line([52, 78, 44, 58], fill=R["parchment"][3], width=2)
    d.line([76, 78, 84, 58], fill=R["parchment"][3], width=2)
    d.line([64, 78, 64, 56], fill=R["parchment"][3], width=2)
    # colossal dandelion balloon dome
    d.ellipse([18, 10, 110, 82], fill=R["gold"][2])
    d.ellipse([24, 14, 102, 74], fill=R["parchment"][1])
    d.ellipse([30, 18, 94, 66], fill=R["parchment"][0])
    # fluffy scalloped petal rings
    for i in range(12):
        ang = i * math.pi / 6
        px_ = int(64 + math.cos(ang) * 34)
        py_ = int(44 + math.sin(ang) * 26)
        d.ellipse([px_ - 10, py_ - 10, px_ + 10, py_ + 10], fill=R["gold"][1])
        d.ellipse([px_ - 7, py_ - 7, px_ + 7, py_ + 7], fill=R["parchment"][0])
    d.ellipse([48, 30, 80, 58], fill=R["gold"][0])
    # glowing core emblem
    d.ellipse([58, 38, 70, 50], fill=R["gold"][2])
    sparkle(im, 20, 16, R["gold"][0])
    sparkle(im, 108, 18, R["gold"][0])
    sparkle(im, 100, 68, R["water"][0])
    save(im, "dandeloon_sprite")

    # mossy_granite_sprite (64x48 for 2x1)
    im = new_img(64, 48)
    d = ImageDraw.Draw(im)
    d.polygon([(8, 38), (12, 16), (26, 8), (44, 10), (56, 22), (54, 40), (32, 43)], fill=R["stone"][3])
    d.polygon([(12, 16), (26, 8), (42, 12), (38, 28), (16, 28)], fill=R["stone"][1])
    d.polygon([(20, 10), (36, 9), (44, 14), (36, 19), (20, 18)], fill=R["meadow"][2])
    d.polygon([(12, 18), (22, 16), (20, 23), (12, 24)], fill=R["meadow"][1])
    d.ellipse([40, 26, 48, 32], fill=R["metal"][2])  # scrap vein
    save(im, "mossy_granite_sprite")

    # geode_node_sprite (64x48 for 2x1)
    im = new_img(64, 48)
    d = ImageDraw.Draw(im)
    d.polygon([(8, 38), (14, 14), (30, 8), (48, 12), (56, 26), (52, 40), (28, 43)], fill=R["stone"][4])
    d.polygon([(16, 26), (24, 14), (42, 16), (48, 28), (36, 36), (22, 34)], fill=R["plum"][3])
    # sparkling crystal cluster inside
    d.polygon([(24, 28), (28, 14), (34, 28)], fill=R["gold"][1])
    d.polygon([(31, 30), (37, 16), (42, 30)], fill=R["water"][1])
    d.polygon([(20, 30), (24, 20), (28, 30)], fill=R["plum"][0])
    sparkle(im, 28, 14, R["parchment"][0])
    sparkle(im, 40, 16, R["gold"][0])
    save(im, "geode_node_sprite")

    # world_pickup_sprite (64x64)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    d.ellipse([16, 42, 48, 54], fill=R["gold"][2])
    d.ellipse([20, 44, 44, 52], fill=R["gold"][0])
    d.rounded_rectangle([20, 16, 44, 44], radius=5, fill=R["parchment"][1])
    d.line([25, 24, 39, 24], fill=R["ink"][1], width=2)
    d.line([25, 30, 39, 30], fill=R["ink"][1], width=2)
    d.line([25, 36, 34, 36], fill=R["ink"][1], width=2)
    sparkle(im, 48, 16, R["gold"][0])
    sparkle(im, 14, 20, R["water"][0])
    save(im, "world_pickup_sprite")


# ==============================================================================
# NPC SPRITES (32x48) & PORTRAITS (64x64)
# ==============================================================================

def make_npc_assets() -> None:
    # tinkerer_sprite (32x48)
    im = new_img(32, 48)
    d = ImageDraw.Draw(im)
    # boots
    rect(d, 10, 40, 14, 45, R["wood"][4])
    rect(d, 18, 40, 22, 45, R["wood"][4])
    # apron & coat
    d.rounded_rectangle([8, 22, 24, 41], radius=4, fill=R["forest"][3])
    rect(d, 11, 25, 21, 41, R["russet"][2])
    rect(d, 12, 31, 20, 36, R["wood"][1])  # tool pocket
    # head
    d.ellipse([8, 8, 24, 24], fill=R["skin"][1])
    # hair & brass goggles
    d.pieslice([7, 5, 25, 21], 180, 360, fill=R["wood"][4])
    rect(d, 8, 11, 24, 15, R["gold"][3])
    d.ellipse([10, 10, 15, 15], fill=R["water"][1])
    d.ellipse([17, 10, 22, 15], fill=R["water"][1])
    # eyes
    px(im, 13, 18, R["ink"][3])
    px(im, 19, 18, R["ink"][3])
    # wrench in hand
    d.line([23, 30, 27, 23], fill=R["metal"][2], width=2)
    save(im, "tinkerer_sprite")

    # tinkerer_portrait (64x64)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([4, 4, 59, 59], radius=8, fill=R["forest"][4])
    d.rounded_rectangle([7, 7, 56, 56], radius=6, fill=R["forest"][3])
    # shoulders
    d.ellipse([12, 42, 52, 66], fill=R["russet"][2])
    rect(d, 22, 42, 42, 60, R["wood"][1])
    # face
    draw_face_base(d, 32, 31, 14, 15, R["skin"])
    # messy warm hair
    d.pieslice([16, 11, 48, 36], 175, 365, fill=R["wood"][4])
    d.ellipse([18, 14, 30, 23], fill=R["wood"][3])
    # goggles perched on forehead
    rect(d, 17, 17, 47, 23, R["gold"][3])
    d.ellipse([20, 15, 30, 24], fill=R["water"][1])
    d.ellipse([34, 15, 44, 24], fill=R["water"][1])
    d.ellipse([22, 17, 26, 20], fill=R["parchment"][0])
    d.ellipse([36, 17, 40, 20], fill=R["parchment"][0])
    # eyes & warm smile
    d.ellipse([25, 30, 28, 33], fill=R["ink"][3])
    d.ellipse([36, 30, 39, 33], fill=R["ink"][3])
    d.arc([28, 35, 36, 40], 10, 170, fill=R["ink"][2], width=2)
    save(im, "tinkerer_portrait", outline=False)

    # elias_baby_sprite (32x48)
    im = new_img(32, 48)
    d = ImageDraw.Draw(im)
    # swaddle bundle
    d.rounded_rectangle([9, 26, 23, 43], radius=6, fill=R["water"][1])
    d.rounded_rectangle([10, 28, 22, 40], radius=5, fill=R["water"][0])
    # head
    d.ellipse([10, 15, 22, 27], fill=R["skin"][1])
    d.ellipse([14, 14, 18, 17], fill=R["hair"][2])  # curl
    px(im, 14, 21, R["ink"][3])
    px(im, 18, 21, R["ink"][3])
    px(im, 13, 23, R["berry"][1])
    px(im, 19, 23, R["berry"][1])
    save(im, "elias_baby_sprite")

    # elias_toddler_sprite (32x48)
    im = new_img(32, 48)
    d = ImageDraw.Draw(im)
    rect(d, 11, 39, 14, 44, R["russet"][3])
    rect(d, 18, 39, 21, 44, R["russet"][3])
    d.rounded_rectangle([9, 26, 23, 40], radius=4, fill=R["water"][2])
    rect(d, 11, 29, 21, 36, R["parchment"][0])
    d.ellipse([9, 13, 23, 27], fill=R["skin"][1])
    d.pieslice([8, 11, 24, 24], 180, 360, fill=R["hair"][2])
    px(im, 13, 20, R["ink"][3])
    px(im, 19, 20, R["ink"][3])
    save(im, "elias_toddler_sprite")

    # elias_kid_sprite (32x48)
    im = new_img(32, 48)
    d = ImageDraw.Draw(im)
    rect(d, 10, 40, 14, 45, R["wood"][3])
    rect(d, 18, 40, 22, 45, R["wood"][3])
    d.rounded_rectangle([8, 23, 24, 41], radius=4, fill=R["water"][3])
    rect(d, 11, 25, 21, 32, R["gold"][1])  # striped tee
    d.ellipse([8, 9, 24, 24], fill=R["skin"][1])
    d.pieslice([7, 7, 25, 21], 180, 360, fill=R["hair"][2])
    # little paper crown
    d.polygon([(11, 10), (13, 5), (16, 9), (19, 5), (21, 10)], fill=R["gold"][1])
    px(im, 13, 17, R["ink"][3])
    px(im, 19, 17, R["ink"][3])
    save(im, "elias_kid_sprite")

    # elias_chess_sprite (32x48)
    im = new_img(32, 48)
    d = ImageDraw.Draw(im)
    # kid + mini chessboard held in front
    rect(d, 10, 40, 14, 45, R["wood"][3])
    rect(d, 18, 40, 22, 45, R["wood"][3])
    d.rounded_rectangle([8, 23, 24, 41], radius=4, fill=R["water"][3])
    d.ellipse([8, 9, 24, 24], fill=R["skin"][1])
    d.pieslice([7, 7, 25, 21], 180, 360, fill=R["hair"][2])
    d.polygon([(11, 10), (13, 5), (16, 9), (19, 5), (21, 10)], fill=R["gold"][1])
    px(im, 13, 17, R["ink"][3])
    px(im, 19, 17, R["ink"][3])
    # chess board
    rect(d, 7, 30, 25, 36, R["wood"][2])
    rect(d, 9, 31, 13, 33, R["parchment"][0])
    rect(d, 15, 31, 19, 33, R["parchment"][0])
    rect(d, 12, 33, 16, 35, R["parchment"][0])
    save(im, "elias_chess_sprite")

    # elias_portrait (64x64)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([4, 4, 59, 59], radius=8, fill=R["water"][4])
    d.rounded_rectangle([7, 7, 56, 56], radius=6, fill=R["water"][2])
    d.ellipse([14, 43, 50, 66], fill=R["gold"][1])
    draw_face_base(d, 32, 33, 14, 14, R["skin"])
    d.pieslice([17, 15, 47, 38], 175, 365, fill=R["hair"][2])
    # paper crown
    d.polygon([(22, 20), (24, 10), (28, 16), (32, 9), (36, 16), (40, 10), (42, 20)], fill=R["gold"][1])
    d.ellipse([25, 32, 28, 35], fill=R["ink"][3])
    d.ellipse([36, 32, 39, 35], fill=R["ink"][3])
    d.ellipse([21, 35, 25, 38], fill=R["berry"][1])
    d.ellipse([39, 35, 43, 38], fill=R["berry"][1])
    d.arc([28, 36, 36, 41], 10, 170, fill=R["ink"][2], width=2)
    save(im, "elias_portrait", outline=False)

    # barnaby_sprite (32x48) — dapper acorn-capped mouse helper
    im = new_img(32, 48)
    d = ImageDraw.Draw(im)
    # ears
    d.ellipse([7, 16, 14, 23], fill=R["rat"][1])
    d.ellipse([18, 16, 25, 23], fill=R["rat"][1])
    # tail
    d.arc([20, 32, 30, 44], -60, 130, fill=R["berry"][1], width=2)
    # body + cozy scarf
    d.ellipse([9, 26, 23, 44], fill=R["rat"][1])
    d.rounded_rectangle([10, 27, 22, 32], radius=2, fill=R["berry"][2])
    rect(d, 19, 30, 22, 38, R["berry"][1])
    # head
    d.ellipse([9, 18, 23, 30], fill=R["rat"][0])
    # acorn cap hat
    d.pieslice([8, 11, 24, 24], 180, 360, fill=R["wood"][3])
    d.line([16, 11, 17, 7], fill=R["wood"][4], width=2)
    px(im, 13, 24, R["ink"][3])
    px(im, 19, 24, R["ink"][3])
    px(im, 16, 26, R["berry"][2])
    save(im, "barnaby_sprite")

    # barnaby_portrait (64x64)
    im = new_img(64, 64)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([4, 4, 59, 59], radius=8, fill=R["meadow"][4])
    d.rounded_rectangle([7, 7, 56, 56], radius=6, fill=R["meadow"][2])
    # mouse ears
    d.ellipse([11, 16, 27, 32], fill=R["rat"][1])
    d.ellipse([15, 20, 24, 29], fill=R["berry"][0])
    d.ellipse([37, 16, 53, 32], fill=R["rat"][1])
    d.ellipse([40, 20, 49, 29], fill=R["berry"][0])
    # shoulders + union scarf
    d.ellipse([14, 44, 50, 66], fill=R["rat"][2])
    d.rounded_rectangle([16, 43, 48, 52], radius=4, fill=R["berry"][2])
    rect(d, 24, 43, 28, 52, R["parchment"][0])
    rect(d, 38, 43, 42, 52, R["parchment"][0])
    # face
    d.ellipse([17, 23, 47, 48], fill=R["rat"][0])
    # acorn cap
    d.pieslice([15, 11, 49, 34], 180, 360, fill=R["wood"][3])
    d.arc([16, 12, 48, 32], 185, 355, fill=R["wood"][2], width=2)
    d.line([32, 11, 34, 6], fill=R["wood"][4], width=3)
    # eyes & nose & whiskers
    d.ellipse([24, 32, 27, 35], fill=R["ink"][3])
    d.ellipse([37, 32, 40, 35], fill=R["ink"][3])
    d.ellipse([30, 37, 34, 40], fill=R["berry"][2])
    d.line([19, 38, 26, 38], fill=R["ink"][1], width=1)
    d.line([38, 38, 45, 38], fill=R["ink"][1], width=1)
    save(im, "barnaby_portrait", outline=False)


def main() -> None:
    make_item_icons()
    make_building_sprites()
    make_npc_assets()
    pngs = sorted(OUT_DIR.glob("*.png"))
    print(f"Generated {len(pngs)} placeholder PNGs in {OUT_DIR}")


if __name__ == "__main__":
    main()

r"""
Iteration 1: Builds calibrated PBR textures & clean alpha textures into:
  C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures\
Outputs:
  - AtlasHero_Color_v2.png      (1024x1024, exact 16-cell OpaqueHero UV layout, cool matte snow/dirt + clean ice)
  - AtlasHero_Roughness_v2.png  (1024x1024, snow=0.88, dirt/podzol=0.90, packed/blue_ice=0.25, other=0.85)
  - Ice_Clean_Color.png         (128x128 NEAREST from 16x16 RGBA, glacial grain RGB(185,222,250), Alpha=191)
  - Ice_Clean_Roughness.png     (64x64 grayscale 64 = 0.25 roughness)
  - Glass_Clean_Color.png       (128x128 NEAREST from 16x16 RGBA, translucent border + glint, pure RGBA(0,0,0,0) interior)
  - TreeAtlas_Color_v2.png      (1024x1024, exact 2x2 TreeAtlas UV layout, non-neon leaves + cool off-white snow)
  - TreeAtlas_Roughness_v2.png  (1024x1024 grayscale, leaves=0.82-0.88, snow=0.88)
r"""
import math
import os
import random
import sys
import numpy as np
from PIL import Image

sys.path.insert(0, r"C:\Users\fashi\Documents\RobloxProjects\ParkourSpiral\tools")
import build_parkour_assets as bpa

OUT_TEX_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures"
os.makedirs(OUT_TEX_DIR, exist_ok=True)


def clamp01(v: float) -> float:
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def make_calibrated_snow_16(seed: int = 77) -> Image.Image:
    r"""Cool off-white snow RGB(224,232,242) with subtle cool-blue pixel noise RGB(206,218,234), max <= 242.r"""
    rng = random.Random(seed)
    arr = np.zeros((16, 16, 4), dtype=np.uint8)
    for y in range(16):
        for x in range(16):
            wave = math.sin((x * 0.65 + y * 0.45)) * 0.5 + math.cos((x * 0.4 - y * 0.8)) * 0.5
            n = clamp01(0.55 + wave * 0.22 + rng.uniform(-0.24, 0.24))
            # Lerp between shadow blue-white (206,218,234) and lit cool off-white (224,232,242)
            r = int(round(206 + (224 - 206) * n))
            g = int(round(218 + (232 - 218) * n))
            b = int(round(234 + (242 - 234) * n))
            arr[y, x] = (r, g, b, 255)
    return Image.fromarray(arr, "RGBA")


def make_calibrated_dirt_16(raw_tile: Image.Image) -> Image.Image:
    r"""Soften high-frequency dark crevices so dirt/podzol stays dry, readable, and matte.r"""
    arr = np.array(raw_tile.convert("RGBA"), dtype=np.float32)
    rgb = arr[..., :3]
    mean_rgb = np.mean(rgb, axis=(0, 1), keepdims=True)
    # Soften extreme contrast toward local tone + lift deep blacks slightly so it never looks wet
    soft = mean_rgb + (rgb - mean_rgb) * 0.78
    soft = np.clip(soft * 0.96 + 10.0, 28.0, 220.0)
    arr[..., :3] = soft
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def make_clean_packed_ice_16(raw_tile: Image.Image, blue_shift: bool = False, seed: int = 41) -> Image.Image:
    r"""Subtle cool glacial blue-white pixel grain without checkerboards or harsh blotches.r"""
    rng = random.Random(seed)
    base_rgb = (138, 178, 240) if blue_shift else (185, 222, 250)
    hi_rgb = (166, 204, 248) if blue_shift else (206, 236, 252)
    lo_rgb = (116, 158, 224) if blue_shift else (164, 206, 240)
    arr = np.zeros((16, 16, 4), dtype=np.uint8)
    for y in range(16):
        for x in range(16):
            diag = ((x + y) % 16)
            streak = 1.0 if (diag in (3, 4) and ((x - y) & 3) == 0) else 0.0
            n = clamp01(0.5 + rng.uniform(-0.35, 0.35) + streak * 0.38)
            if n > 0.68:
                c = hi_rgb
            elif n < 0.30:
                c = lo_rgb
            else:
                t = (n - 0.30) / 0.38
                c = (
                    int(round(lo_rgb[0] + (base_rgb[0] - lo_rgb[0]) * t)),
                    int(round(lo_rgb[1] + (base_rgb[1] - lo_rgb[1]) * t)),
                    int(round(lo_rgb[2] + (base_rgb[2] - lo_rgb[2]) * t)),
                )
            arr[y, x] = (c[0], c[1], c[2], 255)
    return Image.fromarray(arr, "RGBA")


def make_clean_ice_16(seed: int = 55) -> Image.Image:
    r"""16x16 RGBA ice with subtle glacial grain RGB(185,222,250) and 0.25 translucency (Alpha=191).r"""
    tile = make_clean_packed_ice_16(Image.new("RGBA", (16, 16)), blue_shift=False, seed=seed)
    arr = np.array(tile, dtype=np.uint8)
    arr[..., 3] = 191
    return Image.fromarray(arr, "RGBA")


def make_clean_glass_16() -> Image.Image:
    r"""Crisp 16x16 RGBA glass: subtle translucent pixel border + diagonal pixel glint + RGBA(0,0,0,0) interior.r"""
    arr = np.zeros((16, 16, 4), dtype=np.uint8)
    for y in range(16):
        for x in range(16):
            is_outer = (x == 0 or x == 15 or y == 0 or y == 15)
            is_inner_edge = (x == 1 or x == 14 or y == 1 or y == 14)
            is_glint1 = (2 <= x <= 5 and y == 6 - x + 1)
            is_glint2 = (9 <= x <= 12 and y == 13 - x + 9)
            if is_outer:
                arr[y, x] = (204, 232, 248, 220)
            elif is_inner_edge and ((x + y) % 2 == 0):
                arr[y, x] = (224, 244, 255, 110)
            elif is_glint1 or is_glint2:
                arr[y, x] = (235, 248, 255, 165)
            else:
                arr[y, x] = (0, 0, 0, 0)
    return Image.fromarray(arr, "RGBA")


def hero_roughness_for_tex(tex_id: str) -> float:
    if "blue_ice" in tex_id or "packed_ice" in tex_id or tex_id == "block/ice":
        return 0.25
    if tex_id == "block/snow":
        return 0.88
    if any(k in tex_id for k in ("dirt", "podzol")):
        return 0.90
    return 0.85


def build_calibrated_hero_atlases(loader: bpa.McAssetLoader) -> None:
    grid, plist, _ = bpa.parse_world()
    templates = [bpa.build_state_template(loader, b, p) for b, p in plist]
    hero_keys_set = set()
    for _, sid in grid.items():
        bn = plist[sid][0]
        if bn in bpa.LEAF_NAMES:
            continue
        for f in templates[sid]["faces"]:
            if f["mat"] in ("MC_OpaqueHero", "MC_GlossIce"):
                hero_keys_set.add(f["tex_key"])
    hero_keys = sorted(hero_keys_set)
    assert len(hero_keys) == 16, f"Expected 16 hero keys, got {len(hero_keys)}"

    cell_inner = 240
    pad = 8
    stride = cell_inner + 2 * pad  # 256
    atlas_size = 1024
    cols = 4

    diff_atlas = Image.new("RGBA", (atlas_size, atlas_size), (0, 0, 0, 0))
    rough_atlas = Image.new("RGB", (atlas_size, atlas_size), (217, 217, 217))

    for idx, (tex_id, tint) in enumerate(hero_keys):
        if tex_id == "block/snow":
            raw_tile = make_calibrated_snow_16(77)
        elif tex_id in ("block/dirt", "block/coarse_dirt", "block/podzol_top", "block/podzol_side"):
            raw_tile = make_calibrated_dirt_16(loader.load_mc_tile(tex_id, tint))
        elif tex_id == "block/packed_ice":
            raw_tile = make_clean_packed_ice_16(loader.load_mc_tile(tex_id, tint), blue_shift=False, seed=41)
        elif tex_id == "block/blue_ice":
            raw_tile = make_clean_packed_ice_16(loader.load_mc_tile(tex_id, tint), blue_shift=True, seed=42)
        else:
            raw_tile = loader.load_mc_tile(tex_id, tint)
            if bpa.should_blend_edges(tex_id):
                raw_tile = bpa.blend_tile_edges(raw_tile)

        clean_tile = bpa.bleed_transparent_borders(raw_tile)
        up_tile = clean_tile.resize((cell_inner, cell_inner), Image.Resampling.NEAREST)
        tile_arr = np.array(up_tile, dtype=np.uint8)
        padded = np.pad(tile_arr, ((pad, pad), (pad, pad), (0, 0)), mode="wrap")

        gx = (idx % cols) * stride
        gy = (idx // cols) * stride
        diff_atlas.paste(Image.fromarray(padded), (gx, gy))

        r_byte = int(round(hero_roughness_for_tex(tex_id) * 255.0))
        rough_block = Image.new("RGB", (stride, stride), (r_byte, r_byte, r_byte))
        rough_atlas.paste(rough_block, (gx, gy))

    diff_atlas.save(os.path.join(OUT_TEX_DIR, "AtlasHero_Color_v2.png"))
    rough_atlas.save(os.path.join(OUT_TEX_DIR, "AtlasHero_Roughness_v2.png"))
    print("Wrote AtlasHero_Color_v2.png and AtlasHero_Roughness_v2.png")


def make_calibrated_leaf_16(seed: int, palette_rgb: list[tuple[int, int, int]], hole_prob_thresh: float = 0.26):
    r"""Balanced, non-neon 16x16 binary-alpha leaf tile with uniform sunlit shading & matte roughness 0.82-0.88.r"""
    rng = random.Random(seed)
    w, h = 16, 16
    color_arr = np.zeros((h, w, 4), dtype=np.uint8)
    rough_arr = np.zeros((h, w, 3), dtype=np.uint8)
    solid_mask = np.zeros((h, w), dtype=bool)
    solid_rgb = np.zeros((h, w, 3), dtype=np.uint8)

    for y in range(h):
        for x in range(w):
            cluster = math.sin((x + y * 0.7) * 1.15) * 0.22 + math.cos((x * 0.8 - y) * 1.35) * 0.22
            jitter = rng.uniform(-0.36, 0.36)
            hval = clamp01(0.54 + cluster * 0.56 + jitter * 0.45)

            edge_dist = min(x, y, w - 1 - x, h - 1 - y)
            hole_score = rng.random() + (0.08 if edge_dist == 0 else -0.04 * edge_dist)
            is_hole = (hval < 0.33 and hole_score < (hole_prob_thresh + 0.35))

            if hval < 0.30:
                c, rval = palette_rgb[0], 0.88
            elif hval < 0.58:
                c, rval = palette_rgb[1], 0.86
            elif hval < 0.82:
                c, rval = palette_rgb[2], 0.84
            else:
                c, rval = palette_rgb[3], 0.80

            tint = rng.uniform(-0.018, 0.018)
            rgb = (
                int(round(clamp01(c[0] / 255.0 + tint) * 255)),
                int(round(clamp01(c[1] / 255.0 + tint) * 255)),
                int(round(clamp01(c[2] / 255.0 + tint) * 255)),
            )
            solid_rgb[y, x] = rgb
            solid_mask[y, x] = not is_hole
            rv = int(round(rval * 255))
            rough_arr[y, x] = (rv, rv, rv)

    avg_rgb = np.mean(solid_rgb[solid_mask], axis=0).astype(np.uint8) if np.any(solid_mask) else np.array(palette_rgb[1], dtype=np.uint8)
    for y in range(h):
        for x in range(w):
            if solid_mask[y, x]:
                color_arr[y, x, :3] = solid_rgb[y, x]
                color_arr[y, x, 3] = 255
            else:
                neigh = []
                for dy, dx in ((1,0),(-1,0),(0,1),(0,-1)):
                    ny, nx = (y + dy) % h, (x + dx) % w
                    if solid_mask[ny, nx]:
                        neigh.append(solid_rgb[ny, nx])
                color_arr[y, x, :3] = np.mean(neigh, axis=0).astype(np.uint8) if neigh else avg_rgb
                color_arr[y, x, 3] = 0

    return Image.fromarray(color_arr, "RGBA"), Image.fromarray(rough_arr, "RGB")


def pad_and_place(atlas: Image.Image, tile_16: Image.Image, col: int, row: int, inner: int = 480, pad: int = 16) -> None:
    stride = inner + 2 * pad
    ox = col * stride + pad
    oy = row * stride + pad
    up = tile_16.resize((inner, inner), Image.Resampling.NEAREST)
    atlas.paste(up, (ox, oy))
    top = up.crop((0, 0, inner, 1))
    bot = up.crop((0, inner - 1, inner, inner))
    for i in range(pad):
        atlas.paste(top, (ox, oy - pad + i))
        atlas.paste(bot, (ox, oy + inner + i))
    strip_v = atlas.crop((ox, oy - pad, ox + inner, oy + inner + pad))
    left = strip_v.crop((0, 0, 1, stride))
    right = strip_v.crop((inner - 1, 0, inner, stride))
    for i in range(pad):
        atlas.paste(left, (ox - pad + i, oy - pad))
        atlas.paste(right, (ox + inner + i, oy - pad))


def build_calibrated_tree_atlases() -> None:
    # Balanced evergreen & birch leaf tones without neon yellow-green blowouts
    oak_pal = [(46, 86, 36), (62, 112, 46), (82, 136, 58), (104, 154, 72)]
    spruce_pal = [(28, 60, 44), (38, 82, 58), (52, 102, 74), (68, 124, 90)]
    birch_pal = [(64, 106, 48), (84, 132, 62), (108, 154, 78), (128, 174, 94)]

    oak_c, oak_r = make_calibrated_leaf_16(202, oak_pal)
    spr_c, spr_r = make_calibrated_leaf_16(101, spruce_pal)
    bir_c, bir_r = make_calibrated_leaf_16(303, birch_pal)

    snow_c = make_calibrated_snow_16(77)
    snow_r = Image.new("RGB", (16, 16), (224, 224, 224))  # 0.88 roughness

    diff = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    rgh = Image.new("RGB", (1024, 1024), (217, 217, 217))

    for col, row, c_img, r_img in (
        (0, 0, oak_c, oak_r),
        (1, 0, spr_c, spr_r),
        (0, 1, bir_c, bir_r),
        (1, 1, snow_c, snow_r),
    ):
        pad_and_place(diff, c_img, col, row)
        pad_and_place(rgh, r_img, col, row)

    diff.save(os.path.join(OUT_TEX_DIR, "TreeAtlas_Color_v2.png"))
    rgh.save(os.path.join(OUT_TEX_DIR, "TreeAtlas_Roughness_v2.png"))
    print("Wrote TreeAtlas_Color_v2.png and TreeAtlas_Roughness_v2.png")


def main() -> None:
    loader = bpa.McAssetLoader(bpa.JAR_PATH)
    build_calibrated_hero_atlases(loader)
    build_calibrated_tree_atlases()

    ice_c = make_clean_ice_16(55).resize((128, 128), Image.Resampling.NEAREST)
    ice_r = Image.new("RGB", (64, 64), (64, 64, 64))
    glass_c = make_clean_glass_16().resize((128, 128), Image.Resampling.NEAREST)

    ice_c.save(os.path.join(OUT_TEX_DIR, "Ice_Clean_Color.png"))
    ice_r.save(os.path.join(OUT_TEX_DIR, "Ice_Clean_Roughness.png"))
    glass_c.save(os.path.join(OUT_TEX_DIR, "Glass_Clean_Color.png"))
    print("Wrote Ice_Clean_Color.png, Ice_Clean_Roughness.png, Glass_Clean_Color.png")


if __name__ == "__main__":
    main()

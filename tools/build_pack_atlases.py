r"""
Builds ALL game texture atlases directly from:
  C:\Users\fashi\Documents\FFA Game Textures\assets\minecraft\textures
matching 100% of the UV layouts used by ChristmasParkour_Band0..3 and DistantMinecraftValley.

Outputs 12 PNGs into C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures\:
  - Pack_AtlasHero_Color.png, Pack_AtlasHero_Normal.png, Pack_AtlasHero_Roughness.png
  - Pack_AtlasRest_Color.png, Pack_AtlasRest_Normal.png, Pack_AtlasRest_Roughness.png
  - Pack_AtlasCutout_Color.png
  - Pack_Ice_Color.png
  - Pack_TreeAtlas_Color.png, Pack_TreeAtlas_Normal.png, Pack_TreeAtlas_Roughness.png
  - Pack_DistantValley_Color.png
"""
import io
import math
import os
import sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_parkour_assets as bpa

PACK_ROOT = r"C:\Users\fashi\Documents\FFA Game Textures\assets\minecraft"
TEX_ROOT = os.path.join(PACK_ROOT, "textures")
OUT_TEX_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures"
os.makedirs(OUT_TEX_DIR, exist_ok=True)


class CustomPackLoader(bpa.McAssetLoader):
    """Resolves blockstates/models from fallback jar while reading ALL PNG textures from PACK_ROOT."""

    def __init__(self, pack_root: str, jar_path: str) -> None:
        super().__init__(jar_path)
        self.pack_root = pack_root
        self.tex_root = os.path.join(pack_root, "textures")

        grass_p = os.path.join(self.tex_root, "colormap", "grass.png")
        if os.path.exists(grass_p):
            g_im = Image.open(grass_p).convert("RGB")
            self.grass_tint_rgb = g_im.getpixel((200, 200))
        else:
            self.grass_tint_rgb = self.oak_foliage_rgb

    def _open_pack_or_jar(self, rel_png_under_textures: str) -> tuple[Image.Image, bool]:
        fs_path = os.path.join(self.tex_root, rel_png_under_textures.replace("/", os.sep))
        if os.path.exists(fs_path):
            return Image.open(fs_path).convert("RGBA"), True
        jar_p = f"assets/minecraft/textures/{rel_png_under_textures}"
        return Image.open(io.BytesIO(self.zf.read(jar_p))).convert("RGBA"), False

    def load_mc_tile(self, tex_id: str, tint_rgb: tuple[int, int, int] | None) -> Image.Image:
        cache_key = f"PACK|{tex_id}|{tint_rgb}"
        if cache_key in self.tex_cache:
            return self.tex_cache[cache_key]

        if tex_id.startswith("special:shulker_top:"):
            color = tex_id.split(":")[-1]
            sheet, _ = self._open_pack_or_jar(f"entity/shulker/shulker_{color}.png")
            s = sheet.width // 64
            img = sheet.crop((16 * s, 0, 32 * s, 16 * s))
        elif tex_id.startswith("special:shulker_side:"):
            color = tex_id.split(":")[-1]
            sheet, _ = self._open_pack_or_jar(f"entity/shulker/shulker_{color}.png")
            s = sheet.width // 64
            base = sheet.crop((16 * s, 44 * s, 32 * s, 52 * s))
            lid = sheet.crop((16 * s, 16 * s, 32 * s, 28 * s))
            img = Image.new("RGBA", (16 * s, 16 * s))
            img.paste(base, (0, 8 * s))
            img.paste(lid, (0, 0), lid)
        elif tex_id == "special:decorated_pot_side":
            img, _ = self._open_pack_or_jar("entity/decorated_pot/decorated_pot_side.png")
        else:
            rel = tex_id[len("textures/"):] if tex_id.startswith("textures/") else tex_id
            img, _ = self._open_pack_or_jar(f"{rel}.png")
            if img.height > img.width:
                img = img.crop((0, 0, img.width, img.width))

        # Preserve crisp native square size (e.g. 16x16 or 32x32)
        if img.width != img.height:
            sz = max(img.width, img.height)
            img = img.resize((sz, sz), Image.Resampling.NEAREST)

        # Preserve grass tint from pack grass colormap if block/grass_block_top is tinted
        eff_tint = tint_rgb
        if tex_id == "block/grass_block_top" and tint_rgb is not None:
            eff_tint = self.grass_tint_rgb

        if eff_tint is not None:
            arr = np.array(img, dtype=np.float32)
            arr[..., 0] = arr[..., 0] * (eff_tint[0] / 255.0)
            arr[..., 1] = arr[..., 1] * (eff_tint[1] / 255.0)
            arr[..., 2] = arr[..., 2] * (eff_tint[2] / 255.0)
            img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))

        self.tex_cache[cache_key] = img
        return img


def roughness_for_pack_tex(tex_id: str) -> float:
    if "blue_ice" in tex_id or "packed_ice" in tex_id or tex_id == "block/ice":
        return 0.25
    if any(k in tex_id for k in ("gold_block", "netherite_block", "lantern", "iron_bars", "lodestone")):
        return 0.30
    if "snow" in tex_id:
        return 0.88
    if any(k in tex_id for k in ("dirt", "podzol")):
        return 0.90
    return 0.85


def build_pack_pbr_atlas(
    tex_keys: list[tuple[str, tuple[int, int, int] | None]],
    loader: CustomPackLoader,
    compute_normal: bool,
    cell_inner: int,
    pad: int,
    wrap_pad: bool,
):
    """Exact same UV cell geometry as bpa.build_atlas, zero edge blurring, grayscale RoughnessMap."""
    stride = cell_inner + 2 * pad
    n = max(1, len(tex_keys))
    cols = 1
    while (cols * cols) < n:
        cols += 1
    needed_px = cols * stride
    atlas_size = 256
    while atlas_size < needed_px:
        atlas_size *= 2
    cols = atlas_size // stride

    diff_atlas = Image.new("RGBA", (atlas_size, atlas_size), (0, 0, 0, 0))
    rough_atlas = Image.new("RGB", (atlas_size, atlas_size), (217, 217, 217))
    nrm_atlas = Image.new("RGB", (atlas_size, atlas_size), (128, 128, 255)) if compute_normal else None

    uv_rect_map: dict[tuple[str, tuple[int, int, int] | None], tuple[float, float, float, float]] = {}

    for idx, tk in enumerate(tex_keys):
        tex_id, tint = tk
        raw_tile = loader.load_mc_tile(tex_id, tint)
        clean_tile = bpa.bleed_transparent_borders(raw_tile)

        rough_val = roughness_for_pack_tex(tex_id)
        r_byte = int(np.clip(round(rough_val * 255.0), 0, 255))

        up_tile = clean_tile.resize((cell_inner, cell_inner), Image.Resampling.NEAREST)
        gx = (idx % cols) * stride
        gy = (idx // cols) * stride

        tile_arr = np.array(up_tile, dtype=np.uint8)
        p_mode = "wrap" if wrap_pad else "edge"
        padded = np.pad(tile_arr, ((pad, pad), (pad, pad), (0, 0)), mode=p_mode)
        diff_atlas.paste(Image.fromarray(padded), (gx, gy))

        rough_block = Image.new("RGB", (stride, stride), (r_byte, r_byte, r_byte))
        rough_atlas.paste(rough_block, (gx, gy))

        if nrm_atlas is not None:
            strength = 0.04 if any(k in tex_id for k in ("concrete", "wool", "snow", "ice", "glass", "clay", "stone", "andesite", "diorite", "cobblestone")) else 0.11
            rgb_f = tile_arr[..., :3].astype(np.float32) / 255.0
            lum = 0.299 * rgb_f[..., 0] + 0.587 * rgb_f[..., 1] + 0.114 * rgb_f[..., 2]
            gx_h = np.roll(lum, -1, axis=1) - np.roll(lum, 1, axis=1)
            gy_h = np.roll(lum, -1, axis=0) - np.roll(lum, 1, axis=0)
            nx = -gx_h * strength
            ny = -gy_h * strength
            nz = np.ones_like(nx)
            inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
            n_arr = np.stack([
                np.clip((nx * inv_l * 0.5 + 0.5) * 255.0, 0, 255),
                np.clip((ny * inv_l * 0.5 + 0.5) * 255.0, 0, 255),
                np.clip((nz * inv_l * 0.5 + 0.5) * 255.0, 0, 255),
            ], axis=-1).astype(np.uint8)
            flat = np.array([128, 128, 255], dtype=np.uint8)
            n_arr[:4, :] = flat
            n_arr[-4:, :] = flat
            n_arr[:, :4] = flat
            n_arr[:, -4:] = flat
            n_padded = np.pad(n_arr, ((pad, pad), (pad, pad), (0, 0)), mode=p_mode)
            nrm_atlas.paste(Image.fromarray(n_padded), (gx, gy))

        half_tex = 0.0 if wrap_pad else (0.5 / atlas_size)
        u0 = (gx + pad) / atlas_size + half_tex
        v0 = (gy + pad) / atlas_size + half_tex
        u1 = (gx + pad + cell_inner) / atlas_size - half_tex
        v1 = (gy + pad + cell_inner) / atlas_size - half_tex
        uv_rect_map[tk] = (u0, v0, u1, v1)

    return diff_atlas, rough_atlas, nrm_atlas, uv_rect_map


def pad_and_place(atlas: Image.Image, tile_rgba_or_rgb: Image.Image, col: int, row: int, inner: int = 480, pad: int = 16) -> None:
    stride = inner + 2 * pad
    ox = col * stride + pad
    oy = row * stride + pad
    up = tile_rgba_or_rgb.resize((inner, inner), Image.Resampling.NEAREST)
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


def tile_normal_from_rgba(tile_rgba: Image.Image, strength: float = 0.14) -> Image.Image:
    rgb_f = np.array(tile_rgba, dtype=np.float32)[..., :3] / 255.0
    lum = 0.299 * rgb_f[..., 0] + 0.587 * rgb_f[..., 1] + 0.114 * rgb_f[..., 2]
    gx_h = np.roll(lum, -1, axis=1) - np.roll(lum, 1, axis=1)
    gy_h = np.roll(lum, -1, axis=0) - np.roll(lum, 1, axis=0)
    nx = -gx_h * strength
    ny = -gy_h * strength
    nz = np.ones_like(nx)
    inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    n_arr = np.stack([
        np.clip((nx * inv_l * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip((ny * inv_l * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip((nz * inv_l * 0.5 + 0.5) * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)
    return Image.fromarray(n_arr, "RGB")


def build_pack_tree_atlas(loader: CustomPackLoader) -> None:
    # Exact 2x2 TreeAtlas UV cells matching build_map_welded_leaves.py (TL=Oak, TR=Spruce, BL=Birch, BR=Snow)
    oak_raw = loader.load_mc_tile("block/oak_leaves", loader.oak_foliage_rgb)
    spr_raw = loader.load_mc_tile("block/spruce_leaves", (105, 162, 105))
    bir_raw = loader.load_mc_tile("block/birch_leaves", (128, 167, 85))
    snow_raw = loader.load_mc_tile("block/snow", None)

    def prep_leaf(im: Image.Image) -> Image.Image:
        # Binarize alpha cleanly to 0/255 if pack uses cutout thresholds, then bleed RGB into alpha=0
        arr = np.array(im.convert("RGBA"), dtype=np.uint8)
        arr[..., 3] = np.where(arr[..., 3] >= 128, 255, 0).astype(np.uint8)
        return bpa.bleed_transparent_borders(Image.fromarray(arr))

    oak_c = prep_leaf(oak_raw)
    spr_c = prep_leaf(spr_raw)
    bir_c = prep_leaf(bir_raw)

    s_arr = np.array(snow_raw.convert("RGBA"), dtype=np.uint8)
    s_arr[..., 3] = 255
    snow_c = Image.fromarray(s_arr)

    diff = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    nrm = Image.new("RGB", (1024, 1024), (128, 128, 255))
    rgh = Image.new("RGB", (1024, 1024), (214, 214, 214))

    cells = [
        (0, 0, oak_c, tile_normal_from_rgba(oak_c, 0.16), Image.new("RGB", oak_c.size, (214, 214, 214))),
        (1, 0, spr_c, tile_normal_from_rgba(spr_c, 0.16), Image.new("RGB", spr_c.size, (214, 214, 214))),
        (0, 1, bir_c, tile_normal_from_rgba(bir_c, 0.16), Image.new("RGB", bir_c.size, (214, 214, 214))),
        (1, 1, snow_c, Image.new("RGB", snow_c.size, (128, 128, 255)), Image.new("RGB", snow_c.size, (224, 224, 224))),
    ]
    for col, row, c_im, n_im, r_im in cells:
        pad_and_place(diff, c_im, col, row)
        pad_and_place(nrm, n_im, col, row)
        pad_and_place(rgh, r_im, col, row)

    diff.save(os.path.join(OUT_TEX_DIR, "Pack_TreeAtlas_Color.png"))
    nrm.save(os.path.join(OUT_TEX_DIR, "Pack_TreeAtlas_Normal.png"))
    rgh.save(os.path.join(OUT_TEX_DIR, "Pack_TreeAtlas_Roughness.png"))
    print("Wrote Pack_TreeAtlas_{Color,Normal,Roughness}.png")


def main() -> None:
    grid, plist, _ = bpa.parse_world()
    loader = CustomPackLoader(PACK_ROOT, bpa.JAR_PATH)
    templates = [bpa.build_state_template(loader, b, p) for b, p in plist]

    tex_keys_by_mat: dict[str, set[tuple[str, tuple[int, int, int] | None]]] = {
        "MC_OpaqueHero": set(),
        "MC_OpaqueRest": set(),
        "MC_GlossIce": set(),
        "MC_CutoutStatic": set(),
        "MC_WindPlants": set(),
        "MC_Ice": set(),
    }

    for (wx, wy, wz), sid in grid.items():
        bn = plist[sid][0]
        if bn in bpa.LEAF_NAMES:
            continue
        if bn == "minecraft:snow":
            below_sid = grid.get((wx, wy - 1, wz))
            if below_sid is not None and plist[below_sid][0] in bpa.LEAF_NAMES:
                continue
        for f in templates[sid]["faces"]:
            mat = f["mat"]
            if mat in tex_keys_by_mat:
                tex_keys_by_mat[mat].add(f["tex_key"])

    hero_keys = sorted(tex_keys_by_mat["MC_OpaqueHero"] | tex_keys_by_mat["MC_GlossIce"])
    # Studio Band*_MC_OpaqueRest_* GLBs were baked with 76 tiles (these 3 unexposed keys were omitted).
    # Excluding them preserves 100% 1:1 UV index alignment across all 76 Rest atlas slots (0..75).
    glb_omitted_rest = {
        ("block/command_block_back", None),
        ("block/grass_block_top", None),
        ("block/purple_wool", None),
    }
    rest_keys = [k for k in sorted(tex_keys_by_mat["MC_OpaqueRest"]) if k not in glb_omitted_rest]
    assert len(rest_keys) == 76, f"Expected 76 GLB-aligned Rest keys, got {len(rest_keys)}"
    cutout_keys = sorted(tex_keys_by_mat["MC_CutoutStatic"] | tex_keys_by_mat["MC_WindPlants"])
    ice_keys = sorted(tex_keys_by_mat["MC_Ice"])

    # Build atlases with exact same layout dimensions as build_clean_original_bands.py
    diff_hero, rough_hero, nrm_hero, uv_hero = build_pack_pbr_atlas(
        hero_keys, loader, compute_normal=True, cell_inner=240, pad=8, wrap_pad=True
    )
    diff_rest, rough_rest, nrm_rest, uv_rest = build_pack_pbr_atlas(
        rest_keys, loader, compute_normal=True, cell_inner=96, pad=4, wrap_pad=True
    )
    diff_cut, _, _, uv_cut = build_pack_pbr_atlas(
        cutout_keys, loader, compute_normal=False, cell_inner=160, pad=4, wrap_pad=False
    )

    # Assert 100% UV coordinate identity against original build_atlas
    ref_loader = bpa.McAssetLoader(bpa.JAR_PATH)
    _, _, _, ref_uv_hero = bpa.build_atlas(hero_keys, ref_loader, bpa.roughness_metal_for_tex, False, 240, 8, True)
    _, _, _, ref_uv_rest = bpa.build_atlas(rest_keys, ref_loader, bpa.roughness_metal_for_tex, False, 96, 4, True)
    _, _, _, ref_uv_cut = bpa.build_atlas(cutout_keys, ref_loader, lambda _: (0.82, 0.0), False, 160, 4, False)
    assert uv_hero == ref_uv_hero, "Hero UV layout mismatch!"
    assert uv_rest == ref_uv_rest, "Rest UV layout mismatch!"
    assert uv_cut == ref_uv_cut, "Cutout UV layout mismatch!"
    print(f"UV assertions PASSED (hero={len(hero_keys)}, rest={len(rest_keys)}, cutout={len(cutout_keys)})")

    diff_hero.save(os.path.join(OUT_TEX_DIR, "Pack_AtlasHero_Color.png"))
    nrm_hero.save(os.path.join(OUT_TEX_DIR, "Pack_AtlasHero_Normal.png"))
    rough_hero.save(os.path.join(OUT_TEX_DIR, "Pack_AtlasHero_Roughness.png"))

    diff_rest.save(os.path.join(OUT_TEX_DIR, "Pack_AtlasRest_Color.png"))
    nrm_rest.save(os.path.join(OUT_TEX_DIR, "Pack_AtlasRest_Normal.png"))
    rough_rest.save(os.path.join(OUT_TEX_DIR, "Pack_AtlasRest_Roughness.png"))

    diff_cut.save(os.path.join(OUT_TEX_DIR, "Pack_AtlasCutout_Color.png"))

    # Ice tile directly from pack
    ice_raw = loader.load_mc_tile(ice_keys[0][0], ice_keys[0][1]) if ice_keys else loader.load_mc_tile("block/ice", None)
    ice_raw.resize((128, 128), Image.Resampling.NEAREST).save(os.path.join(OUT_TEX_DIR, "Pack_Ice_Color.png"))

    # Tree atlas (Oak, Spruce, Birch, Snow)
    build_pack_tree_atlas(loader)

    # DistantValley atlas matching build_distant_terrain.py insertion order
    distant_tex_defs = [
        ("block/snow", None),
        ("block/stone", None),
        ("block/cobblestone", None),
        ("block/dirt", None),
        ("block/grass_block_top", loader.grass_tint_rgb),
        ("block/grass_block_side", None),
        ("block/spruce_leaves", (97, 153, 97)),
        ("block/spruce_log", None),
        ("block/packed_ice", None),
    ]
    diff_dist, _, _, uv_dist = build_pack_pbr_atlas(
        distant_tex_defs, loader, compute_normal=False, cell_inner=32, pad=2, wrap_pad=False
    )
    _, _, _, ref_uv_dist = bpa.build_atlas(
        [("block/snow", None), ("block/stone", None), ("block/cobblestone", None), ("block/dirt", None), ("block/grass_block_top", ref_loader.oak_foliage_rgb), ("block/grass_block_side", None), ("block/spruce_leaves", (97, 153, 97)), ("block/spruce_log", None), ("block/packed_ice", None)],
        ref_loader, bpa.roughness_metal_for_tex, False, 32, 2, False
    )
    # Compare UV tuples ignoring tint tuple difference
    assert [v for v in uv_dist.values()] == [v for v in ref_uv_dist.values()], "Distant UV layout mismatch!"
    diff_dist.save(os.path.join(OUT_TEX_DIR, "Pack_DistantValley_Color.png"))
    print("Wrote ALL 12 Pack_* PNGs cleanly ->", OUT_TEX_DIR)


if __name__ == "__main__":
    main()

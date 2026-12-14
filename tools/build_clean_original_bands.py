"""
1. Builds 4 clean original ChristmasParkour GLBs into build/assets/meshes/:
   - Preserves ALL original map geometry & 1.21.11 official textures 100% intact.
   - Removes all synthetic ground plants (only real NBT blocks like potted flowers kept).
   - Excludes MC_WindLeaves (handled by welded Blender FBXs) and excludes minecraft:snow
     layers sitting directly on leaves (welded onto the swaying leaf FBXs instead).
2. Builds 1024x1024 (2x2 padded 512px cells from 16x16 NEAREST) PBR TreeAtlas PNGs
   into build/assets/textures/:
   - Top-Left:     Oak Leaves (vibrant olive-emerald cutout matching Screenshot)
   - Top-Right:    Spruce Leaves (cool deeper evergreen pine cutout)
   - Bottom-Left:  Birch Leaves (bright sunlit sage-lime cutout)
   - Bottom-Right: Official 1.21.11 Snow (235/255 sunlit-safe off-white, Alpha=255)
"""
import math
import os
import random
import sys
import time
from collections import defaultdict
from typing import Any

import numpy as np
from PIL import Image

sys.path.insert(0, r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch")
import build_parkour_assets as bpa

OUT_MESH_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\meshes"
OUT_TEX_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures"
os.makedirs(OUT_MESH_DIR, exist_ok=True)
os.makedirs(OUT_TEX_DIR, exist_ok=True)


def clamp01(v: float) -> float:
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def make_16x16_leaf_pbr(seed: int, palette_rgb: list[tuple[int, int, int]], hole_prob_thresh: float = 0.28):
    """Generates a 16x16 RGBA binary-alpha leaf tile + tangent Normal + scalar Roughness [0..1]."""
    rng = random.Random(seed)
    w, h = 16, 16
    color_arr = np.zeros((h, w, 4), dtype=np.uint8)
    normal_arr = np.zeros((h, w, 3), dtype=np.uint8)
    rough_arr = np.zeros((h, w, 3), dtype=np.uint8)

    hfield = np.zeros((h, w), dtype=np.float32)
    solid_mask = np.zeros((h, w), dtype=bool)
    solid_rgb = np.zeros((h, w, 3), dtype=np.uint8)

    for y in range(h):
        for x in range(w):
            cluster = math.sin((x + y * 0.7) * 1.15) * 0.25 + math.cos((x * 0.8 - y) * 1.35) * 0.25
            jitter = rng.uniform(-0.42, 0.42)
            hval = clamp01(0.54 + cluster * 0.62 + jitter * 0.50)

            edge_dist = min(x, y, w - 1 - x, h - 1 - y)
            hole_score = rng.random() + (0.08 if edge_dist == 0 else -0.04 * edge_dist)
            is_hole = (hval < 0.34 and hole_score < (hole_prob_thresh + 0.36))

            if hval < 0.30:
                c, rval = palette_rgb[0], 0.82
            elif hval < 0.56:
                c, rval = palette_rgb[1], 0.74
            elif hval < 0.79:
                c, rval = palette_rgb[2], 0.66
            else:
                c, rval = palette_rgb[3], 0.58

            tint = rng.uniform(-0.025, 0.025)
            rgb = (
                int(round(clamp01(c[0] / 255.0 + tint) * 255)),
                int(round(clamp01(c[1] / 255.0 + tint) * 255)),
                int(round(clamp01(c[2] / 255.0 + tint) * 255)),
            )
            solid_rgb[y, x] = rgb
            solid_mask[y, x] = not is_hole
            hfield[y, x] = (hval - 0.14) if (not is_hole and edge_dist == 0) else (0.18 if is_hole else hval)
            rv_u8 = int(round(rval * 255))
            rough_arr[y, x] = (rv_u8, rv_u8, rv_u8)

    # Set alpha & RGB; for holes keep nearby leaf green RGB (Alpha=0) so mipmaps never bleed black fringes
    avg_rgb = np.mean(solid_rgb[solid_mask], axis=0).astype(np.uint8) if np.any(solid_mask) else np.array(palette_rgb[1], dtype=np.uint8)
    for y in range(h):
        for x in range(w):
            if solid_mask[y, x]:
                color_arr[y, x, :3] = solid_rgb[y, x]
                color_arr[y, x, 3] = 255
            else:
                # Sample nearest solid cardinal neighbor RGB if present
                neigh = []
                for dy, dx in ((1,0),(-1,0),(0,1),(0,-1)):
                    ny, nx = (y + dy) % h, (x + dx) % w
                    if solid_mask[ny, nx]:
                        neigh.append(solid_rgb[ny, nx])
                color_arr[y, x, :3] = np.mean(neigh, axis=0).astype(np.uint8) if neigh else avg_rgb
                color_arr[y, x, 3] = 0

    strength = 2.4
    for y in range(h):
        for x in range(w):
            dx = (float(hfield[y, (x - 1) % w]) - float(hfield[y, (x + 1) % w])) * strength
            dy = (float(hfield[(y - 1) % h, x]) - float(hfield[(y + 1) % h, x])) * strength
            dz = 1.0
            inv = 1.0 / math.sqrt(dx * dx + dy * dy + dz * dz)
            normal_arr[y, x] = (
                int(round(clamp01(dx * inv * 0.5 + 0.5) * 255)),
                int(round(clamp01(dy * inv * 0.5 + 0.5) * 255)),
                int(round(clamp01(dz * inv * 0.5 + 0.5) * 255)),
            )

    return Image.fromarray(color_arr, "RGBA"), Image.fromarray(normal_arr, "RGB"), Image.fromarray(rough_arr, "RGB")


def pad_and_place(atlas: Image.Image, tile_16: Image.Image, col: int, row: int, inner: int = 480, pad: int = 16) -> None:
    stride = inner + 2 * pad  # 512
    ox = col * stride + pad
    oy = row * stride + pad
    up = tile_16.resize((inner, inner), Image.Resampling.NEAREST)
    atlas.paste(up, (ox, oy))
    # Clamp-replicate edges into 16px pad margin so bilinear/mipmaps never bleed across cells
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


def build_tree_atlas(loader: bpa.McAssetLoader) -> None:
    # Palettes chosen so all 3 species clearly read as distinct leaves while matching bright PBR sunlit look
    oak_pal = [
        (52, 98, 34),
        (78, 138, 46),
        (112, 176, 58),
        (158, 210, 82),
    ]
    spruce_pal = [
        (24, 58, 42),
        (36, 86, 62),
        (52, 114, 82),
        (78, 148, 108),
    ]
    birch_pal = [
        (78, 132, 46),
        (112, 168, 64),
        (148, 202, 86),
        (186, 228, 118),
    ]

    oak_c, oak_n, oak_r = make_16x16_leaf_pbr(202, oak_pal)
    spr_c, spr_n, spr_r = make_16x16_leaf_pbr(101, spruce_pal)
    bir_c, bir_n, bir_r = make_16x16_leaf_pbr(303, birch_pal)

    # Official 1.21.11 snow tile slightly pulled below pure 255 to avoid sunlight clipping
    snow_raw = loader.load_mc_tile("block/snow", None).convert("RGBA")
    sarr = np.array(snow_raw, dtype=np.float32)
    sarr[..., 0] = np.clip(sarr[..., 0] * (234.0 / 255.0), 0, 255)
    sarr[..., 1] = np.clip(sarr[..., 1] * (238.0 / 255.0), 0, 255)
    sarr[..., 2] = np.clip(sarr[..., 2] * (245.0 / 255.0), 0, 255)
    sarr[..., 3] = 255
    snow_c = Image.fromarray(sarr.astype(np.uint8), "RGBA")
    snow_n = Image.new("RGB", (16, 16), (128, 128, 255))
    snow_r = Image.new("RGB", (16, 16), (217, 217, 217))

    diff = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    nrm = Image.new("RGB", (1024, 1024), (128, 128, 255))
    rgh = Image.new("RGB", (1024, 1024), (200, 200, 200))

    # Layout (PIL rows: 0=top -> Roblox v=[0.5..1], 1=bottom -> Roblox v=[0..0.5])
    cells = [
        (0, 0, oak_c, oak_n, oak_r),
        (1, 0, spr_c, spr_n, spr_r),
        (0, 1, bir_c, bir_n, bir_r),
        (1, 1, snow_c, snow_n, snow_r),
    ]
    for col, row, c_img, n_img, r_img in cells:
        pad_and_place(diff, c_img, col, row)
        pad_and_place(nrm, n_img, col, row)
        pad_and_place(rgh, r_img, col, row)

    diff.save(os.path.join(OUT_TEX_DIR, "TreeAtlas_Color.png"))
    nrm.save(os.path.join(OUT_TEX_DIR, "TreeAtlas_Normal.png"))
    rgh.save(os.path.join(OUT_TEX_DIR, "TreeAtlas_Roughness.png"))
    print("Saved 1024x1024 TreeAtlas_{Color,Normal,Roughness}.png in", OUT_TEX_DIR)


def build_clean_glbs(grid, palette_list, loader: bpa.McAssetLoader) -> None:
    templates = [bpa.build_state_template(loader, bname, bprops) for bname, bprops in palette_list]
    opaque_flags = [t["opaque_cube"] for t in templates]

    tex_keys_by_mat: dict[str, set[tuple[str, tuple[int, int, int] | None]]] = {
        "MC_OpaqueHero": set(),
        "MC_OpaqueRest": set(),
        "MC_GlossIce": set(),
        "MC_CutoutStatic": set(),
        "MC_WindPlants": set(),
        "MC_Ice": set(),
    }
    band_buckets: dict[str, dict[tuple[str, int], list[tuple[int, int, int, dict[str, Any]]]]] = {
        b[0]: defaultdict(list) for b in bpa.BANDS
    }

    skipped_leaves = 0
    skipped_leaf_snow = 0
    kept_plants = 0

    for (wx, wy, wz), sid in grid.items():
        bname, _ = palette_list[sid]
        tmpl = templates[sid]
        if not tmpl["faces"]:
            continue

        # 1. Leaves live inside welded Blender FBXs
        if bname in bpa.LEAF_NAMES:
            skipped_leaves += 1
            continue

        # 2. Snow layers resting directly above leaf blocks also live inside welded FBXs
        if bname == "minecraft:snow":
            below_sid = grid.get((wx, wy - 1, wz))
            if below_sid is not None and palette_list[below_sid][0] in bpa.LEAF_NAMES:
                skipped_leaf_snow += 1
                continue

        bname_band = None
        for bn, ymin, ymax in bpa.BANDS:
            if ymin <= wy <= ymax:
                bname_band = bn
                break
        if bname_band is None:
            continue

        qx = 1 if wx >= 4 else 0
        qz = 1 if wz >= 77 else 0
        quad_id = qx * 2 + qz

        for f in tmpl["faces"]:
            mat = f["mat"]
            if mat == "MC_WindLeaves":
                continue
            cull = f["cull"]
            if cull is not None:
                nsid = grid.get((wx + cull[0], wy + cull[1], wz + cull[2]))
                if nsid is not None:
                    nb_name = palette_list[nsid][0]
                    if opaque_flags[nsid]:
                        continue
                    if bname == "minecraft:ice" and nb_name == "minecraft:ice":
                        continue
                    if bname == "minecraft:snow" and cull == (0, -1, 0):
                        continue
            if mat == "MC_WindPlants":
                kept_plants += 1
            tex_keys_by_mat[mat].add(f["tex_key"])
            band_buckets[bname_band][(mat, quad_id)].append((wx, wy, wz, f))

    print(f"Clean filter: skipped_leaves={skipped_leaves}, skipped_leaf_snow={skipped_leaf_snow}, kept_original_plant_faces={kept_plants}")

    hero_keys = sorted(tex_keys_by_mat["MC_OpaqueHero"] | tex_keys_by_mat["MC_GlossIce"])
    rest_keys = sorted(tex_keys_by_mat["MC_OpaqueRest"])
    cutout_keys = sorted(tex_keys_by_mat["MC_CutoutStatic"] | tex_keys_by_mat["MC_WindPlants"])
    ice_keys = sorted(tex_keys_by_mat["MC_Ice"])

    diff_hero, mr_hero, nrm_hero, uv_hero = bpa.build_atlas(
        hero_keys, loader, bpa.roughness_metal_for_tex, compute_normal=True, cell_inner=240, pad=8, wrap_pad=True
    )
    diff_rest, mr_rest, nrm_rest, uv_rest = bpa.build_atlas(
        rest_keys, loader, bpa.roughness_metal_for_tex, compute_normal=True, cell_inner=96, pad=4, wrap_pad=True
    )
    diff_cut, _, _, uv_cut = bpa.build_atlas(
        cutout_keys, loader, lambda _: (0.82, 0.0), compute_normal=False, cell_inner=160, pad=4, wrap_pad=False
    )
    if ice_keys:
        ice_tile = loader.load_mc_tile(ice_keys[0][0], ice_keys[0][1]).resize((128, 128), Image.Resampling.NEAREST)
    else:
        ice_tile = Image.new("RGBA", (128, 128), (160, 205, 255, 180))

    images_png = [
        bpa.encode_png_bytes(diff_hero),  # 0
        bpa.encode_png_bytes(mr_hero),    # 1
        bpa.encode_png_bytes(nrm_hero),   # 2
        bpa.encode_png_bytes(diff_rest),  # 3
        bpa.encode_png_bytes(mr_rest),    # 4
        bpa.encode_png_bytes(nrm_rest),   # 5
        bpa.encode_png_bytes(diff_cut),   # 6
        bpa.encode_png_bytes(ice_tile),   # 7
    ]
    textures_def = [
        {"sampler": 0, "source": 0},
        {"sampler": 0, "source": 1},
        {"sampler": 0, "source": 2},
        {"sampler": 0, "source": 3},
        {"sampler": 0, "source": 4},
        {"sampler": 0, "source": 5},
        {"sampler": 1, "source": 6},
        {"sampler": 1, "source": 7},
    ]
    materials_def = [
        {
            "name": "MC_OpaqueHero",
            "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 1}, "metallicFactor": 1.0, "roughnessFactor": 1.0},
            "normalTexture": {"index": 2, "scale": 1.0}, "alphaMode": "OPAQUE", "doubleSided": False,
        },
        {
            "name": "MC_OpaqueRest",
            "pbrMetallicRoughness": {"baseColorTexture": {"index": 3}, "metallicRoughnessTexture": {"index": 4}, "metallicFactor": 1.0, "roughnessFactor": 1.0},
            "normalTexture": {"index": 5, "scale": 1.0}, "alphaMode": "OPAQUE", "doubleSided": False,
        },
        {
            "name": "MC_GlossIce",
            "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.10},
            "alphaMode": "OPAQUE", "doubleSided": False,
        },
        {
            "name": "MC_CutoutStatic",
            "pbrMetallicRoughness": {"baseColorTexture": {"index": 6}, "metallicFactor": 0.0, "roughnessFactor": 0.80},
            "alphaMode": "MASK", "alphaCutoff": 0.45, "doubleSided": True,
        },
        {
            "name": "MC_WindPlants",
            "pbrMetallicRoughness": {"baseColorTexture": {"index": 6}, "metallicFactor": 0.0, "roughnessFactor": 0.85},
            "alphaMode": "MASK", "alphaCutoff": 0.45, "doubleSided": True,
        },
        {
            "name": "MC_Ice",
            "pbrMetallicRoughness": {"baseColorTexture": {"index": 7}, "metallicFactor": 0.0, "roughnessFactor": 0.08},
            "alphaMode": "BLEND", "doubleSided": False,
        },
    ]
    mat_idx_map = {m["name"]: i for i, m in enumerate(materials_def)}

    ox, oy, oz = bpa.ORIGIN_MC
    for band_name, _, _ in bpa.BANDS:
        buckets = band_buckets[band_name]
        band_meshes = []
        for (mat_name, quad_id), face_items in sorted(buckets.items()):
            max_faces = bpa.MAX_TRIS_PER_MESH // 2
            is_skinned = (mat_name == "MC_WindPlants")
            uv_lookup = (
                uv_hero if mat_name in ("MC_OpaqueHero", "MC_GlossIce")
                else (uv_rest if mat_name == "MC_OpaqueRest"
                      else (uv_cut if mat_name in ("MC_CutoutStatic", "MC_WindPlants") else None))
            )
            for part_idx in range(0, len(face_items), max_faces):
                chunk_items = face_items[part_idx : part_idx + max_faces]
                num_faces = len(chunk_items)
                positions = np.empty((num_faces * 4, 3), dtype=np.float32)
                normals = np.empty((num_faces * 4, 3), dtype=np.float32)
                uvs = np.empty((num_faces * 4, 2), dtype=np.float32)
                indices = np.empty((num_faces * 6,), dtype=np.uint32)
                joints = np.zeros((num_faces * 4, 4), dtype=np.uint16) if is_skinned else None
                weights = np.zeros((num_faces * 4, 4), dtype=np.float32) if is_skinned else None

                for fi, (wx, wy, wz, fd) in enumerate(chunk_items):
                    v0 = fi * 4
                    q = fd["quad"]
                    positions[v0 : v0 + 4, 0] = q[:, 0] + (wx - ox)
                    positions[v0 : v0 + 4, 1] = q[:, 1] + (wy - oy)
                    positions[v0 : v0 + 4, 2] = q[:, 2] + (wz - oz)
                    normals[v0 : v0 + 4] = fd["norm"]

                    uv_list = fd["uvs"]
                    if uv_lookup is not None:
                        ru0, rv0, ru1, rv1 = uv_lookup[fd["tex_key"]]
                        rw, rh = (ru1 - ru0), (rv1 - rv0)
                        for ci, (cu, cv) in enumerate(uv_list):
                            uvs[v0 + ci, 0] = ru0 + cu * rw
                            uvs[v0 + ci, 1] = rv0 + cv * rh
                    else:
                        for ci, (cu, cv) in enumerate(uv_list):
                            uvs[v0 + ci, 0] = 0.02 + cu * 0.96
                            uvs[v0 + ci, 1] = 0.02 + cv * 0.96

                    if is_skinned and joints is not None and weights is not None:
                        p1 = 1 + (((wx // 2) + (wz // 2) * 3 + (wy // 2) * 5) % 8)
                        min_y = fd.get("min_sway_y", 0.05)
                        for ci in range(4):
                            if q[ci, 1] <= min_y:
                                joints[v0 + ci, 0] = 0
                                weights[v0 + ci, 0] = 1.0
                            else:
                                joints[v0 + ci, 0] = p1
                                weights[v0 + ci, 0] = 1.0

                    i0 = fi * 6
                    indices[i0] = v0
                    indices[i0 + 1] = v0 + 1
                    indices[i0 + 2] = v0 + 2
                    indices[i0 + 3] = v0
                    indices[i0 + 4] = v0 + 2
                    indices[i0 + 5] = v0 + 3

                mesh_entry: dict[str, Any] = {
                    "name": f"{band_name}_{mat_name}_Q{quad_id}_P{part_idx // max_faces}",
                    "material_idx": mat_idx_map[mat_name],
                    "material_name": mat_name,
                    "positions": positions,
                    "normals": normals,
                    "uvs": uvs,
                    "indices": indices,
                }
                if is_skinned and joints is not None and weights is not None:
                    mesh_entry["joints"] = joints
                    mesh_entry["weights"] = weights
                band_meshes.append(mesh_entry)

        glb_path = os.path.join(OUT_MESH_DIR, f"ChristmasParkour_{band_name}_Clean.glb")
        fsize, band_info = bpa.write_glb(glb_path, band_meshes, materials_def, images_png, textures_def)
        assert fsize < 19 * 1024 * 1024, f"{glb_path} too big ({fsize})"
        print(f"Wrote {os.path.basename(glb_path)}: {fsize/1024/1024:.2f} MB, {band_info['mesh_count']} meshes, {band_info['total_tris']} tris")


def main():
    t0 = time.time()
    grid, palette_list, _ = bpa.parse_world()
    loader = bpa.McAssetLoader(bpa.JAR_PATH)
    build_tree_atlas(loader)
    build_clean_glbs(grid, palette_list, loader)
    print(f"ALL CLEAN GLBs + TREE ATLAS DONE in {time.time()-t0:.2f}s")


if __name__ == "__main__":
    main()

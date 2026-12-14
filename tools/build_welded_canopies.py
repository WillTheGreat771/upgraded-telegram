import bpy
import bmesh
import math
import json
import os
import random
from mathutils import Vector

OUT_MESH_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\meshes"
OUT_TEX_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures"
os.makedirs(OUT_MESH_DIR, exist_ok=True)
os.makedirs(OUT_TEX_DIR, exist_ok=True)

BLOCK_SIZE = 3.5


def clamp01(v: float) -> float:
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


def save_pixel_png(filepath: str, grid_w: int, grid_h: int, pixels_16: list, scale: int) -> None:
    """
    pixels_16: flat list of length grid_w * grid_h of (r, g, b, a) floats in [0, 1],
    bottom-to-top rows (Blender Image pixel order).
    Upscaled strictly with nearest-neighbor integer replication so SurfaceAppearance
    & ParticleEmitter render razor-sharp pixel art without blurry filtering.
    """
    out_w = grid_w * scale
    out_h = grid_h * scale
    img = bpy.data.images.new(name=os.path.basename(filepath), width=out_w, height=out_h, alpha=True)
    flat = [0.0] * (out_w * out_h * 4)
    for y in range(out_h):
        sy = y // scale
        for x in range(out_w):
            sx = x // scale
            r, g, b, a = pixels_16[sy * grid_w + sx]
            idx = (y * out_w + x) * 4
            flat[idx] = r
            flat[idx + 1] = g
            flat[idx + 2] = b
            flat[idx + 3] = a
    img.pixels.foreach_set(flat)
    img.filepath_raw = filepath
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def generate_foliage_pbr_set(prefix: str, seed: int, palette_rgb: list, out_dir: str) -> None:
    """
    Generate original 16x16 voxel leaf Color, Normal, and Roughness maps (upscaled 16x NEAREST -> 256x256).
    """
    rng = random.Random(seed)
    w, h = 16, 16
    height_field = [[0.5 for _ in range(w)] for _ in range(h)]
    color_px = [(0.0, 0.0, 0.0, 1.0)] * (w * h)
    rough_px = [(0.7, 0.7, 0.7, 1.0)] * (w * h)

    # Create diagonal multi-cluster leaf sprigs (2x2 & 3x2 pixel leaf motifs) so it looks crisp & natural
    for y in range(h):
        for x in range(w):
            # Subtle structured organic cluster wave + deterministic RNG
            cluster = math.sin((x + y * 0.7) * 1.15) * 0.25 + math.cos((x * 0.8 - y) * 1.35) * 0.25
            jitter = rng.uniform(-0.45, 0.45)
            hval = clamp01(0.5 + cluster * 0.65 + jitter * 0.55)
            # Crisp inner shadow frame subtly darker around very rim of block to echo layered foliage
            edge_dist = min(x, y, w - 1 - x, h - 1 - y)
            if edge_dist == 0:
                hval = clamp01(hval - 0.14)
            height_field[y][x] = hval

            # Quantize to 4 crisp palette shades (shadow, mid-dark, mid-bright, highlight)
            if hval < 0.26:
                c = palette_rgb[0]
                rough = 0.84
            elif hval < 0.54:
                c = palette_rgb[1]
                rough = 0.76
            elif hval < 0.78:
                c = palette_rgb[2]
                rough = 0.68
            else:
                c = palette_rgb[3]
                rough = 0.58

            # Minor pixel tint micro-variation keeping crisp palette identity
            tint = rng.uniform(-0.025, 0.025)
            color_px[y * w + x] = (
                clamp01(c[0] / 255.0 + tint),
                clamp01(c[1] / 255.0 + tint),
                clamp01(c[2] / 255.0 + tint),
                1.0,
            )
            rough_px[y * w + x] = (rough, rough, rough, 1.0)

    # Tangent-space normal map from wrapped 16x16 heightfield (tileable across neighboring blocks!)
    norm_px = [(0.5, 0.5, 1.0, 1.0)] * (w * h)
    strength = 2.4
    for y in range(h):
        for x in range(w):
            hl = height_field[y][(x - 1) % w]
            hr = height_field[y][(x + 1) % w]
            hd = height_field[(y - 1) % h][x]
            hu = height_field[(y + 1) % h][x]
            dx = (hl - hr) * strength
            dy = (hd - hu) * strength
            dz = 1.0
            inv_len = 1.0 / math.sqrt(dx * dx + dy * dy + dz * dz)
            nx = clamp01((dx * inv_len) * 0.5 + 0.5)
            ny = clamp01((dy * inv_len) * 0.5 + 0.5)
            nz = clamp01((dz * inv_len) * 0.5 + 0.5)
            norm_px[y * w + x] = (nx, ny, nz, 1.0)

    save_pixel_png(os.path.join(out_dir, f"{prefix}_Color.png"), w, h, color_px, scale=16)
    save_pixel_png(os.path.join(out_dir, f"{prefix}_Normal.png"), w, h, norm_px, scale=16)
    save_pixel_png(os.path.join(out_dir, f"{prefix}_Roughness.png"), w, h, rough_px, scale=16)


def generate_leaf_particle_png(filepath: str) -> None:
    """
    16x16 RGBA crisp diagonal single pixel leaf silhouette for falling particles (upscaled 4x -> 64x64).
    """
    w, h = 16, 16
    # Bottom-to-top rows (y=0 bottom, y=15 top)
    grid = [
        "................",
        "................",
        "...........##...",
        "..........####..",
        ".........######.",
        "........#######.",
        ".......########.",
        "......########..",
        ".....########...",
        "....########....",
        "....#######.....",
        "...#######......",
        "...#####........",
        "..###...........",
        ".#..............",
        "................",
    ]
    px = []
    for y in range(h):
        row = grid[y]
        for x in range(w):
            ch = row[x]
            if ch == ".":
                px.append((0.0, 0.0, 0.0, 0.0))
            else:
                # Crisp diagonal mid-rib highlight vs edge shading
                dist_diag = abs((15 - y) - x)
                if dist_diag <= 1:
                    px.append((0.88, 0.96, 0.72, 1.0))  # bright highlight so ColorSequence tints richly
                elif x + y > 18 or x < 5:
                    px.append((0.68, 0.80, 0.52, 1.0))
                else:
                    px.append((0.78, 0.90, 0.62, 1.0))
    save_pixel_png(filepath, w, h, px, scale=4)


def make_canopy_voxels(variant: str) -> set:
    occ = set()
    if variant == "Canopy_Small":
        # Sculpted 3x3x3 cluster: bottom=3x3 cross/rounded, mid=3x3, top=plus cross (10.5x10.5x10.5 studs)
        for gy in range(3):
            for gx in range(-1, 2):
                for gz in range(-1, 2):
                    if gy == 2 and (abs(gx) == 1 and abs(gz) == 1):
                        continue
                    if gy == 0 and (abs(gx) == 1 and abs(gz) == 1):
                        continue
                    occ.add((gx, gy, gz))
    elif variant == "Canopy_Medium":
        # Sculpted 5x4x5 canopy (17.5x14.0x17.5 studs)
        for gy in range(4):
            for gx in range(-2, 3):
                for gz in range(-2, 3):
                    d = abs(gx) + abs(gz)
                    if gy == 0:
                        if abs(gx) <= 2 and abs(gz) <= 2 and d <= 3:
                            occ.add((gx, gy, gz))
                    elif gy in (1, 2):
                        if not (abs(gx) == 2 and abs(gz) == 2):
                            occ.add((gx, gy, gz))
                    else:  # gy == 3 top crown
                        if abs(gx) <= 1 and abs(gz) <= 1 and d <= 1:
                            occ.add((gx, gy, gz))
    elif variant == "Canopy_Large":
        # Sculpted 7x5x7 grand canopy (24.5x17.5x24.5 studs)
        for gy in range(5):
            for gx in range(-3, 4):
                for gz in range(-3, 4):
                    r2 = gx * gx + gz * gz
                    if gy == 0:
                        if r2 <= 8:
                            occ.add((gx, gy, gz))
                    elif gy in (1, 2):
                        if r2 <= 10:
                            occ.add((gx, gy, gz))
                    elif gy == 3:
                        if r2 <= 5:
                            occ.add((gx, gy, gz))
                    else:  # gy == 4 crown
                        if r2 <= 2:
                            occ.add((gx, gy, gz))
    return occ


def build_welded_canopy(name: str, occ: set, tex_color_path: str) -> dict:
    # Clear existing objects cleanly
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 0.01  # 1 Blender unit = 1 stud (exported at cm scale cleanly)

    # Note: In Blender Z-up, we store (X, Y=Roblox Z, Z=Roblox Y), OR export with axis_forward='-Z', axis_up='Y':
    # Wait: Blender's FBX exporter converts Blender (+X, +Y, +Z_up) to FBX (+X, +Y_up, -Z) when axis_up='Y', axis_forward='-Z'!
    # That means Blender Z -> Roblox +Y (up!), Blender X -> Roblox +X, Blender Y -> Roblox -Z!
    # So build height along Blender +Z >= 0, width along X/Y centered at 0!
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    # Face definitions in Blender space (voxel unit = BLOCK_SIZE; gx->X, gz->Y, gy->Z_up)
    # Outward winding (CCW from outside)
    face_defs = [
        # +Z (top, gy+1)
        ((0, 1, 0), [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)]),
        # -Z (bottom, gy-1)
        ((0, -1, 0), [(0, 1, 0), (1, 1, 0), (1, 0, 0), (0, 0, 0)]),
        # +X (gx+1)
        ((1, 0, 0), [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)]),
        # -X (gx-1)
        ((-1, 0, 0), [(0, 1, 0), (0, 0, 0), (0, 0, 1), (0, 1, 1)]),
        # +Y_blender (gz+1)
        ((0, 0, 1), [(1, 1, 0), (0, 1, 0), (0, 1, 1), (1, 1, 1)]),
        # -Y_blender (gz-1)
        ((0, 0, -1), [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)]),
    ]
    uvs = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]

    emitted_faces = 0
    for (gx, gy, gz) in sorted(occ):
        bx0 = (gx - 0.5) * BLOCK_SIZE
        by0 = (gz - 0.5) * BLOCK_SIZE
        bz0 = gy * BLOCK_SIZE
        for (dx, dy, dz), corners in face_defs:
            if (gx + dx, gy + dy, gz + dz) in occ:
                # Internal shared face -> skip completely!
                continue
            verts = []
            for cx, cy, cz in corners:
                v = bm.verts.new((bx0 + cx * BLOCK_SIZE, by0 + cy * BLOCK_SIZE, bz0 + cz * BLOCK_SIZE))
                verts.append(v)
            f = bm.faces.new(verts)
            for loop, uv in zip(f.loops, uvs):
                loop[uv_layer].uv = uv
            emitted_faces += 1

    bm.verts.ensure_lookup_table()
    verts_before_weld = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    verts_after_weld = len(bm.verts)

    mesh_data = bpy.data.meshes.new(f"{name}_Mesh")
    bm.to_mesh(mesh_data)
    bm.free()

    mesh_obj = bpy.data.objects.new(name, mesh_data)
    scene.collection.objects.link(mesh_obj)

    # Preview material (Roblox uses SurfaceAppearance via AssetIds, this keeps FBX clean)
    mat = bpy.data.materials.new(name=f"{name}_Mat")
    mesh_data.materials.append(mat)

    # Compute exact bounding box of welded mesh in Blender space (X, Y, Z_up)
    coords = [v.co.copy() for v in mesh_data.vertices]
    min_v = Vector((min(c.x for c in coords), min(c.y for c in coords), min(c.z for c in coords)))
    max_v = Vector((max(c.x for c in coords), max(c.y for c in coords), max(c.z for c in coords)))
    size_v = max_v - min_v

    # Build 3x3x3 bone grid + Root bone
    arm_data = bpy.data.armatures.new(f"{name}_Armature")
    arm_obj = bpy.data.objects.new(f"{name}_Rig", arm_data)
    scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    root_eb = arm_data.edit_bones.new("Root")
    root_eb.head = Vector((0.0, 0.0, 0.0))
    root_eb.tail = Vector((0.0, 0.0, 1.0))
    root_eb.use_deform = False

    bone_positions = {}
    for ix in range(3):
        fx = 0.15 + 0.35 * ix  # spans 0.15, 0.50, 0.85 of bounds cleanly inside canopy
        bx = min_v.x + size_v.x * fx
        for iy in range(3):
            fy = 0.15 + 0.35 * iy  # vertical height in Roblox (Blender Z)
            bz = min_v.z + size_v.z * fy
            for iz in range(3):
                fz = 0.15 + 0.35 * iz
                by = min_v.y + size_v.y * fz
                bname = f"LeafBone_{ix}_{iy}_{iz}"
                eb = arm_data.edit_bones.new(bname)
                eb.head = Vector((bx, by, bz))
                eb.tail = Vector((bx, by, bz + 0.8))
                eb.parent = root_eb
                eb.use_deform = True
                bone_positions[bname] = Vector((bx, by, bz))

    bpy.ops.object.mode_set(mode="OBJECT")

    # Parent mesh to armature with Armature modifier + smooth normalized top-4 distance weights
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True

    vgroups = {bname: mesh_obj.vertex_groups.new(name=bname) for bname in bone_positions.keys()}
    sigma = BLOCK_SIZE * 1.15
    sigma2 = sigma * sigma

    bone_list = list(bone_positions.items())
    for vert in mesh_data.vertices:
        p = vert.co
        scored = []
        for bname, bp in bone_list:
            d2 = (p - bp).length_squared
            w = 1.0 / (d2 + sigma2)
            scored.append((w, bname))
        scored.sort(reverse=True)
        top4 = scored[:4]
        total_w = sum(w for w, _ in top4)
        for w, bname in top4:
            vgroups[bname].add([vert.index], w / total_w, "REPLACE")

    # Export clean FBX (selected Armature + Mesh only)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    fbx_path = os.path.join(OUT_MESH_DIR, f"{name}.fbx")
    bpy.ops.export_scene.fbx(
        filepath=fbx_path,
        use_selection=True,
        object_types={"ARMATURE", "MESH"},
        global_scale=1.0,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
        bake_space_transform=False,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
        use_armature_deform_only=False,
    )

    # Collider metadata in Roblox coordinates (X, Y_up=Z_blender, Z)
    collider_size = [round(size_v.x, 3), round(size_v.z, 3), round(size_v.y, 3)]
    collider_center = [
        round((min_v.x + max_v.x) * 0.5, 3),
        round((min_v.z + max_v.z) * 0.5, 3),
        round(-(min_v.y + max_v.y) * 0.5, 3),
    ]
    info = {
        "variant": name,
        "fbx": fbx_path,
        "voxelCount": len(occ),
        "emittedFaces": emitted_faces,
        "vertsBeforeWeld": verts_before_weld,
        "vertsAfterWeld": verts_after_weld,
        "deformBones": len(bone_positions),
        "expectedSizeStuds": collider_size,
        "colliderCenterOffset": collider_center,
    }
    print(f"[CANOPY] {name}: voxels={len(occ)} faces={emitted_faces} verts={verts_before_weld}->{verts_after_weld} bones={len(bone_positions)} size={collider_size}")
    return info


def main():
    # Ensure temp scene to run texture generation
    bpy.ops.wm.read_factory_settings(use_empty=True)

    # 1. Generate 7 original DMCA-safe 16x16 pixel PBR textures + leaf particle
    spruce_palette = [
        (38, 78, 44),    # deep pine shadow
        (56, 108, 62),   # mid pine
        (78, 138, 78),   # sunlit evergreen
        (114, 174, 104), # crisp frost-kissed highlight
    ]
    oak_palette = [
        (52, 98, 34),    # deep olive shadow
        (78, 138, 46),   # mid leaf green
        (112, 176, 58),  # warm afternoon leaf
        (158, 210, 82),  # golden sunlit leaf tip
    ]
    generate_foliage_pbr_set("Leaf_Spruce", seed=101, palette_rgb=spruce_palette, out_dir=OUT_TEX_DIR)
    generate_foliage_pbr_set("Leaf_Oak", seed=202, palette_rgb=oak_palette, out_dir=OUT_TEX_DIR)
    generate_leaf_particle_png(os.path.join(OUT_TEX_DIR, "Leaf_Particle_16x16.png"))
    print("[TEXTURES] Generated 7 crisp pixel PBR & particle PNGs in", OUT_TEX_DIR)

    # 2. Build & export 3 welded 3x3x3-boned canopy FBX meshes
    colliders = {}
    for variant in ("Canopy_Small", "Canopy_Medium", "Canopy_Large"):
        occ = make_canopy_voxels(variant)
        colliders[variant] = build_welded_canopy(variant, occ, os.path.join(OUT_TEX_DIR, "Leaf_Spruce_Color.png"))

    coll_path = os.path.join(OUT_MESH_DIR, "canopy_colliders.json")
    with open(coll_path, "w", encoding="utf-8") as f:
        json.dump(colliders, f, indent=2)
    print("[COLLIDERS] Wrote", coll_path)


if __name__ == "__main__":
    main()

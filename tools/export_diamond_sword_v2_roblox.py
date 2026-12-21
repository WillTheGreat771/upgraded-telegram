"""
Prepare crisp 1024x1024 matte teal-cyan ColorMap, 16x16 pure-white RoughnessMap,
and export the watertight zero-gap 3D Diamond Short Sword FBX (14:14:1 cubic voxels)
for Roblox Studio import.

Outputs (inside approved Open Cloud upload folder):
  - C:\\Users\\fashi\\Documents\\FFA Game Textures\\build\\assets\\textures\\PvP_diamond_sword_v2_color.png
  - C:\\Users\\fashi\\Documents\\FFA Game Textures\\build\\assets\\textures\\PvP_matte_roughness.png
  - C:\\Users\\fashi\\Documents\\FFA Game Textures\\build\\assets\\meshes\\PvP_diamond_sword_v2.fbx

Run with Blender 5.2:
  blender --background --python tools/export_diamond_sword_v2_roblox.py
"""
from __future__ import annotations

import os
import bpy
import bmesh
from mathutils import Vector

ARTIFACT_DIR = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325"
ICON16_PATH = os.path.join(ARTIFACT_DIR, "diamond_sword_inventory_icon_16x16.png")

OUT_TEX_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures"
OUT_MESH_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\meshes"
OUT_COLOR = os.path.join(OUT_TEX_DIR, "PvP_diamond_sword_v2_color.png")
OUT_ROUGH = os.path.join(OUT_TEX_DIR, "PvP_matte_roughness.png")
OUT_FBX = os.path.join(OUT_MESH_DIR, "PvP_diamond_sword_v2.fbx")

os.makedirs(OUT_TEX_DIR, exist_ok=True)
os.makedirs(OUT_MESH_DIR, exist_ok=True)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.scale_length = 0.01


def write_png_from_rgba_16(rgba_16_top_to_bot: list[list[tuple[float, float, float, float]]], scale: int, out_path: str) -> None:
    """Save crisp nearest-upscaled RGBA PNG strictly via Blender image API (no external PIL needed)."""
    h, w = len(rgba_16_top_to_bot), len(rgba_16_top_to_bot[0])
    tw, th = w * scale, h * scale
    img = bpy.data.images.new("TmpExport", width=tw, height=th, alpha=True, float_buffer=False)
    # Blender expects flat list bottom-to-top in sRGB-encoded float? Setting colorspace_settings.name = 'Non-Color'
    # writes raw bytes verbatim!
    img.colorspace_settings.name = "Non-Color"
    buf = [0.0] * (tw * th * 4)
    for by in range(th):
        ty = h - 1 - (by // scale)
        row = rgba_16_top_to_bot[ty]
        row_off = by * tw * 4
        for bx in range(tw):
            tx = bx // scale
            r, g, b, a = row[tx]
            idx = row_off + bx * 4
            buf[idx] = r
            buf[idx + 1] = g
            buf[idx + 2] = b
            buf[idx + 3] = a
    img.pixels.foreach_set(buf)
    img.filepath_raw = out_path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def load_icon_16(png_path: str) -> tuple[int, int, list[list[tuple[int, int, int, int]]]]:
    """Read raw 8-bit sRGB pixel tuples (top-to-bottom) using Non-Color colorspace."""
    img = bpy.data.images.load(png_path, check_existing=False)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size[0], img.size[1]
    pix = list(img.pixels[:])
    bpy.data.images.remove(img)
    grid: list[list[tuple[int, int, int, int]]] = []
    for ty in range(h):
        by = h - 1 - ty
        row: list[tuple[int, int, int, int]] = []
        for tx in range(w):
            i = (by * w + tx) * 4
            r = int(round(max(0.0, min(1.0, pix[i])) * 255))
            g = int(round(max(0.0, min(1.0, pix[i + 1])) * 255))
            b = int(round(max(0.0, min(1.0, pix[i + 2])) * 255))
            a = int(round(max(0.0, min(1.0, pix[i + 3])) * 255))
            row.append((r, g, b, a))
        grid.append(row)
    return w, h, grid


def generate_textures(mask_png: str) -> tuple[int, int, list[list[bool]]]:
    w, h, grid = load_icon_16(mask_png)
    solid = [[grid[ty][tx][3] >= 128 for tx in range(w)] for ty in range(h)]

    # Gather opaque pixels for nearest-neighbor dilation
    opaque_pts = [(tx, ty, grid[ty][tx][:3]) for ty in range(h) for tx in range(w) if solid[ty][tx]]
    print(f"[TEX] Loaded {w}x{h} icon: {len(opaque_pts)} opaque pixels")

    # Dilate + darken/cool slightly (~0.70x sRGB) so under Roblox Studio bright Future daylight
    # (#FFFFFF sun + sky) the sword renders rich matte teal-cyan (matching user_ref_v4.jpg) with zero neon blowout!
    scale_factor = 0.70
    rgba_dilated: list[list[tuple[float, float, float, float]]] = []
    for ty in range(h):
        row_out: list[tuple[float, float, float, float]] = []
        for tx in range(w):
            if solid[ty][tx]:
                r, g, b = grid[ty][tx][:3]
            else:
                best_d = 10**9
                r, g, b = (0, 0, 0)
                for ox, oy, rgb in opaque_pts:
                    d2 = (ox - tx) * (ox - tx) + (oy - ty) * (oy - ty)
                    if d2 < best_d:
                        best_d = d2
                        r, g, b = rgb
            # Slight cool-down on cyan/teal highlights so brightest pixels stay deep teal-cyan (#68B8AE-ish)
            rd = max(0, min(255, int(round(r * scale_factor * 0.94))))
            gd = max(0, min(255, int(round(g * scale_factor * 1.00))))
            bd = max(0, min(255, int(round(b * scale_factor * 0.98))))
            row_out.append((rd / 255.0, gd / 255.0, bd / 255.0, 1.0))
        rgba_dilated.append(row_out)

    # Upscale 16x16 -> 1024x1024 (64x64 texels per MC pixel) via exact integer NEAREST
    write_png_from_rgba_16(rgba_dilated, 64, OUT_COLOR)
    print(f"[TEX] Saved 1024x1024 matte teal-cyan ColorMap -> {OUT_COLOR}")

    # Pure white 16x16 RoughnessMap (Roughness = 1.0, completely matte, zero glare!)
    white_16 = [[(1.0, 1.0, 1.0, 1.0) for _ in range(16)] for _ in range(16)]
    write_png_from_rgba_16(white_16, 1, OUT_ROUGH)
    print(f"[TEX] Saved 16x16 pure matte RoughnessMap -> {OUT_ROUGH}")

    return w, h, solid


def build_and_export_fbx(w: int, h: int, solid: list[list[bool]]) -> None:
    # Exact cubic 14:14:1 proportions centered at the 14x14 AABB center (7.0, 7.0)
    # 1px = 2.0 / 16.0 = 0.125 studs -> AABB size = 1.75 x 1.75 x 0.125 studs
    solid_xs = [tx for ty in range(h) for tx in range(w) if solid[ty][tx]]
    solid_bys = [h - 1 - ty for ty in range(h) for tx in range(w) if solid[ty][tx]]
    min_x, max_x = min(solid_xs), max(solid_xs) + 1
    min_by, max_by = min(solid_bys), max(solid_bys) + 1
    cx = 0.5 * (min_x + max_x)
    cby = 0.5 * (min_by + max_by)
    print(f"[AABB] x=[{min_x}..{max_x}] (w={max_x-min_x}), by=[{min_by}..{max_by}] (h={max_by-min_by}), center=({cx}, {cby})")

    px_size = 2.0 / 16.0  # 0.125 studs
    half_t = 0.5 * px_size
    # Inset UV by 0.004 (~4 texels inside each 64x64 pixel cell of the 1024x1024 ColorMap)
    eps = 0.004

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    def is_solid(tx: int, ty: int) -> bool:
        if tx < 0 or tx >= w or ty < 0 or ty >= h:
            return False
        return solid[ty][tx]

    def add_quad(pts: list[tuple[float, float, float]], uvs: list[tuple[float, float]]) -> None:
        vs = [bm.verts.new(Vector(p)) for p in pts]
        try:
            f = bm.faces.new(vs)
        except ValueError:
            return
        f.smooth = False
        for loop, uv in zip(f.loops, uvs):
            loop[uv_layer].uv = uv

    for ty in range(h):
        by = h - 1 - ty
        for tx in range(w):
            if not solid[ty][tx]:
                continue
            x0 = (tx - cx) * px_size
            x1 = (tx + 1 - cx) * px_size
            z0 = (by - cby) * px_size
            z1 = (by + 1 - cby) * px_size
            y0, y1 = -half_t, half_t

            u0 = (tx / w) + eps
            u1 = ((tx + 1) / w) - eps
            v0 = (by / h) + eps
            v1 = ((by + 1) / h) - eps

            # Front (+Y in Blender -> -Z in Roblox) & Back (-Y in Blender -> +Z in Roblox)
            add_quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(u1, v0), (u0, v0), (u0, v1), (u1, v1)])
            add_quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

            # Exposed boundary side faces only (zero interior walls)
            if not is_solid(tx - 1, ty):
                add_quad([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
            if not is_solid(tx + 1, ty):
                add_quad([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
            if not is_solid(tx, ty + 1):
                add_quad([(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
            if not is_solid(tx, ty - 1):
                add_quad([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    open_edges = sum(1 for e in bm.edges if len(e.link_faces) != 2)
    print(f"[MESH] diamond_sword_v2: verts={len(bm.verts)}, faces={len(bm.faces)}, non_manifold_edges={open_edges}")
    assert open_edges == 0, f"Expected watertight mesh (0 non-manifold edges), got {open_edges}"

    mesh = bpy.data.meshes.new("PvP_diamond_sword_v2_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = False

    obj = bpy.data.objects.new("diamond_sword", mesh)
    bpy.context.collection.objects.link(obj)

    mat = bpy.data.materials.new(name="Mat_diamond_sword_v2")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Roughness"].default_value = 1.0
        if "Specular IOR Level" in bsdf.inputs:
            bsdf.inputs["Specular IOR Level"].default_value = 0.0
        tex_node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex_node.image = bpy.data.images.load(OUT_COLOR)
        tex_node.interpolation = "Closest"
        mat.node_tree.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    obj.data.materials.append(mat)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    bpy.ops.export_scene.fbx(
        filepath=OUT_FBX,
        use_selection=True,
        object_types={"MESH"},
        global_scale=1.0,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="-Z",
        axis_up="Y",
        bake_space_transform=False,
        mesh_smooth_type="FACE",
        bake_anim=False,
    )

    coords = [v.co for v in mesh.vertices]
    rbx_sz = (
        round(max(c.x for c in coords) - min(c.x for c in coords), 4),
        round(max(c.z for c in coords) - min(c.z for c in coords), 4),
        round(max(c.y for c in coords) - min(c.y for c in coords), 4),
    )
    print(f"[FBX] Exported diamond_sword v2 rbxSize={rbx_sz} -> {OUT_FBX}")


def main() -> None:
    clear_scene()
    w, h, solid = generate_textures(ICON16_PATH)
    build_and_export_fbx(w, h, solid)


if __name__ == "__main__":
    main()

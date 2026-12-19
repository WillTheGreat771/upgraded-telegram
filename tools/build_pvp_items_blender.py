"""
Step 2a: Headless Blender 5.2 script building all 14 3D Minecraft PvP item meshes (.fbx).
- 13 pixel-extruded voxel items (exterior faces only, merged vertices, crisp pixel cell UVs).
- 1 authentic 3D Minecraft Shield (wooden/iron plate + rear grip handle UV-mapped to shield_base_nopattern layout).
- 1 Blender unit = 1 Roblox stud (unit_settings.scale_length = 0.01, axis_forward='-Z', axis_up='Y').
Output: C:\\Users\\fashi\\Documents\\FFA Game Textures\\build\\assets\\meshes\\PvP_<id>.fbx
"""
from __future__ import annotations

import os
import sys
import bpy
import bmesh
from mathutils import Vector

TEX_ROOT = r"C:\Users\fashi\Documents\FFA Game Textures\assets\minecraft\textures"
OUT_MESH_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\meshes"
ENH_TEX_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\textures"

os.makedirs(OUT_MESH_DIR, exist_ok=True)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.scale_length = 0.01


def load_alpha_grid(png_path: str, max_dim: int = 32) -> tuple[int, int, list[list[bool]]]:
    """Load alpha mask strictly via Blender image API (no PIL dependency needed inside Blender)."""
    img = bpy.data.images.load(png_path, check_existing=False)
    w, h = img.size[0], img.size[1]
    pixels = list(img.pixels[:])  # flat RGBA floats, row 0 = BOTTOM of PNG!
    bpy.data.images.remove(img)

    # Downsample mask if > max_dim (e.g. ender_pearl.png is 256x256 -> crisp 32x32 voxel grid)
    if w > max_dim or h > max_dim:
        tw, th = max_dim, max_dim
        grid: list[list[bool]] = []
        for ty in range(th):  # ty = 0 is TOP of image (matching PIL convention)
            row: list[bool] = []
            # Map ty (0=top) to Blender sy (h-1=top)
            sy = int((th - 1 - ty + 0.5) * h / th)
            sy = max(0, min(h - 1, sy))
            for tx in range(tw):
                sx = int((tx + 0.5) * w / tw)
                sx = max(0, min(w - 1, sx))
                alpha = pixels[(sy * w + sx) * 4 + 3]
                row.append(alpha >= 0.5)
            grid.append(row)
        return tw, th, grid

    grid = []
    for ty in range(h):  # ty = 0 is TOP of PNG
        by = h - 1 - ty
        row = [pixels[(by * w + tx) * 4 + 3] >= 0.5 for tx in range(w)]
        grid.append(row)
    return w, h, grid


def build_extruded_item(
    item_id: str,
    mask_png: str,
    target_span: float,
    thickness: float,
    pivot_mode: str,
) -> dict:
    """
    pivot_mode:
      - 'tool_grip': diagonal tools/swords -> origin at (0.22*W, 0.22*H) from bottom-left
      - 'bow_grip': bow -> origin at (0.52*W, 0.48*H) from bottom-left
      - 'center': handheld items -> origin at bbox center
    """
    clear_scene()
    w, h, solid = load_alpha_grid(mask_png, max_dim=32)

    # Compute tight solid pixel bounding box (ty=0 top, py_b=0 bottom)
    solid_xs: list[int] = []
    solid_bys: list[int] = []
    for ty in range(h):
        for tx in range(w):
            if solid[ty][tx]:
                solid_xs.append(tx)
                solid_bys.append(h - 1 - ty)
    if not solid_xs:
        raise RuntimeError(f"No opaque pixels found in {mask_png}")

    min_x, max_x = min(solid_xs), max(solid_xs) + 1
    min_by, max_by = min(solid_bys), max(solid_bys) + 1
    span_px = max(max_x - min_x, max_by - min_by)
    px_size = target_span / float(span_px)

    if pivot_mode == "tool_grip":
        piv_x = 0.22 * w
        piv_by = 0.22 * h
    elif pivot_mode == "bow_grip":
        piv_x = 0.52 * w
        piv_by = 0.48 * h
    else:
        piv_x = 0.5 * (min_x + max_x)
        piv_by = 0.5 * (min_by + max_by)

    half_t = 0.5 * thickness
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    eps = 0.0012

    def is_solid(tx: int, ty: int) -> bool:
        if tx < 0 or tx >= w or ty < 0 or ty >= h:
            return False
        return solid[ty][tx]

    def add_quad(verts_xyz: list[tuple[float, float, float]], uvs: list[tuple[float, float]]) -> None:
        vs = [bm.verts.new(Vector(co)) for co in verts_xyz]
        try:
            f = bm.faces.new(vs)
        except ValueError:
            return
        f.smooth = False
        for loop, uv in zip(f.loops, uvs):
            loop[uv_layer].uv = uv

    for ty in range(h):
        by = h - 1 - ty  # 0 at bottom, h-1 at top
        for tx in range(w):
            if not solid[ty][tx]:
                continue
            x0 = (tx - piv_x) * px_size
            x1 = (tx + 1 - piv_x) * px_size
            z0 = (by - piv_by) * px_size
            z1 = (by + 1 - piv_by) * px_size
            y0, y1 = -half_t, half_t

            # Pixel UV cell (v=1 is PNG top, v=0 is PNG bottom)
            u0 = (tx / w) + eps
            u1 = ((tx + 1) / w) - eps
            v0 = (by / h) + eps
            v1 = ((by + 1) / h) - eps
            uc = (tx + 0.5) / w
            vc = (by + 0.5) / h

            # Front face (+Y in Blender -> -Z in Roblox) and Back face (-Y in Blender -> +Z in Roblox)
            # Outward normals verified via right-hand rule:
            # +Y normal: (x1,y1,z0) -> (x0,y1,z0) -> (x0,y1,z1) -> (x1,y1,z1)
            add_quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(u1, v0), (u0, v0), (u0, v1), (u1, v1)])
            # -Y normal: (x0,y0,z0) -> (x1,y0,z0) -> (x1,y0,z1) -> (x0,y0,z1)
            add_quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

            # Side boundary faces where neighbor pixel is transparent
            # Left (-X)
            if not is_solid(tx - 1, ty):
                add_quad([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], [(uc, vc)] * 4)
            # Right (+X)
            if not is_solid(tx + 1, ty):
                add_quad([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], [(uc, vc)] * 4)
            # Bottom (-Z, ty + 1)
            if not is_solid(tx, ty + 1):
                add_quad([(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)], [(uc, vc)] * 4)
            # Top (+Z, ty - 1)
            if not is_solid(tx, ty - 1):
                add_quad([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], [(uc, vc)] * 4)

    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    mesh = bpy.data.meshes.new(f"PvP_{item_id}_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(item_id, mesh)
    bpy.context.collection.objects.link(obj)

    # Assign enhanced texture preview material for clean FBX UV metadata
    mat = bpy.data.materials.new(name=f"Mat_{item_id}")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    tex_path = os.path.join(ENH_TEX_DIR, f"PvP_{item_id}.png")
    if bsdf and os.path.exists(tex_path):
        tex_node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex_node.image = bpy.data.images.load(tex_path)
        tex_node.interpolation = "Closest"
        mat.node_tree.links.new(bsdf.inputs["Base Color"], tex_node.outputs["Color"])
    obj.data.materials.append(mat)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    fbx_path = os.path.join(OUT_MESH_DIR, f"PvP_{item_id}.fbx")
    bpy.ops.export_scene.fbx(
        filepath=fbx_path,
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
    sz = (
        round(max(c.x for c in coords) - min(c.x for c in coords), 3),
        round(max(c.z for c in coords) - min(c.z for c in coords), 3),
        round(max(c.y for c in coords) - min(c.y for c in coords), 3),
    )
    print(f"[FBX] {item_id:18s}: verts={len(mesh.vertices):4d} faces={len(mesh.polygons):4d} rbxSize={sz} -> {fbx_path}")
    return {"id": item_id, "fbx": fbx_path, "verts": len(mesh.vertices), "faces": len(mesh.polygons), "size": sz}


def build_3d_shield() -> dict:
    """Build authentic 3D Minecraft Shield (plate + rear handle) mapped onto 64x64 shield_base_nopattern UV layout."""
    clear_scene()
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    def uv_rect(px0: float, py0: float, px1: float, py1: float) -> tuple[float, float, float, float]:
        # Minecraft shield texture is 64x64, top-left origin -> Blender v=1 is top
        return (px0 / 64.0 + 0.001, 1.0 - py1 / 64.0 + 0.001, px1 / 64.0 - 0.001, 1.0 - py0 / 64.0 - 0.001)

    def add_uv_box(cx: float, cy: float, cz: float, sx: float, sy: float, sz: float, face_uvs: dict[str, tuple[float, float, float, float]]):
        hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
        x0, x1 = cx - hx, cx + hx
        y0, y1 = cy - hy, cy + hy
        z0, z1 = cz - hz, cz + hz

        def q(pts, rect):
            u0, v0, u1, v1 = rect
            vs = [bm.verts.new(Vector(p)) for p in pts]
            f = bm.faces.new(vs)
            f.smooth = False
            for loop, uv in zip(f.loops, [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]):
                loop[uv_layer].uv = uv

        q([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], face_uvs["front"])  # +Y front
        q([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], face_uvs["back"])   # -Y back
        q([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], face_uvs["left"])   # -X
        q([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], face_uvs["right"])  # +X
        q([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], face_uvs["top"])    # +Z
        q([(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)], face_uvs["bottom"]) # -Z

    # Plate: 1.05 wide x 1.95 tall x 0.10 thick, UV matches shield_base_nopattern.png (64x64)
    add_uv_box(0.0, 0.0, 0.0, 1.05, 0.10, 1.95, {
        "front": uv_rect(1, 1, 13, 23),
        "back": uv_rect(14, 1, 26, 23),
        "left": uv_rect(0, 1, 1, 23),
        "right": uv_rect(13, 1, 14, 23),
        "top": uv_rect(1, 0, 13, 1),
        "bottom": uv_rect(13, 0, 25, 1),
    })

    # Rear wooden grip handle: 0.18 x 0.38 depth x 0.52 tall on -Y back
    handle_uv = uv_rect(26, 6, 32, 12)
    add_uv_box(0.0, -0.24, 0.0, 0.18, 0.38, 0.52, {
        "front": handle_uv,
        "back": uv_rect(32, 6, 38, 12),
        "left": handle_uv,
        "right": handle_uv,
        "top": uv_rect(26, 0, 32, 6),
        "bottom": uv_rect(32, 0, 38, 6),
    })

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("PvP_shield_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new("shield", mesh)
    bpy.context.collection.objects.link(obj)

    mat = bpy.data.materials.new(name="Mat_shield")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    tex_path = os.path.join(ENH_TEX_DIR, "PvP_shield_tex.png")
    if bsdf and os.path.exists(tex_path):
        tex_node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex_node.image = bpy.data.images.load(tex_path)
        tex_node.interpolation = "Closest"
        mat.node_tree.links.new(bsdf.inputs["Base Color"], tex_node.outputs["Color"])
    obj.data.materials.append(mat)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    fbx_path = os.path.join(OUT_MESH_DIR, "PvP_shield.fbx")
    bpy.ops.export_scene.fbx(
        filepath=fbx_path,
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
    print(f"[FBX] {'shield':18s}: verts={len(mesh.vertices):4d} faces={len(mesh.polygons):4d} -> {fbx_path}")
    return {"id": "shield", "fbx": fbx_path, "verts": len(mesh.vertices), "faces": len(mesh.polygons)}


def main() -> None:
    specs = [
        ("diamond_sword", "item/diamond_sword.png", 1.85, 0.095, "tool_grip"),
        ("netherite_sword", "item/netherite_sword.png", 1.85, 0.095, "tool_grip"),
        ("iron_sword", "item/iron_sword.png", 1.85, 0.095, "tool_grip"),
        ("diamond_axe", "item/diamond_axe.png", 1.75, 0.095, "tool_grip"),
        ("diamond_pickaxe", "item/diamond_pickaxe.png", 1.75, 0.095, "tool_grip"),
        ("diamond_shovel", "item/diamond_shovel.png", 1.75, 0.090, "tool_grip"),
        ("diamond_hoe", "item/diamond_hoe.png", 1.75, 0.090, "tool_grip"),
        ("ender_pearl", "item/ender_pearl.png", 1.05, 0.10, "center"),
        ("bow", "item/bow.png", 1.55, 0.095, "bow_grip"),
        ("totem_of_undying", "item/totem_of_undying.png", 1.05, 0.095, "center"),
        ("splash_potion", "PvP_splash_potion.png", 1.05, 0.095, "center"),
        ("water_bucket", "item/water_bucket.png", 1.05, 0.10, "center"),
        ("golden_apple", "item/golden_apple.png", 1.05, 0.095, "center"),
    ]

    results = []
    for item_id, rel, span, thick, pivot in specs:
        src = os.path.join(ENH_TEX_DIR, rel) if rel.startswith("PvP_") else os.path.join(TEX_ROOT, rel.replace("/", os.sep))
        results.append(build_extruded_item(item_id, src, span, thick, pivot))

    results.append(build_3d_shield())
    print(f"[DONE] Exported {len(results)} Blender 3D PvP item FBXs -> {OUT_MESH_DIR}")


if __name__ == "__main__":
    main()

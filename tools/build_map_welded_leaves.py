"""
Headless Blender 5.x script: converts map_leaves_voxels.json into 8 welded,
continuously-skinned .fbx meshes combining Oak/Spruce/Birch leaf tiles AND
welded leaf-resting Snow caps in one 2x2 padded PBR TreeAtlas, with 100% static
Root pinning along trunk/wall interfaces so foliage never clips into trunks.
"""
import json
import os
import bpy
import bmesh
from mathutils import Vector

SPEC_JSON = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch\map_leaves_voxels.json"
OUT_MESH_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\meshes"
MANIFEST_OUT = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch\map_leaves_manifest.json"
os.makedirs(OUT_MESH_DIR, exist_ok=True)

# 0:+Y, 1:-Y, 2:+X, 3:-X, 4:+Z, 5:-Z (unit corners scaled vertically by h_blk)
FACE_CORNERS_UNIT = [
    [(0, 1, 0), (1, 1, 0), (1, 1, 1), (0, 1, 1)],  # 0: +Y top
    [(0, 0, 1), (1, 0, 1), (1, 0, 0), (0, 0, 0)],  # 1: -Y bottom
    [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)],  # 2: +X
    [(0, 0, 1), (0, 1, 1), (0, 1, 0), (0, 0, 0)],  # 3: -X
    [(1, 0, 1), (1, 1, 1), (0, 1, 1), (0, 0, 1)],  # 4: +Z
    [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)],  # 5: -Z
]
FACE_NORMALS_MC = [
    (0, 1, 0),
    (0, -1, 0),
    (1, 0, 0),
    (-1, 0, 0),
    (0, 0, 1),
    (0, 0, -1),
]

# 2x2 padded 1024x1024 TreeAtlas (each cell=512, pad=16 -> inner=480)
# Blender UV: v=1 is PNG top, v=0 is PNG bottom!
PAD_UV = 16.0 / 1024.0
INNER_UV = 480.0 / 1024.0
# tile_id: 0=Oak(TL), 1=Spruce(TR), 2=Birch(BL), 3=Snow(BR)
TILE_ORIGIN_UV = {
    0: (0.0 + PAD_UV, 0.5 + PAD_UV),
    1: (0.5 + PAD_UV, 0.5 + PAD_UV),
    2: (0.0 + PAD_UV, 0.0 + PAD_UV),
    3: (0.5 + PAD_UV, 0.0 + PAD_UV),
}


def face_corner_uvs(d_idx: int, tid: int, h_blk: float, corners_u):
    u0, v0 = TILE_ORIGIN_UV[tid]
    uvs = []
    for cx, cy, cz in corners_u:
        if d_idx in (0, 1):
            lu, lv = float(cx), float(cz)
        elif d_idx in (2, 3):
            lu, lv = float(cz), float(cy) * h_blk
        else:
            lu, lv = float(cx), float(cy) * h_blk
        uvs.append((u0 + lu * INNER_UV, v0 + lv * INNER_UV))
    return uvs


def mc_to_blender(mx: float, my: float, mz: float, origin_mc, S: float, center_rbx) -> Vector:
    ox, oy, oz = origin_mc
    cx, cy, cz = center_rbx
    rx = (mx - ox) * S - cx
    ry = (my - oy) * S - cy
    rz = (mz - oz) * S - cz
    return Vector((rx, -rz, ry))


def rbx_to_blender(rx: float, ry: float, rz: float, center_rbx) -> Vector:
    cx, cy, cz = center_rbx
    return Vector((rx - cx, -(rz - cz), ry - cy))


def build_chunk_fbx(spec: dict) -> dict:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 0.01

    name = spec["name"]
    origin_mc = spec["origin_mc"]
    S = float(spec["block_studs"])
    center = spec["world_center"]

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()
    snow_top_parent_bl = {}

    for vx, vy, vz, d_idx, tid, h_blk in spec["faces"]:
        corners = FACE_CORNERS_UNIT[d_idx]
        ndx, ndy, ndz = FACE_NORMALS_MC[d_idx]
        out_n = Vector((ndx, -ndz, ndy))
        uv_list = face_corner_uvs(d_idx, tid, h_blk, corners)

        verts = []
        for cx, cy, cz in corners:
            p_bl = mc_to_blender(vx + cx, vy + cy * h_blk, vz + cz, origin_mc, S, center)
            if tid == 3 and cy == 1:
                bot_bl = mc_to_blender(vx + cx, vy, vz + cz, origin_mc, S, center)
                top_key = (round(p_bl.x * 100), round(p_bl.y * 100), round(p_bl.z * 100))
                snow_top_parent_bl[top_key] = bot_bl
            verts.append(bm.verts.new(p_bl))
        f = bm.faces.new(verts)
        f.normal_update()
        if f.normal.dot(out_n) < 0.0:
            f.normal_flip()
        for loop, uv in zip(f.loops, uv_list):
            loop[uv_layer].uv = uv

    bm.verts.ensure_lookup_table()
    verts_before = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.verts.ensure_lookup_table()
    verts_after = len(bm.verts)

    mesh_data = bpy.data.meshes.new(f"{name}_Mesh")
    bm.to_mesh(mesh_data)
    bm.free()

    mesh_obj = bpy.data.objects.new(name, mesh_data)
    scene.collection.objects.link(mesh_obj)

    mat = bpy.data.materials.new(name=f"{name}_Mat")
    mesh_data.materials.append(mat)

    pin_lookup = {}
    for px, py, pz, w in spec["pinned_corners"]:
        pb = mc_to_blender(px, py, pz, origin_mc, S, center)
        key = (round(pb.x * 100), round(pb.y * 100), round(pb.z * 100))
        pin_lookup[key] = float(w)

    arm_data = bpy.data.armatures.new(f"{name}_Armature")
    arm_obj = bpy.data.objects.new(f"{name}_Rig", arm_data)
    scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")

    root_eb = arm_data.edit_bones.new("Root")
    root_eb.head = Vector((0.0, 0.0, 0.0))
    root_eb.tail = Vector((0.0, 0.0, 1.0))
    root_eb.use_deform = True

    bone_positions = []
    for i, (bx, by, bz) in enumerate(spec["bones_world"], start=1):
        bp = rbx_to_blender(bx, by, bz, center)
        bname = f"LeafBone_{i}"
        eb = arm_data.edit_bones.new(bname)
        eb.head = bp
        eb.tail = bp + Vector((0.0, 0.0, 0.8))
        eb.parent = root_eb
        eb.use_deform = True
        bone_positions.append((bname, bp))

    bpy.ops.object.mode_set(mode="OBJECT")

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True

    root_vg = mesh_obj.vertex_groups.new(name="Root")
    vgroups = {bname: mesh_obj.vertex_groups.new(name=bname) for bname, _ in bone_positions}

    sigma = S * (1.25 if spec["step"] == 2 else 1.75)
    sigma2 = sigma * sigma

    pinned_vert_count = 0
    locked_snow_top_count = 0
    for vert in mesh_data.vertices:
        p = vert.co
        key = (round(p.x * 100), round(p.y * 100), round(p.z * 100))
        p_eval = snow_top_parent_bl.get(key, p)
        if p_eval is not p:
            locked_snow_top_count += 1
        eval_key = (round(p_eval.x * 100), round(p_eval.y * 100), round(p_eval.z * 100))
        root_w = pin_lookup.get(key, pin_lookup.get(eval_key, 0.0))
        if root_w >= 0.999:
            root_vg.add([vert.index], 1.0, "REPLACE")
            pinned_vert_count += 1
            continue

        leaf_budget = 1.0 - root_w
        if root_w > 0.0:
            root_vg.add([vert.index], root_w, "REPLACE")

        scored = []
        for bname, bp in bone_positions:
            d2 = (p_eval - bp).length_squared
            w = 1.0 / (d2 + sigma2)
            scored.append((w, bname))
        scored.sort(reverse=True)
        top_k = scored[: (3 if root_w > 0.0 else 4)]
        total_w = sum(w for w, _ in top_k)
        for w, bname in top_k:
            vgroups[bname].add([vert.index], leaf_budget * (w / total_w), "REPLACE")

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

    coords = [v.co.copy() for v in mesh_data.vertices]
    min_x = min(c.x for c in coords); max_x = max(c.x for c in coords)
    min_y = min(c.y for c in coords); max_y = max(c.y for c in coords)
    min_z = min(c.z for c in coords); max_z = max(c.z for c in coords)
    rbx_bounds_center_offset = [
        round(0.5 * (min_x + max_x), 4),
        round(0.5 * (min_z + max_z), 4),
        round(-0.5 * (min_y + max_y), 4),
    ]
    rbx_size = [round(max_x - min_x, 4), round(max_z - min_z, 4), round(max_y - min_y, 4)]

    print(
        f"[BLENDER] {name}: verts={verts_before}->{verts_after} (staticPinned={pinned_vert_count}, snowTopLocked={locked_snow_top_count}), "
        f"tris={len(mesh_data.polygons)*2}, bones={len(bone_positions)}+Root, size={rbx_size}, offset={rbx_bounds_center_offset}"
    )
    return {
        "name": name,
        "band": spec["band"],
        "fbx": fbx_path,
        "world_center": center,
        "world_size": spec["world_size"],
        "mesh_size": rbx_size,
        "mesh_offset": rbx_bounds_center_offset,
        "verts_after_weld": verts_after,
        "pinned_verts": pinned_vert_count,
        "bones": len(bone_positions),
    }


def main():
    with open(SPEC_JSON, "r", encoding="utf-8") as f:
        specs = json.load(f)
    results = [build_chunk_fbx(sp) for sp in specs]
    with open(MANIFEST_OUT, "w", encoding="utf-8") as f:
        json.dump(results, f, indent=2)
    print(f"[DONE] Exported {len(results)} welded leaf+snow FBX chunks -> {MANIFEST_OUT}")


if __name__ == "__main__":
    main()

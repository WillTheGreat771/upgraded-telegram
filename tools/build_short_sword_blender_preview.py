"""
Build the redesigned zero-gap 3D Diamond Short Sword in Blender 5.2 and render
its exact 1st-person camera view to compare side-by-side against Short Sword Working.png.

IMPORTANT: Does NOT export/overwrite PvP_diamond_sword.fbx or upload anything to Roblox!
Saves Blender source file to: C:\\Users\\fashi\\Documents\\FFA Game Textures\\build\\assets\\meshes\\PvP_diamond_sword_v2.blend
Renders 1st-person camera view to: <artifact_dir>\\blender_short_sword_fp.png
"""
from __future__ import annotations

import math
import os
import sys
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix

ARTIFACT_DIR = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325"
ICON16_PATH = os.path.join(ARTIFACT_DIR, "diamond_sword_inventory_icon_16x16.png")
DILATED_TEX = os.path.join(ARTIFACT_DIR, "scratch", "diamond_sword_3d_dilated.png")
OUT_BLEND = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\meshes\PvP_diamond_sword_v2.blend"
OUT_RENDER = os.path.join(ARTIFACT_DIR, "blender_diamond_sword_v4_fp.png")

os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_alpha_grid(png_path: str) -> tuple[int, int, list[list[bool]]]:
    img = bpy.data.images.load(png_path, check_existing=False)
    w, h = img.size[0], img.size[1]
    pixels = list(img.pixels[:])  # flat RGBA floats, row 0 = BOTTOM
    bpy.data.images.remove(img)
    grid: list[list[bool]] = []
    for ty in range(h):  # ty = 0 is TOP
        by = h - 1 - ty
        row = [pixels[(by * w + tx) * 4 + 3] >= 0.5 for tx in range(w)]
        grid.append(row)
    return w, h, grid


def build_zero_gap_diamond_sword(mask_png: str, tex_png: str) -> bpy.types.Object:
    """
    Build a 100% watertight, welded, zero-gap 3D voxel short sword from the 16x16 mask.
    - Exact cubic voxel thickness = 1 pixel width (matches MC item extrusion).
    - Emits ONLY exterior faces (front +Y, back -Y, and boundary sides where neighbor is empty).
    - Welds ALL shared vertices via remove_doubles so zero cracks can exist at any angle.
    - Uses dilated opaque texture + Closest filtering + per-cell inset UVs.
    """
    w, h, solid = load_alpha_grid(mask_png)
    # 1 voxel = 1/16 unit -> full 16x16 canvas = 1.0 unit
    px_size = 1.0 / 16.0
    half_t = 0.5 * px_size  # exact 1-pixel depth (authentic MC 3D item)

    # Center near handle/grip slightly above bottom-left so rotation feels natural
    piv_x = 0.5 * w
    piv_by = 0.5 * h

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    eps = 0.0025  # keep UVs comfortably inside pixel cell (Closest filter + zero edge bleed)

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
        by = h - 1 - ty  # 0=bottom, 15=top
        for tx in range(w):
            if not solid[ty][tx]:
                continue
            x0 = (tx - piv_x) * px_size
            x1 = (tx + 1 - piv_x) * px_size
            z0 = (by - piv_by) * px_size
            z1 = (by + 1 - piv_by) * px_size
            y0, y1 = -half_t, half_t

            u0 = (tx / w) + eps
            u1 = ((tx + 1) / w) - eps
            v0 = (by / h) + eps
            v1 = ((by + 1) / h) - eps

            # Front (+Y) and Back (-Y)
            add_quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(u1, v0), (u0, v0), (u0, v1), (u1, v1)])
            add_quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

            # Side faces ONLY on exposed silhouette edges (mapped cleanly across the same pixel cell)
            # Left (-X)
            if not is_solid(tx - 1, ty):
                add_quad([(x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
            # Right (+X)
            if not is_solid(tx + 1, ty):
                add_quad([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
            # Bottom (-Z, ty + 1)
            if not is_solid(tx, ty + 1):
                add_quad([(x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
            # Top (+Z, ty - 1)
            if not is_solid(tx, ty - 1):
                add_quad([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])

    # Weld ALL coincident vertices -> mathematically ZERO gaps/cracks!
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    # Check non-manifold / open boundary edges (should be 0 for a closed watertight mesh!)
    open_edges = sum(1 for e in bm.edges if len(e.link_faces) != 2)
    print(f"[MESH] DiamondShortSword: verts={len(bm.verts)}, faces={len(bm.faces)}, non_manifold_edges={open_edges}")
    assert open_edges == 0, f"Expected watertight mesh (0 open/non-manifold edges), got {open_edges}"

    mesh = bpy.data.meshes.new("DiamondShortSword_Mesh")
    bm.to_mesh(mesh)
    bm.free()

    # Double-check all mesh polygons are flat shaded
    for poly in mesh.polygons:
        poly.use_smooth = False

    obj = bpy.data.objects.new("DiamondShortSword", mesh)
    obj.visible_shadow = False  # never cast shadows onto background
    bpy.context.collection.objects.link(obj)

    mat = bpy.data.materials.new(name="Mat_DiamondShortSword")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 1.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    if "Emission Strength" in bsdf.inputs:
        bsdf.inputs["Emission Strength"].default_value = 0.0
    tex_node = nt.nodes.new("ShaderNodeTexImage")
    tex_node.image = bpy.data.images.load(tex_png)
    tex_node.image.pack()
    tex_node.interpolation = "Closest"
    tex_node.extension = "EXTEND"

    nt.links.new(tex_node.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])
    obj.data.materials.append(mat)
    return obj


def build_backdrop() -> None:
    """Create a bright Minecraft-style blue sky & green grass horizon so any gap would immediately show."""
    scene = bpy.context.scene
    world = bpy.data.worlds.new("MC_Day_World")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputWorld")
    # Separate camera-visible daylight sky (0.65) from diffuse ambient illumination (0.11)
    # so the right/extruded 3D side faces shade to deep moody #051614-#082422 with zero mint blowout.
    bg_cam = nt.nodes.new("ShaderNodeBackground")
    bg_cam.inputs["Strength"].default_value = 0.65
    bg_amb = nt.nodes.new("ShaderNodeBackground")
    bg_amb.inputs["Color"].default_value = (1.0, 1.0, 1.0, 1.0)
    bg_amb.inputs["Strength"].default_value = 0.11
    light_path = nt.nodes.new("ShaderNodeLightPath")
    mix_sh = nt.nodes.new("ShaderNodeMixShader")

    tex_coord = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.36, 0.56, 0.88, 1.0)
    ramp.color_ramp.elements[1].position = 0.35
    ramp.color_ramp.elements[1].color = (0.48, 0.72, 1.0, 1.0)

    nt.links.new(tex_coord.outputs["Generated"], sep.inputs["Vector"])
    nt.links.new(sep.outputs["Z"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg_cam.inputs["Color"])
    nt.links.new(light_path.outputs["Is Camera Ray"], mix_sh.inputs["Fac"])
    nt.links.new(bg_amb.outputs["Background"], mix_sh.inputs[1])
    nt.links.new(bg_cam.outputs["Background"], mix_sh.inputs[2])
    nt.links.new(mix_sh.outputs["Shader"], out_n.inputs["Surface"])

    # Flat bright Minecraft grass ground plane far below (camera-only emission so zero green bounce hits the sword)
    bpy.ops.mesh.primitive_plane_add(size=600.0, location=(0.0, 140.0, -6.5))
    ground = bpy.context.active_object
    ground.name = "BackdropGrass"
    gm = bpy.data.materials.new("Mat_Grass")
    gm.use_nodes = True
    gnt = gm.node_tree
    gnt.nodes.clear()
    g_out = gnt.nodes.new("ShaderNodeOutputMaterial")
    g_emit_cam = gnt.nodes.new("ShaderNodeEmission")
    g_emit_cam.inputs["Color"].default_value = (0.24, 0.37, 0.13, 1.0)
    g_emit_cam.inputs["Strength"].default_value = 1.0
    g_emit_bounce = gnt.nodes.new("ShaderNodeEmission")
    g_emit_bounce.inputs["Color"].default_value = (0.0, 0.0, 0.0, 1.0)
    g_emit_bounce.inputs["Strength"].default_value = 0.0
    g_lp = gnt.nodes.new("ShaderNodeLightPath")
    g_mix = gnt.nodes.new("ShaderNodeMixShader")
    gnt.links.new(g_lp.outputs["Is Camera Ray"], g_mix.inputs["Fac"])
    gnt.links.new(g_emit_bounce.outputs["Emission"], g_mix.inputs[1])
    gnt.links.new(g_emit_cam.outputs["Emission"], g_mix.inputs[2])
    gnt.links.new(g_mix.outputs["Shader"], g_out.inputs["Surface"])
    ground.data.materials.append(gm)


def setup_lighting() -> None:
    # Single clean directional SunKey (no SideFill washing out dark extruded side faces).
    # Front face (-X): dot(N,L)=0.92 -> rich deep teal-cyan matching Minecraft's item shading.
    # Top bevel (+Z_local): dot(N,L)~0.39 -> subtly darker bevel.
    # Right extruded step (+X_local): dot(N,L)<=0 -> pure 0.11 ambient -> deep #051514-#082422.
    sun_data = bpy.data.lights.new("SunKey", type="SUN")
    sun_data.energy = 0.72
    sun_data.angle = math.radians(1.0)
    sun_data.color = (1.0, 1.0, 1.0)
    sun_obj = bpy.data.objects.new("SunKey", sun_data)
    sun_dir = Vector((0.92, -0.18, -0.35)).normalized()
    sun_obj.rotation_euler = sun_dir.to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(sun_obj)


def setup_camera_and_render(
    sword: bpy.types.Object,
    loc: tuple[float, float, float],
    scale: float,
    rot_mat: Matrix,
) -> None:
    scene = bpy.context.scene
    cam_data = bpy.data.cameras.new("FPCamera")
    cam_data.lens_unit = "FOV"
    cam_data.sensor_fit = "VERTICAL"
    cam_data.angle = math.radians(70.0)
    cam_data.clip_start = 0.01
    cam_data.clip_end = 500.0
    cam_obj = bpy.data.objects.new("FPCamera", cam_data)
    cam_obj.location = (0.0, 0.0, 0.0)
    cam_obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)  # look straight along +Y, +X right, +Z up
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    sword.location = Vector(loc)
    sword.rotation_euler = rot_mat.to_euler("XYZ")
    sword.scale = Vector((scale, scale, scale))

    # Render setup: Cycles CPU, crisp pixel edges (no denoising blur), Standard color transform
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 1
    scene.render.resolution_x = 1902
    scene.render.resolution_y = 1079
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filter_size = 1.0
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0

    # Save blend file BEFORE rendering so the exact 1st-person camera scene is reusable
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print(f"[BLEND] Saved -> {OUT_BLEND}")

    scene.render.filepath = OUT_RENDER
    bpy.ops.render.render(write_still=True)
    print(f"[RENDER] Saved -> {OUT_RENDER}")


def main() -> None:
    # Optional CLI overrides: locX locY locZ pitchX rollY yawZ scale
    args = []
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1:]

    if len(args) == 7:
        loc = (float(args[0]), float(args[1]), float(args[2]))
        pitch_x, roll_y, yaw_z = (math.radians(float(a)) for a in args[3:6])
        rot_mat = (
            Matrix.Rotation(yaw_z, 4, "Z")
            @ Matrix.Rotation(pitch_x, 4, "X")
            @ Matrix.Rotation(roll_y, 4, "Y")
        )
        scale = float(args[6])
    else:
        # Exact vanilla Minecraft ItemInHandRenderer + models/item/handheld.json
        # firstperson_righthand transform converted to Blender coords (+X right, +Y forward, +Z up):
        #   translation = (0.56 + 1.13/16, 0.72 - 1.13/16, -0.52 + 3.2/16)
        #   rotation    = Rz(-90 deg) @ Ry(-25 deg)
        #   scale       = 0.68
        loc = (0.56 + 1.13 / 16.0, 0.72 - 1.13 / 16.0, -0.52 + 3.2 / 16.0)
        rot_mat = Matrix.Rotation(math.radians(-90.0), 4, "Z") @ Matrix.Rotation(math.radians(-25.0), 4, "Y")
        scale = 0.68

    clear_scene()
    sword = build_zero_gap_diamond_sword(ICON16_PATH, DILATED_TEX)
    build_backdrop()
    setup_lighting()
    setup_camera_and_render(sword, loc, scale, rot_mat)


if __name__ == "__main__":
    main()

"""
Build and render the redesigned first-person Diamond Short Sword swing animation
in Blender 5.2, matching the exact duration (0.700s / 21 frames @ 30fps per swing)
and trajectory of C:\\Users\\fashi\\Documents\\FFA Game Textures\\Sword Swing.mp4
frames 225..290 (66 frames, 2.200s, covering both back-to-back swings at f=229 and f=264).

IMPORTANT: Preview only — does NOT export .fbx or modify Roblox Studio!

Outputs:
  - C:\\Users\\fashi\\Documents\\FFA Game Textures\\build\\assets\\meshes\\PvP_diamond_sword_swing.blend
  - <artifact_dir>\\scratch\\swing_frames\\frame_0001.png .. frame_0066.png
"""
from __future__ import annotations

import math
import os
import bpy
import bmesh
from mathutils import Matrix, Vector

ARTIFACT_DIR = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325"
ICON16_PATH = os.path.join(ARTIFACT_DIR, "diamond_sword_inventory_icon_16x16.png")
DILATED_TEX = os.path.join(ARTIFACT_DIR, "scratch", "diamond_sword_3d_dilated.png")
OUT_BLEND = r"C:\Users\fashi\Documents\FFA Game Textures\build\assets\meshes\PvP_diamond_sword_swing.blend"
OUT_FRAMES_DIR = os.path.join(ARTIFACT_DIR, "scratch", "swing_frames")

os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
os.makedirs(OUT_FRAMES_DIR, exist_ok=True)

# Sync window to Sword Swing.mp4 (1918x1078 @ 30.000 fps)
REF_START_FRAME = 225
NUM_FRAMES = 66  # frames 225..290 inclusive = 2.200s
FPS = 30
SWING_A_REF = 229  # Swing 1 starts @ ref f=229 (blender frame 5)
SWING_B_REF = 264  # Swing 2 starts @ ref f=264 (blender frame 40)

# Exact crop box around the full sword swing arc (pixels in 1918x1078 frame)
CROP_X0, CROP_Y0, CROP_X1, CROP_Y1 = 820, 460, 1918, 1078
FULL_W, FULL_H = 1918, 1078

# OpenGL (+X right, +Y up, -Z forward) <-> Blender (+X right, +Y forward, +Z up)
P_GL_TO_BL = Matrix((
    (1.0, 0.0,  0.0, 0.0),
    (0.0, 0.0, -1.0, 0.0),
    (0.0, 1.0,  0.0, 0.0),
    (0.0, 0.0,  0.0, 1.0),
))
P_BL_TO_GL = P_GL_TO_BL.inverted()


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load_alpha_grid(png_path: str) -> tuple[int, int, list[list[bool]]]:
    img = bpy.data.images.load(png_path, check_existing=False)
    w, h = img.size[0], img.size[1]
    pixels = list(img.pixels[:])
    bpy.data.images.remove(img)
    grid: list[list[bool]] = []
    for ty in range(h):
        by = h - 1 - ty
        grid.append([pixels[(by * w + tx) * 4 + 3] >= 0.5 for tx in range(w)])
    return w, h, grid


def build_zero_gap_diamond_sword(mask_png: str, tex_png: str) -> bpy.types.Object:
    """
    Build the exact approved watertight matte 3D Diamond Short Sword
    in OpenGL local XY plane (Wait: built in Blender XZ plane so P_BL_TO_GL places it in GL XY plane!).
    Exact 1px cubic depth, 0 non-manifold edges, zero gaps.
    """
    w, h, solid = load_alpha_grid(mask_png)
    px_size = 1.0 / 16.0
    half_t = 0.5 * px_size
    piv_x = 0.5 * w
    piv_by = 0.5 * h

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    eps = 0.0025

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
            x0 = (tx - piv_x) * px_size
            x1 = (tx + 1 - piv_x) * px_size
            z0 = (by - piv_by) * px_size
            z1 = (by + 1 - piv_by) * px_size
            y0, y1 = -half_t, half_t

            u0 = (tx / w) + eps
            u1 = ((tx + 1) / w) - eps
            v0 = (by / h) + eps
            v1 = ((by + 1) / h) - eps

            add_quad([(x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)], [(u1, v0), (u0, v0), (u0, v1), (u1, v1)])
            add_quad([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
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
    print(f"[MESH] DiamondShortSword: verts={len(bm.verts)}, faces={len(bm.faces)}, non_manifold_edges={open_edges}")
    assert open_edges == 0, f"Expected watertight mesh (0 non-manifold edges), got {open_edges}"

    mesh = bpy.data.meshes.new("DiamondShortSword_Mesh")
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = False

    obj = bpy.data.objects.new("DiamondShortSword", mesh)
    obj.visible_shadow = False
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
    scene = bpy.context.scene
    world = bpy.data.worlds.new("MC_Day_World")
    scene.world = world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputWorld")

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

    # Camera-only matte daylight green grass plane (zero green bounce onto sword)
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
    sun_data = bpy.data.lights.new("SunKey", type="SUN")
    sun_data.energy = 0.72
    sun_data.angle = math.radians(1.0)
    sun_data.color = (1.0, 1.0, 1.0)
    sun_obj = bpy.data.objects.new("SunKey", sun_data)
    sun_dir = Vector((0.92, -0.18, -0.35)).normalized()
    sun_obj.rotation_euler = sun_dir.to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(sun_obj)


# Precompute exact Minecraft Java 20Hz mainHandHeight trajectory for Diamond Sword (delay = 12.5 ticks)
# Tuned to match Sword Swing.mp4 measured drop/rise: f=229 rest -> f=230 eq=0.074 -> f=231 eq=0.338 -> ... -> f=249 eq=0.014 -> f=250 rest
EQ_KEYFRAMES_SEC = [
    (0.000, 0.000),
    (0.033, 0.074),
    (0.067, 0.338),
    (0.100, 0.620),
    (0.133, 0.850),
    (0.167, 0.980),
    (0.267, 0.950),
    (0.367, 0.860),
    (0.467, 0.640),
    (0.500, 0.536),
    (0.533, 0.455),
    (0.567, 0.347),
    (0.600, 0.223),
    (0.633, 0.098),
    (0.667, 0.014),
    (0.700, 0.000),
]


def eval_equip_progress(dt: float) -> float:
    if dt <= 0.0 or dt >= 0.700:
        return 0.0
    for i in range(len(EQ_KEYFRAMES_SEC) - 1):
        t0, v0 = EQ_KEYFRAMES_SEC[i]
        t1, v1 = EQ_KEYFRAMES_SEC[i + 1]
        if t0 <= dt <= t1:
            a = (dt - t0) / max(1e-6, (t1 - t0))
            return v0 + (v1 - v0) * a
    return 0.0


def eval_swing_state(ref_frame: int) -> tuple[float, float]:
    """Return (equipProgress, swingProgress) synced exactly to Sword Swing.mp4 ref_frame."""
    # Swing 1 starts at ref f=229, Swing 2 starts at ref f=264 (each full cycle = 0.700s / 21 frames)
    sw_delay = 0.072  # LivingEntity swingTime tick latency after click (~1.4 ticks)
    sw_dur = 0.300    # 6 ticks @ 20Hz
    for start_f in (SWING_A_REF, SWING_B_REF):
        dt = (ref_frame - start_f) / float(FPS)
        if 0.0 <= dt <= 0.700:
            eq = eval_equip_progress(dt)
            sp = (dt - sw_delay) / sw_dur if (sw_delay < dt < sw_delay + sw_dur) else 0.0
            return eq, sp
    return 0.0, 0.0


def mc_hand_matrix_blender(eq: float, sp: float) -> Matrix:
    """Exact vanilla Minecraft Java ItemInHandRenderer + handheld.json transform in Blender coords."""
    k = -0.4 * math.sin(math.sqrt(sp) * math.pi)
    l = 0.2 * math.sin(math.sqrt(sp) * math.pi * 2.0)
    m = -0.2 * math.sin(sp * math.pi)
    f_r = math.sin(sp * sp * math.pi)
    g_r = math.sin(math.sqrt(sp) * math.pi)

    M_gl = (
        Matrix.Translation((k, l, m))
        @ Matrix.Translation((0.56, -0.52 - 0.6 * eq, -0.72))
        @ Matrix.Rotation(math.radians(45.0 - 20.0 * f_r), 4, "Y")
        @ Matrix.Rotation(math.radians(-20.0 * g_r), 4, "Z")
        @ Matrix.Rotation(math.radians(-80.0 * g_r), 4, "X")
        @ Matrix.Rotation(math.radians(-45.0), 4, "Y")
        @ Matrix.Translation((1.13 / 16.0, 3.2 / 16.0, 1.13 / 16.0))
        @ Matrix.Rotation(math.radians(-90.0), 4, "Y")
        @ Matrix.Rotation(math.radians(25.0), 4, "Z")
        @ Matrix.Diagonal((0.68, 0.68, 0.68, 1.0))
    )
    return P_GL_TO_BL @ M_gl @ P_BL_TO_GL


def setup_animation_and_render(sword: bpy.types.Object) -> None:
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start = 1
    scene.frame_end = NUM_FRAMES

    cam_data = bpy.data.cameras.new("FPCamera")
    cam_data.lens_unit = "FOV"
    cam_data.sensor_fit = "VERTICAL"
    cam_data.angle = math.radians(70.0)
    cam_data.clip_start = 0.01
    cam_data.clip_end = 500.0
    cam_obj = bpy.data.objects.new("FPCamera", cam_data)
    cam_obj.location = (0.0, 0.0, 0.0)
    cam_obj.rotation_euler = (math.radians(90.0), 0.0, 0.0)
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # Verify rest pose (eq=0, sp=0) reproduces exact approved handheld.json position
    rest_mat = mc_hand_matrix_blender(0.0, 0.0)
    print(f"[POSE] Rest translation: {tuple(round(v, 5) for v in rest_mat.to_translation())}")

    # Keyframe every frame 1..66 (exact 1:1 synced to Sword Swing.mp4 frames 225..290)
    sword.rotation_mode = "XYZ"
    for f_idx in range(1, NUM_FRAMES + 1):
        ref_f = REF_START_FRAME + (f_idx - 1)
        eq, sp = eval_swing_state(ref_f)
        M_bl = mc_hand_matrix_blender(eq, sp)
        loc, quat, scale = M_bl.decompose()
        sword.location = loc
        sword.rotation_mode = "QUATERNION"
        sword.rotation_quaternion = quat
        sword.scale = scale
        sword.keyframe_insert(data_path="location", frame=f_idx)
        sword.keyframe_insert(data_path="rotation_quaternion", frame=f_idx)
        sword.keyframe_insert(data_path="scale", frame=f_idx)

    # Render setup: fast cropped border Cycles CPU matching the sword swing region (820..1918, 460..1078)
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 12
    scene.cycles.use_denoising = False
    scene.cycles.max_bounces = 2
    scene.cycles.diffuse_bounces = 1
    scene.cycles.glossy_bounces = 0
    scene.render.resolution_x = FULL_W
    scene.render.resolution_y = FULL_H
    scene.render.resolution_percentage = 60  # -> cropped frame ~659x371 (resized to even 660x370 in ffmpeg)
    scene.render.use_border = True
    scene.render.use_crop_to_border = True
    scene.render.border_min_x = CROP_X0 / FULL_W
    scene.render.border_max_x = CROP_X1 / FULL_W
    # Blender border Y=0 is bottom of image, Y=1 is top
    scene.render.border_min_y = (FULL_H - CROP_Y1) / FULL_H
    scene.render.border_max_y = (FULL_H - CROP_Y0) / FULL_H
    scene.render.image_settings.file_format = "PNG"
    scene.render.filter_size = 1.0
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.view_settings.exposure = 0.0

    # Save animated .blend file before rendering
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print(f"[BLEND] Saved -> {OUT_BLEND}")

    scene.render.filepath = os.path.join(OUT_FRAMES_DIR, "frame_")
    bpy.ops.render.render(animation=True)
    print(f"[RENDER] Rendered {NUM_FRAMES} cropped frames -> {OUT_FRAMES_DIR}")


def main() -> None:
    clear_scene()
    sword = build_zero_gap_diamond_sword(ICON16_PATH, DILATED_TEX)
    build_backdrop()
    setup_lighting()
    setup_animation_and_render(sword)


if __name__ == "__main__":
    main()

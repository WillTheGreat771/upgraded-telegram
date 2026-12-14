"""Converts Christmas Parkour - v1.0 NBT + 1.21.11.jar official assets into chunked GLBs,
atlases, PBR maps, greedy-merged collisions, ladder TrussParts, lantern lights, and checkpoints.

Zero custom-generated diffuse block textures are used: every tile is sampled directly
from the local Minecraft 1.21.11 client jar (blocks, colormaps, and entity PNGs).
"""

from __future__ import annotations

import glob
import gzip
import io
import json
import math
import os
import struct
import time
import zipfile
import zlib
from collections import defaultdict
from typing import Any

import numpy as np
from PIL import Image

WORLD_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\Christmas Parkour - v1.0\Christmas Parkour - v1.0"
JAR_PATH = r"C:\Users\fashi\AppData\Roaming\.minecraft\versions\1.21.11\1.21.11.jar"
OUT_DIR = r"C:\Users\fashi\Documents\FFA Game Textures\parkour_export"

ORIGIN_MC = (4.0, -14.0, 77.0)  # Horizontal center of [-29..37] x [43..111], bottom Y=-14
BLOCK_STUDS = 3.5

BANDS = [
    ("Band0", -14, 34),
    ("Band1", 35, 84),
    ("Band2", 85, 134),
    ("Band3", 135, 179),
]
MAX_TRIS_PER_MESH = 16500

AIR_NAMES = {"minecraft:air", "minecraft:cave_air", "minecraft:void_air"}

LEAF_NAMES = {
    "minecraft:oak_leaves",
    "minecraft:spruce_leaves",
    "minecraft:birch_leaves",
}

CUTOUT_KEYWORDS = (
    "leaves",
    "ladder",
    "lantern",
    "iron_bars",
    "campfire",
    "redstone_wire",
    "mangrove_door",
    "trapdoor",
    "sea_pickle",
    "potted_",
    "black_candle",
    "spruce_wall_sign",
)

NON_OPAQUE_NEIGHBOR_NAMES = {
    "minecraft:ice",
    "minecraft:oak_leaves",
    "minecraft:spruce_leaves",
    "minecraft:birch_leaves",
    "minecraft:snow",
    "minecraft:ladder",
    "minecraft:lantern",
    "minecraft:iron_bars",
    "minecraft:campfire",
    "minecraft:redstone_wire",
    "minecraft:mangrove_door",
    "minecraft:spruce_trapdoor",
    "minecraft:sea_pickle",
    "minecraft:black_candle",
    "minecraft:potted_allium",
    "minecraft:potted_red_tulip",
    "minecraft:potted_lily_of_the_valley",
    "minecraft:spruce_wall_sign",
    "minecraft:light",
    "minecraft:cake",
    "minecraft:decorated_pot",
    "minecraft:light_weighted_pressure_plate",
    "minecraft:spruce_fence",
    "minecraft:spruce_fence_gate",
    "minecraft:red_nether_brick_wall",
    "minecraft:end_stone_brick_wall",
    "minecraft:mud_brick_wall",
}

NO_COLLISION_BLOCKS = {
    "minecraft:light",
    "minecraft:redstone_wire",
    "minecraft:sea_pickle",
    "minecraft:black_candle",
    "minecraft:spruce_wall_sign",
    "minecraft:light_weighted_pressure_plate",
}

DIRS_6 = {
    "down": (0, -1, 0),
    "up": (0, 1, 0),
    "north": (0, 0, -1),
    "south": (0, 0, 1),
    "west": (-1, 0, 0),
    "east": (1, 0, 0),
}
VEC_TO_DIR = {v: k for k, v in DIRS_6.items()}


def read_nbt(data: bytes, off: int = 0) -> Any:
    def r_u8(o: int) -> tuple[int, int]:
        return data[o], o + 1

    def r_i16(o: int) -> tuple[int, int]:
        return struct.unpack(">h", data[o : o + 2])[0], o + 2

    def r_i32(o: int) -> tuple[int, int]:
        return struct.unpack(">i", data[o : o + 4])[0], o + 4

    def r_i64(o: int) -> tuple[int, int]:
        return struct.unpack(">q", data[o : o + 8])[0], o + 8

    def r_f32(o: int) -> tuple[float, int]:
        return struct.unpack(">f", data[o : o + 4])[0], o + 4

    def r_f64(o: int) -> tuple[float, int]:
        return struct.unpack(">d", data[o : o + 8])[0], o + 8

    def r_str(o: int) -> tuple[str, int]:
        l = struct.unpack(">H", data[o : o + 2])[0]
        o += 2
        return data[o : o + l].decode("utf-8", "replace"), o + l

    def r_payload(tid: int, o: int) -> tuple[Any, int]:
        if tid == 1:
            return struct.unpack(">b", data[o : o + 1])[0], o + 1
        if tid == 2:
            return r_i16(o)
        if tid == 3:
            return r_i32(o)
        if tid == 4:
            return r_i64(o)
        if tid == 5:
            return r_f32(o)
        if tid == 6:
            return r_f64(o)
        if tid == 7:
            l, o = r_i32(o)
            return data[o : o + l], o + l
        if tid == 8:
            return r_str(o)
        if tid == 9:
            et, o = r_u8(o)
            l, o = r_i32(o)
            res = []
            for _ in range(l):
                v, o = r_payload(et, o)
                res.append(v)
            return res, o
        if tid == 10:
            d = {}
            while True:
                t, o = r_u8(o)
                if t == 0:
                    break
                k, o = r_str(o)
                v, o = r_payload(t, o)
                d[k] = v
            return d, o
        if tid == 11:
            l, o = r_i32(o)
            return list(struct.unpack(f">{l}i", data[o : o + 4 * l])), o + 4 * l
        if tid == 12:
            l, o = r_i32(o)
            return list(struct.unpack(f">{l}q", data[o : o + 8 * l])), o + 8 * l
        raise ValueError(tid)

    t, off = r_u8(off)
    if t == 0:
        return None
    _, off = r_str(off)
    val, _ = r_payload(t, off)
    return val


def parse_world() -> tuple[dict[tuple[int, int, int], int], list[tuple[str, dict[str, str]]], dict[str, Any]]:
    """Loads all non-air blocks, command checkpoints, plates, lanterns, lights, campfires."""
    grid: dict[tuple[int, int, int], int] = {}
    palette_map: dict[tuple[str, tuple[tuple[str, str], ...]], int] = {}
    palette_list: list[tuple[str, dict[str, str]]] = []

    def get_state_id(name: str, props: dict[str, Any]) -> int:
        clean_props = tuple(sorted((str(k), str(v)) for k, v in props.items()))
        key = (name, clean_props)
        sid = palette_map.get(key)
        if sid is None:
            sid = len(palette_list)
            palette_map[key] = sid
            palette_list.append((name, dict(clean_props)))
        return sid

    plates: list[tuple[int, int, int]] = []
    lanterns: list[dict[str, Any]] = []
    light_blocks: list[dict[str, Any]] = []
    campfires: list[dict[str, Any]] = []
    ladders: list[tuple[int, int, int, str]] = []
    slimes: list[tuple[int, int, int]] = []
    cmds: list[tuple[int, int, int, str]] = []

    for mca in sorted(glob.glob(os.path.join(WORLD_DIR, "region", "*.mca"))):
        with open(mca, "rb") as f:
            raw = f.read()
        if len(raw) < 8192:
            continue
        for i in range(1024):
            loc = struct.unpack(">I", raw[i * 4 : i * 4 + 4])[0]
            off_sec = (loc >> 8) * 4096
            cnt = loc & 0xFF
            if off_sec == 0 or cnt == 0:
                continue
            clen = struct.unpack(">I", raw[off_sec : off_sec + 4])[0]
            ctype = raw[off_sec + 4]
            cdata = raw[off_sec + 5 : off_sec + 4 + clen]
            dec = zlib.decompress(cdata) if ctype == 2 else (gzip.decompress(cdata) if ctype == 1 else None)
            if not dec:
                continue
            chunk = read_nbt(dec)
            cx, cz = chunk.get("xPos", 0), chunk.get("zPos", 0)

            for be in chunk.get("block_entities", []):
                if "command" in be.get("id", ""):
                    cmds.append((be.get("x", 0), be.get("y", 0), be.get("z", 0), str(be.get("Command", ""))))

            for sec in chunk.get("sections", []):
                bs = sec.get("block_states")
                if not bs:
                    continue
                pal = bs.get("palette", [])
                if not pal:
                    continue
                sy = sec["Y"]
                pal_ids = [
                    -1 if p["Name"] in AIR_NAMES else get_state_id(p["Name"], p.get("Properties", {}))
                    for p in pal
                ]
                if len(pal) == 1:
                    sid = pal_ids[0]
                    if sid >= 0:
                        for idx in range(4096):
                            wx = cx * 16 + (idx & 15)
                            wz = cz * 16 + ((idx >> 4) & 15)
                            wy = sy * 16 + (idx >> 8)
                            grid[(wx, wy, wz)] = sid
                else:
                    arr = bs.get("data", [])
                    bits = max(4, (len(pal) - 1).bit_length())
                    per_long = 64 // bits
                    mask = (1 << bits) - 1
                    for idx in range(4096):
                        li = idx // per_long
                        bi = (idx % per_long) * bits
                        if li >= len(arr):
                            break
                        val = ((arr[li] & 0xFFFFFFFFFFFFFFFF) >> bi) & mask
                        if val < len(pal_ids):
                            sid = pal_ids[val]
                            if sid >= 0:
                                wx = cx * 16 + (idx & 15)
                                wz = cz * 16 + ((idx >> 4) & 15)
                                wy = sy * 16 + (idx >> 8)
                                grid[(wx, wy, wz)] = sid
                                bname, bprops = palette_list[sid]
                                if bname == "minecraft:light_weighted_pressure_plate":
                                    plates.append((wx, wy, wz))
                                elif bname == "minecraft:lantern":
                                    lanterns.append({"x": wx, "y": wy, "z": wz, "hanging": bprops.get("hanging") == "true"})
                                elif bname == "minecraft:light":
                                    light_blocks.append({"x": wx, "y": wy, "z": wz, "level": int(bprops.get("level", "15"))})
                                elif bname == "minecraft:campfire" and bprops.get("lit", "true") == "true":
                                    campfires.append({"x": wx, "y": wy, "z": wz})
                                elif bname == "minecraft:ladder":
                                    ladders.append((wx, wy, wz, bprops.get("facing", "north")))
                                elif bname == "minecraft:slime_block":
                                    slimes.append((wx, wy, wz))

    # Build checkpoints in exact ascending order: Start (25,-1,74) -> CP 1..13 -> Finish (3,131,78..79)
    plates_sorted = sorted(plates, key=lambda p: (p[1], p[0], p[2]))
    start_plate = next((p for p in plates_sorted if p[1] == -1), plates_sorted[0])
    finish_plates = [p for p in plates_sorted if p[1] >= 130]
    mid_plates = [p for p in plates_sorted if -1 < p[1] < 130]
    checkpoints = [{"stage": 0, "x": start_plate[0], "y": start_plate[1], "z": start_plate[2], "label": "Start"}]
    for idx, p in enumerate(mid_plates, start=1):
        checkpoints.append({"stage": idx, "x": p[0], "y": p[1], "z": p[2], "label": f"Checkpoint {idx}"})

    extras = {
        "checkpoints": checkpoints,
        "finish_plates": [{"x": p[0], "y": p[1], "z": p[2]} for p in finish_plates],
        "lantern_lights": lanterns,
        "light_blocks": light_blocks,
        "campfires": campfires,
        "ladders": ladders,
        "slimes": slimes,
    }
    return grid, palette_list, extras


class McAssetLoader:
    def __init__(self, jar_path: str) -> None:
        self.zf = zipfile.ZipFile(jar_path, "r")
        self.names = set(self.zf.namelist())
        self.model_raw_cache: dict[str, dict[str, Any]] = {}
        self.resolved_model_cache: dict[str, dict[str, Any]] = {}
        self.blockstate_cache: dict[str, dict[str, Any]] = {}
        self.tex_cache: dict[str, Image.Image] = {}

        fol = Image.open(io.BytesIO(self.zf.read("assets/minecraft/textures/colormap/foliage.png"))).convert("RGB")
        self.oak_foliage_rgb = fol.getpixel((200, 200))  # Snowy Taiga oak foliage tint

    def read_json(self, path: str) -> dict[str, Any]:
        return json.loads(self.zf.read(path).decode("utf-8"))

    def get_blockstate(self, short_name: str) -> dict[str, Any]:
        bs = self.blockstate_cache.get(short_name)
        if bs is None:
            bs = self.read_json(f"assets/minecraft/blockstates/{short_name}.json")
            self.blockstate_cache[short_name] = bs
        return bs

    @staticmethod
    def norm_id(ref: str, prefix: str = "") -> str:
        if ref.startswith("minecraft:"):
            ref = ref[len("minecraft:") :]
        if prefix and not ref.startswith(prefix):
            return prefix + ref
        return ref

    def get_resolved_model(self, model_ref: str) -> dict[str, Any]:
        key = self.norm_id(model_ref)
        cached = self.resolved_model_cache.get(key)
        if cached is not None:
            return cached

        chain: list[dict[str, Any]] = []
        cur: str | None = key
        while cur:
            raw = self.model_raw_cache.get(cur)
            if raw is None:
                path = f"assets/minecraft/models/{cur}.json"
                if path not in self.names:
                    break
                raw = self.read_json(path)
                self.model_raw_cache[cur] = raw
            chain.append(raw)
            parent = raw.get("parent")
            cur = self.norm_id(parent) if parent else None

        textures: dict[str, Any] = {}
        elements: list[dict[str, Any]] | None = None
        for node in reversed(chain):
            if "textures" in node:
                for tk, tv in node["textures"].items():
                    if isinstance(tv, dict):
                        textures[tk] = tv.get("sprite", "")
                    else:
                        textures[tk] = tv
            if "elements" in node:
                elements = node["elements"]

        res = {"textures": textures, "elements": elements or []}
        self.resolved_model_cache[key] = res
        return res

    def resolve_tex_path(self, tex_token: str, tex_dict: dict[str, Any]) -> str | None:
        seen = set()
        val = tex_token
        while val.startswith("#"):
            var = val[1:]
            if var in seen:
                return None
            seen.add(var)
            nxt = tex_dict.get(var)
            if not nxt:
                return None
            val = str(nxt)
        norm = self.norm_id(val)
        return norm

    def load_mc_tile(self, tex_id: str, tint_rgb: tuple[int, int, int] | None) -> Image.Image:
        cache_key = f"{tex_id}|{tint_rgb}"
        if cache_key in self.tex_cache:
            return self.tex_cache[cache_key]

        if tex_id.startswith("special:shulker_top:"):
            color = tex_id.split(":")[-1]
            sheet = Image.open(io.BytesIO(self.zf.read(f"assets/minecraft/textures/entity/shulker/shulker_{color}.png"))).convert("RGBA")
            img = sheet.crop((16, 0, 32, 16))
        elif tex_id.startswith("special:shulker_side:"):
            color = tex_id.split(":")[-1]
            sheet = Image.open(io.BytesIO(self.zf.read(f"assets/minecraft/textures/entity/shulker/shulker_{color}.png"))).convert("RGBA")
            # Bottom part base (0..16, 44..52) + lid side (0..16, 16..28) -> standard 16x16 shulker side
            base = sheet.crop((16, 44, 32, 52))
            lid = sheet.crop((16, 16, 32, 28))
            img = Image.new("RGBA", (16, 16))
            img.paste(base, (0, 8))
            img.paste(lid, (0, 0), lid)
        elif tex_id == "special:decorated_pot_side":
            img = Image.open(io.BytesIO(self.zf.read("assets/minecraft/textures/entity/decorated_pot/decorated_pot_side.png"))).convert("RGBA")
        else:
            rel = tex_id if tex_id.startswith("textures/") else f"textures/{tex_id}"
            png_path = f"assets/minecraft/{rel}.png"
            img = Image.open(io.BytesIO(self.zf.read(png_path))).convert("RGBA")
            # Crop frame 0 of vertical animated strip PNGs
            if img.height > img.width:
                img = img.crop((0, 0, img.width, img.width))

        if img.size != (16, 16):
            img = img.resize((16, 16), Image.Resampling.NEAREST)

        if tint_rgb is not None:
            arr = np.array(img, dtype=np.float32)
            arr[..., 0] = arr[..., 0] * (tint_rgb[0] / 255.0)
            arr[..., 1] = arr[..., 1] * (tint_rgb[1] / 255.0)
            arr[..., 2] = arr[..., 2] * (tint_rgb[2] / 255.0)
            img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))

        self.tex_cache[cache_key] = img
        return img


def rot_x(pts: np.ndarray, deg: int, cx: float = 8.0, cy: float = 8.0, cz: float = 8.0) -> np.ndarray:
    """Minecraft blockstate X rotation (clockwise looking from +X toward origin)."""
    a = -math.radians(deg)
    c, s = round(math.cos(a), 6), round(math.sin(a), 6)
    dy = pts[..., 1] - cy
    dz = pts[..., 2] - cz
    ny = cy + dy * c - dz * s
    nz = cz + dy * s + dz * c
    return np.stack([pts[..., 0], ny, nz], axis=-1)


def rot_y(pts: np.ndarray, deg: int, cx: float = 8.0, cy: float = 8.0, cz: float = 8.0) -> np.ndarray:
    """Minecraft blockstate Y rotation (clockwise looking down from +Y)."""
    a = -math.radians(deg)
    c, s = round(math.cos(a), 6), round(math.sin(a), 6)
    dx = pts[..., 0] - cx
    dz = pts[..., 2] - cz
    nx = cx + dx * c + dz * s
    nz = cz - dx * s + dz * c
    return np.stack([nx, pts[..., 1], nz], axis=-1)


def rot_elem(pts: np.ndarray, origin: list[float], axis: str, angle: float, rescale: bool) -> np.ndarray:
    """Minecraft element local rotation (CCW right-hand rule around positive axis)."""
    ox, oy, oz = origin
    p = pts.copy()
    p[..., 0] -= ox
    p[..., 1] -= oy
    p[..., 2] -= oz
    rad = math.radians(angle)
    c, s = math.cos(rad), math.sin(rad)
    sc = (1.0 / max(abs(c), 1e-4)) if rescale else 1.0

    if axis == "x":
        y, z = p[..., 1].copy(), p[..., 2].copy()
        p[..., 1] = (y * c - z * s) * sc
        p[..., 2] = (y * s + z * c) * sc
    elif axis == "y":
        x, z = p[..., 0].copy(), p[..., 2].copy()
        p[..., 0] = (x * c + z * s) * sc
        p[..., 2] = (-x * s + z * c) * sc
    elif axis == "z":
        x, y = p[..., 0].copy(), p[..., 1].copy()
        p[..., 0] = (x * c - y * s) * sc
        p[..., 1] = (x * s + y * c) * sc

    p[..., 0] += ox
    p[..., 1] += oy
    p[..., 2] += oz
    return p


def rotate_dir_vec(dvec: tuple[int, int, int], bx: int, by: int) -> tuple[int, int, int]:
    pts = np.array([[dvec[0] + 8.0, dvec[1] + 8.0, dvec[2] + 8.0]], dtype=np.float64)
    if bx:
        pts = rot_x(pts, bx)
    if by:
        pts = rot_y(pts, by)
    return (int(round(pts[0, 0] - 8.0)), int(round(pts[0, 1] - 8.0)), int(round(pts[0, 2] - 8.0)))


def when_matches(when: Any, props: dict[str, str]) -> bool:
    if when is None:
        return True
    if "OR" in when:
        return any(when_matches(sub, props) for sub in when["OR"])
    if "AND" in when:
        return all(when_matches(sub, props) for sub in when["AND"])
    for k, cond_val in when.items():
        actual = props.get(k, "")
        options = str(cond_val).split("|")
        if actual not in options:
            return False
    return True


def select_variant_parts(loader: McAssetLoader, name: str, props: dict[str, str]) -> list[dict[str, Any]]:
    short = name.replace("minecraft:", "")
    # Special entity-rendered blocks
    if short.endswith("_shulker_box"):
        color = short[: -len("_shulker_box")]
        return [{
            "x": 0, "y": 0,
            "textures": {"top": f"special:shulker_top:{color}", "bottom": f"special:shulker_top:{color}", "side": f"special:shulker_side:{color}"},
            "elements": [{
                "from": [0, 0, 0], "to": [16, 16, 16],
                "faces": {
                    "down": {"uv": [0, 0, 16, 16], "texture": "#bottom", "cullface": "down"},
                    "up": {"uv": [0, 0, 16, 16], "texture": "#top", "cullface": "up"},
                    "north": {"uv": [0, 0, 16, 16], "texture": "#side", "cullface": "north"},
                    "south": {"uv": [0, 0, 16, 16], "texture": "#side", "cullface": "south"},
                    "west": {"uv": [0, 0, 16, 16], "texture": "#side", "cullface": "west"},
                    "east": {"uv": [0, 0, 16, 16], "texture": "#side", "cullface": "east"},
                },
            }],
        }]
    if short == "spruce_wall_sign":
        y_rot = {"north": 0, "east": 90, "south": 180, "west": 270}.get(props.get("facing", "north"), 0)
        return [{
            "x": 0, "y": y_rot,
            "textures": {"wood": "block/spruce_planks"},
            "elements": [{
                "from": [0, 4.5, 14], "to": [16, 12.5, 16],
                "faces": {
                    "down": {"uv": [0, 0, 16, 2], "texture": "#wood"},
                    "up": {"uv": [0, 0, 16, 2], "texture": "#wood"},
                    "north": {"uv": [0, 4, 16, 12], "texture": "#wood"},
                    "south": {"uv": [0, 4, 16, 12], "texture": "#wood"},
                    "west": {"uv": [0, 4, 2, 12], "texture": "#wood"},
                    "east": {"uv": [0, 4, 2, 12], "texture": "#wood"},
                },
            }],
        }]
    if short == "decorated_pot":
        return [{
            "x": 0, "y": 0,
            "textures": {"side": "special:decorated_pot_side", "neck": "block/terracotta"},
            "elements": [
                {
                    "from": [1, 0, 1], "to": [15, 14, 15],
                    "faces": {
                        "down": {"uv": [1, 1, 15, 15], "texture": "#neck", "cullface": "down"},
                        "up": {"uv": [1, 1, 15, 15], "texture": "#neck"},
                        "north": {"uv": [1, 2, 15, 16], "texture": "#side"},
                        "south": {"uv": [1, 2, 15, 16], "texture": "#side"},
                        "west": {"uv": [1, 2, 15, 16], "texture": "#side"},
                        "east": {"uv": [1, 2, 15, 16], "texture": "#side"},
                    },
                },
                {
                    "from": [4, 14, 4], "to": [12, 16, 12],
                    "faces": {
                        "up": {"uv": [4, 4, 12, 12], "texture": "#neck"},
                        "north": {"uv": [4, 0, 12, 2], "texture": "#neck"},
                        "south": {"uv": [4, 0, 12, 2], "texture": "#neck"},
                        "west": {"uv": [4, 0, 12, 2], "texture": "#neck"},
                        "east": {"uv": [4, 0, 12, 2], "texture": "#neck"},
                    },
                },
            ],
        }]

    bs = loader.get_blockstate(short)
    entries: list[dict[str, Any]] = []
    if "variants" in bs:
        variants = bs["variants"]
        chosen = variants.get("")
        if chosen is None:
            for vkey, vval in variants.items():
                if vkey == "":
                    continue
                ok = True
                for part in vkey.split(","):
                    k, eq = part.split("=")
                    if props.get(k) != eq:
                        ok = False
                        break
                if ok:
                    chosen = vval
                    break
        if isinstance(chosen, list):
            chosen = chosen[0]
        if chosen:
            entries.append(chosen)
    elif "multipart" in bs:
        for mp in bs["multipart"]:
            if when_matches(mp.get("when"), props):
                ap = mp["apply"]
                if isinstance(ap, list):
                    ap = ap[0]
                entries.append(ap)

    out_parts = []
    for e in entries:
        mdl = loader.get_resolved_model(e["model"])
        out_parts.append({
            "x": int(e.get("x", 0)),
            "y": int(e.get("y", 0)),
            "textures": mdl["textures"],
            "elements": mdl["elements"],
        })
    return out_parts


def default_uv(face_name: str, frm: list[float], to: list[float]) -> list[float]:
    x0, y0, z0 = frm
    x1, y1, z1 = to
    if face_name == "down":
        return [x0, 16.0 - z1, x1, 16.0 - z0]
    if face_name == "up":
        return [x0, z0, x1, z1]
    if face_name == "north":
        return [16.0 - x1, 16.0 - y1, 16.0 - x0, 16.0 - y0]
    if face_name == "south":
        return [x0, 16.0 - y1, x1, 16.0 - y0]
    if face_name == "west":
        return [z0, 16.0 - y1, z1, 16.0 - y0]
    if face_name == "east":
        return [16.0 - z1, 16.0 - y1, 16.0 - z0, 16.0 - y0]
    return [0.0, 0.0, 16.0, 16.0]


def face_quad_coords(face_name: str, frm: list[float], to: list[float]) -> np.ndarray:
    """Returns 4 vertices (TL, BL, BR, TR) in [0..16] space with strict outward CCW winding."""
    x0, y0, z0 = frm
    x1, y1, z1 = to
    if face_name == "down":
        # Outward normal (0,-1,0): (x0,y0,z1)->(x0,y0,z0)->(x1,y0,z0)->(x1,y0,z1)
        return np.array([[x0, y0, z1], [x0, y0, z0], [x1, y0, z0], [x1, y0, z1]], dtype=np.float64)
    if face_name == "up":
        return np.array([[x0, y1, z0], [x0, y1, z1], [x1, y1, z1], [x1, y1, z0]], dtype=np.float64)
    if face_name == "north":
        return np.array([[x1, y1, z0], [x1, y0, z0], [x0, y0, z0], [x0, y1, z0]], dtype=np.float64)
    if face_name == "south":
        return np.array([[x0, y1, z1], [x0, y0, z1], [x1, y0, z1], [x1, y1, z1]], dtype=np.float64)
    if face_name == "west":
        return np.array([[x0, y1, z0], [x0, y0, z0], [x0, y0, z1], [x0, y1, z1]], dtype=np.float64)
    if face_name == "east":
        return np.array([[x1, y1, z1], [x1, y0, z1], [x1, y0, z0], [x1, y1, z0]], dtype=np.float64)
    raise ValueError(face_name)


def get_block_tint(name: str, props: dict[str, str], loader: McAssetLoader, tintindex: int | None) -> tuple[int, int, int] | None:
    if tintindex is None or tintindex < 0:
        return None
    if name == "minecraft:spruce_leaves":
        return (97, 153, 97)
    if name == "minecraft:birch_leaves":
        return (128, 167, 85)
    if name == "minecraft:oak_leaves":
        return loader.oak_foliage_rgb
    if name == "minecraft:redstone_wire":
        pwr = int(props.get("power", "0"))
        if pwr == 0:
            return (75, 0, 0)
        frac = pwr / 15.0
        return (int(100 + 155 * frac), int(50 * frac * frac), 0)
    return loader.oak_foliage_rgb


HERO_TEX_IDS = {
    "block/snow",
    "block/cobblestone",
    "block/stone",
    "block/andesite",
    "block/diorite",
    "block/podzol_top",
    "block/podzol_side",
    "block/dirt",
    "block/coarse_dirt",
    "block/white_concrete",
    "block/light_gray_concrete_powder",
    "block/packed_ice",
    "block/blue_ice",
    "block/stripped_spruce_log",
    "block/stripped_spruce_log_top",
    "block/spruce_planks",
}

def classify_material(name: str, tex_id: str) -> str:
    if name == "minecraft:ice":
        return "MC_Ice"
    if name in ("minecraft:packed_ice", "minecraft:blue_ice"):
        return "MC_GlossIce"
    if name in LEAF_NAMES:
        return "MC_WindLeaves"
    if name.startswith("minecraft:potted_"):
        return "MC_WindPlants"
    if any(k in name for k in CUTOUT_KEYWORDS):
        return "MC_CutoutStatic"
    if tex_id in HERO_TEX_IDS:
        return "MC_OpaqueHero"
    return "MC_OpaqueRest"


def is_full_opaque_state(name: str) -> bool:
    return (
        name not in NON_OPAQUE_NEIGHBOR_NAMES
        and not name.endswith("_shulker_box")
        and not name.endswith("_stairs")
        and not name.endswith("_slab")
        and name != "minecraft:slime_block"
    )


def build_state_template(
    loader: McAssetLoader, name: str, props: dict[str, str]
) -> dict[str, Any]:
    """Builds reusable pre-rotated per-block-state face templates + collision boxes."""
    if name == "minecraft:light":
        return {"faces": [], "coll_boxes": [], "opaque_cube": False}

    parts = select_variant_parts(loader, name, props)
    faces_out = []
    coll_boxes = []

    for part in parts:
        bx, by = part["x"], part["y"]
        tex_dict = part["textures"]
        for elem_idx, elem in enumerate(part["elements"]):
            frm = elem["from"]
            to = elem["to"]
            erot = elem.get("rotation")

            # Emit sub-voxel collision box if this isn't a zero-thickness cross/wire
            dx = abs(to[0] - frm[0])
            dy = abs(to[1] - frm[1])
            dz = abs(to[2] - frm[2])
            if dx > 0.1 and dy > 0.1 and dz > 0.1 and name not in NO_COLLISION_BLOCKS:
                corners = np.array([
                    [frm[0], frm[1], frm[2]],
                    [to[0], to[1], to[2]],
                ], dtype=np.float64)
                if erot:
                    corners = rot_elem(corners, erot.get("origin", [8, 8, 8]), erot["axis"], erot["angle"], erot.get("rescale", False))
                if bx:
                    corners = rot_x(corners, bx)
                if by:
                    corners = rot_y(corners, by)
                cmin = np.minimum(corners[0], corners[1]) / 16.0
                cmax = np.maximum(corners[0], corners[1]) / 16.0
                # Clamp height <= 1.0 for clean fence/wall parkour top surfaces
                cmin = np.clip(cmin, 0.0, 1.0)
                cmax = np.clip(cmax, 0.0, 1.0)
                if np.all(cmax - cmin > 0.01):
                    coll_boxes.append((
                        float(cmin[0]), float(cmin[1]), float(cmin[2]),
                        float(cmax[0] - cmin[0]), float(cmax[1] - cmin[1]), float(cmax[2] - cmin[2]),
                    ))

            for fname, fdata in elem.get("faces", {}).items():
                tex_ref = fdata["texture"]
                tex_path = loader.resolve_tex_path(tex_ref, tex_dict)
                if not tex_path:
                    continue
                quad = face_quad_coords(fname, frm, to)
                n_vec = np.cross(quad[1] - quad[0], quad[2] - quad[1])
                n_len = np.linalg.norm(n_vec)
                if n_len < 1e-8:
                    continue
                n_vec = n_vec / n_len

                # Offset secondary redstone overlay element slightly outward to prevent coplanar Z-fighting
                if name == "minecraft:redstone_wire" and elem_idx > 0:
                    quad = quad + n_vec[None, :] * 0.04

                if erot:
                    quad = rot_elem(quad, erot.get("origin", [8, 8, 8]), erot["axis"], erot["angle"], erot.get("rescale", False))
                if bx:
                    quad = rot_x(quad, bx)
                if by:
                    quad = rot_y(quad, by)

                quad = quad / 16.0  # Convert [0..16] to [0..1] block units
                if name == "minecraft:snow":
                    # Prevent coplanar Z-fighting with leaf/stone tops underneath snow layers
                    quad = quad.copy()
                    mask_low = quad[:, 1] < 0.99
                    quad[mask_low, 1] = np.minimum(1.0, quad[mask_low, 1] + 0.008)
                e1 = quad[1] - quad[0]
                e2 = quad[2] - quad[1]
                rn = np.cross(e1, e2)
                rlen = np.linalg.norm(rn)
                if rlen < 1e-8:
                    continue
                rn = rn / rlen

                uv = fdata.get("uv") or default_uv(fname, frm, to)
                u1, v1, u2, v2 = uv[0] / 16.0, uv[1] / 16.0, uv[2] / 16.0, uv[3] / 16.0
                uv_corners = [(u1, v1), (u1, v2), (u2, v2), (u2, v1)]
                f_rot = int(fdata.get("rotation", 0))
                if f_rot:
                    shift = (f_rot // 90) % 4
                    uv_corners = [uv_corners[(idx + shift) % 4] for idx in range(4)]

                cull_dir = fdata.get("cullface")
                cull_vec: tuple[int, int, int] | None = None
                if cull_dir and not erot:
                    cull_vec = rotate_dir_vec(DIRS_6[cull_dir], bx, by)

                tint = get_block_tint(name, props, loader, fdata.get("tintindex"))
                mat = classify_material(name, tex_path)

                faces_out.append({
                    "quad": quad,
                    "norm": (float(rn[0]), float(rn[1]), float(rn[2])),
                    "uvs": uv_corners,
                    "tex_key": (tex_path, tint),
                    "mat": mat,
                    "cull": cull_vec,
                    "face_name": fname,
                    "min_sway_y": 0.38 if name.startswith("minecraft:potted_") else 0.05,
                })

    return {"faces": faces_out, "coll_boxes": coll_boxes, "opaque_cube": is_full_opaque_state(name)}


def bleed_transparent_borders(tile_rgba: Image.Image) -> Image.Image:
    """Propagates nearest non-transparent RGB into alpha=0 pixels to prevent mipmap fringes."""
    arr = np.array(tile_rgba, dtype=np.uint8)
    alpha = arr[..., 3]
    if np.all(alpha == 255) or np.all(alpha == 0):
        return tile_rgba
    rgb = arr[..., :3].copy()
    mask = alpha > 16
    for _ in range(3):
        inv = ~mask
        if not np.any(inv):
            break
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            shifted_mask = np.roll(mask, (dy, dx), axis=(0, 1))
            shifted_rgb = np.roll(rgb, (dy, dx), axis=(0, 1))
            fill = inv & shifted_mask & (~mask)
            rgb[fill] = shifted_rgb[fill]
            mask = mask | fill
            inv = ~mask
    out = np.dstack([rgb, alpha])
    return Image.fromarray(out)


def should_blend_edges(tex_id: str) -> bool:
    blend_keys = (
        "snow", "stone", "cobblestone", "andesite", "diorite", "dirt", "podzol",
        "ice", "clay", "concrete", "wool", "terracotta", "mud", "leaves",
    )
    return any(k in tex_id for k in blend_keys)


def blend_tile_edges(tile_rgba: Image.Image) -> Image.Image:
    """Blends 2px perimeter seamlessly across opposite edges so adjacent blocks merge smoothly."""
    arr = np.array(tile_rgba, dtype=np.float32)
    rgb = arr[..., :3].copy()
    alpha = arr[..., 3]
    mean_lr = 0.5 * (rgb[:, 0, :] + rgb[:, -1, :])
    rgb[:, 0, :] = rgb[:, 0, :] * 0.35 + mean_lr * 0.65
    rgb[:, -1, :] = rgb[:, -1, :] * 0.35 + mean_lr * 0.65
    rgb[:, 1, :] = rgb[:, 1, :] * 0.78 + mean_lr * 0.22
    rgb[:, -2, :] = rgb[:, -2, :] * 0.78 + mean_lr * 0.22
    mean_tb = 0.5 * (rgb[0, :, :] + rgb[-1, :, :])
    rgb[0, :, :] = rgb[0, :, :] * 0.35 + mean_tb * 0.65
    rgb[-1, :, :] = rgb[-1, :, :] * 0.35 + mean_tb * 0.65
    rgb[1, :, :] = rgb[1, :, :] * 0.78 + mean_tb * 0.22
    rgb[-2, :, :] = rgb[-2, :, :] * 0.78 + mean_tb * 0.22
    out = np.dstack([np.clip(np.round(rgb), 0, 255).astype(np.uint8), alpha.astype(np.uint8)])
    return Image.fromarray(out)


def build_atlas(
    tex_keys: list[tuple[str, tuple[int, int, int] | None]],
    loader: McAssetLoader,
    rough_map_fn: Any,
    compute_normal: bool,
    cell_inner: int = 64,
    pad: int = 8,
    wrap_pad: bool = False,
) -> tuple[Image.Image, Image.Image, Image.Image | None, dict[tuple[str, tuple[int, int, int] | None], tuple[float, float, float, float]]]:
    """Packs exact Minecraft 16x16 tiles into power-of-2 padded atlas + PBR maps."""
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
    mr_atlas = Image.new("RGB", (atlas_size, atlas_size), (0, 210, 0))  # G=roughness, B=metalness
    nrm_atlas = Image.new("RGB", (atlas_size, atlas_size), (128, 128, 255)) if compute_normal else None

    uv_rect_map: dict[tuple[str, tuple[int, int, int] | None], tuple[float, float, float, float]] = {}

    for idx, tk in enumerate(tex_keys):
        tex_id, tint = tk
        raw_tile = loader.load_mc_tile(tex_id, tint)
        if should_blend_edges(tex_id):
            raw_tile = blend_tile_edges(raw_tile)
        clean_tile = bleed_transparent_borders(raw_tile)

        rough_val, metal_val = rough_map_fn(tex_id)
        r_byte = int(np.clip(round(rough_val * 255.0), 0, 255))
        m_byte = int(np.clip(round(metal_val * 255.0), 0, 255))

        up_tile = clean_tile.resize((cell_inner, cell_inner), Image.Resampling.NEAREST)
        gx = (idx % cols) * stride
        gy = (idx // cols) * stride

        tile_arr = np.array(up_tile, dtype=np.uint8)
        p_mode = "wrap" if wrap_pad else "edge"
        padded = np.pad(tile_arr, ((pad, pad), (pad, pad), (0, 0)), mode=p_mode)
        diff_atlas.paste(Image.fromarray(padded), (gx, gy))

        mr_block = Image.new("RGB", (stride, stride), (0, r_byte, m_byte))
        mr_atlas.paste(mr_block, (gx, gy))

        if nrm_atlas is not None:
            if any(k in tex_id for k in ("concrete", "wool", "snow", "ice", "glass", "clay", "stone", "andesite", "diorite", "cobblestone")):
                strength = 0.04
            else:
                strength = 0.11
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
            # Zero out outer border normals so adjacent blocks never get shadow creases at seams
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

    return diff_atlas, mr_atlas, nrm_atlas, uv_rect_map


def roughness_metal_for_tex(tex_id: str) -> tuple[float, float]:
    if "blue_ice" in tex_id or "packed_ice" in tex_id or tex_id == "block/ice":
        return 0.12, 0.0
    if any(k in tex_id for k in ("gold_block", "netherite_block", "lantern", "iron_bars", "lodestone")):
        return 0.28, 0.82
    if "snow" in tex_id:
        return 0.45, 0.0
    return 0.80, 0.0


def encode_png_bytes(img: Image.Image) -> bytes:
    buf = io.BytesIO()
    img.save(buf, format="PNG", optimize=True)
    return buf.getvalue()


def write_glb(
    out_path: str,
    meshes: list[dict[str, Any]],
    materials: list[dict[str, Any]],
    images_png: list[bytes],
    textures_def: list[dict[str, Any]],
) -> tuple[int, dict[str, Any]]:
    """Packages multi-node glTF 2.0 binary (.glb) with embedded PNGs and strict 4-byte alignment."""
    bin_parts: list[bytes] = []
    buffer_views: list[dict[str, Any]] = []
    accessors: list[dict[str, Any]] = []
    nodes: list[dict[str, Any]] = []
    gltf_meshes: list[dict[str, Any]] = []
    cur_offset = 0

    def append_bin(raw_bytes: bytes, target: int | None = None) -> int:
        nonlocal cur_offset
        pad_len = (4 - (len(raw_bytes) % 4)) % 4
        bv = {"buffer": 0, "byteOffset": cur_offset, "byteLength": len(raw_bytes)}
        if target is not None:
            bv["target"] = target
        bv_idx = len(buffer_views)
        buffer_views.append(bv)
        bin_parts.append(raw_bytes + (b"\x00" * pad_len))
        cur_offset += len(raw_bytes) + pad_len
        return bv_idx

    gltf_images = []
    for img_bytes in images_png:
        bv_idx = append_bin(img_bytes)
        gltf_images.append({"bufferView": bv_idx, "mimeType": "image/png"})

    has_skinned = any("joints" in m for m in meshes)
    skins_list: list[dict[str, Any]] = []
    scene_nodes: list[int] = []
    if has_skinned:
        ibm_mats = np.repeat(np.eye(4, dtype=np.float32)[None, :, :], 9, axis=0)
        bv_ibm = append_bin(ibm_mats.tobytes())
        acc_ibm = len(accessors)
        accessors.append({"bufferView": bv_ibm, "componentType": 5126, "count": 9, "type": "MAT4"})
        root_node_idx = len(nodes)
        phase_indices = [root_node_idx + 1 + j for j in range(8)]
        nodes.append({"name": "WindRoot", "translation": [0.0, 0.0, 0.0], "children": phase_indices})
        for j in range(1, 9):
            nodes.append({"name": f"WindPhase_{j}", "translation": [0.0, 0.0, 0.0]})
        skins_list.append({
            "name": "WindArmature",
            "skeleton": root_node_idx,
            "joints": [root_node_idx] + phase_indices,
            "inverseBindMatrices": acc_ibm,
        })
        scene_nodes.append(root_node_idx)

    mesh_stats = []
    band_min = [1e9, 1e9, 1e9]
    band_max = [-1e9, -1e9, -1e9]

    for m in meshes:
        pos = np.asarray(m["positions"], dtype=np.float32)  # (V, 3)
        nrm = np.asarray(m["normals"], dtype=np.float32)    # (V, 3)
        uvs = np.asarray(m["uvs"], dtype=np.float32)        # (V, 2)
        idx = np.asarray(m["indices"], dtype=np.uint32)     # (I,)

        pmin = pos.min(axis=0).tolist()
        pmax = pos.max(axis=0).tolist()
        for k in range(3):
            band_min[k] = min(band_min[k], pmin[k])
            band_max[k] = max(band_max[k], pmax[k])

        bv_pos = append_bin(pos.tobytes(), 34962)
        bv_nrm = append_bin(nrm.tobytes(), 34962)
        bv_uv = append_bin(uvs.tobytes(), 34962)
        bv_idx = append_bin(idx.tobytes(), 34963)

        acc_pos = len(accessors)
        accessors.append({"bufferView": bv_pos, "componentType": 5126, "count": len(pos), "type": "VEC3", "min": pmin, "max": pmax})
        acc_nrm = len(accessors)
        accessors.append({"bufferView": bv_nrm, "componentType": 5126, "count": len(nrm), "type": "VEC3"})
        acc_uv = len(accessors)
        accessors.append({"bufferView": bv_uv, "componentType": 5126, "count": len(uvs), "type": "VEC2"})
        acc_idx = len(accessors)
        accessors.append({"bufferView": bv_idx, "componentType": 5125, "count": len(idx), "type": "SCALAR"})

        attrs: dict[str, int] = {"POSITION": acc_pos, "NORMAL": acc_nrm, "TEXCOORD_0": acc_uv}
        node_obj: dict[str, Any] = {"name": m["name"]}
        if "joints" in m:
            jnt = np.asarray(m["joints"], dtype=np.uint16)
            wgt = np.asarray(m["weights"], dtype=np.float32)
            bv_jnt = append_bin(jnt.tobytes(), 34962)
            bv_wgt = append_bin(wgt.tobytes(), 34962)
            acc_jnt = len(accessors)
            accessors.append({"bufferView": bv_jnt, "componentType": 5123, "count": len(pos), "type": "VEC4"})
            acc_wgt = len(accessors)
            accessors.append({"bufferView": bv_wgt, "componentType": 5126, "count": len(pos), "type": "VEC4"})
            attrs["JOINTS_0"] = acc_jnt
            attrs["WEIGHTS_0"] = acc_wgt
            node_obj["skin"] = 0

        m_idx = len(gltf_meshes)
        gltf_meshes.append({
            "name": m["name"],
            "primitives": [{
                "attributes": attrs,
                "indices": acc_idx,
                "material": m["material_idx"],
            }],
        })
        node_obj["mesh"] = m_idx
        mesh_node_idx = len(nodes)
        nodes.append(node_obj)
        scene_nodes.append(mesh_node_idx)
        mesh_stats.append({
            "name": m["name"],
            "material": m["material_name"],
            "tris": int(len(idx) // 3),
            "skinned": "joints" in m,
            "min": pmin,
            "max": pmax,
        })

    gltf: dict[str, Any] = {
        "asset": {"version": "2.0", "generator": "ChristmasParkourBuilder"},
        "scene": 0,
        "scenes": [{"nodes": scene_nodes}],
        "nodes": nodes,
        "meshes": gltf_meshes,
        "materials": materials,
        "samplers": [
            {"magFilter": 9728, "minFilter": 9985, "wrapS": 33071, "wrapT": 33071},  # Nearest pixel-crisp
            {"magFilter": 9728, "minFilter": 9728, "wrapS": 33071, "wrapT": 33071},  # Nearest no-mip for Cutout/Ice
        ],
        "textures": textures_def,
        "images": gltf_images,
        "bufferViews": buffer_views,
        "accessors": accessors,
        "buffers": [{"byteLength": cur_offset}],
    }
    if skins_list:
        gltf["skins"] = skins_list

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    jpad = (4 - (len(json_bytes) % 4)) % 4
    json_chunk = json_bytes + (b" " * jpad)
    bin_blob = b"".join(bin_parts)

    total_len = 12 + 8 + len(json_chunk) + 8 + len(bin_blob)
    with open(out_path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total_len))
        f.write(struct.pack("<II", len(json_chunk), 0x4E4F534A))
        f.write(json_chunk)
        f.write(struct.pack("<II", len(bin_blob), 0x004E4942))
        f.write(bin_blob)

    return total_len, {
        "file": os.path.basename(out_path),
        "bytes": total_len,
        "mesh_count": len(mesh_stats),
        "total_tris": sum(s["tris"] for s in mesh_stats),
        "min": band_min,
        "max": band_max,
        "meshes": mesh_stats,
    }


def greedy_merge_3d(coords: set[tuple[int, int, int]]) -> list[list[int]]:
    """Merges unit voxels into maximal non-overlapping axis-aligned [x0, y0, z0, sx, sy, sz] boxes."""
    if not coords:
        return []
    remaining = set(coords)
    boxes: list[list[int]] = []
    for start in sorted(coords):
        if start not in remaining:
            continue
        x0, y0, z0 = start
        sx = 1
        while (x0 + sx, y0, z0) in remaining:
            sx += 1
        sz = 1
        while all((x0 + ix, y0, z0 + sz) in remaining for ix in range(sx)):
            sz += 1
        sy = 1
        while all((x0 + ix, y0 + sy, z0 + iz) in remaining for ix in range(sx) for iz in range(sz)):
            sy += 1
        for ix in range(sx):
            for iy in range(sy):
                for iz in range(sz):
                    remaining.remove((x0 + ix, y0 + iy, z0 + iz))
        boxes.append([x0, y0, z0, sx, sy, sz])
    return boxes


def merge_axis_aligned_boxes(boxes: list[list[float]]) -> list[list[float]]:
    """Merges touching sub-voxel collision boxes along X, Z, then Y without changing geometry."""
    def q(v: float) -> int:
        return round(v * 10000)

    def sweep_merge(items: list[list[float]], axis: int) -> list[list[float]]:
        o1, o2 = (axis + 1) % 3, (axis + 2) % 3
        groups: dict[tuple[int, int, int, int], list[list[float]]] = defaultdict(list)
        for b in items:
            key = (q(b[o1]), q(b[o2]), q(b[3 + o1]), q(b[3 + o2]))
            groups[key].append(b)
        merged: list[list[float]] = []
        for g in groups.values():
            g.sort(key=lambda b: b[axis])
            cur = list(g[0])
            for nxt in g[1:]:
                if abs((cur[axis] + cur[3 + axis]) - nxt[axis]) <= 1e-4:
                    cur[3 + axis] = (nxt[axis] + nxt[3 + axis]) - cur[axis]
                else:
                    merged.append(cur)
                    cur = list(nxt)
            merged.append(cur)
        return merged

    if not boxes:
        return []
    out = sweep_merge(boxes, 0)
    out = sweep_merge(out, 2)
    out = sweep_merge(out, 1)
    return [[round(x, 4) for x in b] for b in out]


def build_ladder_trusses(ladders: list[tuple[int, int, int, str]]) -> list[list[float]]:
    """Merges vertical ladder columns into smooth thin TrussPart bounds in block units."""
    by_col: dict[tuple[int, int, str], list[int]] = defaultdict(list)
    for wx, wy, wz, facing in ladders:
        by_col[(wx, wz, facing)].append(wy)

    trusses: list[list[float]] = []
    for (wx, wz, facing), ys in sorted(by_col.items()):
        ys_sorted = sorted(set(ys))
        run_start = ys_sorted[0]
        prev = ys_sorted[0]
        runs = []
        for y in ys_sorted[1:]:
            if y == prev + 1:
                prev = y
            else:
                runs.append((run_start, prev))
                run_start = y
                prev = y
        runs.append((run_start, prev))

        for y0, y1 in runs:
            sy = float(y1 - y0 + 1)
            # Facing means ladder face normal points that way, so ladder sits on opposite side of voxel
            if facing == "north":
                bx, bz, sx, sz = wx + 0.05, wz + 0.72, 0.90, 0.28
            elif facing == "south":
                bx, bz, sx, sz = wx + 0.05, wz + 0.00, 0.90, 0.28
            elif facing == "west":
                bx, bz, sx, sz = wx + 0.72, wz + 0.05, 0.28, 0.90
            else:  # east
                bx, bz, sx, sz = wx + 0.00, wz + 0.05, 0.28, 0.90
            trusses.append([bx, float(y0), bz, sx, sy, sz])
    return trusses


def main() -> None:
    t0 = time.time()
    os.makedirs(OUT_DIR, exist_ok=True)
    print("1. Parsing Christmas Parkour region files...")
    grid, palette_list, extras = parse_world()
    print(f"   Loaded {len(grid)} voxels, {len(palette_list)} unique blockstates in {time.time()-t0:.2f}s")

    print("2. Resolving official 1.21.11 Minecraft models & blockstates...")
    loader = McAssetLoader(JAR_PATH)
    templates = [build_state_template(loader, bname, bprops) for bname, bprops in palette_list]
    opaque_flags = [t["opaque_cube"] for t in templates]

    # Precompute neighbor-culled face list and collect unique texture keys
    tex_keys_by_mat: dict[str, set[tuple[str, tuple[int, int, int] | None]]] = {
        "MC_OpaqueHero": set(),
        "MC_OpaqueRest": set(),
        "MC_GlossIce": set(),
        "MC_CutoutStatic": set(),
        "MC_WindLeaves": set(),
        "MC_WindPlants": set(),
        "MC_Ice": set(),
    }

    # Build band -> bucket((mat, quad_idx)) -> list of (wx, wy, wz, face_dict)
    band_buckets: dict[str, dict[tuple[str, int], list[tuple[int, int, int, dict[str, Any]]]]] = {
        b[0]: defaultdict(list) for b in BANDS
    }

    solid_full_voxels: set[tuple[int, int, int]] = set()
    ice_voxels: set[tuple[int, int, int]] = set()
    slime_voxels: set[tuple[int, int, int]] = set()
    sub_boxes: list[list[float]] = []

    ice_names = {"minecraft:ice", "minecraft:packed_ice", "minecraft:blue_ice"}
    for (wx, wy, wz), sid in grid.items():
        bname, bprops = palette_list[sid]
        tmpl = templates[sid]

        # Collision bucketing
        if bname == "minecraft:slime_block":
            slime_voxels.add((wx, wy, wz))
        elif bname in ice_names:
            ice_voxels.add((wx, wy, wz))
        elif tmpl["opaque_cube"]:
            solid_full_voxels.add((wx, wy, wz))
        elif bname == "minecraft:snow":
            layers = int(bprops.get("layers", "1"))
            if layers >= 2:
                h = (layers - 1) / 8.0
                sub_boxes.append([float(wx), float(wy), float(wz), 1.0, h, 1.0])
        elif bname not in NO_COLLISION_BLOCKS and bname != "minecraft:ladder":
            for bx0, by0, bz0, bsx, bsy, bsz in tmpl["coll_boxes"]:
                sub_boxes.append([wx + bx0, wy + by0, wz + bz0, bsx, bsy, bsz])

        if not tmpl["faces"]:
            continue

        # Assign to vertical band
        bname_band = None
        for bn, ymin, ymax in BANDS:
            if ymin <= wy <= ymax:
                bname_band = bn
                break
        if bname_band is None:
            continue

        # Quadrant 0..3 around horizontal center (4, 77)
        qx = 1 if wx >= 4 else 0
        qz = 1 if wz >= 77 else 0
        quad_id = qx * 2 + qz

        for f in tmpl["faces"]:
            cull = f["cull"]
            if cull is not None:
                nsid = grid.get((wx + cull[0], wy + cull[1], wz + cull[2]))
                if nsid is not None:
                    nb_name = palette_list[nsid][0]
                    if opaque_flags[nsid]:
                        continue
                    if bname == "minecraft:ice" and nb_name == "minecraft:ice":
                        continue
                    if bname in LEAF_NAMES and nb_name in LEAF_NAMES:
                        continue
                    if bname in LEAF_NAMES and cull == (0, 1, 0) and nb_name == "minecraft:snow":
                        continue
                    if bname == "minecraft:snow" and cull == (0, -1, 0):
                        continue
            mat = f["mat"]
            tex_keys_by_mat[mat].add(f["tex_key"])
            band_buckets[bname_band][(mat, quad_id)].append((wx, wy, wz, f))

    # Populate real 1.21.11 waving grass, flowers, berry bushes & crops on natural ground tiles
    protected_pts: list[tuple[int, int, int]] = []
    for cp in extras["checkpoints"]:
        protected_pts.append((cp["x"], cp["y"], cp["z"]))
    for fp in extras["finish_plates"]:
        protected_pts.append((fp["x"], fp["y"], fp["z"]))
    for lx, ly, lz, _ in extras["ladders"]:
        protected_pts.append((lx, ly, lz))

    plant_ground_names = {"minecraft:podzol", "minecraft:dirt", "minecraft:coarse_dirt"}
    grass_tint = (126, 178, 86)
    plant_variants = [
        ("block/short_grass", grass_tint, 0.78),
        ("block/short_grass", grass_tint, 0.85),
        ("block/short_grass", grass_tint, 0.72),
        ("block/fern", grass_tint, 0.82),
        ("block/poppy", None, 0.76),
        ("block/dandelion", None, 0.74),
        ("block/cornflower", None, 0.78),
        ("block/sweet_berry_bush_stage3", None, 0.90),
        ("block/wheat_stage7", None, 0.94),
    ]
    plant_count = 0
    for (wx, wy, wz), sid in sorted(grid.items()):
        if palette_list[sid][0] not in plant_ground_names:
            continue
        py = wy + 1
        if (wx, py, wz) in grid or (wx, py + 1, wz) in grid:
            continue
        if not any((wx + dx, wy, wz + dz) in grid for dx, dz in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            continue
        if any(abs(wx - px) <= 2 and abs(wz - pz) <= 2 and abs(wy - py2) <= 3 for px, py2, pz in protected_pts):
            continue

        hval = ((wx * 73856093) ^ (wy * 19349663) ^ (wz * 83492791)) & 0xFFFFFFFF
        if (hval & 0xFF) >= 48:  # ~18.75% sparse aesthetic coverage (~550-750 tufts)
            continue

        pband = None
        for bn, ymin, ymax in BANDS:
            if ymin <= py <= ymax:
                pband = bn
                break
        if pband is None:
            continue

        tex_id, ptint, ph = plant_variants[(hval >> 8) % len(plant_variants)]
        tkey = (tex_id, ptint)
        tex_keys_by_mat["MC_WindPlants"].add(tkey)
        qx = 1 if wx >= 4 else 0
        qz = 1 if wz >= 77 else 0
        quad_id = qx * 2 + qz

        q1 = np.array([[0.15, ph, 0.15], [0.15, 0.0, 0.15], [0.85, 0.0, 0.85], [0.85, ph, 0.85]], dtype=np.float64)
        q2 = np.array([[0.15, ph, 0.85], [0.15, 0.0, 0.85], [0.85, 0.0, 0.15], [0.85, ph, 0.15]], dtype=np.float64)
        for q_diag, n_vec in ((q1, (-0.7071, 0.0, 0.7071)), (q2, (0.7071, 0.0, 0.7071))):
            band_buckets[pband][("MC_WindPlants", quad_id)].append((wx, py, wz, {
                "quad": q_diag,
                "norm": n_vec,
                "uvs": [(0.0, 0.0), (0.0, 1.0), (1.0, 1.0), (1.0, 0.0)],
                "tex_key": tkey,
                "mat": "MC_WindPlants",
                "cull": None,
                "face_name": "cross",
                "min_sway_y": 0.05,
            }))
        plant_count += 1
    print(f"   Populated {plant_count} waving grass/flower/crop tufts across parkour bands")

    print("3. Packing real 1.21.11 high-res Hero (240px) + Secondary + Cutout PNG atlases...")
    hero_keys = sorted(tex_keys_by_mat["MC_OpaqueHero"] | tex_keys_by_mat["MC_GlossIce"])
    rest_keys = sorted(tex_keys_by_mat["MC_OpaqueRest"])
    cutout_keys = sorted(tex_keys_by_mat["MC_CutoutStatic"] | tex_keys_by_mat["MC_WindLeaves"] | tex_keys_by_mat["MC_WindPlants"])
    ice_keys = sorted(tex_keys_by_mat["MC_Ice"])

    diff_hero, mr_hero, nrm_hero, uv_hero = build_atlas(
        hero_keys, loader, roughness_metal_for_tex, compute_normal=True, cell_inner=240, pad=8, wrap_pad=True
    )
    diff_rest, mr_rest, nrm_rest, uv_rest = build_atlas(
        rest_keys, loader, roughness_metal_for_tex, compute_normal=True, cell_inner=96, pad=4, wrap_pad=True
    )
    diff_cut, mr_cut, _, uv_cut = build_atlas(
        cutout_keys, loader, lambda _: (0.82, 0.0), compute_normal=False, cell_inner=160, pad=4, wrap_pad=False
    )
    if ice_keys:
        ice_tile = loader.load_mc_tile(ice_keys[0][0], ice_keys[0][1]).resize((128, 128), Image.Resampling.NEAREST)
    else:
        ice_tile = Image.new("RGBA", (128, 128), (160, 205, 255, 180))

    diff_hero.save(os.path.join(OUT_DIR, "atlas_hero_diff.png"))
    mr_hero.save(os.path.join(OUT_DIR, "atlas_hero_mr.png"))
    if nrm_hero:
        nrm_hero.save(os.path.join(OUT_DIR, "atlas_hero_nrm.png"))
    diff_rest.save(os.path.join(OUT_DIR, "atlas_rest_diff.png"))
    mr_rest.save(os.path.join(OUT_DIR, "atlas_rest_mr.png"))
    diff_cut.save(os.path.join(OUT_DIR, "atlas_cutout_diff.png"))
    ice_tile.save(os.path.join(OUT_DIR, "ice_64.png"))

    print(f"   Hero atlas: {diff_hero.size} ({len(hero_keys)} tiles), Rest atlas: {diff_rest.size} ({len(rest_keys)} tiles), Cutout atlas: {diff_cut.size} ({len(cutout_keys)} tiles)")

    images_png = [
        encode_png_bytes(diff_hero),  # 0
        encode_png_bytes(mr_hero),    # 1
        encode_png_bytes(nrm_hero),   # 2
        encode_png_bytes(diff_rest),  # 3
        encode_png_bytes(mr_rest),    # 4
        encode_png_bytes(nrm_rest),   # 5
        encode_png_bytes(diff_cut),   # 6
        encode_png_bytes(ice_tile),   # 7
    ]
    textures_def = [
        {"sampler": 0, "source": 0},  # 0: hero diffuse
        {"sampler": 0, "source": 1},  # 1: hero mr
        {"sampler": 0, "source": 2},  # 2: hero nrm
        {"sampler": 0, "source": 3},  # 3: rest diffuse
        {"sampler": 0, "source": 4},  # 4: rest mr
        {"sampler": 0, "source": 5},  # 5: rest nrm
        {"sampler": 1, "source": 6},  # 6: cutout diffuse (160px tiles in 1024x1024)
        {"sampler": 1, "source": 7},  # 7: ice diffuse
    ]
    materials_def = [
        {
            "name": "MC_OpaqueHero",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicRoughnessTexture": {"index": 1},
                "metallicFactor": 1.0,
                "roughnessFactor": 1.0,
            },
            "normalTexture": {"index": 2, "scale": 1.0},
            "alphaMode": "OPAQUE",
            "doubleSided": False,
        },
        {
            "name": "MC_OpaqueRest",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 3},
                "metallicRoughnessTexture": {"index": 4},
                "metallicFactor": 1.0,
                "roughnessFactor": 1.0,
            },
            "normalTexture": {"index": 5, "scale": 1.0},
            "alphaMode": "OPAQUE",
            "doubleSided": False,
        },
        {
            "name": "MC_GlossIce",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 0},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.10,
            },
            "alphaMode": "OPAQUE",
            "doubleSided": False,
        },
        {
            "name": "MC_CutoutStatic",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 6},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.80,
            },
            "alphaMode": "MASK",
            "alphaCutoff": 0.45,
            "doubleSided": True,
        },
        {
            "name": "MC_WindLeaves",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 6},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.82,
            },
            "alphaMode": "MASK",
            "alphaCutoff": 0.45,
            "doubleSided": False,
        },
        {
            "name": "MC_WindPlants",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 6},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.85,
            },
            "alphaMode": "MASK",
            "alphaCutoff": 0.45,
            "doubleSided": True,
        },
        {
            "name": "MC_Ice",
            "pbrMetallicRoughness": {
                "baseColorTexture": {"index": 7},
                "metallicFactor": 0.0,
                "roughnessFactor": 0.08,
            },
            "alphaMode": "BLEND",
            "doubleSided": False,
        },
    ]
    mat_idx_map = {
        "MC_OpaqueHero": 0,
        "MC_OpaqueRest": 1,
        "MC_GlossIce": 2,
        "MC_CutoutStatic": 3,
        "MC_WindLeaves": 4,
        "MC_WindPlants": 5,
        "MC_Ice": 6,
    }

    print("4. Writing 4 chunked GLB files...")
    ox, oy, oz = ORIGIN_MC
    manifest: dict[str, Any] = {
        "origin_mc": ORIGIN_MC,
        "block_studs": BLOCK_STUDS,
        "bands": [],
    }

    for band_name, _, _ in BANDS:
        buckets = band_buckets[band_name]
        band_meshes = []
        for (mat_name, quad_id), face_items in sorted(buckets.items()):
            max_faces = MAX_TRIS_PER_MESH // 2
            is_skinned = mat_name in ("MC_WindLeaves", "MC_WindPlants")
            for part_idx in range(0, len(face_items), max_faces):
                chunk_items = face_items[part_idx : part_idx + max_faces]
                num_faces = len(chunk_items)
                positions = np.empty((num_faces * 4, 3), dtype=np.float32)
                normals = np.empty((num_faces * 4, 3), dtype=np.float32)
                uvs = np.empty((num_faces * 4, 2), dtype=np.float32)
                indices = np.empty((num_faces * 6,), dtype=np.uint32)
                joints = np.zeros((num_faces * 4, 4), dtype=np.uint16) if is_skinned else None
                weights = np.zeros((num_faces * 4, 4), dtype=np.float32) if is_skinned else None

                uv_lookup = (
                    uv_hero if mat_name in ("MC_OpaqueHero", "MC_GlossIce")
                    else (uv_rest if mat_name == "MC_OpaqueRest"
                          else (uv_cut if mat_name in ("MC_CutoutStatic", "MC_WindLeaves", "MC_WindPlants") else None))
                )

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
                        p2 = 1 + (p1 % 8)
                        if mat_name == "MC_WindLeaves":
                            above_sid = grid.get((wx, wy + 1, wz))
                            has_snow = above_sid is not None and palette_list[above_sid][0] == "minecraft:snow"
                            if has_snow:
                                joints[v0 : v0 + 4, 0] = 0
                                joints[v0 : v0 + 4, 1] = p1
                                weights[v0 : v0 + 4, 0] = 0.75
                                weights[v0 : v0 + 4, 1] = 0.25
                            else:
                                joints[v0 : v0 + 4, 0] = p1
                                joints[v0 : v0 + 4, 1] = p2
                                weights[v0 : v0 + 4, 0] = 0.65
                                weights[v0 : v0 + 4, 1] = 0.35
                        else:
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

        glb_path = os.path.join(OUT_DIR, f"ChristmasParkour_{band_name}.glb")
        fsize, band_info = write_glb(glb_path, band_meshes, materials_def, images_png, textures_def)
        assert fsize < 18 * 1024 * 1024, f"{glb_path} exceeds 18MB ({fsize})"
        for ms in band_info["meshes"]:
            assert 0 < ms["tris"] <= 19000, f"Mesh {ms['name']} has invalid tris={ms['tris']}"
        manifest["bands"].append(band_info)
        print(f"   Wrote {band_info['file']}: {fsize/1024/1024:.2f} MB, {band_info['mesh_count']} meshes, {band_info['total_tris']} tris")

    with open(os.path.join(OUT_DIR, "export_manifest.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2)

    print("5. Greedy-merging collisions & writing parkour_world_data.json...")
    solid_boxes = greedy_merge_3d(solid_full_voxels)
    ice_boxes = greedy_merge_3d(ice_voxels)
    slime_boxes = greedy_merge_3d(slime_voxels)
    sub_boxes = merge_axis_aligned_boxes(sub_boxes)
    ladder_trusses = build_ladder_trusses(extras["ladders"])

    world_data = {
        "origin_mc": ORIGIN_MC,
        "block_studs": BLOCK_STUDS,
        "solid_boxes": solid_boxes,
        "ice_boxes": ice_boxes,
        "slime_boxes": slime_boxes,
        "sub_boxes": sub_boxes,
        "ladder_trusses": ladder_trusses,
        "checkpoints": extras["checkpoints"],
        "finish_plates": extras["finish_plates"],
        "lantern_lights": extras["lantern_lights"],
        "light_blocks": extras["light_blocks"],
        "campfires": extras["campfires"],
    }
    total_coll = len(solid_boxes) + len(ice_boxes) + len(slime_boxes) + len(sub_boxes) + len(ladder_trusses)
    with open(os.path.join(OUT_DIR, "parkour_world_data.json"), "w", encoding="utf-8") as f:
        json.dump(world_data, f, separators=(",", ":"))
    print(f"   Collisions total={total_coll} (solid={len(solid_boxes)}, ice={len(ice_boxes)}, slime={len(slime_boxes)}, sub={len(sub_boxes)}, ladders={len(ladder_trusses)})")
    print(f"   Checkpoints={len(extras['checkpoints'])}, Finish={len(extras['finish_plates'])}, Lanterns={len(extras['lantern_lights'])}, Lights={len(extras['light_blocks'])}, Campfires={len(extras['campfires'])}")
    print(f"DONE in {time.time()-t0:.2f}s")


if __name__ == "__main__":
    main()

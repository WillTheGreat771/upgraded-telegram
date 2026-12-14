"""
Extracts all existing leaf voxels + leaf-resting minecraft:snow caps from Christmas Parkour - v1.0,
groups them into intact 26-connected tree/bush clusters (never splitting any tree), preserves
leaf species (0=Oak, 1=Spruce, 2=Birch, 3=Snow), computes exact 1.0-pinned corners touching static
wood trunks / ground snow / opaque blocks (zero trunk clipping!), and writes map_leaves_voxels.json.
"""
import json
import os
import sys
from collections import defaultdict

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch")
import build_parkour_assets as bpa

OUT_JSON = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch\map_leaves_voxels.json"

OX, OY, OZ = bpa.ORIGIN_MC
S = float(bpa.BLOCK_STUDS)  # 3.5

BANDS = [
    ("Band0", -14, 34),
    ("Band1", 35, 84),
    ("Band2", 85, 134),
    ("Band3", 135, 179),
]

DIRS = [
    (0, 1, 0),   # 0: +Y top
    (0, -1, 0),  # 1: -Y bottom
    (1, 0, 0),   # 2: +X
    (-1, 0, 0),  # 3: -X
    (0, 0, 1),   # 4: +Z
    (0, 0, -1),  # 5: -Z
]

SPECIES_ID = {
    "minecraft:oak_leaves": 0,
    "minecraft:spruce_leaves": 1,
    "minecraft:birch_leaves": 2,
}


def main():
    grid, plist, _ = bpa.parse_world()

    leaf_set = {
        coord
        for coord, sid in grid.items()
        if plist[sid][0] in bpa.LEAF_NAMES
    }

    # Snow layers that rest directly on top of leaf blocks move WITH the leaves!
    moving_snow_set = {
        (x, y + 1, z)
        for (x, y, z) in leaf_set
        if (x, y + 1, z) in grid and plist[grid[(x, y + 1, z)]][0] == "minecraft:snow"
    }

    def is_static_pin_blocker(coord: tuple[int, int, int]) -> bool:
        """True if neighbor at coord is a static non-moving log/wood/ground/rock block."""
        sid = grid.get(coord)
        if sid is None:
            return False
        bn = plist[sid][0]
        if bn in bpa.LEAF_NAMES:
            return False
        if coord in moving_snow_set:
            return False
        if "log" in bn or "wood" in bn:
            return True
        if bn == "minecraft:snow" or bn == "minecraft:snow_block":
            return True
        if bpa.is_full_opaque_state(bn):
            return True
        return False

    # 26-connected leaf clusters so no tree is split
    visited = set()
    clusters = []
    for coord in sorted(leaf_set):
        if coord in visited:
            continue
        q = [coord]
        visited.add(coord)
        comp = []
        while q:
            cur = q.pop()
            comp.append(cur)
            cx, cy, cz = cur
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        if dx == 0 and dy == 0 and dz == 0:
                            continue
                        nc = (cx + dx, cy + dy, cz + dz)
                        if nc in leaf_set and nc not in visited:
                            visited.add(nc)
                            q.append(nc)
        avg_y = sum(p[1] for p in comp) / len(comp)
        band_name = "Band3"
        for bn, ymin, ymax in BANDS:
            if ymin <= round(avg_y) <= ymax:
                band_name = bn
                break
        avg_x = sum(p[0] for p in comp) / len(comp)
        avg_z = sum(p[2] for p in comp) / len(comp)
        clusters.append({
            "band": band_name,
            "voxels": comp,
            "centroid": (avg_x, avg_y, avg_z),
        })

    by_band = defaultdict(list)
    for cl in clusters:
        by_band[cl["band"]].append(cl)

    chunk_specs = []
    for band_name, _, _ in BANDS:
        b_clusters = by_band[band_name]
        step = 3 if band_name == "Band3" else 2

        def cell_count(cl_list):
            cells = set()
            for cl in cl_list:
                for x, y, z in cl["voxels"]:
                    cells.add((x // step, y // step, z // step))
            return len(cells)

        b_clusters.sort(key=lambda cl: (cl["centroid"][0], cl["centroid"][2], cl["centroid"][1]))

        parts = []
        cur = []
        for cl in b_clusters:
            cand = cur + [cl]
            if cur and (cell_count(cand) > 175 or (band_name == "Band3" and sum(len(c["voxels"]) for c in cand) > 1100)):
                parts.append(cur)
                cur = [cl]
            else:
                cur = cand
        if cur:
            parts.append(cur)

        for idx, cl_list in enumerate(parts):
            name = f"MapLeaves_{band_name}" if len(parts) == 1 else f"MapLeaves_{band_name}_{chr(65 + idx)}"
            voxels = []
            for cl in cl_list:
                voxels.extend(cl["voxels"])
            vset = set(voxels)

            # Face entry: [vx, vy_float, vz, d_idx, tile_id, height_blocks]
            faces = []
            pinned_points = set()  # quantized integer mm corner keys or exact grid floats (x, y, z) stored as tuple

            def mark_voxel_pins(vx: int, vy_bot: float, vz: int, h_blk: float, check_mc_y: int):
                for ddx in (-1, 0, 1):
                    for ddy in (-1, 0, 1):
                        for ddz in (-1, 0, 1):
                            if ddx == 0 and ddy == 0 and ddz == 0:
                                continue
                            if is_static_pin_blocker((vx + ddx, check_mc_y + ddy, vz + ddz)):
                                cx_opts = [vx, vx + 1] if ddx == 0 else ([vx + 1] if ddx == 1 else [vx])
                                cy_opts = [vy_bot, vy_bot + h_blk] if ddy == 0 else ([vy_bot + h_blk] if ddy == 1 else [vy_bot])
                                cz_opts = [vz, vz + 1] if ddz == 0 else ([vz + 1] if ddz == 1 else [vz])
                                for px in cx_opts:
                                    for py in cy_opts:
                                        for pz in cz_opts:
                                            pinned_points.add((round(px, 4), round(py, 4), round(pz, 4)))

            # Track min/max world vertex coords dynamically in MC blocks
            v_min = [1e9, 1e9, 1e9]
            v_max = [-1e9, -1e9, -1e9]

            def accum_bounds(vx: float, vy: float, vz: float, h_blk: float):
                v_min[0] = min(v_min[0], vx); v_max[0] = max(v_max[0], vx + 1.0)
                v_min[1] = min(v_min[1], vy); v_max[1] = max(v_max[1], vy + h_blk)
                v_min[2] = min(v_min[2], vz); v_max[2] = max(v_max[2], vz + 1.0)

            snow_caps_count = 0
            for vx, vy, vz in voxels:
                tid = SPECIES_ID[plist[grid[(vx, vy, vz)]][0]]
                mark_voxel_pins(vx, float(vy), vz, 1.0, vy)

                for d_idx, (dx, dy, dz) in enumerate(DIRS):
                    nc = (vx + dx, vy + dy, vz + dz)
                    nsid = grid.get(nc)
                    if nsid is not None:
                        nb = plist[nsid][0]
                        if nb in bpa.LEAF_NAMES or bpa.is_full_opaque_state(nb):
                            continue
                        if (dx, dy, dz) == (0, 1, 0) and nb == "minecraft:snow":
                            continue
                    faces.append([vx, float(vy), vz, d_idx, tid, 1.0])
                    accum_bounds(float(vx), float(vy), float(vz), 1.0)

                # Emit snow layer sitting directly above this leaf voxel (tile_id = 3)
                sc = (vx, vy + 1, vz)
                if sc in moving_snow_set:
                    snow_caps_count += 1
                    layers = int(plist[grid[sc]][1].get("layers", "1"))
                    h_blk = layers / 8.0
                    mark_voxel_pins(vx, float(vy + 1), vz, h_blk, vy + 1)

                    for d_idx, (dx, dy, dz) in enumerate(DIRS):
                        if (dx, dy, dz) == (0, -1, 0):
                            # Bottom rests directly on leaf top
                            continue
                        nc = (vx + dx, vy + 1 + dy, vz + dz)
                        nsid = grid.get(nc)
                        if nsid is not None:
                            nb = plist[nsid][0]
                            if bpa.is_full_opaque_state(nb):
                                continue
                            if (dx, dy, dz) != (0, 1, 0) and nb == "minecraft:snow":
                                n_layers = int(plist[nsid][1].get("layers", "1"))
                                if n_layers >= layers:
                                    continue
                        faces.append([vx, float(vy + 1), vz, d_idx, 3, h_blk])
                        accum_bounds(float(vx), float(vy + 1), float(vz), h_blk)

            # Synchronize bottom/top column pins for every snow cap so snow never shears into leaves
            for vx, vy, vz in voxels:
                sc = (vx, vy + 1, vz)
                if sc in moving_snow_set:
                    layers = int(plist[grid[sc]][1].get("layers", "1"))
                    h_blk = layers / 8.0
                    y_bot = round(float(vy + 1), 4)
                    y_top = round(float(vy + 1) + h_blk, 4)
                    for cx in (vx, vx + 1):
                        for cz in (vz, vz + 1):
                            k_bot = (round(float(cx), 4), y_bot, round(float(cz), 4))
                            k_top = (round(float(cx), 4), y_top, round(float(cz), 4))
                            if k_bot in pinned_points or k_top in pinned_points:
                                pinned_points.add(k_bot)
                                pinned_points.add(k_top)

            if not faces:
                continue

            min_rx = (v_min[0] - OX) * S
            max_rx = (v_max[0] - OX) * S
            min_ry = (v_min[1] - OY) * S
            max_ry = (v_max[1] - OY) * S
            min_rz = (v_min[2] - OZ) * S
            max_rz = (v_max[2] - OZ) * S

            center_rx = 0.5 * (min_rx + max_rx)
            center_ry = 0.5 * (min_ry + max_ry)
            center_rz = 0.5 * (min_rz + max_rz)

            cells = sorted(set((x // step, y // step, z // step) for (x, y, z) in vset))
            bones = []
            for cx, cy, cz in cells:
                sub = [(x, y, z) for (x, y, z) in vset if (x // step, y // step, z // step) == (cx, cy, cz)]
                bx = (sum(p[0] + 0.5 for p in sub) / len(sub) - OX) * S
                by = (sum(p[1] + 0.5 for p in sub) / len(sub) - OY) * S
                bz = (sum(p[2] + 0.5 for p in sub) / len(sub) - OZ) * S
                bones.append([round(bx, 4), round(by, 4), round(bz, 4)])

            pinned_list = [[px, py, pz, 1.0] for (px, py, pz) in sorted(pinned_points)]
            chunk_specs.append({
                "name": name,
                "band": band_name,
                "step": step,
                "origin_mc": [OX, OY, OZ],
                "block_studs": S,
                "world_center": [round(center_rx, 5), round(center_ry, 5), round(center_rz, 5)],
                "world_size": [round(max_rx - min_rx, 5), round(max_ry - min_ry, 5), round(max_rz - min_rz, 5)],
                "voxel_count": len(voxels),
                "snow_caps": snow_caps_count,
                "cluster_count": len(cl_list),
                "face_count": len(faces),
                "bone_count": len(bones),
                "bones_world": bones,
                "faces": faces,
                "pinned_corners": pinned_list,
            })
            print(
                f"Chunk {name:18s}: clusters={len(cl_list):2d}, leaves={len(voxels):4d}, snow={snow_caps_count:3d}, "
                f"faces={len(faces):4d}, bones={len(bones):3d}, pinned={len(pinned_list):4d}"
            )

    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(chunk_specs, f)
    print(f"Wrote {len(chunk_specs)} chunk specs -> {OUT_JSON}")


if __name__ == "__main__":
    main()

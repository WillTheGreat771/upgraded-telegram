"""
Computes trunk-pinned wind weights (0.0 near trunks/logs/static snow, 0.3->1.0 toward outer canopy)
for every LeafBone_i across all 8 Band*_MC_WeldedLeaves* chunks, plus locates snow-capped tree centers.
"""
import json
import math
import os
import sys

sys.path.insert(0, r"C:\Users\fashi\Documents\RobloxProjects\ParkourSpiral\tools")
import build_parkour_assets as bpa

LEAVES_SPEC = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch\map_leaves_voxels.json"
OUT_JSON = r"C:\Users\fashi\Documents\RobloxProjects\ParkourSpiral\tools\manifests\bone_wind_weights.json"

OX, OY, OZ = bpa.ORIGIN_MC
S = float(bpa.BLOCK_STUDS)  # 3.5


def main() -> None:
    grid, plist, _ = bpa.parse_world()
    with open(LEAVES_SPEC, "r", encoding="utf-8") as f:
        specs = json.load(f)

    leaf_set = {c for c, sid in grid.items() if plist[sid][0] in bpa.LEAF_NAMES}
    moving_snow = {
        (x, y + 1, z)
        for (x, y, z) in leaf_set
        if (x, y + 1, z) in grid and plist[grid[(x, y + 1, z)]][0] == "minecraft:snow"
    }

    static_blockers = set()
    for coord, sid in grid.items():
        if coord in leaf_set or coord in moving_snow:
            continue
        bn = plist[sid][0]
        if "log" in bn or "wood" in bn or bn in ("minecraft:snow", "minecraft:snow_block") or bpa.is_full_opaque_state(bn):
            static_blockers.add(coord)

    # Spatial hash by 4x4x4 MC block bucket for O(1) nearest static blocker lookup
    buckets: dict[tuple[int, int, int], list[tuple[int, int, int]]] = {}
    for (x, y, z) in static_blockers:
        buckets.setdefault((x >> 2, y >> 2, z >> 2), []).append((x, y, z))

    out_chunks = {}
    tree_samples = []

    for sp in specs:
        name = sp["name"]
        # Studio MeshPart name matches Band*_MC_WeldedLeaves*
        studio_name = name.replace("MapLeaves_", "")
        # MapLeaves_Band1_A -> Band1_MC_WeldedLeaves_A
        parts = studio_name.split("_")
        if len(parts) == 1:
            studio_mesh_name = f"{parts[0]}_MC_WeldedLeaves"
        else:
            studio_mesh_name = f"{parts[0]}_MC_WeldedLeaves_{parts[1]}"

        weights = {}
        pinned_count = 0
        for idx, (bx, by, bz) in enumerate(sp["bones_world"], start=1):
            mx = bx / S + OX - 0.5
            my = by / S + OY - 0.5
            mz = bz / S + OZ - 0.5
            cx, cy, cz = int(math.floor(mx)) >> 2, int(math.floor(my)) >> 2, int(math.floor(mz)) >> 2

            min_d2 = 999.0
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        for sx, sy, sz in buckets.get((cx + dx, cy + dy, cz + dz), ()):
                            # Distance from bone point (mx+0.5, my+0.5, mz+0.5) to center of blocker voxel
                            px = sx + 0.5 - (mx + 0.5)
                            py = sy + 0.5 - (my + 0.5)
                            pz = sz + 0.5 - (mz + 0.5)
                            d2 = px * px + py * py + pz * pz
                            if d2 < min_d2:
                                min_d2 = d2

            dist_blocks = math.sqrt(min_d2)
            # Strictly pin trunk/wall-adjacent bones (dist <= 1.25 blocks); smooth ramp 1.25..2.6 -> 0.30..1.0
            if dist_blocks <= 1.25:
                w = 0.0
                pinned_count += 1
            elif dist_blocks < 2.6:
                t = (dist_blocks - 1.25) / (2.6 - 1.25)
                w = round(0.30 + t * 0.70, 3)
            else:
                w = 1.0
            weights[f"LeafBone_{idx}"] = w

        out_chunks[studio_mesh_name] = weights
        print(f"{studio_mesh_name:28s}: total_bones={len(weights):3d}, pinned(w=0)={pinned_count:3d}, free(w>0)={len(weights)-pinned_count:3d}")

    # Find snow-capped tree clusters near start for inspection
    for c in sorted(moving_snow):
        rx = round((c[0] + 0.5 - OX) * S, 2)
        ry = round((c[1] + 0.5 - OY) * S, 2)
        rz = round((c[2] + 0.5 - OZ) * S, 2)
        if 40 <= ry <= 90 and len(tree_samples) < 5:
            tree_samples.append([rx, ry, rz])

    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump({"chunks": out_chunks, "sampleSnowLeaves": tree_samples}, f, indent=2)
    print("Wrote", OUT_JSON)
    print("Sample snow-capped leaf world points (low band):", tree_samples)


if __name__ == "__main__":
    main()

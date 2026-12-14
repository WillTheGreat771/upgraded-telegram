"""
Computes clean flat VoxelLadder hitbox bounds (0.35 studs deep flush against wall face,
3.5 studs wide, exact vertical height) for all 191 minecraft:ladder blocks and saves:
  tools/manifests/voxel_ladders.json
"""
import json
import os
import sys
from collections import defaultdict

sys.path.insert(0, r"C:\Users\fashi\Documents\RobloxProjects\ParkourSpiral\tools")
import build_parkour_assets as bpa

OUT_JSON = r"C:\Users\fashi\Documents\RobloxProjects\ParkourSpiral\tools\manifests\voxel_ladders.json"
OX, OY, OZ = bpa.ORIGIN_MC
S = float(bpa.BLOCK_STUDS)  # 3.5

FACING_NORMALS = {
    "north": (0.0, 0.0, -1.0),
    "south": (0.0, 0.0, 1.0),
    "west": (-1.0, 0.0, 0.0),
    "east": (1.0, 0.0, 0.0),
}


def main() -> None:
    _, _, extras = bpa.parse_world()
    ladders = extras["ladders"]
    by_col = defaultdict(list)
    for wx, wy, wz, facing in ladders:
        by_col[(wx, wz, facing)].append(wy)

    out = []
    idx = 0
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

        nx, ny, nz = FACING_NORMALS.get(facing, (0.0, 0.0, 1.0))
        for y0, y1 in runs:
            idx += 1
            h_blocks = y1 - y0 + 1
            # 0.35 studs deep (0.10 block) flush against the wall face
            if facing == "north":
                bx0, bz0, sx, sz = wx, wz + 0.90, 1.0, 0.10
            elif facing == "south":
                bx0, bz0, sx, sz = wx, wz + 0.00, 1.0, 0.10
            elif facing == "west":
                bx0, bz0, sx, sz = wx + 0.90, wz, 0.10, 1.0
            else:  # east
                bx0, bz0, sx, sz = wx + 0.00, wz, 0.10, 1.0

            cx = round((bx0 + sx * 0.5 - OX) * S, 4)
            bottom_y = round((y0 - OY) * S, 4)
            top_y = round((y1 + 1 - OY) * S, 4)
            cy = round(0.5 * (bottom_y + top_y), 4)
            cz = round((bz0 + sz * 0.5 - OZ) * S, 4)

            out.append({
                "id": f"VoxelLadder_{idx}",
                "facing": facing,
                "heightBlocks": h_blocks,
                "pos": [cx, cy, cz],
                "size": [round(sx * S, 4), round(h_blocks * S, 4), round(sz * S, 4)],
                "normal": [nx, ny, nz],
                "bottomY": bottom_y,
                "topY": top_y,
            })

    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=2)
    tall = [l for l in out if l["heightBlocks"] >= 4]
    print(f"Wrote {len(out)} VoxelLadders ({len(tall)} tall >=4 blocks) -> {OUT_JSON}")
    for l in tall[:5]:
        print("  tall sample:", l)


if __name__ == "__main__":
    main()

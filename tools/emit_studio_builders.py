"""Generates compact self-contained Luau chunks in scratch/studio_chunks/ from parkour_world_data.json."""
import json
import math
import os

DATA_PATH = r"C:\Users\fashi\Documents\FFA Game Textures\parkour_export\parkour_world_data.json"
OUT_DIR = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch\studio_chunks"
os.makedirs(OUT_DIR, exist_ok=True)

with open(DATA_PATH, "r", encoding="utf-8") as f:
    d = json.load(f)

ox, oy, oz = d["origin_mc"]
S = d["block_studs"]

# Convert [x0, y0, z0, sx, sy, sz] -> rounded world center & size: [cx, cy, cz, sx, sy, sz]
def to_world_box(b):
    x0, y0, z0, sx, sy, sz = b
    cx = round((x0 + sx * 0.5 - ox) * S, 4)
    cy = round((y0 + sy * 0.5 - oy) * S, 4)
    cz = round((z0 + sz * 0.5 - oz) * S, 4)
    return [cx, cy, cz, round(sx * S, 4), round(sy * S, 4), round(sz * S, 4)]

solid_all = [to_world_box(b) for b in d["solid_boxes"]] + [to_world_box(b) for b in d["sub_boxes"]]
ice_all = [to_world_box(b) for b in d["ice_boxes"]]
slime_all = [to_world_box(b) for b in d["slime_boxes"]]

# Ladders: [bx, y0, bz, sx, sy, sz] -> place 2xSyx2 TrussPart flush against supporting wall
trusses = []
for b in d["ladder_trusses"]:
    bx, y0, bz, sx, sy, sz = b
    wy = round((y0 + sy * 0.5 - oy) * S, 4)
    wy_size = max(2.0, round(sy * S, 4))
    frac_x = bx - math.floor(bx)
    frac_z = bz - math.floor(bz)
    if sx > sz:
        # Attached on north or south wall
        cx = round((math.floor(bx) + 0.5 - ox) * S, 4)
        if frac_z > 0.5:
            # facing north -> wall at floor(bz)+1 -> flush inside air side = wall - 1.0
            cz = round((math.floor(bz) + 1.0 - oz) * S - 1.0, 4)
        else:
            cz = round((math.floor(bz) - oz) * S + 1.0, 4)
    else:
        cz = round((math.floor(bz) + 0.5 - oz) * S, 4)
        if frac_x > 0.5:
            cx = round((math.floor(bx) + 1.0 - ox) * S - 1.0, 4)
        else:
            cx = round((math.floor(bx) - ox) * S + 1.0, 4)
    trusses.append([cx, wy, cz, 2.0, wy_size, 2.0])

def emit_part_chunk(idx: int, folder_name: str, kind: str, items: list[list[float]]):
    flat = ",".join(str(v) for row in items for v in row)
    props = ""
    if kind == "ice":
        props = 'p.CustomPhysicalProperties = PhysicalProperties.new(0.9, 0.02, 0.0, 100.0, 1.0); p:SetAttribute("Ice", true); '
    elif kind == "slime":
        props = 'p.CanTouch = true; p.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.45, 0.75, 1.0, 10.0); p:SetAttribute("SlimeBlock", true); '
    elif kind == "truss":
        props = 'p.Name = "LadderTruss"; '
    cls = "TrussPart" if kind == "truss" else "Part"
    code = f"""local root = workspace:WaitForChild("ParkourCollisions")
local chs = game:GetService("ChangeHistoryService")
local folder = root:FindFirstChild("{folder_name}")
if folder then folder:Destroy() end
folder = Instance.new("Folder")
folder.Name = "{folder_name}"
local data = {{{flat}}}
for i = 1, #data, 6 do
    local p = Instance.new("{cls}")
    p.Anchored = true
    p.Transparency = 1
    p.CanCollide = true
    p.CanQuery = true
    p.CanTouch = false
    p.CastShadow = false
    p.Material = Enum.Material.SmoothPlastic
    p.Size = Vector3.new(data[i+3], data[i+4], data[i+5])
    p.CFrame = CFrame.new(data[i], data[i+1], data[i+2])
    {props}p.Parent = folder
    if (i % 2400) == 1 then task.wait() end
end
folder.Parent = root
chs:SetWaypoint("Build collider {folder_name}")
return "{folder_name}:" .. (#data // 6)
"""
    path = os.path.join(OUT_DIR, f"chunk_{idx:02d}_{folder_name}.luau")
    with open(path, "w", encoding="utf-8") as f:
        f.write(code)
    return path, len(code)

BATCH = 2200
chunk_files = []
for start in range(0, len(solid_all), BATCH):
    cidx = len(chunk_files) + 1
    p, sz = emit_part_chunk(cidx, f"Solid_{cidx}", "solid", solid_all[start : start + BATCH])
    chunk_files.append((p, sz))

p, sz = emit_part_chunk(len(chunk_files) + 1, "Ice", "ice", ice_all)
chunk_files.append((p, sz))

p, sz = emit_part_chunk(len(chunk_files) + 1, "Slime", "slime", slime_all)
chunk_files.append((p, sz))

p, sz = emit_part_chunk(len(chunk_files) + 1, "Ladders", "truss", trusses)
chunk_files.append((p, sz))

# Emit world metadata for ParkourConfig, Checkpoints & Lights
lantern_pts = [[round((x["x"]+0.5-ox)*S,3), round((x["y"]+(0.35 if x["hanging"] else 0.25)-oy)*S,3), round((x["z"]+0.5-oz)*S,3)] for x in d["lantern_lights"]]
light_pts = [[round((x["x"]+0.5-ox)*S,3), round((x["y"]+0.5-oy)*S,3), round((x["z"]+0.5-oz)*S,3), x["level"]] for x in d["light_blocks"]]
camp_pts = [[round((x["x"]+0.5-ox)*S,3), round((x["y"]+0.45-oy)*S,3), round((x["z"]+0.5-oz)*S,3)] for x in d["campfires"]]
cps = [{"stage": c["stage"], "label": c["label"], "x": round((c["x"]+0.5-ox)*S,3), "y": round((c["y"]-oy)*S,3), "z": round((c["z"]+0.5-oz)*S,3)} for c in d["checkpoints"]]
fin = [{"x": round((p["x"]+0.5-ox)*S,3), "y": round((p["y"]-oy)*S,3), "z": round((p["z"]+0.5-oz)*S,3)} for p in d["finish_plates"]]

with open(os.path.join(OUT_DIR, "world_points.json"), "w", encoding="utf-8") as f:
    json.dump({"lanterns": lantern_pts, "lights": light_pts, "campfires": camp_pts, "checkpoints": cps, "finish_plates": fin}, f, indent=2)

print("Generated chunks:", [(os.path.basename(p), sz) for p, sz in chunk_files])
print(f"Lanterns={len(lantern_pts)}, Lights={len(light_pts)}, Campfires={len(camp_pts)}, Checkpoints={len(cps)}, Finish={len(fin)}")

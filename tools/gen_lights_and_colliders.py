"""Writes build_lights_cps.luau AND prepares Base64-compressed zlib collider streams."""
import base64
import json
import os
import zlib

OUT_DIR = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch\studio_chunks"
WP_PATH = os.path.join(OUT_DIR, "world_points.json")
WD_PATH = r"C:\Users\fashi\Documents\FFA Game Textures\parkour_export\parkour_world_data.json"

wp = json.load(open(WP_PATH, "r", encoding="utf-8"))
d = json.load(open(WD_PATH, "r", encoding="utf-8"))

l_flat = ",".join(str(x) for r in wp["lanterns"] for x in r)
lb_flat = ",".join(str(x) for r in wp["lights"] for x in r)
cf_flat = ",".join(str(x) for r in wp["campfires"] for x in r)
cp_rows = ",".join(
    f'{{{c["stage"]},{c["x"]},{c["y"]},{c["z"]},"{c["label"]}"}}'
    for c in wp["checkpoints"]
)
fin_flat = ",".join(str(x) for p in wp["finish_plates"] for x in (p["x"], p["y"], p["z"]))

luau = f'''local chs = game:GetService("ChangeHistoryService")
local lightsRoot = workspace:WaitForChild("ParkourLights")
local cpRoot = workspace:WaitForChild("ParkourCheckpoints")
for _, c in ipairs(lightsRoot:GetChildren()) do c:Destroy() end
for _, c in ipairs(cpRoot:GetChildren()) do c:Destroy() end
for _, c in ipairs(workspace:GetChildren()) do if c:IsA("SpawnLocation") then c:Destroy() end end

local sp = Instance.new("SpawnLocation")
sp.Name = "ParkourStartSpawn"
sp.Anchored = true
sp.CanCollide = false
sp.CanQuery = false
sp.Transparency = 1
sp.Duration = 0
sp.Size = Vector3.new(3.5, 1, 3.5)
sp.CFrame = CFrame.new(75.25, 46.0, -8.75) * CFrame.Angles(0, math.rad(90), 0)
sp.Parent = workspace

local lanterns = {{{l_flat}}}
for i = 1, #lanterns, 3 do
    local idx = (i + 2) // 3
    local p = Instance.new("Part")
    p.Name = "LanternLight_" .. idx
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CastShadow = false
    p.Material = Enum.Material.Neon
    p.Color = Color3.fromRGB(255, 196, 118)
    p.Transparency = 0.25
    p.Size = Vector3.new(0.68, 0.85, 0.68)
    p.CFrame = CFrame.new(lanterns[i], lanterns[i+1], lanterns[i+2])
    local pl = Instance.new("PointLight")
    pl.Color = Color3.fromRGB(255, 206, 150)
    pl.Brightness = 2.4
    pl.Range = 36
    pl.Shadows = (idx % 3 == 1)
    pl.Parent = p
    p.Parent = lightsRoot
end

local lblocks = {{{lb_flat}}}
for i = 1, #lblocks, 4 do
    local p = Instance.new("Part")
    p.Name = "PathLight_" .. ((i + 3) // 4)
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CastShadow = false
    p.Transparency = 1
    p.Size = Vector3.new(0.5, 0.5, 0.5)
    p.CFrame = CFrame.new(lblocks[i], lblocks[i+1], lblocks[i+2])
    local pl = Instance.new("PointLight")
    pl.Color = Color3.fromRGB(255, 228, 192)
    pl.Brightness = 1.65 * (lblocks[i+3] / 15)
    pl.Range = 46
    pl.Shadows = false
    pl.Parent = p
    p.Parent = lightsRoot
end

local camps = {{{cf_flat}}}
for i = 1, #camps, 3 do
    local p = Instance.new("Part")
    p.Name = "SummitCampfire_" .. ((i + 2) // 3)
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CastShadow = false
    p.Transparency = 1
    p.Size = Vector3.new(1, 1, 1)
    p.CFrame = CFrame.new(camps[i], camps[i+1], camps[i+2])
    local pl = Instance.new("PointLight")
    pl.Color = Color3.fromRGB(255, 178, 96)
    pl.Brightness = 3.2
    pl.Range = 48
    pl.Shadows = true
    pl.Parent = p
    local embers = Instance.new("ParticleEmitter")
    embers.Name = "Embers"
    embers.Color = ColorSequence.new(Color3.fromRGB(255, 220, 110), Color3.fromRGB(255, 95, 25))
    embers.LightEmission = 1
    embers.Size = NumberSequence.new(0.22, 0.04)
    embers.Rate = 10
    embers.Speed = NumberRange.new(2, 4.5)
    embers.Lifetime = NumberRange.new(1.2, 2.2)
    embers.SpreadAngle = Vector2.new(14, 14)
    embers.Parent = p
    local smoke = Instance.new("ParticleEmitter")
    smoke.Name = "Smoke"
    smoke.Color = ColorSequence.new(Color3.fromRGB(220, 225, 235))
    smoke.Transparency = NumberSequence.new({{NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.4, 0.55), NumberSequenceKeypoint.new(1, 1)}})
    smoke.Size = NumberSequence.new(0.7, 2.6)
    smoke.Rate = 5
    smoke.Speed = NumberRange.new(2.2, 3.6)
    smoke.Lifetime = NumberRange.new(3.0, 4.8)
    smoke.SpreadAngle = Vector2.new(8, 8)
    smoke.Parent = p
    p.Parent = lightsRoot
end

local cps = {{{cp_rows}}}
for _, c in ipairs(cps) do
    local p = Instance.new("Part")
    p.Name = "Checkpoint_" .. c[1]
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = true
    p.CanTouch = true
    p.CastShadow = false
    p.Material = Enum.Material.Neon
    p.Color = (c[1] == 0) and Color3.fromRGB(120, 235, 255) or Color3.fromRGB(255, 215, 70)
    p.Transparency = 0.72
    p.Size = Vector3.new(3.2, 0.45, 3.2)
    p.CFrame = CFrame.new(c[2], c[3] + 0.25, c[4])
    p:SetAttribute("Stage", c[1])
    p:SetAttribute("Label", c[5])
    p.Parent = cpRoot
end

local fins = {{{fin_flat}}}
for i = 1, #fins, 3 do
    local p = Instance.new("Part")
    p.Name = "Finish_" .. ((i + 2) // 3)
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = true
    p.CanTouch = true
    p.CastShadow = false
    p.Material = Enum.Material.Neon
    p.Color = Color3.fromRGB(95, 255, 145)
    p.Transparency = 0.65
    p.Size = Vector3.new(3.4, 0.8, 3.4)
    p.CFrame = CFrame.new(fins[i], fins[i+1] + 0.4, fins[i+2])
    p:SetAttribute("IsFinish", true)
    p.Parent = cpRoot
end

chs:SetWaypoint("Build BSL lanterns, path lights, campfires, checkpoints, finish, and spawn")
return "LIGHTS:" .. #lightsRoot:GetChildren() .. "|CPS:" .. #cpRoot:GetChildren()
'''

with open(os.path.join(OUT_DIR, "build_lights_cps.luau"), "w", encoding="utf-8") as f:
    f.write(luau)

def pack_full(lst):
    s = sorted(lst, key=lambda b: (b[1], b[2], b[0]))
    cols = [bytearray() for _ in range(6)]
    px = py = pz = 0
    for x, y, z, sx, sy, sz in s:
        for i, v in enumerate(((x - px) & 255, (y - py) & 255, (z - pz) & 255, sx, sy, sz)):
            cols[i].append(v)
        px, py, pz = x, y, z
    return b"".join(cols)

def pack_sub(lst):
    s = sorted(lst, key=lambda b: (round(b[1] * 16), round(b[2] * 16), round(b[0] * 16)))
    cols = [bytearray() for _ in range(12)]
    px = py = pz = 0
    for b in s:
        x, y, z, sx, sy, sz = [round(v * 16) for v in b]
        dx, dy, dz = (x - px) & 65535, (y - py) & 65535, (z - pz) & 65535
        vals = [dx >> 8, dx & 255, dy >> 8, dy & 255, dz >> 8, dz & 255, sx >> 8, sx & 255, sy >> 8, sy & 255, sz >> 8, sz & 255]
        for ci, val in enumerate(vals):
            cols[ci].append(val)
        px, py, pz = x, y, z
    return b"".join(cols)

sol_p = [b for b in d["solid_boxes"] if b[1] < 136]
sub_p = [b for b in d["sub_boxes"] if b[1] < 136]
ice_p = d["ice_boxes"]

for tag, fn, lst in [("solid_playable", pack_full, sol_p), ("sub_playable", pack_sub, sub_p), ("ice", pack_full, ice_p)]:
    raw = fn(lst)
    def_bytes = zlib.compress(raw, 9)[2:-4]
    b64 = base64.b64encode(def_bytes).decode("ascii")
    with open(os.path.join(OUT_DIR, f"{tag}.b64"), "w", encoding="utf-8") as f:
        f.write(b64)
    print(f"{tag}: count={len(lst)}, raw={len(raw)}, deflate={len(def_bytes)}, b64={len(b64)}, crc={zlib.crc32(raw):#x}")

print("build_lights_cps.luau bytes:", len(luau))

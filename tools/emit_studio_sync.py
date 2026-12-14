r"""Emits compact Studio Edit-time Luau sync scripts from src/ and tools/manifests/."""
import json
import os

PROJ = r"C:\Users\fashi\Documents\RobloxProjects\ParkourSpiral"
OUT = r"C:\Users\fashi\.gemini\antigravity\brain\f8e85607-2b06-47bf-846f-3668cb634325\scratch\studio_sync"
os.makedirs(OUT, exist_ok=True)


def luau_long_str(s: str) -> str:
    eq = "====="
    while f"]{eq}]" in s:
        eq += "="
    return f"[{eq}[\n{s}]{eq}]" if s.startswith("[") else f"[{eq}[{s}]{eq}]"


def build_world_fixes_luau() -> str:
    bw = json.load(open(os.path.join(PROJ, "tools", "manifests", "bone_wind_weights.json"), "r", encoding="utf-8"))
    lads = json.load(open(os.path.join(PROJ, "tools", "manifests", "voxel_ladders.json"), "r", encoding="utf-8"))

    chunks = bw["chunks"]
    bw_entries = []
    for cname, bdict in chunks.items():
        # Compact list: [chunkName] = { b1 = w1, ... }
        # Since keys are LeafBone_1..LeafBone_N, store array of weights in index order 1..N
        n = len(bdict)
        arr = [str(bdict[f"LeafBone_{i}"]) for i in range(1, n + 1)]
        bw_entries.append(f'\t["{cname}"] = {{{",".join(arr)}}}')

    lad_entries = []
    for l in lads:
        p, sz, n = l["pos"], l["size"], l["normal"]
        lad_entries.append(
            f'\t{{"{l["id"]}", {p[0]}, {p[1]}, {p[2]}, {sz[0]}, {sz[1]}, {sz[2]}, {n[0]}, {n[1]}, {n[2]}, {l["bottomY"]}, {l["topY"]}}}'
        )

    return f'''local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ATLAS_HERO_COLOR = "rbxassetid://71640942309102"
local ATLAS_HERO_ROUGH = "rbxassetid://135151507123187"
local ICE_CLEAN_COLOR  = "rbxassetid://106512767793284"
local ICE_CLEAN_ROUGH  = "rbxassetid://75131154983385"
local TREE_COLOR       = "rbxassetid://87468249523513"
local TREE_ROUGH       = "rbxassetid://87200484308684"

local pk = workspace:WaitForChild("ChristmasParkour")
local updatedSA = 0
local updatedBones = 0

local function ensureSA(mp: MeshPart, colorMap: string, roughMap: string, alphaMode: Enum.AlphaMode)
	local sa = mp:FindFirstChildOfClass("SurfaceAppearance")
	if not sa then
		sa = Instance.new("SurfaceAppearance")
		sa.Parent = mp
	end
	mp.TextureID = ""
	mp.Material = Enum.Material.SmoothPlastic
	mp.Transparency = 0
	sa.ColorMap = colorMap
	sa.RoughnessMap = roughMap
	sa.AlphaMode = alphaMode
	updatedSA += 1
end

for _, d in ipairs(pk:GetDescendants()) do
	if d:IsA("MeshPart") then
		if string.find(d.Name, "_MC_OpaqueHero_", 1, true) or string.find(d.Name, "_MC_GlossIce_", 1, true) then
			ensureSA(d, ATLAS_HERO_COLOR, ATLAS_HERO_ROUGH, Enum.AlphaMode.Overlay)
		elseif string.find(d.Name, "_MC_Ice_", 1, true) then
			ensureSA(d, ICE_CLEAN_COLOR, ICE_CLEAN_ROUGH, Enum.AlphaMode.Transparency)
		elseif string.find(d.Name, "_MC_WeldedLeaves", 1, true) then
			local sa = d:FindFirstChildOfClass("SurfaceAppearance")
			if sa then
				sa.ColorMap = TREE_COLOR
				sa.RoughnessMap = TREE_ROUGH
				sa.AlphaMode = Enum.AlphaMode.Transparency
			end
			d.DoubleSided = true
			d.Material = Enum.Material.SmoothPlastic
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			updatedSA += 1
		end
	end
end

local weightsByChunk = {{
{",\n".join(bw_entries)}
}}

for _, d in ipairs(pk:GetDescendants()) do
	if d:IsA("MeshPart") and weightsByChunk[d.Name] then
		local wArr = weightsByChunk[d.Name]
		for _, b in ipairs(d:GetDescendants()) do
			if b:IsA("Bone") and string.sub(b.Name, 1, 9) == "LeafBone_" then
				local idx = tonumber(string.sub(b.Name, 10))
				if idx and wArr[idx] ~= nil then
					b:SetAttribute("WindWeight", wArr[idx])
					updatedBones += 1
				end
			end
		end
	end
end

-- Replace TrussParts with flat 0.35-stud VoxelLadder zones
local colRoot = workspace:WaitForChild("ParkourCollisions")
local ladFolder = colRoot:FindFirstChild("Ladders")
if not ladFolder then
	ladFolder = Instance.new("Folder")
	ladFolder.Name = "Ladders"
	ladFolder.Parent = colRoot
end
for _, ch in ipairs(ladFolder:GetChildren()) do
	ch:Destroy()
end
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("TrussPart") then
		d:Destroy()
	end
end

local ladDefs = {{
{",\n".join(lad_entries)}
}}

for _, row in ipairs(ladDefs) do
	local p = Instance.new("Part")
	p.Name = row[1]
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = true
	p.CanTouch = true
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(row[5], row[6], row[7])
	p.CFrame = CFrame.new(row[2], row[3], row[4])
	p:SetAttribute("ClimbNormal", Vector3.new(row[8], row[9], row[10]))
	p:SetAttribute("WallNormalX", row[8])
	p:SetAttribute("WallNormalZ", row[10])
	p:SetAttribute("LadderBottomY", row[11])
	p:SetAttribute("LadderTopY", row[12])
	CollectionService:AddTag(p, "VoxelLadder")
	p.Parent = ladFolder
end

ChangeHistoryService:SetWaypoint("Apply calibrated PBR textures, bone WindWeights, and VoxelLadders")
return string.format("SA=%d Bones=%d Ladders=%d", updatedSA, updatedBones, #ladDefs)
'''


def build_script_sync_luau(entries: list[tuple[str, str, str, str]]) -> str:
    lines = ['local chs = game:GetService("ChangeHistoryService")', 'local synced = {}']
    for svc_expr, name, cls_name, rel_path in entries:
        src = open(os.path.join(PROJ, rel_path), "r", encoding="utf-8").read()
        lines.append(f'''do
	local parent = {svc_expr}
	local inst = parent:FindFirstChild("{name}")
	if inst and inst.ClassName ~= "{cls_name}" then
		inst:Destroy()
		inst = nil
	end
	if not inst then
		inst = Instance.new("{cls_name}")
		inst.Name = "{name}"
		inst.Parent = parent
	end
	(inst :: any).Source = {luau_long_str(src)}
	table.insert(synced, "{name}")
end''')
    lines.append('chs:SetWaypoint("Sync Rojo scripts to Studio")')
    lines.append('return "SYNCED:" .. table.concat(synced, ",")')
    return "\n".join(lines)


def main() -> None:
    wf = build_world_fixes_luau()
    open(os.path.join(OUT, "sync_world_fixes.luau"), "w", encoding="utf-8").write(wf)

    sp = game_sp = 'game:GetService("StarterPlayer")'
    part1 = build_script_sync_luau([
        ('game:GetService("ReplicatedStorage")', "AssetIds", "ModuleScript", r"src\shared\AssetIds.luau"),
        ('game:GetService("ReplicatedStorage")', "BSLLightingSetup", "ModuleScript", r"src\shared\BSLLightingSetup.luau"),
        ('game:GetService("ReplicatedStorage")', "ParkourConfig", "ModuleScript", r"src\shared\ParkourConfig.luau"),
        ('game:GetService("ReplicatedStorage")', "ParkourToolBuilder", "ModuleScript", r"src\shared\ParkourToolBuilder.luau"),
        ('game:GetService("ReplicatedStorage")', "AutoTestConfig", "ModuleScript", r"src\shared\AutoTestConfig.luau"),
        ('game:GetService("ServerScriptService")', "AutoTestRunner", "Script", r"src\server\AutoTestRunner.server.luau"),
        ('game:GetService("StarterPlayer"):WaitForChild("StarterCharacterScripts")', "ParkourAnimate", "LocalScript", r"src\character\ParkourAnimate.client.luau"),
    ])
    open(os.path.join(OUT, "sync_scripts_part1.luau"), "w", encoding="utf-8").write(part1)

    part2 = build_script_sync_luau([
        ('game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")', "LeafWindController", "LocalScript", r"src\client\LeafWindController.client.luau"),
        ('game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")', "LadderController", "LocalScript", r"src\client\LadderController.client.luau"),
        ('game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")', "ParkourClient", "LocalScript", r"src\client\ParkourClient.client.luau"),
        ('game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")', "AutoTestClient", "LocalScript", r"src\client\AutoTestClient.client.luau"),
    ])
    open(os.path.join(OUT, "sync_scripts_part2.luau"), "w", encoding="utf-8").write(part2)

    for fn in ("sync_world_fixes.luau", "sync_scripts_part1.luau", "sync_scripts_part2.luau"):
        print(fn, os.path.getsize(os.path.join(OUT, fn)), "bytes")


if __name__ == "__main__":
    main()

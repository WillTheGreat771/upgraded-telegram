--!strict
-- Server Automated QA Harness (Test 1: Workspace Asset, Texture, Snow Albedo, and Ladder Audit)
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoTestConfig = require(ReplicatedStorage:WaitForChild("AutoTestConfig"))
if not AutoTestConfig.ENABLED then
	return
end

local AssetIds = require(ReplicatedStorage:WaitForChild("AssetIds"))
local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))
local BLOCK_SIZE = AutoTestConfig.BLOCK_SIZE or (ParkourConfig.BLOCK_STUDS or 3.5)

task.wait(0.8)

local failures: { string } = {}
local checkedMeshes = 0
local checkedTextures = 0
local checkedSA = 0

local function flag(msg: string)
	if #failures < 25 then
		table.insert(failures, msg)
	end
end

local function isSuspiciousAsset(id: string): boolean
	if id == "" or id == "rbxassetid://0" or id == "0" then
		return true
	end
	local lower = string.lower(id)
	if string.find(lower, "checker", 1, true) then
		return true
	end
	return false
end

-- Verify all AssetIds entries are populated & non-placeholder
for catName, catTbl in pairs(AssetIds :: { [string]: { [string]: string } }) do
	if type(catTbl) == "table" then
		for k, v in pairs(catTbl) do
			if type(v) == "string" and isSuspiciousAsset(v) then
				flag("Invalid AssetIds." .. catName .. "." .. k .. " = " .. v)
			end
		end
	end
end

local pk = workspace:FindFirstChild("ChristmasParkour")
if not pk then
	flag("Workspace.ChristmasParkour folder missing")
else
	for _, d in ipairs(pk:GetDescendants()) do
		if d:IsA("MeshPart") then
			checkedMeshes += 1
			local sa = d:FindFirstChildOfClass("SurfaceAppearance")
			if sa then
				checkedSA += 1
				-- ColorMap/AlphaMode are Plugin-capability locked at runtime; inspect safely via pcall
				local okC, cm = pcall(function() return (sa :: any).ColorMap end)
				if okC and type(cm) == "string" and isSuspiciousAsset(cm) then
					flag("Invalid ColorMap on " .. d.Name .. ": " .. cm)
				end
				if string.find(d.Name, "WeldedLeaves", 1, true) then
					if not d.DoubleSided then
						flag("Expected DoubleSided=true on " .. d.Name)
					end
					if d.CanCollide or d.CanQuery or d.CanTouch then
						flag("Expected non-colliding foliage on " .. d.Name)
					end
				end
			elseif d.TextureID ~= "" then
				if isSuspiciousAsset(d.TextureID) then
					flag("Invalid TextureID on " .. d.Name .. ": " .. d.TextureID)
				end
			else
				flag("MeshPart has neither SurfaceAppearance nor TextureID: " .. d.Name)
			end
		elseif d:IsA("Texture") then
			checkedTextures += 1
			if isSuspiciousAsset(d.Texture) then
				flag("Invalid Texture on " .. d:GetFullName())
			end
			if math.abs(d.StudsPerTileU - BLOCK_SIZE) > 0.05 or math.abs(d.StudsPerTileV - BLOCK_SIZE) > 0.05 then
				flag(string.format("Tile scale mismatch on %s (U=%.2f V=%.2f)", d.Name, d.StudsPerTileU, d.StudsPerTileV))
			end
			if d.ResampleMode ~= Enum.ResamplerMode.Pixelated then
				flag("Texture ResampleMode not Pixelated on " .. d.Name)
			end
		elseif d:IsA("Decal") then
			checkedTextures += 1
			if isSuspiciousAsset(d.Texture) then
				flag("Invalid Decal on " .. d:GetFullName())
			end
			if d.ResampleMode ~= Enum.ResamplerMode.Pixelated then
				flag("Decal ResampleMode not Pixelated on " .. d.Name)
			end
		end
	end
end

local trussCount = 0
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("TrussPart") then
		trussCount += 1
	end
end
if trussCount > 0 then
	flag("Found " .. trussCount .. " TrussPart(s) still in Workspace")
end

local voxelLadders = CollectionService:GetTagged("VoxelLadder")
if #voxelLadders < 50 then
	flag("Expected >= 50 VoxelLadder parts, found " .. #voxelLadders)
end
for _, lad in ipairs(voxelLadders) do
	if not lad:IsA("BasePart") or lad.CanCollide or lad.Transparency ~= 1 then
		flag("Invalid VoxelLadder properties on " .. lad:GetFullName())
		break
	end
end

local snowDef = ParkourConfig.ITEMS and ParkourConfig.ITEMS.snow_block
if snowDef then
	local r = math.round(snowDef.color.R * 255)
	local g = math.round(snowDef.color.G * 255)
	local b = math.round(snowDef.color.B * 255)
	if r > 245 or g > 245 or b > 245 then
		flag(string.format("Snow item albedo too bright: (%d,%d,%d)", r, g, b))
	end
end

if #failures == 0 then
	print(string.format("[AUTOTEST PASS] Test1: Asset/Texture/Ladder audit clean (meshes=%d, sa=%d, tex=%d, voxelLadders=%d)", checkedMeshes, checkedSA, checkedTextures, #voxelLadders))
else
	warn(string.format("[AUTOTEST FAIL] Test1: %d issue(s): %s", #failures, table.concat(failures, " | ")))
end

--!strict
-- Client-Side Subtle Trunk-Pinned World-Space Wind Controller (BSL v10.1.9)
-- Horizontal sway: 0.04-0.07 studs max; Vertical flutter: 0.015-0.025 studs max.
-- Trunk/log/static-adjacent bones carry WindWeight = 0.0 so canopies never detach or clip.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))

local player = Players.LocalPlayer
local BLOCK_STUDS = ParkourConfig.BLOCK_STUDS or 3.5

local ANIM_SPEED = 1.05
local LEAF_DENSITY = 0.28
local MAX_H_AMP = 0.058 -- within 0.04-0.07 studs
local MAX_V_AMP = 0.020 -- within 0.015-0.025 studs
local CULL_DIST = 140
local CULL_DIST_SQ = CULL_DIST * CULL_DIST

local function calcContinuousBSLWave(bx: number, by: number, bz: number, timeSec: number, hAmp: number, vAmp: number): CFrame
	if hAmp <= 0.0001 and vAmp <= 0.0001 then
		return CFrame.identity
	end
	local pX = bx * LEAF_DENSITY + timeSec * 1.15
	local pY = by * LEAF_DENSITY + timeSec * 0.92
	local pZ = bz * LEAF_DENSITY + timeSec * 1.04
	local gust = 0.78 + 0.22 * math.sin(timeSec * 0.43 + bx * 0.08 + bz * 0.08)

	local wx = (math.sin(pY * 1.7 + pZ * 1.3) * 0.65 + math.cos(pZ * 2.9 - pX * 0.8) * 0.35) * hAmp * gust
	local wy = (math.sin(pX * 1.4 + pZ * 1.9 + 0.85) * 0.55 + math.sin(pY * 2.3 + pZ * 1.1) * 0.45) * vAmp * gust
	local wz = (math.cos(pX * 1.6 + pY * 1.5 + 1.7) * 0.65 + math.sin(pY * 2.7 - pZ * 0.9) * 0.35) * hAmp * gust
	return CFrame.new(wx, wy, wz)
end

type BoneNode = {
	bone: Bone,
	pos: Vector3,
	bx: number,
	by: number,
	bz: number,
	windWeight: number,
	wasActive: boolean,
}

type CanopyEntry = {
	model: Instance,
	center: Vector3,
	radius: number,
	bones: { BoneNode },
	wasActive: boolean,
}

local canopies: { [Instance]: CanopyEntry } = {}
local bandBones: { { bone: Bone, phaseOffset: number } } = {}
local bandBoneSet: { [Bone]: boolean } = {}

local function registerCanopy(inst: Instance)
	if canopies[inst] then return end
	local bones: { BoneNode } = {}
	local sumPos = Vector3.zero
	if inst:IsA("MeshPart") then
		inst.CanCollide = false
		inst.CanQuery = false
		inst.CanTouch = false
	end
	for _, desc in ipairs(inst:GetDescendants()) do
		if desc:IsA("Bone") and string.sub(desc.Name, 1, 9) == "LeafBone_" then
			local wp = desc.WorldPosition
			sumPos += wp
			local wAttr = desc:GetAttribute("WindWeight")
			local ww = if typeof(wAttr) == "number" then math.clamp(wAttr, 0, 1) else 1.0
			if ww == 0 then
				desc.Transform = CFrame.identity
			end
			table.insert(bones, {
				bone = desc,
				pos = wp,
				bx = wp.X / BLOCK_STUDS,
				by = wp.Y / BLOCK_STUDS,
				bz = wp.Z / BLOCK_STUDS,
				windWeight = ww,
				wasActive = true,
			})
		elseif desc:IsA("MeshPart") then
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
		end
	end
	if #bones == 0 then return end
	local center = sumPos / #bones
	local maxR = 0
	for _, node in ipairs(bones) do
		local d = (node.pos - center).Magnitude
		if d > maxR then maxR = d end
	end
	canopies[inst] = {
		model = inst,
		center = center,
		radius = maxR,
		bones = bones,
		wasActive = true,
	}
end

local function unregisterCanopy(inst: Instance)
	canopies[inst] = nil
end

local function registerBandBone(desc: Instance)
	if desc:IsA("Bone") and string.sub(desc.Name, 1, 10) == "WindPhase_" and not bandBoneSet[desc] then
		bandBoneSet[desc] = true
		local pNum = tonumber(string.sub(desc.Name, 11)) or 1
		table.insert(bandBones, {
			bone = desc,
			phaseOffset = pNum * 1.45,
		})
	end
end

for _, inst in ipairs(CollectionService:GetTagged("BSLWavingCanopy")) do
	registerCanopy(inst)
end
CollectionService:GetInstanceAddedSignal("BSLWavingCanopy"):Connect(registerCanopy)
CollectionService:GetInstanceRemovedSignal("BSLWavingCanopy"):Connect(unregisterCanopy)

local pkFolder = workspace:FindFirstChild("ChristmasParkour")
if pkFolder then
	for _, desc in ipairs(pkFolder:GetDescendants()) do
		registerBandBone(desc)
	end
	pkFolder.DescendantAdded:Connect(registerBandBone)
end

local windAccum = 0

RunService.Heartbeat:Connect(function(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then return end

	local quality01 = (player:GetAttribute("GraphicsQuality") :: number?)
	if quality01 == nil then quality01 = 1.0 end

	local stepInterval = (quality01 >= 0.40) and (1 / 30) or (1 / 20)
	windAccum += dt
	if windAccum < stepInterval then return end
	windAccum = 0

	local camPos = cam.CFrame.Position
	local timeSec = (os.clock() % 3600) * ANIM_SPEED
	local qScale = 0.55 + 0.45 * quality01
	local hAmp = MAX_H_AMP * qScale
	local vAmp = MAX_V_AMP * qScale

	-- 1. Welded Skinned 3-Species Leaves + Snow Caps (trunk-pinned, 140-stud cull)
	for _, entry in pairs(canopies) do
		local dVec = entry.center - camPos
		local dSq = dVec.X * dVec.X + dVec.Y * dVec.Y + dVec.Z * dVec.Z
		local broadLim = CULL_DIST + entry.radius
		if dSq <= broadLim * broadLim then
			entry.wasActive = true
			for _, node in ipairs(entry.bones) do
				if node.windWeight <= 0.001 then
					if node.wasActive then
						node.wasActive = false
						node.bone.Transform = CFrame.identity
					end
				else
					local bVec = node.pos - camPos
					local bSq = bVec.X * bVec.X + bVec.Y * bVec.Y + bVec.Z * bVec.Z
					if bSq <= CULL_DIST_SQ then
						node.wasActive = true
						node.bone.Transform = calcContinuousBSLWave(
							node.bx,
							node.by,
							node.bz,
							timeSec,
							hAmp * node.windWeight,
							vAmp * node.windWeight
						)
					elseif node.wasActive then
						node.wasActive = false
						node.bone.Transform = CFrame.identity
					end
				end
			end
		elseif entry.wasActive then
			entry.wasActive = false
			for _, node in ipairs(entry.bones) do
				if node.wasActive then
					node.wasActive = false
					node.bone.Transform = CFrame.identity
				end
			end
		end
	end

	-- 2. Original Map Plant Bones (WindPhase_1..8, gentle bottom-pinned sway)
	if #bandBones > 0 then
		local plantH = 0.042 * qScale
		local plantV = 0.012 * qScale
		for _, b in ipairs(bandBones) do
			b.bone.Transform = calcContinuousBSLWave(b.phaseOffset, b.phaseOffset * 0.5, -b.phaseOffset * 0.7, timeSec * 1.15, plantH, plantV)
		end
	end
end)

--!strict
-- Client-Side Continuous Never-Stopping World-Space Wind Controller
-- Continuous multi-harmonic BSL wave with smooth gust envelope + 30Hz bone throttle + 135-stud cull
-- Animates all welded 3-species leaf+snow canopies (BSLWavingCanopy) and original map plants (WindPhase_*).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))

local player = Players.LocalPlayer
local BLOCK_STUDS = ParkourConfig.BLOCK_STUDS or 3.5

local ANIM_SPEED = 1.10
local LEAF_DENSITY = 0.25
local MAX_AMP_STUDS = 0.22 -- smooth continuous BSL amplitude (scaled down gracefully with quality, never stalls)
local CULL_DIST_SQ = 135 * 135

local function calcContinuousBSLWave(bx: number, by: number, bz: number, timeSec: number, ampStuds: number): CFrame
	local pX = bx * LEAF_DENSITY + timeSec * 1.15
	local pY = by * LEAF_DENSITY + timeSec * 0.92
	local pZ = bz * LEAF_DENSITY + timeSec * 1.04
	local gust = 0.78 + 0.22 * math.sin(timeSec * 0.43 + bx * 0.08 + bz * 0.08)

	local wx = (math.sin(pY * 1.7 + pZ * 1.3) * 0.65 + math.cos(pZ * 2.9 - pX * 0.8) * 0.35) * ampStuds * gust
	local wy = (math.sin(pX * 1.4 + pZ * 1.9 + 0.85) * 0.55 + math.sin(pY * 2.3 + pZ * 1.1) * 0.45) * ampStuds * 0.82 * gust
	local wz = (math.cos(pX * 1.6 + pY * 1.5 + 1.7) * 0.65 + math.sin(pY * 2.7 - pZ * 0.9) * 0.35) * ampStuds * gust
	return CFrame.new(wx, wy, wz)
end

type BoneNode = {
	bone: Bone,
	pos: Vector3,
	bx: number,
	by: number,
	bz: number,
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
			table.insert(bones, {
				bone = desc,
				pos = wp,
				bx = wp.X / BLOCK_STUDS,
				by = wp.Y / BLOCK_STUDS,
				bz = wp.Z / BLOCK_STUDS,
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
	local ampStuds = MAX_AMP_STUDS * (0.45 + 0.55 * quality01)

	-- 1. Welded Skinned 3-Species Leaves + Snow Caps (per-bone 135-stud cull, never stops)
	for _, entry in pairs(canopies) do
		local dVec = entry.center - camPos
		local dSq = dVec.X * dVec.X + dVec.Y * dVec.Y + dVec.Z * dVec.Z
		local broadLim = 135 + entry.radius
		if dSq <= broadLim * broadLim then
			entry.wasActive = true
			for _, node in ipairs(entry.bones) do
				local bVec = node.pos - camPos
				local bSq = bVec.X * bVec.X + bVec.Y * bVec.Y + bVec.Z * bVec.Z
				if bSq <= CULL_DIST_SQ then
					node.wasActive = true
					node.bone.Transform = calcContinuousBSLWave(node.bx, node.by, node.bz, timeSec, ampStuds)
				elseif node.wasActive then
					node.wasActive = false
					node.bone.Transform = CFrame.identity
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

	-- 2. Original Map Plant Bones (WindPhase_1..8, continuous gentle sway)
	if #bandBones > 0 then
		local plantAmp = ampStuds * 0.72
		for _, b in ipairs(bandBones) do
			b.bone.Transform = calcContinuousBSLWave(b.phaseOffset, b.phaseOffset * 0.5, -b.phaseOffset * 0.7, timeSec * 1.15, plantAmp)
		end
	end
end)

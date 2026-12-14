--!strict
-- Client-Side Lively Randomized BSL + Organic Rustle Wind Controller
-- Reverted trunk-freeze damping & increased amplitude above the 0.22 baseline (0.29 H / 0.13 V)
-- with randomized per-bone frequencies, phases, Perlin noise drift, and gust variation.
-- Snow caps inside the rebuilt FBX chunks inherit identical bone weights as leaf tops beneath them.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))

local player = Players.LocalPlayer
local BLOCK_STUDS = ParkourConfig.BLOCK_STUDS or 3.5

local ANIM_SPEED = 1.25
local LEAF_DENSITY = 0.25
local MAX_H_AMP = 0.29 -- slightly livelier than original 0.22 baseline
local MAX_V_AMP = 0.13
local CULL_DIST = 150
local CULL_DIST_SQ = CULL_DIST * CULL_DIST

local rng = Random.new()

local function calcRandomBSLWave(
	bx: number,
	by: number,
	bz: number,
	timeSec: number,
	hAmp: number,
	vAmp: number,
	fX: number,
	fY: number,
	fZ: number,
	phiX: number,
	phiY: number,
	phiZ: number,
	gustFreq: number,
	gustPhase: number,
	ampScale: number,
	seed: number
): CFrame
	-- Coherent macro breeze (45%) + randomized non-repeating Perlin/harmonic rustle (55%)
	local pX = bx * LEAF_DENSITY + timeSec * 1.18
	local pY = by * LEAF_DENSITY + timeSec * 0.94
	local pZ = bz * LEAF_DENSITY + timeSec * 1.07

	local macroX = math.sin(pY * 1.7 + pZ * 1.3) * 0.65 + math.cos(pZ * 2.7 - pX * 0.8) * 0.35
	local macroY = math.sin(pX * 1.4 + pZ * 1.9 + 0.85) * 0.55 + math.sin(pY * 2.3 + pZ * 1.1) * 0.45
	local macroZ = math.cos(pX * 1.6 + pY * 1.5 + 1.7) * 0.65 + math.sin(pY * 2.5 - pZ * 0.9) * 0.35

	local nX = math.noise(timeSec * 0.72 * fX, seed * 0.37, phiX) * 1.65
	local nY = math.noise(seed * 0.53, timeSec * 0.68 * fY, phiY) * 1.65
	local nZ = math.noise(phiZ, seed * 0.41, timeSec * 0.74 * fZ) * 1.65

	local randX = math.sin(timeSec * 1.45 * fX + phiX) * 0.55 + math.cos(timeSec * 2.35 * fZ + phiY) * 0.25 + nX * 0.60
	local randY = math.sin(timeSec * 1.32 * fY + phiY) * 0.55 + math.sin(timeSec * 2.15 * fX + phiZ) * 0.25 + nY * 0.60
	local randZ = math.cos(timeSec * 1.40 * fZ + phiZ) * 0.55 + math.sin(timeSec * 2.25 * fY + phiX) * 0.25 + nZ * 0.60

	local gust = (0.68 + 0.32 * math.sin(timeSec * 0.46 + bx * 0.08 + bz * 0.08))
		* (0.72 + 0.28 * math.sin(timeSec * gustFreq + gustPhase))
	local scaleH = hAmp * ampScale * gust
	local scaleV = vAmp * ampScale * gust

	local wx = (macroX * 0.45 + randX * 0.55) * scaleH
	local wy = (macroY * 0.45 + randY * 0.55) * scaleV
	local wz = (macroZ * 0.45 + randZ * 0.55) * scaleH
	return CFrame.new(wx, wy, wz)
end

type BoneNode = {
	bone: Bone,
	pos: Vector3,
	bx: number,
	by: number,
	bz: number,
	fX: number,
	fY: number,
	fZ: number,
	phiX: number,
	phiY: number,
	phiZ: number,
	gustFreq: number,
	gustPhase: number,
	ampScale: number,
	seed: number,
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
local bandBones: {
	{
		bone: Bone,
		phaseOffset: number,
		fX: number,
		fY: number,
		fZ: number,
		phiX: number,
		phiY: number,
		phiZ: number,
		gustFreq: number,
		gustPhase: number,
		ampScale: number,
		seed: number,
	}
} = {}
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
				fX = rng:NextNumber(0.68, 1.52),
				fY = rng:NextNumber(0.68, 1.52),
				fZ = rng:NextNumber(0.68, 1.52),
				phiX = rng:NextNumber(0, math.pi * 2),
				phiY = rng:NextNumber(0, math.pi * 2),
				phiZ = rng:NextNumber(0, math.pi * 2),
				gustFreq = rng:NextNumber(0.24, 0.74),
				gustPhase = rng:NextNumber(0, math.pi * 2),
				ampScale = rng:NextNumber(0.75, 1.28),
				seed = rng:NextNumber(1, 500),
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
			fX = rng:NextNumber(0.70, 1.45),
			fY = rng:NextNumber(0.70, 1.45),
			fZ = rng:NextNumber(0.70, 1.45),
			phiX = rng:NextNumber(0, math.pi * 2),
			phiY = rng:NextNumber(0, math.pi * 2),
			phiZ = rng:NextNumber(0, math.pi * 2),
			gustFreq = rng:NextNumber(0.25, 0.70),
			gustPhase = rng:NextNumber(0, math.pi * 2),
			ampScale = rng:NextNumber(0.80, 1.25),
			seed = rng:NextNumber(1, 500),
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

	local stepInterval = (quality01 >= 0.40) and (1 / 45) or (1 / 25)
	windAccum += dt
	if windAccum < stepInterval then return end
	windAccum = 0

	local camPos = cam.CFrame.Position
	local timeSec = (os.clock() % 3600) * ANIM_SPEED
	local qScale = 0.50 + 0.50 * quality01
	local hAmp = MAX_H_AMP * qScale
	local vAmp = MAX_V_AMP * qScale

	-- 1. Welded Skinned 3-Species Leaves + Snow Caps (lively randomized motion, snow locked via vertex weights)
	for _, entry in pairs(canopies) do
		local dVec = entry.center - camPos
		local dSq = dVec.X * dVec.X + dVec.Y * dVec.Y + dVec.Z * dVec.Z
		local broadLim = CULL_DIST + entry.radius
		if dSq <= broadLim * broadLim then
			entry.wasActive = true
			for _, node in ipairs(entry.bones) do
				local bVec = node.pos - camPos
				local bSq = bVec.X * bVec.X + bVec.Y * bVec.Y + bVec.Z * bVec.Z
				if bSq <= CULL_DIST_SQ then
					node.wasActive = true
					node.bone.Transform = calcRandomBSLWave(
						node.bx, node.by, node.bz,
						timeSec, hAmp, vAmp,
						node.fX, node.fY, node.fZ,
						node.phiX, node.phiY, node.phiZ,
						node.gustFreq, node.gustPhase, node.ampScale, node.seed
					)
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

	-- 2. Original Map Plant Bones (WindPhase_1..8, lively randomized sway)
	if #bandBones > 0 then
		local plantH = 0.16 * qScale
		local plantV = 0.05 * qScale
		for _, b in ipairs(bandBones) do
			b.bone.Transform = calcRandomBSLWave(
				b.phaseOffset, b.phaseOffset * 0.5, -b.phaseOffset * 0.7,
				timeSec * 1.15, plantH, plantV,
				b.fX, b.fY, b.fZ,
				b.phiX, b.phiY, b.phiZ,
				b.gustFreq, b.gustPhase, b.ampScale, b.seed
			)
		end
	end
end)

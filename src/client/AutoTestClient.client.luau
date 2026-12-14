--!strict
-- Client Automated QA Harness (Test 2: Tree & Snow-Sync + BSL Lighting, Test 3: Ladder Climb & Top Mantle)
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AutoTestConfig = require(ReplicatedStorage:WaitForChild("AutoTestConfig"))
if not AutoTestConfig.ENABLED then
	return
end

local player = Players.LocalPlayer

local function runTests()
	local char = player.Character or player.CharacterAdded:Wait()
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local hrp = char:WaitForChild("HumanoidRootPart") :: BasePart

	-- Wait for ParkourClient shader + LeafWindController initialization
	task.wait(2.2)

	-- === BSL Lighting Calibration Check ===
	local lightFails: { string } = {}
	if Lighting.Brightness < 1.85 or Lighting.Brightness > 2.10 then
		table.insert(lightFails, string.format("Brightness=%.2f out of [1.85,2.10]", Lighting.Brightness))
	end
	if Lighting.EnvironmentSpecularScale > 0.35 then
		table.insert(lightFails, string.format("EnvSpecularScale=%.2f > 0.35", Lighting.EnvironmentSpecularScale))
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if not bloom or bloom.Threshold < 1.85 then
		table.insert(lightFails, string.format("Bloom.Threshold=%.2f < 1.85", bloom and bloom.Threshold or 0))
	end
	if #lightFails > 0 then
		warn("[AUTOTEST FAIL] Lighting: " .. table.concat(lightFails, " | "))
	else
		print(string.format("[AUTOTEST PASS] Lighting: Brightness=%.2f EnvSpec=%.2f BloomThresh=%.2f", Lighting.Brightness, Lighting.EnvironmentSpecularScale, bloom and bloom.Threshold or 0))
	end

	-- === TEST 2: Tree & Snow-Sync Wind Audit ===
	local test2Fails: { string } = {}
	local canopies = CollectionService:GetTagged("BSLWavingCanopy")
	local sampledCanopies = 0
	local outerMaxDisp = 0.0
	local pinnedMaxDisp = 0.0

	-- Pick up to 2 canopies with both pinned (w=0) and free (w>0.7) bones
	local targetCanopies: { { mesh: MeshPart, freeBones: { Bone }, pinnedBones: { Bone }, center: Vector3 } } = {}
	for _, c in ipairs(canopies) do
		if c:IsA("MeshPart") then
			local freeB: { Bone } = {}
			local pinB: { Bone } = {}
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("Bone") and string.sub(d.Name, 1, 9) == "LeafBone_" then
					local ww = d:GetAttribute("WindWeight")
					local w = if typeof(ww) == "number" then ww else 1.0
					if w == 0 then
						table.insert(pinB, d)
					elseif w >= 0.75 then
						table.insert(freeB, d)
					end
				end
			end
			if #freeB >= 3 and #pinB >= 2 then
				local center = freeB[1].WorldPosition
				table.insert(targetCanopies, { mesh = c, freeBones = freeB, pinnedBones = pinB, center = center })
				if #targetCanopies >= 2 then
					break
				end
			end
		end
	end

	if #targetCanopies < 2 then
		table.insert(test2Fails, "Found fewer than 2 tagged canopies with pinned+free bones (" .. #targetCanopies .. ")")
	else
		local cam = workspace.CurrentCamera
		local origCamType = cam and cam.CameraType or Enum.CameraType.Custom
		if cam then
			cam.CameraType = Enum.CameraType.Scriptable
		end

		for _, tc in ipairs(targetCanopies) do
			sampledCanopies += 1
			-- Position camera within 60 studs so 140-stud wind cull keeps this canopy active
			if cam then
				cam.CFrame = CFrame.lookAt(tc.center + Vector3.new(28, 12, 28), tc.center)
			end
			local sampleStart = os.clock()
			while os.clock() - sampleStart < 1.1 do
				for i = 1, math.min(20, #tc.freeBones) do
					local d = tc.freeBones[i].Transform.Position.Magnitude
					if d > outerMaxDisp then outerMaxDisp = d end
				end
				for i = 1, math.min(20, #tc.pinnedBones) do
					local d = tc.pinnedBones[i].Transform.Position.Magnitude
					if d > pinnedMaxDisp then pinnedMaxDisp = d end
				end
				RunService.Heartbeat:Wait()
			end
		end

		if cam then
			cam.CameraType = origCamType
		end

		if outerMaxDisp < 0.02 or outerMaxDisp > 0.09 then
			table.insert(test2Fails, string.format("Outer bone displacement=%.4f outside [0.02, 0.09]", outerMaxDisp))
		end
		if pinnedMaxDisp >= 0.015 then
			table.insert(test2Fails, string.format("Trunk-pinned bone displacement=%.4f >= 0.015", pinnedMaxDisp))
		end
	end

	-- Verify zero static un-synced snow Parts overlapping canopies
	local staticSnowParts = 0
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsA("MeshPart") and d.Transparency < 1 and string.find(string.lower(d.Name), "snow") then
			staticSnowParts += 1
		end
	end
	if staticSnowParts > 0 then
		table.insert(test2Fails, "Found " .. staticSnowParts .. " static snow Part(s)")
	end

	if #test2Fails == 0 then
		print(string.format("[AUTOTEST PASS] Test2: Tree+Snow sync valid across %d canopies (outerMax=%.4f, pinnedMax=%.4f, staticSnow=0)", sampledCanopies, outerMaxDisp, pinnedMaxDisp))
	else
		warn(string.format("[AUTOTEST FAIL] Test2: %s", table.concat(test2Fails, " | ")))
	end

	-- === TEST 3: Automated Ladder Climb & Top-Mantle Bot Test ===
	local test3Fails: { string } = {}
	local chosenLadder: BasePart? = nil
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { char }

	for _, lad in ipairs(CollectionService:GetTagged("VoxelLadder")) do
		if lad:IsA("BasePart") and lad.Size.Y >= 14.0 then
			local nAttr = lad:GetAttribute("ClimbNormal")
			local wx = (lad:GetAttribute("WallNormalX") :: number?) or 0
			local wz = (lad:GetAttribute("WallNormalZ") :: number?) or 0
			local normal = if typeof(nAttr) == "Vector3" and nAttr.Magnitude > 0.1
				then nAttr.Unit
				elseif (wx ~= 0 or wz ~= 0) then Vector3.new(wx, 0, wz).Unit
				else Vector3.new(0, 0, 1)
			local topY = (lad:GetAttribute("LadderTopY") :: number?) or (lad.Position.Y + lad.Size.Y * 0.5)
			local bottomY = (lad:GetAttribute("LadderBottomY") :: number?) or (lad.Position.Y - lad.Size.Y * 0.5)
			-- Ensure solid platform exists at bottom front AND on top ledge behind wall
			local ledgeXZ = Vector3.new(lad.Position.X - normal.X * 1.4, 0, lad.Position.Z - normal.Z * 1.4)
			local topHit = workspace:Raycast(Vector3.new(ledgeXZ.X, topY + 2.5, ledgeXZ.Z), Vector3.new(0, -4.0, 0), rayParams)
			local headClear = workspace:Raycast(Vector3.new(ledgeXZ.X, topY + 0.5, ledgeXZ.Z), Vector3.new(0, 6.0, 0), rayParams)
			local frontClear = workspace:Raycast(Vector3.new(lad.Position.X + normal.X * 1.5, bottomY + 2.0, lad.Position.Z + normal.Z * 1.5), Vector3.new(0, lad.Size.Y - 1.0, 0), rayParams)
			if topHit and not headClear and not frontClear then
				chosenLadder = lad
				break
			end
		end
	end

	if not chosenLadder then
		table.insert(test3Fails, "No clear tall VoxelLadder with walkable top ledge found")
	else
		local lad = chosenLadder
		local nAttr = lad:GetAttribute("ClimbNormal")
		local wx = (lad:GetAttribute("WallNormalX") :: number?) or 0
		local wz = (lad:GetAttribute("WallNormalZ") :: number?) or 0
		local normal = if typeof(nAttr) == "Vector3" and nAttr.Magnitude > 0.1
			then nAttr.Unit
			elseif (wx ~= 0 or wz ~= 0) then Vector3.new(wx, 0, wz).Unit
			else Vector3.new(0, 0, 1)
		local bottomY = (lad:GetAttribute("LadderBottomY") :: number?) or (lad.Position.Y - lad.Size.Y * 0.5)
		local topY = (lad:GetAttribute("LadderTopY") :: number?) or (lad.Position.Y + lad.Size.Y * 0.5)
		local footOffset = hum.HipHeight + hrp.Size.Y * 0.5

		-- Teleport cleanly in front of bottom rung facing into ladder
		local startPos = Vector3.new(lad.Position.X + normal.X * 1.45, bottomY + footOffset + 0.4, lad.Position.Z + normal.Z * 1.45)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.CFrame = CFrame.lookAt(startPos, Vector3.new(lad.Position.X - normal.X * 2, startPos.Y, lad.Position.Z - normal.Z * 2))
		RunService.Heartbeat:Wait()

		local startClimbY = hrp.Position.Y
		local maxYSeen = startClimbY
		local maxDrop = 0.0
		local climbStartT = os.clock()
		local mantleDoneT: number? = nil
		local peakClimbY = startClimbY
		local climbEndT: number? = nil

		player:SetAttribute("AutoTestClimbInput", 1)

		local timeoutAt = os.clock() + 8.0
		while os.clock() < timeoutAt do
			local curY = hrp.Position.Y
			local climbingNow = (player:GetAttribute("IsVoxelClimbing") == true)
			if climbingNow and curY > peakClimbY then
				peakClimbY = curY
				climbEndT = os.clock()
			end
			if curY > maxYSeen then
				maxYSeen = curY
			else
				local d = maxYSeen - curY
				if climbingNow and d > maxDrop then
					maxDrop = d
				end
			end
			if (not climbingNow) and curY >= (topY + 1.5) and hum.FloorMaterial ~= Enum.Material.Air then
				mantleDoneT = os.clock()
				break
			end
			RunService.Heartbeat:Wait()
		end

		player:SetAttribute("AutoTestClimbInput", nil)

		if not mantleDoneT then
			table.insert(test3Fails, string.format("Did not reach+ground on top ledge within 8s (curY=%.2f, targetY>=%.2f)", hrp.Position.Y, topY + 1.5))
		else
			local climbElapsed = math.max(0.05, (climbEndT or mantleDoneT) - climbStartT)
			local avgSpeed = (peakClimbY - startClimbY) / climbElapsed
			if avgSpeed < 6.5 or avgSpeed > 11.0 then
				table.insert(test3Fails, string.format("Avg climb speed=%.2f outside [6.5, 11.0]", avgSpeed))
			end
			if maxDrop > 0.5 then
				table.insert(test3Fails, string.format("Dropped backward %.2f studs during climb", maxDrop))
			end

			-- Verify stability grounded for 0.5s without overshoot or falling back
			task.wait(0.08)
			local stableStart = os.clock()
			local fellOrOvershot = false
			while os.clock() - stableStart < 0.55 do
				local yNow = hrp.Position.Y
				if yNow < topY + 1.5 or yNow > topY + 6.5 or hum.FloorMaterial == Enum.Material.Air then
					fellOrOvershot = true
					table.insert(test3Fails, string.format("Unstable post-mantle: Y=%.2f (topY=%.2f), Floor=%s", yNow, topY, tostring(hum.FloorMaterial)))
					break
				end
				RunService.Heartbeat:Wait()
			end
			if not fellOrOvershot and #test3Fails == 0 then
				print(string.format("[AUTOTEST PASS] Test3: Ladder climb & mantle clean on %s (avgSpeed=%.2f st/s, maxDrop=%.2f, finalY=%.2f vs topY=%.2f)", lad.Name, avgSpeed, maxDrop, hrp.Position.Y, topY))
			end
		end
		-- Restore character cleanly to Stage 0 spawn
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(75.25, 49.0, -8.75) * CFrame.Angles(0, math.rad(90), 0)
	end

	if #test3Fails > 0 then
		warn(string.format("[AUTOTEST FAIL] Test3: %s", table.concat(test3Fails, " | ")))
	end

	print("[AUTOTEST DONE]")
end

task.spawn(runTests)

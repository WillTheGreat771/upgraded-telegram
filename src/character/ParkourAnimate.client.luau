--!strict
-- StarterCharacterScripts.ParkourAnimate
-- Overrides default Roblox Animate and drives Motion+ R15 locomotion tracks via Humanoid.Animator
-- so all third-person players automatically replicate Minecraft-style movement across the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AssetIds = require(ReplicatedStorage:WaitForChild("AssetIds"))

local character = script.Parent :: Model
local humanoid = character:WaitForChild("Humanoid") :: Humanoid
local hrp = character:WaitForChild("HumanoidRootPart") :: BasePart

-- Remove default Roblox Animate script if injected
local defaultAnimate = character:FindFirstChild("Animate")
if defaultAnimate then
	if defaultAnimate:IsA("LocalScript") or defaultAnimate:IsA("Script") then
		defaultAnimate.Enabled = false
	end
	defaultAnimate:Destroy()
end
character.ChildAdded:Connect(function(ch)
	if ch.Name == "Animate" and ch ~= script then
		if ch:IsA("LocalScript") or ch:IsA("Script") then
			ch.Enabled = false
		end
		task.defer(function()
			if ch.Parent then ch:Destroy() end
		end)
	end
end)

local animator = humanoid:FindFirstChildOfClass("Animator")
if not animator then
	animator = Instance.new("Animator")
	animator.Parent = humanoid
end

-- Stop any pre-existing default animation tracks
for _, tr in ipairs(animator:GetPlayingAnimationTracks()) do
	tr:Stop(0)
end

local function loadTrack(key: string, priority: Enum.AnimationPriority, looped: boolean): AnimationTrack?
	local assetId = (AssetIds.Animations :: { [string]: string })[key]
	if not assetId or assetId == "" or assetId == "rbxassetid://0" then
		return nil
	end
	local anim = Instance.new("Animation")
	anim.Name = "MotionPlus_" .. key
	anim.AnimationId = assetId
	local track = animator:LoadAnimation(anim)
	track.Priority = priority
	track.Looped = looped
	return track
end

local tracks = {
	Idle = loadTrack("Idle", Enum.AnimationPriority.Idle, true),
	Walk = loadTrack("Walk", Enum.AnimationPriority.Movement, true),
	Run = loadTrack("Run", Enum.AnimationPriority.Movement, true),
	Jump = loadTrack("Jump", Enum.AnimationPriority.Action, false),
	Fall = loadTrack("Fall", Enum.AnimationPriority.Movement, true),
	Climb = loadTrack("Climb", Enum.AnimationPriority.Movement, true),
	Land = loadTrack("Land", Enum.AnimationPriority.Action, false),
}

local activeStateName = ""
local activeTrack: AnimationTrack? = nil
local wasAirborne = false

local function switchLoopTrack(name: string, fadeTime: number, speed: number?)
	local nextTrack = (tracks :: { [string]: AnimationTrack? })[name]
	if activeStateName == name and activeTrack and activeTrack.IsPlaying then
		if speed and activeTrack then
			activeTrack:AdjustSpeed(speed)
		end
		return
	end
	if activeTrack and activeTrack ~= nextTrack then
		activeTrack:Stop(fadeTime)
	end
	activeStateName = name
	activeTrack = nextTrack
	if nextTrack then
		if not nextTrack.IsPlaying then
			nextTrack:Play(fadeTime, 1.0, speed or 1.0)
		elseif speed then
			nextTrack:AdjustSpeed(speed)
		end
	end
end

-- Start cleanly in Idle
switchLoopTrack("Idle", 0.1, 1.0)

humanoid.StateChanged:Connect(function(_oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType)
	if newState == Enum.HumanoidStateType.Jumping then
		wasAirborne = true
		if tracks.Jump then
			tracks.Jump:Play(0.06, 1.0, 1.0)
		end
	elseif newState == Enum.HumanoidStateType.Freefall then
		wasAirborne = true
	elseif newState == Enum.HumanoidStateType.Landed or (wasAirborne and humanoid.FloorMaterial ~= Enum.Material.Air) then
		if wasAirborne then
			wasAirborne = false
			if tracks.Land then
				tracks.Land:Play(0.04, 1.0, 1.0)
			end
		end
	end
end)

local conn: RBXScriptConnection
conn = RunService.Heartbeat:Connect(function()
	if not character.Parent or humanoid.Health <= 0 then
		conn:Disconnect()
		return
	end

	local st = humanoid:GetState()
	local vel = hrp.AssemblyLinearVelocity
	local hSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
	local localPlr = Players:GetPlayerFromCharacter(character)
	local isVoxelClimbing = localPlr and (localPlr:GetAttribute("IsVoxelClimbing") == true)

	if isVoxelClimbing or st == Enum.HumanoidStateType.Climbing then
		local climbVy = if isVoxelClimbing and localPlr
			then ((localPlr:GetAttribute("VoxelClimbVelY") :: number?) or 0)
			else vel.Y
		local climbSpeed = math.clamp(math.abs(climbVy) / 8.5, 0.04, 1.4)
		if math.abs(climbVy) < 0.4 then
			climbSpeed = 0.02
		end
		switchLoopTrack("Climb", 0.10, climbSpeed)
	elseif st == Enum.HumanoidStateType.Freefall or st == Enum.HumanoidStateType.FallingDown or (st == Enum.HumanoidStateType.Jumping and vel.Y < -2) then
		wasAirborne = true
		switchLoopTrack("Fall", 0.18, 1.0)
	elseif st == Enum.HumanoidStateType.Jumping then
		wasAirborne = true
	elseif humanoid.FloorMaterial ~= Enum.Material.Air then
		if wasAirborne then
			wasAirborne = false
			if tracks.Land then
				tracks.Land:Play(0.04, 1.0, 1.0)
			end
		end
		if hSpeed >= 19.2 then
			switchLoopTrack("Run", 0.14, math.clamp(hSpeed / 21.0, 0.85, 1.35))
		elseif hSpeed >= 1.1 then
			switchLoopTrack("Walk", 0.14, math.clamp(hSpeed / 14.0, 0.65, 1.35))
		else
			switchLoopTrack("Idle", 0.20, 1.0)
		end
	end
end)
--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")
local DataStoreService = game:GetService("DataStoreService")
local PolicyService = game:GetService("PolicyService")

local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))
local ToolBuilder = require(ReplicatedStorage:WaitForChild("ParkourToolBuilder"))

-- Remotes Folder & Initialization
local remotesFolder = ReplicatedStorage:FindFirstChild("ParkourRemotes") :: Folder?
if not remotesFolder then
	local f = Instance.new("Folder")
	f.Name = "ParkourRemotes"
	f.Parent = ReplicatedStorage
	remotesFolder = f
end
assert(remotesFolder, "ParkourRemotes missing")

local function ensureRemoteEvent(name: string): RemoteEvent
	local existing = remotesFolder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	elseif existing then
		existing:Destroy()
	end
	local re = Instance.new("RemoteEvent")
	re.Name = name
	re.Parent = remotesFolder
	return re
end

local function ensureRemoteFunction(name: string): RemoteFunction
	local existing = remotesFolder:FindFirstChild(name)
	if existing and existing:IsA("RemoteFunction") then
		return existing
	elseif existing then
		existing:Destroy()
	end
	local rf = Instance.new("RemoteFunction")
	rf.Name = name
	rf.Parent = remotesFolder
	return rf
end

local ResetToCheckpoint = ensureRemoteEvent("ResetToCheckpoint")
local CheckpointEvent = ensureRemoteEvent("CheckpointEvent")
local ProfileSync = ensureRemoteEvent("ProfileSync")
local RescuePromptEvent = ensureRemoteEvent("RescuePromptEvent")
local ServerBroadcast = ensureRemoteEvent("ServerBroadcast")

local ShopAction = ensureRemoteFunction("ShopAction")
local RebirthRequest = ensureRemoteFunction("RebirthRequest")
local RequestRescue = ensureRemoteFunction("RequestRescue")

-- DataStore (fails gracefully in unpublished local Studio places)
local store: DataStore? = nil
do
	local ok, ds = pcall(function()
		return DataStoreService:GetDataStore("ChristmasParkour_v2")
	end)
	if ok and ds then
		store = ds
	end
end

export type PersistentData = {
	coins: number,
	rebirths: number,
	charmMult: number,
	bestSeconds: number,
	clears: number,
	unlockedShaders: { [string]: boolean },
	equippedShader: string,
	shaderChosenManually: boolean?,
	unlockedItems: { [string]: boolean },
	equippedItem: string,
	unlockedPacks: { [string]: boolean },
	equippedPack: string,
	claimedQuests: { [string]: boolean },
	questProgress: { [string]: number },
	questDay: number,
	redeemedCodes: { [string]: boolean },
}

export type RuntimeState = {
	fallCount: number,
	rescueCount: number,
	lastSafeCF: CFrame?,
	lastSafeSample: number,
	lastVoidAt: number,
	lastLockedNotify: number,
	lastResetAt: number,
	pendingRescueCost: number?,
	pendingRescueCF: CFrame?,
	maxClimbAlt: number,
	slimeFolder: Instance?,
}

local playerData: { [Player]: PersistentData } = {}
local runtimeByPlayer: { [Player]: RuntimeState } = {}

local checkpointByStage: { [number]: ParkourConfig.CheckpointDef } = {}
for _, cp in ipairs(ParkourConfig.CHECKPOINTS) do
	checkpointByStage[cp.stage] = cp
end

local shaderById: { [string]: any } = {}
for _, sh in ipairs(ParkourConfig.SHADERS) do
	shaderById[sh.id] = sh
end

local packById: { [string]: any } = {}
for _, pk in ipairs(ParkourConfig.MUSIC_PACKS) do
	packById[pk.id] = pk
end

local caseById: { [string]: any } = {}
for _, cs in ipairs(ParkourConfig.CASES) do
	caseById[cs.id] = cs
end

local dealById: { [string]: any } = {}
for _, dl in ipairs(ParkourConfig.HOURLY_ROBUX_DEALS) do
	dealById[dl.id] = dl
end

local questById: { [string]: any } = {}
for _, q in ipairs(ParkourConfig.DAILY_QUESTS) do
	questById[q.id] = q
end

local slimeFolderRef = (function(): Instance?
	local pc = workspace:FindFirstChild("ParkourCollisions")
	return pc and pc:FindFirstChild("Slime") or nil
end)()

local rng = Random.new()

local function getDayBucket(): number
	return math.floor(os.time() / 86400)
end

local function getHourlyDeals(): ({ string }, number)
	local deals = ParkourConfig.HOURLY_ROBUX_DEALS
	local hourBucket = math.floor(os.time() / 3600)
	local nextHourUnix = (hourBucket + 1) * 3600
	local chosen: { string } = {}
	local count = math.min(3, #deals)
	for i = 1, count do
		local idx = ((hourBucket + (i - 1) * 2) % #deals) + 1
		table.insert(chosen, deals[idx].id)
	end
	return chosen, nextHourUnix
end

local function formatTimeMMSS(seconds: number): string
	local mins = math.floor(seconds / 60)
	local secs = math.floor(seconds % 60)
	return string.format("%02d:%02d", mins, secs)
end

local function formatBestTime(seconds: number): string
	if seconds <= 0 then
		return "--:--.-"
	end
	local mins = math.floor(seconds / 60)
	local rem = seconds % 60
	return string.format("%02d:%04.1f", mins, rem)
end

local function getCoinMult(data: PersistentData): number
	return 1.0 + (data.rebirths * 0.5) + data.charmMult
end

local function defaultPersistentData(): PersistentData
	return {
		coins = 300,
		rebirths = 0,
		charmMult = 0,
		bestSeconds = 0,
		clears = 0,
		unlockedShaders = { bsl_afternoon = true, winter_sky = true, golden_day = true },
		equippedShader = "bsl_afternoon",
		shaderChosenManually = false,
		unlockedItems = {},
		equippedItem = "",
		unlockedPacks = { starter_chill = true },
		equippedPack = "starter_chill",
		claimedQuests = {},
		questProgress = {},
		questDay = getDayBucket(),
		redeemedCodes = {},
	}
end

local function reconcileQuestsDay(data: PersistentData)
	local today = getDayBucket()
	if data.questDay ~= today then
		data.questDay = today
		data.claimedQuests = {}
		data.questProgress = {}
	end
end

local function serializeProfilePayload(player: Player): { [string]: any }?
	local data = playerData[player]
	local rt = runtimeByPlayer[player]
	if not data or not rt then return nil end
	reconcileQuestsDay(data)

	local hourlyIds, nextHourUnix = getHourlyDeals()
	return {
		coins = data.coins,
		rebirths = data.rebirths,
		coinMult = getCoinMult(data),
		charmMult = data.charmMult,
		bestSeconds = data.bestSeconds,
		bestTime = formatBestTime(data.bestSeconds),
		clears = data.clears,
		unlockedShaders = data.unlockedShaders,
		equippedShader = data.equippedShader,
		unlockedItems = data.unlockedItems,
		equippedItem = data.equippedItem,
		unlockedPacks = data.unlockedPacks,
		equippedPack = data.equippedPack,
		claimedQuests = data.claimedQuests,
		questProgress = data.questProgress,
		redeemedCodes = data.redeemedCodes,
		hourlyDealIds = hourlyIds,
		hourlyEndUnix = nextHourUnix,
		fallCount = rt.fallCount,
	}
end

local function syncProfile(player: Player)
	local payload = serializeProfilePayload(player)
	if payload then
		player:SetAttribute("EquippedShader", payload.equippedShader)
		player:SetAttribute("Coins", payload.coins)
		player:SetAttribute("Rebirths", payload.rebirths)
		local ls = player:FindFirstChild("leaderstats")
		if ls then
			local c = ls:FindFirstChild("Coins")
			if c and c:IsA("IntValue") then c.Value = payload.coins end
			local rb = ls:FindFirstChild("Rebirths")
			if rb and rb:IsA("IntValue") then rb.Value = payload.rebirths end
			local bt = ls:FindFirstChild("BestTime")
			if bt and bt:IsA("StringValue") then bt.Value = payload.bestTime end
			local cl = ls:FindFirstChild("Clears")
			if cl and cl:IsA("IntValue") then cl.Value = payload.clears end
		end
		ProfileSync:FireClient(player, payload)
	end
end

local function advanceQuest(data: PersistentData, qType: string, delta: number, isAbsoluteMax: boolean?)
	reconcileQuestsDay(data)
	for _, q in ipairs(ParkourConfig.DAILY_QUESTS) do
		if q.type == qType then
			local cur = data.questProgress[q.id] or 0
			if isAbsoluteMax then
				if delta > cur then
					data.questProgress[q.id] = math.min(q.goal, delta)
				end
			else
				data.questProgress[q.id] = math.min(q.goal, cur + delta)
			end
		end
	end
end

local function spawnFireworkBurst(pos: Vector3, colorA: Color3, colorB: Color3, count: number)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.CFrame = CFrame.new(pos)
	anchor.Parent = workspace

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(colorA, colorB)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.6, 0.32),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Speed = NumberRange.new(12, 24)
	emitter.Lifetime = NumberRange.new(0.7, 1.45)
	emitter.Drag = 2.5
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.SpreadAngle = Vector2.new(85, 85)
	emitter.Rate = 0
	emitter.Parent = anchor
	emitter:Emit(count)

	task.delay(2.2, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function applyToolToPlayer(player: Player, itemId: string)
	local char = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	local hum = char and char:FindFirstChildOfClass("Humanoid")

	local function purgeTools(container: Instance?)
		if not container then return end
		for _, ch in ipairs(container:GetChildren()) do
			if ch:IsA("Tool") and ch:GetAttribute("ItemId") ~= nil then
				ch:Destroy()
			end
		end
	end

	purgeTools(char)
	purgeTools(backpack)

	if itemId == "" or not ParkourConfig.ITEMS[itemId] then
		if hum then
			hum:UnequipTools()
		end
		return
	end

	local tool = ToolBuilder.createTool(itemId)
	if not tool then return end

	if backpack then
		tool.Parent = backpack
		if hum and hum.Health > 0 then
			task.defer(function()
				if tool.Parent and hum.Parent and hum.Health > 0 then
					hum:EquipTool(tool)
				end
			end)
		end
	elseif char then
		tool.Parent = char
	end
end

local function teleportToCFrame(player: Player, targetCF: CFrame)
	local char = player.Character
	if not char then return end
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then return end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	char:PivotTo(targetCF)
end

local function teleportToStage(player: Player, stage: number)
	local cp = checkpointByStage[stage] or checkpointByStage[0]
	local spawnPos = cp.pos + Vector3.new(0, 3.25, 0)
	local lookOffset = Vector3.new(-cp.pos.Z, 0, cp.pos.X)
	if lookOffset.Magnitude < 1 then
		lookOffset = Vector3.new(0, 0, 1)
	end
	teleportToCFrame(player, CFrame.lookAt(spawnPos, spawnPos + lookOffset.Unit))
end

local function grantDealReward(player: Player, deal: any): boolean
	local data = playerData[player]
	if not data or not deal then return false end
	if deal.bonusCoins and deal.bonusCoins > 0 then
		data.coins += deal.bonusCoins
	end
	if deal.rewardType == "Item" and deal.rewardId then
		data.unlockedItems[deal.rewardId] = true
		data.equippedItem = deal.rewardId
		applyToolToPlayer(player, deal.rewardId)
	elseif deal.rewardType == "BundleAurora" then
		data.unlockedShaders["northern_aurora"] = true
		data.equippedShader = "northern_aurora"
		data.shaderChosenManually = true
		data.unlockedPacks["frosty_melodies"] = true
		data.equippedPack = "frosty_melodies"
	elseif deal.rewardType == "Multiplier" and deal.multAdd then
		data.charmMult += deal.multAdd
	elseif deal.rewardType == "ArmoryPack" then
		data.unlockedItems["emerald_saber"] = true
		data.unlockedItems["candy_blade"] = true
		data.equippedItem = "emerald_saber"
		applyToolToPlayer(player, "emerald_saber")
	end
	syncProfile(player)
	return true
end

local function pickWeightedDrop(caseDef: any): string
	local total = 0
	for _, entry in ipairs(caseDef.drops) do
		total += entry.weight
	end
	local roll = rng:NextNumber(0, total)
	local acc = 0
	for _, entry in ipairs(caseDef.drops) do
		acc += entry.weight
		if roll <= acc then
			return entry.id
		end
	end
	return caseDef.drops[#caseDef.drops].id
end

local function setupCharacter(player: Player, character: Model)
	local hum = character:WaitForChild("Humanoid") :: Humanoid
	hum.UseJumpPower = false
	hum.JumpHeight = ParkourConfig.JUMP_HEIGHT
	hum.WalkSpeed = ParkourConfig.BASE_WALK_SPEED
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)

	task.defer(function()
		if character.Parent then
			local stage = (player:GetAttribute("CurrentStage") :: number?) or 0
			teleportToStage(player, stage)
			local data = playerData[player]
			if data and data.equippedItem ~= "" and data.unlockedItems[data.equippedItem] then
				applyToolToPlayer(player, data.equippedItem)
			end
		end
	end)
end

local function savePlayerData(player: Player)
	if not store then return end
	local data = playerData[player]
	if not data then return end
	pcall(function()
		store:SetAsync("p_" .. tostring(player.UserId), data)
	end)
end

Players.PlayerAdded:Connect(function(player: Player)
	local loaded = defaultPersistentData()
	if store then
		local ok, raw = pcall(function()
			return store:GetAsync("p_" .. tostring(player.UserId))
		end)
		if ok and type(raw) == "table" then
			for k, v in pairs(raw :: { [string]: any }) do
				(loaded :: { [string]: any })[k] = v
			end
			-- Always ensure starter unlocks are valid & migrate default to bsl_afternoon unless manually changed
			loaded.unlockedShaders["bsl_afternoon"] = true
			loaded.unlockedShaders["winter_sky"] = true
			loaded.unlockedShaders["golden_day"] = true
			loaded.unlockedPacks["starter_chill"] = true
			if not loaded.shaderChosenManually or not shaderById[loaded.equippedShader] then
				loaded.equippedShader = "bsl_afternoon"
			end
			if not packById[loaded.equippedPack] then loaded.equippedPack = "starter_chill" end
		end
	end
	reconcileQuestsDay(loaded)
	playerData[player] = loaded

	runtimeByPlayer[player] = {
		fallCount = 0,
		rescueCount = 0,
		lastSafeCF = nil,
		lastSafeSample = 0,
		lastVoidAt = 0,
		lastLockedNotify = 0,
		lastResetAt = 0,
		pendingRescueCost = nil,
		pendingRescueCF = nil,
		maxClimbAlt = 0,
		slimeFolder = slimeFolderRef,
	}

	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	ls.Parent = player

	local stageVal = Instance.new("IntValue")
	stageVal.Name = "Stage"
	stageVal.Value = 0
	stageVal.Parent = ls

	local coinsVal = Instance.new("IntValue")
	coinsVal.Name = "Coins"
	coinsVal.Value = loaded.coins
	coinsVal.Parent = ls

	local rebirthsVal = Instance.new("IntValue")
	rebirthsVal.Name = "Rebirths"
	rebirthsVal.Value = loaded.rebirths
	rebirthsVal.Parent = ls

	local bestVal = Instance.new("StringValue")
	bestVal.Name = "BestTime"
	bestVal.Value = formatBestTime(loaded.bestSeconds)
	bestVal.Parent = ls

	local timeVal = Instance.new("StringValue")
	timeVal.Name = "Time"
	timeVal.Value = "00:00"
	timeVal.Parent = ls

	local clearsVal = Instance.new("IntValue")
	clearsVal.Name = "Clears"
	clearsVal.Value = loaded.clears
	clearsVal.Parent = ls

	player:SetAttribute("CurrentStage", 0)
	player:SetAttribute("RunStartClock", os.clock())
	player:SetAttribute("Finished", false)
	player:SetAttribute("HasClearedMap", loaded.clears > 0)

	player.CharacterAdded:Connect(function(char)
		setupCharacter(player, char)
	end)
	if player.Character then
		setupCharacter(player, player.Character)
	end

	task.defer(function()
		syncProfile(player)
	end)
end)

Players.PlayerRemoving:Connect(function(player: Player)
	savePlayerData(player)
	playerData[player] = nil
	runtimeByPlayer[player] = nil
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		savePlayerData(player)
	end
end)

ResetToCheckpoint.OnServerEvent:Connect(function(player: Player, mode: unknown)
	local rt = runtimeByPlayer[player]
	if not rt then return end
	if (os.clock() - rt.lastResetAt) < 0.25 then return end
	rt.lastResetAt = os.clock()

	if mode == "Restart" then
		player:SetAttribute("CurrentStage", 0)
		player:SetAttribute("RunStartClock", os.clock())
		player:SetAttribute("Finished", false)
		rt.pendingRescueCost = nil
		rt.pendingRescueCF = nil
		local ls = player:FindFirstChild("leaderstats")
		local sv = ls and ls:FindFirstChild("Stage")
		if sv and sv:IsA("IntValue") then sv.Value = 0 end
		teleportToStage(player, 0)
		CheckpointEvent:FireClient(player, { stage = 0, label = "Start", restart = true })
	else
		local stage = (player:GetAttribute("CurrentStage") :: number?) or 0
		teleportToStage(player, stage)
	end
end)

-- Unified Shop, Cases, Shaders, Music Packs, Codes & Quests Handler
ShopAction.OnServerInvoke = function(player: Player, action: unknown, arg: unknown): { [string]: any }
	local data = playerData[player]
	local rt = runtimeByPlayer[player]
	if not data or not rt then
		return { ok = false, reason = "Profile not loaded" }
	end

	if action == "GetProfile" then
		syncProfile(player)
		return { ok = true, profile = serializeProfilePayload(player) }
	elseif action == "BuyBlock" and type(arg) == "string" then
		local itemDef = ParkourConfig.ITEMS[arg]
		if not itemDef or itemDef.price <= 0 then
			return { ok = false, reason = "Item is case-exclusive or invalid" }
		end
		if data.unlockedItems[arg] then
			data.equippedItem = arg
			applyToolToPlayer(player, arg)
			syncProfile(player)
			return { ok = true, equipped = arg, alreadyOwned = true }
		end
		if data.coins < itemDef.price then
			return { ok = false, reason = "Need " .. itemDef.price .. " Coins" }
		end
		data.coins -= itemDef.price
		data.unlockedItems[arg] = true
		data.equippedItem = arg
		applyToolToPlayer(player, arg)
		syncProfile(player)
		return { ok = true, itemId = arg }
	elseif action == "EquipItem" and type(arg) == "string" then
		if arg == "" then
			data.equippedItem = ""
			applyToolToPlayer(player, "")
			syncProfile(player)
			return { ok = true, itemId = "" }
		end
		if not data.unlockedItems[arg] then
			return { ok = false, reason = "Item locked" }
		end
		if data.equippedItem == arg then
			data.equippedItem = ""
			applyToolToPlayer(player, "")
		else
			data.equippedItem = arg
			applyToolToPlayer(player, arg)
		end
		syncProfile(player)
		return { ok = true, itemId = data.equippedItem }
	elseif action == "BuyShader" and type(arg) == "string" then
		local sh = shaderById[arg]
		if not sh then return { ok = false, reason = "Invalid shader" } end
		if data.unlockedShaders[arg] then
			data.equippedShader = arg
			data.shaderChosenManually = true
			syncProfile(player)
			return { ok = true, shaderId = arg }
		end
		if data.coins < sh.price then
			return { ok = false, reason = "Need " .. sh.price .. " Coins" }
		end
		data.coins -= sh.price
		data.unlockedShaders[arg] = true
		data.equippedShader = arg
		data.shaderChosenManually = true
		syncProfile(player)
		return { ok = true, shaderId = arg }
	elseif action == "EquipShader" and type(arg) == "string" then
		if not data.unlockedShaders[arg] then
			return { ok = false, reason = "Shader locked" }
		end
		data.equippedShader = arg
		data.shaderChosenManually = true
		syncProfile(player)
		return { ok = true, shaderId = arg }
	elseif action == "BuyPack" and type(arg) == "string" then
		local pk = packById[arg]
		if not pk then return { ok = false, reason = "Invalid music pack" } end
		if data.unlockedPacks[arg] then
			data.equippedPack = arg
			syncProfile(player)
			return { ok = true, packId = arg }
		end
		if data.coins < pk.price then
			return { ok = false, reason = "Need " .. pk.price .. " Coins" }
		end
		data.coins -= pk.price
		data.unlockedPacks[arg] = true
		data.equippedPack = arg
		syncProfile(player)
		return { ok = true, packId = arg }
	elseif action == "EquipPack" and type(arg) == "string" then
		if not data.unlockedPacks[arg] then
			return { ok = false, reason = "Music pack locked" }
		end
		data.equippedPack = arg
		syncProfile(player)
		return { ok = true, packId = arg }
	elseif action == "OpenCase" and type(arg) == "string" then
		local caseDef = caseById[arg]
		if not caseDef then return { ok = false, reason = "Unknown case" } end
		-- PolicyService compliance check for random items
		local restricted = false
		pcall(function()
			local pol = PolicyService:GetPolicyInfoForPlayerAsync(player)
			if pol and pol.ArePaidRandomItemsRestricted then
				restricted = true
			end
		end)
		if data.coins < caseDef.price then
			return { ok = false, reason = "Need " .. caseDef.price .. " Coins" }
		end
		data.coins -= caseDef.price
		local dropId: string
		if restricted then
			dropId = caseDef.drops[1].id
		else
			dropId = pickWeightedDrop(caseDef)
		end
		local duplicate = data.unlockedItems[dropId] == true
		local refund = 0
		if duplicate then
			refund = math.max(25, math.floor(caseDef.price * 0.45))
			data.coins += refund
		else
			data.unlockedItems[dropId] = true
			data.equippedItem = dropId
			applyToolToPlayer(player, dropId)
		end
		advanceQuest(data, "Cases", 1, false)
		syncProfile(player)

		local reel: { string } = {}
		for i = 1, 24 do
			if i == 20 then
				table.insert(reel, dropId)
			else
				table.insert(reel, pickWeightedDrop(caseDef))
			end
		end
		return {
			ok = true,
			caseId = arg,
			dropId = dropId,
			duplicate = duplicate,
			refund = refund,
			reel = reel,
		}
	elseif action == "ClaimQuest" and type(arg) == "string" then
		reconcileQuestsDay(data)
		local q = questById[arg]
		if not q then return { ok = false, reason = "Unknown quest" } end
		if data.claimedQuests[arg] then return { ok = false, reason = "Already claimed" } end
		local prog = data.questProgress[arg] or 0
		if prog < q.goal then return { ok = false, reason = "Quest incomplete" } end
		data.claimedQuests[arg] = true
		local earned = math.round(q.reward * getCoinMult(data))
		data.coins += earned
		syncProfile(player)
		return { ok = true, reward = earned }
	elseif action == "RedeemCode" and type(arg) == "string" then
		local cleaned = string.upper((string.gsub(arg, "^%s*(.-)%s*$", "%1")))
		local codeDef = ParkourConfig.CODES[cleaned]
		if not codeDef then
			return { ok = false, reason = "Invalid code" }
		end
		if data.redeemedCodes[cleaned] then
			return { ok = false, reason = "Code already redeemed" }
		end
		data.redeemedCodes[cleaned] = true
		if codeDef.coins and codeDef.coins > 0 then
			data.coins += codeDef.coins
		end
		if codeDef.shader and shaderById[codeDef.shader] then
			data.unlockedShaders[codeDef.shader] = true
			data.equippedShader = codeDef.shader
		end
		if codeDef.item and ParkourConfig.ITEMS[codeDef.item] then
			data.unlockedItems[codeDef.item] = true
			data.equippedItem = codeDef.item
			applyToolToPlayer(player, codeDef.item)
		end
		syncProfile(player)
		return { ok = true, desc = codeDef.desc, code = cleaned }
	elseif action == "BuyRobuxDeal" and type(arg) == "string" then
		local deal = dealById[arg]
		if not deal then return { ok = false, reason = "Deal expired or invalid" } end
		if deal.productId and deal.productId > 0 then
			player:SetAttribute("PendingDealId", deal.id)
			MarketplaceService:PromptProductPurchase(player, deal.productId)
			return { ok = true, prompted = true }
		elseif RunService:IsStudio() then
			grantDealReward(player, deal)
			return { ok = true, studioPreview = true, title = deal.title }
		else
			return { ok = false, reason = "Set productId in ParkourConfig to enable Robux checkout" }
		end
	end

	return { ok = false, reason = "Unsupported shop action" }
end

RebirthRequest.OnServerInvoke = function(player: Player): { [string]: any }
	local data = playerData[player]
	local rt = runtimeByPlayer[player]
	if not data or not rt then
		return { ok = false, reason = "Profile not ready" }
	end
	local canRebirth = (player:GetAttribute("Finished") :: boolean?) == true
		or ((player:GetAttribute("CurrentStage") :: number?) or 0) >= 13
	if not canRebirth then
		return { ok = false, reason = "Reach the Summit first to Rebirth!" }
	end

	data.rebirths += 1
	data.coins += 200
	player:SetAttribute("CurrentStage", 0)
	player:SetAttribute("RunStartClock", os.clock())
	player:SetAttribute("Finished", false)
	rt.pendingRescueCost = nil
	rt.pendingRescueCF = nil
	local ls = player:FindFirstChild("leaderstats")
	local sv = ls and ls:FindFirstChild("Stage")
	if sv and sv:IsA("IntValue") then sv.Value = 0 end

	teleportToStage(player, 0)
	local newMult = getCoinMult(data)
	syncProfile(player)
	ServerBroadcast:FireAllClients({
		kind = "Rebirth",
		playerName = player.DisplayName,
		text = string.format("%s REBIRTHED (#%d) — %.1fx Coin Boost!", player.DisplayName, data.rebirths, newMult),
	})
	CheckpointEvent:FireClient(player, { stage = 0, label = "Rebirth!", restart = true, rebirths = data.rebirths, coinMult = newMult })
	return { ok = true, rebirths = data.rebirths, coinMult = newMult }
end

RequestRescue.OnServerInvoke = function(player: Player): { [string]: any }
	local rt = runtimeByPlayer[player]
	if not rt then return { ok = false, reason = "Not ready" } end
	local cost = rt.pendingRescueCost
	local targetCF = rt.pendingRescueCF
	if not cost or not targetCF then
		return { ok = false, reason = "No active rescue offer" }
	end
	local prodId = ParkourConfig.RESCUE_PRODUCT_IDS[cost] or 0
	if prodId > 0 then
		MarketplaceService:PromptProductPurchase(player, prodId)
		return { ok = true, prompted = true }
	elseif RunService:IsStudio() then
		rt.pendingRescueCost = nil
		rt.pendingRescueCF = nil
		teleportToCFrame(player, targetCF + Vector3.new(0, 1.5, 0))
		spawnFireworkBurst(targetCF.Position, Color3.fromRGB(115, 225, 255), Color3.fromRGB(255, 255, 255), 35)
		return { ok = true, teleported = true, studioPreview = true }
	else
		return { ok = false, reason = "Rescue productId missing in config" }
	end
end

MarketplaceService.ProcessReceipt = function(receiptInfo: { [string]: any })
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local pid = receiptInfo.ProductId

	for _, tierCost in ipairs(ParkourConfig.RESCUE_COSTS) do
		if ParkourConfig.RESCUE_PRODUCT_IDS[tierCost] == pid then
			local rt = runtimeByPlayer[player]
			if rt and rt.pendingRescueCF then
				local targetCF = rt.pendingRescueCF
				rt.pendingRescueCost = nil
				rt.pendingRescueCF = nil
				teleportToCFrame(player, targetCF + Vector3.new(0, 1.5, 0))
				spawnFireworkBurst(targetCF.Position, Color3.fromRGB(115, 225, 255), Color3.fromRGB(255, 255, 255), 35)
			end
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end

	for _, deal in ipairs(ParkourConfig.HOURLY_ROBUX_DEALS) do
		if deal.productId == pid then
			grantDealReward(player, deal)
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end

	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Core 10Hz Server Loop: Anti-Skip Checkpoints, Safe Pre-Fall Tracking, 3rd-Fall Rescue, Broadcasts
local loopAccum = 0
local clockAccum = 0
RunService.Heartbeat:Connect(function(dt: number)
	loopAccum += dt
	clockAccum += dt
	if loopAccum < 0.1 then return end
	loopAccum = 0

	local updateClock = false
	if clockAccum >= 0.5 then
		clockAccum = 0
		updateClock = true
	end

	local now = os.clock()
	for _, player in ipairs(Players:GetPlayers()) do
		local data = playerData[player]
		local rt = runtimeByPlayer[player]
		local char = player.Character
		local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not data or not rt or not hrp or not hum or hum.Health <= 0 then
			continue
		end

		local pos = hrp.Position
		local curStage = (player:GetAttribute("CurrentStage") :: number?) or 0
		local finished = (player:GetAttribute("Finished") :: boolean?) == true

		-- Track grounded safe position before any void fall (for 3rd-fall Robux rescue)
		if hum.FloorMaterial ~= Enum.Material.Air and pos.Y > (ParkourConfig.PROGRESS_MIN_Y - 12) and (now - rt.lastSafeSample) >= 0.45 then
			local safe = true
			if rt.slimeFolder then
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Include
				rp.FilterDescendantsInstances = { rt.slimeFolder }
				if workspace:Raycast(pos, Vector3.new(0, -4.5, 0), rp) then
					safe = false
				end
			end
			if safe then
				rt.lastSafeSample = now
				rt.lastSafeCF = hrp.CFrame
			end
		end

		-- Track Altitude daily quest
		local relAlt = math.max(0, math.floor(pos.Y - ParkourConfig.PROGRESS_MIN_Y))
		if relAlt > rt.maxClimbAlt then
			rt.maxClimbAlt = relAlt
			advanceQuest(data, "Altitude", relAlt, true)
		end

		-- Void Fall Handling + 3rd-Fall Escalating Rescue Offer (5 -> 10 -> 15 R$)
		if pos.Y < ParkourConfig.VOID_RESET_Y then
			if (now - rt.lastVoidAt) >= 1.5 then
				rt.lastVoidAt = now
				rt.fallCount += 1
				teleportToStage(player, curStage)

				if rt.fallCount % 3 == 0 then
					rt.rescueCount += 1
					local tierIdx = math.min(rt.rescueCount, #ParkourConfig.RESCUE_COSTS)
					local cost = ParkourConfig.RESCUE_COSTS[tierIdx]
					rt.pendingRescueCost = cost
					rt.pendingRescueCF = rt.lastSafeCF or hrp.CFrame
					RescuePromptEvent:FireClient(player, {
						cost = cost,
						fallCount = rt.fallCount,
						nextCost = ParkourConfig.RESCUE_COSTS[math.min(rt.rescueCount + 1, #ParkourConfig.RESCUE_COSTS)],
					})
				end
				syncProfile(player)
			end
			continue
		end

		if updateClock and not finished then
			local startClock = (player:GetAttribute("RunStartClock") :: number?) or now
			local ls = player:FindFirstChild("leaderstats")
			local tv = ls and ls:FindFirstChild("Time")
			if tv and tv:IsA("StringValue") then
				tv.Value = formatTimeMMSS(now - startClock)
			end
		end

		-- Checkpoints (strict anti-skip lock: lower checkpoint never downgrades current stage!)
		for _, cp in ipairs(ParkourConfig.CHECKPOINTS) do
			if cp.stage > 0 then
				local dx = pos.X - cp.pos.X
				local dz = pos.Z - cp.pos.Z
				local dy = pos.Y - cp.pos.Y
				if (dx * dx + dz * dz) <= 18.0 and dy >= -1.0 and dy <= 8.5 then
					if cp.stage > curStage then
						curStage = cp.stage
						player:SetAttribute("CurrentStage", cp.stage)
						local ls = player:FindFirstChild("leaderstats")
						local sv = ls and ls:FindFirstChild("Stage")
						if sv and sv:IsA("IntValue") then sv.Value = cp.stage end

						local coinAward = math.round(50 * getCoinMult(data))
						data.coins += coinAward
						advanceQuest(data, "Checkpoints", 1, false)
						syncProfile(player)

						-- Celebratory Multi-Color Fireworks at Checkpoint
						spawnFireworkBurst(cp.pos + Vector3.new(0, 3.0, 0), Color3.fromRGB(255, 224, 96), Color3.fromRGB(115, 225, 255), 36)
						spawnFireworkBurst(cp.pos + Vector3.new(0, 6.5, 0), Color3.fromRGB(255, 110, 145), Color3.fromRGB(145, 255, 175), 30)
						CheckpointEvent:FireClient(player, {
							stage = cp.stage,
							label = cp.label,
							coinsAwarded = coinAward,
						})
						break
					elseif cp.stage < curStage and (now - rt.lastLockedNotify) > 4.0 then
						rt.lastLockedNotify = now
						CheckpointEvent:FireClient(player, {
							locked = true,
							hitStage = cp.stage,
							currentStage = curStage,
						})
						break
					end
				end
			end
		end

		-- Summit Finish Plates
		if not finished then
			for _, fpos in ipairs(ParkourConfig.FINISH_PLATES) do
				local dx = pos.X - fpos.X
				local dz = pos.Z - fpos.Z
				local dy = pos.Y - fpos.Y
				if (dx * dx + dz * dz) <= 20.0 and dy >= -1.0 and dy <= 9.0 then
					player:SetAttribute("Finished", true)
					player:SetAttribute("HasClearedMap", true)
					local startClock = (player:GetAttribute("RunStartClock") :: number?) or now
					local elapsed = now - startClock
					local isNewBest = (data.bestSeconds <= 0) or (elapsed < data.bestSeconds)
					if isNewBest then
						data.bestSeconds = elapsed
					end
					data.clears += 1

					local mult = getCoinMult(data)
					local coinAward = math.round(600 * mult) + (isNewBest and math.round(300 * mult) or 0)
					data.coins += coinAward
					advanceQuest(data, "Finishes", 1, false)
					syncProfile(player)

					local ls = player:FindFirstChild("leaderstats")
					local tv = ls and ls:FindFirstChild("Time")
					if tv and tv:IsA("StringValue") then tv.Value = formatTimeMMSS(elapsed) end

					spawnFireworkBurst(fpos + Vector3.new(0, 4.0, 0), Color3.fromRGB(95, 255, 145), Color3.fromRGB(255, 255, 255), 55)
					spawnFireworkBurst(fpos + Vector3.new(2, 9.0, -2), Color3.fromRGB(255, 210, 90), Color3.fromRGB(255, 110, 170), 50)
					spawnFireworkBurst(fpos + Vector3.new(-2, 11.0, 2), Color3.fromRGB(110, 220, 255), Color3.fromRGB(255, 240, 150), 50)

					local timeStr = formatBestTime(elapsed)
					CheckpointEvent:FireClient(player, {
						finished = true,
						elapsed = elapsed,
						timeStr = timeStr,
						isNewBest = isNewBest,
						coinsAwarded = coinAward,
					})
					ServerBroadcast:FireAllClients({
						kind = "Winner",
						playerName = player.DisplayName,
						timeStr = timeStr,
						isNewBest = isNewBest,
						text = string.format("%s COMPLETED CHRISTMAS PARKOUR IN %s!", player.DisplayName, timeStr),
					})
					break
				end
			end
		end
	end
end)

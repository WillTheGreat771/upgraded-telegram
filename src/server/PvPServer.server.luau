--!strict
-- Server-authoritative Deproved 1K Minecraft PvP System
-- Handles: 9-slot hotbar + 27-slot backpack + offhand + full Diamond Armor,
-- third-person welded Blender MeshParts on RightHand/LeftHand, melee + crits + shield block,
-- Totem of Undying saves, Ender Pearl, Bow, Splash Potion of Healing, Golden Apple, MLG Water Bucket,
-- XP/leveling (kills + parkour stages), and coin rewards.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")

local PvPConfig = require(ReplicatedStorage:WaitForChild("PvPConfig"))
local PvPItemsFolder = ReplicatedStorage:WaitForChild("PvPItems")

-- Ensure PvPRemotes Folder
local remotesFolder = ReplicatedStorage:FindFirstChild("PvPRemotes") :: Folder?
if not remotesFolder then
	local f = Instance.new("Folder")
	f.Name = "PvPRemotes"
	f.Parent = ReplicatedStorage
	remotesFolder = f
end
assert(remotesFolder, "PvPRemotes missing")

local function ensureRemoteEvent(name: string): RemoteEvent
	local ex = remotesFolder:FindFirstChild(name)
	if ex and ex:IsA("RemoteEvent") then
		return ex
	elseif ex then
		ex:Destroy()
	end
	local re = Instance.new("RemoteEvent")
	re.Name = name
	re.Parent = remotesFolder
	return re
end

local AttackRequest = ensureRemoteEvent("AttackRequest")
local UseItemRequest = ensureRemoteEvent("UseItemRequest")
local SelectSlotRequest = ensureRemoteEvent("SelectSlotRequest")
local SwapSlotsRequest = ensureRemoteEvent("SwapSlotsRequest")
local SwapOffhandRequest = ensureRemoteEvent("SwapOffhandRequest")
local TogglePvPRequest = ensureRemoteEvent("TogglePvPRequest")
local SetBlockingRequest = ensureRemoteEvent("SetBlockingRequest")
local PvPStateSync = ensureRemoteEvent("PvPStateSync")
local CombatEffectEvent = ensureRemoteEvent("CombatEffectEvent")

type SlotEntry = PvPConfig.SlotEntry

type PlayerPvPState = {
	hotbar: { [number]: SlotEntry? },
	backpack: { [number]: SlotEntry? },
	offhand: SlotEntry?,
	activeSlot: number,
	hp: number,
	absorption: number,
	food: number,
	armor: number,
	xp: number,
	level: number,
	kills: number,
	pvpEnabled: boolean,
	isBlocking: boolean,
	lastAttackAt: number,
	lastUseAt: number,
	lastDamagedAt: number,
	lastStageSeen: number,
}

local states: { [Player]: PlayerPvPState } = {}

local function cloneSlot(e: SlotEntry?): SlotEntry?
	if not e then return nil end
	return { id = e.id, count = e.count }
end

local function serializeState(st: PlayerPvPState)
	local hb: { [string]: SlotEntry? } = {}
	for i = 1, 9 do
		hb[tostring(i)] = cloneSlot(st.hotbar[i])
	end
	local bp: { [string]: SlotEntry? } = {}
	for i = 1, 27 do
		if st.backpack[i] then
			bp[tostring(i)] = cloneSlot(st.backpack[i])
		end
	end
	return {
		hotbar = hb,
		backpack = bp,
		offhand = cloneSlot(st.offhand),
		activeSlot = st.activeSlot,
		hp = st.hp,
		maxHp = PvPConfig.MAX_HEALTH,
		absorption = st.absorption,
		food = st.food,
		armor = st.armor,
		xp = st.xp,
		xpNeeded = PvPConfig.xpForLevel(st.level),
		level = st.level,
		kills = st.kills,
		pvpEnabled = st.pvpEnabled,
		isBlocking = st.isBlocking,
	}
end

local function syncPlayer(player: Player)
	local st = states[player]
	if not st or not player.Parent then return end
	PvPStateSync:FireClient(player, serializeState(st))
end

local function addXp(player: Player, amount: number)
	local st = states[player]
	if not st or amount <= 0 then return end
	st.xp += amount
	local needed = PvPConfig.xpForLevel(st.level)
	while st.xp >= needed do
		st.xp -= needed
		st.level += 1
		needed = PvPConfig.xpForLevel(st.level)
	end
	syncPlayer(player)
end

-- Welds the real Blender 3D MeshPart onto the character's RightHand / LeftHand for third-person replication
local function clearWeldedProp(char: Model, propName: string)
	local old = char:FindFirstChild(propName)
	if old then old:Destroy() end
end

local function attachHandProp(char: Model, itemId: string?, isOffhand: boolean)
	local propName = isOffhand and "PvPOffhandProp" or "PvPMainhandProp"
	clearWeldedProp(char, propName)
	if not itemId or itemId == "" then return end
	local def = PvPConfig.ITEMS[itemId]
	if not def or not def.meshName then return end
	local template = PvPItemsFolder:FindFirstChild(def.meshName)
	if not template or not template:IsA("MeshPart") then return end

	local handName = isOffhand and "LeftHand" or "RightHand"
	local hand = char:FindFirstChild(handName) or char:FindFirstChild(isOffhand and "Left Arm" or "Right Arm")
	if not hand or not hand:IsA("BasePart") then return end

	local clone = template:Clone()
	clone.Name = propName
	clone.Anchored = false
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	clone.CastShadow = false
	clone.Massless = true

	-- Natural Minecraft third-person hold orientation relative to RightHand / LeftHand
	local gripOffset: CFrame
	if def.category == "Sword" or def.category == "Axe" or def.category == "Tool" then
		local rotY = isOffhand and math.rad(-90) or math.rad(90)
		gripOffset = CFrame.new(0, -0.05, -0.18) * CFrame.Angles(math.rad(-42), rotY, math.rad(0))
	elseif def.category == "Shield" then
		local sideX = isOffhand and -0.24 or 0.24
		gripOffset = CFrame.new(sideX, 0.05, -0.22) * CFrame.Angles(0, math.rad(isOffhand and 90 or -90), 0)
	elseif def.category == "Bow" then
		gripOffset = CFrame.new(0, 0.0, -0.18) * CFrame.Angles(0, math.rad(90), math.rad(15))
	else
		clone.Size = clone.Size * 0.78
		gripOffset = CFrame.new(0, 0.06, -0.28) * CFrame.Angles(0, math.rad(isOffhand and 180 or 0), 0)
	end

	clone.CFrame = hand.CFrame * gripOffset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = clone
	weld.Parent = clone
	clone.Parent = char
end

local function refreshHeldProps(player: Player)
	local st = states[player]
	local char = player.Character
	if not st or not char then return end
	local mainEntry = st.hotbar[st.activeSlot]
	attachHandProp(char, mainEntry and mainEntry.id or nil, false)
	attachHandProp(char, st.offhand and st.offhand.id or nil, true)
end

local function findContainerAndSlot(st: PlayerPvPState, kind: string, idx: number): (any, any)
	if kind == "hotbar" and idx >= 1 and idx <= 9 then
		return st.hotbar, idx
	elseif kind == "backpack" and idx >= 1 and idx <= 27 then
		return st.backpack, idx
	end
	return nil, nil
end

local function consumeItem(st: PlayerPvPState, slotKind: string, slotIdx: number, count: number?)
	local amt = count or 1
	if slotKind == "hotbar" then
		local e = st.hotbar[slotIdx]
		if not e then return end
		e.count -= amt
		if e.count <= 0 then
			st.hotbar[slotIdx] = nil
		end
	elseif slotKind == "offhand" then
		local e = st.offhand
		if not e then return end
		e.count -= amt
		if e.count <= 0 then
			st.offhand = nil
		end
	elseif slotKind == "backpack" then
		local e = st.backpack[slotIdx]
		if not e then return end
		e.count -= amt
		if e.count <= 0 then
			st.backpack[slotIdx] = nil
		end
	end
end

local function findItemSlot(st: PlayerPvPState, itemId: string): (string?, number?)
	for i = 1, 9 do
		local e = st.hotbar[i]
		if e and e.id == itemId and e.count > 0 then
			return "hotbar", i
		end
	end
	for i = 1, 27 do
		local e = st.backpack[i]
		if e and e.id == itemId and e.count > 0 then
			return "backpack", i
		end
	end
	if st.offhand and st.offhand.id == itemId and st.offhand.count > 0 then
		return "offhand", 0
	end
	return nil, nil
end

local function applyDamage(victim: Player, rawDamage: number, attacker: Player?, knockDir: Vector3?, knockMag: number?, bypassShield: boolean?)
	local vState = states[victim]
	local vChar = victim.Character
	local vHum = vChar and vChar:FindFirstChildOfClass("Humanoid")
	local vHrp = vChar and (vChar:FindFirstChild("HumanoidRootPart") :: BasePart?)
	if not vState or not vChar or not vHum or not vHrp or vHum.Health <= 0 then return end

	local dmg = rawDamage
	-- Full Diamond Armor reduces PvP damage by 40%
	if attacker then
		dmg *= (1 - PvPConfig.ARMOR_REDUCTION * (vState.armor / PvPConfig.MAX_ARMOR))
	end
	-- Shield / Sword blocking
	local activeEntry = vState.hotbar[vState.activeSlot]
	local isHoldingShield = (vState.offhand ~= nil and vState.offhand.id == "shield")
		or (activeEntry ~= nil and activeEntry.id == "shield")
	if vState.isBlocking and not bypassShield then
		local red = isHoldingShield and PvPConfig.SHIELD_REDUCTION or 0.35
		dmg *= (1 - red)
	end
	dmg = math.max(1, math.round(dmg * 10) / 10)

	-- Absorb first
	local remaining = dmg
	if vState.absorption > 0 then
		local absorbed = math.min(vState.absorption, remaining)
		vState.absorption -= absorbed
		remaining -= absorbed
	end
	vState.hp = math.max(0, vState.hp - remaining)
	vState.lastDamagedAt = os.clock()

	-- Apply crisp Minecraft knockback
	if knockDir and knockMag and knockMag > 0 then
		local flat = Vector3.new(knockDir.X, 0, knockDir.Z)
		if flat.Magnitude > 0.01 then
			flat = flat.Unit
		else
			flat = Vector3.new(0, 0, -1)
		end
		local kbMult = vState.isBlocking and 0.35 or 1.0
		vHrp.AssemblyLinearVelocity = Vector3.new(
			flat.X * knockMag * kbMult,
			math.max(vHrp.AssemblyLinearVelocity.Y, 13.5 * kbMult),
			flat.Z * knockMag * kbMult
		)
	end

	-- Totem of Undying check on lethal hit
	if vState.hp <= 0 then
		local saved = false
		local activeEntry = vState.hotbar[vState.activeSlot]
		if vState.offhand and vState.offhand.id == "totem_of_undying" then
			consumeItem(vState, "offhand", 0, 1)
			saved = true
		elseif activeEntry and activeEntry.id == "totem_of_undying" then
			consumeItem(vState, "hotbar", vState.activeSlot, 1)
			saved = true
		end
		if saved then
			vState.hp = PvPConfig.TOTEM_HEAL
			vState.absorption = math.min(PvPConfig.MAX_ABSORPTION, math.max(vState.absorption, PvPConfig.TOTEM_ABSORB))
			vHum.Health = math.max(40, vHum.MaxHealth * (vState.hp / PvPConfig.MAX_HEALTH))
			refreshHeldProps(victim)
			syncPlayer(victim)
			CombatEffectEvent:FireAllClients({ kind = "Totem", pos = vHrp.Position, targetUserId = victim.UserId })
			return
		end

		-- True defeat
		vHum.Health = 0
		if attacker and attacker ~= victim then
			local aState = states[attacker]
			if aState then
				aState.kills += 1
				addXp(attacker, PvPConfig.KILL_XP)
				-- Award parkour coins cleanly if leaderstats exists
				local ls = attacker:FindFirstChild("leaderstats")
				local coinsVal = ls and ls:FindFirstChild("Coins")
				if coinsVal and coinsVal:IsA("IntValue") then
					coinsVal.Value += PvPConfig.KILL_COINS
				end
			end
			CombatEffectEvent:FireAllClients({ kind = "Kill", killer = attacker.DisplayName, victim = victim.DisplayName, pos = vHrp.Position })
		end
	else
		vHum.Health = math.max(1, vHum.MaxHealth * (vState.hp / PvPConfig.MAX_HEALTH))
		CombatEffectEvent:FireAllClients({ kind = "Hit", pos = vHrp.Position, targetUserId = victim.UserId })
	end
	syncPlayer(victim)
end

-- Simple server-side projectile simulation on Heartbeat (Pearls, Arrows, Splash Potions)
type Projectile = {
	part: BasePart,
	pos: Vector3,
	vel: Vector3,
	gravity: number,
	owner: Player,
	kind: string,
	damage: number,
	spawnedAt: number,
}
local projectiles: { Projectile } = {}

RunService.Heartbeat:Connect(function(dt: number)
	local now = os.clock()
	local i = 1
	while i <= #projectiles do
		local pr = projectiles[i]
		if not pr.part.Parent or (now - pr.spawnedAt) > 6 then
			if pr.part.Parent then pr.part:Destroy() end
			table.remove(projectiles, i)
		else
			local nextVel = pr.vel + Vector3.new(0, -pr.gravity * dt, 0)
			local nextPos = pr.pos + nextVel * dt
			local rayParams = RaycastParams.new()
			rayParams.FilterType = Enum.RaycastFilterType.Exclude
			local excl: { Instance } = { pr.part }
			if pr.owner.Character then table.insert(excl, pr.owner.Character) end
			rayParams.FilterDescendantsInstances = excl

			local hit = workspace:Raycast(pr.pos, nextPos - pr.pos, rayParams)
			if hit then
				local hitPos = hit.Position
				if pr.kind == "Pearl" then
					local char = pr.owner.Character
					local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
					local st = states[pr.owner]
					if hrp and st then
						hrp.CFrame = CFrame.new(hitPos + hit.Normal * 1.5 + Vector3.new(0, 2.2, 0))
						hrp.AssemblyLinearVelocity = Vector3.zero
						-- Non-lethal 1-heart teleport damage
						if st.hp > PvPConfig.PEARL_SELF_DAMAGE then
							st.hp -= PvPConfig.PEARL_SELF_DAMAGE
							local hum = char:FindFirstChildOfClass("Humanoid")
							if hum then hum.Health = math.max(1, hum.MaxHealth * (st.hp / PvPConfig.MAX_HEALTH)) end
							syncPlayer(pr.owner)
						end
					end
					CombatEffectEvent:FireAllClients({ kind = "Pearl", pos = hitPos })
				elseif pr.kind == "Potion" then
					for _, plr in ipairs(Players:GetPlayers()) do
						local pChar = plr.Character
						local pHrp = pChar and (pChar:FindFirstChild("HumanoidRootPart") :: BasePart?)
						local pSt = states[plr]
						if pHrp and pSt and (pHrp.Position - hitPos).Magnitude <= 10.5 then
							pSt.hp = math.min(PvPConfig.MAX_HEALTH, pSt.hp + PvPConfig.POTION_HEAL)
							local hum = pChar:FindFirstChildOfClass("Humanoid")
							if hum then hum.Health = math.max(1, hum.MaxHealth * (pSt.hp / PvPConfig.MAX_HEALTH)) end
							syncPlayer(plr)
						end
					end
					CombatEffectEvent:FireAllClients({ kind = "Potion", pos = hitPos })
				elseif pr.kind == "Arrow" then
					local hitChar = hit.Instance:FindFirstAncestorOfClass("Model")
					local victim = hitChar and Players:GetPlayerFromCharacter(hitChar)
					local aSt = states[pr.owner]
					local vSt = victim and states[victim]
					if victim and victim ~= pr.owner and aSt and vSt and aSt.pvpEnabled and vSt.pvpEnabled then
						applyDamage(victim, pr.damage, pr.owner, pr.vel.Unit, 22, false)
					end
					CombatEffectEvent:FireAllClients({ kind = "Crit", pos = hitPos })
				end
				pr.part:Destroy()
				table.remove(projectiles, i)
			else
				pr.pos = nextPos
				pr.vel = nextVel
				pr.part.CFrame = CFrame.lookAt(pr.pos, pr.pos + pr.vel)
				i += 1
			end
		end
	end

	-- Gentle Minecraft natural HP regen when not recently hit & food high
	for plr, st in pairs(states) do
		if st.hp > 0 and st.hp < PvPConfig.MAX_HEALTH and st.food >= 18 and (now - st.lastDamagedAt) >= 4.0 then
			st.lastDamagedAt = now - 1.5
			st.hp = math.min(PvPConfig.MAX_HEALTH, st.hp + 1)
			syncPlayer(plr)
		end
	end
end)

local function spawnProjectile(owner: Player, kind: string, origin: Vector3, dir: Vector3, speed: number, gravity: number, damage: number)
	local p = Instance.new("Part")
	p.Name = "PvPProj_" .. kind
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	if kind == "Pearl" then
		p.Size = Vector3.new(0.7, 0.7, 0.7)
		p.Color = Color3.fromRGB(32, 210, 240)
		p.Shape = Enum.PartType.Ball
	elseif kind == "Potion" then
		p.Size = Vector3.new(0.65, 0.75, 0.65)
		p.Color = Color3.fromRGB(238, 42, 62)
		p.Shape = Enum.PartType.Ball
	else
		p.Size = Vector3.new(0.18, 0.18, 1.8)
		p.Color = Color3.fromRGB(162, 118, 66)
	end
	p.CFrame = CFrame.new(origin)
	p.Parent = workspace

	table.insert(projectiles, {
		part = p,
		pos = origin,
		vel = dir.Unit * speed,
		gravity = gravity,
		owner = owner,
		kind = kind,
		damage = damage,
		spawnedAt = os.clock(),
	})
end

-- Remote Handlers
SelectSlotRequest.OnServerEvent:Connect(function(player: Player, slotIdx: any)
	local st = states[player]
	if not st or typeof(slotIdx) ~= "number" then return end
	local idx = math.floor(slotIdx)
	if idx < 1 or idx > 9 then return end
	st.activeSlot = idx
	st.isBlocking = false
	refreshHeldProps(player)
	syncPlayer(player)
end)

SwapOffhandRequest.OnServerEvent:Connect(function(player: Player)
	local st = states[player]
	if not st then return end
	local curMain = st.hotbar[st.activeSlot]
	st.hotbar[st.activeSlot] = st.offhand
	st.offhand = curMain
	st.isBlocking = false
	refreshHeldProps(player)
	syncPlayer(player)
end)

SwapSlotsRequest.OnServerEvent:Connect(function(player: Player, fromKind: any, fromIdx: any, toKind: any, toIdx: any)
	local st = states[player]
	if not st then return end
	if typeof(fromKind) ~= "string" or typeof(toKind) ~= "string" then return end
	local fi = typeof(fromIdx) == "number" and math.floor(fromIdx) or 0
	local ti = typeof(toIdx) == "number" and math.floor(toIdx) or 0

	if fromKind == "offhand" and toKind == "offhand" then return end
	if fromKind == "offhand" then
		local tc, tKey = findContainerAndSlot(st, toKind, ti)
		if not tc then return end
		local tmp = st.offhand
		st.offhand = tc[tKey]
		tc[tKey] = tmp
	elseif toKind == "offhand" then
		local fc, fKey = findContainerAndSlot(st, fromKind, fi)
		if not fc then return end
		local tmp = st.offhand
		st.offhand = fc[fKey]
		fc[fKey] = tmp
	else
		local fc, fKey = findContainerAndSlot(st, fromKind, fi)
		local tc, tKey = findContainerAndSlot(st, toKind, ti)
		if not fc or not tc then return end
		local tmp = fc[fKey]
		fc[fKey] = tc[tKey]
		tc[tKey] = tmp
	end
	refreshHeldProps(player)
	syncPlayer(player)
end)

TogglePvPRequest.OnServerEvent:Connect(function(player: Player)
	local st = states[player]
	if not st then return end
	st.pvpEnabled = not st.pvpEnabled
	st.isBlocking = false
	syncPlayer(player)
end)

SetBlockingRequest.OnServerEvent:Connect(function(player: Player, active: any)
	local st = states[player]
	if not st then return end
	st.isBlocking = (active == true)
end)

AttackRequest.OnServerEvent:Connect(function(player: Player, targetUserId: any, lookDir: any)
	local st = states[player]
	if not st then return end
	local now = os.clock()
	local mainEntry = st.hotbar[st.activeSlot]
	local def = (mainEntry and PvPConfig.ITEMS[mainEntry.id]) or nil
	local cd = def and math.max(0.22, def.cooldown * 0.85) or 0.35
	if (now - st.lastAttackAt) < cd then return end
	st.lastAttackAt = now

	if not st.pvpEnabled then return end
	local char = player.Character
	local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hrp or not hum or hum.Health <= 0 then return end

	local victim: Player? = nil
	if typeof(targetUserId) == "number" then
		victim = Players:GetPlayerByUserId(targetUserId)
	end
	if not victim or victim == player then return end
	local vSt = states[victim]
	local vChar = victim.Character
	local vHrp = vChar and (vChar:FindFirstChild("HumanoidRootPart") :: BasePart?)
	if not vSt or not vSt.pvpEnabled or not vChar or not vHrp then return end

	local reach = (def and def.reach > 0) and def.reach or 10.5
	if (vHrp.Position - hrp.Position).Magnitude > (reach + 1.5) then return end

	local baseDmg = (def and def.damage > 0) and def.damage or 2
	local kb = (def and def.knockback > 0) and def.knockback or 16
	-- Minecraft airborne critical hit check (falling while airborne)
	local isCrit = (hum.FloorMaterial == Enum.Material.Air and hrp.AssemblyLinearVelocity.Y < -1.2)
	if isCrit then
		baseDmg *= 1.5
		CombatEffectEvent:FireAllClients({ kind = "Crit", pos = vHrp.Position + Vector3.new(0, 1.2, 0) })
	end
	local dir = (typeof(lookDir) == "Vector3" and lookDir.Magnitude > 0.01) and lookDir.Unit or (vHrp.Position - hrp.Position).Unit
	local bypassShield = (def ~= nil and def.category == "Axe")
	applyDamage(victim, baseDmg, player, dir, kb, bypassShield)
end)

UseItemRequest.OnServerEvent:Connect(function(player: Player, aimDir: any, drawAlpha: any)
	local st = states[player]
	if not st then return end
	local now = os.clock()
	local mainEntry = st.hotbar[st.activeSlot]
	if not mainEntry then return end
	local def = PvPConfig.ITEMS[mainEntry.id]
	if not def then return end
	if (now - st.lastUseAt) < def.cooldown * 0.75 then return end

	local char = player.Character
	local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hrp or not hum or hum.Health <= 0 then return end

	local dir = (typeof(aimDir) == "Vector3" and aimDir.Magnitude > 0.01) and aimDir.Unit or hrp.CFrame.LookVector
	local eyePos = hrp.Position + Vector3.new(0, 1.6, 0)

	if def.category == "Pearl" then
		st.lastUseAt = now
		consumeItem(st, "hotbar", st.activeSlot, 1)
		spawnProjectile(player, "Pearl", eyePos + dir * 2.0, dir + Vector3.new(0, 0.14, 0), 92, 58, 0)
		refreshHeldProps(player)
		syncPlayer(player)
	elseif def.category == "Potion" then
		st.lastUseAt = now
		consumeItem(st, "hotbar", st.activeSlot, 1)
		spawnProjectile(player, "Potion", eyePos + dir * 2.0, dir + Vector3.new(0, 0.18, 0), 48, 52, 0)
		refreshHeldProps(player)
		syncPlayer(player)
	elseif def.category == "Bow" then
		local arrowKind, arrowSlot = findItemSlot(st, "arrow")
		if not arrowKind or not arrowSlot then return end
		st.lastUseAt = now
		local pwr = math.clamp(typeof(drawAlpha) == "number" and drawAlpha or 0.75, 0.2, 1.0)
		consumeItem(st, arrowKind, arrowSlot, 1)
		local dmg = 5 + math.round(pwr * 9)
		spawnProjectile(player, "Arrow", eyePos + dir * 2.2, dir + Vector3.new(0, 0.05, 0), 65 + pwr * 95, 36, dmg)
		syncPlayer(player)
	elseif def.category == "Food" then
		st.lastUseAt = now
		consumeItem(st, "hotbar", st.activeSlot, 1)
		st.hp = math.min(PvPConfig.MAX_HEALTH, st.hp + PvPConfig.GAPPLE_HEAL)
		st.food = PvPConfig.MAX_FOOD
		st.absorption = math.min(PvPConfig.MAX_ABSORPTION, math.max(st.absorption, PvPConfig.GAPPLE_ABSORB))
		hum.Health = math.max(1, hum.MaxHealth * (st.hp / PvPConfig.MAX_HEALTH))
		CombatEffectEvent:FireAllClients({ kind = "Heal", pos = hrp.Position })
		refreshHeldProps(player)
		syncPlayer(player)
	elseif def.category == "Bucket" then
		st.lastUseAt = now
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = { char }
		local hit = workspace:Raycast(eyePos, dir * def.reach, rayParams)
		if hit then
			local wp = Instance.new("Part")
			wp.Name = "TempMLGWater"
			wp.Anchored = true
			wp.CanCollide = false
			wp.CanQuery = false
			wp.CanTouch = true
			wp.CastShadow = false
			wp.Material = Enum.Material.Glass
			wp.Color = Color3.fromRGB(48, 128, 245)
			wp.Transparency = 0.42
			wp.Size = Vector3.new(3.5, 3.5, 3.5)
			wp.CFrame = CFrame.new(hit.Position + hit.Normal * 1.75)
			wp.Parent = workspace
			wp.Touched:Connect(function(other: BasePart)
				local oChar = other.Parent
				local oHrp = oChar and (oChar:FindFirstChild("HumanoidRootPart") :: BasePart?)
				if oHrp and oHrp.AssemblyLinearVelocity.Y < -10 then
					oHrp.AssemblyLinearVelocity = Vector3.new(oHrp.AssemblyLinearVelocity.X * 0.6, 2, oHrp.AssemblyLinearVelocity.Z * 0.6)
				end
			end)
			Debris:AddItem(wp, 4.0)
		end
	end
end)

local function setupPlayer(player: Player)
	local st: PlayerPvPState = {
		hotbar = PvPConfig.createDefaultHotbar(),
		backpack = PvPConfig.createDefaultBackpack(),
		offhand = PvPConfig.DEFAULT_OFFHAND and { id = PvPConfig.DEFAULT_OFFHAND.id, count = PvPConfig.DEFAULT_OFFHAND.count } or nil,
		activeSlot = 1,
		hp = PvPConfig.MAX_HEALTH,
		absorption = 0,
		food = PvPConfig.MAX_FOOD,
		armor = PvPConfig.MAX_ARMOR,
		xp = 0,
		level = 1,
		kills = 0,
		pvpEnabled = true,
		isBlocking = false,
		lastAttackAt = 0,
		lastUseAt = 0,
		lastDamagedAt = 0,
		lastStageSeen = 0,
	}
	states[player] = st

	-- Hook parkour Stage progress to grant +15 XP when climbing stages
	task.spawn(function()
		local ls = player:WaitForChild("leaderstats", 10)
		local stageVal = ls and ls:WaitForChild("Stage", 10)
		if stageVal and stageVal:IsA("IntValue") then
			st.lastStageSeen = stageVal.Value
			stageVal.Changed:Connect(function(newStage: number)
				if newStage > st.lastStageSeen then
					st.lastStageSeen = newStage
					addXp(player, PvPConfig.STAGE_XP)
				elseif newStage == 0 then
					st.lastStageSeen = 0
				end
			end)
		end
	end)

	player.CharacterAdded:Connect(function(char: Model)
		local curSt = states[player]
		if not curSt then return end
		curSt.hp = PvPConfig.MAX_HEALTH
		curSt.absorption = 0
		curSt.food = PvPConfig.MAX_FOOD
		curSt.isBlocking = false
		task.delay(0.25, function()
			if char.Parent and player.Parent then
				refreshHeldProps(player)
				syncPlayer(player)
			end
		end)
	end)

	if player.Character then
		task.delay(0.25, function()
			if player.Parent then
				refreshHeldProps(player)
				syncPlayer(player)
			end
		end)
	end
end

Players.PlayerAdded:Connect(setupPlayer)
for _, plr in ipairs(Players:GetPlayers()) do
	setupPlayer(plr)
end

Players.PlayerRemoving:Connect(function(player: Player)
	states[player] = nil
end)

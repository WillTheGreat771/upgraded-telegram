--!strict
-- Deproved 1K Minecraft PvP Client Controller
-- Binds directly to StarterGui.MinecraftPvPHud cloned into PlayerGui.
-- Wires: 1-9 hotbar, Scroll Wheel, F (offhand swap), E (inventory), LMB (attack + swing),
-- RMB (block/bow/pearl/potion/gapple/water bucket), click-to-swap Inventory, tooltips,
-- hearts/absorption/armor/food/XP sync, and crit/splash/totem VFX.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local AssetIds = require(ReplicatedStorage:WaitForChild("AssetIds"))
local PvPConfig = require(ReplicatedStorage:WaitForChild("PvPConfig"))
local ViewmodelController = require(script.Parent:WaitForChild("ViewmodelController"))

local remotes = ReplicatedStorage:WaitForChild("PvPRemotes")
local AttackRequest = remotes:WaitForChild("AttackRequest") :: RemoteEvent
local UseItemRequest = remotes:WaitForChild("UseItemRequest") :: RemoteEvent
local SelectSlotRequest = remotes:WaitForChild("SelectSlotRequest") :: RemoteEvent
local SwapSlotsRequest = remotes:WaitForChild("SwapSlotsRequest") :: RemoteEvent
local SwapOffhandRequest = remotes:WaitForChild("SwapOffhandRequest") :: RemoteEvent
local TogglePvPRequest = remotes:WaitForChild("TogglePvPRequest") :: RemoteEvent
local SetBlockingRequest = remotes:WaitForChild("SetBlockingRequest") :: RemoteEvent
local PvPStateSync = remotes:WaitForChild("PvPStateSync") :: RemoteEvent
local CombatEffectEvent = remotes:WaitForChild("CombatEffectEvent") :: RemoteEvent

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local hud = playerGui:WaitForChild("MinecraftPvPHud") :: ScreenGui

local hudIds = AssetIds.PvPHud :: { [string]: string }
local texIds = AssetIds.PvPTextures :: { [string]: string }

-- Resolve UI refs
local attackBg = hud:WaitForChild("AttackBarBg") :: Frame
local attackFill = attackBg:WaitForChild("AttackBarFill") :: Frame
local bottomRoot = hud:WaitForChild("BottomHudRoot") :: Frame
local itemNameLbl = bottomRoot:WaitForChild("ItemNameLabel") :: TextLabel
local statusArea = bottomRoot:WaitForChild("StatusArea") :: Frame
local armorRow = statusArea:WaitForChild("ArmorRow") :: Frame
local heartsRow = statusArea:WaitForChild("HeartsRow") :: Frame
local absorbRow = statusArea:WaitForChild("AbsorbRow") :: Frame
local hungerRow = statusArea:WaitForChild("HungerRow") :: Frame
local xpBarBg = statusArea:WaitForChild("XPBarBg") :: ImageLabel
local xpBarFill = xpBarBg:WaitForChild("XPBarFill") :: Frame
local xpLevelLbl = statusArea:WaitForChild("XPLevelLabel") :: TextLabel
local hotbarBar = bottomRoot:WaitForChild("HotbarBar") :: Frame
local selectionFrame = hotbarBar:WaitForChild("SelectionFrame") :: Frame
local offhandSlot = bottomRoot:WaitForChild("OffhandSlot") :: Frame

local invPanel = hud:WaitForChild("InventoryPanel") :: Frame
local headerBar = invPanel:WaitForChild("HeaderBar") :: Frame
local pvpToggleBtn = headerBar:WaitForChild("PvPToggleBtn") :: TextButton
local closeBtn = headerBar:WaitForChild("CloseBtn") :: TextButton
local topRow = invPanel:WaitForChild("TopRow") :: Frame
local armorCol = topRow:WaitForChild("ArmorColumn") :: Frame
local playerCard = topRow:WaitForChild("PlayerCard") :: Frame
local avatarThumb = playerCard:WaitForChild("AvatarThumb") :: ImageLabel
local playerNameLbl = playerCard:WaitForChild("PlayerNameLabel") :: TextLabel
local statsLbl = playerCard:WaitForChild("StatsLabel") :: TextLabel
local offCont = topRow:WaitForChild("OffhandContainer") :: Frame
local offhandInvSlot = offCont:WaitForChild("OffhandInvSlot") :: TextButton
local mainGrid = invPanel:WaitForChild("MainGrid") :: Frame
local hbGrid = invPanel:WaitForChild("HotbarGrid") :: Frame
local tooltip = hud:WaitForChild("TooltipFrame") :: Frame
local ttTitle = tooltip:WaitForChild("Title") :: TextLabel
local ttSub = tooltip:WaitForChild("Subtext") :: TextLabel
local cursorItem = hud:WaitForChild("CursorItem") :: ImageLabel

-- Populate avatar thumbnail on Inventory PlayerCard
playerNameLbl.Text = player.DisplayName
task.spawn(function()
	local ok, img = pcall(function()
		return Players:GetUserThumbnailAsync(player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size150x150)
	end)
	if ok and img then
		avatarThumb.Image = img
	end
end)

type SlotEntry = PvPConfig.SlotEntry

local state = {
	hotbar = PvPConfig.createDefaultHotbar() :: { [number]: SlotEntry? },
	backpack = PvPConfig.createDefaultBackpack() :: { [number]: SlotEntry? },
	offhand = (PvPConfig.DEFAULT_OFFHAND and { id = PvPConfig.DEFAULT_OFFHAND.id, count = PvPConfig.DEFAULT_OFFHAND.count } or nil) :: SlotEntry?,
	activeSlot = 1,
	hp = 20,
	maxHp = 20,
	absorption = 0,
	food = 20,
	armor = 20,
	xp = 0,
	xpNeeded = 60,
	level = 1,
	kills = 0,
	pvpEnabled = true,
	isBlocking = false,
}

local isInvOpen = false
local heldPick: { kind: string, idx: number, entry: SlotEntry }? = nil
local selectedInvSlot: { kind: string, idx: number }? = nil
local lastAttackTime = 0
local attackCooldownDur = 0.48
local isHoldingRMB = false
local bowDrawStart = 0
local swordSwingTrack: AnimationTrack? = nil

local function ensureSwingTrack()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return nil end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then return nil end
	if swordSwingTrack and swordSwingTrack.Parent == animator then
		return swordSwingTrack
	end
	local animId = (AssetIds.Animations :: { [string]: string }).SwordSwing
	if not animId or animId == "" then return nil end
	local anim = Instance.new("Animation")
	anim.Name = "MotionPlus_SwordSwing"
	anim.AnimationId = animId
	local ok, tr = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	if ok and tr then
		tr.Priority = Enum.AnimationPriority.Action
		tr.Looped = false
		swordSwingTrack = tr
		return tr
	end
	return nil
end

player.CharacterAdded:Connect(function()
	swordSwingTrack = nil
end)

local function setSlotVisual(btnOrFrame: Instance, entry: SlotEntry?)
	local icon = btnOrFrame:FindFirstChild("Icon") :: ImageLabel?
	local countLbl = btnOrFrame:FindFirstChild("CountLabel") :: TextLabel?
	if entry then
		local def = PvPConfig.ITEMS[entry.id]
		local tid = (def and texIds[def.iconKey]) or ""
		if icon then
			icon.Image = tid
			icon.Visible = (tid ~= "")
		end
		if countLbl then
			countLbl.Text = (entry.count > 1) and tostring(entry.count) or ""
		end
	else
		if icon then
			icon.Image = ""
			icon.Visible = false
		end
		if countLbl then
			countLbl.Text = ""
		end
	end
end

local function setSlotSelectedVisual(btn: Instance?, selected: boolean)
	if not btn then return end
	local sel = btn:FindFirstChild("SelectionHighlight") :: GuiObject?
	if sel then
		sel.Visible = selected
	end
	local inner = btn:FindFirstChild("InnerTint") :: GuiObject?
	if inner then
		inner.Visible = selected
	end
end

local ARMOR_SLOTS = { "ArmorSlot_Helmet", "ArmorSlot_Chestplate", "ArmorSlot_Leggings", "ArmorSlot_Boots" }

local function updateInvSelectionHighlights()
	local target = heldPick or selectedInvSlot
	for i = 1, 27 do
		local btn = mainGrid:FindFirstChild("InvSlot_" .. i)
		local isSel = (target ~= nil and target.kind == "backpack" and target.idx == i)
		setSlotSelectedVisual(btn, isSel)
	end
	for i = 1, 9 do
		local btn = hbGrid:FindFirstChild("HotbarInvSlot_" .. i)
		local isSel = (target ~= nil and target.kind == "hotbar" and target.idx == i)
		setSlotSelectedVisual(btn, isSel)
	end
	setSlotSelectedVisual(offhandInvSlot, target ~= nil and target.kind == "offhand")
	for i, slotName in ipairs(ARMOR_SLOTS) do
		local btn = armorCol:FindFirstChild(slotName)
		setSlotSelectedVisual(btn, target ~= nil and target.kind == "armor" and target.idx == i)
	end
end

local function refreshUI()
	-- Selection frame
	selectionFrame.Position = UDim2.fromOffset((state.activeSlot - 1) * 60, 0)

	-- Hotbar + Inventory Hotbar mirror
	for i = 1, 9 do
		local hbBtn = hotbarBar:FindFirstChild("Slot_" .. i)
		if hbBtn then setSlotVisual(hbBtn, state.hotbar[i]) end
		local invHbBtn = hbGrid:FindFirstChild("HotbarInvSlot_" .. i)
		if invHbBtn then setSlotVisual(invHbBtn, state.hotbar[i]) end
	end

	-- Main backpack 27 slots
	for i = 1, 27 do
		local btn = mainGrid:FindFirstChild("InvSlot_" .. i)
		if btn then setSlotVisual(btn, state.backpack[i]) end
	end

	-- Offhand
	setSlotVisual(offhandSlot, state.offhand)
	setSlotVisual(offhandInvSlot, state.offhand)

	-- Active Item Label
	local activeEntry = state.hotbar[state.activeSlot]
	local activeDef = activeEntry and PvPConfig.ITEMS[activeEntry.id]
	itemNameLbl.Text = activeDef and activeDef.name or ""

	-- Sync dual-hand 3D Blender Viewmodel
	ViewmodelController.setPvPItems(
		activeEntry and activeEntry.id or "",
		state.offhand and state.offhand.id or ""
	)

	-- Hearts (10 containers, half/full)
	for i = 1, 10 do
		local hf = heartsRow:FindFirstChild("Heart_" .. i)
		local fill = hf and hf:FindFirstChild("Fill") :: ImageLabel?
		if fill then
			local threshFull = i * 2
			local threshHalf = i * 2 - 1
			if state.hp >= threshFull then
				fill.Image = hudIds.HeartFull
				fill.Visible = true
			elseif state.hp >= threshHalf then
				fill.Image = hudIds.HeartHalf
				fill.Visible = true
			else
				fill.Visible = false
			end
		end
	end

	-- Golden Absorption hearts
	for i = 1, 8 do
		local ah = absorbRow:FindFirstChild("Absorb_" .. i) :: ImageLabel?
		if ah then
			ah.Visible = (state.absorption >= i * 2 - 1)
		end
	end

	-- Armor row
	for i = 1, 10 do
		local ar = armorRow:FindFirstChild("Armor_" .. i) :: ImageLabel?
		if ar then
			if state.armor >= i * 2 then
				ar.Image = hudIds.ArmorFull
			elseif state.armor >= i * 2 - 1 then
				ar.Image = hudIds.ArmorHalf
			else
				ar.Image = hudIds.ArmorEmpty
			end
		end
	end

	-- Hunger row
	for i = 1, 10 do
		local ff = hungerRow:FindFirstChild("Food_" .. i)
		local fill = ff and ff:FindFirstChild("Fill") :: ImageLabel?
		if fill then
			if state.food >= i * 2 then
				fill.Image = hudIds.FoodFull
				fill.Visible = true
			elseif state.food >= i * 2 - 1 then
				fill.Image = hudIds.FoodHalf
				fill.Visible = true
			else
				fill.Visible = false
			end
		end
	end

	-- XP Bar + Green Level text
	local xpRatio = math.clamp(state.xpNeeded > 0 and (state.xp / state.xpNeeded) or 0, 0, 1)
	xpBarFill.Size = UDim2.new(xpRatio, 0, 1, 0)
	xpLevelLbl.Text = tostring(state.level)

	-- PvP Toggle Button & Stats
	pvpToggleBtn.Text = state.pvpEnabled and "PvP: ON" or "PvP: OFF"
	pvpToggleBtn.BackgroundColor3 = state.pvpEnabled and Color3.fromRGB(46, 148, 86) or Color3.fromRGB(168, 52, 56)
	statsLbl.Text = string.format(
		"HP: %.0f/%d\nArmor: %d/20\nKills: %d\nLevel: %d",
		state.hp, state.maxHp, state.armor, state.kills, state.level
	)
	updateInvSelectionHighlights()
end

local function setInventoryOpen(open: boolean)
	isInvOpen = open
	invPanel.Visible = open
	if open then
		selectedInvSlot = { kind = "hotbar", idx = state.activeSlot }
		updateInvSelectionHighlights()
	else
		heldPick = nil
		selectedInvSlot = nil
		cursorItem.Visible = false
		tooltip.Visible = false
		updateInvSelectionHighlights()
	end
	player:SetAttribute("PvPInventoryOpen", open)
end

-- Inventory Slot Interaction (click-to-pickup, click-to-swap)
local function getEntryAt(kind: string, idx: number): SlotEntry?
	if kind == "hotbar" then return state.hotbar[idx]
	elseif kind == "backpack" then return state.backpack[idx]
	elseif kind == "offhand" then return state.offhand
	end
	return nil
end

local function onSlotClicked(kind: string, idx: number)
	if not isInvOpen then return end
	if kind == "armor" then
		heldPick = nil
		cursorItem.Visible = false
		selectedInvSlot = { kind = kind, idx = idx }
		updateInvSelectionHighlights()
		return
	end
	if not heldPick then
		local entry = getEntryAt(kind, idx)
		selectedInvSlot = { kind = kind, idx = idx }
		if entry then
			heldPick = { kind = kind, idx = idx, entry = entry }
			local def = PvPConfig.ITEMS[entry.id]
			cursorItem.Image = (def and texIds[def.iconKey]) or ""
			cursorItem.Visible = (cursorItem.Image ~= "")
		end
		updateInvSelectionHighlights()
	else
		if not (heldPick.kind == kind and heldPick.idx == idx) then
			SwapSlotsRequest:FireServer(heldPick.kind, heldPick.idx, kind, idx)
			-- Optimistic local swap for snappy zero-lag feel
			local a = getEntryAt(heldPick.kind, heldPick.idx)
			local b = getEntryAt(kind, idx)
			if heldPick.kind == "hotbar" then state.hotbar[heldPick.idx] = b
			elseif heldPick.kind == "backpack" then state.backpack[heldPick.idx] = b
			elseif heldPick.kind == "offhand" then state.offhand = b end
			if kind == "hotbar" then state.hotbar[idx] = a
			elseif kind == "backpack" then state.backpack[idx] = a
			elseif kind == "offhand" then state.offhand = a end
			refreshUI()
		end
		heldPick = nil
		selectedInvSlot = { kind = kind, idx = idx }
		cursorItem.Visible = false
		updateInvSelectionHighlights()
	end
end

local function wireInvSlot(btn: TextButton, kind: string, idx: number)
	local hoverTint = btn:FindFirstChild("HoverTint") :: GuiObject?
	btn.MouseButton1Click:Connect(function()
		onSlotClicked(kind, idx)
	end)
	btn.MouseEnter:Connect(function()
		if not isInvOpen then return end
		if hoverTint then hoverTint.Visible = true end
		local entry = getEntryAt(kind, idx)
		local def = entry and PvPConfig.ITEMS[entry.id]
		if def then
			ttTitle.Text = def.name
			ttSub.Text = def.desc
			tooltip.Visible = true
		else
			tooltip.Visible = false
		end
	end)
	btn.MouseLeave:Connect(function()
		if hoverTint then hoverTint.Visible = false end
		tooltip.Visible = false
	end)
end

for i = 1, 27 do
	local btn = mainGrid:FindFirstChild("InvSlot_" .. i)
	if btn and btn:IsA("TextButton") then
		wireInvSlot(btn, "backpack", i)
	end
end
for i = 1, 9 do
	local btn = hbGrid:FindFirstChild("HotbarInvSlot_" .. i)
	if btn and btn:IsA("TextButton") then
		wireInvSlot(btn, "hotbar", i)
	end
	local hbBtn = hotbarBar:FindFirstChild("Slot_" .. i)
	if hbBtn and hbBtn:IsA("TextButton") then
		hbBtn.MouseButton1Click:Connect(function()
			state.activeSlot = i
			SelectSlotRequest:FireServer(i)
			refreshUI()
		end)
	end
end
for i, slotName in ipairs(ARMOR_SLOTS) do
	local btn = armorCol:FindFirstChild(slotName)
	if btn and btn:IsA("TextButton") then
		wireInvSlot(btn, "armor", i)
	end
end
wireInvSlot(offhandInvSlot, "offhand", 0)

pvpToggleBtn.MouseButton1Click:Connect(function()
	TogglePvPRequest:FireServer()
end)

closeBtn.MouseButton1Click:Connect(function()
	setInventoryOpen(false)
end)

-- Track tooltip & held cursor item cleanly in Inventory
RunService.RenderStepped:Connect(function()
	if isInvOpen then
		local mPos = UserInputService:GetMouseLocation()
		if cursorItem.Visible then
			cursorItem.Position = UDim2.fromOffset(mPos.X, mPos.Y)
		end
		if tooltip.Visible then
			tooltip.Position = UDim2.fromOffset(mPos.X + 14, mPos.Y - 12)
		end
	end

	-- Attack cooldown bar beneath Crosshair
	local elapsed = os.clock() - lastAttackTime
	if elapsed < attackCooldownDur then
		attackBg.Visible = true
		attackFill.Size = UDim2.new(math.clamp(elapsed / attackCooldownDur, 0, 1), 0, 1, 0)
	else
		attackBg.Visible = false
	end

	-- Bow draw progress
	if isHoldingRMB and bowDrawStart > 0 then
		ViewmodelController.setBowDraw(math.clamp((os.clock() - bowDrawStart) / 0.85, 0, 1))
	end
end)

-- Helper: raycast enemy player under crosshair for melee attacks
local function findMeleeTarget(): (number?, Vector3)
	local cam = workspace.CurrentCamera
	if not cam then return nil, Vector3.new(0, 0, -1) end
	local origin = cam.CFrame.Position
	local dir = cam.CFrame.LookVector
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = player.Character and { player.Character } or {}
	local hit = workspace:Raycast(origin, dir * 12, rp)
	if hit and hit.Instance then
		local mdl = hit.Instance:FindFirstAncestorOfClass("Model")
		local target = mdl and Players:GetPlayerFromCharacter(mdl)
		if target and target ~= player then
			return target.UserId, dir
		end
	end
	return nil, dir
end

-- Keybindings & Combat Inputs
local SLOT_KEYS = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
}

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	local kc = input.KeyCode
	if kc == Enum.KeyCode.Escape and isInvOpen then
		setInventoryOpen(false)
		return
	end
	if gameProcessed then return end

	if kc == Enum.KeyCode.E then
		setInventoryOpen(not isInvOpen)
		return
	end
	if isInvOpen then return end

	local slotNum = SLOT_KEYS[kc]
	if slotNum then
		state.activeSlot = slotNum
		SelectSlotRequest:FireServer(slotNum)
		refreshUI()
		return
	end

	if kc == Enum.KeyCode.F then
		SwapOffhandRequest:FireServer()
		local tmp = state.hotbar[state.activeSlot]
		state.hotbar[state.activeSlot] = state.offhand
		state.offhand = tmp
		refreshUI()
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		local activeEntry = state.hotbar[state.activeSlot]
		local def = activeEntry and PvPConfig.ITEMS[activeEntry.id]
		attackCooldownDur = def and def.cooldown or 0.48
		lastAttackTime = os.clock()
		ViewmodelController.triggerSwing()
		local tr = ensureSwingTrack()
		if tr then
			tr:Play(0.04, 1.0, 1.05)
		end
		local targetUid, dir = findMeleeTarget()
		AttackRequest:FireServer(targetUid, dir)
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		isHoldingRMB = true
		local activeEntry = state.hotbar[state.activeSlot]
		local def = activeEntry and PvPConfig.ITEMS[activeEntry.id]
		local offDef = state.offhand and PvPConfig.ITEMS[state.offhand.id]
		local cam = workspace.CurrentCamera
		local dir = cam and cam.CFrame.LookVector or Vector3.new(0, 0, -1)

		if def and (def.category == "Shield" or def.category == "Sword") then
			ViewmodelController.setBlocking(true)
			SetBlockingRequest:FireServer(true)
		elseif def and def.category == "Bow" then
			bowDrawStart = os.clock()
		elseif def and (def.category == "Pearl" or def.category == "Potion" or def.category == "Bucket") then
			UseItemRequest:FireServer(dir, 1.0)
		elseif def and def.category == "Food" then
			ViewmodelController.triggerUseAnim("Food")
			UseItemRequest:FireServer(dir, 1.0)
		elseif offDef and offDef.category == "Shield" then
			ViewmodelController.setBlocking(true)
			SetBlockingRequest:FireServer(true)
		end
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		isHoldingRMB = false
		if bowDrawStart > 0 then
			local drawA = math.clamp((os.clock() - bowDrawStart) / 0.85, 0.2, 1.0)
			bowDrawStart = 0
			ViewmodelController.setBowDraw(0)
			local cam = workspace.CurrentCamera
			if cam then
				UseItemRequest:FireServer(cam.CFrame.LookVector, drawA)
			end
		end
		ViewmodelController.setBlocking(false)
		SetBlockingRequest:FireServer(false)
	end
end)

UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed or isInvOpen then return end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local delta = input.Position.Z
		if delta ~= 0 then
			local step = delta > 0 and -1 or 1
			local nextSlot = ((state.activeSlot - 1 + step) % 9) + 1
			state.activeSlot = nextSlot
			SelectSlotRequest:FireServer(nextSlot)
			refreshUI()
		end
	end
end)

-- Server State Sync
PvPStateSync.OnClientEvent:Connect(function(payload: { [string]: any })
	local hb: { [number]: SlotEntry? } = {}
	if payload.hotbar then
		for i = 1, 9 do
			hb[i] = payload.hotbar[tostring(i)]
		end
	end
	local bp: { [number]: SlotEntry? } = {}
	if payload.backpack then
		for i = 1, 27 do
			bp[i] = payload.backpack[tostring(i)]
		end
	end
	state.hotbar = hb
	state.backpack = bp
	state.offhand = payload.offhand
	state.activeSlot = payload.activeSlot or 1
	state.hp = payload.hp or 20
	state.maxHp = payload.maxHp or 20
	state.absorption = payload.absorption or 0
	state.food = payload.food or 20
	state.armor = payload.armor or 20
	state.xp = payload.xp or 0
	state.xpNeeded = payload.xpNeeded or 60
	state.level = payload.level or 1
	state.kills = payload.kills or 0
	state.pvpEnabled = (payload.pvpEnabled ~= false)
	refreshUI()
end)

-- Crisp Minecraft Combat Particles (Crit stars, Potion splash, Totem burst, Pearl puff)
CombatEffectEvent.OnClientEvent:Connect(function(info: { [string]: any })
	if not info or not info.pos then return end
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.4, 0.4, 0.4)
	anchor.Position = info.pos
	anchor.Parent = workspace

	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 0
	pe.Speed = NumberRange.new(6, 14)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Lifetime = NumberRange.new(0.35, 0.65)
	pe.Size = NumberSequence.new(0.35, 0)
	if info.kind == "Crit" then
		pe.Texture = hudIds.CritParticle or ""
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 224, 130))
		pe.Parent = anchor
		pe:Emit(10)
	elseif info.kind == "Totem" then
		pe.Texture = hudIds.CritParticle or ""
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 232, 82), Color3.fromRGB(76, 240, 128))
		pe.Speed = NumberRange.new(10, 22)
		pe.Lifetime = NumberRange.new(0.6, 1.2)
		pe.Parent = anchor
		pe:Emit(36)
	elseif info.kind == "Potion" then
		pe.Texture = hudIds.HeartFull or ""
		pe.Color = ColorSequence.new(Color3.fromRGB(248, 56, 76))
		pe.Parent = anchor
		pe:Emit(18)
	elseif info.kind == "Pearl" then
		pe.Color = ColorSequence.new(Color3.fromRGB(76, 224, 255), Color3.fromRGB(168, 96, 255))
		pe.Parent = anchor
		pe:Emit(20)
	elseif info.kind == "Heal" then
		pe.Texture = hudIds.HeartAbsorb or ""
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 214, 72))
		pe.Parent = anchor
		pe:Emit(10)
	end
	Debris:AddItem(anchor, 1.5)
end)

-- Initial render matching Sword.webp immediately
refreshUI()

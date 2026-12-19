--!strict
-- Step 5: Build StarterGui.MinecraftPvPHud directly inside Roblox Studio Explorer.
-- Safe to re-run (replaces any existing StarterGui.MinecraftPvPHud cleanly).
-- Uses AssetIds.PvPTextures & AssetIds.PvPHud so every sprite is pre-populated and crisp Pixelated.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local AssetIds = require(ReplicatedStorage:WaitForChild("AssetIds"))
local PvPConfig = require(ReplicatedStorage:WaitForChild("PvPConfig"))

local existing = StarterGui:FindFirstChild("MinecraftPvPHud")
if existing then
	existing:Destroy()
end

local hudIds = AssetIds.PvPHud :: { [string]: string }
local texIds = AssetIds.PvPTextures :: { [string]: string }

local gui = Instance.new("ScreenGui")
gui.Name = "MinecraftPvPHud"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 10
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = StarterGui

-- Helper: crisp pixelated ImageLabel
local function makePixelImg(parent: Instance, name: string, img: string, size: UDim2, pos: UDim2, z: number?): ImageLabel
	local lbl = Instance.new("ImageLabel")
	lbl.Name = name
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Image = img
	lbl.ResampleMode = Enum.ResamplerMode.Pixelated
	lbl.ScaleType = Enum.ScaleType.Stretch
	lbl.Size = size
	lbl.Position = pos
	lbl.ZIndex = z or 2
	lbl.Parent = parent
	return lbl
end

local function makeStroke(parent: Instance, color: Color3, thick: number, trans: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = thick
	st.Transparency = trans or 0
	st.Parent = parent
	return st
end

-- ============================================================================
-- 1. Crosshair + Attack Cooldown Bar
-- ============================================================================
local crosshair = makePixelImg(
	gui,
	"Crosshair",
	hudIds.Crosshair or "",
	UDim2.fromOffset(26, 26),
	UDim2.new(0.5, 0, 0.5, 0),
	15
)
crosshair.AnchorPoint = Vector2.new(0.5, 0.5)

local attackBg = Instance.new("Frame")
attackBg.Name = "AttackBarBg"
attackBg.AnchorPoint = Vector2.new(0.5, 0)
attackBg.Position = UDim2.new(0.5, 0, 0.5, 18)
attackBg.Size = UDim2.fromOffset(38, 4)
attackBg.BackgroundColor3 = Color3.fromRGB(16, 18, 22)
attackBg.BackgroundTransparency = 0.25
attackBg.BorderSizePixel = 0
attackBg.ZIndex = 15
attackBg.Visible = false
attackBg.Parent = gui

local attackFill = Instance.new("Frame")
attackFill.Name = "AttackBarFill"
attackFill.Size = UDim2.fromScale(1, 1)
attackFill.BackgroundColor3 = Color3.fromRGB(235, 245, 255)
attackFill.BorderSizePixel = 0
attackFill.ZIndex = 16
attackFill.Parent = attackBg

-- ============================================================================
-- 2. BottomHudRoot (Hotbar + Offhand + Hearts + Armor + Hunger + Cyan XP Bar)
-- ============================================================================
local bottomRoot = Instance.new("Frame")
bottomRoot.Name = "BottomHudRoot"
bottomRoot.AnchorPoint = Vector2.new(0.5, 1)
bottomRoot.Position = UDim2.new(0.5, 0, 1, -10)
bottomRoot.Size = UDim2.fromOffset(546, 134)
bottomRoot.BackgroundTransparency = 1
bottomRoot.BorderSizePixel = 0
bottomRoot.ZIndex = 4
bottomRoot.Parent = gui

-- Held Item Name (above status bars)
local itemNameLbl = Instance.new("TextLabel")
itemNameLbl.Name = "ItemNameLabel"
itemNameLbl.AnchorPoint = Vector2.new(0.5, 1)
itemNameLbl.Position = UDim2.new(0.5, 0, 0, -6)
itemNameLbl.Size = UDim2.fromOffset(340, 24)
itemNameLbl.BackgroundTransparency = 1
itemNameLbl.Font = Enum.Font.GothamBold
itemNameLbl.TextSize = 16
itemNameLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
itemNameLbl.Text = "Diamond Sword"
itemNameLbl.ZIndex = 6
makeStroke(itemNameLbl, Color3.fromRGB(0, 0, 0), 1.6, 0.2)
itemNameLbl.Parent = bottomRoot

-- StatusArea (ArmorRow, HeartsRow, HungerRow, XPBar, XPLevelLabel)
local statusArea = Instance.new("Frame")
statusArea.Name = "StatusArea"
statusArea.Position = UDim2.fromOffset(0, 0)
statusArea.Size = UDim2.fromOffset(546, 62)
statusArea.BackgroundTransparency = 1
statusArea.BorderSizePixel = 0
statusArea.ZIndex = 5
statusArea.Parent = bottomRoot

-- ArmorRow (top-left, 10 icons)
local armorRow = Instance.new("Frame")
armorRow.Name = "ArmorRow"
armorRow.Position = UDim2.fromOffset(0, -4)
armorRow.Size = UDim2.fromOffset(220, 22)
armorRow.BackgroundTransparency = 1
armorRow.ZIndex = 6
armorRow.Parent = statusArea

for i = 1, 10 do
	makePixelImg(
		armorRow,
		"Armor_" .. i,
		hudIds.ArmorFull or "",
		UDim2.fromOffset(22, 22),
		UDim2.fromOffset((i - 1) * 21, 0),
		7
	)
end

-- HeartsRow (below ArmorRow, left, 10 heart containers)
local heartsRow = Instance.new("Frame")
heartsRow.Name = "HeartsRow"
heartsRow.Position = UDim2.fromOffset(0, 20)
heartsRow.Size = UDim2.fromOffset(220, 22)
heartsRow.BackgroundTransparency = 1
heartsRow.ZIndex = 6
heartsRow.Parent = statusArea

for i = 1, 10 do
	local hFrame = Instance.new("Frame")
	hFrame.Name = "Heart_" .. i
	hFrame.BackgroundTransparency = 1
	hFrame.Size = UDim2.fromOffset(22, 22)
	hFrame.Position = UDim2.fromOffset((i - 1) * 21, 0)
	hFrame.ZIndex = 6
	hFrame.Parent = heartsRow
	makePixelImg(hFrame, "Bg", hudIds.HeartBg or "", UDim2.fromScale(1, 1), UDim2.new(), 6)
	makePixelImg(hFrame, "Fill", hudIds.HeartFull or "", UDim2.fromScale(1, 1), UDim2.new(), 7)
end

-- AbsorptionRow (golden hearts directly above/overlaying hearts when active)
local absorbRow = Instance.new("Frame")
absorbRow.Name = "AbsorbRow"
absorbRow.Position = UDim2.fromOffset(0, -28)
absorbRow.Size = UDim2.fromOffset(220, 22)
absorbRow.BackgroundTransparency = 1
absorbRow.ZIndex = 6
absorbRow.Parent = statusArea

for i = 1, 8 do
	local ah = makePixelImg(
		absorbRow,
		"Absorb_" .. i,
		hudIds.HeartAbsorb or "",
		UDim2.fromOffset(22, 22),
		UDim2.fromOffset((i - 1) * 21, 0),
		7
	)
	ah.Visible = false
end

-- HungerRow (bottom-right, 10 drumsticks)
local hungerRow = Instance.new("Frame")
hungerRow.Name = "HungerRow"
hungerRow.Position = UDim2.fromOffset(334, 20)
hungerRow.Size = UDim2.fromOffset(212, 22)
hungerRow.BackgroundTransparency = 1
hungerRow.ZIndex = 6
hungerRow.Parent = statusArea

for i = 1, 10 do
	local fFrame = Instance.new("Frame")
	fFrame.Name = "Food_" .. i
	fFrame.BackgroundTransparency = 1
	fFrame.Size = UDim2.fromOffset(22, 22)
	-- Right-to-left fill order matching Minecraft
	fFrame.Position = UDim2.fromOffset((10 - i) * 21, 0)
	fFrame.ZIndex = 6
	fFrame.Parent = hungerRow
	makePixelImg(fFrame, "Bg", hudIds.FoodEmpty or "", UDim2.fromScale(1, 1), UDim2.new(), 6)
	makePixelImg(fFrame, "Fill", hudIds.FoodFull or "", UDim2.fromScale(1, 1), UDim2.new(), 7)
end

-- XP Bar (546x15, vibrant cyan-blue matching Sword.webp)
local xpBg = makePixelImg(
	statusArea,
	"XPBarBg",
	hudIds.XPBack or "",
	UDim2.fromOffset(546, 15),
	UDim2.fromOffset(0, 45),
	6
)

local xpClip = Instance.new("Frame")
xpClip.Name = "XPBarFill"
xpClip.BackgroundTransparency = 1
xpClip.BorderSizePixel = 0
xpClip.ClipsDescendants = true
xpClip.Size = UDim2.new(0.65, 0, 1, 0)
xpClip.Position = UDim2.new()
xpClip.ZIndex = 7
xpClip.Parent = xpBg

local xpFillImg = makePixelImg(
	xpClip,
	"FillImage",
	hudIds.XPFill or "",
	UDim2.fromOffset(546, 15),
	UDim2.new(),
	8
)
xpFillImg.ScaleType = Enum.ScaleType.Stretch

-- XP Level Number (bright Minecraft green RGB(128, 255, 32) centered over XP bar)
local xpLevelLbl = Instance.new("TextLabel")
xpLevelLbl.Name = "XPLevelLabel"
xpLevelLbl.AnchorPoint = Vector2.new(0.5, 0.5)
xpLevelLbl.Position = UDim2.new(0.5, 0, 0, 42)
xpLevelLbl.Size = UDim2.fromOffset(100, 26)
xpLevelLbl.BackgroundTransparency = 1
xpLevelLbl.Font = Enum.Font.GothamBlack
xpLevelLbl.TextSize = 20
xpLevelLbl.TextColor3 = Color3.fromRGB(128, 255, 32)
xpLevelLbl.Text = "1"
xpLevelLbl.ZIndex = 10
makeStroke(xpLevelLbl, Color3.fromRGB(0, 0, 0), 2.0, 0)
xpLevelLbl.Parent = statusArea

-- Hotbar (546x66, exact 9-slot spacing matching hotbar.png 182x22 @ 3x)
local hotbar = makePixelImg(
	bottomRoot,
	"HotbarBar",
	hudIds.Hotbar or "",
	UDim2.fromOffset(546, 66),
	UDim2.fromOffset(0, 68),
	5
)

local defaultHotbar = PvPConfig.DEFAULT_HOTBAR
for i = 1, 9 do
	local slotBtn = Instance.new("TextButton")
	slotBtn.Name = "Slot_" .. i
	slotBtn.BackgroundTransparency = 1
	slotBtn.BorderSizePixel = 0
	slotBtn.AutoButtonColor = false
	slotBtn.Text = ""
	slotBtn.Size = UDim2.fromOffset(60, 60)
	slotBtn.Position = UDim2.fromOffset(3 + (i - 1) * 60, 3)
	slotBtn.ZIndex = 7
	slotBtn.Parent = hotbar

	local entry = defaultHotbar[i]
	local def = entry and PvPConfig.ITEMS[entry.id]
	local iconId = (def and texIds[def.iconKey]) or ""
	local icon = makePixelImg(slotBtn, "Icon", iconId, UDim2.fromOffset(44, 44), UDim2.fromOffset(8, 8), 8)
	icon.Visible = (iconId ~= "")

	local countLbl = Instance.new("TextLabel")
	countLbl.Name = "CountLabel"
	countLbl.AnchorPoint = Vector2.new(1, 1)
	countLbl.Position = UDim2.new(1, -4, 1, -2)
	countLbl.Size = UDim2.fromOffset(36, 18)
	countLbl.BackgroundTransparency = 1
	countLbl.Font = Enum.Font.GothamBold
	countLbl.TextSize = 14
	countLbl.TextXAlignment = Enum.TextXAlignment.Right
	countLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	countLbl.Text = (entry and entry.count > 1) and tostring(entry.count) or ""
	countLbl.ZIndex = 9
	makeStroke(countLbl, Color3.fromRGB(0, 0, 0), 1.6, 0)
	countLbl.Parent = slotBtn

	local keyLbl = Instance.new("TextLabel")
	keyLbl.Name = "SlotKey"
	keyLbl.Position = UDim2.fromOffset(4, 2)
	keyLbl.Size = UDim2.fromOffset(14, 12)
	keyLbl.BackgroundTransparency = 1
	keyLbl.Font = Enum.Font.Code
	keyLbl.TextSize = 9
	keyLbl.TextXAlignment = Enum.TextXAlignment.Left
	keyLbl.TextColor3 = Color3.fromRGB(205, 214, 228)
	keyLbl.TextTransparency = 0.45
	keyLbl.Text = tostring(i)
	keyLbl.ZIndex = 9
	keyLbl.Parent = slotBtn
end

-- Selection Highlight (72x69 cyan Deproved frame positioned over Slot 1)
local selFrame = makePixelImg(
	hotbar,
	"SelectionFrame",
	hudIds.HotbarSelect or "",
	UDim2.fromOffset(72, 69),
	UDim2.fromOffset(-3, -3),
	10
)
selFrame.ZIndex = 6

-- Offhand Slot (left of Hotbar, empty by default; press F to swap any item here)
local offhandSlot = makePixelImg(
	bottomRoot,
	"OffhandSlot",
	hudIds.HotbarOffhand or "",
	UDim2.fromOffset(66, 66),
	UDim2.fromOffset(-78, 68),
	5
)
offhandSlot.ScaleType = Enum.ScaleType.Stretch

local offhandDef = PvPConfig.DEFAULT_OFFHAND and PvPConfig.ITEMS[PvPConfig.DEFAULT_OFFHAND.id]
local offhandIconId = (offhandDef and texIds[offhandDef.iconKey]) or ""
local offIcon = makePixelImg(offhandSlot, "Icon", offhandIconId, UDim2.fromOffset(44, 44), UDim2.fromOffset(11, 11), 7)
offIcon.Visible = (offhandIconId ~= "")

local offKey = Instance.new("TextLabel")
offKey.Name = "KeyHint"
offKey.Position = UDim2.fromOffset(6, 4)
offKey.Size = UDim2.fromOffset(16, 14)
offKey.BackgroundTransparency = 1
offKey.Font = Enum.Font.Code
offKey.TextSize = 10
offKey.TextColor3 = Color3.fromRGB(210, 225, 240)
offKey.Text = "F"
offKey.ZIndex = 8
makeStroke(offKey, Color3.fromRGB(0, 0, 0), 1.4, 0)
offKey.Parent = offhandSlot

-- ============================================================================
-- 3. InventoryPanel (Sleek Dark Deproved Theme, Hidden at Start, Toggle 'E')
-- ============================================================================
local invPanel = Instance.new("Frame")
invPanel.Name = "InventoryPanel"
invPanel.AnchorPoint = Vector2.new(0.5, 0.5)
invPanel.Position = UDim2.fromScale(0.5, 0.5)
invPanel.Size = UDim2.fromOffset(564, 456)
invPanel.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
invPanel.BorderSizePixel = 0
invPanel.Visible = false
invPanel.ZIndex = 20
invPanel.Parent = gui

local invCorner = Instance.new("UICorner")
invCorner.CornerRadius = UDim.new(0, 6)
invCorner.Parent = invPanel
makeStroke(invPanel, Color3.fromRGB(78, 92, 118), 2, 0)

-- HeaderBar
local header = Instance.new("Frame")
header.Name = "HeaderBar"
header.Size = UDim2.new(1, 0, 0, 46)
header.BackgroundColor3 = Color3.fromRGB(16, 18, 24)
header.BorderSizePixel = 0
header.ZIndex = 21
header.Parent = invPanel
local hCorner = Instance.new("UICorner")
hCorner.CornerRadius = UDim.new(0, 6)
hCorner.Parent = header

makePixelImg(header, "DeprovedIcon", hudIds.DeprovedBadge or "", UDim2.fromOffset(30, 30), UDim2.fromOffset(12, 8), 22)

local titleLbl = Instance.new("TextLabel")
titleLbl.Name = "TitleLabel"
titleLbl.Position = UDim2.fromOffset(50, 0)
titleLbl.Size = UDim2.fromOffset(240, 46)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.TextSize = 18
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.TextColor3 = Color3.fromRGB(240, 246, 255)
titleLbl.Text = "Deproved Inventory"
titleLbl.ZIndex = 22
titleLbl.Parent = header

local pvpBtn = Instance.new("TextButton")
pvpBtn.Name = "PvPToggleBtn"
pvpBtn.AnchorPoint = Vector2.new(1, 0.5)
pvpBtn.Position = UDim2.new(1, -54, 0.5, 0)
pvpBtn.Size = UDim2.fromOffset(104, 28)
pvpBtn.BackgroundColor3 = Color3.fromRGB(46, 168, 94)
pvpBtn.BorderSizePixel = 0
pvpBtn.Font = Enum.Font.GothamBold
pvpBtn.TextSize = 13
pvpBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
pvpBtn.Text = "PvP: ON"
pvpBtn.ZIndex = 22
local pbCorner = Instance.new("UICorner")
pbCorner.CornerRadius = UDim.new(0, 5)
pbCorner.Parent = pvpBtn
pvpBtn.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseBtn"
closeBtn.AnchorPoint = Vector2.new(1, 0.5)
closeBtn.Position = UDim2.new(1, -12, 0.5, 0)
closeBtn.Size = UDim2.fromOffset(32, 28)
closeBtn.BackgroundColor3 = Color3.fromRGB(42, 46, 58)
closeBtn.BorderSizePixel = 0
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 14
closeBtn.TextColor3 = Color3.fromRGB(220, 228, 242)
closeBtn.Text = "X"
closeBtn.ZIndex = 22
local cbCorner = Instance.new("UICorner")
cbCorner.CornerRadius = UDim.new(0, 5)
cbCorner.Parent = closeBtn
closeBtn.Parent = header

-- Helper to create a crisp Minecraft-style inventory slot button
local function makeInvSlot(parent: Instance, name: string, pos: UDim2, iconId: string?, countText: string?): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(54, 54)
	btn.Position = pos
	btn.BackgroundColor3 = Color3.fromRGB(36, 40, 50)
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = true
	btn.Text = ""
	btn.ZIndex = 22
	makeStroke(btn, Color3.fromRGB(68, 76, 96), 1.5, 0)
	btn.Parent = parent

	local ic = makePixelImg(btn, "Icon", iconId or "", UDim2.fromOffset(40, 40), UDim2.fromOffset(7, 7), 23)
	ic.Visible = (iconId ~= nil and iconId ~= "")

	local ct = Instance.new("TextLabel")
	ct.Name = "CountLabel"
	ct.AnchorPoint = Vector2.new(1, 1)
	ct.Position = UDim2.new(1, -3, 1, -2)
	ct.Size = UDim2.fromOffset(34, 16)
	ct.BackgroundTransparency = 1
	ct.Font = Enum.Font.GothamBold
	ct.TextSize = 12
	ct.TextXAlignment = Enum.TextXAlignment.Right
	ct.TextColor3 = Color3.fromRGB(255, 255, 255)
	ct.Text = countText or ""
	ct.ZIndex = 24
	makeStroke(ct, Color3.fromRGB(0, 0, 0), 1.4, 0)
	ct.Parent = btn

	return btn
end

-- TopRow (ArmorColumn + PlayerCard + OffhandContainer)
local topRow = Instance.new("Frame")
topRow.Name = "TopRow"
topRow.Position = UDim2.fromOffset(18, 56)
topRow.Size = UDim2.fromOffset(528, 138)
topRow.BackgroundTransparency = 1
topRow.ZIndex = 21
topRow.Parent = invPanel

local armorCol = Instance.new("Frame")
armorCol.Name = "ArmorColumn"
armorCol.Size = UDim2.fromOffset(118, 138)
armorCol.BackgroundTransparency = 1
armorCol.ZIndex = 21
armorCol.Parent = topRow

local armorGrid = Instance.new("UIGridLayout")
armorGrid.CellSize = UDim2.fromOffset(54, 54)
armorGrid.CellPadding = UDim2.fromOffset(8, 10)
armorGrid.SortOrder = Enum.SortOrder.LayoutOrder
armorGrid.Parent = armorCol

makeInvSlot(armorCol, "ArmorSlot_Helmet", UDim2.new(), texIds.diamond_helmet, "")
makeInvSlot(armorCol, "ArmorSlot_Chestplate", UDim2.new(), texIds.diamond_chestplate, "")
makeInvSlot(armorCol, "ArmorSlot_Leggings", UDim2.new(), texIds.diamond_leggings, "")
makeInvSlot(armorCol, "ArmorSlot_Boots", UDim2.new(), texIds.diamond_boots, "")

-- PlayerCard
local playerCard = Instance.new("Frame")
playerCard.Name = "PlayerCard"
playerCard.Position = UDim2.fromOffset(130, 0)
playerCard.Size = UDim2.fromOffset(224, 122)
playerCard.BackgroundColor3 = Color3.fromRGB(14, 16, 22)
playerCard.BorderSizePixel = 0
playerCard.ZIndex = 21
local pcCorner = Instance.new("UICorner")
pcCorner.CornerRadius = UDim.new(0, 5)
pcCorner.Parent = playerCard
makeStroke(playerCard, Color3.fromRGB(64, 76, 98), 1.5, 0)
playerCard.Parent = topRow

local avatarImg = Instance.new("ImageLabel")
avatarImg.Name = "AvatarThumb"
avatarImg.Size = UDim2.fromOffset(78, 78)
avatarImg.Position = UDim2.fromOffset(12, 22)
avatarImg.BackgroundColor3 = Color3.fromRGB(26, 30, 40)
avatarImg.BorderSizePixel = 0
avatarImg.Image = ""
avatarImg.ZIndex = 22
local avCorner = Instance.new("UICorner")
avCorner.CornerRadius = UDim.new(0, 5)
avCorner.Parent = avatarImg
avatarImg.Parent = playerCard

local pName = Instance.new("TextLabel")
pName.Name = "PlayerNameLabel"
pName.Position = UDim2.fromOffset(100, 14)
pName.Size = UDim2.fromOffset(116, 22)
pName.BackgroundTransparency = 1
pName.Font = Enum.Font.GothamBold
pName.TextSize = 14
pName.TextXAlignment = Enum.TextXAlignment.Left
pName.TextColor3 = Color3.fromRGB(240, 246, 255)
pName.Text = "Player"
pName.ZIndex = 22
pName.Parent = playerCard

local pStats = Instance.new("TextLabel")
pStats.Name = "StatsLabel"
pStats.Position = UDim2.fromOffset(100, 38)
pStats.Size = UDim2.fromOffset(116, 74)
pStats.BackgroundTransparency = 1
pStats.Font = Enum.Font.Code
pStats.TextSize = 12
pStats.TextXAlignment = Enum.TextXAlignment.Left
pStats.TextYAlignment = Enum.TextYAlignment.Top
pStats.TextColor3 = Color3.fromRGB(168, 198, 224)
pStats.Text = "HP: 20/20\nArmor: 20/20\nKills: 0\nLevel: 1"
pStats.ZIndex = 22
pStats.Parent = playerCard

-- OffhandContainer
local offCont = Instance.new("Frame")
offCont.Name = "OffhandContainer"
offCont.Position = UDim2.fromOffset(368, 0)
offCont.Size = UDim2.fromOffset(160, 122)
offCont.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
offCont.BorderSizePixel = 0
offCont.ZIndex = 21
local ocCorner = Instance.new("UICorner")
ocCorner.CornerRadius = UDim.new(0, 5)
ocCorner.Parent = offCont
makeStroke(offCont, Color3.fromRGB(64, 76, 98), 1.5, 0)
offCont.Parent = topRow

makeInvSlot(offCont, "OffhandInvSlot", UDim2.fromOffset(12, 16), offhandIconId, "")

local offTitle = Instance.new("TextLabel")
offTitle.Position = UDim2.fromOffset(74, 18)
offTitle.Size = UDim2.fromOffset(78, 24)
offTitle.BackgroundTransparency = 1
offTitle.Font = Enum.Font.GothamBold
offTitle.TextSize = 12
offTitle.TextXAlignment = Enum.TextXAlignment.Left
offTitle.TextColor3 = Color3.fromRGB(130, 218, 255)
offTitle.Text = "Offhand (F)"
offTitle.ZIndex = 22
offTitle.Parent = offCont

local tipsLbl = Instance.new("TextLabel")
tipsLbl.Position = UDim2.fromOffset(12, 78)
tipsLbl.Size = UDim2.fromOffset(140, 38)
tipsLbl.BackgroundTransparency = 1
tipsLbl.Font = Enum.Font.Code
tipsLbl.TextSize = 10
tipsLbl.TextWrapped = true
tipsLbl.TextXAlignment = Enum.TextXAlignment.Left
tipsLbl.TextColor3 = Color3.fromRGB(154, 168, 192)
tipsLbl.Text = "Click slots to swap\nE: Close • F: Swap\nLMB: Attack • RMB: Use"
tipsLbl.ZIndex = 22
tipsLbl.Parent = offCont

-- MainGrid (9 cols x 3 rows = 27 backpack slots)
local mainGrid = Instance.new("Frame")
mainGrid.Name = "MainGrid"
mainGrid.Position = UDim2.fromOffset(18, 198)
mainGrid.Size = UDim2.fromOffset(528, 174)
mainGrid.BackgroundTransparency = 1
mainGrid.ZIndex = 21
mainGrid.Parent = invPanel

local mgLayout = Instance.new("UIGridLayout")
mgLayout.CellSize = UDim2.fromOffset(54, 54)
mgLayout.CellPadding = UDim2.fromOffset(5, 5)
mgLayout.FillDirectionMaxCells = 9
mgLayout.SortOrder = Enum.SortOrder.LayoutOrder
mgLayout.Parent = mainGrid

local defaultBP = PvPConfig.createDefaultBackpack()
for i = 1, 27 do
	local entry = defaultBP[i]
	local def = entry and PvPConfig.ITEMS[entry.id]
	local icId = (def and texIds[def.iconKey]) or ""
	local ct = (entry and entry.count > 1) and tostring(entry.count) or ""
	local sl = makeInvSlot(mainGrid, "InvSlot_" .. i, UDim2.new(), icId, ct)
	sl.LayoutOrder = i
end

-- HotbarGrid (9 cols x 1 row = 9 hotbar mirror slots)
local hbGrid = Instance.new("Frame")
hbGrid.Name = "HotbarGrid"
hbGrid.Position = UDim2.fromOffset(18, 384)
hbGrid.Size = UDim2.fromOffset(528, 56)
hbGrid.BackgroundTransparency = 1
hbGrid.ZIndex = 21
hbGrid.Parent = invPanel

local hgLayout = Instance.new("UIGridLayout")
hgLayout.CellSize = UDim2.fromOffset(54, 54)
hgLayout.CellPadding = UDim2.fromOffset(5, 0)
hgLayout.FillDirectionMaxCells = 9
hgLayout.SortOrder = Enum.SortOrder.LayoutOrder
hgLayout.Parent = hbGrid

for i = 1, 9 do
	local entry = defaultHotbar[i]
	local def = entry and PvPConfig.ITEMS[entry.id]
	local icId = (def and texIds[def.iconKey]) or ""
	local ct = (entry and entry.count > 1) and tostring(entry.count) or ""
	local sl = makeInvSlot(hbGrid, "HotbarInvSlot_" .. i, UDim2.new(), icId, ct)
	sl.LayoutOrder = i
end

-- TooltipFrame (Minecraft purple-bordered tooltip)
local tooltip = Instance.new("Frame")
tooltip.Name = "TooltipFrame"
tooltip.Size = UDim2.fromOffset(220, 48)
tooltip.BackgroundColor3 = Color3.fromRGB(16, 4, 24)
tooltip.BackgroundTransparency = 0.06
tooltip.BorderSizePixel = 0
tooltip.Visible = false
tooltip.ZIndex = 40
makeStroke(tooltip, Color3.fromRGB(88, 36, 198), 2, 0)
tooltip.Parent = gui

local ttTitle = Instance.new("TextLabel")
ttTitle.Name = "Title"
ttTitle.Position = UDim2.fromOffset(8, 4)
ttTitle.Size = UDim2.new(1, -16, 0, 20)
ttTitle.BackgroundTransparency = 1
ttTitle.Font = Enum.Font.GothamBold
ttTitle.TextSize = 13
ttTitle.TextXAlignment = Enum.TextXAlignment.Left
ttTitle.TextColor3 = Color3.fromRGB(95, 245, 255)
ttTitle.Text = ""
ttTitle.ZIndex = 41
ttTitle.Parent = tooltip

local ttSub = Instance.new("TextLabel")
ttSub.Name = "Subtext"
ttSub.Position = UDim2.fromOffset(8, 24)
ttSub.Size = UDim2.new(1, -16, 0, 18)
ttSub.BackgroundTransparency = 1
ttSub.Font = Enum.Font.Code
ttSub.TextSize = 11
ttSub.TextXAlignment = Enum.TextXAlignment.Left
ttSub.TextColor3 = Color3.fromRGB(205, 210, 224)
ttSub.Text = ""
ttSub.ZIndex = 41
ttSub.Parent = tooltip

-- CursorItem (follows mouse while dragging/swapping items)
local cursorItem = makePixelImg(gui, "CursorItem", "", UDim2.fromOffset(44, 44), UDim2.new(), 50)
cursorItem.AnchorPoint = Vector2.new(0.5, 0.5)
cursorItem.Visible = false

return "Built StarterGui.MinecraftPvPHud cleanly (" .. tostring(#gui:GetDescendants()) .. " instances)"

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
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.LineJoinMode = Enum.LineJoinMode.Miter
	st.Parent = parent
	return st
end

local function makeTextStroke(parent: Instance, color: Color3, thick: number, trans: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Thickness = thick
	st.Transparency = trans or 0
	st.Parent = parent
	return st
end

-- Helper: crisp flat 90-degree Minecraft 3D pixel bevel borders (no rounded corners)
local function addBevel(parent: Instance, topLeftCol: Color3, botRightCol: Color3, thick: number, z: number)
	local bTop = Instance.new("Frame")
	bTop.Name = "BevelTop"
	bTop.BackgroundColor3 = topLeftCol
	bTop.BorderSizePixel = 0
	bTop.Size = UDim2.new(1, 0, 0, thick)
	bTop.Position = UDim2.new(0, 0, 0, 0)
	bTop.ZIndex = z
	bTop.Parent = parent

	local bLeft = Instance.new("Frame")
	bLeft.Name = "BevelLeft"
	bLeft.BackgroundColor3 = topLeftCol
	bLeft.BorderSizePixel = 0
	bLeft.Size = UDim2.new(0, thick, 1, 0)
	bLeft.Position = UDim2.new(0, 0, 0, 0)
	bLeft.ZIndex = z
	bLeft.Parent = parent

	local bBot = Instance.new("Frame")
	bBot.Name = "BevelBottom"
	bBot.BackgroundColor3 = botRightCol
	bBot.BorderSizePixel = 0
	bBot.Size = UDim2.new(1, 0, 0, thick)
	bBot.Position = UDim2.new(0, 0, 1, -thick)
	bBot.ZIndex = z
	bBot.Parent = parent

	local bRight = Instance.new("Frame")
	bRight.Name = "BevelRight"
	bRight.BackgroundColor3 = botRightCol
	bRight.BorderSizePixel = 0
	bRight.Size = UDim2.new(0, thick, 1, 0)
	bRight.Position = UDim2.new(1, -thick, 0, 0)
	bRight.ZIndex = z
	bRight.Parent = parent
end

-- Helper: crisp lighter-gray beveled selection highlight frame matching dark-mode MC UI reference
local function makeSelectionFrame(parent: Instance, name: string, size: UDim2, pos: UDim2, thick: number, z: number, visible: boolean): Frame
	local sf = Instance.new("Frame")
	sf.Name = name
	sf.Size = size
	sf.Position = pos
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.ZIndex = z
	sf.Visible = visible
	makeStroke(sf, Color3.fromRGB(0, 0, 0), 2, 0)
	addBevel(sf, Color3.fromRGB(204, 204, 204), Color3.fromRGB(154, 154, 154), thick, z)
	sf.Parent = parent
	return sf
end

-- Exact dark-mode Minecraft palette sampled from user reference
local MC_PANEL_BG = Color3.fromRGB(83, 83, 83)        -- #535353
local MC_HEADER_BG = Color3.fromRGB(74, 74, 74)       -- #4A4A4A
local MC_SLOT_BG = Color3.fromRGB(51, 51, 51)         -- #333333
local MC_BEVEL_DARK = Color3.fromRGB(22, 22, 22)      -- #161616 (top-left recessed shadow)
local MC_BEVEL_LIGHT = Color3.fromRGB(107, 107, 107)  -- #6B6B6B (bottom-right recessed highlight)
local MC_PANEL_LIGHT = Color3.fromRGB(125, 125, 125)  -- #7D7D7D (raised panel top-left)
local MC_PANEL_DARK = Color3.fromRGB(38, 38, 38)      -- #262626 (raised panel bottom-right)
local MC_PLAYER_BG = Color3.fromRGB(12, 12, 12)       -- #0C0C0C
local MC_OFFHAND_BG = Color3.fromRGB(72, 72, 72)      -- #484848
local MC_BLACK = Color3.fromRGB(0, 0, 0)              -- #000000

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
makeTextStroke(itemNameLbl, MC_BLACK, 1.6, 0.2)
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
makeTextStroke(xpLevelLbl, MC_BLACK, 2.0, 0)
xpLevelLbl.Parent = statusArea

-- Hotbar (546x66, crisp flat dark-mode Minecraft beveled frame)
local hotbar = Instance.new("Frame")
hotbar.Name = "HotbarBar"
hotbar.BackgroundColor3 = MC_PANEL_BG
hotbar.BorderSizePixel = 0
hotbar.Size = UDim2.fromOffset(546, 66)
hotbar.Position = UDim2.fromOffset(0, 68)
hotbar.ZIndex = 5
makeStroke(hotbar, MC_BLACK, 2, 0)
addBevel(hotbar, MC_PANEL_LIGHT, MC_PANEL_DARK, 2, 5)
hotbar.Parent = bottomRoot

local defaultHotbar = PvPConfig.DEFAULT_HOTBAR
for i = 1, 9 do
	local slotBtn = Instance.new("TextButton")
	slotBtn.Name = "Slot_" .. i
	slotBtn.BackgroundColor3 = MC_SLOT_BG
	slotBtn.BorderSizePixel = 0
	slotBtn.AutoButtonColor = false
	slotBtn.Text = ""
	slotBtn.Size = UDim2.fromOffset(60, 60)
	slotBtn.Position = UDim2.fromOffset(3 + (i - 1) * 60, 3)
	slotBtn.ZIndex = 7
	addBevel(slotBtn, MC_BEVEL_DARK, MC_BEVEL_LIGHT, 2, 7)
	slotBtn.Parent = hotbar

	local entry = defaultHotbar[i]
	local def = entry and PvPConfig.ITEMS[entry.id]
	local iconId = (def and texIds[def.iconKey]) or ""
	local icon = makePixelImg(slotBtn, "Icon", iconId, UDim2.fromOffset(44, 44), UDim2.fromOffset(8, 8), 9)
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
	countLbl.ZIndex = 10
	makeTextStroke(countLbl, MC_BLACK, 1.6, 0)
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
	keyLbl.ZIndex = 10
	keyLbl.Parent = slotBtn
end

-- Selection Highlight (66x66 crisp light-gray beveled square matching dark-mode MC UI reference)
local selFrame = makeSelectionFrame(
	hotbar,
	"SelectionFrame",
	UDim2.fromOffset(66, 66),
	UDim2.fromOffset(0, 0),
	4,
	12,
	true
)

-- Offhand Slot (left of Hotbar, empty by default; press F to swap any item here)
local offhandSlot = Instance.new("Frame")
offhandSlot.Name = "OffhandSlot"
offhandSlot.BackgroundColor3 = MC_PANEL_BG
offhandSlot.BorderSizePixel = 0
offhandSlot.Size = UDim2.fromOffset(66, 66)
offhandSlot.Position = UDim2.fromOffset(-78, 68)
offhandSlot.ZIndex = 5
makeStroke(offhandSlot, MC_BLACK, 2, 0)
addBevel(offhandSlot, MC_PANEL_LIGHT, MC_PANEL_DARK, 2, 5)
offhandSlot.Parent = bottomRoot

local offInner = Instance.new("Frame")
offInner.Name = "InnerBox"
offInner.BackgroundColor3 = MC_SLOT_BG
offInner.BorderSizePixel = 0
offInner.Size = UDim2.fromOffset(58, 58)
offInner.Position = UDim2.fromOffset(4, 4)
offInner.ZIndex = 6
addBevel(offInner, MC_BEVEL_DARK, MC_BEVEL_LIGHT, 2, 6)
offInner.Parent = offhandSlot

local offhandDef = PvPConfig.DEFAULT_OFFHAND and PvPConfig.ITEMS[PvPConfig.DEFAULT_OFFHAND.id]
local offhandIconId = (offhandDef and texIds[offhandDef.iconKey]) or ""
local offIcon = makePixelImg(offhandSlot, "Icon", offhandIconId, UDim2.fromOffset(44, 44), UDim2.fromOffset(11, 11), 8)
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
offKey.ZIndex = 9
makeTextStroke(offKey, MC_BLACK, 1.4, 0)
offKey.Parent = offhandSlot

-- ============================================================================
-- 3. InventoryPanel (Flat Dark-Mode Minecraft Theme, Hidden at Start, Toggle 'E')
-- ============================================================================
local invPanel = Instance.new("Frame")
invPanel.Name = "InventoryPanel"
invPanel.AnchorPoint = Vector2.new(0.5, 0.5)
invPanel.Position = UDim2.fromScale(0.5, 0.5)
invPanel.Size = UDim2.fromOffset(526, 444)
invPanel.BackgroundColor3 = MC_PANEL_BG
invPanel.BorderSizePixel = 0
invPanel.Visible = false
invPanel.ZIndex = 20
invPanel.Parent = gui

makeStroke(invPanel, MC_BLACK, 2, 0)
addBevel(invPanel, MC_PANEL_LIGHT, MC_PANEL_DARK, 2, 20)

-- HeaderBar
local header = Instance.new("Frame")
header.Name = "HeaderBar"
header.Size = UDim2.new(1, -4, 0, 44)
header.Position = UDim2.fromOffset(2, 2)
header.BackgroundColor3 = MC_HEADER_BG
header.BorderSizePixel = 0
header.ZIndex = 21
header.Parent = invPanel

local headerDiv = Instance.new("Frame")
headerDiv.Name = "Divider"
headerDiv.Size = UDim2.new(1, 0, 0, 2)
headerDiv.Position = UDim2.new(0, 0, 1, -2)
headerDiv.BackgroundColor3 = MC_PANEL_DARK
headerDiv.BorderSizePixel = 0
headerDiv.ZIndex = 22
headerDiv.Parent = header

makePixelImg(header, "DeprovedIcon", hudIds.DeprovedBadge or "", UDim2.fromOffset(28, 28), UDim2.fromOffset(12, 7), 22)

local titleLbl = Instance.new("TextLabel")
titleLbl.Name = "TitleLabel"
titleLbl.Position = UDim2.fromOffset(48, 0)
titleLbl.Size = UDim2.fromOffset(220, 42)
titleLbl.BackgroundTransparency = 1
titleLbl.Font = Enum.Font.GothamBlack
titleLbl.TextSize = 18
titleLbl.TextXAlignment = Enum.TextXAlignment.Left
titleLbl.TextColor3 = Color3.fromRGB(240, 240, 240)
titleLbl.Text = "Inventory"
titleLbl.ZIndex = 22
makeTextStroke(titleLbl, MC_BLACK, 1.4, 0.25)
titleLbl.Parent = header

local pvpBtn = Instance.new("TextButton")
pvpBtn.Name = "PvPToggleBtn"
pvpBtn.AnchorPoint = Vector2.new(1, 0.5)
pvpBtn.Position = UDim2.new(1, -50, 0.5, -1)
pvpBtn.Size = UDim2.fromOffset(96, 26)
pvpBtn.BackgroundColor3 = Color3.fromRGB(46, 148, 86)
pvpBtn.BorderSizePixel = 0
pvpBtn.AutoButtonColor = false
pvpBtn.Font = Enum.Font.GothamBold
pvpBtn.TextSize = 12
pvpBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
pvpBtn.Text = "PvP: ON"
pvpBtn.ZIndex = 22
makeStroke(pvpBtn, MC_BLACK, 1.5, 0)
addBevel(pvpBtn, Color3.fromRGB(96, 198, 132), Color3.fromRGB(24, 92, 50), 2, 22)
pvpBtn.Parent = header

local closeBtn = Instance.new("TextButton")
closeBtn.Name = "CloseBtn"
closeBtn.AnchorPoint = Vector2.new(1, 0.5)
closeBtn.Position = UDim2.new(1, -10, 0.5, -1)
closeBtn.Size = UDim2.fromOffset(30, 26)
closeBtn.BackgroundColor3 = MC_SLOT_BG
closeBtn.BorderSizePixel = 0
closeBtn.AutoButtonColor = false
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 13
closeBtn.TextColor3 = Color3.fromRGB(230, 230, 230)
closeBtn.Text = "X"
closeBtn.ZIndex = 22
makeStroke(closeBtn, MC_BLACK, 1.5, 0)
addBevel(closeBtn, MC_BEVEL_LIGHT, MC_BEVEL_DARK, 2, 22)
closeBtn.Parent = header

-- Helper to create a crisp flat dark-mode Minecraft recessed slot button with lighter SelectionHighlight frame
local function makeInvSlot(parent: Instance, name: string, pos: UDim2, iconId: string?, countText: string?): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(54, 54)
	btn.Position = pos
	btn.BackgroundColor3 = MC_SLOT_BG
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = 22
	addBevel(btn, MC_BEVEL_DARK, MC_BEVEL_LIGHT, 2, 23)
	btn.Parent = parent

	-- Subtle inner lighten fill when hovered
	local hoverTint = Instance.new("Frame")
	hoverTint.Name = "HoverTint"
	hoverTint.Size = UDim2.new(1, -4, 1, -4)
	hoverTint.Position = UDim2.fromOffset(2, 2)
	hoverTint.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hoverTint.BackgroundTransparency = 0.88
	hoverTint.BorderSizePixel = 0
	hoverTint.Visible = false
	hoverTint.ZIndex = 24
	hoverTint.Parent = btn

	-- Subtle inner lighter tint when selected
	local innerTint = Instance.new("Frame")
	innerTint.Name = "InnerTint"
	innerTint.Size = UDim2.new(1, -10, 1, -10)
	innerTint.Position = UDim2.fromOffset(5, 5)
	innerTint.BackgroundColor3 = Color3.fromRGB(190, 190, 190)
	innerTint.BackgroundTransparency = 0.82
	innerTint.BorderSizePixel = 0
	innerTint.Visible = false
	innerTint.ZIndex = 24
	innerTint.Parent = btn

	local ic = makePixelImg(btn, "Icon", iconId or "", UDim2.fromOffset(40, 40), UDim2.fromOffset(7, 7), 25)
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
	ct.ZIndex = 26
	makeTextStroke(ct, MC_BLACK, 1.4, 0)
	ct.Parent = btn

	-- Lighter-shade outer highlight frame around selected slot (hidden until selected)
	makeSelectionFrame(
		btn,
		"SelectionHighlight",
		UDim2.new(1, 6, 1, 6),
		UDim2.fromOffset(-3, -3),
		3,
		30,
		false
	)

	return btn
end

-- TopRow (ArmorColumn + PlayerCard + OffhandContainer)
local topRow = Instance.new("Frame")
topRow.Name = "TopRow"
topRow.Position = UDim2.fromOffset(20, 56)
topRow.Size = UDim2.fromOffset(486, 128)
topRow.BackgroundTransparency = 1
topRow.ZIndex = 21
topRow.Parent = invPanel

local armorCol = Instance.new("Frame")
armorCol.Name = "ArmorColumn"
armorCol.Size = UDim2.fromOffset(108, 108)
armorCol.Position = UDim2.fromOffset(0, 6)
armorCol.BackgroundTransparency = 1
armorCol.ZIndex = 21
armorCol.Parent = topRow

local armorGrid = Instance.new("UIGridLayout")
armorGrid.CellSize = UDim2.fromOffset(54, 54)
armorGrid.CellPadding = UDim2.fromOffset(0, 0)
armorGrid.SortOrder = Enum.SortOrder.LayoutOrder
armorGrid.Parent = armorCol

makeInvSlot(armorCol, "ArmorSlot_Helmet", UDim2.new(), texIds.diamond_helmet, "")
makeInvSlot(armorCol, "ArmorSlot_Chestplate", UDim2.new(), texIds.diamond_chestplate, "")
makeInvSlot(armorCol, "ArmorSlot_Leggings", UDim2.new(), texIds.diamond_leggings, "")
makeInvSlot(armorCol, "ArmorSlot_Boots", UDim2.new(), texIds.diamond_boots, "")

-- PlayerCard (recessed dark card matching MC inventory reference)
local playerCard = Instance.new("Frame")
playerCard.Name = "PlayerCard"
playerCard.Position = UDim2.fromOffset(118, 6)
playerCard.Size = UDim2.fromOffset(208, 112)
playerCard.BackgroundColor3 = MC_PLAYER_BG
playerCard.BorderSizePixel = 0
playerCard.ZIndex = 21
addBevel(playerCard, MC_BEVEL_DARK, MC_BEVEL_LIGHT, 2, 22)
playerCard.Parent = topRow

local avatarImg = Instance.new("ImageLabel")
avatarImg.Name = "AvatarThumb"
avatarImg.Size = UDim2.fromOffset(72, 72)
avatarImg.Position = UDim2.fromOffset(12, 20)
avatarImg.BackgroundColor3 = Color3.fromRGB(26, 26, 26)
avatarImg.BorderSizePixel = 0
avatarImg.Image = ""
avatarImg.ZIndex = 22
addBevel(avatarImg, MC_BEVEL_DARK, MC_BEVEL_LIGHT, 2, 23)
avatarImg.Parent = playerCard

local pName = Instance.new("TextLabel")
pName.Name = "PlayerNameLabel"
pName.Position = UDim2.fromOffset(94, 12)
pName.Size = UDim2.fromOffset(106, 20)
pName.BackgroundTransparency = 1
pName.Font = Enum.Font.GothamBold
pName.TextSize = 13
pName.TextXAlignment = Enum.TextXAlignment.Left
pName.TextColor3 = Color3.fromRGB(240, 240, 240)
pName.Text = "Player"
pName.ZIndex = 22
pName.Parent = playerCard

local pStats = Instance.new("TextLabel")
pStats.Name = "StatsLabel"
pStats.Position = UDim2.fromOffset(94, 34)
pStats.Size = UDim2.fromOffset(106, 70)
pStats.BackgroundTransparency = 1
pStats.Font = Enum.Font.Code
pStats.TextSize = 11
pStats.TextXAlignment = Enum.TextXAlignment.Left
pStats.TextYAlignment = Enum.TextYAlignment.Top
pStats.TextColor3 = Color3.fromRGB(190, 198, 208)
pStats.Text = "HP: 20/20\nArmor: 20/20\nKills: 0\nLevel: 1"
pStats.ZIndex = 22
pStats.Parent = playerCard

-- OffhandContainer (flat recessed dark gray panel)
local offCont = Instance.new("Frame")
offCont.Name = "OffhandContainer"
offCont.Position = UDim2.fromOffset(336, 6)
offCont.Size = UDim2.fromOffset(150, 112)
offCont.BackgroundColor3 = MC_OFFHAND_BG
offCont.BorderSizePixel = 0
offCont.ZIndex = 21
addBevel(offCont, MC_BEVEL_DARK, MC_BEVEL_LIGHT, 2, 22)
offCont.Parent = topRow

makeInvSlot(offCont, "OffhandInvSlot", UDim2.fromOffset(10, 12), offhandIconId, "")

local offTitle = Instance.new("TextLabel")
offTitle.Position = UDim2.fromOffset(70, 14)
offTitle.Size = UDim2.fromOffset(74, 24)
offTitle.BackgroundTransparency = 1
offTitle.Font = Enum.Font.GothamBold
offTitle.TextSize = 11
offTitle.TextXAlignment = Enum.TextXAlignment.Left
offTitle.TextColor3 = Color3.fromRGB(230, 230, 230)
offTitle.Text = "Offhand (F)"
offTitle.ZIndex = 22
offTitle.Parent = offCont

local tipsLbl = Instance.new("TextLabel")
tipsLbl.Position = UDim2.fromOffset(10, 72)
tipsLbl.Size = UDim2.fromOffset(132, 34)
tipsLbl.BackgroundTransparency = 1
tipsLbl.Font = Enum.Font.Code
tipsLbl.TextSize = 9
tipsLbl.TextWrapped = true
tipsLbl.TextXAlignment = Enum.TextXAlignment.Left
tipsLbl.TextColor3 = Color3.fromRGB(198, 198, 198)
tipsLbl.Text = "Click slots to swap\nE: Close • F: Swap\nLMB: Hit • RMB: Use"
tipsLbl.ZIndex = 22
tipsLbl.Parent = offCont

-- MainGrid (9 cols x 3 rows = 27 flush beveled slots = 486x162)
local mainGrid = Instance.new("Frame")
mainGrid.Name = "MainGrid"
mainGrid.Position = UDim2.fromOffset(20, 194)
mainGrid.Size = UDim2.fromOffset(486, 162)
mainGrid.BackgroundTransparency = 1
mainGrid.ZIndex = 21
mainGrid.Parent = invPanel

local mgLayout = Instance.new("UIGridLayout")
mgLayout.CellSize = UDim2.fromOffset(54, 54)
mgLayout.CellPadding = UDim2.fromOffset(0, 0)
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

-- HotbarGrid (9 cols x 1 row = 9 flush beveled hotbar mirror slots = 486x54, 14px gap below MainGrid)
local hbGrid = Instance.new("Frame")
hbGrid.Name = "HotbarGrid"
hbGrid.Position = UDim2.fromOffset(20, 370)
hbGrid.Size = UDim2.fromOffset(486, 54)
hbGrid.BackgroundTransparency = 1
hbGrid.ZIndex = 21
hbGrid.Parent = invPanel

local hgLayout = Instance.new("UIGridLayout")
hgLayout.CellSize = UDim2.fromOffset(54, 54)
hgLayout.CellPadding = UDim2.fromOffset(0, 0)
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

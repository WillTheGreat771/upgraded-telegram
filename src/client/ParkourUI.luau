--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))

export type ClientSettings = {
	quality: number, -- 0..100
	fov: number, -- 60..110
	sensitivity: number, -- 0.2..2.5
	musicVolume: number, -- 0..100
	autoSprint: boolean,
	jumpAssist: boolean,
	showPlayers: boolean,
	motionBlur: boolean,
	snowfall: boolean,
}

export type UICallbacks = {
	onShopAction: (action: string, arg: any) -> { [string]: any }?,
	onRebirth: () -> { [string]: any }?,
	onRequestRescue: () -> { [string]: any }?,
	onResetCheckpoint: (mode: string) -> (),
	onTogglePlayPause: () -> (),
	onNextTrack: () -> (),
	onPrevTrack: () -> (),
	onSettingsChanged: (settings: ClientSettings) -> (),
	onPanelStateChanged: (anyOpen: boolean) -> (),
}

local ParkourUI = {}

-- Hand-crafted clean slate-dark palette (non-bubbly, sharp functional video craft)
local C = {
	bg = Color3.fromRGB(15, 17, 23),
	bgCard = Color3.fromRGB(22, 25, 34),
	bgHover = Color3.fromRGB(30, 35, 48),
	bgTrack = Color3.fromRGB(11, 13, 18),
	stroke = Color3.fromRGB(64, 74, 96),
	text = Color3.fromRGB(240, 244, 252),
	muted = Color3.fromRGB(154, 166, 188),
	accent = Color3.fromRGB(110, 206, 255),
	gold = Color3.fromRGB(255, 208, 92),
	emerald = Color3.fromRGB(98, 224, 146),
	danger = Color3.fromRGB(242, 92, 96),
	dealDark = Color3.fromRGB(38, 29, 16),
}

local RARITY_COLORS: { [string]: Color3 } = {
	Common = Color3.fromRGB(178, 192, 214),
	Uncommon = Color3.fromRGB(98, 214, 132),
	Rare = Color3.fromRGB(86, 184, 255),
	Epic = Color3.fromRGB(178, 118, 255),
	Mythic = Color3.fromRGB(255, 198, 68),
}

local function addCorner(inst: GuiObject, px: number)
	local uc = Instance.new("UICorner")
	uc.CornerRadius = UDim.new(0, px)
	uc.Parent = inst
end

local function addStroke(inst: GuiObject, color: Color3, trans: number, thick: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = color
	st.Transparency = trans
	st.Thickness = thick or 1
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Parent = inst
	return st
end

local function makeLabel(parent: Instance, text: string, size: number, font: Enum.Font, color: Color3?, align: Enum.TextXAlignment?): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextSize = size
	lbl.Font = font
	lbl.TextColor3 = color or C.text
	lbl.TextXAlignment = align or Enum.TextXAlignment.Left
	lbl.Parent = parent
	return lbl
end

local function makeButton(parent: Instance, text: string, bg: Color3, textColor: Color3?, size: number?): TextButton
	local btn = Instance.new("TextButton")
	btn.BackgroundColor3 = bg
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = true
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = size or 12
	btn.TextColor3 = textColor or C.text
	btn.Text = text
	addCorner(btn, 4)
	btn.Parent = parent
	return btn
end

local function applyShimmerEffect(target: GuiObject, gradientsToAnimate: { UIGradient })
	local overlay = Instance.new("Frame")
	overlay.Name = "DealShimmer"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromRGB(255, 232, 165)
	overlay.BackgroundTransparency = 0.72
	overlay.BorderSizePixel = 0
	overlay.ZIndex = target.ZIndex + 1
	addCorner(overlay, 5)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 25
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 224, 140)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 240)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 200, 90)),
	})
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.38, 1),
		NumberSequenceKeypoint.new(0.5, 0.25),
		NumberSequenceKeypoint.new(0.62, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	grad.Offset = Vector2.new(-1.2, 0)
	grad.Parent = overlay
	overlay.Parent = target
	table.insert(gradientsToAnimate, grad)
end

function ParkourUI.create(callbacks: UICallbacks)
	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("ParkourCleanHUD")
	if old then old:Destroy() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ParkourCleanHUD"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local settings: ClientSettings = {
		quality = 85,
		fov = ParkourConfig.DEFAULT_FOV or 75,
		sensitivity = 1.0,
		musicVolume = 45,
		autoSprint = true,
		jumpAssist = true,
		showPlayers = true,
		motionBlur = true,
		snowfall = true,
	}

	local shimmerGradients: { UIGradient } = {}
	local profile: { [string]: any } = {
		coins = 300,
		rebirths = 0,
		coinMult = 1.0,
		bestTime = "--:--.-",
		bestSeconds = 0,
		clears = 0,
		unlockedShaders = { bsl_afternoon = true, winter_sky = true, golden_day = true },
		equippedShader = "bsl_afternoon",
		unlockedItems = {},
		equippedItem = "",
		unlockedPacks = { starter_chill = true },
		equippedPack = "starter_chill",
		claimedQuests = {},
		questProgress = {},
		hourlyDealIds = {},
		hourlyEndUnix = os.time() + 3600,
		fallCount = 0,
	}

	-- Frost-Vignette Custom Death/Void Transition Overlay (No Hearts!)
	local deathOverlay = Instance.new("Frame")
	deathOverlay.Name = "FrostDeathOverlay"
	deathOverlay.Size = UDim2.fromScale(1, 1)
	deathOverlay.BackgroundColor3 = Color3.fromRGB(16, 30, 52)
	deathOverlay.BackgroundTransparency = 1
	deathOverlay.BorderSizePixel = 0
	deathOverlay.ZIndex = 20
	deathOverlay.Visible = false
	deathOverlay.Parent = gui
	local deathStroke = addStroke(deathOverlay, Color3.fromRGB(148, 224, 255), 1, 22)

	-- Subtle Top-Left Telemetry Strip
	local topChip = Instance.new("Frame")
	topChip.Position = UDim2.fromOffset(14, 62)
	topChip.Size = UDim2.fromOffset(252, 28)
	topChip.BackgroundColor3 = C.bg
	topChip.BackgroundTransparency = 0.28
	topChip.ZIndex = 5
	addCorner(topChip, 4)
	addStroke(topChip, C.stroke, 0.55, 1)
	topChip.Parent = gui

	local topChipLabel = makeLabel(topChip, "0 FPS  |  Stage 0/13  |  00:00.0", 12, Enum.Font.Code, C.text, Enum.TextXAlignment.Center)
	topChipLabel.Size = UDim2.fromScale(1, 1)
	topChipLabel.ZIndex = 6

	-- Top-Center Dynamic Stack (Broadcasts, Wrong Way, Rescue, Toasts)
	local alertStack = Instance.new("Frame")
	alertStack.AnchorPoint = Vector2.new(0.5, 0)
	alertStack.Position = UDim2.new(0.5, 0, 0, 12)
	alertStack.Size = UDim2.fromOffset(490, 170)
	alertStack.BackgroundTransparency = 1
	alertStack.ZIndex = 12
	local alertLayout = Instance.new("UIListLayout")
	alertLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	alertLayout.SortOrder = Enum.SortOrder.LayoutOrder
	alertLayout.Padding = UDim.new(0, 6)
	alertLayout.Parent = alertStack
	alertStack.Parent = gui

	local wrongWayBanner = Instance.new("Frame")
	wrongWayBanner.LayoutOrder = 1
	wrongWayBanner.Size = UDim2.fromOffset(340, 34)
	wrongWayBanner.BackgroundColor3 = Color3.fromRGB(72, 20, 24)
	wrongWayBanner.BackgroundTransparency = 0.12
	wrongWayBanner.Visible = false
	addCorner(wrongWayBanner, 4)
	addStroke(wrongWayBanner, C.danger, 0.25, 1.5)
	wrongWayBanner.Parent = alertStack
	local wrongWayLbl = makeLabel(wrongWayBanner, "! WRONG WAY — Follow the glowing path upward", 13, Enum.Font.GothamBold, Color3.fromRGB(255, 185, 185), Enum.TextXAlignment.Center)
	wrongWayLbl.Size = UDim2.fromScale(1, 1)

	local rescueBanner = Instance.new("Frame")
	rescueBanner.LayoutOrder = 2
	rescueBanner.Size = UDim2.fromOffset(470, 44)
	rescueBanner.BackgroundColor3 = Color3.fromRGB(16, 26, 38)
	rescueBanner.BackgroundTransparency = 0.08
	rescueBanner.Visible = false
	addCorner(rescueBanner, 5)
	addStroke(rescueBanner, C.accent, 0.2, 1.5)
	rescueBanner.Parent = alertStack
	local rescueLbl = makeLabel(rescueBanner, "Fell 3 times! Warp back where you fell?", 12, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
	rescueLbl.Position = UDim2.fromOffset(12, 0)
	rescueLbl.Size = UDim2.new(1, -180, 1, 0)

	local rescueBuyBtn = makeButton(rescueBanner, "Return (5 R$)", C.gold, Color3.fromRGB(20, 16, 10), 12)
	rescueBuyBtn.Position = UDim2.new(1, -162, 0.5, -14)
	rescueBuyBtn.Size = UDim2.fromOffset(112, 28)

	local rescueCloseBtn = makeButton(rescueBanner, "X", C.bgCard, C.muted, 12)
	rescueCloseBtn.Position = UDim2.new(1, -42, 0.5, -14)
	rescueCloseBtn.Size = UDim2.fromOffset(30, 28)

	local broadcastBanner = Instance.new("Frame")
	broadcastBanner.LayoutOrder = 3
	broadcastBanner.Size = UDim2.fromOffset(480, 38)
	broadcastBanner.BackgroundColor3 = Color3.fromRGB(24, 22, 14)
	broadcastBanner.BackgroundTransparency = 1
	broadcastBanner.Visible = false
	addCorner(broadcastBanner, 5)
	local broadcastStroke = addStroke(broadcastBanner, C.gold, 1, 1.5)
	broadcastBanner.Parent = alertStack
	local broadcastLbl = makeLabel(broadcastBanner, "", 13, Enum.Font.GothamBlack, C.gold, Enum.TextXAlignment.Center)
	broadcastLbl.Size = UDim2.new(1, -16, 1, 0)
	broadcastLbl.Position = UDim2.fromOffset(8, 0)
	broadcastLbl.TextTransparency = 1

	local toastBanner = Instance.new("Frame")
	toastBanner.LayoutOrder = 4
	toastBanner.Size = UDim2.fromOffset(380, 30)
	toastBanner.BackgroundColor3 = C.bg
	toastBanner.BackgroundTransparency = 1
	toastBanner.Visible = false
	addCorner(toastBanner, 4)
	toastBanner.Parent = alertStack
	local toastLbl = makeLabel(toastBanner, "", 13, Enum.Font.GothamBold, C.emerald, Enum.TextXAlignment.Center)
	toastLbl.Size = UDim2.fromScale(1, 1)
	toastLbl.TextTransparency = 1

	-- Top-Left Compact Stat & Controls Dock (keeps bottom-center Hotbar & Offhand clear)
	local dock = Instance.new("Frame")
	dock.AnchorPoint = Vector2.new(0, 0)
	dock.Position = UDim2.new(0, 14, 0, 96)
	dock.Size = UDim2.fromOffset(456, 70)
	dock.BackgroundColor3 = C.bg
	dock.BackgroundTransparency = 0.18
	dock.ZIndex = 6
	addCorner(dock, 5)
	addStroke(dock, C.stroke, 0.5, 1)
	dock.Parent = gui

	local statLine = makeLabel(dock, "Stage 0/13  •  300 Coins (1.0x)  •  Rebirth 0  •  Best --:--.-", 11, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
	statLine.Position = UDim2.fromOffset(10, 6)
	statLine.Size = UDim2.new(1, -135, 0, 22)
	statLine.ZIndex = 7

	local mouseBadge = makeLabel(dock, "L-Alt: Cursor", 11, Enum.Font.Code, C.muted, Enum.TextXAlignment.Right)
	mouseBadge.Position = UDim2.new(1, -128, 0, 6)
	mouseBadge.Size = UDim2.fromOffset(118, 22)
	mouseBadge.ZIndex = 7

	local btnStrip = Instance.new("Frame")
	btnStrip.Position = UDim2.fromOffset(8, 34)
	btnStrip.Size = UDim2.new(1, -16, 0, 32)
	btnStrip.BackgroundTransparency = 1
	btnStrip.ZIndex = 7
	local btnLayout = Instance.new("UIListLayout")
	btnLayout.FillDirection = Enum.FillDirection.Horizontal
	btnLayout.SortOrder = Enum.SortOrder.LayoutOrder
	btnLayout.Padding = UDim.new(0, 5)
	btnLayout.Parent = btnStrip
	btnStrip.Parent = dock

	local rebirthBtn = makeButton(btnStrip, "+ Rebirth", Color3.fromRGB(48, 36, 16), C.gold, 11)
	rebirthBtn.LayoutOrder = 6
	rebirthBtn.Size = UDim2.fromOffset(78, 30)
	rebirthBtn.Visible = false
	addStroke(rebirthBtn, C.gold, 0.25, 1)
	applyShimmerEffect(rebirthBtn, shimmerGradients)

	-- Top-Right Serene Music Bar (moved below Hourly Deal so bottom PvP Hotbar is unobstructed)
	local musicBar = Instance.new("Frame")
	musicBar.AnchorPoint = Vector2.new(1, 0)
	musicBar.Position = UDim2.new(1, -14, 0, 88)
	musicBar.Size = UDim2.fromOffset(252, 46)
	musicBar.BackgroundColor3 = C.bg
	musicBar.BackgroundTransparency = 0.22
	musicBar.ZIndex = 6
	addCorner(musicBar, 5)
	addStroke(musicBar, C.stroke, 0.55, 1)
	musicBar.Parent = gui

	local musicTitleLbl = makeLabel(musicBar, "♫ Cozy Snowfall", 12, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
	musicTitleLbl.Position = UDim2.fromOffset(10, 5)
	musicTitleLbl.Size = UDim2.new(1, -118, 0, 18)
	musicTitleLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local musicSubLbl = makeLabel(musicBar, "Starter Snowfall Piano • 00:00", 10, Enum.Font.Code, C.muted, Enum.TextXAlignment.Left)
	musicSubLbl.Position = UDim2.fromOffset(10, 22)
	musicSubLbl.Size = UDim2.new(1, -118, 0, 15)
	musicSubLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local prevTrackBtn = makeButton(musicBar, "⏮", C.bgCard, C.text, 12)
	prevTrackBtn.Position = UDim2.new(1, -104, 0, 6)
	prevTrackBtn.Size = UDim2.fromOffset(28, 28)

	local playPauseBtn = makeButton(musicBar, "⏸", C.bgCard, C.accent, 12)
	playPauseBtn.Position = UDim2.new(1, -72, 0, 6)
	playPauseBtn.Size = UDim2.fromOffset(32, 28)

	local nextTrackBtn = makeButton(musicBar, "⏭", C.bgCard, C.text, 12)
	nextTrackBtn.Position = UDim2.new(1, -36, 0, 6)
	nextTrackBtn.Size = UDim2.fromOffset(28, 28)

	local musicScrubBg = Instance.new("Frame")
	musicScrubBg.Position = UDim2.new(0, 10, 1, -7)
	musicScrubBg.Size = UDim2.new(1, -20, 0, 3)
	musicScrubBg.BackgroundColor3 = C.bgTrack
	musicScrubBg.BorderSizePixel = 0
	musicScrubBg.Parent = musicBar
	local musicScrubFill = Instance.new("Frame")
	musicScrubFill.Size = UDim2.fromScale(0, 1)
	musicScrubFill.BackgroundColor3 = C.accent
	musicScrubFill.BorderSizePixel = 0
	musicScrubFill.Parent = musicScrubBg

	-- Top-Right Compact Shimmering Hourly Deal Preview (clicking opens Daily Shop!)
	local hourlyPeek = Instance.new("TextButton")
	hourlyPeek.AnchorPoint = Vector2.new(1, 0)
	hourlyPeek.Position = UDim2.new(1, -14, 0, 12)
	hourlyPeek.Size = UDim2.fromOffset(196, 56)
	hourlyPeek.BackgroundColor3 = C.dealDark
	hourlyPeek.BackgroundTransparency = 0.14
	hourlyPeek.Text = ""
	hourlyPeek.AutoButtonColor = false
	hourlyPeek.ZIndex = 6
	addCorner(hourlyPeek, 5)
	addStroke(hourlyPeek, C.gold, 0.25, 1.5)
	applyShimmerEffect(hourlyPeek, shimmerGradients)
	hourlyPeek.Parent = gui

	local hourlyHeader = makeLabel(hourlyPeek, "* HOURLY DEAL", 10, Enum.Font.GothamBlack, C.gold, Enum.TextXAlignment.Left)
	hourlyHeader.Position = UDim2.fromOffset(8, 5)
	hourlyHeader.Size = UDim2.fromOffset(105, 14)
	hourlyHeader.ZIndex = 8
	local hourlyTimerLbl = makeLabel(hourlyPeek, "59:59", 10, Enum.Font.Code, C.text, Enum.TextXAlignment.Right)
	hourlyTimerLbl.Position = UDim2.new(1, -68, 0, 5)
	hourlyTimerLbl.Size = UDim2.fromOffset(60, 14)
	hourlyTimerLbl.ZIndex = 8
	local hourlyDealTitle = makeLabel(hourlyPeek, "Starlight Claymore • R$149", 11, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
	hourlyDealTitle.Position = UDim2.fromOffset(8, 22)
	hourlyDealTitle.Size = UDim2.new(1, -16, 0, 16)
	hourlyDealTitle.TextTruncate = Enum.TextTruncate.AtEnd
	hourlyDealTitle.ZIndex = 8
	local hourlySubHint = makeLabel(hourlyPeek, "Click [G] to open Daily Shop", 10, Enum.Font.GothamMedium, C.muted, Enum.TextXAlignment.Left)
	hourlySubHint.Position = UDim2.fromOffset(8, 38)
	hourlySubHint.Size = UDim2.new(1, -16, 0, 13)
	hourlySubHint.ZIndex = 8

	-- Right-Side Slim Vertical Progress Bar + Per-Player Avatars + Chat Bubbles
	local progHolder = Instance.new("Frame")
	progHolder.AnchorPoint = Vector2.new(1, 0.5)
	progHolder.Position = UDim2.new(1, -16, 0.52, 16)
	progHolder.Size = UDim2.fromOffset(36, 390)
	progHolder.BackgroundTransparency = 1
	progHolder.ZIndex = 6
	progHolder.Parent = gui

	local progTopLbl = makeLabel(progHolder, "100%", 10, Enum.Font.Code, C.gold, Enum.TextXAlignment.Center)
	progTopLbl.Position = UDim2.new(0, -4, 0, -18)
	progTopLbl.Size = UDim2.fromOffset(44, 14)

	local progBotLbl = makeLabel(progHolder, "0%", 10, Enum.Font.Code, C.muted, Enum.TextXAlignment.Center)
	progBotLbl.Position = UDim2.new(0, -4, 1, 4)
	progBotLbl.Size = UDim2.fromOffset(44, 14)

	local progRail = Instance.new("Frame")
	progRail.AnchorPoint = Vector2.new(0.5, 0)
	progRail.Position = UDim2.new(0.5, 0, 0, 0)
	progRail.Size = UDim2.new(0, 8, 1, 0)
	progRail.BackgroundColor3 = C.bg
	progRail.BackgroundTransparency = 0.25
	addCorner(progRail, 4)
	addStroke(progRail, C.stroke, 0.45, 1)
	progRail.Parent = progHolder

	local progFill = Instance.new("Frame")
	progFill.AnchorPoint = Vector2.new(0, 1)
	progFill.Position = UDim2.fromScale(0, 1)
	progFill.Size = UDim2.fromScale(1, 0)
	progFill.BackgroundColor3 = C.accent
	progFill.BorderSizePixel = 0
	addCorner(progFill, 4)
	local pfGrad = Instance.new("UIGradient")
	pfGrad.Rotation = -90
	pfGrad.Color = ColorSequence.new(Color3.fromRGB(92, 186, 255), Color3.fromRGB(255, 212, 112))
	pfGrad.Parent = progFill
	progFill.Parent = progRail

	-- Checkpoint stage tick markers
	for s = 1, 13 do
		local tick = Instance.new("Frame")
		tick.Size = UDim2.new(1, 4, 0, 1)
		tick.Position = UDim2.new(0, -2, 1 - (s / 14), 0)
		tick.BackgroundColor3 = Color3.fromRGB(220, 232, 255)
		tick.BackgroundTransparency = 0.65
		tick.BorderSizePixel = 0
		tick.ZIndex = 7
		tick.Parent = progRail
	end

	-- Per-player Avatar Marker Cache
	type AvatarNode = {
		root: Frame,
		img: ImageLabel,
		stroke: UIStroke,
		pctTag: TextLabel,
		bubble: Frame,
		bubbleLbl: TextLabel,
		bubbleToken: number,
		currentPct: number,
	}
	local avatarNodes: { [number]: AvatarNode } = {}

	local function getOrCreateAvatarNode(userId: number, isLocal: boolean): AvatarNode
		if avatarNodes[userId] then
			return avatarNodes[userId]
		end
		local root = Instance.new("Frame")
		root.AnchorPoint = Vector2.new(0.5, 0.5)
		root.Position = UDim2.new(0.5, 0, 1, 0)
		root.Size = UDim2.fromOffset(isLocal and 28 or 22, isLocal and 28 or 22)
		root.BackgroundColor3 = C.bgCard
		root.ZIndex = isLocal and 10 or 8
		addCorner(root, 99)
		local st = addStroke(root, isLocal and C.gold or C.accent, isLocal and 0 or 0.35, isLocal and 2 or 1)
		root.Parent = progRail

		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=100&h=100", math.max(1, userId))
		img.ZIndex = root.ZIndex + 1
		addCorner(img, 99)
		img.Parent = root

		local pctTag = makeLabel(root, "0%", 9, Enum.Font.Code, C.gold, Enum.TextXAlignment.Right)
		pctTag.AnchorPoint = Vector2.new(1, 0.5)
		pctTag.Position = UDim2.new(0, -10, 0.5, 0)
		pctTag.Size = UDim2.fromOffset(32, 12)
		pctTag.TextStrokeTransparency = 0.3
		pctTag.TextStrokeColor3 = Color3.new(0, 0, 0)
		pctTag.Visible = isLocal
		pctTag.ZIndex = 11

		-- Pop-up chat / music-track bubble beside avatar
		local bubble = Instance.new("Frame")
		bubble.AnchorPoint = Vector2.new(1, 0.5)
		bubble.Position = UDim2.new(0, isLocal and -40 or -8, 0.5, 0)
		bubble.Size = UDim2.fromOffset(180, 24)
		bubble.BackgroundColor3 = C.bg
		bubble.BackgroundTransparency = 0.08
		bubble.Visible = false
		bubble.ZIndex = 14
		addCorner(bubble, 4)
		addStroke(bubble, C.accent, 0.35, 1)
		bubble.Parent = root

		local bubbleLbl = makeLabel(bubble, "", 11, Enum.Font.GothamMedium, C.text, Enum.TextXAlignment.Center)
		bubbleLbl.Size = UDim2.new(1, -12, 1, 0)
		bubbleLbl.Position = UDim2.fromOffset(6, 0)
		bubbleLbl.TextTruncate = Enum.TextTruncate.AtEnd
		bubbleLbl.ZIndex = 15

		local node: AvatarNode = {
			root = root,
			img = img,
			stroke = st,
			pctTag = pctTag,
			bubble = bubble,
			bubbleLbl = bubbleLbl,
			bubbleToken = 0,
			currentPct = 0,
		}
		avatarNodes[userId] = node
		return node
	end

	-- Modal Shell (One clean centered window for Shop/Bag/Quests/Codes/Settings)
	local modal = Instance.new("Frame")
	modal.Name = "MainModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.48)
	modal.Size = UDim2.fromOffset(700, 460)
	modal.BackgroundColor3 = C.bg
	modal.BackgroundTransparency = 0.06
	modal.Visible = false
	modal.ZIndex = 30
	addCorner(modal, 6)
	addStroke(modal, C.stroke, 0.25, 1.5)
	modal.Parent = gui

	local modalHeader = Instance.new("Frame")
	modalHeader.Size = UDim2.new(1, 0, 0, 44)
	modalHeader.BackgroundColor3 = C.bgCard
	modalHeader.BorderSizePixel = 0
	modalHeader.ZIndex = 31
	addCorner(modalHeader, 6)
	modalHeader.Parent = modal

	local modalTitle = makeLabel(modalHeader, "DAILY SHOP", 15, Enum.Font.GothamBlack, C.text, Enum.TextXAlignment.Left)
	modalTitle.Position = UDim2.fromOffset(14, 0)
	modalTitle.Size = UDim2.new(1, -220, 1, 0)
	modalTitle.ZIndex = 32

	local modalCoinsLbl = makeLabel(modalHeader, "300 Coins", 13, Enum.Font.Code, C.gold, Enum.TextXAlignment.Right)
	modalCoinsLbl.Position = UDim2.new(1, -210, 0, 0)
	modalCoinsLbl.Size = UDim2.fromOffset(156, 44)
	modalCoinsLbl.ZIndex = 32

	local modalCloseBtn = makeButton(modalHeader, "X", C.bg, C.muted, 13)
	modalCloseBtn.Position = UDim2.new(1, -40, 0.5, -14)
	modalCloseBtn.Size = UDim2.fromOffset(28, 28)
	modalCloseBtn.ZIndex = 32

	local modalBody = Instance.new("Frame")
	modalBody.Position = UDim2.fromOffset(12, 52)
	modalBody.Size = UDim2.new(1, -24, 1, -64)
	modalBody.BackgroundTransparency = 1
	modalBody.ZIndex = 31
	modalBody.Parent = modal

	-- Shop Sub-Tab State
	local activePanel: string? = nil
	local activeShopTab = "Daily" -- "Daily" or "Cases"
	local activeSpinnerBusy = false
	local refreshActivePanel: () -> ()

	local function clearModalBody()
		for _, ch in ipairs(modalBody:GetChildren()) do
			ch:Destroy()
		end
	end

	local function closeAllPanels()
		if activeSpinnerBusy then return end
		activePanel = nil
		modal.Visible = false
		callbacks.onPanelStateChanged(false)
	end

	modalCloseBtn.MouseButton1Click:Connect(closeAllPanels)

	-- Roulette Spinner Overlay inside Cases tab
	local function runRouletteAnimation(caseDef: any, result: { [string]: any })
		activeSpinnerBusy = true
		clearModalBody()

		local title = makeLabel(modalBody, "OPENING " .. string.upper(caseDef.name) .. "...", 15, Enum.Font.GothamBlack, C.gold, Enum.TextXAlignment.Center)
		title.Size = UDim2.new(1, 0, 0, 30)
		title.Position = UDim2.fromOffset(0, 24)
		title.ZIndex = 33

		local viewport = Instance.new("Frame")
		viewport.Size = UDim2.new(1, -20, 0, 128)
		viewport.Position = UDim2.fromOffset(10, 88)
		viewport.BackgroundColor3 = C.bgTrack
		viewport.ClipsDescendants = true
		viewport.ZIndex = 33
		addCorner(viewport, 5)
		addStroke(viewport, C.gold, 0.3, 1.5)
		viewport.Parent = modalBody

		local strip = Instance.new("Frame")
		strip.Size = UDim2.fromOffset(24 * 116, 104)
		strip.Position = UDim2.fromOffset(16, 12)
		strip.BackgroundTransparency = 1
		strip.ZIndex = 34
		strip.Parent = viewport

		local marker = Instance.new("Frame")
		marker.AnchorPoint = Vector2.new(0.5, 0)
		marker.Position = UDim2.new(0.5, 0, 0, 0)
		marker.Size = UDim2.new(0, 3, 1, 0)
		marker.BackgroundColor3 = C.gold
		marker.BorderSizePixel = 0
		marker.ZIndex = 38
		marker.Parent = viewport

		local reel: { string } = result.reel or {}
		for idx, itemId in ipairs(reel) do
			local itemDef = ParkourConfig.ITEMS[itemId]
			if itemDef then
				local tile = Instance.new("Frame")
				tile.Size = UDim2.fromOffset(108, 100)
				tile.Position = UDim2.fromOffset((idx - 1) * 116, 0)
				tile.BackgroundColor3 = C.bgCard
				tile.ZIndex = 35
				addCorner(tile, 4)
				local rc = RARITY_COLORS[itemDef.rarity] or C.text
				addStroke(tile, rc, 0.25, 1.5)
				tile.Parent = strip

				local swatch = Instance.new("Frame")
				swatch.AnchorPoint = Vector2.new(0.5, 0)
				swatch.Position = UDim2.new(0.5, 0, 0, 12)
				swatch.Size = UDim2.fromOffset(36, 36)
				swatch.BackgroundColor3 = itemDef.color
				swatch.ZIndex = 36
				addCorner(swatch, itemDef.kind == "Block" and 4 or 18)
				addStroke(swatch, itemDef.accent, 0.2, 1.5)
				swatch.Parent = tile

				local nm = makeLabel(tile, itemDef.name, 10, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Center)
				nm.Position = UDim2.fromOffset(4, 54)
				nm.Size = UDim2.new(1, -8, 0, 24)
				nm.TextWrapped = true
				nm.ZIndex = 36

				local rar = makeLabel(tile, itemDef.rarity, 9, Enum.Font.Code, rc, Enum.TextXAlignment.Center)
				rar.Position = UDim2.fromOffset(4, 80)
				rar.Size = UDim2.new(1, -8, 0, 14)
				rar.ZIndex = 36
			end
		end

		-- Landing on reel item #20 centered under marker (viewport half width ~328)
		local targetX = 328 - ((20 - 1) * 116 + 54)
		local tw = TweenService:Create(strip, TweenInfo.new(2.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(targetX, 12),
		})
		tw:Play()
		tw.Completed:Wait()

		local winDef = ParkourConfig.ITEMS[result.dropId]
		local rc = (winDef and RARITY_COLORS[winDef.rarity]) or C.gold
		local winText = winDef and (winDef.name .. " (" .. winDef.rarity .. ")") or tostring(result.dropId)
		if result.duplicate then
			winText = winText .. " — Duplicate! +" .. tostring(result.refund or 0) .. " Coins"
		else
			winText = "UNBOXED & EQUIPPED: " .. winText
		end
		local resLbl = makeLabel(modalBody, winText, 14, Enum.Font.GothamBlack, rc, Enum.TextXAlignment.Center)
		resLbl.Position = UDim2.fromOffset(0, 244)
		resLbl.Size = UDim2.new(1, 0, 0, 28)
		resLbl.ZIndex = 34

		local okBtn = makeButton(modalBody, "Awesome!", C.emerald, Color3.fromRGB(14, 24, 18), 13)
		okBtn.AnchorPoint = Vector2.new(0.5, 0)
		okBtn.Position = UDim2.new(0.5, 0, 0, 290)
		okBtn.Size = UDim2.fromOffset(140, 34)
		okBtn.ZIndex = 34
		okBtn.MouseButton1Click:Connect(function()
			activeSpinnerBusy = false
			refreshActivePanel()
		end)
	end

	-- Panel Builders
	local function buildShopPanel()
		modalTitle.Text = "UNIFIED DAILY SHOP"
		local tabRow = Instance.new("Frame")
		tabRow.Size = UDim2.new(1, 0, 0, 32)
		tabRow.BackgroundTransparency = 1
		tabRow.ZIndex = 32
		tabRow.Parent = modalBody

		local dailyBtn = makeButton(tabRow, "* Daily Shop (Deals • Shaders • Music • Blocks)", activeShopTab == "Daily" and C.accent or C.bgCard, activeShopTab == "Daily" and Color3.fromRGB(12, 18, 26) or C.text, 12)
		dailyBtn.Size = UDim2.fromOffset(380, 30)
		dailyBtn.ZIndex = 33
		addStroke(dailyBtn, C.stroke, 0.4, 1)

		local casesBtn = makeButton(tabRow, "[ Cases ] (Permanent)", activeShopTab == "Cases" and C.gold or C.bgCard, activeShopTab == "Cases" and Color3.fromRGB(22, 18, 8) or C.text, 12)
		casesBtn.Position = UDim2.fromOffset(390, 0)
		casesBtn.Size = UDim2.fromOffset(190, 30)
		casesBtn.ZIndex = 33
		addStroke(casesBtn, C.stroke, 0.4, 1)

		dailyBtn.MouseButton1Click:Connect(function()
			activeShopTab = "Daily"
			refreshActivePanel()
		end)
		casesBtn.MouseButton1Click:Connect(function()
			activeShopTab = "Cases"
			refreshActivePanel()
		end)

		local scroller = Instance.new("ScrollingFrame")
		scroller.Position = UDim2.fromOffset(0, 40)
		scroller.Size = UDim2.new(1, 0, 1, -40)
		scroller.BackgroundTransparency = 1
		scroller.ScrollBarThickness = 5
		scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroller.BorderSizePixel = 0
		scroller.ZIndex = 32
		scroller.Parent = modalBody

		local listLayout = Instance.new("UIListLayout")
		listLayout.SortOrder = Enum.SortOrder.LayoutOrder
		listLayout.Padding = UDim.new(0, 12)
		listLayout.Parent = scroller

		if activeShopTab == "Cases" then
			local info = makeLabel(scroller, "Permanent Cases — spin for Holdable Voxel Blocks & Collector Swords!", 12, Enum.Font.GothamMedium, C.muted, Enum.TextXAlignment.Left)
			info.Size = UDim2.new(1, 0, 0, 20)
			info.LayoutOrder = 1

			local grid = Instance.new("Frame")
			grid.Size = UDim2.new(1, 0, 0, 0)
			grid.AutomaticSize = Enum.AutomaticSize.Y
			grid.BackgroundTransparency = 1
			grid.LayoutOrder = 2
			grid.Parent = scroller
			local gl = Instance.new("UIGridLayout")
			gl.CellSize = UDim2.fromOffset(214, 210)
			gl.CellPadding = UDim2.fromOffset(12, 12)
			gl.Parent = grid

			for _, cs in ipairs(ParkourConfig.CASES) do
				local card = Instance.new("Frame")
				card.BackgroundColor3 = C.bgCard
				card.ZIndex = 33
				addCorner(card, 5)
				addStroke(card, cs.color, 0.35, 1.5)
				card.Parent = grid

				local box = Instance.new("Frame")
				box.AnchorPoint = Vector2.new(0.5, 0)
				box.Position = UDim2.new(0.5, 0, 0, 14)
				box.Size = UDim2.fromOffset(52, 52)
				box.BackgroundColor3 = cs.color
				box.ZIndex = 34
				addCorner(box, 6)
				box.Parent = card
				local qm = makeLabel(box, "?", 24, Enum.Font.GothamBlack, Color3.fromRGB(16, 20, 30), Enum.TextXAlignment.Center)
				qm.Size = UDim2.fromScale(1, 1)
				qm.ZIndex = 35

				local nm = makeLabel(card, cs.name, 14, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Center)
				nm.Position = UDim2.fromOffset(6, 74)
				nm.Size = UDim2.new(1, -12, 0, 20)
				nm.ZIndex = 34

				local dropsText = "Drops: "
				for di, dr in ipairs(cs.drops) do
					local dDef = ParkourConfig.ITEMS[dr.id]
					dropsText ..= (di > 1 and ", " or "") .. (dDef and dDef.name or dr.id)
				end
				local dLbl = makeLabel(card, dropsText, 10, Enum.Font.GothamMedium, C.muted, Enum.TextXAlignment.Center)
				dLbl.Position = UDim2.fromOffset(8, 96)
				dLbl.Size = UDim2.new(1, -16, 0, 56)
				dLbl.TextWrapped = true
				dLbl.ZIndex = 34

				local openBtn = makeButton(card, string.format("Open • %d Coins", cs.price), cs.color, Color3.fromRGB(16, 20, 28), 12)
				openBtn.Position = UDim2.fromOffset(12, 166)
				openBtn.Size = UDim2.new(1, -24, 0, 32)
				openBtn.ZIndex = 34
				openBtn.MouseButton1Click:Connect(function()
					local res = callbacks.onShopAction("OpenCase", cs.id)
					if res and res.ok then
						runRouletteAnimation(cs, res)
					elseif res and res.reason then
						print("[Case]", res.reason)
					end
				end)
			end
			return
		end

		-- DAILY SHOP SECTIONS: 1) Hourly Robux Deals (with Special Foil Shimmer!)
		local remSec = math.max(0, ((profile.hourlyEndUnix :: number?) or 0) - os.time())
		local hdrDeals = makeLabel(scroller, string.format("* HOURLY ROBUX DEALS (Refreshes in %02d:%02d)", math.floor(remSec / 60), remSec % 60), 12, Enum.Font.GothamBlack, C.gold, Enum.TextXAlignment.Left)
		hdrDeals.Size = UDim2.new(1, 0, 0, 20)
		hdrDeals.LayoutOrder = 1

		local dealRow = Instance.new("Frame")
		dealRow.Size = UDim2.new(1, 0, 0, 0)
		dealRow.AutomaticSize = Enum.AutomaticSize.Y
		dealRow.BackgroundTransparency = 1
		dealRow.LayoutOrder = 2
		dealRow.Parent = scroller
		local dGrid = Instance.new("UIGridLayout")
		dGrid.CellSize = UDim2.fromOffset(214, 112)
		dGrid.CellPadding = UDim2.fromOffset(12, 8)
		dGrid.Parent = dealRow

		local activeDealMap: { [string]: boolean } = {}
		for _, id in ipairs(profile.hourlyDealIds or {}) do activeDealMap[id] = true end
		for _, deal in ipairs(ParkourConfig.HOURLY_ROBUX_DEALS) do
			if activeDealMap[deal.id] then
				local card = Instance.new("Frame")
				card.BackgroundColor3 = C.dealDark
				card.ZIndex = 33
				addCorner(card, 5)
				addStroke(card, C.gold, 0.15, 1.5)
				applyShimmerEffect(card, shimmerGradients)
				card.Parent = dealRow

				local t = makeLabel(card, deal.title, 13, Enum.Font.GothamBlack, C.gold, Enum.TextXAlignment.Left)
				t.Position = UDim2.fromOffset(10, 8)
				t.Size = UDim2.new(1, -20, 0, 18)
				t.ZIndex = 36

				local desc = makeLabel(card, deal.desc, 11, Enum.Font.GothamMedium, C.text, Enum.TextXAlignment.Left)
				desc.Position = UDim2.fromOffset(10, 28)
				desc.Size = UDim2.new(1, -20, 0, 34)
				desc.TextWrapped = true
				desc.ZIndex = 36

				local btn = makeButton(card, string.format("R$ %d", deal.robux), C.gold, Color3.fromRGB(22, 16, 6), 12)
				btn.Position = UDim2.fromOffset(10, 72)
				btn.Size = UDim2.new(1, -20, 0, 30)
				btn.ZIndex = 36
				btn.MouseButton1Click:Connect(function()
					callbacks.onShopAction("BuyRobuxDeal", deal.id)
					refreshActivePanel()
				end)
			end
		end

		-- Section 2: Shaders (on Daily Shop)
		local hdrSh = makeLabel(scroller, "* DAILY SHADERS", 12, Enum.Font.GothamBlack, C.accent, Enum.TextXAlignment.Left)
		hdrSh.Size = UDim2.new(1, 0, 0, 20)
		hdrSh.LayoutOrder = 3

		local shGridHost = Instance.new("Frame")
		shGridHost.Size = UDim2.new(1, 0, 0, 0)
		shGridHost.AutomaticSize = Enum.AutomaticSize.Y
		shGridHost.BackgroundTransparency = 1
		shGridHost.LayoutOrder = 4
		shGridHost.Parent = scroller
		local shGrid = Instance.new("UIGridLayout")
		shGrid.CellSize = UDim2.fromOffset(214, 118)
		shGrid.CellPadding = UDim2.fromOffset(12, 10)
		shGrid.Parent = shGridHost

		for _, sh in ipairs(ParkourConfig.SHADERS) do
			local owned = profile.unlockedShaders[sh.id] == true
			local equipped = profile.equippedShader == sh.id
			local card = Instance.new("Frame")
			card.BackgroundColor3 = C.bgCard
			card.ZIndex = 33
			addCorner(card, 5)
			addStroke(card, equipped and C.emerald or (owned and C.accent or C.stroke), equipped and 0.1 or 0.45, equipped and 1.5 or 1)
			card.Parent = shGridHost

			local swatch = Instance.new("Frame")
			swatch.Position = UDim2.fromOffset(10, 10)
			swatch.Size = UDim2.fromOffset(16, 16)
			swatch.BackgroundColor3 = sh.shiftTop
			swatch.ZIndex = 34
			addCorner(swatch, 3)
			swatch.Parent = card

			local t = makeLabel(card, sh.name, 12, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
			t.Position = UDim2.fromOffset(32, 8)
			t.Size = UDim2.new(1, -40, 0, 18)
			t.TextTruncate = Enum.TextTruncate.AtEnd
			t.ZIndex = 34

			local d = makeLabel(card, sh.desc, 10, Enum.Font.GothamMedium, C.muted, Enum.TextXAlignment.Left)
			d.Position = UDim2.fromOffset(10, 30)
			d.Size = UDim2.new(1, -20, 0, 36)
			d.TextWrapped = true
			d.ZIndex = 34

			local label = equipped and "Equipped ✓" or (owned and "Equip" or string.format("Buy %d Coins", sh.price))
			local bg = equipped and C.emerald or (owned and C.accent or C.bgHover)
			local fg = (equipped or owned) and Color3.fromRGB(14, 18, 26) or C.text
			local btn = makeButton(card, label, bg, fg, 11)
			btn.Position = UDim2.fromOffset(10, 78)
			btn.Size = UDim2.new(1, -20, 0, 30)
			btn.ZIndex = 34
			btn.MouseButton1Click:Connect(function()
				if owned then
					callbacks.onShopAction("EquipShader", sh.id)
				else
					callbacks.onShopAction("BuyShader", sh.id)
				end
				refreshActivePanel()
			end)
		end

		-- Section 3: Musical Sound Packs
		local hdrMu = makeLabel(scroller, "♫ MUSICAL SOUND PACKS (Copyright-Free)", 12, Enum.Font.GothamBlack, C.accent, Enum.TextXAlignment.Left)
		hdrMu.Size = UDim2.new(1, 0, 0, 20)
		hdrMu.LayoutOrder = 5

		local muGridHost = Instance.new("Frame")
		muGridHost.Size = UDim2.new(1, 0, 0, 0)
		muGridHost.AutomaticSize = Enum.AutomaticSize.Y
		muGridHost.BackgroundTransparency = 1
		muGridHost.LayoutOrder = 6
		muGridHost.Parent = scroller
		local muGrid = Instance.new("UIGridLayout")
		muGrid.CellSize = UDim2.fromOffset(326, 108)
		muGrid.CellPadding = UDim2.fromOffset(12, 10)
		muGrid.Parent = muGridHost

		for _, pk in ipairs(ParkourConfig.MUSIC_PACKS) do
			local owned = profile.unlockedPacks[pk.id] == true
			local equipped = profile.equippedPack == pk.id
			local card = Instance.new("Frame")
			card.BackgroundColor3 = C.bgCard
			card.ZIndex = 33
			addCorner(card, 5)
			addStroke(card, equipped and C.emerald or C.stroke, equipped and 0.1 or 0.45, 1)
			card.Parent = muGridHost

			local t = makeLabel(card, pk.name, 13, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
			t.Position = UDim2.fromOffset(10, 8)
			t.Size = UDim2.new(1, -20, 0, 18)
			t.ZIndex = 34

			local d = makeLabel(card, pk.desc, 10, Enum.Font.GothamMedium, C.muted, Enum.TextXAlignment.Left)
			d.Position = UDim2.fromOffset(10, 28)
			d.Size = UDim2.new(1, -20, 0, 30)
			d.TextWrapped = true
			d.ZIndex = 34

			local lbl = equipped and "Playing Pack ✓" or (owned and "Equip Pack" or string.format("Buy %d Coins", pk.price))
			local bg = equipped and C.emerald or (owned and C.accent or C.bgHover)
			local fg = (equipped or owned) and Color3.fromRGB(14, 18, 26) or C.text
			local btn = makeButton(card, lbl, bg, fg, 11)
			btn.Position = UDim2.fromOffset(10, 68)
			btn.Size = UDim2.new(1, -20, 0, 30)
			btn.ZIndex = 34
			btn.MouseButton1Click:Connect(function()
				if owned then
					callbacks.onShopAction("EquipPack", pk.id)
				else
					callbacks.onShopAction("BuyPack", pk.id)
				end
				refreshActivePanel()
			end)
		end

		-- Section 4: Holdable Voxel Blocks
		local hdrBl = makeLabel(scroller, "* HOLDABLE VOXEL BLOCKS", 12, Enum.Font.GothamBlack, C.accent, Enum.TextXAlignment.Left)
		hdrBl.Size = UDim2.new(1, 0, 0, 20)
		hdrBl.LayoutOrder = 7

		local blGridHost = Instance.new("Frame")
		blGridHost.Size = UDim2.new(1, 0, 0, 0)
		blGridHost.AutomaticSize = Enum.AutomaticSize.Y
		blGridHost.BackgroundTransparency = 1
		blGridHost.LayoutOrder = 8
		blGridHost.Parent = scroller
		local blGrid = Instance.new("UIGridLayout")
		blGrid.CellSize = UDim2.fromOffset(214, 106)
		blGrid.CellPadding = UDim2.fromOffset(12, 10)
		blGrid.Parent = blGridHost

		for _, item in pairs(ParkourConfig.ITEMS) do
			if item.price > 0 then
				local owned = profile.unlockedItems[item.id] == true
				local equipped = profile.equippedItem == item.id
				local card = Instance.new("Frame")
				card.BackgroundColor3 = C.bgCard
				card.ZIndex = 33
				addCorner(card, 5)
				addStroke(card, equipped and C.emerald or C.stroke, equipped and 0.1 or 0.45, 1)
				card.Parent = blGridHost

				local sw = Instance.new("Frame")
				sw.Position = UDim2.fromOffset(10, 10)
				sw.Size = UDim2.fromOffset(26, 26)
				sw.BackgroundColor3 = item.color
				sw.ZIndex = 34
				addCorner(sw, 3)
				addStroke(sw, item.accent, 0.2, 1.5)
				sw.Parent = card

				local nm = makeLabel(card, item.name, 12, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
				nm.Position = UDim2.fromOffset(44, 10)
				nm.Size = UDim2.new(1, -52, 0, 18)
				nm.ZIndex = 34

				local rar = makeLabel(card, item.rarity, 10, Enum.Font.Code, RARITY_COLORS[item.rarity] or C.muted, Enum.TextXAlignment.Left)
				rar.Position = UDim2.fromOffset(44, 28)
				rar.Size = UDim2.new(1, -52, 0, 14)
				rar.ZIndex = 34

				local lbl = equipped and "Unequip" or (owned and "Hold in Hand" or string.format("Buy %d Coins", item.price))
				local bg = equipped and C.emerald or (owned and C.accent or C.bgHover)
				local fg = (equipped or owned) and Color3.fromRGB(14, 18, 26) or C.text
				local btn = makeButton(card, lbl, bg, fg, 11)
				btn.Position = UDim2.fromOffset(10, 64)
				btn.Size = UDim2.new(1, -20, 0, 30)
				btn.ZIndex = 34
				btn.MouseButton1Click:Connect(function()
					if owned then
						callbacks.onShopAction("EquipItem", item.id)
					else
						callbacks.onShopAction("BuyBlock", item.id)
					end
					refreshActivePanel()
				end)
			end
		end
	end

	local function buildInventoryPanel()
		modalTitle.Text = "INVENTORY (HOLDABLES)"
		local scroller = Instance.new("ScrollingFrame")
		scroller.Size = UDim2.fromScale(1, 1)
		scroller.BackgroundTransparency = 1
		scroller.ScrollBarThickness = 5
		scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroller.BorderSizePixel = 0
		scroller.ZIndex = 32
		scroller.Parent = modalBody

		local ownedList = {}
		for id, isOwned in pairs(profile.unlockedItems or {}) do
			if isOwned and ParkourConfig.ITEMS[id] then
				table.insert(ownedList, ParkourConfig.ITEMS[id])
			end
		end

		if #ownedList == 0 then
			local empty = makeLabel(scroller, "You don't own any Holdable Blocks or Swords yet!\nVisit the Daily Shop or open a Case [G] to collect items.", 14, Enum.Font.GothamMedium, C.muted, Enum.TextXAlignment.Center)
			empty.Size = UDim2.fromScale(1, 0.7)
			empty.ZIndex = 33
			return
		end

		local gl = Instance.new("UIGridLayout")
		gl.CellSize = UDim2.fromOffset(212, 112)
		gl.CellPadding = UDim2.fromOffset(12, 12)
		gl.Parent = scroller

		for _, item in ipairs(ownedList) do
			local equipped = profile.equippedItem == item.id
			local card = Instance.new("Frame")
			card.BackgroundColor3 = C.bgCard
			card.ZIndex = 33
			addCorner(card, 5)
			addStroke(card, equipped and C.emerald or (RARITY_COLORS[item.rarity] or C.stroke), equipped and 0.1 or 0.45, equipped and 1.5 or 1)
			card.Parent = scroller

			local icon = Instance.new("Frame")
			icon.Position = UDim2.fromOffset(10, 12)
			icon.Size = UDim2.fromOffset(34, 34)
			icon.BackgroundColor3 = item.color
			icon.ZIndex = 34
			addCorner(icon, item.kind == "Block" and 4 or 17)
			addStroke(icon, item.accent, 0.2, 1.5)
			icon.Parent = card

			local nm = makeLabel(card, item.name, 12, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
			nm.Position = UDim2.fromOffset(52, 10)
			nm.Size = UDim2.new(1, -60, 0, 18)
			nm.ZIndex = 34

			local sub = makeLabel(card, item.kind .. " • " .. item.rarity, 10, Enum.Font.Code, RARITY_COLORS[item.rarity] or C.muted, Enum.TextXAlignment.Left)
			sub.Position = UDim2.fromOffset(52, 28)
			sub.Size = UDim2.new(1, -60, 0, 16)
			sub.ZIndex = 34

			local btn = makeButton(card, equipped and "Unequip" or "Equip", equipped and C.emerald or C.accent, Color3.fromRGB(14, 18, 26), 12)
			btn.Position = UDim2.fromOffset(10, 70)
			btn.Size = UDim2.new(1, -20, 0, 32)
			btn.ZIndex = 34
			btn.MouseButton1Click:Connect(function()
				callbacks.onShopAction("EquipItem", item.id)
				refreshActivePanel()
			end)
		end
	end

	local function buildQuestsPanel()
		modalTitle.Text = "DAILY QUESTS"
		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 10)
		list.Parent = modalBody

		for _, q in ipairs(ParkourConfig.DAILY_QUESTS) do
			local prog = math.min(q.goal, (profile.questProgress[q.id] :: number?) or 0)
			local claimed = profile.claimedQuests[q.id] == true
			local done = prog >= q.goal

			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, 0, 0, 76)
			row.BackgroundColor3 = C.bgCard
			row.ZIndex = 32
			addCorner(row, 5)
			addStroke(row, done and not claimed and C.gold or C.stroke, 0.35, 1)
			row.Parent = modalBody

			local t = makeLabel(row, q.title, 14, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
			t.Position = UDim2.fromOffset(14, 10)
			t.Size = UDim2.new(1, -180, 0, 20)
			t.ZIndex = 33

			local r = makeLabel(row, string.format("Reward: %d Coins  (%d / %d)", q.reward, prog, q.goal), 11, Enum.Font.Code, C.gold, Enum.TextXAlignment.Left)
			r.Position = UDim2.fromOffset(14, 30)
			r.Size = UDim2.new(1, -180, 0, 16)
			r.ZIndex = 33

			local barBg = Instance.new("Frame")
			barBg.Position = UDim2.fromOffset(14, 54)
			barBg.Size = UDim2.new(1, -190, 0, 8)
			barBg.BackgroundColor3 = C.bgTrack
			barBg.ZIndex = 33
			addCorner(barBg, 4)
			barBg.Parent = row
			local barFill = Instance.new("Frame")
			barFill.Size = UDim2.fromScale(math.clamp(prog / math.max(1, q.goal), 0, 1), 1)
			barFill.BackgroundColor3 = done and C.emerald or C.accent
			barFill.ZIndex = 34
			addCorner(barFill, 4)
			barFill.Parent = barBg

			local btnLbl = claimed and "Claimed ✓" or (done and "Claim Reward" or "In Progress")
			local btnBg = claimed and C.bgTrack or (done and C.emerald or C.bgHover)
			local btnFg = done and not claimed and Color3.fromRGB(14, 20, 16) or C.muted
			local btn = makeButton(row, btnLbl, btnBg, btnFg, 12)
			btn.Position = UDim2.new(1, -152, 0.5, -17)
			btn.Size = UDim2.fromOffset(136, 34)
			btn.ZIndex = 33
			btn.MouseButton1Click:Connect(function()
				if done and not claimed then
					callbacks.onShopAction("ClaimQuest", q.id)
					refreshActivePanel()
				end
			end)
		end
	end

	local function buildCodesPanel()
		modalTitle.Text = "REDEEM CODES"
		local hint = makeLabel(modalBody, "Enter a valid parkour code below to claim bonus Coins, Shaders, or Holdables.", 13, Enum.Font.GothamMedium, C.muted, Enum.TextXAlignment.Center)
		hint.Position = UDim2.fromOffset(0, 36)
		hint.Size = UDim2.new(1, 0, 0, 24)
		hint.ZIndex = 32

		local box = Instance.new("TextBox")
		box.AnchorPoint = Vector2.new(0.5, 0)
		box.Position = UDim2.new(0.5, 0, 0, 96)
		box.Size = UDim2.fromOffset(320, 42)
		box.BackgroundColor3 = C.bgTrack
		box.TextColor3 = C.text
		box.PlaceholderColor3 = C.muted
		box.PlaceholderText = "TYPE CODE HERE..."
		box.Text = ""
		box.Font = Enum.Font.Code
		box.TextSize = 16
		box.ClearTextOnFocus = false
		box.ZIndex = 32
		addCorner(box, 5)
		addStroke(box, C.accent, 0.35, 1.5)
		box.Parent = modalBody

		local status = makeLabel(modalBody, "", 13, Enum.Font.GothamBold, C.emerald, Enum.TextXAlignment.Center)
		status.Position = UDim2.fromOffset(0, 210)
		status.Size = UDim2.new(1, 0, 0, 28)
		status.ZIndex = 32

		local redeem = makeButton(modalBody, "Redeem Code", C.accent, Color3.fromRGB(12, 18, 26), 14)
		redeem.AnchorPoint = Vector2.new(0.5, 0)
		redeem.Position = UDim2.new(0.5, 0, 0, 152)
		redeem.Size = UDim2.fromOffset(180, 38)
		redeem.ZIndex = 32
		redeem.MouseButton1Click:Connect(function()
			local res = callbacks.onShopAction("RedeemCode", box.Text)
			if res and res.ok then
				status.TextColor3 = C.emerald
				status.Text = "✓ Redeemed: " .. tostring(res.desc or res.code)
				box.Text = ""
			else
				status.TextColor3 = C.danger
				status.Text = tostring((res and res.reason) or "Invalid code")
			end
		end)
	end

	local function buildSettingsPanel()
		modalTitle.Text = "SETTINGS & PERFORMANCE"
		local scroller = Instance.new("ScrollingFrame")
		scroller.Size = UDim2.fromScale(1, 1)
		scroller.BackgroundTransparency = 1
		scroller.ScrollBarThickness = 5
		scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
		scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
		scroller.BorderSizePixel = 0
		scroller.ZIndex = 32
		scroller.Parent = modalBody

		local list = Instance.new("UIListLayout")
		list.Padding = UDim.new(0, 8)
		list.Parent = scroller

		local function addSlider(labelStr: string, minV: number, maxV: number, curV: number, formatFn: (number) -> string, onChange: (number) -> ())
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 52)
			row.BackgroundColor3 = C.bgCard
			row.ZIndex = 33
			addCorner(row, 5)
			addStroke(row, C.stroke, 0.55, 1)
			row.Parent = scroller

			local lbl = makeLabel(row, labelStr, 12, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
			lbl.Position = UDim2.fromOffset(12, 6)
			lbl.Size = UDim2.new(0.65, 0, 0, 18)
			lbl.ZIndex = 34

			local valLbl = makeLabel(row, formatFn(curV), 12, Enum.Font.Code, C.accent, Enum.TextXAlignment.Right)
			valLbl.Position = UDim2.new(0.65, 0, 0, 6)
			valLbl.Size = UDim2.new(0.35, -12, 0, 18)
			valLbl.ZIndex = 34

			local track = Instance.new("TextButton")
			track.Text = ""
			track.AutoButtonColor = false
			track.Position = UDim2.fromOffset(12, 30)
			track.Size = UDim2.new(1, -24, 0, 12)
			track.BackgroundColor3 = C.bgTrack
			track.ZIndex = 34
			addCorner(track, 6)
			track.Parent = row

			local initPct = math.clamp((curV - minV) / (maxV - minV), 0, 1)
			local fill = Instance.new("Frame")
			fill.Size = UDim2.fromScale(initPct, 1)
			fill.BackgroundColor3 = C.accent
			fill.ZIndex = 35
			addCorner(fill, 6)
			fill.Parent = track

			local dragging = false
			local function applyX(screenX: number)
				local absPos = track.AbsolutePosition.X
				local absW = math.max(1, track.AbsoluteSize.X)
				local pct = math.clamp((screenX - absPos) / absW, 0, 1)
				local val = minV + (maxV - minV) * pct
				fill.Size = UDim2.fromScale(pct, 1)
				valLbl.Text = formatFn(val)
				onChange(val)
			end
			track.InputBegan:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 then
					dragging = true
					applyX(inp.Position.X)
				end
			end)
			UserInputService.InputChanged:Connect(function(inp)
				if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
					applyX(inp.Position.X)
				end
			end)
			UserInputService.InputEnded:Connect(function(inp)
				if inp.UserInputType == Enum.UserInputType.MouseButton1 then
					dragging = false
				end
			end)
		end

		local function addToggle(labelStr: string, curVal: boolean, onChange: (boolean) -> ())
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 38)
			row.BackgroundColor3 = C.bgCard
			row.ZIndex = 33
			addCorner(row, 5)
			addStroke(row, C.stroke, 0.55, 1)
			row.Parent = scroller

			local lbl = makeLabel(row, labelStr, 12, Enum.Font.GothamBold, C.text, Enum.TextXAlignment.Left)
			lbl.Position = UDim2.fromOffset(12, 0)
			lbl.Size = UDim2.new(1, -110, 1, 0)
			lbl.ZIndex = 34

			local state = curVal
			local btn = makeButton(row, state and "ON" or "OFF", state and C.emerald or C.bgTrack, state and Color3.fromRGB(12, 22, 16) or C.muted, 11)
			btn.Position = UDim2.new(1, -84, 0.5, -13)
			btn.Size = UDim2.fromOffset(72, 26)
			btn.ZIndex = 34
			btn.MouseButton1Click:Connect(function()
				state = not state
				btn.Text = state and "ON" or "OFF"
				btn.BackgroundColor3 = state and C.emerald or C.bgTrack
				btn.TextColor3 = state and Color3.fromRGB(12, 22, 16) or C.muted
				onChange(state)
			end)
		end

		addSlider("Graphics Quality (FPS <-> Ultra BSL)", 0, 100, settings.quality, function(v)
			local q = math.round(v)
			local tag = q < 30 and "Low" or (q < 75 and "Med" or "High")
			return string.format("%d%% (%s)", q, tag)
		end, function(v)
			settings.quality = math.round(v)
			callbacks.onSettingsChanged(settings)
		end)

		addSlider("Camera FOV", 60, 110, settings.fov, function(v)
			return string.format("%d deg", math.round(v))
		end, function(v)
			settings.fov = math.round(v)
			callbacks.onSettingsChanged(settings)
		end)

		addSlider("Mouse Sensitivity", 0.2, 2.5, settings.sensitivity, function(v)
			return string.format("%.2fx", v)
		end, function(v)
			settings.sensitivity = v
			callbacks.onSettingsChanged(settings)
		end)

		addSlider("Music Volume", 0, 100, settings.musicVolume, function(v)
			return string.format("%d%%", math.round(v))
		end, function(v)
			settings.musicVolume = math.round(v)
			callbacks.onSettingsChanged(settings)
		end)

		addToggle("Auto-Sprint", settings.autoSprint, function(val)
			settings.autoSprint = val
			callbacks.onSettingsChanged(settings)
		end)
		addToggle("Jump Assist (Coyote + Buffer)", settings.jumpAssist, function(val)
			settings.jumpAssist = val
			callbacks.onSettingsChanged(settings)
		end)
		addToggle("Show Other Players", settings.showPlayers, function(val)
			settings.showPlayers = val
			callbacks.onSettingsChanged(settings)
		end)
		addToggle("Motion Blur", settings.motionBlur, function(val)
			settings.motionBlur = val
			callbacks.onSettingsChanged(settings)
		end)
		addToggle("Custom Snowfall", settings.snowfall, function(val)
			settings.snowfall = val
			callbacks.onSettingsChanged(settings)
		end)
	end

	refreshActivePanel = function()
		if not activePanel then return end
		clearModalBody()
		modalCoinsLbl.Text = string.format("%d Coins", (profile.coins :: number?) or 0)
		if activePanel == "Shop" then
			buildShopPanel()
		elseif activePanel == "Inventory" then
			buildInventoryPanel()
		elseif activePanel == "Quests" then
			buildQuestsPanel()
		elseif activePanel == "Codes" then
			buildCodesPanel()
		elseif activePanel == "Settings" then
			buildSettingsPanel()
		end
	end

	local function togglePanel(panelName: string, shopTabOverride: string?)
		if activeSpinnerBusy then return end
		if shopTabOverride then activeShopTab = shopTabOverride end
		if activePanel == panelName and not shopTabOverride then
			closeAllPanels()
			return
		end
		activePanel = panelName
		modal.Visible = true
		refreshActivePanel()
		callbacks.onPanelStateChanged(true)
	end

	-- Wire Dock Action Buttons
	local dockDefs = {
		{ label = "[G] Shop", panel = "Shop", order = 1 },
		{ label = "[Z] Bag", panel = "Inventory", order = 2 },
		{ label = "[Q] Quests", panel = "Quests", order = 3 },
		{ label = "[K] Codes", panel = "Codes", order = 4 },
		{ label = "[O] Settings", panel = "Settings", order = 5 },
	}
	for _, d in ipairs(dockDefs) do
		local b = makeButton(btnStrip, d.label, C.bgCard, C.text, 11)
		b.LayoutOrder = d.order
		b.Size = UDim2.fromOffset(63, 30)
		b.ZIndex = 8
		addStroke(b, C.stroke, 0.5, 1)
		b.MouseButton1Click:Connect(function()
			togglePanel(d.panel)
		end)
	end

	hourlyPeek.MouseButton1Click:Connect(function()
		togglePanel("Shop", "Daily")
	end)
	rebirthBtn.MouseButton1Click:Connect(function()
		local res = callbacks.onRebirth()
		if res and res.ok then
			rebirthBtn.Visible = false
		end
	end)
	prevTrackBtn.MouseButton1Click:Connect(callbacks.onPrevTrack)
	playPauseBtn.MouseButton1Click:Connect(callbacks.onTogglePlayPause)
	nextTrackBtn.MouseButton1Click:Connect(callbacks.onNextTrack)

	rescueBuyBtn.MouseButton1Click:Connect(function()
		local res = callbacks.onRequestRescue()
		if res and res.ok then
			rescueBanner.Visible = false
		end
	end)
	rescueCloseBtn.MouseButton1Click:Connect(function()
		rescueBanner.Visible = false
	end)

	-- Animate golden shimmer gradients smoothly (~20 Hz) & update hourly countdown (2 Hz)
	local uiAnimAccum = 0
	local uiTimerAccum = 0
	RunService.RenderStepped:Connect(function(dt: number)
		uiAnimAccum += dt
		uiTimerAccum += dt
		if uiAnimAccum >= 0.05 then
			uiAnimAccum = 0
			local t = (os.clock() * 0.85) % 2.4 - 1.2
			for _, grad in ipairs(shimmerGradients) do
				local par = grad.Parent
				if par and par:IsA("GuiObject") and par.Visible then
					local anc = par.Parent
					if anc == nil or not anc:IsA("GuiObject") or anc.Visible then
						grad.Offset = Vector2.new(t, 0)
					end
				end
			end
		end
		if uiTimerAccum >= 0.5 then
			uiTimerAccum = 0
			local rem = math.max(0, ((profile.hourlyEndUnix :: number?) or 0) - os.time())
			local hStr = string.format("%02d:%02d", math.floor(rem / 60), rem % 60)
			if hStr ~= lastHourlyStr then
				lastHourlyStr = hStr
				hourlyTimerLbl.Text = hStr
			end
		end
	end)

	local toastToken = 0
	local bcastToken = 0
	local lastTopStr = ""
	local lastStatStr = ""
	local lastMusicTitleStr = ""
	local lastMusicSubStr = ""
	local lastPausedState: boolean? = nil
	local lastHourlyStr = ""

	local controller = {}

	function controller.applyProfile(newProfile: { [string]: any })
		for k, v in pairs(newProfile) do
			profile[k] = v
		end
		modalCoinsLbl.Text = string.format("%d Coins", (profile.coins :: number?) or 0)
		local dealIds = profile.hourlyDealIds or {}
		if #dealIds > 0 then
			for _, d in ipairs(ParkourConfig.HOURLY_ROBUX_DEALS) do
				if d.id == dealIds[1] then
					hourlyDealTitle.Text = string.format("%s • R$%d", d.title, d.robux)
					break
				end
			end
		end
		if activePanel and not activeSpinnerBusy then
			refreshActivePanel()
		end
	end

	function controller.updateTelemetry(fps: number, stage: number, elapsed: number)
		local mins = math.floor(elapsed / 60)
		local secs = elapsed % 60
		local topStr = string.format("%d FPS  |  Stage %d/13  |  %02d:%04.1f", fps, stage, mins, secs)
		if topStr ~= lastTopStr then
			lastTopStr = topStr
			topChipLabel.Text = topStr
		end
		local mult = (profile.coinMult :: number?) or 1.0
		local sStr = string.format("Stage %d/13  •  %d Coins (%.1fx)  •  Rebirth %d  •  Best %s", stage, profile.coins or 0, mult, profile.rebirths or 0, profile.bestTime or "--:--.-")
		if sStr ~= lastStatStr then
			lastStatStr = sStr
			statLine.Text = sStr
		end
		local canRebirth = (localPlayer:GetAttribute("Finished") == true) or stage >= 13
		rebirthBtn.Visible = canRebirth
	end

	function controller.updateProgressPlayers(entries: { { userId: number, pct: number, isLocal: boolean } })
		local activeMap: { [number]: boolean } = {}
		for _, e in ipairs(entries) do
			activeMap[e.userId] = true
			local node = getOrCreateAvatarNode(e.userId, e.isLocal)
			node.currentPct += (e.pct - node.currentPct) * 0.25
			local yPos = 1 - math.clamp(node.currentPct, 0, 1)
			node.root.Position = UDim2.new(0.5, 0, yPos, 0)
			if e.isLocal then
				progFill.Size = UDim2.fromScale(1, math.clamp(node.currentPct, 0, 1))
				node.pctTag.Text = string.format("%d%%", math.round(node.currentPct * 100))
			end
		end
		for uid, node in pairs(avatarNodes) do
			if not activeMap[uid] then
				node.root:Destroy()
				avatarNodes[uid] = nil
			end
		end
	end

	function controller.popAvatarBubble(userId: number, text: string, accent: Color3?)
		local node = avatarNodes[userId] or getOrCreateAvatarNode(userId, userId == localPlayer.UserId)
		node.bubbleToken += 1
		local tok = node.bubbleToken
		node.bubbleLbl.Text = text
		node.bubbleLbl.TextColor3 = accent or C.text
		node.bubble.Size = UDim2.fromOffset(math.clamp(#text * 7 + 20, 74, 215), 24)
		node.bubble.Visible = true
		task.delay(7.0, function()
			if node.bubbleToken == tok and node.bubble.Parent then
				node.bubble.Visible = false
			end
		end)
	end

	function controller.updateMusicBar(title: string, packName: string, paused: boolean, progress01: number, timeStr: string)
		local tTitle = "♫ " .. title
		if tTitle ~= lastMusicTitleStr then
			lastMusicTitleStr = tTitle
			musicTitleLbl.Text = tTitle
		end
		local tSub = packName .. " • " .. timeStr
		if tSub ~= lastMusicSubStr then
			lastMusicSubStr = tSub
			musicSubLbl.Text = tSub
		end
		if paused ~= lastPausedState then
			lastPausedState = paused
			playPauseBtn.Text = paused and "▶" or "⏸"
		end
		musicScrubFill.Size = UDim2.fromScale(math.clamp(progress01, 0, 1), 1)
	end

	function controller.showToast(msg: string, color: Color3?)
		toastToken += 1
		local tok = toastToken
		toastBanner.Visible = true
		toastLbl.Text = msg
		toastLbl.TextColor3 = color or C.emerald
		toastBanner.BackgroundTransparency = 0.2
		toastLbl.TextTransparency = 0
		task.delay(2.5, function()
			if toastToken == tok then
				toastBanner.Visible = false
			end
		end)
	end

	function controller.showBroadcast(msg: string, color: Color3?)
		bcastToken += 1
		local tok = bcastToken
		broadcastBanner.Visible = true
		broadcastLbl.Text = msg
		local col = color or C.gold
		broadcastLbl.TextColor3 = col
		broadcastStroke.Color = col
		broadcastBanner.BackgroundTransparency = 0.1
		broadcastStroke.Transparency = 0.2
		broadcastLbl.TextTransparency = 0
		task.delay(5.5, function()
			if bcastToken == tok then
				broadcastBanner.Visible = false
			end
		end)
	end

	function controller.setWrongWay(visible: boolean)
		wrongWayBanner.Visible = visible
	end

	function controller.showRescueOffer(cost: number, fallCount: number)
		rescueLbl.Text = string.format("Fell %d times! Return right where you fell?", fallCount)
		rescueBuyBtn.Text = string.format("Return (%d R$)", cost)
		rescueBanner.Visible = true
	end

	function controller.hideRescueOffer()
		rescueBanner.Visible = false
	end

	function controller.triggerDeathVignette()
		deathOverlay.Visible = true
		deathOverlay.BackgroundTransparency = 0.35
		deathStroke.Transparency = 0.05
		TweenService:Create(deathOverlay, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()
		TweenService:Create(deathStroke, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Transparency = 1,
		}):Play()
		task.delay(0.58, function()
			deathOverlay.Visible = false
		end)
	end

	function controller.setMouseFreeIndicator(free: boolean)
		mouseBadge.Text = free and "CURSOR FREE [L-Alt]" or "L-Alt: Cursor"
		mouseBadge.TextColor3 = free and C.gold or C.muted
	end

	function controller.togglePanel(name: string, shopTab: string?)
		togglePanel(name, shopTab)
	end

	function controller.closeAllPanels()
		closeAllPanels()
	end

	function controller.isAnyPanelOpen(): boolean
		return activePanel ~= nil
	end

	function controller.getSettings(): ClientSettings
		return settings
	end

	function controller.applySettings(patch: { [string]: any })
		for k, v in pairs(patch) do
			(settings :: { [string]: any })[k] = v
		end
		callbacks.onSettingsChanged(settings)
		if activePanel == "Settings" then
			refreshActivePanel()
		end
	end

	return controller
end

return ParkourUI

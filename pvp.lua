local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = pcall(function() return game:GetService("VirtualInputManager") end) and game:GetService("VirtualInputManager") or nil

local player = Players.LocalPlayer
local playerGui = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 5)
local camera = workspace.CurrentCamera

local lockedTargetRef = player:FindFirstChild("LockedTargetRef") or Instance.new("ObjectValue")
lockedTargetRef.Name = "LockedTargetRef"
lockedTargetRef.Parent = player

local S = {
	LOCK_KEY = Enum.KeyCode.Q,
	lockedTarget = nil,
	isLocked = false,
	autoLockEnabled = false,
	autoLockMode = 1, -- 1 = Người & Quái, 2 = Chỉ Người, 3 = Chỉ Quái
	autoLockRange = 180,
	lastAutoScan = 0,

	camAssist = false,
	strictDirection = false,
	targetHighlight = nil,
	autoRotateConn = nil,
	lockPitchAngle = 28,

	-- Hướng (All vũ khí)
	aimLeadBase = 0.12,
	aimLeadDistScale = 0.0025,
	aimLeadMax = 0.30,
	smoothedTargetVel = Vector3.zero,
	rawTargetFlatVel = Vector3.zero,
	lastTrackedTarget = nil,
	aimPresetIndex = 2,
	AIM_PRESETS = {
		{ label = "Gần (0.09)", val = 0.09 },
		{ label = "Vừa (0.12)", val = 0.12 },
		{ label = "Xa (0.20)",  val = 0.20 },
	},

	-- TAKI (Bắt E xa -> Hãm ném -> Bắt R xa + Ngắt lướt gần không xung đột)
	takiEnabled = false,
	takiERange = 40,
	takiEStick = 3.8,
	takiRRange = 45,
	takiRStick = 5.0,
	eCatchDistance = 8.0,
	eThrowDampen = 0.85,
	eControlDuration = 0.62,
	eArmedUntil = 0,
	isEControlActive = false,
	eControlStartTime = 0,
	eTargetModel = nil,
	targetWatchConns = {},
	lastTakiELunge = -999,
	lastTakiRLunge = -999,
	takiSkillGraceUntil = 0, -- Miễn trừ ngắt lướt 0.5s khi vừa tung E/R
	eDampenOnlyUntil = 0,    -- Chỉ hãm địch (không kéo ngược mình) khi vừa bấm R

	antiDashCloseEnabled = false,
	antiDashCloseRange = 10,

	-- NARU (Hút F áp sát rồi tung chiêu)
	naruEnabled = false,
	skillKeyList = { "F", "Z", "X", "C", "V", "E", "R" },
	skillKeyIndex = 1,
	boundSkillKeyName = "F",
	pullCooldown = 4.0,
	lastPullTime = -999,
	stickDistance = 3.5,
	pullMaxRange = 55,
	pullSpeed = 520,
	isPullingToTarget = false,
	pullStartTime = 0,
	pullMaxDuration = 0.14,
	pendingSkillBtn = nil,
	pendingSkillKey = nil,
	bypassPullHook = false,
	isPickingSkillButton = false,
	manuallyBoundButton = nil,
	autoDetectedSkillButton = nil,
	hookedButtons = {},

	-- Chung: Buff, ESP, Fix Lag, Giảm nghẽn
	speedEnabled = false,
	customWalkSpeed = 32,
	defaultWalkSpeed = 16,
	dashBuffEnabled = false,
	dashMultiplier = 1.8,
	currentZoom = 24,
	pinchStartZoom = 24,
	maxZoomLimit = 100,
	fovEnabled = false,
	customFOV = 90,
	defaultFOV = 70,

	espEnabled = false,
	espIncludeNPC = true,
	espTextSize = 14,
	ESP_MIN_SIZE = 8,
	ESP_MAX_SIZE = 32,
	espMaxDistance = 1500,
	espRecords = {},
	lastEspUpdate = 0,
	isDraggingEspSlider = false,

	lowGfxEnabled = false,
	lowGfxToken = 0,
	savedLighting = nil,
	savedPostFX = {},
	savedParts = {},
	savedLights = {},
	savedDecals = {},
	savedTerrain = nil,

	netOptEnabled = false,
	savedAmbientSounds = {},
	lastGcStep = 0,
	lastStatsUpdate = 0,
	frameCounter = 0,
	currentFps = 60,

	dragInput = nil,
	dragStart = nil,
	startPos = nil,
	trackedHumanoids = {},
}

local UI = {}

local function registerHumanoidModel(inst)
	if inst:IsA("Humanoid") and inst.Parent and inst.Parent:IsA("Model") then
		S.trackedHumanoids[inst.Parent] = true
	end
end

for _, obj in ipairs(workspace:GetDescendants()) do
	if obj:IsA("Humanoid") and obj.Parent and obj.Parent:IsA("Model") then
		S.trackedHumanoids[obj.Parent] = true
	end
end

workspace.DescendantAdded:Connect(registerHumanoidModel)
workspace.DescendantRemoving:Connect(function(inst)
	if S.trackedHumanoids[inst] then
		S.trackedHumanoids[inst] = nil
	elseif inst:IsA("Humanoid") and inst.Parent then
		S.trackedHumanoids[inst.Parent] = nil
	end
end)

local oldGui = playerGui:FindFirstChild("TightLockOnUI")
if oldGui then oldGui:Destroy() end

UI.gui = Instance.new("ScreenGui")
UI.gui.Name = "TightLockOnUI"
UI.gui.ResetOnSpawn = false
UI.gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
UI.gui.IgnoreGuiInset = true
UI.gui.DisplayOrder = 50
UI.gui.Parent = playerGui

UI.pullTouchShield = Instance.new("TextButton")
UI.pullTouchShield.Name = "PullTouchShield"
UI.pullTouchShield.BackgroundTransparency = 1
UI.pullTouchShield.Text = ""
UI.pullTouchShield.AutoButtonColor = false
UI.pullTouchShield.Visible = false
UI.pullTouchShield.ZIndex = 100
UI.pullTouchShield.Parent = UI.gui

UI.espFolder = Instance.new("Folder")
UI.espFolder.Name = "ESPFolder"
UI.espFolder.Parent = UI.gui

-- =========================================================================
-- THANH ĐIỀU KHIỂN CHÍNH
-- =========================================================================
UI.container = Instance.new("Frame")
UI.container.Name = "LockContainer"
UI.container.Size = UDim2.new(0, 492, 0, 38)
UI.container.Position = UDim2.new(1, -504, 0.14, 0)
UI.container.BackgroundColor3 = Color3.fromRGB(245, 248, 255)
UI.container.BorderSizePixel = 0
UI.container.Active = true
UI.container.Parent = UI.gui
Instance.new("UICorner", UI.container).CornerRadius = UDim.new(0, 8)

local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(30, 110, 230)
stroke.Thickness = 1.5
stroke.Parent = UI.container

UI.dragGrip = Instance.new("TextLabel")
UI.dragGrip.Size = UDim2.new(0, 20, 1, -6)
UI.dragGrip.Position = UDim2.new(0, 3, 0, 3)
UI.dragGrip.BackgroundColor3 = Color3.fromRGB(225, 235, 252)
UI.dragGrip.Text = "≡"
UI.dragGrip.TextColor3 = Color3.fromRGB(30, 110, 230)
UI.dragGrip.Font = Enum.Font.GothamBold
UI.dragGrip.TextSize = 14
UI.dragGrip.Active = true
UI.dragGrip.Parent = UI.container
Instance.new("UICorner", UI.dragGrip).CornerRadius = UDim.new(0, 5)

local function makeTopBtn(xPos, width, text, bgColor, textColor)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, width, 1, -6)
	btn.Position = UDim2.new(0, xPos, 0, 3)
	btn.BackgroundColor3 = bgColor
	btn.Text = text
	btn.TextColor3 = textColor or Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Parent = UI.container
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
	return btn
end

UI.lockBtn     = makeTopBtn(26,  78, "LOCK: TẮT",  Color3.fromRGB(230, 238, 252), Color3.fromRGB(25, 65, 150))
UI.autoLockBtn = makeTopBtn(107, 56, "Auto: OFF",  Color3.fromRGB(130, 145, 175))
UI.camBtn      = makeTopBtn(166, 52, "Cam: OFF",   Color3.fromRGB(130, 145, 175))
UI.dirBtn      = makeTopBtn(221, 64, "Hướng: OFF", Color3.fromRGB(130, 145, 175))
UI.takiTopBtn  = makeTopBtn(288, 72, "TAKI: OFF",  Color3.fromRGB(130, 145, 175))
UI.naruTopBtn  = makeTopBtn(363, 78, "NARU: OFF",  Color3.fromRGB(130, 145, 175))
UI.drawerBtn   = makeTopBtn(444, 44, "Menu ▼",     Color3.fromRGB(225, 235, 252), Color3.fromRGB(25, 65, 150))

-- =========================================================================
-- NGĂN MỞ RỘNG 3 TAB: [ TAKI ] | [ NARU ] | [ CHUNG ]
-- =========================================================================
UI.drawer = Instance.new("Frame")
UI.drawer.Name = "BuffDrawer"
UI.drawer.Size = UDim2.new(0, 376, 0, 272)
UI.drawer.Position = UDim2.new(1, -376, 1, 6)
UI.drawer.BackgroundColor3 = Color3.fromRGB(245, 248, 255)
UI.drawer.BorderSizePixel = 0
UI.drawer.ClipsDescendants = true
UI.drawer.Visible = false
UI.drawer.Parent = UI.container
Instance.new("UICorner", UI.drawer).CornerRadius = UDim.new(0, 8)

local drawerStroke = Instance.new("UIStroke")
drawerStroke.Color = Color3.fromRGB(30, 110, 230)
drawerStroke.Thickness = 1.5
drawerStroke.Parent = UI.drawer

local tabBar = Instance.new("Frame")
tabBar.Size = UDim2.new(1, -12, 0, 28)
tabBar.Position = UDim2.new(0, 6, 0, 6)
tabBar.BackgroundColor3 = Color3.fromRGB(228, 236, 252)
tabBar.BorderSizePixel = 0
tabBar.Parent = UI.drawer
Instance.new("UICorner", tabBar).CornerRadius = UDim.new(0, 6)

local function makeTabBtn(xScale, text)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1 / 3, -4, 1, -4)
	b.Position = UDim2.new(xScale, 2, 0, 2)
	b.BackgroundColor3 = Color3.fromRGB(228, 236, 252)
	b.Text = text
	b.TextColor3 = Color3.fromRGB(35, 65, 130)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 11
	b.Parent = tabBar
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
	return b
end

UI.tabTakiBtn  = makeTabBtn(0,     "TAKI (E-R)")
UI.tabNaruBtn  = makeTabBtn(1 / 3, "NARU (Hút F)")
UI.tabChungBtn = makeTabBtn(2 / 3, "CHUNG")

local function makeTabPage(name, canvasHeight)
	local sf = Instance.new("ScrollingFrame")
	sf.Name = name
	sf.Size = UDim2.new(1, -4, 1, -40)
	sf.Position = UDim2.new(0, 2, 0, 38)
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.ScrollBarThickness = 5
	sf.ScrollBarImageColor3 = Color3.fromRGB(30, 110, 230)
	sf.CanvasSize = UDim2.new(0, 0, 0, canvasHeight)
	sf.Visible = false
	sf.Parent = UI.drawer
	return sf
end

UI.pageTaki  = makeTabPage("PageTaki",  244)
UI.pageNaru  = makeTabPage("PageNaru",  160)
UI.pageChung = makeTabPage("PageChung", 370)

local function switchTab(activeName)
	UI.pageTaki.Visible  = (activeName == "TAKI")
	UI.pageNaru.Visible  = (activeName == "NARU")
	UI.pageChung.Visible = (activeName == "CHUNG")

	local tabs = {
		{ btn = UI.tabTakiBtn,  isOn = activeName == "TAKI",  color = Color3.fromRGB(210, 75, 55) },
		{ btn = UI.tabNaruBtn,  isOn = activeName == "NARU",  color = Color3.fromRGB(20, 150, 110) },
		{ btn = UI.tabChungBtn, isOn = activeName == "CHUNG", color = Color3.fromRGB(30, 110, 230) },
	}
	for _, t in ipairs(tabs) do
		t.btn.BackgroundColor3 = t.isOn and t.color or Color3.fromRGB(228, 236, 252)
		t.btn.TextColor3 = t.isOn and Color3.new(1, 1, 1) or Color3.fromRGB(35, 65, 130)
	end
end

UI.tabTakiBtn.MouseButton1Click:Connect(function() switchTab("TAKI") end)
UI.tabNaruBtn.MouseButton1Click:Connect(function() switchTab("NARU") end)
UI.tabChungBtn.MouseButton1Click:Connect(function() switchTab("CHUNG") end)
switchTab("TAKI")

local function makeLabel(parent, yPos, text)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0, 132, 0, 25)
	lbl.Position = UDim2.new(0, 10, 0, yPos)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = Color3.fromRGB(25, 35, 55)
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 12
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Parent = parent
	return lbl
end

local function makeInputBox(parent, xPos, yPos, width, defaultText)
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(0, width, 0, 25)
	box.Position = UDim2.new(0, xPos, 0, yPos)
	box.BackgroundColor3 = Color3.new(1, 1, 1)
	box.Text = defaultText
	box.TextColor3 = Color3.fromRGB(20, 40, 80)
	box.Font = Enum.Font.GothamBold
	box.TextSize = 12
	box.ClearTextOnFocus = false
	box.Parent = parent
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(180, 200, 235)
	s.Parent = box
	return box
end

local function makeSmallBtn(parent, xPos, yPos, width, text, color)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(0, width, 0, 25)
	btn.Position = UDim2.new(0, xPos, 0, yPos)
	btn.BackgroundColor3 = color
	btn.Text = text
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 11
	btn.Parent = parent
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
	return btn
end

-- TAB 1: TAKI
makeLabel(UI.pageTaki, 8, "Chế độ TAKI:")
UI.takiPanelToggleBtn = makeSmallBtn(UI.pageTaki, 144, 8, 212, "TẮT (Bật sẽ tự tắt Hướng)", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageTaki, 42, "Tầm bắt E / Sát:")
UI.takiERangeBox = makeInputBox(UI.pageTaki, 144, 42, 102, tostring(S.takiERange))
UI.takiEStickBox = makeInputBox(UI.pageTaki, 254, 42, 102, tostring(S.takiEStick))

makeLabel(UI.pageTaki, 76, "Tầm bắt R / Sát:")
UI.takiRRangeBox = makeInputBox(UI.pageTaki, 144, 76, 102, tostring(S.takiRRange))
UI.takiRStickBox = makeInputBox(UI.pageTaki, 254, 76, 102, tostring(S.takiRStick))

makeLabel(UI.pageTaki, 110, "Giữ tầm R / Hãm E:")
UI.eCatchDistBox = makeInputBox(UI.pageTaki, 144, 110, 48, tostring(S.eCatchDistance))
UI.eDampenBox    = makeInputBox(UI.pageTaki, 198, 110, 48, tostring(S.eThrowDampen))
UI.testECatchBtn = makeSmallBtn(UI.pageTaki, 254, 110, 102, "Test Hãm E->R", Color3.fromRGB(210, 75, 55))

makeLabel(UI.pageTaki, 144, "Ngắt lướt gần:")
UI.antiDashRangeBox  = makeInputBox(UI.pageTaki, 144, 144, 102, tostring(S.antiDashCloseRange))
UI.antiDashToggleBtn = makeSmallBtn(UI.pageTaki, 254, 144, 102, "TẮT", Color3.fromRGB(130, 145, 175))

do
	local note = Instance.new("TextLabel")
	note.Size = UDim2.new(1, -20, 0, 46)
	note.Position = UDim2.new(0, 10, 0, 180)
	note.BackgroundColor3 = Color3.fromRGB(235, 241, 252)
	note.Text = "Ngắt lướt gần: Đứng trong tầm này sẽ kìm lướt để đánh thường (tự miễn trừ 0.5s khi tung E/R); lùi ra khỏi tầm tự lướt lại."
	note.TextColor3 = Color3.fromRGB(45, 65, 110)
	note.Font = Enum.Font.Gotham
	note.TextSize = 11
	note.TextWrapped = true
	note.Parent = UI.pageTaki
	Instance.new("UICorner", note).CornerRadius = UDim.new(0, 6)
end

-- TAB 2: NARU
makeLabel(UI.pageNaru, 8, "Chế độ NARU:")
UI.naruPanelToggleBtn = makeSmallBtn(UI.pageNaru, 144, 8, 212, "TẮT", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageNaru, 42, "Gán chiêu Hút:")
UI.selectKeyBtn = makeSmallBtn(UI.pageNaru, 144, 42, 98, "Phím: F (Đổi)", Color3.fromRGB(30, 110, 230))
UI.pickUiBtn    = makeSmallBtn(UI.pageNaru, 248, 42, 108, "Gán nút chạm", Color3.fromRGB(20, 150, 110))

makeLabel(UI.pageNaru, 76, "CD (s) / Cự ly:")
UI.cdBox        = makeInputBox(UI.pageNaru, 144, 76, 46, tostring(S.pullCooldown))
UI.stickDistBox = makeInputBox(UI.pageNaru, 196, 76, 46, tostring(S.stickDistance))
UI.testPullBtn  = makeSmallBtn(UI.pageNaru, 248, 76, 108, "Test Hút Ngay", Color3.fromRGB(30, 110, 230))

makeLabel(UI.pageNaru, 110, "Tầm / Tốc Hút:")
UI.pullRangeBox = makeInputBox(UI.pageNaru, 144, 110, 102, tostring(S.pullMaxRange))
UI.pullSpeedBox = makeInputBox(UI.pageNaru, 254, 110, 102, tostring(S.pullSpeed))

-- TAB 3: CHUNG
makeLabel(UI.pageChung, 8, "Đón đầu Hướng:")
UI.aimLeadBox   = makeInputBox(UI.pageChung, 144, 8, 96, tostring(S.aimLeadBase))
UI.aimPresetBtn = makeSmallBtn(UI.pageChung, 246, 8, 110, S.AIM_PRESETS[S.aimPresetIndex].label, Color3.fromRGB(30, 110, 230))

makeLabel(UI.pageChung, 40, "Tầm Auto Lock:")
UI.autoRangeBox = makeInputBox(UI.pageChung, 144, 40, 212, tostring(S.autoLockRange))

makeLabel(UI.pageChung, 72, "Auto Lock mục tiêu:")
UI.autoTargetModeBtn = makeSmallBtn(UI.pageChung, 144, 72, 212, "Người & Quái", Color3.fromRGB(30, 110, 230))

makeLabel(UI.pageChung, 104, "Tốc độ chạy:")
UI.speedBox       = makeInputBox(UI.pageChung, 144, 104, 96, tostring(S.customWalkSpeed))
UI.speedToggleBtn = makeSmallBtn(UI.pageChung, 246, 104, 110, "TẮT", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageChung, 136, "Buff lướt (x):")
UI.dashMultBox   = makeInputBox(UI.pageChung, 144, 136, 96, tostring(S.dashMultiplier))
UI.dashToggleBtn = makeSmallBtn(UI.pageChung, 246, 136, 110, "TẮT", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageChung, 168, "Khoảng Zoom:")
UI.zoomMinusBtn = makeSmallBtn(UI.pageChung, 144, 168, 36, "-", Color3.fromRGB(30, 110, 230))
UI.zoomBox      = makeInputBox(UI.pageChung, 184, 168, 74, tostring(S.currentZoom))
UI.zoomPlusBtn  = makeSmallBtn(UI.pageChung, 262, 168, 36, "+", Color3.fromRGB(30, 110, 230))
UI.zoomMaxBtn   = makeSmallBtn(UI.pageChung, 302, 168, 54, "Xa", Color3.fromRGB(20, 150, 110))

makeLabel(UI.pageChung, 200, "Góc rộng FOV:")
UI.fovBox       = makeInputBox(UI.pageChung, 144, 200, 96, tostring(S.customFOV))
UI.fovToggleBtn = makeSmallBtn(UI.pageChung, 246, 200, 110, "TẮT", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageChung, 232, "ESP Mục tiêu:")
UI.espModeBtn   = makeSmallBtn(UI.pageChung, 144, 232, 96, "Tất cả (NPC)", Color3.fromRGB(30, 110, 230))
UI.espToggleBtn = makeSmallBtn(UI.pageChung, 246, 232, 110, "TẮT", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageChung, 264, "Cỡ chữ ESP:")
UI.espSliderTrack = Instance.new("TextButton")
UI.espSliderTrack.Size = UDim2.new(0, 170, 0, 10)
UI.espSliderTrack.Position = UDim2.new(0, 144, 0, 272)
UI.espSliderTrack.BackgroundColor3 = Color3.fromRGB(210, 224, 248)
UI.espSliderTrack.Text = ""
UI.espSliderTrack.AutoButtonColor = false
UI.espSliderTrack.Parent = UI.pageChung
Instance.new("UICorner", UI.espSliderTrack).CornerRadius = UDim.new(1, 0)

do
	local initAlpha = (S.espTextSize - S.ESP_MIN_SIZE) / (S.ESP_MAX_SIZE - S.ESP_MIN_SIZE)
	UI.espSliderFill = Instance.new("Frame")
	UI.espSliderFill.Size = UDim2.new(initAlpha, 0, 1, 0)
	UI.espSliderFill.BackgroundColor3 = Color3.fromRGB(30, 110, 230)
	UI.espSliderFill.BorderSizePixel = 0
	UI.espSliderFill.Parent = UI.espSliderTrack
	Instance.new("UICorner", UI.espSliderFill).CornerRadius = UDim.new(1, 0)

	UI.espSliderKnob = Instance.new("Frame")
	UI.espSliderKnob.Size = UDim2.new(0, 18, 0, 18)
	UI.espSliderKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	UI.espSliderKnob.Position = UDim2.new(initAlpha, 0, 0.5, 0)
	UI.espSliderKnob.BackgroundColor3 = Color3.new(1, 1, 1)
	UI.espSliderKnob.BorderSizePixel = 0
	UI.espSliderKnob.Parent = UI.espSliderTrack
	Instance.new("UICorner", UI.espSliderKnob).CornerRadius = UDim.new(1, 0)

	local ks = Instance.new("UIStroke")
	ks.Color = Color3.fromRGB(30, 110, 230)
	ks.Thickness = 2
	ks.Parent = UI.espSliderKnob

	UI.espSizeValLabel = Instance.new("TextLabel")
	UI.espSizeValLabel.Size = UDim2.new(0, 36, 0, 25)
	UI.espSizeValLabel.Position = UDim2.new(0, 320, 0, 264)
	UI.espSizeValLabel.BackgroundColor3 = Color3.new(1, 1, 1)
	UI.espSizeValLabel.Text = tostring(S.espTextSize)
	UI.espSizeValLabel.TextColor3 = Color3.fromRGB(20, 40, 80)
	UI.espSizeValLabel.Font = Enum.Font.GothamBold
	UI.espSizeValLabel.TextSize = 12
	UI.espSizeValLabel.Parent = UI.pageChung
	local es = Instance.new("UIStroke")
	es.Color = Color3.fromRGB(180, 200, 235)
	es.Parent = UI.espSizeValLabel
end

makeLabel(UI.pageChung, 296, "Fix Lag Map:")
UI.lowGfxBtn = makeSmallBtn(UI.pageChung, 144, 296, 212, "TẮT (Giữ tầm xa & Chiêu)", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageChung, 328, "Giảm nghẽn:")
UI.netOptBtn = makeSmallBtn(UI.pageChung, 144, 328, 96, "TẮT", Color3.fromRGB(130, 145, 175))
UI.netStatsLabel = Instance.new("TextLabel")
UI.netStatsLabel.Size = UDim2.new(0, 110, 0, 25)
UI.netStatsLabel.Position = UDim2.new(0, 246, 0, 328)
UI.netStatsLabel.BackgroundColor3 = Color3.fromRGB(230, 238, 252)
UI.netStatsLabel.Text = "-- ms | -- fps"
UI.netStatsLabel.TextColor3 = Color3.fromRGB(25, 65, 150)
UI.netStatsLabel.Font = Enum.Font.GothamBold
UI.netStatsLabel.TextSize = 11
UI.netStatsLabel.Parent = UI.pageChung
Instance.new("UICorner", UI.netStatsLabel).CornerRadius = UDim.new(0, 6)

-- =========================================================================
-- HÀM TIỆN ÍCH (BẢNG F)
-- =========================================================================
local F = {}

function F.getCharacterParts()
	local char = player.Character
	if not char then return nil, nil, nil end
	return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
end

function F.getModelRootPart(model)
	if not model then return nil end
	return model:FindFirstChild("HumanoidRootPart")
		or model.PrimaryPart
		or model:FindFirstChild("UpperTorso")
		or model:FindFirstChild("Torso")
		or model:FindFirstChild("Head")
		or model:FindFirstChildWhichIsA("BasePart")
end

function F.isTargetAlive(model, myChar)
	if not model or not model.Parent or model == myChar then return false end
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = F.getModelRootPart(model)
	return hum ~= nil and root ~= nil and hum.Health > 0
end

function F.getLivePingMs()
	local ok, val = pcall(function()
		return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
	end)
	return (ok and type(val) == "number") and math.floor(val) or 0
end

-- =========================================================================
-- ĐÓN ĐẦU MƯỢT (ALL VŨ KHÍ KHI BẬT HƯỚNG: ON)
-- =========================================================================
function F.updateSmoothedTargetVelocity(dt)
	if not S.isLocked or not S.lockedTarget then
		S.smoothedTargetVel = Vector3.zero
		S.rawTargetFlatVel = Vector3.zero
		S.lastTrackedTarget = nil
		return
	end
	if S.lockedTarget ~= S.lastTrackedTarget then
		S.lastTrackedTarget = S.lockedTarget
		S.smoothedTargetVel = Vector3.zero
		S.rawTargetFlatVel = Vector3.zero
	end
	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then
		S.smoothedTargetVel = Vector3.zero
		S.rawTargetFlatVel = Vector3.zero
		return
	end

	local rawVel = targetRoot.AssemblyLinearVelocity
	local flatRaw = Vector3.new(rawVel.X, 0, rawVel.Z)
	if flatRaw.Magnitude > 100 then flatRaw = flatRaw.Unit * 100 end
	S.rawTargetFlatVel = flatRaw

	local respondRate = 16
	if S.smoothedTargetVel.Magnitude > 4 then
		if flatRaw.Magnitude < S.smoothedTargetVel.Magnitude * 0.5 then
			respondRate = 32
		elseif flatRaw.Magnitude > 4 and flatRaw.Unit:Dot(S.smoothedTargetVel.Unit) < 0.45 then
			respondRate = 36
		end
	end
	local alpha = math.clamp(1 - math.exp(-dt * respondRate), 0.14, 0.72)
	S.smoothedTargetVel = S.smoothedTargetVel:Lerp(flatRaw, alpha)
end

function F.getPredictedAimPosition(myPos, targetRoot)
	local targetPos = targetRoot.Position
	if not S.strictDirection or S.aimLeadBase <= 0.001 then return targetPos end
	local speed = S.smoothedTargetVel.Magnitude
	if speed < 3.0 then return targetPos end

	local stabilityScale = 1.0
	if S.rawTargetFlatVel.Magnitude < speed * 0.55 then
		stabilityScale = 0.25
	elseif S.rawTargetFlatVel.Magnitude > 3 and S.rawTargetFlatVel.Unit:Dot(S.smoothedTargetVel.Unit) < 0.45 then
		stabilityScale = 0.2
	end

	local dist = (Vector3.new(targetPos.X, 0, targetPos.Z) - Vector3.new(myPos.X, 0, myPos.Z)).Magnitude
	local closeScale = math.clamp((dist - 4) / 14, 0.22, 1.0)
	local pingSec = math.clamp(F.getLivePingMs() / 1000, 0, 0.25) * 0.45
	local leadTime = math.clamp((S.aimLeadBase + dist * S.aimLeadDistScale + pingSec) * closeScale * stabilityScale, 0.01, S.aimLeadMax)
	return targetPos + (S.smoothedTargetVel * leadTime)
end

-- =========================================================================
-- ESP
-- =========================================================================
function F.removeEspForModel(model)
	local rec = S.espRecords[model]
	if rec then
		if rec.gui then rec.gui:Destroy() end
		S.espRecords[model] = nil
	end
end

function F.clearAllEsp()
	for model in pairs(S.espRecords) do F.removeEspForModel(model) end
end

function F.applyEspFontSizeToRecord(rec)
	if not rec or not rec.label or not rec.gui then return end
	rec.label.TextSize = S.espTextSize
	rec.gui.Size = UDim2.new(0, math.max(130, S.espTextSize * 12), 0, math.max(38, S.espTextSize * 3.1))
end

function F.getOrCreateEsp(model, adornee)
	local rec = S.espRecords[model]
	if rec and rec.gui and rec.gui.Parent then
		if rec.gui.Adornee ~= adornee then rec.gui.Adornee = adornee end
		return rec
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "TargetESP"
	bb.Adornee = adornee
	bb.AlwaysOnTop = true
	bb.StudsOffset = Vector3.new(0, 3.2, 0)
	bb.MaxDistance = S.espMaxDistance
	bb.Parent = UI.espFolder

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextStrokeTransparency = 0.2
	lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
	lbl.TextScaled = false
	lbl.Parent = bb

	rec = { gui = bb, label = lbl }
	S.espRecords[model] = rec
	F.applyEspFontSizeToRecord(rec)
	return rec
end

function F.updateESP()
	if not S.espEnabled then F.clearAllEsp() return end
	local myChar, _, myRoot = F.getCharacterParts()
	if not myRoot then return end
	local myPos = myRoot.Position
	local validNow = {}

	for model in pairs(S.trackedHumanoids) do
		if F.isTargetAlive(model, myChar) then
			local targetPlayer = Players:GetPlayerFromCharacter(model)
			if targetPlayer or S.espIncludeNPC then
				local headOrRoot = model:FindFirstChild("Head") or F.getModelRootPart(model)
				if headOrRoot then
					local dist = (headOrRoot.Position - myPos).Magnitude
					if dist <= S.espMaxDistance then
						validNow[model] = true
						local hum = model:FindFirstChildOfClass("Humanoid")
						local rec = F.getOrCreateEsp(model, headOrRoot)
						local displayName = targetPlayer and targetPlayer.DisplayName or model.Name
						local hp = hum and math.floor(hum.Health) or 0
						local maxHp = hum and math.floor(hum.MaxHealth) or 0

						rec.label.Text = string.format("%s\n[%d/%d HP | %dm]", displayName, hp, maxHp, math.floor(dist))
						if model == S.lockedTarget and S.isLocked then
							rec.label.TextColor3 = Color3.fromRGB(0, 220, 255)
						elseif targetPlayer then
							rec.label.TextColor3 = Color3.fromRGB(255, 95, 95)
						else
							rec.label.TextColor3 = Color3.fromRGB(255, 240, 140)
						end
					end
				end
			end
		elseif not model or not model.Parent then
			S.trackedHumanoids[model] = nil
		end
	end

	for model in pairs(S.espRecords) do
		if not validNow[model] then F.removeEspForModel(model) end
	end
end

function F.updateEspSliderFromX(screenX)
	local trackX = UI.espSliderTrack.AbsolutePosition.X
	local trackW = UI.espSliderTrack.AbsoluteSize.X
	if trackW <= 0 then return end
	local alpha = math.clamp((screenX - trackX) / trackW, 0, 1)
	S.espTextSize = math.clamp(math.floor(S.ESP_MIN_SIZE + alpha * (S.ESP_MAX_SIZE - S.ESP_MIN_SIZE) + 0.5), S.ESP_MIN_SIZE, S.ESP_MAX_SIZE)
	local snapped = (S.espTextSize - S.ESP_MIN_SIZE) / (S.ESP_MAX_SIZE - S.ESP_MIN_SIZE)
	UI.espSliderFill.Size = UDim2.new(snapped, 0, 1, 0)
	UI.espSliderKnob.Position = UDim2.new(snapped, 0, 0.5, 0)
	UI.espSizeValLabel.Text = tostring(S.espTextSize)
	for _, rec in pairs(S.espRecords) do F.applyEspFontSizeToRecord(rec) end
end

UI.espSliderTrack.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		S.isDraggingEspSlider = true
		UI.pageChung.ScrollingEnabled = false
		F.updateEspSliderFromX(input.Position.X)
	end
end)

-- =========================================================================
-- FIX LAG MAP & GIẢM NGHẼN
-- =========================================================================
local PROTECTED_KEYWORDS = {
	"effect", "vfx", "fx", "skill", "ability", "attack",
	"projectile", "beam", "kagune", "quinque", "spell", "hitbox", "weapon", "debris"
}

function F.isProtectedFromLowGfx(inst)
	if inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail")
		or inst:IsA("Fire") or inst:IsA("Smoke") or inst:IsA("Sparkles") or inst:IsA("Explosion") then
		return true
	end
	local curr = inst
	while curr and curr ~= workspace do
		if curr:IsA("Model") and curr:FindFirstChildOfClass("Humanoid") then return true end
		local lowerName = string.lower(curr.Name)
		for _, kw in ipairs(PROTECTED_KEYWORDS) do
			if string.find(lowerName, kw, 1, true) then return true end
		end
		curr = curr.Parent
	end
	return false
end

function F.optimizeMapObject(obj)
	if not obj or not obj.Parent or F.isProtectedFromLowGfx(obj) then return end
	if obj:IsA("BasePart") and not obj:IsA("Terrain") then
		if not S.savedParts[obj] then
			S.savedParts[obj] = { Material = obj.Material, CastShadow = obj.CastShadow, Reflectance = obj.Reflectance }
		end
		obj.Material = Enum.Material.SmoothPlastic
		obj.CastShadow = false
		obj.Reflectance = 0
	elseif obj:IsA("PointLight") or obj:IsA("SpotLight") or obj:IsA("SurfaceLight") then
		if S.savedLights[obj] == nil then S.savedLights[obj] = obj.Enabled end
		obj.Enabled = false
	elseif obj:IsA("Decal") or obj:IsA("Texture") then
		if S.savedDecals[obj] == nil then S.savedDecals[obj] = obj.Transparency end
		obj.Transparency = 1
	end
end

function F.setLowGraphics(enable)
	S.lowGfxEnabled = enable
	S.lowGfxToken += 1
	local myToken = S.lowGfxToken

	if enable then
		UI.lowGfxBtn.Text = "Đang tối ưu..."
		UI.lowGfxBtn.BackgroundColor3 = Color3.fromRGB(235, 130, 20)

		if not S.savedLighting then
			S.savedLighting = {
				GlobalShadows = Lighting.GlobalShadows,
				FogEnd = Lighting.FogEnd,
				FogStart = Lighting.FogStart,
				EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
				EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
			}
		end
		Lighting.GlobalShadows = false
		Lighting.FogStart = 99999
		Lighting.FogEnd = 100000
		Lighting.EnvironmentDiffuseScale = 0
		Lighting.EnvironmentSpecularScale = 0

		for _, fx in ipairs(Lighting:GetChildren()) do
			if fx:IsA("BloomEffect") or fx:IsA("BlurEffect") or fx:IsA("DepthOfFieldEffect")
				or fx:IsA("SunRaysEffect") or fx:IsA("ColorCorrectionEffect") then
				if not S.savedPostFX[fx] then S.savedPostFX[fx] = { Enabled = fx.Enabled } end
				fx.Enabled = false
			elseif fx:IsA("Atmosphere") then
				if not S.savedPostFX[fx] then S.savedPostFX[fx] = { Density = fx.Density, Haze = fx.Haze } end
				fx.Density = 0
				fx.Haze = 0
			end
		end

		local terrain = workspace:FindFirstChildOfClass("Terrain")
		if terrain then
			if not S.savedTerrain then
				S.savedTerrain = {
					WaterWaveSize = terrain.WaterWaveSize,
					WaterWaveSpeed = terrain.WaterWaveSpeed,
					WaterReflectance = terrain.WaterReflectance,
					WaterTransparency = terrain.WaterTransparency,
				}
			end
			terrain.WaterWaveSize = 0
			terrain.WaterWaveSpeed = 0
			terrain.WaterReflectance = 0
			terrain.WaterTransparency = 0
			pcall(function() if sethiddenproperty then sethiddenproperty(terrain, "Decoration", false) end end)
		end

		task.spawn(function()
			local descendants = workspace:GetDescendants()
			for i = 1, #descendants do
				if S.lowGfxToken ~= myToken then return end
				F.optimizeMapObject(descendants[i])
				if i % 250 == 0 then task.wait() end
			end
			if S.lowGfxToken == myToken then
				UI.lowGfxBtn.Text = "BẬT (Tầm xa + Giữ Chiêu)"
				UI.lowGfxBtn.BackgroundColor3 = Color3.fromRGB(20, 150, 110)
			end
		end)
	else
		UI.lowGfxBtn.Text = "TẮT (Giữ tầm xa & Chiêu)"
		UI.lowGfxBtn.BackgroundColor3 = Color3.fromRGB(130, 145, 175)

		if S.savedLighting then
			Lighting.GlobalShadows = S.savedLighting.GlobalShadows
			Lighting.FogEnd = S.savedLighting.FogEnd
			Lighting.FogStart = S.savedLighting.FogStart
			Lighting.EnvironmentDiffuseScale = S.savedLighting.EnvironmentDiffuseScale
			Lighting.EnvironmentSpecularScale = S.savedLighting.EnvironmentSpecularScale
		end
		for fx, data in pairs(S.savedPostFX) do
			if fx and fx.Parent then
				if data.Enabled ~= nil then fx.Enabled = data.Enabled end
				if data.Density ~= nil then fx.Density = data.Density end
				if data.Haze ~= nil then fx.Haze = data.Haze end
			end
		end
		local terrain = workspace:FindFirstChildOfClass("Terrain")
		if terrain and S.savedTerrain then
			terrain.WaterWaveSize = S.savedTerrain.WaterWaveSize
			terrain.WaterWaveSpeed = S.savedTerrain.WaterWaveSpeed
			terrain.WaterReflectance = S.savedTerrain.WaterReflectance
			terrain.WaterTransparency = S.savedTerrain.WaterTransparency
			pcall(function() if sethiddenproperty then sethiddenproperty(terrain, "Decoration", true) end end)
		end
		task.spawn(function()
			local count = 0
			for part, data in pairs(S.savedParts) do
				if S.lowGfxToken ~= myToken then return end
				if part and part.Parent then
					part.Material = data.Material
					part.CastShadow = data.CastShadow
					part.Reflectance = data.Reflectance
				end
				count += 1
				if count % 250 == 0 then task.wait() end
			end
			for light, wasEnabled in pairs(S.savedLights) do
				if S.lowGfxToken ~= myToken then return end
				if light and light.Parent then light.Enabled = wasEnabled end
			end
			for decal, oldTrans in pairs(S.savedDecals) do
				if S.lowGfxToken ~= myToken then return end
				if decal and decal.Parent then decal.Transparency = oldTrans end
			end
		end)
	end
end

workspace.DescendantAdded:Connect(function(obj)
	if S.lowGfxEnabled then F.optimizeMapObject(obj) end
end)

function F.applyNetOptimization(enable)
	S.netOptEnabled = enable
	UI.netOptBtn.Text = enable and "BẬT" or "TẮT"
	UI.netOptBtn.BackgroundColor3 = enable and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
	if enable then
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("Sound") and obj.Looped and not F.isProtectedFromLowGfx(obj) then
				if S.savedAmbientSounds[obj] == nil then S.savedAmbientSounds[obj] = obj.Volume end
				obj.Volume = 0
			end
		end
	else
		for snd, vol in pairs(S.savedAmbientSounds) do
			if snd and snd.Parent then snd.Volume = vol end
		end
	end
end

-- Kéo thả thanh menu & zoom
UI.dragGrip.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		S.dragInput = input
		S.dragStart = input.Position
		S.startPos = UI.container.Position
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if S.isDraggingEspSlider and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		F.updateEspSliderFromX(input.Position.X)
		return
	end
	if input == S.dragInput and S.dragStart then
		local delta = input.Position - S.dragStart
		UI.container.Position = UDim2.new(S.startPos.X.Scale, S.startPos.X.Offset + delta.X, S.startPos.Y.Scale, S.startPos.Y.Offset + delta.Y)
	elseif input.UserInputType == Enum.UserInputType.MouseWheel and S.isLocked then
		S.currentZoom = math.clamp(S.currentZoom - input.Position.Z * 3, 6, S.maxZoomLimit)
		UI.zoomBox.Text = tostring(math.floor(S.currentZoom))
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if S.isDraggingEspSlider then
			S.isDraggingEspSlider = false
			UI.pageChung.ScrollingEnabled = true
		end
	end
	if input == S.dragInput then S.dragInput = nil S.dragStart = nil end
end)

UserInputService.TouchPinch:Connect(function(_, scale, _, state)
	if not S.isLocked then return end
	if state == Enum.UserInputState.Begin then
		S.pinchStartZoom = S.currentZoom
	elseif state == Enum.UserInputState.Change and scale > 0.05 then
		S.currentZoom = math.clamp(S.pinchStartZoom / scale, 6, S.maxZoomLimit)
		UI.zoomBox.Text = tostring(math.floor(S.currentZoom))
	end
end)

-- =========================================================================
-- CƠ CHẾ TAKI: BẮT E XA -> HÃM NÉM -> BẮT R XA + NGẮT LƯỚT GẦN
-- =========================================================================
function F.updateTakiVisual()
	if S.isEControlActive then
		UI.takiTopBtn.Text = "HÃM E->R!"
		UI.takiTopBtn.BackgroundColor3 = Color3.fromRGB(235, 130, 20)
	else
		UI.takiTopBtn.Text = S.takiEnabled and "TAKI: ON" or "TAKI: OFF"
		UI.takiTopBtn.BackgroundColor3 = S.takiEnabled and Color3.fromRGB(210, 75, 55) or Color3.fromRGB(130, 145, 175)
	end
	UI.takiPanelToggleBtn.Text = S.takiEnabled and "ĐANG BẬT (E xa + Hãm + R xa)" or "TẮT (Bật sẽ tự tắt Hướng)"
	UI.takiPanelToggleBtn.BackgroundColor3 = S.takiEnabled and Color3.fromRGB(210, 75, 55) or Color3.fromRGB(130, 145, 175)
end

-- Ngắt lướt tự động khi đứng gần mục tiêu (có miễn trừ 0.5s sau khi bấm E/R)
function F.applyCloseRangeAntiDash(myChar, hum, myRoot)
	if not S.antiDashCloseEnabled or not S.isLocked or not S.lockedTarget then return false end
	if S.isPullingToTarget or S.isEControlActive or os.clock() < S.takiSkillGraceUntil then return false end
	if not F.isTargetAlive(S.lockedTarget, myChar) then return false end

	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then return false end

	local flatDist = Vector3.new(targetRoot.Position.X - myRoot.Position.X, 0, targetRoot.Position.Z - myRoot.Position.Z).Magnitude
	if flatDist > S.antiDashCloseRange then
		return false
	end

	for _, mover in ipairs(myRoot:GetChildren()) do
		if mover:IsA("BodyVelocity") or mover:IsA("LinearVelocity") or mover:IsA("BodyForce") or mover:IsA("VectorForce") then
			mover:Destroy()
		end
	end

	local maxWalk = math.max(hum.WalkSpeed, S.speedEnabled and S.customWalkSpeed or S.defaultWalkSpeed) + 3
	local vel = myRoot.AssemblyLinearVelocity
	local flatVel = Vector3.new(vel.X, 0, vel.Z)
	if flatVel.Magnitude > maxWalk then
		local moveDir = hum.MoveDirection
		local flatMove = Vector3.new(moveDir.X, 0, moveDir.Z)
		if flatMove.Magnitude > 0.1 then
			local clamped = flatMove.Unit * hum.WalkSpeed
			myRoot.AssemblyLinearVelocity = Vector3.new(clamped.X, vel.Y, clamped.Z)
		else
			myRoot.AssemblyLinearVelocity = Vector3.new(0, vel.Y, 0)
		end
	end

	return true
end

function F.performTakiGapClose(maxRange, stickDist)
	if not S.takiEnabled or not S.isLocked or not S.lockedTarget then return false end
	local myChar, hum, myRoot = F.getCharacterParts()
	if not myChar or not hum or not myRoot or hum.Health <= 0 then return false end
	if not F.isTargetAlive(S.lockedTarget, myChar) then return false end

	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then return false end

	local myPos = myRoot.Position
	local targetPos = targetRoot.Position
	local flatVec = Vector3.new(targetPos.X - myPos.X, 0, targetPos.Z - myPos.Z)
	local dist = flatVec.Magnitude
	if dist > maxRange or dist <= (stickDist + 0.4) then return false end

	local flatDir = flatVec.Unit
	local travelDist = dist - stickDist
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { myChar, S.lockedTarget }

	local wallHit = workspace:Raycast(myPos, flatDir * (travelDist + 1.4), rayParams)
	local nextPos = wallHit and (wallHit.Position - flatDir * 1.2) or (myPos + flatDir * travelDist)

	local nextY = myPos.Y
	local yDiff = targetPos.Y - myPos.Y
	if math.abs(yDiff) > 1.5 and math.abs(yDiff) < 16 then nextY = targetPos.Y end

	myRoot.AssemblyLinearVelocity = Vector3.zero
	myRoot.AssemblyAngularVelocity = Vector3.zero
	hum.AutoRotate = false
	myRoot.CFrame = CFrame.lookAt(Vector3.new(nextPos.X, nextY, nextPos.Z), Vector3.new(targetPos.X, nextY, targetPos.Z))
	return true
end

function F.startEThrowControl(targetModel)
	if not S.takiEnabled then return end
	local myChar, _, myRoot = F.getCharacterParts()
	if not myChar or not myRoot or not F.isTargetAlive(targetModel, myChar) then return end
	S.eArmedUntil = 0
	S.isEControlActive = true
	S.eControlStartTime = os.clock()
	S.eTargetModel = targetModel
	F.updateTakiVisual()
end

function F.onTakiETriggered()
	if not S.takiEnabled then return end
	local now = os.clock()
	S.eArmedUntil = now + 2.4
	S.takiSkillGraceUntil = now + 0.5
	if (now - S.lastTakiELunge) >= 0.45 then
		S.lastTakiELunge = now
		F.performTakiGapClose(S.takiERange, S.takiEStick)
	end
end

function F.onTakiRTriggered()
	if not S.takiEnabled then return end
	local now = os.clock()
	S.takiSkillGraceUntil = now + 0.5
	-- Không tắt hãm E ngay lập tức: giữ hãm vận tốc địch thêm 0.18s trong lúc lao vào bắt R
	if S.isEControlActive then
		S.eDampenOnlyUntil = now + 0.18
	end
	if (now - S.lastTakiRLunge) >= 0.45 then
		S.lastTakiRLunge = now
		F.performTakiGapClose(S.takiRRange, S.takiRStick)
	end
end

function F.stepEThrowControl(dt)
	if not S.isEControlActive then return end
	local now = os.clock()
	local elapsed = now - S.eControlStartTime
	if elapsed >= S.eControlDuration or not S.takiEnabled then
		S.isEControlActive = false
		S.eTargetModel = nil
		F.updateTakiVisual()
		return
	end

	local myChar, hum, myRoot = F.getCharacterParts()
	if not myChar or not hum or not myRoot or hum.Health <= 0 then
		S.isEControlActive = false
		S.eTargetModel = nil
		F.updateTakiVisual()
		return
	end

	local target = F.isTargetAlive(S.eTargetModel, myChar) and S.eTargetModel or (F.isTargetAlive(S.lockedTarget, myChar) and S.lockedTarget or nil)
	if not target then
		S.isEControlActive = false
		S.eTargetModel = nil
		F.updateTakiVisual()
		return
	end

	local targetRoot = F.getModelRootPart(target)
	if not targetRoot or elapsed < 0.04 then return end

	local myPos = myRoot.Position
	local targetPos = targetRoot.Position
	local flatVec = Vector3.new(targetPos.X - myPos.X, 0, targetPos.Z - myPos.Z)
	local dist = flatVec.Magnitude
	local flatDir = (dist > 0.05) and flatVec.Unit or Vector3.new(myRoot.CFrame.LookVector.X, 0, myRoot.CFrame.LookVector.Z).Unit

	local tVel = targetRoot.AssemblyLinearVelocity
	local outwardSpeed = Vector3.new(tVel.X, 0, tVel.Z):Dot(flatDir)

	-- Luôn hãm lực văng của địch (kể cả trong 0.18s sau khi vừa bấm R)
	if dist >= (S.eCatchDistance * 0.65) and outwardSpeed > 3 then
		local retainRatio = math.clamp(1 - (S.eThrowDampen * math.min(dt * 16, 0.88)), 0.12, 0.95)
		targetRoot.AssemblyLinearVelocity = Vector3.new(tVel.X * retainRatio, tVel.Y, tVel.Z * retainRatio)
	end

	-- Chỉ kéo nhân vật mình bám tầm nếu chưa bấm R
	if now >= S.eDampenOnlyUntil and dist > S.eCatchDistance then
		local excess = dist - S.eCatchDistance
		local stepDist = math.min(excess, excess * math.clamp(dt * 14, 0.15, 0.5) + 0.45)
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = { myChar, target }
		local wallHit = workspace:Raycast(myPos, flatDir * (stepDist + 1.8), rayParams)
		if not wallHit then
			local nextPos = myPos + flatDir * stepDist
			myRoot.CFrame = CFrame.lookAt(nextPos, Vector3.new(targetPos.X, nextPos.Y, targetPos.Z))
		end
	end
end

function F.watchTargetForEGrab(targetModel)
	for _, conn in ipairs(S.targetWatchConns) do conn:Disconnect() end
	S.targetWatchConns = {}
	if not targetModel then return end

	local targetHum = targetModel:FindFirstChildOfClass("Humanoid")
	local targetRoot = F.getModelRootPart(targetModel)

	if targetHum then
		local prevHp = targetHum.Health
		table.insert(S.targetWatchConns, targetHum.HealthChanged:Connect(function(newHp)
			if newHp < prevHp and newHp > 0 and os.clock() <= S.eArmedUntil then
				F.startEThrowControl(targetModel)
			end
			prevHp = newHp
		end))
	end

	if targetRoot then
		table.insert(S.targetWatchConns, targetRoot.ChildAdded:Connect(function(child)
			if os.clock() <= S.eArmedUntil then
				if child:IsA("BodyVelocity") or child:IsA("LinearVelocity") or child:IsA("Weld") or child:IsA("WeldConstraint") then
					F.startEThrowControl(targetModel)
				end
			end
		end))
	end
end

-- =========================================================================
-- CAMERA & NARU (HÚT F ÁP SÁT RỒI TUNG CHIÊU ĐÚNG NÚT)
-- =========================================================================
function F.applyZoomDistance(dist)
	S.currentZoom = math.clamp(dist, 6, S.maxZoomLimit)
	UI.zoomBox.Text = tostring(math.floor(S.currentZoom))
	player.CameraMaxZoomDistance = S.maxZoomLimit
	if not S.isLocked then
		local oldMin = player.CameraMinZoomDistance
		player.CameraMinZoomDistance = S.currentZoom
		task.defer(function() player.CameraMinZoomDistance = oldMin end)
	end
end

function F.computeLockCameraCFrame(myChar, myRoot, targetRoot)
	local myPos = myRoot.Position
	local aimPos = S.strictDirection and F.getPredictedAimPosition(myPos, targetRoot) or targetRoot.Position
	local flatVec = Vector3.new(aimPos.X - myPos.X, 0, aimPos.Z - myPos.Z)
	local dist = flatVec.Magnitude
	local flatDir = (dist > 0.05) and flatVec.Unit or Vector3.new(myRoot.CFrame.LookVector.X, 0, myRoot.CFrame.LookVector.Z).Unit

	local focusPoint = myPos + flatDir * math.min(dist * 0.45, 25) + Vector3.new(0, 1.5, 0)
	local pitchRad = math.rad(S.lockPitchAngle)
	local desiredCamPos = focusPoint + Vector3.new(0, math.sin(pitchRad) * S.currentZoom, 0) - (flatDir * (math.cos(pitchRad) * S.currentZoom))

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { myChar, S.lockedTarget }
	local wallHit = workspace:Raycast(focusPoint, desiredCamPos - focusPoint, rayParams)
	if wallHit then desiredCamPos = wallHit.Position - (desiredCamPos - focusPoint).Unit * 1.2 end
	return CFrame.lookAt(desiredCamPos, focusPoint)
end

function F.resolveRealSkillButton(guiObj)
	local curr = guiObj
	local best = nil
	while curr and curr ~= playerGui and not curr:IsDescendantOf(UI.gui) do
		if curr:IsA("GuiButton") then
			local sz = curr.AbsoluteSize
			if sz.X >= 18 and sz.Y >= 18 and sz.X <= 190 and sz.Y <= 190 then best = curr end
		end
		curr = curr.Parent
	end
	if best then return best end
	curr = guiObj
	while curr and curr ~= playerGui and not curr:IsDescendantOf(UI.gui) do
		if curr:IsA("GuiObject") then
			local sz = curr.AbsoluteSize
			if sz.X >= 24 and sz.Y >= 24 and sz.X <= 150 and sz.Y <= 150 then return curr end
		end
		curr = curr.Parent
	end
	return nil
end

function F.isButtonMatchingSkillKey(btn, keyLower)
	local sz = btn.AbsoluteSize
	if sz.X < 18 or sz.Y < 18 or sz.X > 190 or sz.Y > 190 then return false end
	local nameLower = string.lower(btn.Name)
	local textLower = btn:IsA("TextButton") and string.lower(btn.Text) or ""
	if textLower == "" then
		local childLbl = btn:FindFirstChildWhichIsA("TextLabel", true)
		if childLbl then textLower = string.lower(childLbl.Text) end
	end
	return (nameLower == keyLower)
		or (textLower == keyLower)
		or (string.find(nameLower, "skill" .. keyLower, 1, true) ~= nil)
		or (string.find(nameLower, "_" .. keyLower, 1, true) ~= nil)
		or (string.find(nameLower, "key" .. keyLower, 1, true) ~= nil)
end

function F.refreshAutoDetectedSkillButton()
	S.autoDetectedSkillButton = nil
	local keyLower = string.lower(S.boundSkillKeyName)
	for _, obj in ipairs(playerGui:GetDescendants()) do
		if obj:IsA("GuiButton") and not obj:IsDescendantOf(UI.gui) and F.isButtonMatchingSkillKey(obj, keyLower) then
			S.autoDetectedSkillButton = obj
			break
		end
	end
end

function F.getActiveSkillButton()
	if S.manuallyBoundButton and S.manuallyBoundButton.Parent then return S.manuallyBoundButton end
	if S.autoDetectedSkillButton and S.autoDetectedSkillButton.Parent then return S.autoDetectedSkillButton end
	F.refreshAutoDetectedSkillButton()
	return S.autoDetectedSkillButton
end

function F.updatePullTouchShield()
	local btn = F.getActiveSkillButton()
	local canShield = S.naruEnabled
		and S.isLocked
		and S.lockedTarget ~= nil
		and not S.isPickingSkillButton
		and not S.isPullingToTarget
		and not S.bypassPullHook
		and btn ~= nil
		and btn.Visible
		and (os.clock() - S.lastPullTime) >= S.pullCooldown

	if canShield then
		local myChar, _, myRoot = F.getCharacterParts()
		local targetRoot = F.getModelRootPart(S.lockedTarget)
		if myRoot and targetRoot and F.isTargetAlive(S.lockedTarget, myChar) then
			local flatDist = Vector3.new(targetRoot.Position.X - myRoot.Position.X, 0, targetRoot.Position.Z - myRoot.Position.Z).Magnitude
			if flatDist > (S.stickDistance + 0.5) and flatDist <= S.pullMaxRange then
				local absPos = btn.AbsolutePosition
				local absSize = btn.AbsoluteSize
				if absSize.X >= 18 and absSize.Y >= 18 then
					local inset = GuiService:GetGuiInset()
					local hostGui = btn:FindFirstAncestorWhichIsA("ScreenGui")
					local ox = (hostGui and hostGui.IgnoreGuiInset) and 0 or inset.X
					local oy = (hostGui and hostGui.IgnoreGuiInset) and 0 or inset.Y
					UI.pullTouchShield.Position = UDim2.fromOffset(absPos.X + ox, absPos.Y + oy)
					UI.pullTouchShield.Size = UDim2.fromOffset(absSize.X, absSize.Y)
					UI.pullTouchShield.Visible = true
					return
				end
			end
		end
	end
	UI.pullTouchShield.Visible = false
end

function F.fireSkillButtonExact(btn)
	if not btn or not btn.Parent then return end
	local firedDirect = false
	if firesignal then
		for _, sigName in ipairs({ "MouseButton1Down", "MouseButton1Click", "Activated", "TouchTap" }) do
			local ok, sig = pcall(function() return btn[sigName] end)
			if ok and sig and pcall(firesignal, sig) then firedDirect = true end
		end
	end
	if not firedDirect and getconnections then
		for _, sigName in ipairs({ "MouseButton1Down", "MouseButton1Click", "Activated", "TouchTap" }) do
			local ok, sig = pcall(function() return btn[sigName] end)
			if ok and sig then
				for _, conn in ipairs(getconnections(sig)) do
					pcall(function() conn:Fire() end)
					firedDirect = true
				end
			end
		end
	end
	if not firedDirect and VirtualInputManager then
		local cx = btn.AbsolutePosition.X + btn.AbsoluteSize.X * 0.5
		local cy = btn.AbsolutePosition.Y + btn.AbsoluteSize.Y * 0.5
		pcall(function()
			VirtualInputManager:SendTouchEvent(99, 0, cx, cy)
			task.delay(0.03, function() VirtualInputManager:SendTouchEvent(99, 2, cx, cy) end)
		end)
	end
end

function F.releaseDelayedSkill()
	local btn = S.pendingSkillBtn
	local key = S.pendingSkillKey
	S.pendingSkillBtn = nil
	S.pendingSkillKey = nil
	S.bypassPullHook = true
	UI.pullTouchShield.Visible = false

	RunService.Heartbeat:Wait()

	if btn and btn.Parent then
		F.fireSkillButtonExact(btn)
	elseif key then
		if VirtualInputManager then
			pcall(function()
				VirtualInputManager:SendKeyEvent(true, key, false, game)
				task.delay(0.03, function() VirtualInputManager:SendKeyEvent(false, key, false, game) end)
			end)
		elseif keypress then
			pcall(function()
				keypress(key.Value)
				task.delay(0.03, function() if keyrelease then keyrelease(key.Value) end end)
			end)
		end
	end

	task.delay(0.12, function() S.bypassPullHook = false end)
end

function F.finishPullAndCast(shouldCastSkill)
	if not S.isPullingToTarget then return end
	S.isPullingToTarget = false

	local myChar, _, myRoot = F.getCharacterParts()
	if myRoot then
		myRoot.AssemblyLinearVelocity = Vector3.zero
		myRoot.AssemblyAngularVelocity = Vector3.zero
		if myChar and F.isTargetAlive(S.lockedTarget, myChar) then
			local targetRoot = F.getModelRootPart(S.lockedTarget)
			if targetRoot then
				local aimPos = F.getPredictedAimPosition(myRoot.Position, targetRoot)
				myRoot.CFrame = CFrame.lookAt(myRoot.Position, Vector3.new(aimPos.X, myRoot.Position.Y, aimPos.Z))
			end
		end
	end

	if shouldCastSkill then
		task.spawn(F.releaseDelayedSkill)
	else
		S.pendingSkillBtn = nil
		S.pendingSkillKey = nil
	end
end

function F.tryStartPullToLockedTarget(ignoreCooldown, sourceBtn, sourceKey)
	if S.isPullingToTarget then return true end
	if not S.isLocked or not S.naruEnabled or not S.lockedTarget then return false end

	local now = os.clock()
	if not ignoreCooldown and (now - S.lastPullTime) < S.pullCooldown then return false end

	local myChar, hum, myRoot = F.getCharacterParts()
	if not myRoot or not hum or hum.Health <= 0 or not F.isTargetAlive(S.lockedTarget, myChar) then return false end
	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then return false end

	local flatDist = Vector3.new(targetRoot.Position.X - myRoot.Position.X, 0, targetRoot.Position.Z - myRoot.Position.Z).Magnitude
	if flatDist > S.pullMaxRange or flatDist <= (S.stickDistance + 0.5) then return false end

	if not ignoreCooldown then S.lastPullTime = now end
	for _, mover in ipairs(myRoot:GetChildren()) do
		if mover:IsA("BodyVelocity") or mover:IsA("LinearVelocity") then mover:Destroy() end
	end

	myRoot.AssemblyLinearVelocity = Vector3.zero
	myRoot.AssemblyAngularVelocity = Vector3.zero
	S.isPullingToTarget = true
	S.pullStartTime = now
	S.pendingSkillBtn = sourceBtn
	S.pendingSkillKey = sourceKey
	UI.pullTouchShield.Visible = false
	hum.AutoRotate = false
	return true
end

UI.pullTouchShield.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		local btn = F.getActiveSkillButton()
		if not F.tryStartPullToLockedTarget(false, btn, nil) then
			S.pendingSkillBtn = btn
			S.pendingSkillKey = nil
			task.spawn(F.releaseDelayedSkill)
		end
	end
end)

function F.stepPullToTarget(dt)
	if not S.isPullingToTarget then return end
	if (os.clock() - S.pullStartTime) >= S.pullMaxDuration then F.finishPullAndCast(true) return end

	local myChar, hum, myRoot = F.getCharacterParts()
	if not myChar or not hum or not myRoot or hum.Health <= 0 or not S.isLocked or not F.isTargetAlive(S.lockedTarget, myChar) then
		F.finishPullAndCast(true)
		return
	end
	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then F.finishPullAndCast(true) return end

	local predictedTargetPos = targetRoot.Position + S.smoothedTargetVel * 0.08
	local myPos = myRoot.Position
	local flatVec = Vector3.new(predictedTargetPos.X - myPos.X, 0, predictedTargetPos.Z - myPos.Z)
	local dist = flatVec.Magnitude
	if dist <= (S.stickDistance + 0.35) then F.finishPullAndCast(true) return end

	local flatDir = flatVec.Unit
	local moveStep = math.min(math.max(0, dist - S.stickDistance), S.pullSpeed * dt)

	local yDiff = predictedTargetPos.Y - myPos.Y
	local nextY = myPos.Y
	if math.abs(yDiff) > 1.5 and math.abs(yDiff) < 35 then
		nextY = myPos.Y + yDiff * math.clamp(moveStep / math.max(dist, 0.1), 0, 1)
	end

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { myChar, S.lockedTarget }
	local wallHit = workspace:Raycast(myPos, flatDir * (moveStep + 1.5), rayParams)

	myRoot.AssemblyLinearVelocity = Vector3.zero
	myRoot.AssemblyAngularVelocity = Vector3.zero

	if wallHit then
		local safePos = wallHit.Position - flatDir * 1.2
		myRoot.CFrame = CFrame.lookAt(Vector3.new(safePos.X, nextY, safePos.Z), Vector3.new(predictedTargetPos.X, nextY, predictedTargetPos.Z))
		F.finishPullAndCast(true)
		return
	end

	local nextPos = Vector3.new(myPos.X + flatDir.X * moveStep, nextY, myPos.Z + flatDir.Z * moveStep)
	myRoot.CFrame = CFrame.lookAt(nextPos, Vector3.new(predictedTargetPos.X, nextPos.Y, predictedTargetPos.Z))

	if S.camAssist then camera.CFrame = F.computeLockCameraCFrame(myChar, myRoot, targetRoot) end
	if (dist - moveStep) <= (S.stickDistance + 0.35) then F.finishPullAndCast(true) end
end

function F.attachTriggerToGuiButton(btn)
	if not btn:IsA("GuiButton") or btn:IsDescendantOf(UI.gui) or S.hookedButtons[btn] then return end
	S.hookedButtons[btn] = true
	if F.isButtonMatchingSkillKey(btn, string.lower(S.boundSkillKeyName)) then
		S.autoDetectedSkillButton = btn
	end
	btn.InputBegan:Connect(function(input)
		if S.isPickingSkillButton or S.bypassPullHook then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if S.takiEnabled then
				if F.isButtonMatchingSkillKey(btn, "e") then F.onTakiETriggered()
				elseif F.isButtonMatchingSkillKey(btn, "r") then F.onTakiRTriggered() end
			end
			if S.naruEnabled then
				if btn == S.manuallyBoundButton or F.isButtonMatchingSkillKey(btn, string.lower(S.boundSkillKeyName)) then
					F.tryStartPullToLockedTarget(false, btn, nil)
				end
			end
		end
	end)
end

for _, obj in ipairs(playerGui:GetDescendants()) do F.attachTriggerToGuiButton(obj) end
playerGui.DescendantAdded:Connect(F.attachTriggerToGuiButton)

function F.bindSkillKeyInterceptor()
	ContextActionService:UnbindAction("PreSkillLockPull")
	ContextActionService:UnbindAction("PreTakiEWatcher")
	ContextActionService:UnbindAction("PreTakiRWatcher")

	ContextActionService:BindActionAtPriority("PreTakiEWatcher", function(_, state)
		if state == Enum.UserInputState.Begin and S.takiEnabled then F.onTakiETriggered() end
		return Enum.ContextActionResult.Pass
	end, false, 3499, Enum.KeyCode.E)

	ContextActionService:BindActionAtPriority("PreTakiRWatcher", function(_, state)
		if state == Enum.UserInputState.Begin and S.takiEnabled then F.onTakiRTriggered() end
		return Enum.ContextActionResult.Pass
	end, false, 3498, Enum.KeyCode.R)

	local keyCode = Enum.KeyCode[S.boundSkillKeyName]
	if not keyCode then return end
	ContextActionService:BindActionAtPriority("PreSkillLockPull", function(_, state)
		if state == Enum.UserInputState.Begin and not S.bypassPullHook and S.naruEnabled then
			if F.tryStartPullToLockedTarget(false, nil, keyCode) then
				return Enum.ContextActionResult.Sink
			end
		end
		return Enum.ContextActionResult.Pass
	end, false, 3500, keyCode)
end

-- =========================================================================
-- LOCK-ON & CAMERA
-- =========================================================================
function F.clearHighlight()
	if S.targetHighlight then S.targetHighlight:Destroy() S.targetHighlight = nil end
end

function F.applyHighlight(model)
	F.clearHighlight()
	if not model then return end
	local hl = Instance.new("Highlight")
	hl.Name = "TightLockHighlight"
	hl.FillColor = Color3.fromRGB(30, 110, 230)
	hl.FillTransparency = 0.85
	hl.OutlineColor = Color3.fromRGB(0, 180, 255)
	hl.OutlineTransparency = 0.1
	hl.Adornee = model
	hl.Parent = UI.gui
	S.targetHighlight = hl
end

function F.syncCameraControl()
	local _, hum = F.getCharacterParts()
	if S.isLocked and S.camAssist and S.strictDirection then
		camera.CameraType = Enum.CameraType.Scriptable
	else
		camera.CameraType = Enum.CameraType.Custom
		if hum then camera.CameraSubject = hum end
		F.applyZoomDistance(S.currentZoom)
	end
end

function F.bindAutoRotateGuard(hum)
	if S.autoRotateConn then S.autoRotateConn:Disconnect() S.autoRotateConn = nil end
	if not hum then return end
	S.autoRotateConn = hum:GetPropertyChangedSignal("AutoRotate"):Connect(function()
		if S.isLocked and S.strictDirection and hum.AutoRotate then hum.AutoRotate = false end
	end)
end

function F.findBestTarget(maxRange, restrictToAutoLockMode)
	local myChar, _, myRoot = F.getCharacterParts()
	if not myRoot then return nil end
	local viewport = camera.ViewportSize
	local center = Vector2.new(viewport.X * 0.5, viewport.Y * 0.5)
	local bestOnScreen, smallestScreenDist = nil, math.huge
	local bestFallback, smallestWorldDist = nil, math.huge

	for obj in pairs(S.trackedHumanoids) do
		if F.isTargetAlive(obj, myChar) then
			local allowed = true
			if restrictToAutoLockMode then
				local isPlr = Players:GetPlayerFromCharacter(obj) ~= nil
				if S.autoLockMode == 2 then allowed = isPlr
				elseif S.autoLockMode == 3 then allowed = not isPlr end
			end
			if allowed then
				local root = F.getModelRootPart(obj)
				if root then
					local wDist = (root.Position - myRoot.Position).Magnitude
					if not maxRange or wDist <= maxRange then
						local screenPos, onScreen = camera:WorldToViewportPoint(root.Position)
						if onScreen and screenPos.Z > 0 then
							local pxDist = (Vector2.new(screenPos.X, screenPos.Y) - center).Magnitude
							if pxDist < smallestScreenDist then
								smallestScreenDist = pxDist
								bestOnScreen = obj
							end
						elseif wDist < smallestWorldDist then
							smallestWorldDist = wDist
							bestFallback = obj
						end
					end
				end
			end
		elseif not obj or not obj.Parent then
			S.trackedHumanoids[obj] = nil
		end
	end
	return bestOnScreen or bestFallback
end

function F.updateAutoLockVisual()
	UI.autoLockBtn.Text = S.autoLockEnabled and "Auto: ON" or "Auto: OFF"
	UI.autoLockBtn.BackgroundColor3 = S.autoLockEnabled and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
end

function F.setLockState(state, isFromAuto)
	local _, hum = F.getCharacterParts()
	S.isLocked = state
	if S.isLocked then
		S.lockedTarget = F.findBestTarget(isFromAuto and S.autoLockRange or nil, isFromAuto)
		if not S.lockedTarget then S.isLocked = false end
	else
		S.lockedTarget = nil
		S.smoothedTargetVel = Vector3.zero
		S.rawTargetFlatVel = Vector3.zero
		S.lastTrackedTarget = nil
		if not isFromAuto and S.autoLockEnabled then
			S.autoLockEnabled = false
			F.updateAutoLockVisual()
		end
	end

	lockedTargetRef.Value = S.lockedTarget
	player:SetAttribute("IsTargetLocked", S.isLocked)
	F.watchTargetForEGrab(S.lockedTarget)

	if hum then
		hum.AutoRotate = not S.isLocked
		F.bindAutoRotateGuard(hum)
	end
	F.syncCameraControl()

	if S.isLocked and S.lockedTarget then
		F.applyHighlight(S.lockedTarget)
		UI.lockBtn.BackgroundColor3 = Color3.fromRGB(30, 110, 230)
		UI.lockBtn.TextColor3 = Color3.new(1, 1, 1)
		UI.lockBtn.Text = "LOCK: BẬT"
	else
		F.clearHighlight()
		UI.lockBtn.BackgroundColor3 = Color3.fromRGB(230, 238, 252)
		UI.lockBtn.TextColor3 = Color3.fromRGB(25, 65, 150)
		UI.lockBtn.Text = "LOCK: TẮT"
	end
end

function F.enforceCharacterFacing()
	local now = os.clock()
	local myChar, hum, myRoot = F.getCharacterParts()
	if not myRoot or not hum or hum.Health <= 0 then
		if S.isLocked then F.setLockState(false, true) end
		return
	end

	if S.autoLockEnabled and (not S.isLocked or not F.isTargetAlive(S.lockedTarget, myChar)) then
		if now - S.lastAutoScan >= 0.15 then
			S.lastAutoScan = now
			local candidate = F.findBestTarget(S.autoLockRange, true)
			if candidate then F.setLockState(true, true)
			elseif S.isLocked then F.setLockState(false, true) end
		end
		if not S.isLocked then return end
	end

	if not S.isLocked then return end

	if not F.isTargetAlive(S.lockedTarget, myChar) then
		S.lockedTarget = F.findBestTarget(S.autoLockEnabled and S.autoLockRange or nil, S.autoLockEnabled)
		lockedTargetRef.Value = S.lockedTarget
		F.watchTargetForEGrab(S.lockedTarget)
		if S.lockedTarget then F.applyHighlight(S.lockedTarget)
		else F.setLockState(false, true) return end
	end

	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then return end
	if hum.AutoRotate then hum.AutoRotate = false end

	local myPos = myRoot.Position
	local aimPos = F.getPredictedAimPosition(myPos, targetRoot)
	local flatVec = Vector3.new(aimPos.X - myPos.X, 0, aimPos.Z - myPos.Z)
	if flatVec.Magnitude > 0.05 then
		myRoot.CFrame = CFrame.lookAt(myPos, myPos + flatVec.Unit)
	end

	if S.strictDirection then
		local angVel = myRoot.AssemblyAngularVelocity
		myRoot.AssemblyAngularVelocity = Vector3.new(angVel.X, 0, angVel.Z)
	end
end

-- =========================================================================
-- VÒNG LẶP CHÍNH
-- =========================================================================
RunService.Stepped:Connect(function()
	if S.isLocked then F.enforceCharacterFacing() end
end)

RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	S.frameCounter += 1
	F.updateSmoothedTargetVelocity(dt)

	if now - S.lastStatsUpdate >= 0.5 then
		S.currentFps = math.floor(S.frameCounter / (now - S.lastStatsUpdate) + 0.5)
		S.frameCounter = 0
		S.lastStatsUpdate = now
		if UI.drawer.Visible and UI.pageChung.Visible then
			UI.netStatsLabel.Text = string.format("%dms | %dfps", F.getLivePingMs(), S.currentFps)
		end
	end

	if S.netOptEnabled and (now - S.lastGcStep) >= 5.0 then
		S.lastGcStep = now
		pcall(function() collectgarbage("step", 50) end)
	end

	if now - S.lastEspUpdate >= 0.18 then
		S.lastEspUpdate = now
		F.updateESP()
	end

	if S.takiEnabled and not S.isEControlActive and now <= S.eArmedUntil and S.lockedTarget then
		local myChar, _, myRoot = F.getCharacterParts()
		if myChar and myRoot and F.isTargetAlive(S.lockedTarget, myChar) then
			local targetRoot = F.getModelRootPart(S.lockedTarget)
			if targetRoot and (targetRoot.Position - myRoot.Position).Magnitude <= (S.takiERange + 6) then
				if targetRoot.AssemblyLinearVelocity.Magnitude > 15 then
					F.startEThrowControl(S.lockedTarget)
				end
			end
		end
	end

	F.stepEThrowControl(dt)
	F.stepPullToTarget(dt)
	F.updatePullTouchShield()

	local remaining = S.pullCooldown - (now - S.lastPullTime)
	if S.isPullingToTarget then
		UI.naruTopBtn.Text = "ĐANG HÚT!"
		UI.naruTopBtn.BackgroundColor3 = Color3.fromRGB(235, 130, 20)
	elseif S.naruEnabled and remaining > 0 then
		UI.naruTopBtn.Text = string.format("CD: %.1fs", remaining)
		UI.naruTopBtn.BackgroundColor3 = Color3.fromRGB(130, 145, 175)
	else
		UI.naruTopBtn.Text = S.naruEnabled and ("NARU [" .. S.boundSkillKeyName .. "]") or "NARU: OFF"
		UI.naruTopBtn.BackgroundColor3 = S.naruEnabled and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
	end

	F.enforceCharacterFacing()

	local myChar, hum, myRoot = F.getCharacterParts()
	if not myRoot or not hum or hum.Health <= 0 or S.isPullingToTarget then return end

	local isDashSuppressed = F.applyCloseRangeAntiDash(myChar, hum, myRoot)

	if S.speedEnabled then
		if math.abs(hum.WalkSpeed - S.customWalkSpeed) > 0.05 then hum.WalkSpeed = S.customWalkSpeed end
		local moveDir = hum.MoveDirection
		local flatMove = Vector3.new(moveDir.X, 0, moveDir.Z)
		local vel = myRoot.AssemblyLinearVelocity
		if flatMove.Magnitude > 0.1 and hum.FloorMaterial ~= Enum.Material.Air then
			if Vector3.new(vel.X, 0, vel.Z).Magnitude < S.customWalkSpeed * 0.88 then
				local tv = flatMove.Unit * S.customWalkSpeed
				myRoot.AssemblyLinearVelocity = Vector3.new(tv.X, vel.Y, tv.Z)
			end
		end
	end

	if not isDashSuppressed and S.dashBuffEnabled and S.dashMultiplier > 1.01 then
		local vel = myRoot.AssemblyLinearVelocity
		local flatVel = Vector3.new(vel.X, 0, vel.Z)
		local speed = flatVel.Magnitude
		if speed > math.max(hum.WalkSpeed + 14, 34) and speed < 260 then
			local moveDir = hum.MoveDirection
			local flatMove = Vector3.new(moveDir.X, 0, moveDir.Z)
			local refDir = (flatMove.Magnitude > 0.1) and flatMove.Unit or Vector3.new(myRoot.CFrame.LookVector.X, 0, myRoot.CFrame.LookVector.Z).Unit
			if flatVel.Unit:Dot(refDir) > 0.45 then
				local extraDist = speed * (S.dashMultiplier - 1) * dt
				local rayParams = RaycastParams.new()
				rayParams.FilterType = Enum.RaycastFilterType.Exclude
				rayParams.FilterDescendantsInstances = { myChar }
				if not workspace:Raycast(myRoot.Position, flatVel.Unit * (extraDist + 1.5), rayParams) then
					myRoot.CFrame = myRoot.CFrame + (flatVel.Unit * extraDist)
				end
			end
		end
	end
end)

pcall(function() RunService:UnbindFromRenderStep("TightLockOnStep") end)
RunService:BindToRenderStep("TightLockOnStep", Enum.RenderPriority.Last.Value, function()
	if player.CameraMaxZoomDistance < S.maxZoomLimit then player.CameraMaxZoomDistance = S.maxZoomLimit end
	if S.fovEnabled and math.abs(camera.FieldOfView - S.customFOV) > 0.1 then camera.FieldOfView = S.customFOV end

	local myChar, _, myRoot = F.getCharacterParts()
	if not myRoot then return end
	if not S.isLocked then
		S.currentZoom = math.clamp((camera.CFrame.Position - (myRoot.Position + Vector3.new(0, 2, 0))).Magnitude, 6, S.maxZoomLimit)
		if not UI.zoomBox:IsFocused() then UI.zoomBox.Text = tostring(math.floor(S.currentZoom)) end
		return
	end

	F.enforceCharacterFacing()
	if not S.lockedTarget then return end
	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then return end
	if S.camAssist and (S.strictDirection or not UserInputService:GetFocusedTextBox()) then
		camera.CFrame = F.computeLockCameraCFrame(myChar, myRoot, targetRoot)
	end
end)

-- =========================================================================
-- SỰ KIỆN GIAO DIỆN
-- =========================================================================
function F.setStrictDirection(state)
	S.strictDirection = state
	UI.dirBtn.Text = S.strictDirection and "Hướng: ON" or "Hướng: OFF"
	UI.dirBtn.BackgroundColor3 = S.strictDirection and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
	F.syncCameraControl()
end

function F.setNaruState(state)
	S.naruEnabled = state
	UI.naruPanelToggleBtn.Text = S.naruEnabled and "ĐANG BẬT (Hút F áp sát)" or "TẮT"
	UI.naruPanelToggleBtn.BackgroundColor3 = S.naruEnabled and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
	if not S.naruEnabled then
		UI.pullTouchShield.Visible = false
		F.finishPullAndCast(false)
	elseif S.takiEnabled then
		S.takiEnabled = false
		S.isEControlActive = false
		S.eTargetModel = nil
		F.updateTakiVisual()
	end
end

function F.setTakiState(state)
	S.takiEnabled = state
	if not S.takiEnabled then
		S.isEControlActive = false
		S.eTargetModel = nil
	else
		if S.naruEnabled then F.setNaruState(false) end
		if S.strictDirection then F.setStrictDirection(false) end
	end
	F.updateTakiVisual()
end

UI.takiTopBtn.MouseButton1Click:Connect(function() F.setTakiState(not S.takiEnabled) end)
UI.takiPanelToggleBtn.MouseButton1Click:Connect(function() F.setTakiState(not S.takiEnabled) end)
UI.naruTopBtn.MouseButton1Click:Connect(function() F.setNaruState(not S.naruEnabled) end)
UI.naruPanelToggleBtn.MouseButton1Click:Connect(function() F.setNaruState(not S.naruEnabled) end)
UI.lockBtn.MouseButton1Click:Connect(function() F.setLockState(not S.isLocked, false) end)

UI.autoLockBtn.MouseButton1Click:Connect(function()
	S.autoLockEnabled = not S.autoLockEnabled
	F.updateAutoLockVisual()
	if S.autoLockEnabled and not S.isLocked then F.setLockState(true, true) end
end)

UI.camBtn.MouseButton1Click:Connect(function()
	S.camAssist = not S.camAssist
	UI.camBtn.Text = S.camAssist and "Cam: ON" or "Cam: OFF"
	UI.camBtn.BackgroundColor3 = S.camAssist and Color3.fromRGB(30, 110, 230) or Color3.fromRGB(130, 145, 175)
	F.syncCameraControl()
end)

UI.dirBtn.MouseButton1Click:Connect(function() F.setStrictDirection(not S.strictDirection) end)
UI.drawerBtn.MouseButton1Click:Connect(function()
	UI.drawer.Visible = not UI.drawer.Visible
	UI.drawerBtn.Text = UI.drawer.Visible and "Menu ▲" or "Menu ▼"
end)

-- Tab TAKI
UI.takiERangeBox.FocusLost:Connect(function()
	S.takiERange = math.clamp(tonumber(UI.takiERangeBox.Text) or 40, 6, 120)
	UI.takiERangeBox.Text = tostring(S.takiERange)
end)
UI.takiEStickBox.FocusLost:Connect(function()
	S.takiEStick = math.clamp(tonumber(UI.takiEStickBox.Text) or 3.8, 2.0, 12.0)
	UI.takiEStickBox.Text = tostring(S.takiEStick)
end)
UI.takiRRangeBox.FocusLost:Connect(function()
	S.takiRRange = math.clamp(tonumber(UI.takiRRangeBox.Text) or 45, 6, 120)
	UI.takiRRangeBox.Text = tostring(S.takiRRange)
end)
UI.takiRStickBox.FocusLost:Connect(function()
	S.takiRStick = math.clamp(tonumber(UI.takiRStickBox.Text) or 5.0, 2.0, 15.0)
	UI.takiRStickBox.Text = tostring(S.takiRStick)
end)
UI.eCatchDistBox.FocusLost:Connect(function()
	S.eCatchDistance = math.clamp(tonumber(UI.eCatchDistBox.Text) or 8.0, 3.0, 25.0)
	UI.eCatchDistBox.Text = tostring(S.eCatchDistance)
end)
UI.eDampenBox.FocusLost:Connect(function()
	S.eThrowDampen = math.clamp(tonumber(UI.eDampenBox.Text) or 0.85, 0.1, 0.95)
	UI.eDampenBox.Text = tostring(S.eThrowDampen)
end)
UI.testECatchBtn.MouseButton1Click:Connect(function()
	if not S.takiEnabled then F.setTakiState(true) end
	if not S.isLocked then F.setLockState(true, true) end
	if S.lockedTarget then F.startEThrowControl(S.lockedTarget) end
end)
UI.antiDashRangeBox.FocusLost:Connect(function()
	S.antiDashCloseRange = math.clamp(tonumber(UI.antiDashRangeBox.Text) or 10, 4, 30)
	UI.antiDashRangeBox.Text = tostring(S.antiDashCloseRange)
end)
UI.antiDashToggleBtn.MouseButton1Click:Connect(function()
	S.antiDashCloseEnabled = not S.antiDashCloseEnabled
	UI.antiDashToggleBtn.Text = S.antiDashCloseEnabled and "BẬT" or "TẮT"
	UI.antiDashToggleBtn.BackgroundColor3 = S.antiDashCloseEnabled and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
end)

-- Tab NARU
UI.pickUiBtn.MouseButton1Click:Connect(function()
	S.isPickingSkillButton = not S.isPickingSkillButton
	if S.isPickingSkillButton then
		UI.pullTouchShield.Visible = false
		UI.pickUiBtn.Text = "Chạm nút chiêu..."
		UI.pickUiBtn.BackgroundColor3 = Color3.fromRGB(235, 130, 20)
	else
		UI.pickUiBtn.Text = S.manuallyBoundButton and ("Đã gán: " .. string.sub(S.manuallyBoundButton.Name, 1, 8)) or "Gán nút chạm"
		UI.pickUiBtn.BackgroundColor3 = Color3.fromRGB(20, 150, 110)
	end
end)
UI.selectKeyBtn.MouseButton1Click:Connect(function()
	S.skillKeyIndex = (S.skillKeyIndex % #S.skillKeyList) + 1
	S.boundSkillKeyName = S.skillKeyList[S.skillKeyIndex]
	UI.selectKeyBtn.Text = "Phím: " .. S.boundSkillKeyName .. " (Đổi)"
	F.refreshAutoDetectedSkillButton()
	F.bindSkillKeyInterceptor()
end)
UI.cdBox.FocusLost:Connect(function()
	S.pullCooldown = math.clamp(tonumber(UI.cdBox.Text) or 4.0, 0.1, 60)
	UI.cdBox.Text = tostring(S.pullCooldown)
end)
UI.stickDistBox.FocusLost:Connect(function()
	S.stickDistance = math.clamp(tonumber(UI.stickDistBox.Text) or 3.5, 1.5, 15)
	UI.stickDistBox.Text = tostring(S.stickDistance)
end)
UI.pullRangeBox.FocusLost:Connect(function()
	S.pullMaxRange = math.clamp(tonumber(UI.pullRangeBox.Text) or 55, 8, 300)
	UI.pullRangeBox.Text = tostring(S.pullMaxRange)
end)
UI.pullSpeedBox.FocusLost:Connect(function()
	S.pullSpeed = math.clamp(tonumber(UI.pullSpeedBox.Text) or 520, 60, 1200)
	UI.pullSpeedBox.Text = tostring(S.pullSpeed)
end)
UI.testPullBtn.MouseButton1Click:Connect(function()
	if not S.naruEnabled then F.setNaruState(true) end
	F.tryStartPullToLockedTarget(true, nil, nil)
end)

-- Tab CHUNG
UI.aimLeadBox.FocusLost:Connect(function()
	S.aimLeadBase = math.clamp(tonumber(UI.aimLeadBox.Text) or 0.12, 0, 0.5)
	UI.aimLeadBox.Text = tostring(S.aimLeadBase)
end)
UI.aimPresetBtn.MouseButton1Click:Connect(function()
	S.aimPresetIndex = (S.aimPresetIndex % #S.AIM_PRESETS) + 1
	local p = S.AIM_PRESETS[S.aimPresetIndex]
	S.aimLeadBase = p.val
	UI.aimLeadBox.Text = tostring(S.aimLeadBase)
	UI.aimPresetBtn.Text = p.label
end)
UI.autoRangeBox.FocusLost:Connect(function()
	S.autoLockRange = math.clamp(tonumber(UI.autoRangeBox.Text) or 180, 20, 2000)
	UI.autoRangeBox.Text = tostring(S.autoLockRange)
end)
do
	local modeText = { "Người & Quái", "Chỉ Người", "Chỉ Quái" }
	local modeColor = { Color3.fromRGB(30, 110, 230), Color3.fromRGB(20, 150, 110), Color3.fromRGB(200, 90, 40) }
	UI.autoTargetModeBtn.MouseButton1Click:Connect(function()
		S.autoLockMode = (S.autoLockMode % 3) + 1
		UI.autoTargetModeBtn.Text = modeText[S.autoLockMode]
		UI.autoTargetModeBtn.BackgroundColor3 = modeColor[S.autoLockMode]
	end)
end
UI.speedToggleBtn.MouseButton1Click:Connect(function()
	S.speedEnabled = not S.speedEnabled
	UI.speedToggleBtn.Text = S.speedEnabled and "BẬT" or "TẮT"
	UI.speedToggleBtn.BackgroundColor3 = S.speedEnabled and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
	local _, hum = F.getCharacterParts()
	if hum then hum.WalkSpeed = S.speedEnabled and S.customWalkSpeed or S.defaultWalkSpeed end
end)
UI.speedBox.FocusLost:Connect(function()
	S.customWalkSpeed = math.clamp(tonumber(UI.speedBox.Text) or 16, 1, 500)
	UI.speedBox.Text = tostring(S.customWalkSpeed)
	if S.speedEnabled then
		local _, hum = F.getCharacterParts()
		if hum then hum.WalkSpeed = S.customWalkSpeed end
	end
end)
UI.dashToggleBtn.MouseButton1Click:Connect(function()
	S.dashBuffEnabled = not S.dashBuffEnabled
	UI.dashToggleBtn.Text = S.dashBuffEnabled and "BẬT" or "TẮT"
	UI.dashToggleBtn.BackgroundColor3 = S.dashBuffEnabled and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
end)
UI.dashMultBox.FocusLost:Connect(function()
	S.dashMultiplier = math.clamp(tonumber(UI.dashMultBox.Text) or 1.8, 1, 10)
	UI.dashMultBox.Text = tostring(S.dashMultiplier)
end)
UI.zoomMinusBtn.MouseButton1Click:Connect(function() F.applyZoomDistance(S.currentZoom - 6) end)
UI.zoomPlusBtn.MouseButton1Click:Connect(function() F.applyZoomDistance(S.currentZoom + 6) end)
UI.zoomMaxBtn.MouseButton1Click:Connect(function() F.applyZoomDistance(55) end)
UI.zoomBox.FocusLost:Connect(function() F.applyZoomDistance(tonumber(UI.zoomBox.Text) or 24) end)
UI.fovToggleBtn.MouseButton1Click:Connect(function()
	S.fovEnabled = not S.fovEnabled
	UI.fovToggleBtn.Text = S.fovEnabled and "BẬT" or "TẮT"
	UI.fovToggleBtn.BackgroundColor3 = S.fovEnabled and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
	if not S.fovEnabled then camera.FieldOfView = S.defaultFOV end
end)
UI.fovBox.FocusLost:Connect(function()
	S.customFOV = math.clamp(tonumber(UI.fovBox.Text) or 90, 50, 120)
	UI.fovBox.Text = tostring(S.customFOV)
end)
UI.espToggleBtn.MouseButton1Click:Connect(function()
	S.espEnabled = not S.espEnabled
	UI.espToggleBtn.Text = S.espEnabled and "BẬT" or "TẮT"
	UI.espToggleBtn.BackgroundColor3 = S.espEnabled and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
	if not S.espEnabled then F.clearAllEsp() else F.updateESP() end
end)
UI.espModeBtn.MouseButton1Click:Connect(function()
	S.espIncludeNPC = not S.espIncludeNPC
	UI.espModeBtn.Text = S.espIncludeNPC and "Tất cả (NPC)" or "Chỉ Player"
	F.updateESP()
end)
UI.lowGfxBtn.MouseButton1Click:Connect(function() F.setLowGraphics(not S.lowGfxEnabled) end)
UI.netOptBtn.MouseButton1Click:Connect(function() F.applyNetOptimization(not S.netOptEnabled) end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if S.isPickingSkillButton and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		local objects = playerGui:GetGuiObjectsAtPosition(input.Position.X, input.Position.Y)
		for _, obj in ipairs(objects) do
			if not obj:IsDescendantOf(UI.gui) then
				local realBtn = F.resolveRealSkillButton(obj)
				if realBtn then
					S.manuallyBoundButton = realBtn
					if realBtn:IsA("GuiButton") then F.attachTriggerToGuiButton(realBtn) end
					S.isPickingSkillButton = false
					UI.pickUiBtn.Text = "Đã gán: " .. string.sub(realBtn.Name, 1, 8)
					UI.pickUiBtn.BackgroundColor3 = Color3.fromRGB(20, 150, 110)
					return
				end
			end
		end
	end
	if gameProcessed then return end
	if input.KeyCode == S.LOCK_KEY then F.setLockState(not S.isLocked, false) end
end)

function F.onCharacterReady(char)
	S.isEControlActive = false
	S.eTargetModel = nil
	S.takiSkillGraceUntil = 0
	S.eDampenOnlyUntil = 0
	S.smoothedTargetVel = Vector3.zero
	S.rawTargetFlatVel = Vector3.zero
	S.lastTrackedTarget = nil
	UI.pullTouchShield.Visible = false
	F.finishPullAndCast(false)
	F.updateTakiVisual()
	F.setLockState(false, true)
	local hum = char:WaitForChild("Humanoid", 5)
	if hum then
		S.defaultWalkSpeed = hum.WalkSpeed
		if S.speedEnabled then hum.WalkSpeed = S.customWalkSpeed end
	end
	player.CameraMaxZoomDistance = S.maxZoomLimit
	F.bindSkillKeyInterceptor()
end

if player.Character then F.onCharacterReady(player.Character) end
player.CharacterAdded:Connect(F.onCharacterReady)
F.bindSkillKeyInterceptor()
F.applyNetOptimization(S.netOptEnabled)

S.fovEnabled = true
UI.fovToggleBtn.Text = "BẬT"
UI.fovToggleBtn.BackgroundColor3 = Color3.fromRGB(20, 150, 110)
camera.FieldOfView = S.customFOV
F.setLowGraphics(true)
local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 5)
local camera = workspace.CurrentCamera

local lockedTargetRef = player:FindFirstChild("LockedTargetRef") or Instance.new("ObjectValue")
lockedTargetRef.Name = "LockedTargetRef"
lockedTargetRef.Parent = player

local function newWeakKeyTable()
	return setmetatable({}, { __mode = "k" })
end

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
	camSmoothedFlatDir = nil,
	lastRenderClock = 0,

	-- Hướng (All vũ khí)
	aimLeadBase = 0.12,
	aimLeadDistScale = 0.0025,
	aimLeadMax = 0.30,
	smoothedTargetVel = Vector3.zero,
	rawTargetFlatVel = Vector3.zero,
	prevRawFlatVel = Vector3.zero,
	lastTargetPos = nil,
	targetYawRate = 0,
	lastTrackedTarget = nil,
	aimPresetIndex = 2,
	AIM_PRESETS = {
		{ label = "Gần (0.09)", val = 0.09 },
		{ label = "Vừa (0.12)", val = 0.12 },
		{ label = "Xa (0.20)",  val = 0.20 },
	},

	-- OWL (Chuẩn hóa từ log đo thực tế: 2D phẳng, hằng tốc, Pre-Aim + Snap tức thì)
	owlEnabled = false,
	owlLeadPercent = 100,       -- Tinh chỉnh độ đón đầu (50 -> 150%)
	owlUseWindup = true,        -- Bù độ trễ ra chiêu (Pre-Aim sẵn + đếm ngược khi bắn)
	owlUsePingComp = true,      -- Bù 80% ping thực tế (2 chiều hiển thị + gửi lệnh)
	owlArcPredict = true,       -- Đón cung tròn khi địch chạy vòng + bắt CFrame dash
	owlPresetIndex = 2,
	OWL_PRESETS = {
		{ label = "Nhẹ (85%)",    pct = 85 },
		{ label = "Chuẩn (100%)", pct = 100 },
		{ label = "Gắt (115%)",   pct = 115 },
	},
	OWL_SKILLS = {
		PRE_CLOSE = {
			label = "Sẵn E/R",
			speed = 430,
			windup = 0.25,
			barrageLead = 0.03,
			spawnOffset = 6,
			maxRange = 200,
			activeTime = 0,
			barrage = false,
		},
		E = {
			label = "E (RS1)",
			speed = 455,
			windup = 0.24,
			barrageLead = 0.03,
			spawnOffset = 6,
			maxRange = 303,
			activeTime = 0.52,
			barrage = false,
		},
		R = {
			label = "R (RS2)",
			speed = 400,
			windup = 0.27,
			barrageLead = 0.03,
			spawnOffset = 5,
			maxRange = 200,
			activeTime = 0.56,
			barrage = false,
		},
		F = {
			label = "F (RS3)",
			speed = 800,
			windup = 0.22,
			barrageLead = 0.03,
			spawnOffset = 25,
			maxRange = 340,
			activeTime = 2.05,
			barrage = true,
		},
	},
	OWL_ANIM_IDS = {
		["2173389019"] = "E", -- RS1
		["2173732887"] = "R", -- RS2
		["2174030443"] = "F", -- RS3
	},
	owlActiveSkill = "AUTO",
	owlSkillStart = 0,
	owlSkillUntil = 0,
	owlLastInputSkill = nil,
	owlLastInputAt = 0,
	owlLastComputedLead = 0,
	owlAnimConn = nil,
	lastOwlUiUpdate = 0,

	-- TAKI (Hãm nhẹ lực vứt chiêu E cho Mobile)
	takiEnabled = false,
	takiBrakePercent = 38,     -- % lực vứt bị hãm nhẹ (10 -> 80)
	takiBrakeDuration = 0.42,  -- Thời gian hãm mượt sau khi mục tiêu rời tay (s)
	takiArmWindow = 2.40,      -- Thời gian chờ từ lúc bấm E tới lúc vứt (s)
	takiReleaseOnR = true,     -- Tự nhả hãm ngay lập tức khi bấm R (khi đang BRAKING)
	takiPresetIndex = 2,
	TAKI_PRESETS = {
		{ label = "Nhẹ (25%)", pct = 25, dur = 0.35 },
		{ label = "Vừa (38%)", pct = 38, dur = 0.42 },
		{ label = "Gắt (55%)", pct = 55, dur = 0.52 },
	},

	takiState = "IDLE",        -- "IDLE" | "ARMED" | "BRAKING"
	takiArmStart = 0,
	takiArmUntil = 0,
	takiBrakeStart = 0,
	takiLastEAt = 0,
	takiLastRAt = 0,
	takiTarget = nil,
	takiPrevDist = nil,
	takiPrevOutSpeed = 0,
	takiInitialCutDone = false,
	takiDampenedMovers = newWeakKeyTable(),

	hookedButtons = newWeakKeyTable(),
	skillButtonKey = newWeakKeyTable(),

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

	isFixingTouch = false,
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

UI.espFolder = Instance.new("Folder")
UI.espFolder.Name = "ESPFolder"
UI.espFolder.Parent = UI.gui

-- =========================================================================
-- THANH ĐIỀU KHIỂN CHÍNH
-- =========================================================================
UI.container = Instance.new("Frame")
UI.container.Name = "LockContainer"
UI.container.Size = UDim2.new(0, 526, 0, 38)
UI.container.Position = UDim2.new(1, -536, 0.14, 0)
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

UI.lockBtn     = makeTopBtn(26,  74, "LOCK: TẮT",  Color3.fromRGB(230, 238, 252), Color3.fromRGB(25, 65, 150))
UI.autoLockBtn = makeTopBtn(103, 54, "Auto: OFF",  Color3.fromRGB(130, 145, 175))
UI.camBtn      = makeTopBtn(160, 50, "Cam: OFF",   Color3.fromRGB(130, 145, 175))
UI.dirBtn      = makeTopBtn(213, 62, "Hướng: OFF", Color3.fromRGB(130, 145, 175))
UI.owlTopBtn   = makeTopBtn(278, 66, "OWL: OFF",   Color3.fromRGB(130, 145, 175))
UI.takiTopBtn  = makeTopBtn(347, 68, "TAKI: OFF",  Color3.fromRGB(130, 145, 175))
UI.fixTouchBtn = makeTopBtn(418, 54, "Fix Cảm",    Color3.fromRGB(225, 235, 252), Color3.fromRGB(25, 65, 150))
UI.drawerBtn   = makeTopBtn(475, 47, "Menu ▼",     Color3.fromRGB(225, 235, 252), Color3.fromRGB(25, 65, 150))

-- =========================================================================
-- NGĂN MỞ RỘNG 3 TAB: [ OWL (Hướng) ] | [ TAKI (Hãm E) ] | [ CHUNG ]
-- =========================================================================
UI.drawer = Instance.new("Frame")
UI.drawer.Name = "BuffDrawer"
UI.drawer.Size = UDim2.new(0, 376, 0, 290)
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

local function makeTabBtn(xScale, widthScale, text)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(widthScale, -4, 1, -4)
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

UI.tabOwlBtn   = makeTabBtn(0,     1 / 3, "OWL (Hướng)")
UI.tabTakiBtn  = makeTabBtn(1 / 3, 1 / 3, "TAKI (Hãm E)")
UI.tabChungBtn = makeTabBtn(2 / 3, 1 / 3, "CHUNG")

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

UI.pageOwl   = makeTabPage("PageOwl",   286)
UI.pageTaki  = makeTabPage("PageTaki",  226)
UI.pageChung = makeTabPage("PageChung", 370)

local function switchTab(activeName)
	UI.pageOwl.Visible   = (activeName == "OWL")
	UI.pageTaki.Visible  = (activeName == "TAKI")
	UI.pageChung.Visible = (activeName == "CHUNG")

	local tabs = {
		{ btn = UI.tabOwlBtn,   isOn = activeName == "OWL",   color = Color3.fromRGB(0, 145, 195) },
		{ btn = UI.tabTakiBtn,  isOn = activeName == "TAKI",  color = Color3.fromRGB(210, 75, 55) },
		{ btn = UI.tabChungBtn, isOn = activeName == "CHUNG", color = Color3.fromRGB(30, 110, 230) },
	}
	for _, t in ipairs(tabs) do
		t.btn.BackgroundColor3 = t.isOn and t.color or Color3.fromRGB(228, 236, 252)
		t.btn.TextColor3 = t.isOn and Color3.new(1, 1, 1) or Color3.fromRGB(35, 65, 130)
	end
end

UI.tabOwlBtn.MouseButton1Click:Connect(function() switchTab("OWL") end)
UI.tabTakiBtn.MouseButton1Click:Connect(function() switchTab("TAKI") end)
UI.tabChungBtn.MouseButton1Click:Connect(function() switchTab("CHUNG") end)
switchTab("OWL")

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

-- =========================================================================
-- TAB 1: OWL (HƯỚNG ĐÓN ĐẦU CHUẨN HÓA 2D + PRE-AIM + VIỀN XANH LÁ)
-- =========================================================================
makeLabel(UI.pageOwl, 8, "Hướng riêng OWL:")
UI.owlPanelToggleBtn = makeSmallBtn(UI.pageOwl, 144, 8, 212, "TẮT", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageOwl, 40, "Độ đón đầu (%):")
UI.owlPresetBtn = makeSmallBtn(UI.pageOwl, 144, 40, 118, S.OWL_PRESETS[S.owlPresetIndex].label, Color3.fromRGB(0, 145, 195))
UI.owlLeadPctBox = makeInputBox(UI.pageOwl, 268, 40, 88, tostring(S.owlLeadPercent))

makeLabel(UI.pageOwl, 72, "Bù độ trễ / Ping:")
UI.owlWindupBtn = makeSmallBtn(UI.pageOwl, 144, 72, 102, "Delay: BẬT", Color3.fromRGB(20, 150, 110))
UI.owlPingBtn   = makeSmallBtn(UI.pageOwl, 254, 72, 102, "Ping: BẬT",  Color3.fromRGB(20, 150, 110))

makeLabel(UI.pageOwl, 104, "Đón cua & Dash:")
UI.owlArcBtn = makeSmallBtn(UI.pageOwl, 144, 104, 212, "BẬT (Đón cung + CFrame Dash)", Color3.fromRGB(20, 150, 110))

UI.owlStatusLabel = Instance.new("TextLabel")
UI.owlStatusLabel.Size = UDim2.new(1, -20, 0, 44)
UI.owlStatusLabel.Position = UDim2.new(0, 10, 0, 138)
UI.owlStatusLabel.BackgroundColor3 = Color3.fromRGB(224, 240, 252)
UI.owlStatusLabel.Text = "Chiêu: Sẵn E/R (430 st/s) | Đón: --s | Cự ly: --m\nTầm bắn: R(200) -- | E(303) -- | F(340) --"
UI.owlStatusLabel.TextColor3 = Color3.fromRGB(15, 70, 115)
UI.owlStatusLabel.Font = Enum.Font.GothamBold
UI.owlStatusLabel.TextSize = 11
UI.owlStatusLabel.TextWrapped = true
UI.owlStatusLabel.Parent = UI.pageOwl
Instance.new("UICorner", UI.owlStatusLabel).CornerRadius = UDim.new(0, 6)

do
	local note = Instance.new("TextLabel")
	note.Size = UDim2.new(1, -20, 0, 92)
	note.Position = UDim2.new(0, 10, 0, 188)
	note.BackgroundColor3 = Color3.fromRGB(235, 241, 252)
	note.Text = "• Viền XANH LÁ: Trong tầm ít nhất 1/3 chiêu (<=340m) | ĐỎ: Ngoài tầm.\n• Tự Pre-Aim sẵn theo cự ly & xoay Snap tức thì ngay lúc bấm E/R/F.\n• E: 455 st/s (tỏa ±1.5°/4.5°) | R: 400 st/s (200m) | F: 800 st/s (340m).\n• Cam giữ nguyên góc rộng êm như Lock thường (đạn bay phẳng 0°)."
	note.TextColor3 = Color3.fromRGB(45, 65, 110)
	note.Font = Enum.Font.Gotham
	note.TextSize = 11
	note.TextWrapped = true
	note.Parent = UI.pageOwl
	Instance.new("UICorner", note).CornerRadius = UDim.new(0, 6)
end

-- =========================================================================
-- TAB 2: TAKI (HÃM NHẸ LỰC VỨT E CHO MOBILE)
-- =========================================================================
makeLabel(UI.pageTaki, 8, "Hãm lực vứt E:")
UI.takiPanelToggleBtn = makeSmallBtn(UI.pageTaki, 144, 8, 212, "TẮT", Color3.fromRGB(130, 145, 175))

makeLabel(UI.pageTaki, 42, "Mức hãm nhanh:")
UI.takiPresetBtn = makeSmallBtn(UI.pageTaki, 144, 42, 102, S.TAKI_PRESETS[S.takiPresetIndex].label, Color3.fromRGB(30, 110, 230))
UI.testECatchBtn = makeSmallBtn(UI.pageTaki, 254, 42, 102, "Test Hãm E", Color3.fromRGB(210, 75, 55))

makeLabel(UI.pageTaki, 76, "Độ hãm (%) / Giây:")
UI.takiBrakePctBox = makeInputBox(UI.pageTaki, 144, 76, 102, tostring(S.takiBrakePercent))
UI.takiBrakeDurBox = makeInputBox(UI.pageTaki, 254, 76, 102, tostring(S.takiBrakeDuration))

makeLabel(UI.pageTaki, 110, "Nhả khi bấm R:")
UI.takiReleaseRBtn = makeSmallBtn(UI.pageTaki, 144, 110, 212, "BẬT (Không cản chiêu R)", Color3.fromRGB(20, 150, 110))

do
	local note = Instance.new("TextLabel")
	note.Size = UDim2.new(1, -20, 0, 68)
	note.Position = UDim2.new(0, 10, 0, 146)
	note.BackgroundColor3 = Color3.fromRGB(235, 241, 252)
	note.Text = "Chỉ giảm nhẹ lực văng khi chiêu E vứt địch để bấm R kịp tầm như PC FPS cao.\n• Độ hãm (%): 25-40 là hãm êm tự nhiên (không giật vị trí).\n• Nhả khi bấm R: Tự tắt hãm ngay khi tung R để combo mượt."
	note.TextColor3 = Color3.fromRGB(45, 65, 110)
	note.Font = Enum.Font.Gotham
	note.TextSize = 11
	note.TextWrapped = true
	note.Parent = UI.pageTaki
	Instance.new("UICorner", note).CornerRadius = UDim.new(0, 6)
end

-- =========================================================================
-- TAB 3: CHUNG
-- =========================================================================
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

function F.isStrictAimActive()
	return S.strictDirection or S.owlEnabled
end

function F.resetCameraSmoothing()
	S.camSmoothedFlatDir = nil
end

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

function F.findNearestAliveTarget(maxRange)
	local myChar, _, myRoot = F.getCharacterParts()
	if not myRoot then return nil end
	local best, bestDist = nil, maxRange or math.huge
	for obj in pairs(S.trackedHumanoids) do
		if F.isTargetAlive(obj, myChar) then
			local root = F.getModelRootPart(obj)
			if root then
				local d = (root.Position - myRoot.Position).Magnitude
				if d < bestDist then
					bestDist = d
					best = obj
				end
			end
		end
	end
	return best
end

function F.getLivePingMs()
	local ok, val = pcall(function()
		return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
	end)
	return (ok and type(val) == "number") and math.floor(val) or 0
end

-- =========================================================================
-- FIX LỖI CẢM ỨNG / KẸT PINCH ZOOM MOBILE
-- =========================================================================
function F.fixTouchAndCamera()
	if S.isFixingTouch then return end
	S.isFixingTouch = true

	UI.fixTouchBtn.Text = "Đang fix"
	UI.fixTouchBtn.BackgroundColor3 = Color3.fromRGB(235, 130, 20)
	UI.fixTouchBtn.TextColor3 = Color3.new(1, 1, 1)

	S.dragInput = nil
	S.dragStart = nil
	S.isDraggingEspSlider = false
	UI.pageOwl.ScrollingEnabled = true
	UI.pageChung.ScrollingEnabled = true
	UI.pageTaki.ScrollingEnabled = true

	local focused = UserInputService:GetFocusedTextBox()
	if focused then pcall(function() focused:ReleaseFocus() end) end

	pcall(function() UserInputService.ModalEnabled = false end)
	pcall(function() GuiService.TouchControlsEnabled = true end)

	pcall(function()
		local ps = player:FindFirstChild("PlayerScripts")
		local pmScript = ps and ps:FindFirstChild("PlayerModule")
		if pmScript then
			local pm = require(pmScript)
			local cams = pm and pm.GetCameras and pm:GetCameras()
			if cams and cams.activeCameraController then
				local ctrl = cams.activeCameraController
				if ctrl.Enable then
					ctrl:Enable(false)
					task.wait()
					ctrl:Enable(true)
				end
			end
			local camMod = pmScript:FindFirstChild("CameraModule")
			local camInputScript = camMod and camMod:FindFirstChild("CameraInput")
			if camInputScript then
				local camInput = require(camInputScript)
				if camInput then
					if camInput.setInputEnabled then
						camInput.setInputEnabled(false)
						task.wait()
						camInput.setInputEnabled(true)
					end
					if camInput.resetInputForFrameEnd then
						camInput.resetInputForFrameEnd()
					end
				end
			end
		end
	end)

	local _, hum = F.getCharacterParts()
	local savedCF = camera.CFrame
	camera.CameraType = Enum.CameraType.Scriptable
	task.wait()
	if hum then
		camera.CameraSubject = hum
	end
	camera.CameraType = Enum.CameraType.Custom
	camera.CFrame = savedCF
	task.wait()

	F.resetCameraSmoothing()
	F.syncCameraControl()
	F.applyZoomDistance(S.currentZoom)
	if S.fovEnabled then
		camera.FieldOfView = S.customFOV
	end

	UI.fixTouchBtn.Text = "Đã Fix!"
	UI.fixTouchBtn.BackgroundColor3 = Color3.fromRGB(20, 150, 110)
	UI.fixTouchBtn.TextColor3 = Color3.new(1, 1, 1)

	task.delay(0.8, function()
		UI.fixTouchBtn.Text = "Fix Cảm"
		UI.fixTouchBtn.BackgroundColor3 = Color3.fromRGB(225, 235, 252)
		UI.fixTouchBtn.TextColor3 = Color3.fromRGB(25, 65, 150)
		S.isFixingTouch = false
	end)
end

-- =========================================================================
-- HƯỚNG ĐÓN ĐẦU OWL CHUẨN HÓA (2D PHẲNG + PRE-AIM + SNAP + CUNG TRÒN)
-- =========================================================================
local function rotateFlatXZ(v, angle)
	local c = math.cos(angle)
	local s = math.sin(angle)
	return Vector3.new(v.X * c - v.Z * s, 0, v.X * s + v.Z * c)
end

function F.predictFlatDisplacement(v0, yawRate, t)
	if t <= 0 or v0.Magnitude < 0.05 then return Vector3.zero end
	if not S.owlArcPredict or math.abs(yawRate) < 0.14 then
		return v0 * t
	end
	local theta = math.clamp(yawRate * t * 0.62, -1.05, 1.05)
	if math.abs(theta) < 0.03 then
		return v0 * t
	end
	local half = theta * 0.5
	local chordScale = math.sin(half) / half
	return rotateFlatXZ(v0, half) * (t * chordScale)
end

function F.getOwlSkillProfile(dist)
	local now = os.clock()
	if S.owlActiveSkill ~= "AUTO" and now > S.owlSkillUntil then
		S.owlActiveSkill = "AUTO"
		F.updateOwlVisual()
	end

	if S.owlActiveSkill ~= "AUTO" and S.OWL_SKILLS[S.owlActiveSkill] then
		return S.OWL_SKILLS[S.owlActiveSkill], true
	end

	-- Tự chọn sẵn thông số Pre-Aim tối ưu theo cự ly ngay trước khi bấm chiêu
	if dist <= 200 then
		return S.OWL_SKILLS.PRE_CLOSE, false
	elseif dist <= 303 then
		return S.OWL_SKILLS.E, false
	else
		return S.OWL_SKILLS.F, false
	end
end

function F.updateOwlVisual()
	if not S.owlEnabled then
		UI.owlTopBtn.Text = "OWL: OFF"
		UI.owlTopBtn.BackgroundColor3 = Color3.fromRGB(130, 145, 175)
		UI.owlPanelToggleBtn.Text = "TẮT"
		UI.owlPanelToggleBtn.BackgroundColor3 = Color3.fromRGB(130, 145, 175)
		return
	end

	if S.owlActiveSkill == "E" then
		UI.owlTopBtn.Text = "OWL: E"
		UI.owlTopBtn.BackgroundColor3 = Color3.fromRGB(15, 165, 145)
	elseif S.owlActiveSkill == "R" then
		UI.owlTopBtn.Text = "OWL: R"
		UI.owlTopBtn.BackgroundColor3 = Color3.fromRGB(105, 85, 215)
	elseif S.owlActiveSkill == "F" then
		UI.owlTopBtn.Text = "OWL: F"
		UI.owlTopBtn.BackgroundColor3 = Color3.fromRGB(225, 130, 20)
	else
		UI.owlTopBtn.Text = "OWL: ON"
		UI.owlTopBtn.BackgroundColor3 = Color3.fromRGB(0, 145, 195)
	end

	UI.owlPanelToggleBtn.Text = string.format("ĐANG BẬT (%d%%)", S.owlLeadPercent)
	UI.owlPanelToggleBtn.BackgroundColor3 = Color3.fromRGB(0, 145, 195)
end

function F.resetOwlSkillState()
	S.owlActiveSkill = "AUTO"
	S.owlSkillStart = 0
	S.owlSkillUntil = 0
	S.owlLastComputedLead = 0
	F.updateOwlVisual()
end

function F.snapOwlAimNow()
	if not S.owlEnabled or not S.isLocked or not S.lockedTarget then return end
	local myChar, hum, myRoot = F.getCharacterParts()
	if not myRoot or not hum or hum.Health <= 0 then return end
	if not F.isTargetAlive(S.lockedTarget, myChar) then return end
	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then return end

	if hum.AutoRotate then hum.AutoRotate = false end
	local myPos = myRoot.Position
	local aimPos = F.getOwlPredictedAimPosition(myPos, targetRoot)
	local flatVec = Vector3.new(aimPos.X - myPos.X, 0, aimPos.Z - myPos.Z)
	if flatVec.Magnitude > 0.05 then
		myRoot.CFrame = CFrame.lookAt(myPos, myPos + flatVec.Unit)
	end
end

function F.onOwlSkillTriggered(skillKey, source)
	if not S.owlEnabled then return end
	local prof = S.OWL_SKILLS[skillKey]
	if not prof then return end

	local now = os.clock()
	if source == "ANIM" then
		if S.owlLastInputSkill == skillKey and (now - S.owlLastInputAt) < 0.28 then
			S.owlSkillStart = math.min(S.owlSkillStart, now - 0.08)
			S.owlSkillUntil = math.max(S.owlSkillUntil, S.owlSkillStart + prof.activeTime)
			return
		end
		S.owlSkillStart = now - 0.08
	else
		if S.owlLastInputSkill == skillKey and (now - S.owlLastInputAt) < 0.08 then return end
		S.owlLastInputSkill = skillKey
		S.owlLastInputAt = now
		S.owlSkillStart = now
	end

	S.owlActiveSkill = skillKey
	S.owlSkillUntil = S.owlSkillStart + prof.activeTime
	F.updateOwlVisual()

	-- Xoay tức thì nhân vật theo đúng thông số chiêu vừa bấm trước khi game chốt hướng
	if source == "INPUT" then
		F.snapOwlAimNow()
	end
end

function F.bindOwlAnimWatcher(char)
	if S.owlAnimConn then S.owlAnimConn:Disconnect() S.owlAnimConn = nil end
	local hum = char:WaitForChild("Humanoid", 5)
	if not hum then return end
	local animator = hum:FindFirstChildOfClass("Animator") or hum:WaitForChild("Animator", 5)
	if not animator then return end

	S.owlAnimConn = animator.AnimationPlayed:Connect(function(track)
		if not S.owlEnabled then return end
		local anim = track and track.Animation
		if not anim then return end
		local idNum = string.match(anim.AnimationId or "", "%d+")
		local skillKey = idNum and S.OWL_ANIM_IDS[idNum]
		if skillKey then
			F.onOwlSkillTriggered(skillKey, "ANIM")
		end
	end)
end

function F.solveBallisticInterceptTime(flatDelta, flatTargetVel, projSpeed)
	local dist = flatDelta.Magnitude
	if dist <= 0.1 or projSpeed <= 1 then return 0 end

	local a = flatTargetVel:Dot(flatTargetVel) - (projSpeed * projSpeed)
	local b = 2 * flatDelta:Dot(flatTargetVel)
	local c = flatDelta:Dot(flatDelta)

	if math.abs(a) < 1e-4 then
		return (math.abs(b) > 1e-4) and math.max(0, -c / b) or (dist / projSpeed)
	end

	local disc = (b * b) - (4 * a * c)
	if disc < 0 then
		return dist / projSpeed
	end

	local t = (-b - math.sqrt(disc)) / (2 * a)
	if t < 0 then
		t = (-b + math.sqrt(disc)) / (2 * a)
	end
	return math.max(0, t)
end

function F.getOwlPredictedAimPosition(myPos, targetRoot)
	local targetPos = targetRoot.Position
	local vTarget = S.smoothedTargetVel
	local speed = vTarget.Magnitude
	if speed < 1.5 then
		S.owlLastComputedLead = 0
		return targetPos
	end

	local flatDelta = Vector3.new(targetPos.X - myPos.X, 0, targetPos.Z - myPos.Z)
	local dist = flatDelta.Magnitude
	local prof, isCasting = F.getOwlSkillProfile(dist)
	local now = os.clock()

	-- Khi chưa bấm: Pre-Aim sẵn trọn windup để nếu game chốt hướng lúc t=0 vẫn trúng ngay
	-- Khi đang bấm: đếm ngược windup tới đúng lúc đạn spawn để nếu game chốt lúc spawn vẫn chuẩn
	local windupComp = 0
	if S.owlUseWindup then
		if not isCasting then
			windupComp = prof.windup
		else
			local elapsed = math.max(0, now - S.owlSkillStart)
			if prof.barrage then
				windupComp = (elapsed < prof.windup) and (prof.windup - elapsed) or prof.barrageLead
			else
				windupComp = math.max(0, prof.windup - elapsed)
			end
		end
	end

	-- Bù 80% RTT ping (vị trí hiển thị quá khứ + thời gian gói tin tới server)
	local pingComp = 0
	if S.owlUsePingComp then
		pingComp = math.clamp(F.getLivePingMs() / 1000, 0, 0.30) * 0.80
	end

	local pointBlankGuard = math.clamp((dist - 2.5) / 5.0, 0, 1)
	local leadScale = math.clamp(S.owlLeadPercent / 100, 0.5, 1.5)
	local baseDelay = (windupComp + pingComp) * pointBlankGuard

	-- Giải lặp 2 bước trên mặt phẳng 2D XZ (đạn OWL bay phẳng 0°)
	local effDist1 = math.max(0, dist - prof.spawnOffset)
	local effDelta1 = (dist > 0.05) and (flatDelta.Unit * effDist1) or Vector3.zero
	local flight1 = F.solveBallisticInterceptTime(effDelta1, vTarget, prof.speed)

	local estLead = math.clamp((baseDelay + flight1) * leadScale, 0.01, 0.92)
	local estDisp = F.predictFlatDisplacement(vTarget, S.targetYawRate, estLead)
	local predDist = (flatDelta + estDisp).Magnitude
	local flight2 = math.max(0, predDist - prof.spawnOffset) / prof.speed

	local totalLead = math.clamp((baseDelay + flight2) * leadScale, 0.01, 0.92)

	-- Nếu địch đang giảm tốc rõ rệt thì hạ mượt độ đón để tránh vọt quá đầu
	local rawSpd = S.rawTargetFlatVel.Magnitude
	local brakeFactor = (speed > 2.0) and math.clamp(rawSpd / speed, 0.48, 1.0) or 1.0
	totalLead *= brakeFactor

	S.owlLastComputedLead = totalLead
	local finalFlatDisp = F.predictFlatDisplacement(vTarget, S.targetYawRate, totalLead)

	return Vector3.new(targetPos.X + finalFlatDisp.X, targetPos.Y, targetPos.Z + finalFlatDisp.Z)
end

function F.updateOwlStatusReadout()
	if not UI.drawer.Visible or not UI.pageOwl.Visible then return end

	local dist = 0
	local distText = "--m"
	local rangeLine = "Tầm bắn: R(200) -- | E(303) -- | F(340) --"
	local _, _, myRoot = F.getCharacterParts()
	if myRoot and S.isLocked and S.lockedTarget then
		local tr = F.getModelRootPart(S.lockedTarget)
		if tr then
			dist = (Vector3.new(tr.Position.X - myRoot.Position.X, 0, tr.Position.Z - myRoot.Position.Z)).Magnitude
			distText = string.format("%dm", math.floor(dist + 0.5))
			rangeLine = string.format(
				"Tầm bắn: R(200) %s | E(303) %s | F(340) %s",
				dist <= 200 and "OK" or "XA",
				dist <= 303 and "OK" or "XA",
				dist <= 340 and "OK" or "XA"
			)
		end
	end

	local prof = F.getOwlSkillProfile(dist > 0 and dist or 120)
	UI.owlStatusLabel.Text = string.format(
		"Chiêu: %s (%d st/s) | Đón: %.2fs | Cự ly: %s\n%s",
		prof.label, prof.speed, S.owlLastComputedLead, distText, rangeLine
	)
end

function F.updateSmoothedTargetVelocity(dt)
	if not S.isLocked or not S.lockedTarget then
		S.smoothedTargetVel = Vector3.zero
		S.rawTargetFlatVel = Vector3.zero
		S.prevRawFlatVel = Vector3.zero
		S.lastTargetPos = nil
		S.targetYawRate = 0
		S.lastTrackedTarget = nil
		F.resetCameraSmoothing()
		return
	end
	if S.lockedTarget ~= S.lastTrackedTarget then
		S.lastTrackedTarget = S.lockedTarget
		S.smoothedTargetVel = Vector3.zero
		S.rawTargetFlatVel = Vector3.zero
		S.prevRawFlatVel = Vector3.zero
		S.lastTargetPos = nil
		S.targetYawRate = 0
		F.resetCameraSmoothing()
	end
	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not targetRoot then
		S.smoothedTargetVel = Vector3.zero
		S.rawTargetFlatVel = Vector3.zero
		S.lastTargetPos = nil
		S.targetYawRate = 0
		return
	end

	local pos = targetRoot.Position
	local rawVel = targetRoot.AssemblyLinearVelocity
	local physFlat = Vector3.new(rawVel.X, 0, rawVel.Z)

	-- Đo thêm vận tốc dịch chuyển vị trí thực tế (bắt được cả CFrame/Tween Dash)
	local flatRaw = physFlat
	if S.lastTargetPos and dt > 0.002 then
		local posDelta = Vector3.new(pos.X - S.lastTargetPos.X, 0, pos.Z - S.lastTargetPos.Z)
		local posVel = posDelta / dt
		local posSpd = posVel.Magnitude
		local physSpd = physFlat.Magnitude
		if posSpd < 150 then
			if S.owlEnabled and S.owlArcPredict and posSpd > physSpd + 10 then
				flatRaw = posVel
			elseif physSpd > 1 then
				flatRaw = physFlat * 0.65 + posVel * 0.35
			else
				flatRaw = posVel
			end
		end
	end
	S.lastTargetPos = pos

	if flatRaw.Magnitude > 135 then flatRaw = flatRaw.Unit * 135 end

	-- Lọc tốc độ bẻ cua (rad/s) êm để đón cung tròn không rung
	if S.prevRawFlatVel.Magnitude > 8 and flatRaw.Magnitude > 8 then
		local u1 = S.prevRawFlatVel.Unit
		local u2 = flatRaw.Unit
		local crossY = u1.X * u2.Z - u1.Z * u2.X
		local dot = math.clamp(u1:Dot(u2), -1, 1)
		local dAngle = math.atan2(crossY, dot)
		if math.abs(dAngle) < 0.015 then dAngle = 0 end
		local instYaw = math.clamp(dAngle / math.max(dt, 0.01), -3.8, 3.8)
		local yawAlpha = math.clamp(1 - math.exp(-dt * 6.5), 0.05, 0.25)
		S.targetYawRate = S.targetYawRate + (instYaw - S.targetYawRate) * yawAlpha
	else
		S.targetYawRate = S.targetYawRate * math.exp(-dt * 12)
	end

	S.prevRawFlatVel = flatRaw
	S.rawTargetFlatVel = flatRaw

	local prevSpd = S.smoothedTargetVel.Magnitude
	local rawSpd = flatRaw.Magnitude

	local respondRate = S.owlEnabled and 24 or 16
	if S.owlEnabled and S.owlArcPredict and rawSpd > 38 and rawSpd > prevSpd * 1.45 then
		respondRate = 55
	elseif prevSpd > 4 then
		if rawSpd < prevSpd * 0.5 then
			respondRate = 36
		elseif rawSpd > 4 and flatRaw.Unit:Dot(S.smoothedTargetVel.Unit) < 0.45 then
			respondRate = 40
		end
	end
	local alpha = math.clamp(1 - math.exp(-dt * respondRate), 0.14, 0.75)
	S.smoothedTargetVel = S.smoothedTargetVel:Lerp(flatRaw, alpha)
end

function F.getPredictedAimPosition(myPos, targetRoot)
	if S.owlEnabled then
		return F.getOwlPredictedAimPosition(myPos, targetRoot)
	end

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
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputState == Enum.UserInputState.Cancel then
		if S.isDraggingEspSlider then
			S.isDraggingEspSlider = false
			UI.pageChung.ScrollingEnabled = true
		end
		if input == S.dragInput or input.UserInputState == Enum.UserInputState.Cancel then
			S.dragInput = nil
			S.dragStart = nil
		end
	end
end)

UserInputService.TouchPinch:Connect(function(_, scale, _, state)
	if not S.isLocked or S.isFixingTouch then return end
	if state == Enum.UserInputState.Begin then
		S.pinchStartZoom = S.currentZoom
	elseif state == Enum.UserInputState.Change and scale > 0.05 then
		S.currentZoom = math.clamp(S.pinchStartZoom / scale, 6, S.maxZoomLimit)
		UI.zoomBox.Text = tostring(math.floor(S.currentZoom))
	end
end)

-- =========================================================================
-- TAKI: HÃM NHẸ LỰC VỨT CHIÊU E ỔN ĐỊNH LÂU DÀI
-- =========================================================================
function F.updateTakiVisual()
	if not S.takiEnabled then
		UI.takiTopBtn.Text = "TAKI: OFF"
		UI.takiTopBtn.BackgroundColor3 = Color3.fromRGB(130, 145, 175)
		UI.takiPanelToggleBtn.Text = "TẮT"
		UI.takiPanelToggleBtn.BackgroundColor3 = Color3.fromRGB(130, 145, 175)
		return
	end

	if S.takiState == "BRAKING" then
		UI.takiTopBtn.Text = "HÃM E!"
		UI.takiTopBtn.BackgroundColor3 = Color3.fromRGB(235, 130, 20)
	elseif S.takiState == "ARMED" then
		UI.takiTopBtn.Text = "CANH E..."
		UI.takiTopBtn.BackgroundColor3 = Color3.fromRGB(230, 155, 30)
	else
		UI.takiTopBtn.Text = "TAKI: ON"
		UI.takiTopBtn.BackgroundColor3 = Color3.fromRGB(210, 75, 55)
	end

	UI.takiPanelToggleBtn.Text = string.format("ĐANG BẬT (Hãm %d%%)", S.takiBrakePercent)
	UI.takiPanelToggleBtn.BackgroundColor3 = Color3.fromRGB(210, 75, 55)
end

function F.resetTakiState()
	S.takiState = "IDLE"
	S.takiArmStart = 0
	S.takiArmUntil = 0
	S.takiBrakeStart = 0
	S.takiTarget = nil
	S.takiPrevDist = nil
	S.takiPrevOutSpeed = 0
	S.takiInitialCutDone = false
	S.takiDampenedMovers = newWeakKeyTable()
	F.updateTakiVisual()
end

function F.beginTakiBrake(targetModel)
	if not S.takiEnabled or not targetModel then return end
	S.takiState = "BRAKING"
	S.takiBrakeStart = os.clock()
	S.takiTarget = targetModel
	S.takiInitialCutDone = false
	S.takiDampenedMovers = newWeakKeyTable()
	F.updateTakiVisual()
end

function F.pickTakiCandidate(myChar, myRoot)
	if S.lockedTarget and F.isTargetAlive(S.lockedTarget, myChar) then
		local lockedRoot = F.getModelRootPart(S.lockedTarget)
		if lockedRoot and myRoot and (lockedRoot.Position - myRoot.Position).Magnitude <= 32 then
			return S.lockedTarget
		end
	end
	return F.findNearestAliveTarget(28)
end

function F.onTakiETriggered()
	if not S.takiEnabled then return end
	local now = os.clock()
	if now - S.takiLastEAt < 0.08 then return end
	S.takiLastEAt = now

	local myChar, _, myRoot = F.getCharacterParts()
	local candidate = F.pickTakiCandidate(myChar, myRoot)

	S.takiState = "ARMED"
	S.takiArmStart = now
	S.takiArmUntil = now + S.takiArmWindow
	S.takiTarget = candidate
	S.takiPrevDist = nil
	S.takiPrevOutSpeed = 0
	S.takiInitialCutDone = false
	S.takiDampenedMovers = newWeakKeyTable()
	F.updateTakiVisual()
end

function F.onTakiRTriggered()
	if not S.takiEnabled then return end
	local now = os.clock()
	if now - S.takiLastRAt < 0.08 then return end
	S.takiLastRAt = now

	if S.takiReleaseOnR and S.takiState == "BRAKING" then
		F.resetTakiState()
	end
end

local function getTargetPhysicsParts(target, targetRoot)
	local parts = { targetRoot }
	local torso = target:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") and torso ~= targetRoot then
		table.insert(parts, torso)
	end
	local upperTorso = target:FindFirstChild("UpperTorso")
	if upperTorso and upperTorso:IsA("BasePart") and upperTorso ~= targetRoot then
		table.insert(parts, upperTorso)
	end
	return parts
end

local function hasOutwardMoverOnTarget(target, targetRoot, flatDir)
	for _, part in ipairs(getTargetPhysicsParts(target, targetRoot)) do
		for _, child in ipairs(part:GetChildren()) do
			if child:IsA("BodyVelocity") then
				local v = child.Velocity
				if Vector3.new(v.X, 0, v.Z):Dot(flatDir) > 12 then
					return true
				end
			elseif child:IsA("LinearVelocity") then
				local v = child.VectorVelocity
				if Vector3.new(v.X, 0, v.Z):Dot(flatDir) > 12 then
					return true
				end
			elseif child:IsA("BodyForce") or child:IsA("VectorForce") then
				local f = child.Force
				if Vector3.new(f.X, 0, f.Z):Dot(flatDir) > 80 then
					return true
				end
			end
		end
	end
	return false
end

local function dampenOutwardMovers(target, targetRoot, flatDir, keepRatio)
	local scaledAny = false
	for _, part in ipairs(getTargetPhysicsParts(target, targetRoot)) do
		for _, child in ipairs(part:GetChildren()) do
			if child:IsA("BodyVelocity") then
				local v = child.Velocity
				local bvFlat = Vector3.new(v.X, 0, v.Z)
				local outComp = bvFlat:Dot(flatDir)
				if outComp > 8 then
					local cap = S.takiDampenedMovers[child]
					if not cap then
						cap = outComp * keepRatio
						S.takiDampenedMovers[child] = cap
					end
					if outComp > cap + 0.5 then
						local side = bvFlat - (flatDir * outComp)
						local newFlat = side + (flatDir * cap)
						child.Velocity = Vector3.new(newFlat.X, v.Y, newFlat.Z)
					end
					scaledAny = true
				end
			elseif child:IsA("LinearVelocity") then
				local v = child.VectorVelocity
				local lvFlat = Vector3.new(v.X, 0, v.Z)
				local outComp = lvFlat:Dot(flatDir)
				if outComp > 8 then
					local cap = S.takiDampenedMovers[child]
					if not cap then
						cap = outComp * keepRatio
						S.takiDampenedMovers[child] = cap
					end
					if outComp > cap + 0.5 then
						local side = lvFlat - (flatDir * outComp)
						local newFlat = side + (flatDir * cap)
						child.VectorVelocity = Vector3.new(newFlat.X, v.Y, newFlat.Z)
					end
					scaledAny = true
				end
			elseif child:IsA("BodyForce") or child:IsA("VectorForce") then
				local f = child.Force
				local fFlat = Vector3.new(f.X, 0, f.Z)
				local outComp = fFlat:Dot(flatDir)
				if outComp > 50 then
					local cap = S.takiDampenedMovers[child]
					if not cap then
						cap = outComp * keepRatio
						S.takiDampenedMovers[child] = cap
					end
					if outComp > cap + 5 then
						local side = fFlat - (flatDir * outComp)
						local newFlat = side + (flatDir * cap)
						child.Force = Vector3.new(newFlat.X, f.Y, newFlat.Z)
					end
					scaledAny = true
				end
			end
		end
	end
	return scaledAny
end

function F.stepTakiThrowBrake(dt)
	if S.takiState == "IDLE" then return end
	if not S.takiEnabled then
		F.resetTakiState()
		return
	end

	local now = os.clock()
	local myChar, hum, myRoot = F.getCharacterParts()
	if not myChar or not hum or not myRoot or hum.Health <= 0 then
		F.resetTakiState()
		return
	end

	local target = nil
	if S.takiTarget and F.isTargetAlive(S.takiTarget, myChar) then
		local tr = F.getModelRootPart(S.takiTarget)
		if tr and (S.takiState == "BRAKING" or (tr.Position - myRoot.Position).Magnitude <= 35) then
			target = S.takiTarget
		end
	end
	if not target and S.takiState == "ARMED" then
		target = F.pickTakiCandidate(myChar, myRoot)
		if target ~= S.takiTarget then
			S.takiTarget = target
			S.takiPrevDist = nil
			S.takiPrevOutSpeed = 0
		end
	end

	if not target then
		if S.takiState == "BRAKING" or now > S.takiArmUntil then
			F.resetTakiState()
		end
		return
	end

	local targetRoot = F.getModelRootPart(target)
	if not targetRoot then return end

	local myPos = myRoot.Position
	local targetPos = targetRoot.Position
	local flatVec = Vector3.new(targetPos.X - myPos.X, 0, targetPos.Z - myPos.Z)
	local dist = flatVec.Magnitude
	local flatDir = (dist > 0.05) and flatVec.Unit
		or Vector3.new(myRoot.CFrame.LookVector.X, 0, myRoot.CFrame.LookVector.Z).Unit

	local tVel = targetRoot.AssemblyLinearVelocity
	local flatVel = Vector3.new(tVel.X, 0, tVel.Z)
	local outSpeed = flatVel:Dot(flatDir)

	if S.takiState == "ARMED" then
		if now > S.takiArmUntil then
			F.resetTakiState()
			return
		end

		local moverThrow = (dist <= 35) and hasOutwardMoverOnTarget(target, targetRoot, flatDir)

		if S.takiPrevDist == nil then
			S.takiPrevDist = dist
			S.takiPrevOutSpeed = outSpeed
			if moverThrow then
				F.beginTakiBrake(target)
			end
			return
		end

		local movingAway = dist > (S.takiPrevDist + 0.06)
		local suddenLaunch = (outSpeed - S.takiPrevOutSpeed) > 14 and outSpeed > 16
		local fastThrow = (outSpeed > 22) and movingAway and ((now - S.takiArmStart) >= 0.06)

		S.takiPrevDist = dist
		S.takiPrevOutSpeed = outSpeed

		if dist <= 35 and (moverThrow or suddenLaunch or fastThrow) then
			F.beginTakiBrake(target)
		else
			return
		end
	end

	local elapsed = now - S.takiBrakeStart
	if elapsed >= S.takiBrakeDuration then
		F.resetTakiState()
		return
	end

	local brakeRatio = math.clamp(S.takiBrakePercent / 100, 0.05, 0.85)
	local keepRatio = 1 - brakeRatio

	local hasScaledMover = dampenOutwardMovers(target, targetRoot, flatDir, keepRatio)

	if outSpeed > 5.0 then
		local sideVel = flatVel - (flatDir * outSpeed)
		local newOutSpeed = outSpeed

		if not S.takiInitialCutDone then
			local cutScale = hasScaledMover and (brakeRatio * 0.35) or (brakeRatio * 0.62)
			newOutSpeed = outSpeed * (1 - cutScale)
			S.takiInitialCutDone = true
		else
			local dragRate = hasScaledMover and (brakeRatio * 2.2) or (brakeRatio * 4.2)
			local decay = math.exp(-dragRate * dt)
			newOutSpeed = math.max(5.0, outSpeed * decay)
		end

		local newFlatVel = sideVel + (flatDir * newOutSpeed)
		targetRoot.AssemblyLinearVelocity = Vector3.new(newFlatVel.X, tVel.Y, newFlatVel.Z)
	end
end

-- =========================================================================
-- CAMERA (GÓC RỘNG ÊM) & GẮN NÚT CẢM ỨNG CHO OWL / TAKI (E / R / F)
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

function F.computeLockCameraCFrame(myChar, myRoot, targetRoot, dt)
	local myPos = myRoot.Position
	local aimPos = F.isStrictAimActive() and F.getPredictedAimPosition(myPos, targetRoot) or targetRoot.Position
	local flatVec = Vector3.new(aimPos.X - myPos.X, 0, aimPos.Z - myPos.Z)
	local rawFlatDir = (flatVec.Magnitude > 0.05) and flatVec.Unit
		or Vector3.new(myRoot.CFrame.LookVector.X, 0, myRoot.CFrame.LookVector.Z).Unit

	-- Làm mượt xoay ngang camera khi bật OWL để giữ góc rộng cao thoáng, không rung
	local flatDir = rawFlatDir
	if S.owlEnabled then
		local alpha = math.clamp(1 - math.exp(-(dt or 0.016) * 9), 0.06, 0.35)
		if S.camSmoothedFlatDir and S.camSmoothedFlatDir.Magnitude > 0.01 then
			local blended = S.camSmoothedFlatDir:Lerp(rawFlatDir, alpha)
			flatDir = (blended.Magnitude > 0.01) and blended.Unit or rawFlatDir
		end
		S.camSmoothedFlatDir = flatDir
	else
		S.camSmoothedFlatDir = rawFlatDir
	end

	local targetFlatDist = Vector3.new(targetRoot.Position.X - myPos.X, 0, targetRoot.Position.Z - myPos.Z).Magnitude
	local focusPoint = myPos + flatDir * math.min(targetFlatDist * 0.45, 25) + Vector3.new(0, 1.5, 0)
	local pitchRad = math.rad(S.lockPitchAngle)
	local desiredCamPos = focusPoint + Vector3.new(0, math.sin(pitchRad) * S.currentZoom, 0) - (flatDir * (math.cos(pitchRad) * S.currentZoom))

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = { myChar, S.lockedTarget }
	local wallHit = workspace:Raycast(focusPoint, desiredCamPos - focusPoint, rayParams)
	if wallHit then desiredCamPos = wallHit.Position - (desiredCamPos - focusPoint).Unit * 1.2 end
	return CFrame.lookAt(desiredCamPos, focusPoint)
end

local function nameMatchesSkillKey(nameLower, keyLower)
	return (nameLower == keyLower)
		or (string.find(nameLower, "skill" .. keyLower, 1, true) ~= nil)
		or (string.find(nameLower, "_" .. keyLower, 1, true) ~= nil)
		or (string.find(nameLower, "key" .. keyLower, 1, true) ~= nil)
		or (string.find(nameLower, "move" .. keyLower, 1, true) ~= nil)
end

local function textMatchesSkillKey(rawText, keyLower)
	local t = string.match(string.lower(rawText or ""), "^%s*(.-)%s*$") or ""
	return (t == keyLower) or (t == ("[" .. keyLower .. "]")) or (t == ("(" .. keyLower .. ")"))
end

function F.detectSkillButtonKey(btn)
	local cached = S.skillButtonKey[btn]
	if cached then return cached end

	local sz = btn.AbsoluteSize
	if sz.X >= 18 and sz.Y >= 18 and (sz.X > 220 or sz.Y > 220) then
		return nil
	end

	local nameLower = string.lower(btn.Name)
	local parentLower = btn.Parent and string.lower(btn.Parent.Name) or ""

	for _, keyLower in ipairs({ "e", "r", "f" }) do
		if nameMatchesSkillKey(nameLower, keyLower) or nameMatchesSkillKey(parentLower, keyLower) then
			S.skillButtonKey[btn] = keyLower
			return keyLower
		end
		if btn:IsA("TextButton") and textMatchesSkillKey(btn.Text, keyLower) then
			S.skillButtonKey[btn] = keyLower
			return keyLower
		end
	end

	for _, desc in ipairs(btn:GetDescendants()) do
		if desc:IsA("TextLabel") then
			for _, keyLower in ipairs({ "e", "r", "f" }) do
				if textMatchesSkillKey(desc.Text, keyLower) then
					S.skillButtonKey[btn] = keyLower
					return keyLower
				end
			end
		end
	end

	return nil
end

function F.dispatchSkillInput(keyLower)
	if keyLower == "e" then
		if S.takiEnabled then F.onTakiETriggered() end
		if S.owlEnabled then F.onOwlSkillTriggered("E", "INPUT") end
	elseif keyLower == "r" then
		if S.takiEnabled then F.onTakiRTriggered() end
		if S.owlEnabled then F.onOwlSkillTriggered("R", "INPUT") end
	elseif keyLower == "f" then
		if S.owlEnabled then F.onOwlSkillTriggered("F", "INPUT") end
	end
end

function F.fireSkillButtonKey(btn)
	if not S.takiEnabled and not S.owlEnabled then return end
	local key = F.detectSkillButtonKey(btn)
	if key then F.dispatchSkillInput(key) end
end

function F.attachTriggerToGuiButton(btn)
	if not btn:IsA("GuiButton") or btn:IsDescendantOf(UI.gui) or S.hookedButtons[btn] then return end
	S.hookedButtons[btn] = true

	F.detectSkillButtonKey(btn)

	btn.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			F.fireSkillButtonKey(btn)
		end
	end)

	btn.Activated:Connect(function()
		F.fireSkillButtonKey(btn)
	end)
end

for _, obj in ipairs(playerGui:GetDescendants()) do F.attachTriggerToGuiButton(obj) end
playerGui.DescendantAdded:Connect(function(obj)
	if obj:IsA("GuiButton") then
		F.attachTriggerToGuiButton(obj)
	elseif obj:IsA("TextLabel") then
		local parentBtn = obj:FindFirstAncestorWhichIsA("GuiButton")
		if parentBtn and not parentBtn:IsDescendantOf(UI.gui) then
			F.attachTriggerToGuiButton(parentBtn)
			F.detectSkillButtonKey(parentBtn)
		end
	end
end)

function F.bindSkillKeyInterceptor()
	ContextActionService:UnbindAction("PreSkillEWatcher")
	ContextActionService:UnbindAction("PreSkillRWatcher")
	ContextActionService:UnbindAction("PreSkillFWatcher")

	ContextActionService:BindActionAtPriority("PreSkillEWatcher", function(_, state)
		if state == Enum.UserInputState.Begin then F.dispatchSkillInput("e") end
		return Enum.ContextActionResult.Pass
	end, false, 3500, Enum.KeyCode.E)

	ContextActionService:BindActionAtPriority("PreSkillRWatcher", function(_, state)
		if state == Enum.UserInputState.Begin then F.dispatchSkillInput("r") end
		return Enum.ContextActionResult.Pass
	end, false, 3499, Enum.KeyCode.R)

	ContextActionService:BindActionAtPriority("PreSkillFWatcher", function(_, state)
		if state == Enum.UserInputState.Begin then F.dispatchSkillInput("f") end
		return Enum.ContextActionResult.Pass
	end, false, 3498, Enum.KeyCode.F)
end

-- =========================================================================
-- LOCK-ON, VIỀN ĐỔI MÀU THEO TẦM OWL & CAMERA
-- =========================================================================
function F.clearHighlight()
	if S.targetHighlight then S.targetHighlight:Destroy() S.targetHighlight = nil end
end

function F.updateTargetHighlightColor()
	local hl = S.targetHighlight
	if not hl or not hl.Parent then return end

	if not S.owlEnabled then
		hl.FillColor = Color3.fromRGB(30, 110, 230)
		hl.FillTransparency = 0.85
		hl.OutlineColor = Color3.fromRGB(0, 180, 255)
		hl.OutlineTransparency = 0.1
		return
	end

	local _, _, myRoot = F.getCharacterParts()
	local targetRoot = F.getModelRootPart(S.lockedTarget)
	if not myRoot or not targetRoot then return end

	local dist = (Vector3.new(targetRoot.Position.X - myRoot.Position.X, 0, targetRoot.Position.Z - myRoot.Position.Z)).Magnitude
	local inAnyOwlSkillRange = (dist <= S.OWL_SKILLS.R.maxRange)
		or (dist <= S.OWL_SKILLS.E.maxRange)
		or (dist <= S.OWL_SKILLS.F.maxRange)

	if inAnyOwlSkillRange then
		hl.FillColor = Color3.fromRGB(35, 220, 95)
		hl.FillTransparency = 0.84
		hl.OutlineColor = Color3.fromRGB(45, 255, 100)
		hl.OutlineTransparency = 0.02
	else
		hl.FillColor = Color3.fromRGB(220, 55, 55)
		hl.FillTransparency = 0.86
		hl.OutlineColor = Color3.fromRGB(255, 80, 75)
		hl.OutlineTransparency = 0.08
	end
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
	F.updateTargetHighlightColor()
end

function F.syncCameraControl()
	local _, hum = F.getCharacterParts()
	if S.isLocked and S.camAssist and F.isStrictAimActive() then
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
		if S.isLocked and F.isStrictAimActive() and hum.AutoRotate then hum.AutoRotate = false end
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
	F.resetCameraSmoothing()

	if S.isLocked then
		S.lockedTarget = F.findBestTarget(isFromAuto and S.autoLockRange or nil, isFromAuto)
		if not S.lockedTarget then S.isLocked = false end
	else
		S.lockedTarget = nil
		S.smoothedTargetVel = Vector3.zero
		S.rawTargetFlatVel = Vector3.zero
		S.prevRawFlatVel = Vector3.zero
		S.lastTargetPos = nil
		S.targetYawRate = 0
		S.lastTrackedTarget = nil
		if not isFromAuto and S.autoLockEnabled then
			S.autoLockEnabled = false
			F.updateAutoLockVisual()
		end
	end

	lockedTargetRef.Value = S.lockedTarget
	player:SetAttribute("IsTargetLocked", S.isLocked)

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
		if S.autoLockEnabled then
			S.lockedTarget = F.findBestTarget(S.autoLockRange, true)
			lockedTargetRef.Value = S.lockedTarget
			F.resetCameraSmoothing()
			if S.lockedTarget then
				F.applyHighlight(S.lockedTarget)
			else
				F.setLockState(false, true)
				return
			end
		else
			F.setLockState(false, false)
			return
		end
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

	if F.isStrictAimActive() then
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

	if S.owlEnabled and S.owlActiveSkill ~= "AUTO" and now > S.owlSkillUntil then
		F.resetOwlSkillState()
	end

	if S.isLocked and S.targetHighlight then
		F.updateTargetHighlightColor()
	end

	if now - S.lastOwlUiUpdate >= 0.12 then
		S.lastOwlUiUpdate = now
		F.updateOwlStatusReadout()
	end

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

	F.stepTakiThrowBrake(dt)
	F.enforceCharacterFacing()

	local myChar, hum, myRoot = F.getCharacterParts()
	if not myRoot or not hum or hum.Health <= 0 then return end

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

	if S.dashBuffEnabled and S.dashMultiplier > 1.01 then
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
	local now = os.clock()
	local renderDt = (S.lastRenderClock > 0) and math.clamp(now - S.lastRenderClock, 0.001, 0.1) or 0.016
	S.lastRenderClock = now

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
	if S.camAssist and not S.isFixingTouch and (F.isStrictAimActive() or not UserInputService:GetFocusedTextBox()) then
		camera.CFrame = F.computeLockCameraCFrame(myChar, myRoot, targetRoot, renderDt)
	end
end)

-- =========================================================================
-- SỰ KIỆN GIAO DIỆN
-- =========================================================================
function F.setStrictDirection(state)
	S.strictDirection = state
	if state and S.owlEnabled then
		S.owlEnabled = false
		F.resetOwlSkillState()
	end
	UI.dirBtn.Text = S.strictDirection and "Hướng: ON" or "Hướng: OFF"
	UI.dirBtn.BackgroundColor3 = S.strictDirection and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
	F.resetCameraSmoothing()
	F.updateTargetHighlightColor()
	F.syncCameraControl()
end

function F.setOwlState(state)
	S.owlEnabled = state
	if state and S.strictDirection then
		S.strictDirection = false
		UI.dirBtn.Text = "Hướng: OFF"
		UI.dirBtn.BackgroundColor3 = Color3.fromRGB(130, 145, 175)
	end
	if not state then
		F.resetOwlSkillState()
	else
		F.updateOwlVisual()
	end
	F.resetCameraSmoothing()
	F.updateTargetHighlightColor()
	F.syncCameraControl()
end

function F.setTakiState(state)
	S.takiEnabled = state
	if not S.takiEnabled then
		F.resetTakiState()
	else
		F.updateTakiVisual()
	end
end

UI.owlTopBtn.MouseButton1Click:Connect(function() F.setOwlState(not S.owlEnabled) end)
UI.owlPanelToggleBtn.MouseButton1Click:Connect(function() F.setOwlState(not S.owlEnabled) end)
UI.takiTopBtn.MouseButton1Click:Connect(function() F.setTakiState(not S.takiEnabled) end)
UI.takiPanelToggleBtn.MouseButton1Click:Connect(function() F.setTakiState(not S.takiEnabled) end)
UI.lockBtn.MouseButton1Click:Connect(function() F.setLockState(not S.isLocked, false) end)
UI.fixTouchBtn.MouseButton1Click:Connect(function() task.spawn(F.fixTouchAndCamera) end)

UI.autoLockBtn.MouseButton1Click:Connect(function()
	S.autoLockEnabled = not S.autoLockEnabled
	F.updateAutoLockVisual()
	if S.autoLockEnabled and not S.isLocked then F.setLockState(true, true) end
end)

UI.camBtn.MouseButton1Click:Connect(function()
	S.camAssist = not S.camAssist
	UI.camBtn.Text = S.camAssist and "Cam: ON" or "Cam: OFF"
	UI.camBtn.BackgroundColor3 = S.camAssist and Color3.fromRGB(30, 110, 230) or Color3.fromRGB(130, 145, 175)
	F.resetCameraSmoothing()
	F.syncCameraControl()
end)

UI.dirBtn.MouseButton1Click:Connect(function() F.setStrictDirection(not S.strictDirection) end)
UI.drawerBtn.MouseButton1Click:Connect(function()
	UI.drawer.Visible = not UI.drawer.Visible
	UI.drawerBtn.Text = UI.drawer.Visible and "Menu ▲" or "Menu ▼"
end)

-- Tab OWL
UI.owlPresetBtn.MouseButton1Click:Connect(function()
	S.owlPresetIndex = (S.owlPresetIndex % #S.OWL_PRESETS) + 1
	local p = S.OWL_PRESETS[S.owlPresetIndex]
	S.owlLeadPercent = p.pct
	UI.owlPresetBtn.Text = p.label
	UI.owlLeadPctBox.Text = tostring(S.owlLeadPercent)
	F.updateOwlVisual()
end)

UI.owlLeadPctBox.FocusLost:Connect(function()
	S.owlLeadPercent = math.clamp(math.floor((tonumber(UI.owlLeadPctBox.Text) or 100) + 0.5), 50, 150)
	UI.owlLeadPctBox.Text = tostring(S.owlLeadPercent)
	F.updateOwlVisual()
end)

UI.owlWindupBtn.MouseButton1Click:Connect(function()
	S.owlUseWindup = not S.owlUseWindup
	UI.owlWindupBtn.Text = S.owlUseWindup and "Delay: BẬT" or "Delay: TẮT"
	UI.owlWindupBtn.BackgroundColor3 = S.owlUseWindup and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
end)

UI.owlPingBtn.MouseButton1Click:Connect(function()
	S.owlUsePingComp = not S.owlUsePingComp
	UI.owlPingBtn.Text = S.owlUsePingComp and "Ping: BẬT" or "Ping: TẮT"
	UI.owlPingBtn.BackgroundColor3 = S.owlUsePingComp and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
end)

UI.owlArcBtn.MouseButton1Click:Connect(function()
	S.owlArcPredict = not S.owlArcPredict
	UI.owlArcBtn.Text = S.owlArcPredict and "BẬT (Đón cung + CFrame Dash)" or "TẮT (Đón thẳng cơ bản)"
	UI.owlArcBtn.BackgroundColor3 = S.owlArcPredict and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
end)

-- Tab TAKI
UI.takiPresetBtn.MouseButton1Click:Connect(function()
	S.takiPresetIndex = (S.takiPresetIndex % #S.TAKI_PRESETS) + 1
	local p = S.TAKI_PRESETS[S.takiPresetIndex]
	S.takiBrakePercent = p.pct
	S.takiBrakeDuration = p.dur
	UI.takiPresetBtn.Text = p.label
	UI.takiBrakePctBox.Text = tostring(S.takiBrakePercent)
	UI.takiBrakeDurBox.Text = tostring(S.takiBrakeDuration)
	F.updateTakiVisual()
end)

UI.takiBrakePctBox.FocusLost:Connect(function()
	S.takiBrakePercent = math.clamp(math.floor((tonumber(UI.takiBrakePctBox.Text) or 38) + 0.5), 10, 80)
	UI.takiBrakePctBox.Text = tostring(S.takiBrakePercent)
	F.updateTakiVisual()
end)

UI.takiBrakeDurBox.FocusLost:Connect(function()
	S.takiBrakeDuration = math.clamp(tonumber(UI.takiBrakeDurBox.Text) or 0.42, 0.15, 1.20)
	UI.takiBrakeDurBox.Text = tostring(S.takiBrakeDuration)
end)

UI.takiReleaseRBtn.MouseButton1Click:Connect(function()
	S.takiReleaseOnR = not S.takiReleaseOnR
	UI.takiReleaseRBtn.Text = S.takiReleaseOnR and "BẬT (Không cản chiêu R)" or "TẮT (Giữ hết giây hãm)"
	UI.takiReleaseRBtn.BackgroundColor3 = S.takiReleaseOnR and Color3.fromRGB(20, 150, 110) or Color3.fromRGB(130, 145, 175)
end)

UI.testECatchBtn.MouseButton1Click:Connect(function()
	if not S.takiEnabled then F.setTakiState(true) end
	local t = S.lockedTarget or F.findNearestAliveTarget(30)
	if t then F.beginTakiBrake(t) end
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
	if UserInputService:GetFocusedTextBox() then return end

	if input.KeyCode == Enum.KeyCode.E then
		F.dispatchSkillInput("e")
	elseif input.KeyCode == Enum.KeyCode.R then
		F.dispatchSkillInput("r")
	elseif input.KeyCode == Enum.KeyCode.F then
		F.dispatchSkillInput("f")
	end

	if gameProcessed then return end
	if input.KeyCode == S.LOCK_KEY then F.setLockState(not S.isLocked, false) end
end)

function F.onCharacterReady(char)
	S.smoothedTargetVel = Vector3.zero
	S.rawTargetFlatVel = Vector3.zero
	S.prevRawFlatVel = Vector3.zero
	S.lastTargetPos = nil
	S.targetYawRate = 0
	S.lastTrackedTarget = nil
	F.resetCameraSmoothing()
	F.resetOwlSkillState()
	F.resetTakiState()
	F.setLockState(false, true)
	local hum = char:WaitForChild("Humanoid", 5)
	if hum then
		S.defaultWalkSpeed = hum.WalkSpeed
		if S.speedEnabled then hum.WalkSpeed = S.customWalkSpeed end
	end
	player.CameraMaxZoomDistance = S.maxZoomLimit
	F.bindSkillKeyInterceptor()
	task.spawn(F.bindOwlAnimWatcher, char)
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

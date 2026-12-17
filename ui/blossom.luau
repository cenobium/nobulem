--!nocheck
--[[
	Blossom UI Library (single file) - hosted copy for the Nobulem repository.

	Raw: https://raw.githubusercontent.com/cenobium/nobulem/main/ui/blossom.luau
	Assets: assets/nobulem-christmas.png, assets/lucide.luau

	local Blossom = loadstring(game:HttpGet("https://raw.githubusercontent.com/cenobium/nobulem/main/ui/blossom.luau"))() -- executor
	local Blossom = require(path.to.Blossom)                    -- Studio

	local Window = Blossom.new({ Title = "Blossom", Script = "blossom.lua", Build = "operation one" })
	Window:Category("Combat")
	local Rage = Window:Tab({ Name = "Rage", Icon = "target" })
	local Main = Rage:Section({ Name = "Main", Icon = "robot", Side = 1 })
	Main:Toggle({ Name = "Enabled", Default = true, Keybind = Enum.KeyCode.C, Callback = print })

	Elements: Toggle, Slider, RangeSlider, Dropdown, Colorpicker, Keybind, Button,
	          Textbox, Label, Divider, Listbox, DependencyBox.
	Section:DependencyBox({ Depends = { { toggle, true }, { "Flag", "Value" } }, Mode = "All" | "Any", Line = true, Accent = false })
	returns a box with every Section element plus :DependencyBox (nested), :SetDepends(list), :IsActive().
	Toggle and Label also accept Keybind = and Color = for inline controls.
	Every element returns an object with .Value and :Set(value, silent).

	Options for Blossom.new: Title, Script, Build, Theme, MenuKey, Font (a font family string),
	Size and MinSize (Vector2), Resizable (default true). Window:SetSize(width, height) resizes from code.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local INTER = "rbxassetid://12187365364"
local Vec2, Dim2 = Vector2.new, UDim2.new
local Offset = UDim2.fromOffset
local RGB = Color3.fromRGB
local floor, round = math.floor, math.round
local FULL = 99

-- Spacing rule: Pad around every surface, Gap between stacked items. Sizes are even so centring stays on whole pixels.
local Metrics = {
	Pad = 10, Gap = 6, SectionGap = 10,
	Radius = 3, SmallRadius = 2, CardRadius = 4, PillRadius = 5, PopupRadius = 5, FloatRadius = 6, WindowRadius = 6,
	WindowW = 586, WindowH = 466, MinWindowW = 520, MinWindowH = 380, SidebarW = 141, ContentX = 142, ColumnW = 207,
	TabW = 121, TabH = 28, TabPitch = 32, CategoryToTab = 25, TabToCategory = 25, FirstCategory = 56, SearchH = 28,
	Row = 16, HeaderH = 24, HeaderDescH = 40,
	DividerH = 9, SliderH = 33, DropdownH = 47, InputH = 26, ButtonH = 28, ListRowH = 24,
	ToggleW = 28, ToggleH = 16, ToggleKnob = 10, Knob = 11, PickerKnob = 8, TrackH = 9, TrackY = 24, TrackInset = 5,
	ChipH = 16, ValueChipH = 17, Swatch = 14, ChipGap = 2,
}

local Themes = {
	Blossom = {
		Background = RGB(42, 44, 52), Tab = RGB(48, 50, 58), Outline = RGB(65, 68, 80), Inline = RGB(56, 58, 68),
		Text = RGB(232, 234, 245), InactiveText = RGB(126, 130, 148), Accent = RGB(113, 159, 226), Element = RGB(54, 57, 68),
		Gradient = RGB(172, 187, 209), Shadow = RGB(0, 0, 0), HoveredElement = RGB(72, 77, 90),
	},
	Afterglow = {
		Background = RGB(34, 28, 25), Tab = RGB(30, 23, 20), Outline = RGB(60, 46, 38), Inline = RGB(42, 33, 29),
		Text = RGB(240, 232, 226), InactiveText = RGB(140, 122, 110), Accent = RGB(255, 145, 60), Element = RGB(49, 34, 27),
		Gradient = RGB(172, 167, 163), Shadow = RGB(0, 0, 0), HoveredElement = RGB(70, 51, 42),
	},
	Frostbite = {
		Background = RGB(22, 30, 38), Tab = RGB(16, 25, 32), Outline = RGB(42, 58, 72), Inline = RGB(27, 38, 47),
		Text = RGB(228, 240, 248), InactiveText = RGB(114, 136, 152), Accent = RGB(86, 219, 255), Element = RGB(28, 39, 52),
		Gradient = RGB(164, 172, 178), Shadow = RGB(0, 0, 0), HoveredElement = RGB(44, 60, 74),
	},
	Volt = {
		Background = RGB(24, 24, 20), Tab = RGB(18, 18, 14), Outline = RGB(54, 54, 40), Inline = RGB(32, 32, 26),
		Text = RGB(242, 242, 226), InactiveText = RGB(134, 134, 112), Accent = RGB(255, 250, 76), Element = RGB(32, 32, 26),
		Gradient = RGB(170, 170, 158), Shadow = RGB(0, 0, 0), HoveredElement = RGB(58, 58, 44),
	},
	Obsidian = {
		Background = RGB(16, 16, 18), Tab = RGB(12, 11, 14), Outline = RGB(44, 42, 52), Inline = RGB(24, 24, 29),
		Text = RGB(234, 232, 244), InactiveText = RGB(118, 114, 134), Accent = RGB(159, 109, 255), Element = RGB(24, 23, 31),
		Gradient = RGB(166, 164, 175), Shadow = RGB(0, 0, 0), HoveredElement = RGB(38, 36, 48),
	},
	["Sakura Drift"] = {
		Background = RGB(38, 28, 34), Tab = RGB(32, 23, 29), Outline = RGB(70, 50, 62), Inline = RGB(48, 35, 43),
		Text = RGB(248, 234, 242), InactiveText = RGB(150, 122, 138), Accent = RGB(255, 155, 205), Element = RGB(44, 46, 48),
		Gradient = RGB(176, 166, 172), Shadow = RGB(0, 0, 0), HoveredElement = RGB(77, 53, 67),
	},
	["Neon Mirage"] = {
		Background = RGB(22, 16, 34), Tab = RGB(17, 12, 28), Outline = RGB(54, 40, 82), Inline = RGB(32, 23, 48),
		Text = RGB(238, 232, 252), InactiveText = RGB(128, 114, 160), Accent = RGB(255, 86, 255), Element = RGB(30, 21, 46),
		Gradient = RGB(144, 163, 182), Shadow = RGB(0, 0, 0), HoveredElement = RGB(56, 39, 84),
	},
	["Copper Dust"] = {
		Background = RGB(39, 30, 25), Tab = RGB(34, 25, 20), Outline = RGB(72, 54, 42), Inline = RGB(49, 36, 28),
		Text = RGB(244, 232, 220), InactiveText = RGB(148, 124, 104), Accent = RGB(243, 152, 86), Element = RGB(51, 34, 22),
		Gradient = RGB(173, 164, 155), Shadow = RGB(0, 0, 0), HoveredElement = RGB(77, 56, 42),
	},
	Abyss = {
		Background = RGB(12, 20, 28), Tab = RGB(8, 15, 22), Outline = RGB(30, 48, 62), Inline = RGB(18, 30, 40),
		Text = RGB(222, 236, 246), InactiveText = RGB(100, 128, 148), Accent = RGB(52, 176, 238), Element = RGB(16, 28, 38),
		Gradient = RGB(158, 169, 176), Shadow = RGB(0, 0, 0), HoveredElement = RGB(32, 51, 67),
	},
	Porcelain = {
		Background = RGB(250, 248, 244), Tab = RGB(236, 234, 230), Outline = RGB(214, 212, 208), Inline = RGB(255, 255, 255),
		Text = RGB(44, 46, 54), InactiveText = RGB(140, 142, 150), Accent = RGB(133, 176, 255), Element = RGB(255, 255, 255),
		Gradient = RGB(214, 218, 226), Shadow = RGB(120, 120, 120), HoveredElement = RGB(255, 255, 255),
	},
	Christmas = {
		Background = RGB(13, 13, 14), Tab = RGB(9, 9, 10), Outline = RGB(40, 40, 44), Inline = RGB(21, 21, 23),
		Text = RGB(238, 238, 242), InactiveText = RGB(122, 122, 130), Accent = RGB(255, 46, 151), Element = RGB(22, 22, 24),
		Gradient = RGB(170, 170, 176), Shadow = RGB(0, 0, 0), HoveredElement = RGB(40, 40, 44),
	},
	Graphite = {
		Background = RGB(32, 30, 30), Tab = RGB(40, 40, 40), Outline = RGB(58, 60, 62), Inline = RGB(42, 45, 46),
		Text = RGB(236, 236, 250), InactiveText = RGB(128, 128, 134), Accent = RGB(105, 159, 237), Element = RGB(44, 46, 46),
		Gradient = RGB(190, 190, 190), Shadow = RGB(0, 0, 0), HoveredElement = RGB(67, 70, 72),
	},
}
local ThemeOrder = { "Christmas", "Blossom", "Afterglow", "Frostbite", "Volt", "Obsidian", "Sakura Drift", "Neon Mirage", "Copper Dust", "Abyss", "Porcelain", "Graphite" }
local ThemeKeys = {
	{ "Background", "Background" }, { "Tab", "Tab" }, { "Outline", "Outline" }, { "Inline", "Inline" },
	{ "Text", "Text" }, { "Inactive Text", "InactiveText" }, { "Accent", "Accent" }, { "Element", "Element" },
	{ "Gradient", "Gradient" }, { "Shadow", "Shadow" }, { "Hovered Element", "HoveredElement" },
}
local Casings = { "Normal", "Lower Case", "Upper Case", "Bold Case" }
local Fonts = {
	Inter = INTER,
	["Builder Sans"] = "rbxasset://fonts/families/BuilderSans.json",
	Roboto = "rbxasset://fonts/families/Roboto.json",
	Montserrat = "rbxasset://fonts/families/Montserrat.json",
	["Source Sans Pro"] = "rbxasset://fonts/families/SourceSansPro.json",
	Ubuntu = "rbxasset://fonts/families/Ubuntu.json",
	Nunito = "rbxasset://fonts/families/Nunito.json",
	Arimo = "rbxasset://fonts/families/Arimo.json",
}
local FontOrder = { "Inter", "Builder Sans", "Roboto", "Montserrat", "Source Sans Pro", "Ubuntu", "Nunito", "Arimo" }
local WeightOrder = { "Regular", "Medium", "SemiBold", "Bold" }

local function seasonalTheme()
	local ok, now = pcall(os.date, "*t")
	if ok and type(now) == "table" and now.month == 12 then return "Christmas" end
	return nil
end
local SeasonalTheme = seasonalTheme()
local DefaultTheme = SeasonalTheme or "Obsidian"
local NOBULEM_LOGO_ID = "138831083704120"
local CHRISTMAS_LOGO_URL = "https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-christmas.png"

local Current = table.clone(Themes[DefaultTheme])
local Casing = "Lower Case"
local FontFamily = Fonts["Builder Sans"]
local FontBoost = { [Fonts["Builder Sans"]] = 1 }
local AppliedBoost = 0
local BodyWeight = Enum.FontWeight.SemiBold

-------------------------------------------------------------------------------
-- Animator: one render-step loop driving springs. Retargeting keeps velocity,
-- so interrupted motion stays continuous, and it costs far less than TweenService.
-------------------------------------------------------------------------------

local Presets = {
	Fast = { W = 42, Z = 1 },      -- hover and colour feedback
	Knob = { W = 44, Z = 0.86 },   -- toggles and slider knobs
	Follow = { W = 34, Z = 1 },    -- things attached to the pointer
	Smooth = { W = 26, Z = 1 },    -- layout and popups
	Soft = { W = 19, Z = 1 },      -- page transitions, theme morphs
	Settle = { W = 24, Z = 0.8 },  -- small overshoot for reflow
}

local Active, Tracks, Jobs = {}, {}, {}
local EPS = { number = 0.0015, Color3 = 0.003, UDim2 = 0.4, Vector2 = 0.4 }

local function encode(v)
	local kind = typeof(v)
	if kind == "number" then return { v } end
	if kind == "Color3" then return { v.R, v.G, v.B } end
	if kind == "UDim2" then return { v.X.Scale, v.X.Offset, v.Y.Scale, v.Y.Offset } end
	if kind == "Vector2" then return { v.X, v.Y } end
	error("cannot animate " .. kind)
end

local function decode(kind, x)
	if kind == "number" then return x[1] end
	if kind == "Color3" then return Color3.new(math.clamp(x[1], 0, 1), math.clamp(x[2], 0, 1), math.clamp(x[3], 0, 1)) end
	if kind == "UDim2" then return Dim2(x[1], round(x[2]), x[3], round(x[4])) end
	return Vec2(round(x[1]), round(x[2]))
end

local function untrack(entry)
	entry.Dead = true
	local map = Tracks[entry.Target]
	if map and map[entry.Prop] == entry then
		map[entry.Prop] = nil
		if next(map) == nil then Tracks[entry.Target] = nil end
	end
end

local function animate(target, prop, goal, preset, opts)
	local map = Tracks[target]
	if not map then map = {}; Tracks[target] = map end
	local entry = map[prop]
	if not entry then
		local from = encode(target[prop])
		local vel = {}
		for i = 1, #from do vel[i] = 0 end
		entry = { Target = target, Prop = prop, Kind = typeof(goal), X = from, V = vel }
		map[prop] = entry
		table.insert(Active, entry)
	end
	entry.G, entry.Goal = encode(goal), goal
	entry.P = Presets[preset or "Smooth"]
	entry.Done = opts and opts.Done or nil
	entry.Step = opts and opts.Step or nil
end

local function snap(target, prop, value)
	local map = Tracks[target]
	local entry = map and map[prop]
	if entry then untrack(entry) end
	target[prop] = value
end

local function place(target, prop, value, animated, preset)
	if animated then animate(target, prop, value, preset) else snap(target, prop, value) end
end

local function stepAnimator(dt)
	dt = math.min(dt, 1 / 20)
	local cache = {}
	local i = 1
	while i <= #Active do
		local e = Active[i]
		if e.Dead then
			Active[i] = Active[#Active]
			Active[#Active] = nil
		else
			local c = cache[e.P]
			if not c then
				local w, z = e.P.W, e.P.Z
				local t = dt
				if z >= 1 then
					local k = math.exp(-w * t)
					c = { k * (1 + w * t), k * t, -k * w * w * t, k * (1 - w * t) }
				else
					local wd = w * math.sqrt(1 - z * z)
					local k, co, si = math.exp(-z * w * t), math.cos(wd * t), math.sin(wd * t)
					c = { k * (co + z * w * si / wd), k * si / wd, -k * w * w * si / wd, k * (co - z * w * si / wd) }
				end
				cache[e.P] = c
			end
			local x, v, g = e.X, e.V, e.G
			local eps, settled = EPS[e.Kind], true
			local velEps = eps * e.P.W
			for n = 1, #x do
				local d = x[n] - g[n]
				local nv = c[3] * d + c[4] * v[n]
				local nd = c[1] * d + c[2] * v[n]
				x[n], v[n] = g[n] + nd, nv
				local channelEps = (e.Kind == "UDim2" and n % 2 == 1) and 0.0005 or eps
				if math.abs(nd) > channelEps or math.abs(nv) > velEps then settled = false end
			end
			if settled then
				e.Target[e.Prop] = e.Goal
				if e.Step then e.Step(e.Goal) end
				local done = e.Done
				untrack(e)
				Active[i] = Active[#Active]
				Active[#Active] = nil
				if done then task.spawn(done) end
			else
				local value = decode(e.Kind, x)
				if value ~= e.Last then
					e.Last = value
					e.Target[e.Prop] = value
					if e.Step then e.Step(value) end
				end
				i += 1
			end
		end
	end
end

local FrameConnection
local sweepHover
local function ensureLoop()
	if FrameConnection then return end
	FrameConnection = RunService.RenderStepped:Connect(function(dt)
		stepAnimator(dt)
		for job in Jobs do job(dt) end
		sweepHover()
	end)
end

-------------------------------------------------------------------------------
-- Theme, casing and font registries
-------------------------------------------------------------------------------

local Bound, ByKey, Dynamic, Cased, NoFade = {}, {}, {}, {}, {}

local function resolve(source)
	if type(source) == "function" then return source() end
	return Current[source]
end

local function forget(inst)
	local bindings = Bound[inst]
	if bindings then
		for prop, source in bindings do
			if type(source) == "string" then
				local set = ByKey[source]
				if set then set[inst] = nil end
			end
		end
	end
	Bound[inst], Dynamic[inst], Cased[inst], Tracks[inst], NoFade[inst] = nil, nil, nil, nil, nil
end

local function bind(inst, prop, source)
	local bindings = Bound[inst]
	if not bindings then
		bindings = {}
		Bound[inst] = bindings
		inst.Destroying:Once(function() forget(inst) end)
	end
	bindings[prop] = source
	if type(source) == "string" then
		local set = ByKey[source]
		if not set then set = {}; ByKey[source] = set end
		set[inst] = prop
	else
		Dynamic[inst] = true
	end
	inst[prop] = resolve(source)
end

local function unbind(inst, prop)
	local bindings = Bound[inst]
	if not bindings then return end
	local source = bindings[prop]
	if type(source) == "string" then
		local set = ByKey[source]
		if set and set[inst] == prop then set[inst] = nil end
	end
	bindings[prop] = nil
end

local function refresh(inst, preset)
	local bindings = Bound[inst]
	if not bindings then return end
	for prop, source in bindings do
		local value = resolve(source)
		if preset == false or typeof(value) == "ColorSequence" then
			snap(inst, prop, value)
		else
			animate(inst, prop, value, preset or "Fast")
		end
	end
end

local function applyCase(text)
	if Casing == "Lower Case" then return string.lower(text) end
	if Casing == "Upper Case" or Casing == "Bold Case" then return string.upper(text) end
	return text
end

local function fontOf(weight)
	if Casing == "Bold Case" then weight = Enum.FontWeight.Bold end
	return Font.new(FontFamily, weight or BodyWeight, Enum.FontStyle.Normal)
end

local function setText(inst, text, prop)
	prop = prop or "Text"
	local entry = Cased[inst]
	if not entry then entry = {}; Cased[inst] = entry end
	entry[prop] = text
	inst[prop] = applyCase(text)
end

local function applyTextSettings()
	local boost = FontBoost[FontFamily] or 0
	for inst, entry in Cased do
		for prop, raw in entry do
			if prop == "Text" or prop == "PlaceholderText" then inst[prop] = applyCase(raw) end
		end
		inst.FontFace = fontOf(entry.Weight)
		if not entry.FixedSize then
			entry.BaseSize = entry.BaseSize or inst.TextSize - AppliedBoost
			inst.TextSize = entry.BaseSize + boost
		end
	end
	AppliedBoost = boost
end

local TEXT_CLASSES = { TextLabel = true, TextButton = true, TextBox = true }

local function new(class, props, parent)
	local inst = Instance.new(class)
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
		inst.BackgroundTransparency = 1
	end
	if class == "TextButton" then
		inst.AutoButtonColor = false
		inst.Text = ""
	elseif class == "TextBox" then
		inst.Text = ""
	end
	if TEXT_CLASSES[class] then
		if class ~= "TextButton" then Cased[inst] = {} end
		inst.FontFace = fontOf(nil)
		inst.TextSize = 13
		inst.TextXAlignment = Enum.TextXAlignment.Left
		inst.TextYAlignment = Enum.TextYAlignment.Top
	end
	local bg, fg, radius, border
	if props then
		for key, value in props do
			if key == "Bg" then bg = value
			elseif key == "Fg" then fg = value
			elseif key == "Radius" then radius = value
			elseif key == "Border" then border = value
			elseif key == "Weight" then
				Cased[inst].Weight = value
				inst.FontFace = fontOf(value)
			elseif (key == "Text" and class ~= "TextBox" or key == "PlaceholderText") and TEXT_CLASSES[class] then
				setText(inst, value, key)
			else
				inst[key] = value
			end
		end
	end
	if bg then
		if not (props and props.BackgroundTransparency) then inst.BackgroundTransparency = 0 end
		bind(inst, "BackgroundColor3", bg)
	end
	if fg then bind(inst, "TextColor3", fg) end
	if radius then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = radius >= FULL and UDim.new(0.5, 0) or UDim.new(0, radius)
		corner.Parent = inst
	end
	if border then
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Thickness = 1
		bind(stroke, "Color", border)
		stroke.Parent = inst
	end
	if Cased[inst] then
		AppliedBoost = FontBoost[FontFamily] or 0
		Cased[inst].BaseSize = inst.TextSize
		inst.TextSize += AppliedBoost
	end
	if parent then inst.Parent = parent end
	return inst
end

-- Top-aligned text at a computed whole-pixel offset. Roblox blurs glyphs that land on half pixels,
-- which is what centred alignment produces when the free space is odd.
local function capOffset(rowH, size)
	local capHeight = round(size * 0.7)
	return math.ceil((rowH - capHeight) / 2 - round(size * 0.16))
end

local function label(parent, o)
	local size, rowH = o.TextSize or 12, o.RowH or Metrics.Row
	local x = o.X or 0
	return new("TextLabel", {
		Fg = o.Fg or "Text", Text = o.Text or "", TextSize = size, Weight = o.Weight, TextTruncate = o.Truncate,
		TextTransparency = o.TextTransparency, ZIndex = o.ZIndex,
		Position = Offset(x, (o.Y or 0) + capOffset(rowH, size)),
		Size = o.W and Offset(o.W, rowH) or Dim2(1, -x - (o.Right or 0), 0, rowH),
	}, parent)
end

-- Centres text inside a fixed width using its measured bounds, floored to a whole pixel.
local function centeredLabel(parent, width, o)
	o.Truncate = Enum.TextTruncate.AtEnd
	local text = label(parent, o)
	local y, rowH = text.Position.Y.Offset, o.RowH or Metrics.Row
	local function fit()
		-- The box keeps the full available width. Sizing a truncating label from its own
		-- bounds shrinks it further each time, because truncated text measures narrower.
		text.Size = Offset(width - 12, rowH)
		text.Position = Offset(floor((width - math.min(math.ceil(text.TextBounds.X), width - 12)) / 2), y)
	end
	text:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	fit()
	return text, function(newWidth)
		width = newWidth
		fit()
	end
end

local function addGradient(inst)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	bind(gradient, "Color", function() return ColorSequence.new(Color3.new(1, 1, 1), Current.Gradient) end)
	gradient.Parent = inst
	return gradient
end

-- Native UIShadow styles, fitted to the original: a CSS-like blur (2 sigma) with Spread split across both sides.
local Shadows = {
	Large = { Blur = 10, Spread = 0, Transparency = 0.3 },    -- window and popup windows
	PickerKnob = { Blur = 6, Spread = 6, Transparency = 0.5 }, -- colour picker knobs only
}

-- UIShadow is still rolling out, so clients without it simply draw no shadow.
local ShadowsAvailable = pcall(function() Instance.new("UIShadow"):Destroy() end)

local function addShadow(inst, style)
	if not ShadowsAvailable then return nil end
	local preset = Shadows[style]
	local shadow = Instance.new("UIShadow")
	shadow.BlurRadius = UDim.new(0, preset.Blur)
	shadow.Spread = Offset(preset.Spread, preset.Spread)
	shadow.Transparency = preset.Transparency
	bind(shadow, "Color", "Shadow")
	shadow.Parent = inst
	return shadow
end

local function fire(callback, ...)
	if callback then task.spawn(callback, ...) end
end

local function clamp01(n) return math.clamp(n, 0, 1) end

local function isClick(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

-- AbsolutePosition and GetMouseLocation use different origins whenever a top bar inset exists.
-- Offsetting by the ScreenGui's own AbsolutePosition puts the pointer in AbsolutePosition space.
local ScreenRef

local function mousePos()
	local location = UserInputService:GetMouseLocation()
	if ScreenRef then return location + ScreenRef.AbsolutePosition end
	return location
end

local function toLayer(point)
	return ScreenRef and point - ScreenRef.AbsolutePosition or point
end

local function inside(frame, point, margin)
	margin = margin or 0
	local p, s = frame.AbsolutePosition, frame.AbsoluteSize
	return point.X >= p.X - margin and point.X <= p.X + s.X + margin and point.Y >= p.Y - margin and point.Y <= p.Y + s.Y + margin
end

-- Polls once per rendered frame, so dragging costs one update per frame however fast the mouse reports.
local function beginDrag(onMove, onEnd, onFrame)
	local last
	local function job(dt)
		local point = mousePos()
		if not last or point ~= last then
			last = point
			if onMove then onMove(point) end
		end
		if onFrame then onFrame(point, dt) end
	end
	Jobs[job] = true
	local ended
	ended = UserInputService.InputEnded:Connect(function(input)
		if isClick(input) then
			ended:Disconnect()
			Jobs[job] = nil
			local point = mousePos()
			if onMove and point ~= last then onMove(point) end
			if onEnd then onEnd(point) end
		end
	end)
end

-- Roblox skips MouseLeave on fast movement and fires MouseEnter for covered objects, so hover
-- is confirmed against the pointer every frame instead of trusting those events alone.
local Focus
local HoverSet = {}

local function isShown(inst)
	local node = inst
	while node and node:IsA("GuiObject") do
		if not node.Visible then return false end
		node = node.Parent
	end
	return true
end

local function covered(inst, point)
	local win = Focus
	if not win then return false end
	local dropdown = win.OpenDropdown
	if dropdown then
		if inst:IsDescendantOf(dropdown.Panel) then return false end
		if inside(dropdown.Panel, point) then return true end
	end
	local popup = win.ActivePopup
	if popup and inside(popup.Frame, point) and not inst:IsDescendantOf(popup.Frame) then return true end
	if win.ActivePane and win.Pages and inst:IsDescendantOf(win.Pages) then return true end
	return false
end

local function hoverable(inst, onEnter, onLeave)
	local entered = false
	local function leave()
		if not entered then return end
		entered = false
		HoverSet[inst] = nil
		onLeave()
	end
	inst.MouseEnter:Connect(function()
		if entered or covered(inst, mousePos()) then return end
		entered = true
		HoverSet[inst] = leave
		onEnter()
	end)
	inst.MouseLeave:Connect(leave)
	inst.Destroying:Once(function() HoverSet[inst] = nil end)
end

function sweepHover()
	if next(HoverSet) == nil then return end
	local point = mousePos()
	for inst, leave in HoverSet do
		if not inside(inst, point) or not isShown(inst) or covered(inst, point) then leave() end
	end
end

-------------------------------------------------------------------------------
-- Fader: one animated alpha drives every transparency beneath a root
-------------------------------------------------------------------------------

local Fader = {}
Fader.__index = Fader

local function newFader(root)
	return setmetatable({ Root = root, Alpha = 1, Entries = nil }, Fader)
end

local function captureFade(root)
	local entries = {}
	local function add(inst, prop)
		-- A value that's still animating would be restored stale when the fade ends.
		if NoFade[inst] or (Tracks[inst] and Tracks[inst][prop]) then return end
		local base = inst[prop]
		if base < 1 then table.insert(entries, { inst, prop, base }) end
	end
	local function visit(inst)
		if inst:IsA("GuiObject") then
			if inst ~= root and not inst.Visible then return end
			add(inst, "BackgroundTransparency")
			if TEXT_CLASSES[inst.ClassName] then add(inst, "TextTransparency") end
			if inst:IsA("ImageLabel") then add(inst, "ImageTransparency") end
		elseif inst:IsA("UIStroke") or inst.ClassName == "UIShadow" then
			add(inst, "Transparency")
		end
		for _, child in inst:GetChildren() do visit(child) end
	end
	visit(root)
	return entries
end

function Fader:_apply(alpha)
	local entries = self.Entries
	if not entries then return end
	for _, e in entries do
		e[1][e[2]] = 1 - (1 - e[3]) * alpha
	end
end

function Fader:Show(onDone, preset)
	if not self.Entries then
		self.Entries = captureFade(self.Root)
		self.Alpha = 0
		self:_apply(0)
	end
	self.Root.Visible = true
	animate(self, "Alpha", 1, preset or "Smooth", {
		Step = function(value) self:_apply(value) end,
		Done = function()
			self.Entries = nil
			if onDone then onDone() end
		end,
	})
end

function Fader:Hide(onDone, preset)
	if not self.Entries then
		self.Entries = captureFade(self.Root)
		self.Alpha = 1
	end
	animate(self, "Alpha", 0, preset or "Fast", {
		Step = function(value) self:_apply(value) end,
		Done = function()
			self.Root.Visible = false
			self:_apply(1)
			self.Entries = nil
			if onDone then onDone() end
		end,
	})
end

-------------------------------------------------------------------------------
-- Icons: drawn from frames on a 16x16 grid, so no decals have to be uploaded
-- { kind, x, y, w, h, radius, rotation }   kind: f = fill, h = hole, r = ring
-------------------------------------------------------------------------------

local Icons = {
	target = { { "f", 0.5, 0.5, 15, 15, FULL }, { "h", 3, 3, 10, 10, FULL }, { "f", 4.8, 4.8, 6.4, 6.4, FULL } },
	bullet = { { "f", 1, 4, 3, 8, 1 }, { "f", 5, 4, 6, 8, 1 }, { "f", 8.2, 5.2, 5.6, 5.6, 1, 45 } },
	smile = {
		{ "f", 1, 1, 14, 14, FULL }, { "h", 4.4, 5, 2.6, 2.6, FULL }, { "h", 9, 5, 2.6, 2.6, FULL },
		{ "h", 4.6, 9.8, 6.8, 2, FULL },
	},
	globe = {
		{ "f", 1, 1, 14, 14, FULL }, { "h", 3, 3.2, 4.4, 3, FULL, -20 }, { "h", 8.2, 8, 4.6, 3.8, FULL, 20 },
		{ "h", 9.8, 2.8, 2.6, 2, FULL }, { "h", 3.4, 9.6, 2.6, 2.6, FULL },
	},
	bomb = { { "f", 1, 4, 11, 11, FULL }, { "f", 9.2, 2.8, 4, 3, 0.5, 45 }, { "f", 12.8, 0.8, 2.4, 2.4, FULL } },
	file = {
		{ "f", 3, 1, 10, 14, 1.5 }, { "h", 10.6, -0.8, 4.2, 4.2, 0, 45 }, { "h", 5.5, 7.5, 5, 1.1, 0 },
		{ "h", 5.5, 10.3, 5, 1.1, 0 },
	},
	gear = {
		{ "f", 6.5, 0.8, 3, 14.4, 0.6, 0 }, { "f", 6.5, 0.8, 3, 14.4, 0.6, 45 }, { "f", 6.5, 0.8, 3, 14.4, 0.6, 90 },
		{ "f", 6.5, 0.8, 3, 14.4, 0.6, 135 }, { "f", 2.6, 2.6, 10.8, 10.8, FULL }, { "h", 5.6, 5.6, 4.8, 4.8, FULL },
	},
	robot = {
		{ "f", 7.2, 2, 1.6, 3.5, 0 }, { "f", 6.4, 0.5, 3.2, 3.2, FULL }, { "f", 2.2, 5, 11.6, 9.4, 2 },
		{ "f", 0.2, 8, 1.4, 4, 0.5 }, { "f", 14.4, 8, 1.4, 4, 0.5 }, { "h", 4.6, 7.6, 2.5, 2.5, FULL },
		{ "h", 8.9, 7.6, 2.5, 2.5, FULL }, { "h", 5.4, 11.4, 5.2, 1.1, 0 },
	},
	wrench = {
		{ "f", 5.6, 4.2, 3.8, 12.6, 1.4, 45 }, { "f", 8.8, 0.8, 6.6, 6.6, FULL },
		{ "h", 11.4, -1.2, 3.2, 5.8, 0, 45 },
	},
	cube = {
		{ "f", 4, 1.1, 8, 13.8, 0, 0 }, { "f", 4, 1.1, 8, 13.8, 0, 60 }, { "f", 4, 1.1, 8, 13.8, 0, 120 },
		{ "h", 7.5, 8, 1, 6.6, 0, 0 }, { "h", 4.6, 2.6, 1, 6.8, 0, 120 }, { "h", 10.4, 2.6, 1, 6.8, 0, 60 },
	},
	search = { { "r", 2, 2, 9, 9, FULL, 0, 1.7 }, { "f", 9.6, 11.2, 5.6, 2, FULL, 45 } },
	user = { { "f", 5, 1, 6, 6, FULL }, { "f", 2.5, 8.5, 11, 6.5, 3 } },
	key = {
		{ "f", 1, 8.5, 7, 7, FULL }, { "f", 6.2, 5, 9, 2.2, 0.6, -45 }, { "f", 11.2, 4.6, 3.4, 2, 0.4, 45 },
		{ "h", 3.1, 10.6, 2.8, 2.8, FULL },
	},
	grip = { { "f", 5.5, 11.3, 11, 1.5, FULL, -45 }, { "f", 10.2, 12.7, 5.6, 1.5, FULL, -45 } },
	check = { { "f", 2, 8.4, 6.2, 2, FULL, 45 }, { "f", 5.2, 6.8, 10, 2, FULL, -45 } },
	cross = { { "f", 1.6, 7, 12.8, 2, FULL, 45 }, { "f", 1.6, 7, 12.8, 2, FULL, -45 } },
	alert = { { "f", 1, 1, 14, 14, FULL }, { "h", 7.1, 3.4, 1.8, 6, FULL }, { "h", 7.1, 10.8, 1.8, 1.8, FULL } },
	info = { { "f", 1, 1, 14, 14, FULL }, { "h", 7.1, 3.4, 1.8, 1.8, FULL }, { "h", 7.1, 6.6, 1.8, 6, FULL } },
	layout = { { "f", 0.5, 1, 15, 4.5, 1 }, { "f", 0.5, 6.5, 7, 8.5, 1 }, { "f", 8.5, 6.5, 7, 8.5, 1 } },
	reset = { { "r", 2.6, 2.6, 10.8, 10.8, FULL, 0, 1.8 }, { "h", 9.5, 0.5, 6, 5.5, 0 }, { "f", 9.2, 1.2, 4.6, 4.6, 0.5, 45 } },
	eye = { { "r", 0.8, 3.6, 14.4, 8.8, FULL, 0, 1.6 }, { "f", 5.6, 5.6, 4.8, 4.8, FULL } },
	home = { { "f", 3.8, 1.8, 8.4, 8.4, 1, 45 }, { "f", 2.6, 7, 10.8, 8, 1 }, { "h", 6.6, 10, 2.8, 5, 0.6 } },
	users = {
		{ "f", 1.6, 2, 5.2, 5.2, FULL }, { "f", 0.2, 8.4, 8, 6.2, 2.6 }, { "f", 9.2, 3, 4.6, 4.6, FULL },
		{ "f", 8.8, 9, 7, 5.6, 2.4 },
	},
	shield = { { "f", 2.4, 1, 11.2, 8.6, 2 }, { "f", 4, 4.6, 8, 8, 1.2, 45 } },
	bolt = { { "f", 6.6, 0.4, 3.4, 8.4, 0.6, 24 }, { "f", 6, 7.2, 3.4, 8.4, 0.6, 24 }, { "f", 3.4, 6.4, 9.2, 2.6, 0.6 } },
	list = {
		{ "f", 0.8, 2.4, 2.6, 2.6, FULL }, { "f", 5, 2.7, 10.2, 2, FULL }, { "f", 0.8, 6.7, 2.6, 2.6, FULL },
		{ "f", 5, 7, 10.2, 2, FULL }, { "f", 0.8, 11, 2.6, 2.6, FULL }, { "f", 5, 11.3, 10.2, 2, FULL },
	},
	heart = { { "f", 0.8, 1.8, 7.6, 7.6, FULL }, { "f", 7.6, 1.8, 7.6, 7.6, FULL }, { "f", 3.4, 4.4, 9.2, 9.2, 1, 45 } },
	coin = { { "r", 1, 1, 14, 14, FULL, 0, 1.6 }, { "f", 6.8, 4, 2.4, 8, FULL } },
	car = {
		{ "f", 3.4, 2.6, 9.2, 5, 2 }, { "f", 0.6, 6, 14.8, 5.6, 2 }, { "f", 2, 10, 4.4, 4.4, FULL },
		{ "f", 9.6, 10, 4.4, 4.4, FULL }, { "h", 3.35, 11.35, 1.7, 1.7, FULL }, { "h", 10.95, 11.35, 1.7, 1.7, FULL },
	},
	sword = { { "f", 7, 0.2, 2.6, 11.6, 0.6, 45 }, { "f", 1.4, 10, 7.2, 2.2, 0.6, 45 }, { "f", 0.6, 12.4, 2.6, 3.2, 0.6, 45 } },
	fish = {
		{ "f", 0.8, 4.2, 10.8, 7.6, FULL }, { "f", 9.9, 4.9, 6.2, 6.2, 0.8, 45 }, { "h", 13.4, 5.1, 5.8, 5.8, 0, 45 },
		{ "h", 3, 6.4, 1.9, 1.9, FULL },
	},
	skull = {
		{ "f", 1.8, 0.8, 12.4, 11, FULL }, { "f", 4.4, 8.6, 7.2, 6.6, 1.6 }, { "h", 4, 4.8, 3.2, 3.4, FULL },
		{ "h", 8.8, 4.8, 3.2, 3.4, FULL }, { "h", 7.2, 8.8, 1.6, 2, FULL }, { "h", 6.6, 12.6, 0.9, 2.6, 0 },
		{ "h", 8.5, 12.6, 0.9, 2.6, 0 },
	},
	snowflake = {
		{ "f", 7.1, 0.4, 1.8, 15.2, FULL, 0 }, { "f", 7.1, 0.4, 1.8, 15.2, FULL, 60 }, { "f", 7.1, 0.4, 1.8, 15.2, FULL, 120 },
		{ "f", 5.6, 5.6, 4.8, 4.8, FULL }, { "h", 6.9, 6.9, 2.2, 2.2, FULL },
	},
	wind = { { "f", 0.8, 2.6, 10.4, 2.1, FULL }, { "f", 0.8, 7, 14.4, 2.1, FULL }, { "f", 3.4, 11.4, 8.6, 2.1, FULL } },
	flag = { { "f", 2, 1, 2, 14.5, FULL }, { "f", 3.4, 1.6, 10, 7.4, 1 }, { "h", 11.6, 3.5, 3.6, 3.6, 0, 45 } },
	pin = { { "f", 3, 0.8, 10, 10, FULL }, { "f", 5.2, 7.8, 5.6, 5.6, 0.6, 45 }, { "h", 5.9, 3.7, 4.2, 4.2, FULL } },
	bird = { { "f", 0.4, 5.6, 8.6, 2.2, FULL, 28 }, { "f", 7, 5.6, 8.6, 2.2, FULL, -28 }, { "f", 6.6, 7.2, 2.8, 4.6, FULL } },
	dumbbell = {
		{ "f", 3, 7, 10, 2, 0.5 }, { "f", 0.6, 4, 3.4, 8, 1 }, { "f", 12, 4, 3.4, 8, 1 },
		{ "f", 3.4, 5.2, 1.8, 5.6, 0.6 }, { "f", 10.8, 5.2, 1.8, 5.6, 0.6 },
	},
	flame = { { "f", 2.8, 5.2, 10.4, 10.4, FULL }, { "f", 4.33, 1.93, 7.35, 7.35, 1, 45 }, { "h", 6.3, 10.4, 3.4, 3.4, FULL } },
	moon = { { "f", 1, 1, 14, 14, FULL }, { "h", 5, 0, 11, 11, FULL } },
	swords = {
		{ "f", 7, 0.5, 2, 14, 0.6, 45 }, { "f", 7, 0.5, 2, 14, 0.6, -45 },
		{ "f", 2.1, 10, 5, 1.8, 0.6, 45 }, { "f", 8.9, 10, 5, 1.8, 0.6, -45 },
	},
	compass = { { "r", 1, 1, 14, 14, FULL, 0, 1.6 }, { "f", 5, 5, 6, 6, 0.5, 45 }, { "h", 7.1, 7.1, 1.8, 1.8, FULL } },
	trophy = {
		{ "r", 0.8, 2, 4, 4.6, FULL, 0, 1.3 }, { "r", 11.2, 2, 4, 4.6, FULL, 0, 1.3 }, { "f", 3.6, 1, 8.8, 8, 3 },
		{ "f", 7, 8.4, 2, 3.4, 0 }, { "f", 4.4, 11.6, 7.2, 2.6, 0.8 },
	},
	pulse = {
		{ "f", 0.05, 7.1, 4.4, 1.8, FULL }, { "f", 1.86, 4.6, 6.29, 1.8, FULL, -68.2 }, { "f", 1.83, 7.1, 11.34, 1.8, FULL, 73.3 },
		{ "f", 6.86, 9.6, 6.29, 1.8, FULL, -68.2 }, { "f", 10.55, 7.1, 5.4, 1.8, FULL },
	},
	navigate = { { "f", 3.5, 3.5, 9, 9, 0.8, 45 }, { "h", 5.75, 8.5, 4.5, 4.5, 0, 45 } },
	logo = (function()
		local parts = { { "f", 0.6, 0.6, 14.8, 14.8, FULL } }
		for arm = 0, 2 do
			for step = 0, 3 do
				local degrees = arm * 120 + step * 42
				local angle, radius = math.rad(degrees), 6.3 - step * 1.45
				local cx, cy = 8 + math.cos(angle) * radius, 8 + math.sin(angle) * radius
				table.insert(parts, { "h", cx - 2, cy - 0.6, 4, 1.2, FULL, degrees + 118 })
			end
		end
		table.insert(parts, { "h", 7, 7, 2, 2, FULL })
		return parts
	end)(),
}

local LucideLib
do
	local env = getgenv and getgenv() or _G
	if type(env.NobulemLucide) == "table" then
		LucideLib = env.NobulemLucide
	else
		local ok, lib = pcall(function()
			return loadstring(game:HttpGet("https://raw.githubusercontent.com/cenobium/nobulem/main/assets/lucide.luau"))()
		end)
		if ok and type(lib) == "table" and type(lib.GetAsset) == "function" then
			LucideLib = lib
			env.NobulemLucide = lib
		end
	end
end

local function lucideData(name)
	if not LucideLib or type(name) ~= "string" then return nil end
	local ok, data = pcall(LucideLib.GetAsset, name)
	if ok and type(data) == "table" and data.Url then return data end
	return nil
end

-- Built-in names that map to a matching Lucide icon. Used when Lucide is loaded so every icon has the same look.
local IconAliases = {
	home = "house", layout = "panels-top-left", gear = "settings", reset = "rotate-ccw", cube = "box",
	alert = "triangle-alert", coin = "coins", robot = "bot", pulse = "activity", navigate = "navigation",
}

local function pickIcon(name)
	if type(name) ~= "string" then return name end
	if string.find(name, "rbxasset", 1, true) or string.sub(name, 1, 7) == "lucide:" or string.sub(name, 1, 7) == "vector:" then return name end
	if lucideData(name) then return "lucide:" .. name end
	local alias = IconAliases[name]
	if alias and lucideData(alias) then return "lucide:" .. alias end
	return name
end

local function makeIcon(parent, name, size, color, hole, props)
	props = props or {}
	name = pickIcon(name)
	if type(name) == "string" and string.sub(name, 1, 7) == "vector:" then name = string.sub(name, 8) end
	local root = new("Frame", { Name = "Icon", Size = Offset(size, size), Position = props.Position, AnchorPoint = props.AnchorPoint, ZIndex = props.ZIndex }, parent)
	local icon = { Root = root, Parts = {} }
	local sprite = type(name) == "string" and string.sub(name, 1, 7) == "lucide:" and lucideData(string.sub(name, 8))
	if sprite then
		local image = new("ImageLabel", { Size = Dim2(1, 0, 1, 0), Image = sprite.Url, ImageRectOffset = sprite.ImageRectOffset, ImageRectSize = sprite.ImageRectSize }, root)
		bind(image, "ImageColor3", color)
		table.insert(icon.Parts, image)
	elseif type(name) == "string" and string.find(name, "rbxasset", 1, true) then
		local image = new("ImageLabel", { Size = Dim2(1, 0, 1, 0), Image = name }, root)
		bind(image, "ImageColor3", color)
		table.insert(icon.Parts, image)
	else
		local scale = size / 16
		for _, part in Icons[name] or Icons.cube do
			local kind, x, y, w, h, radius, rotation, thickness = table.unpack(part, 1, 8)
			local frame = new("Frame", {
				Position = UDim2.fromScale(x / 16, y / 16), Size = UDim2.fromScale(w / 16, h / 16),
				Rotation = rotation or 0, Radius = radius and radius > 0 and (radius >= FULL and FULL or math.max(1, round(radius * scale))) or nil,
			}, root)
			if kind == "r" then
				local stroke = new("UIStroke", { Thickness = (thickness or 1.5) * scale }, frame)
				bind(stroke, "Color", color)
				table.insert(icon.Parts, stroke)
			else
				frame.BackgroundTransparency = 0
				bind(frame, "BackgroundColor3", kind == "h" and hole or color)
				table.insert(icon.Parts, frame)
			end
		end
	end
	function icon.Update(preset)
		for _, part in icon.Parts do refresh(part, preset) end
	end
	return icon
end

-- Hover and press colours resolved through the theme, so a theme change can't strand a stale colour.
local function interactive(target, base, hover, press, handle)
	local state = { Hover = false, Press = false }
	local source = handle or target
	bind(target, "BackgroundColor3", function()
		if state.Press and press then return Current[press] end
		if state.Hover then return Current[hover or "HoveredElement"] end
		return Current[base]
	end)
	hoverable(source, function() state.Hover = true; refresh(target) end, function() state.Hover, state.Press = false, false; refresh(target) end)
	if source:IsA("GuiButton") then
		source.MouseButton1Down:Connect(function() state.Press = true; refresh(target) end)
		source.MouseButton1Up:Connect(function() state.Press = false; refresh(target) end)
	end
	return state
end

-------------------------------------------------------------------------------
-- Classes
-------------------------------------------------------------------------------

local Window, Tab, Section, Column = {}, {}, {}, {}
Window.__index, Tab.__index, Section.__index, Column.__index = Window, Tab, Section, Column

local function formatNumber(value, decimals)
	if decimals and decimals > 0 then return string.format("%." .. decimals .. "f", value) end
	return tostring(floor(value + 0.5))
end

local function keyName(key)
	if typeof(key) ~= "EnumItem" then return "-" end
	local short = {
		LeftShift = "LS", RightShift = "RS", LeftControl = "LC", RightControl = "RC", LeftAlt = "LA", RightAlt = "RA",
		MouseButton1 = "M1", MouseButton2 = "M2", MouseButton3 = "M3", Return = "Ent", Backspace = "Bk",
		One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Zero = "0",
	}
	return short[key.Name] or key.Name
end

local function makeChip(parent, text, anchorRight, outerHeight)
	local height = (outerHeight or Metrics.ChipH) - 2
	local chip = new("Frame", {
		Bg = "Element", Radius = Metrics.Radius, Border = "Outline", Size = Offset(16, height),
		AnchorPoint = anchorRight and Vec2(1, 0) or nil,
	}, parent)
	addGradient(chip)
	local caption = label(chip, { Fg = "InactiveText", Text = text, TextSize = 11, X = 4, RowH = height })
	return chip, caption
end

-- Sizes a chip around its text. Widths given to onFit are outer widths, borders included.
local function fitChip(chip, text, minimum, onFit)
	local height = chip.Size.Y.Offset
	local function apply(bounds)
		local width = math.max((minimum or 2) - 2, bounds + 8)
		chip.Size = Offset(width, height)
		text.Position = Offset(floor((width - bounds) / 2), text.Position.Y.Offset)
		if onFit then onFit(width + 2) end
		return width
	end
	local function fit() apply(math.ceil(text.TextBounds.X)) end
	text:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	fit()
	return apply, fit
end

-- Click a slider amount to type a value; Enter or clicking away commits, anything non-numeric reverts.
local function makeEditable(chip, text, read, write, apply, fit)
	local height = chip.Size.Y.Offset
	local hit = new("TextButton", { Size = Dim2(1, 0, 1, 0), ZIndex = 2 }, chip)
	interactive(chip, "Element", nil, nil, hit)
	local editing = false
	local stroke = chip:FindFirstChildOfClass("UIStroke")
	bind(stroke, "Color", function() return editing and Current.Accent or Current.Outline end)
	local box = new("TextBox", {
		Fg = "Text", TextSize = 11, Visible = false, ZIndex = 3, ClearTextOnFocus = false,
		Position = Offset(4, capOffset(height, 11)), Size = Dim2(1, -8, 0, height),
	}, chip)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if editing then apply(math.ceil(box.TextBounds.X)) end
	end)
	hit.MouseButton1Click:Connect(function()
		editing = true
		refresh(stroke)
		box.Text = read()
		text.Visible, box.Visible = false, true
		box:CaptureFocus()
		box.CursorPosition = #box.Text + 1
		box.SelectionStart = 1
	end)
	box.FocusLost:Connect(function()
		if not editing then return end
		editing = false
		refresh(stroke)
		local number = tonumber(string.match(box.Text, "%-?%d*%.?%d+") or "")
		box.Visible, text.Visible = false, true
		if number then write(number) end
		fit()
	end)
end

-------------------------------------------------------------------------------
-- Column
-------------------------------------------------------------------------------

function Column:Layout(animated)
	local y = 0
	for _, section in self.Sections do
		section.Y = y
		if not section.Dragging and not section.Dropping then
			place(section.Root, "Position", Offset(0, y), animated, "Settle")
		end
		y += section.TotalH + Metrics.SectionGap
	end
	self.ContentH = math.max(0, y - Metrics.SectionGap)
	self.Scroll.CanvasSize = Offset(0, self.ContentH)
	self:ClampScroll()
end

function Column:ClampScroll()
	-- Uses the window's own height so it's right on the same frame as a resize.
	self.Target = math.clamp(self.Target, 0, math.max(0, self.ContentH - (self.Tab.Window.Height - Metrics.Pad * 2)))
end

function Column:ScrollTo(y)
	self.Target = y
	self:ClampScroll()
	animate(self.Scroll, "CanvasPosition", Vec2(0, self.Target), "Soft")
end

-------------------------------------------------------------------------------
-- Section
-------------------------------------------------------------------------------

function Section:Layout(animated)
	local y, any = Metrics.Pad, false
	for _, item in self.Items do
		if item.Visible then
			item.Y, any = y, true
			place(item.Frame, "Position", Offset(0, y), animated)
			y += item.Height + Metrics.Gap
		end
	end
	if any then y -= Metrics.Gap end
	self.CardH = y + Metrics.Pad
	self.TotalH = self.HeaderH + self.CardH
	place(self.Card, "Size", Dim2(1, -2, 0, self.CardH - 2), animated)
	if not self.Dragging then place(self.Root, "Size", Dim2(1, 0, 0, self.TotalH), animated) end
	if self.Column then self.Column:Layout(animated) end
end

function Section:_item(height, kind, name, indexed)
	local frame = new("Frame", { Size = Dim2(1, 0, 0, height) }, self.Body)
	local item = { Frame = frame, Height = height, Kind = kind, Name = name, Section = self, Slots = {}, Visible = true, Y = 0 }
	table.insert(self.Items, item)
	if name and indexed ~= false then table.insert(self.Window.Index, item) end
	self:Layout(false)
	return item
end

local function layoutSlots(item)
	local x = 0
	for _, slot in item.Slots do
		x += slot.Gap
		slot.Frame.Position = Dim2(1, -x - 1, 0, floor((Metrics.Row - slot.Height) / 2) + 1)
		x += slot.Width
	end
	if item.Label then item.Label.Size = Dim2(1, -(x + Metrics.Gap + (item.Indent or 0)), 0, Metrics.Row) end
end

local function addSlot(item, frame, width, height, gap)
	local slot = { Frame = frame, Width = width, Height = height, Gap = #item.Slots == 0 and 0 or gap }
	frame.AnchorPoint = Vec2(1, 0)
	table.insert(item.Slots, slot)
	layoutSlots(item)
	return slot
end

local function attachKeybind(section, item, options)
	local win = section.Window
	local object = {
		Key = typeof(options.Key) == "EnumItem" and options.Key or nil, Mode = options.Mode or "Toggle", Listening = false,
		OnPress = options.OnPress, OnRelease = options.OnRelease, Name = options.Name,
	}
	local chip, text = makeChip(item.Frame, keyName(object.Key))
	local button = new("TextButton", { Size = Dim2(1, 0, 1, 0), ZIndex = 2 }, chip)
	local slot = addSlot(item, chip, 18, Metrics.ChipH, Metrics.Gap + 2)
	fitChip(chip, text, 18, function(width)
		slot.Width = width
		layoutSlots(item)
	end)
	interactive(chip, "Element", nil, nil, button)
	bind(text, "TextColor3", function()
		if object.Listening then return Current.Accent end
		return Current.InactiveText
	end)
	function object.Refresh()
		setText(text, object.Listening and "..." or keyName(object.Key))
		refresh(text)
		if object.OnKeyChanged then object.OnKeyChanged() end
	end
	function object:Set(key)
		object.Key = typeof(key) == "EnumItem" and key or nil
		object.Refresh()
	end
	button.MouseButton1Click:Connect(function()
		object.Listening = true
		win.Listening = object
		object.Refresh()
	end)
	button.MouseButton2Click:Connect(function() win:OpenKeybindMenu(chip, object) end)
	object.Chip, object.Label = chip, text
	table.insert(win.Binds, object)
	return object
end

local function attachColor(section, item, options)
	local win = section.Window
	local color = {
		Value = options.Default or Color3.new(1, 1, 1), Alpha = options.Alpha or 0, Animation = "None",
		Callback = options.Callback, Flag = options.Flag,
	}
	local swatch = new("TextButton", {
		Size = Offset(Metrics.Swatch - 2, Metrics.Swatch - 2), Radius = Metrics.Radius, BackgroundTransparency = 0,
		BackgroundColor3 = color.Value, Border = "Outline",
	}, item.Frame)
	addSlot(item, swatch, Metrics.Swatch, Metrics.Swatch, Metrics.Gap + 2)
	color.Swatch = swatch
	function color:Set(value, alpha, silent)
		color.Value = value
		if alpha ~= nil then color.Alpha = alpha end
		swatch.BackgroundColor3 = value
		if win.Picker.Target == color and not win.Picker.Dragging then win.Picker.Sync() end
		if not silent then fire(color.Callback, value, color.Alpha) end
	end
	swatch.MouseButton1Click:Connect(function() win:OpenPicker(swatch, color) end)
	table.insert(win.Colors, color)
	return color
end

local function addInlineControls(section, item, options, name)
	local keybind, color
	if options.Color then
		color = attachColor(section, item, { Default = options.Color, Alpha = options.ColorAlpha, Callback = options.ColorCallback })
	end
	if options.Keybind ~= nil then
		keybind = attachKeybind(section, item, { Key = options.Keybind, Mode = options.KeybindMode, Name = options.KeybindName or name })
	end
	return keybind, color
end

-- Every element joins configs automatically under Tab/Section/Name unless NoSave is set.
local function watchValue(win, object)
	local raw = rawget(object, "Set")
	if type(raw) ~= "function" or rawget(object, "DependencyWatched") then return end
	object.DependencyWatched = true
	object.Set = function(...)
		local results = table.pack(raw(...))
		if win.DependencyBoxes and #win.DependencyBoxes > 0 then win:RefreshDependencies() end
		return table.unpack(results, 1, results.n)
	end
end

local function register(section, object, options, item)
	local win = section.Window
	win.FlagOwners[item] = object
	watchValue(win, object)
	if options.NoSave then return nil end
	local base = options.Flag or (section.Tab.Name .. "/" .. section.Name .. "/" .. tostring(options.Name or item.Kind))
	local flag, count = base, 1
	while win.Flags[flag] do
		count += 1
		flag = base .. "#" .. count
	end
	win.Flags[flag] = object
	object.Flag = flag
	return flag
end

function Section:Toggle(options)
	local win, name = self.Window, options.Name
	local item = self:_item(Metrics.Row, "Toggle", name)
	local toggle = { Value = options.Default == true, Item = item, Callback = options.Callback }
	local hit = new("TextButton", { Position = Offset(0, -3), Size = Dim2(1, 0, 1, 6) }, item.Frame)
	local hovering = false
	local text = label(item.Frame, {
		Text = name, Truncate = Enum.TextTruncate.AtEnd,
		Fg = function()
			if toggle.Value then return Current.Text end
			return hovering and Current.InactiveText:Lerp(Current.Text, 0.45) or Current.InactiveText
		end,
	})
	item.Label = text
	local track = new("Frame", {
		Bg = function() return toggle.Value and Current.Accent or Current.Element end,
		Size = Offset(Metrics.ToggleW - 2, Metrics.ToggleH - 2), Radius = FULL, Border = "Outline",
	}, item.Frame)
	addGradient(track)
	local knob = new("Frame", {
		Bg = function() return toggle.Value and Current.Text or Current.InactiveText end,
		Size = Offset(Metrics.ToggleKnob, Metrics.ToggleKnob), Radius = FULL,
	}, track)
	addSlot(item, track, Metrics.ToggleW, Metrics.ToggleH, 0)

	local function render(animated)
		local x = toggle.Value and Metrics.ToggleW - 2 - Metrics.ToggleKnob - 2 or 2
		place(knob, "Position", Offset(x, 2), animated, "Knob")
		local preset = animated and "Fast" or false
		refresh(track, preset); refresh(knob, preset); refresh(text, preset)
	end
	local function syncHotkey()
		if toggle.Keybind then win:SetHotkeyActive(toggle.Keybind, toggle.Value) end
	end

	function toggle:Set(value, silent)
		value = value == true
		if value == toggle.Value then return end
		toggle.Value = value
		render(true)
		syncHotkey()
		if not silent then fire(toggle.Callback, value) end
	end

	hoverable(hit, function()
		hovering = true
		refresh(text)
	end, function()
		hovering = false
		refresh(text)
	end)
	hit.MouseButton1Click:Connect(function() toggle:Set(not toggle.Value) end)

	local hotkeyName = options.KeybindName or (name == "Enabled" and self.Name) or name
	options.KeybindName = hotkeyName
	toggle.Keybind, toggle.Color = addInlineControls(self, item, options, hotkeyName)
	if toggle.Keybind then
		toggle.Keybind.OnPress = function()
			if toggle.Keybind.Mode == "Hold" then toggle:Set(true) else toggle:Set(not toggle.Value) end
		end
		toggle.Keybind.OnRelease = function()
			if toggle.Keybind.Mode == "Hold" then toggle:Set(false) end
		end
		toggle.Keybind.OnKeyChanged = syncHotkey
	end
	render(false)
	syncHotkey()
	local flag = register(self, toggle, options, item)
	if flag and toggle.Keybind then
		win.Flags[flag .. "/Key"] = toggle.Keybind
		toggle.Keybind.Owner, toggle.Keybind.Suffix = item, "Key"
	end
	if flag and toggle.Color then
		win.Flags[flag .. "/Color"] = toggle.Color
		toggle.Color.Owner, toggle.Color.Suffix = item, "Color"
	end
	return toggle
end

function Section:Label(options)
	local name = options.Name or options.Text
	local item = self:_item(Metrics.Row, "Label", name, false)
	local text = label(item.Frame, { Text = name, Truncate = Enum.TextTruncate.AtEnd })
	item.Label = text
	local object = { Item = item, Instance = text }
	function object:Set(value) setText(text, value) end
	object.Keybind, object.Color = addInlineControls(self, item, options, name)
	return object
end

function Section:Divider()
	local item = self:_item(Metrics.DividerH, "Divider", nil, false)
	new("Frame", { Bg = "Element", Position = Offset(1, 1), Size = Dim2(1, -2, 1, -2), Radius = FULL, Border = "Outline" }, item.Frame)
	return item
end

local DependencyBox = {}

local function dependencyMet(win, condition)
	local element, expected = condition[1], condition[2]
	if type(element) == "string" then element = win.Flags[element] end
	if type(element) ~= "table" then return false end
	if expected == nil then expected = true end
	local current = element.Value
	if type(expected) == "function" then return expected(current) == true end
	if type(current) == "table" and type(expected) ~= "table" then
		return current[expected] == true or table.find(current, expected) ~= nil
	end
	return current == expected
end

local function dependencyChainActive(box)
	while box do
		if not box.Active then return false end
		box = box.Parent
	end
	return true
end

DependencyBox.__index = function(self, key)
	local own = rawget(DependencyBox, key)
	if own ~= nil then return own end
	local method = Section[key]
	if type(method) ~= "function" then return nil end
	return function(box, ...)
		local section = rawget(box, "Section")
		local first = #section.Items + 1
		local results = table.pack(method(section, ...))
		for index = first, #section.Items do box:_adopt(section.Items[index]) end
		section.Window:RefreshDependencies()
		return table.unpack(results, 1, results.n)
	end
end

function DependencyBox:_adopt(item)
	if item.Box then return end
	item.Box = self
	table.insert(self.Items, item)
	if self.Line then
		local depth, box = 0, self
		while box do depth += 1 box = box.Parent end
		new("Frame", {
			Name = "DependencyLine", Bg = function() return self.Accent and Current.Accent or Current.Outline end,
			BackgroundTransparency = self.Accent and 0.5 or 0,
			Position = Offset(-floor(Metrics.Pad / 2) - 1, -floor(Metrics.Gap / 2)), Size = Dim2(0, 1, 1, Metrics.Gap),
		}, item.Frame)
		if depth > 1 and item.Label then
			item.Indent = (depth - 1) * Metrics.Gap
			item.Label.Position = Offset(item.Indent, item.Label.Position.Y.Offset)
			if #item.Slots > 0 then layoutSlots(item) else item.Label.Size -= Offset(item.Indent, 0) end
		end
	end
end

function DependencyBox:DependencyBox(options)
	local child = Section.DependencyBox(self.Section, options)
	child.Parent = self
	if options == nil or options.Line == nil then child.Line = self.Line end
	self.Section.Window:RefreshDependencies()
	return child
end

function DependencyBox:SetDepends(depends)
	self.Depends = depends or {}
	self.Section.Window:RefreshDependencies()
	return self
end
DependencyBox.SetupDependencies = DependencyBox.SetDepends

function DependencyBox:IsActive()
	return dependencyChainActive(self)
end

function Section:DependencyBox(options)
	options = options or {}
	local win = self.Window
	local box = setmetatable({
		Section = self, Window = win, Items = {}, Depends = options.Depends or {}, Active = true,
		Line = options.Line ~= false, Accent = options.Accent == true, Mode = options.Mode or "All",
	}, DependencyBox)
	win.DependencyBoxes = win.DependencyBoxes or {}
	table.insert(win.DependencyBoxes, box)
	if options.Build then
		options.Build(box)
		win:RefreshDependencies()
	end
	return box
end

function Section:Keybind(options)
	local item = self:_item(Metrics.Row, "Keybind", options.Name)
	item.Label = label(item.Frame, { Text = options.Name, Truncate = Enum.TextTruncate.AtEnd })
	local object = attachKeybind(self, item, { Key = options.Default, Mode = options.Mode, Name = options.Name, OnPress = options.Callback })
	object.Item = item
	register(self, object, options, item)
	return object
end

function Section:Colorpicker(options)
	local item = self:_item(Metrics.Row, "Colorpicker", options.Name, options.Indexed)
	item.Label = label(item.Frame, { Text = options.Name, Truncate = Enum.TextTruncate.AtEnd })
	local object = attachColor(self, item, options)
	object.Item = item
	register(self, object, options, item)
	return object
end

local function trackWidth(win)
	return win.ColumnW - Metrics.Pad * 2 - 2
end

local function makeTrack(parent)
	local track = new("Frame", {
		Bg = "Element", Position = Offset(1, Metrics.TrackY + 1), Size = Dim2(1, -2, 0, Metrics.TrackH - 2),
		Radius = FULL, Border = "Outline",
	}, parent)
	addGradient(track)
	local fill = new("Frame", { Name = "Fill", Bg = "Accent", Radius = FULL, Size = Dim2(0, 0, 1, 0) }, track)
	addGradient(fill)
	local hit = new("TextButton", { Position = Offset(-4, Metrics.Row), Size = Dim2(1, 8, 0, Metrics.Row + 1), ZIndex = 4 }, parent)
	return track, fill, hit
end

local function makeKnob(track)
	return new("Frame", { Name = "Knob", Bg = "Text", Size = Offset(Metrics.Knob, Metrics.Knob), Radius = FULL, ZIndex = 3 }, track)
end

local function knobPixels(alpha, width)
	return round(Metrics.TrackInset + alpha * (width - Metrics.TrackInset * 2))
end

-- Pixel positions keep the knob centred exactly: the same overhang above and below the track.
local function placeKnob(knob, pixels, animated)
	place(knob, "Position", Offset(pixels - floor(Metrics.Knob / 2), floor((Metrics.TrackH - 2 - Metrics.Knob) / 2)), animated, "Follow")
end

local function alphaAt(track, point)
	local inset = Metrics.TrackInset
	return clamp01((point.X - track.AbsolutePosition.X - inset) / (track.AbsoluteSize.X - inset * 2))
end

function Section:Slider(options)
	local item = self:_item(Metrics.SliderH, "Slider", options.Name)
	local caption = label(item.Frame, { Text = options.Name, Truncate = Enum.TextTruncate.AtEnd })
	local minimum, maximum = options.Min or 0, options.Max or 100
	local decimals, suffix = options.Decimals or 0, options.Suffix or ""
	local slider = { Value = minimum, Item = item, Callback = options.Callback }
	local chip, chipText = makeChip(item.Frame, "", true, Metrics.ValueChipH)
	chip.Position = Dim2(1, -1, 0, 0)
	local apply, fit = fitChip(chip, chipText, 24, function(width) caption.Size = Dim2(1, -(width + Metrics.Gap), 0, Metrics.Row) end)
	local track, fill, hit = makeTrack(item.Frame)
	local knob = makeKnob(track)

	local function render(animated)
		local alpha = maximum == minimum and 0 or (slider.Value - minimum) / (maximum - minimum)
		local pixels = knobPixels(alpha, trackWidth(self.Window))
		placeKnob(knob, pixels, animated)
		place(fill, "Size", Dim2(0, pixels, 1, 0), animated, "Follow")
	end

	function slider.Normalize(value)
		local step = 10 ^ -decimals
		return math.clamp(floor(value / step + 0.5) * step, minimum, maximum)
	end

	function slider.Format(value) return formatNumber(value, decimals) .. suffix end
	function slider:Set(value, silent, animated)
		value = slider.Normalize(value)
		local changed = value ~= slider.Value
		slider.Value = value
		setText(chipText, formatNumber(value, decimals) .. suffix)
		render(animated ~= false)
		if changed and not silent then fire(slider.Callback, value) end
	end

	makeEditable(chip, chipText, function() return formatNumber(slider.Value, decimals) end, function(number) slider:Set(number) end, apply, fit)

	local function fromMouse(point)
		slider:Set(minimum + (maximum - minimum) * alphaAt(track, point))
	end
	hit.InputBegan:Connect(function(input)
		if not isClick(input) then return end
		fromMouse(mousePos())
		beginDrag(fromMouse)
	end)

	table.insert(self.Window.ResizeJobs, function() render(false) end)
	slider:Set(options.Default or minimum, true, false)
	register(self, slider, options, item)
	return slider
end

function Section:RangeSlider(options)
	local item = self:_item(Metrics.SliderH, "Range Slider", options.Name)
	local caption = label(item.Frame, { Text = options.Name, Truncate = Enum.TextTruncate.AtEnd })
	local minimum, maximum = options.Min or 0, options.Max or 100
	local decimals, suffix = options.Decimals or 0, options.Suffix or ""
	local default = options.Default or { minimum, maximum }
	local range = { Value = { default[1], default[2] }, Item = item, Callback = options.Callback }
	local highChip, highText = makeChip(item.Frame, "", true, Metrics.ValueChipH)
	local lowChip, lowText = makeChip(item.Frame, "", true, Metrics.ValueChipH)
	highChip.Position = Dim2(1, -1, 0, 0)
	local highWidth, lowWidth = 24, 24
	local function layoutChips()
		lowChip.Position = Dim2(1, -(highWidth + Metrics.ChipGap + 1), 0, 0)
		caption.Size = Dim2(1, -(highWidth + lowWidth + Metrics.ChipGap + Metrics.Gap), 0, Metrics.Row)
	end
	local applyHigh, fitHigh = fitChip(highChip, highText, 24, function(width) highWidth = width; layoutChips() end)
	local applyLow, fitLow = fitChip(lowChip, lowText, 24, function(width) lowWidth = width; layoutChips() end)
	local track, fill, hit = makeTrack(item.Frame)
	local lowKnob, highKnob = makeKnob(track), makeKnob(track)

	local function alphaOf(value) return (value - minimum) / (maximum - minimum) end

	local function render(animated)
		local width = trackWidth(self.Window)
		local low, high = knobPixels(alphaOf(range.Value[1]), width), knobPixels(alphaOf(range.Value[2]), width)
		placeKnob(lowKnob, low, animated)
		placeKnob(highKnob, high, animated)
		place(fill, "Position", Dim2(0, low, 0, 0), animated, "Follow")
		place(fill, "Size", Dim2(0, high - low, 1, 0), animated, "Follow")
	end

	function range.Format(value)
		return formatNumber(value[1], decimals) .. suffix .. " - " .. formatNumber(value[2], decimals) .. suffix
	end
	function range:Set(value, silent, animated)
		range.Value = { math.min(value[1], value[2]), math.max(value[1], value[2]) }
		setText(lowText, formatNumber(range.Value[1], decimals) .. suffix)
		setText(highText, formatNumber(range.Value[2], decimals) .. suffix)
		render(animated ~= false)
		if not silent then fire(range.Callback, range.Value) end
	end

	local function snapped(value)
		local step = 10 ^ -decimals
		return math.clamp(floor(value / step + 0.5) * step, minimum, maximum)
	end

	makeEditable(lowChip, lowText, function() return formatNumber(range.Value[1], decimals) end, function(number)
		range:Set({ math.min(snapped(number), range.Value[2]), range.Value[2] })
	end, applyLow, fitLow)
	makeEditable(highChip, highText, function() return formatNumber(range.Value[2], decimals) end, function(number)
		range:Set({ range.Value[1], math.max(snapped(number), range.Value[1]) })
	end, applyHigh, fitHigh)

	local active = 1
	local function valueAt(point)
		return snapped(minimum + (maximum - minimum) * alphaAt(track, point))
	end
	local function fromMouse(point)
		local value, nextValue = valueAt(point), { range.Value[1], range.Value[2] }
		if active == 1 then
			nextValue[1] = math.min(value, nextValue[2])
		else
			nextValue[2] = math.max(value, nextValue[1])
		end
		range:Set(nextValue)
	end
	hit.InputBegan:Connect(function(input)
		if not isClick(input) then return end
		local point = mousePos()
		local value = valueAt(point)
		active = math.abs(value - range.Value[1]) <= math.abs(value - range.Value[2]) and 1 or 2
		fromMouse(point)
		beginDrag(fromMouse)
	end)

	table.insert(self.Window.ResizeJobs, function() render(false) end)
	range:Set(range.Value, true, false)
	register(self, range, options, item)
	return range
end

-- The option list is its own floating panel above the UI, so opening it never moves the section.
local function buildDropdown(win, parent, options)
	local dropdown = {
		Options = options.Options or {}, Multi = options.Multi == true, Open = false,
		Value = options.Multi and {} or options.Default, Callback = options.Callback,
	}
	if options.Multi and options.Default then
		for _, value in options.Default do dropdown.Value[value] = true end
	end

	local input = new("TextButton", {
		Position = Offset(1, (options.Y or 0) + 1), Size = Dim2(1, -2, 0, Metrics.InputH - 2), Radius = Metrics.Radius, BackgroundTransparency = 0,
	}, parent)
	interactive(input, "Element")
	addGradient(input)
	local stroke = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1 }, input)
	bind(stroke, "Color", function() return dropdown.Open and Current.Accent or Current.Outline end)
	local value = label(input, { Fg = "InactiveText", TextSize = 13, X = 7, RowH = Metrics.InputH - 2, Right = 28, Truncate = Enum.TextTruncate.AtEnd })
	makeIcon(input, "vector:layout", 14, "InactiveText", "Element", { AnchorPoint = Vec2(1, 0), Position = Dim2(1, -5, 0, 5) })

	local panel = new("TextButton", { Bg = "Background", BackgroundTransparency = 1, Radius = Metrics.Radius, Visible = false, Size = Offset(10, 0) }, win.Dropdowns)
	local panelStroke = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1, Transparency = 1 }, panel)
	bind(panelStroke, "Color", "Outline")
	local list = new("ScrollingFrame", { Size = Dim2(1, 0, 1, 0), ScrollBarThickness = 0, CanvasSize = Offset(0, 0) }, panel)
	local rows, panelH, listH, flipped = {}, 0, 0, false
	local emptyText = label(panel, { Fg = "InactiveText", Text = options.Empty or "No options", TextSize = 13, X = 9, RowH = Metrics.ListRowH, Right = 8, TextTransparency = 1 })
	local emptyY = emptyText.Position.Y.Offset
	dropdown.Reveal = 0

	local searchH, searching, query, top, shown = 30, false, "", 0, {}
	local searchField = new("Frame", { Bg = "Element", BackgroundTransparency = 1, Position = Offset(5, 5), Size = Dim2(1, -10, 0, searchH - 8), Radius = Metrics.Radius, Visible = false }, panel)
	local searchStroke = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1, Transparency = 1 }, searchField)
	bind(searchStroke, "Color", "Outline")
	local searchIcon = makeIcon(searchField, "search", 12, "InactiveText", "Element", { Position = Offset(6, 5) })
	local searchBox = new("TextBox", {
		Fg = "Text", PlaceholderText = "Search...", TextSize = 13, ClearTextOnFocus = false, TextTransparency = 1,
		Position = Offset(24, capOffset(searchH - 8, 13)), Size = Dim2(1, -30, 0, 18),
	}, searchField)
	bind(searchBox, "PlaceholderColor3", "InactiveText")

	local function updateSearchable()
		searching = options.Search == true or (options.Search == nil and #dropdown.Options > 6)
		searchField.Visible = searching
		top = searching and searchH or 0
		list.Position = Offset(0, top)
		list.Size = Dim2(1, 0, 1, -top)
		emptyText.Position = Offset(9, top + emptyY)
	end

	local function filtered()
		if not searching or query == "" then return dropdown.Options end
		local needle, result = string.lower(query), {}
		for _, option in dropdown.Options do
			if string.find(string.lower(tostring(option)), needle, 1, true) then table.insert(result, option) end
		end
		return result
	end

	local function isSelected(option)
		if dropdown.Multi then return dropdown.Value[option] == true end
		return dropdown.Value == option
	end

	local function caption()
		if not dropdown.Multi then return dropdown.Value and tostring(dropdown.Value) or "None" end
		local names = {}
		for _, option in dropdown.Options do
			if dropdown.Value[option] then table.insert(names, tostring(option)) end
		end
		return #names > 0 and table.concat(names, ", ") or "None"
	end

	-- Selection, hover and the panel's reveal are separate numbers combined on every write.
	-- Nothing stores a transparency to restore later, so interrupted animations can't leave stale rows.
	local function applyRow(row)
		local reveal = dropdown.Reveal
		row.Button.BackgroundTransparency = 1 - math.max(row.Sel, row.Hov) * reveal
		row.Bar.BackgroundTransparency = 1 - row.Sel * reveal
		row.Text.TextTransparency = 1 - reveal
	end

	local function applyReveal()
		local reveal = dropdown.Reveal
		panel.BackgroundTransparency = 1 - reveal
		panelStroke.Transparency = 1 - reveal
		emptyText.TextTransparency = 1 - reveal
		searchField.BackgroundTransparency = 1 - reveal
		searchStroke.Transparency = 1 - reveal
		searchBox.TextTransparency = 1 - reveal
		for _, part in searchIcon.Parts do
			if part:IsA("UIStroke") then
				part.Transparency = 1 - reveal
			elseif part:IsA("ImageLabel") then
				part.ImageTransparency = 1 - reveal
			else
				part.BackgroundTransparency = 1 - reveal
			end
		end
		for _, row in rows do applyRow(row) end
	end

	local function paint(animated)
		local preset = animated and "Fast" or false
		for _, row in rows do
			local selected = isSelected(row.Option)
			if animated then
				animate(row, "Sel", selected and 1 or 0, "Fast", { Step = function() applyRow(row) end })
			else
				snap(row, "Sel", selected and 1 or 0)
				applyRow(row)
			end
			place(row.Text, "Position", Offset(selected and 17 or 8, row.TextY), animated, "Smooth")
			refresh(row.Text, preset)
			refresh(row.Button, preset)
		end
		setText(value, caption())
	end

	local function rebuild()
		for _, row in rows do row.Button:Destroy() end
		rows = {}
		updateSearchable()
		shown = filtered()
		local count = #shown
		for index, option in shown do
			local row = { Option = option, Sel = 0, Hov = 0, Hovering = false }
			row.Button = new("TextButton", {
				Bg = function() return row.Hovering and Current.Inline or Current.Tab end,
				BackgroundTransparency = 1, Position = Offset(0, (index - 1) * Metrics.ListRowH), Size = Dim2(1, 0, 0, Metrics.ListRowH),
				Radius = (index == 1 or index == count) and Metrics.Radius or nil,
			}, list)
			row.Bar = new("Frame", { Bg = "Accent", BackgroundTransparency = 1, Position = Offset(7, 6), Size = Offset(2, 12) }, row.Button)
			row.Text = label(row.Button, {
				Text = tostring(option), X = 8, TextSize = 13, RowH = Metrics.ListRowH, Right = 18, Truncate = Enum.TextTruncate.AtEnd, TextTransparency = 1,
				Fg = function() return isSelected(option) and Current.Text or Current.InactiveText end,
			})
			row.TextY = row.Text.Position.Y.Offset
			local function step() applyRow(row) end
			hoverable(row.Button, function()
				row.Hovering = true
				refresh(row.Button)
				animate(row, "Hov", 1, "Fast", { Step = step })
			end, function()
				row.Hovering = false
				refresh(row.Button)
				animate(row, "Hov", 0, "Fast", { Step = step })
			end)
			row.Button.MouseButton1Click:Connect(function()
				if dropdown.Multi then
					dropdown.Value[option] = not dropdown.Value[option] or nil
					paint(true)
					fire(dropdown.Callback, dropdown.Value)
				else
					dropdown:Set(option)
					dropdown:Toggle(false)
				end
			end)
			table.insert(rows, row)
		end
		list.CanvasSize = Offset(0, count * Metrics.ListRowH)
		emptyText.Visible = count == 0
		setText(emptyText, (searching and query ~= "") and "No results" or options.Empty or "No options")
		paint(false)
	end

	local function measure()
		updateSearchable()
		listH = math.clamp(#dropdown.Options, 1, options.MaxRows or 10) * Metrics.ListRowH
		panelH = top + listH
	end

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		if searchBox.Text == query then return end
		query = searchBox.Text
		rebuild()
		list.CanvasPosition = Vec2(0, 0)
	end)

	searchBox.FocusLost:Connect(function(enterPressed)
		if not enterPressed or not dropdown.Open or dropdown.Multi or #shown == 0 then return end
		dropdown:Set(shown[1])
		dropdown:Toggle(false)
	end)

	-- Called each frame while open, so the panel stays attached while the page scrolls or the window moves.
	local function follow()
		local p, s = input.AbsolutePosition, input.AbsoluteSize
		local screen = win.Screen.AbsolutePosition.Y + win.Screen.AbsoluteSize.Y
		flipped = p.Y + s.Y + 6 + panelH > screen - 8 and p.Y - 6 - panelH > win.Screen.AbsolutePosition.Y + 8
		local goal = toLayer(Vec2(p.X, flipped and p.Y - 6 or p.Y + s.Y + 6))
		panel.AnchorPoint = flipped and Vec2(0, 1) or Vec2(0, 0)
		panel.Position = Offset(goal.X, goal.Y)
	end
	dropdown.Follow = follow

	function dropdown:Toggle(open)
		if open == nil then open = not dropdown.Open end
		if open == dropdown.Open then return end
		dropdown.Open = open
		refresh(stroke)
		local width = input.AbsoluteSize.X
		if open then
			if win.OpenDropdown and win.OpenDropdown ~= dropdown then win.OpenDropdown:Toggle(false) end
			win.OpenDropdown = dropdown
			if query ~= "" then
				query = ""
				searchBox.Text = ""
				rebuild()
			end
			measure()
			follow()
			panel.Visible = true
			panel.Size = Offset(width, panelH)
			animate(dropdown, "Reveal", 1, "Fast", { Step = applyReveal })
			local selectedIndex = not dropdown.Multi and table.find(dropdown.Options, dropdown.Value)
			local furthest = math.max(0, #dropdown.Options * Metrics.ListRowH - listH)
			list.CanvasPosition = Vec2(0, selectedIndex and math.clamp(floor((selectedIndex - 1) * Metrics.ListRowH - (listH - Metrics.ListRowH) / 2), 0, furthest) or 0)
			for index, row in rows do
				local y = (index - 1) * Metrics.ListRowH
				row.Button.Position = Offset(0, y + 6)
				task.delay(math.min(index, 10) * 0.012, function()
					if row.Button.Parent then place(row.Button, "Position", Offset(0, y), dropdown.Open, "Smooth") end
				end)
			end
			if searching and UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled then
				task.defer(function()
					if dropdown.Open then searchBox:CaptureFocus() end
				end)
			end
		else
			if searchBox:IsFocused() then searchBox:ReleaseFocus() end
			if win.OpenDropdown == dropdown then win.OpenDropdown = nil end
			animate(dropdown, "Reveal", 0, "Fast", {
				Step = applyReveal,
				Done = function() panel.Visible = false end,
			})
		end
	end

	function dropdown:Set(newValue, silent)
		if dropdown.Multi then
			dropdown.Value = {}
			for _, option in newValue do dropdown.Value[option] = true end
		else
			dropdown.Value = newValue
		end
		paint(true)
		if not silent then fire(dropdown.Callback, dropdown.Multi and dropdown.Value or newValue) end
	end

	function dropdown:SetOptions(newOptions)
		dropdown.Options = newOptions
		rebuild()
		if dropdown.Open then
			measure()
			panel.Size = Offset(input.AbsoluteSize.X, panelH)
		end
	end

	dropdown.Input, dropdown.Panel = input, panel
	input.MouseButton1Click:Connect(function()
		-- The press that closes an open list must not reopen it on release.
		if win.DropdownClosedBy == input and os.clock() - win.DropdownClosedAt < 0.25 then return end
		dropdown:Toggle()
	end)
	rebuild()
	return dropdown
end

function Section:Dropdown(options)
	local item = self:_item(Metrics.DropdownH, "Dropdown", options.Name)
	label(item.Frame, { Text = options.Name, Truncate = Enum.TextTruncate.AtEnd })
	options.Y = Metrics.DropdownH - Metrics.InputH
	local dropdown = buildDropdown(self.Window, item.Frame, options)
	dropdown.Item = item
	register(self, dropdown, options, item)
	return dropdown
end

function Section:Button(options)
	local item = self:_item(Metrics.ButtonH, "Button", options.Name)
	local win = self.Window
	local button = new("TextButton", { Position = Offset(1, 1), Size = Dim2(1, -2, 0, Metrics.ButtonH - 2), Radius = Metrics.Radius, Border = "Outline", BackgroundTransparency = 0 }, item.Frame)
	interactive(button, "Element", "HoveredElement", "Inline")
	addGradient(button)
	local _, setWidth = centeredLabel(button, trackWidth(win), { Text = options.Name, TextSize = 13, RowH = Metrics.ButtonH - 2 })
	table.insert(win.ResizeJobs, function() setWidth(trackWidth(win)) end)
	local object = { Item = item, Instance = button, Callback = options.Callback }
	button.MouseButton1Click:Connect(function() fire(object.Callback) end)
	return object
end

function Section:Textbox(options)
	local item = self:_item(Metrics.InputH, "Textbox", options.Name or options.Placeholder)
	local frame = new("Frame", { Bg = "Element", Position = Offset(1, 1), Size = Dim2(1, -2, 0, Metrics.InputH - 2), Radius = Metrics.Radius, Border = "Outline" }, item.Frame)
	addGradient(frame)
	local box = new("TextBox", {
		Fg = "Text", PlaceholderText = options.Placeholder or options.Name or "", Text = options.Default or "", TextSize = 13,
		Position = Offset(7, capOffset(Metrics.InputH - 2, 13)), Size = Dim2(1, -14, 0, 18), ClearTextOnFocus = false,
	}, frame)
	bind(box, "PlaceholderColor3", "InactiveText")
	local object = { Item = item, Instance = box, Value = box.Text, Callback = options.Callback }
	function object:Set(text, silent)
		box.Text = text
		object.Value = text
		if not silent then fire(object.Callback, text) end
	end
	local stroke = frame:FindFirstChildOfClass("UIStroke")
	local focused = false
	bind(stroke, "Color", function() return focused and Current.Accent or Current.Outline end)
	box.Focused:Connect(function() focused = true; refresh(stroke) end)
	box.FocusLost:Connect(function()
		focused = false
		refresh(stroke)
		object:Set(box.Text)
	end)
	register(self, object, options, item)
	return object
end

function Section:Listbox(options)
	local height = options.Height or 177
	local item = self:_item(height, "Listbox", options.Name, false)
	local frame = new("ScrollingFrame", {
		Bg = "Inline", Position = Offset(1, 1), Size = Dim2(1, -2, 0, height - 2), Radius = Metrics.Radius, Border = "Outline",
		ScrollBarThickness = 0, CanvasSize = Offset(0, 0),
	}, item.Frame)
	local listbox = { Options = {}, Value = nil, Item = item, Callback = options.Callback }
	local rows = {}
	local emptyText = label(frame, { Fg = "InactiveText", Text = options.Empty or "Nothing here yet", TextSize = 13, X = 10, Y = 2, RowH = Metrics.ListRowH, Right = 8 })

	local function paint(animated)
		local preset = animated and "Fast" or false
		for _, row in rows do
			local selected = listbox.Value == row.Option
			refresh(row.Text, preset)
			place(row.Text, "Position", Offset(selected and 17 or 8, row.TextY), animated, "Smooth")
			place(row.Bar, "BackgroundTransparency", selected and 0 or 1, animated, "Fast")
		end
	end

	function listbox:Set(value, silent)
		listbox.Value = value
		paint(true)
		if not silent then fire(listbox.Callback, value) end
	end

	function listbox:SetOptions(optionsList)
		for _, row in rows do row.Button:Destroy() end
		rows, listbox.Options = {}, optionsList
		for index, option in optionsList do
			local row = { Option = option }
			row.Button = new("TextButton", {
				Bg = "HoveredElement", BackgroundTransparency = 1, Position = Offset(2, 2 + (index - 1) * Metrics.ListRowH),
				Size = Dim2(1, -4, 0, Metrics.ListRowH), Radius = Metrics.SmallRadius,
			}, frame)
			NoFade[row.Button] = true
			row.Bar = new("Frame", { Bg = "Accent", BackgroundTransparency = 1, Position = Offset(6, 6), Size = Offset(2, 12) }, row.Button)
			row.Text = label(row.Button, {
				Text = option, X = 8, TextSize = 13, RowH = Metrics.ListRowH, Right = 18, Truncate = Enum.TextTruncate.AtEnd,
				Fg = function() return listbox.Value == option and Current.Text or Current.InactiveText end,
			})
			row.TextY = row.Text.Position.Y.Offset
			hoverable(row.Button, function() animate(row.Button, "BackgroundTransparency", 0, "Fast") end, function() animate(row.Button, "BackgroundTransparency", 1, "Fast") end)
			row.Button.MouseButton1Click:Connect(function() listbox:Set(option) end)
			table.insert(rows, row)
		end
		frame.CanvasSize = Offset(0, 4 + #optionsList * Metrics.ListRowH)
		emptyText.Visible = #optionsList == 0
		paint(false)
	end

	listbox:SetOptions(options.Options or {})
	return listbox
end

function Section:_beginDrag()
	if self.Dropping then return end
	local win, start = self.Window, mousePos()
	local grab = start - self.Root.AbsolutePosition
	local stroke = self.Card:FindFirstChildOfClass("UIStroke")
	local lifted, ghost, ghostFader = false, nil, nil

	local function slotPosition(column)
		return column.Scroll.AbsolutePosition + Vec2(0, self.Y - column.Scroll.CanvasPosition.Y)
	end

	local function targetFor(point)
		local page = self.Tab
		local left, right = page.Columns[1], page.Columns[2]
		local boundary = (left.Scroll.AbsolutePosition.X + left.Scroll.AbsoluteSize.X + right.Scroll.AbsolutePosition.X) / 2
		local column = point.X < boundary and left or right
		local current = table.find(column.Sections, self)
		local index = 1
		for position, other in column.Sections do
			if other ~= self then
				local middle = column.Scroll.AbsolutePosition.Y - column.Scroll.CanvasPosition.Y + other.Y + other.TotalH / 2
				-- A dead zone either side of each midpoint stops sections trading places repeatedly.
				local bias = (current and position < current) and -14 or 14
				if point.Y > middle + bias then index += 1 end
			end
		end
		return column, index
	end

	local function lift()
		lifted = true
		self.Dragging = true
		win:CloseFloating()
		local absolute, size = self.Root.AbsolutePosition, self.Root.AbsoluteSize
		local layer = toLayer(absolute)
		self.Root.Parent = win.DragLayer
		self.Root.Size = Offset(size.X, self.TotalH)
		self.Root.Position = Offset(layer.X, layer.Y)
		refresh(stroke)
		ghost = new("Frame", {
			Bg = "Accent", BackgroundTransparency = 0.92, Radius = Metrics.CardRadius, Border = "Accent",
			Position = Offset(layer.X, layer.Y), Size = Offset(size.X, self.TotalH), ZIndex = -1,
		}, win.DragLayer)
		ghostFader = newFader(ghost)
		ghost.Visible = false
		ghostFader:Show(nil, "Fast")
	end

	local function move(point)
		if not lifted then
			if (point - start).Magnitude < 5 then return end
			lift()
		end
		local goal = toLayer(point - grab)
		animate(self.Root, "Position", Offset(goal.X, goal.Y), "Follow")
		local column, index = targetFor(point)
		local current = table.find(column.Sections, self)
		if column ~= self.Column or current ~= index then
			local previous = self.Column
			table.remove(previous.Sections, table.find(previous.Sections, self))
			table.insert(column.Sections, math.min(index, #column.Sections + 1), self)
			self.Column = column
			if previous ~= column then previous:Layout(true) end
			column:Layout(true)
		end
	end

	local function frame(point)
		if not lifted then return end
		-- Scroll the column while the pointer rests near its top or bottom edge.
		local column = self.Column
		local scroll = column.Scroll
		local top, bottom = scroll.AbsolutePosition.Y, scroll.AbsolutePosition.Y + scroll.AbsoluteSize.Y
		if point.X >= scroll.AbsolutePosition.X and point.X <= scroll.AbsolutePosition.X + scroll.AbsoluteSize.X then
			if point.Y < top + 36 then column:ScrollTo(column.Target - 8)
			elseif point.Y > bottom - 36 then column:ScrollTo(column.Target + 8) end
		end
		local slot = toLayer(slotPosition(column))
		animate(ghost, "Position", Offset(slot.X, slot.Y), "Smooth")
	end

	beginDrag(move, function()
		if not lifted then return end
		local column = self.Column
		column:Layout(true)
		self.Dragging = false
		self.Dropping = true
		refresh(stroke)
		local goal = toLayer(slotPosition(column))
		local doomed = ghost
		ghostFader:Hide(function() doomed:Destroy() end)
		animate(self.Root, "Position", Offset(goal.X, goal.Y), "Smooth", {
			Done = function()
				self.Dropping = false
				self.Root.Parent = column.Scroll
				self.Root.Size = Dim2(1, 0, 0, self.TotalH)
				self.Root.Position = Offset(0, self.Y)
			end,
		})
	end, frame)
end

-------------------------------------------------------------------------------
-- Tab
-------------------------------------------------------------------------------

function Tab:Section(options)
	local win = self.Window
	local column = self.Columns[options.Side or 1]
	local headerH = options.Description and Metrics.HeaderDescH or Metrics.HeaderH
	local root = new("Frame", { Name = options.Name, Size = Dim2(1, 0, 0, headerH) }, column.Scroll)
	local header = new("TextButton", { Size = Dim2(1, 0, 0, headerH - 8) }, root)
	local hovering = false
	local titleColor = function() return hovering and Current.Text or Current.InactiveText end
	local icon = makeIcon(header, pickIcon(options.Icon) or "cube", 16, titleColor, "Tab")
	local title = label(header, { Text = options.Name, X = 27, Fg = titleColor, Truncate = Enum.TextTruncate.AtEnd })
	if options.Description then
		label(header, { Fg = "InactiveText", Text = options.Description, TextSize = 11, RowH = 14, Y = 18, Truncate = Enum.TextTruncate.AtEnd })
	end
	local section
	local card = new("Frame", {
		Bg = "Inline", Active = true, Position = Offset(1, headerH + 1), Size = Dim2(1, -2, 0, 0),
		Radius = Metrics.CardRadius,
	}, root)
	local stroke = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1 }, card)
	bind(stroke, "Color", function() return section and section.Dragging and Current.Accent or Current.Outline end)
	local body = new("Frame", { Position = Offset(Metrics.Pad - 1, -1), Size = Dim2(1, -(Metrics.Pad - 1) * 2, 1, 2) }, card)
	section = setmetatable({
		Window = win, Tab = self, Column = column, Name = options.Name, IconName = pickIcon(options.Icon) or "cube", Root = root, Card = card, Body = body,
		Items = {}, HeaderH = headerH, TotalH = headerH, CardH = 0, Y = 0, Dragging = false, Dropping = false, Title = title,
	}, Section)
	table.insert(column.Sections, section)
	table.insert(win.Sections, section)
	hoverable(header, function() hovering = true; icon.Update(); refresh(title) end, function() hovering = false; icon.Update(); refresh(title) end)
	header.MouseButton1Down:Connect(function() section:_beginDrag() end)
	section:Layout(false)
	return section
end

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------

local function guiParent(screen)
	local ok = false
	if typeof(gethui) == "function" then
		ok = pcall(function() screen.Parent = gethui() end)
	end
	if not ok then
		ok = pcall(function() screen.Parent = game:GetService("CoreGui") end)
	end
	if not ok or not screen.Parent then
		screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end
end

function Window:_fitTabList()
	self.TabList.CanvasSize = Offset(0, math.ceil(self.SidebarY + Metrics.TabH / 2 + Metrics.Gap - self.TabListTop))
end

function Window:Category(name)
	local y = self.SidebarY + (self.SidebarHasTabs and Metrics.TabToCategory or 0)
	label(self.TabList, { Fg = "InactiveText", Text = name, TextSize = 9, X = Metrics.Pad, RowH = 12, Y = y - 6 - self.TabListTop, W = 120 })
	self.SidebarY = y
	self.SidebarAfterCategory = true
	self:_fitTabList()
end

function Window:Tab(options)
	local y = self.SidebarY + (self.SidebarAfterCategory and Metrics.CategoryToTab or Metrics.TabPitch)
	self.SidebarAfterCategory, self.SidebarHasTabs = false, true
	self.SidebarY = y

	local tab = setmetatable({ Window = self, Name = options.Name, Y = y - Metrics.TabH / 2 }, Tab)
	local button = new("TextButton", { Position = Offset(Metrics.Pad, tab.Y - self.TabListTop), Size = Offset(Metrics.TabW, Metrics.TabH), ZIndex = 2 }, self.TabList)
	tab.Button = button
	local hovering = false
	local isActive = function() return self.CurrentTab == tab end
	local color = function() return (isActive() or hovering) and Current.Text or Current.InactiveText end
	local hole = function() return isActive() and Current.Inline or Current.Background end
	tab.IconName = pickIcon(options.Icon) or "cube"
	tab.Icon = makeIcon(button, tab.IconName, 16, color, hole, { Position = Offset(6, 6) })
	tab.Label = label(button, { Text = options.Name, X = 33, TextSize = 13, RowH = Metrics.TabH, Fg = color, Right = 6, Truncate = Enum.TextTruncate.AtEnd })
	tab.LabelY = tab.Label.Position.Y.Offset

	tab.Page = new("Frame", { Name = options.Name, Size = Dim2(1, 0, 1, 0), Visible = false }, self.Pages)
	tab.Columns = {}
	for index = 1, 2 do
		local scroll = new("ScrollingFrame", {
			Position = Offset(Metrics.Pad + (index - 1) * (self.ColumnW + Metrics.Pad), 0),
			Size = Dim2(0, self.ColumnW, 1, 0), ScrollBarThickness = 0, CanvasSize = Offset(0, 0),
			ScrollingEnabled = not UserInputService.MouseEnabled, ClipsDescendants = true,
		}, tab.Page)
		local column = setmetatable({ Scroll = scroll, Sections = {}, Target = 0, ContentH = 0, Tab = tab, ShowTop = false, ShowBottom = false }, Column)
		local function edge(position, rotation)
			local frame = new("Frame", { Bg = "Tab", BackgroundTransparency = 1, Position = position, Size = Offset(self.ColumnW, 14), ZIndex = 4 }, tab.Page)
			new("UIGradient", { Rotation = rotation, Transparency = NumberSequence.new(1, 0) }, frame)
			return frame
		end
		local edgeX = Metrics.Pad + (index - 1) * (self.ColumnW + Metrics.Pad)
		column.FadeTop, column.FadeBottom = edge(Offset(edgeX, 0), 270), edge(Dim2(0, edgeX, 1, -14), 90)
		table.insert(self.Columns, column)
		tab.Columns[index] = column
	end

	local function paint()
		tab.Icon.Update()
		refresh(tab.Label)
		animate(tab.Label, "Position", Offset(hovering and not isActive() and 35 or 33, tab.LabelY), "Smooth")
	end
	tab.Paint = paint
	hoverable(button, function() hovering = true; paint() end, function() hovering = false; paint() end)
	button.MouseButton1Click:Connect(function() self:SelectTab(tab) end)
	table.insert(self.Tabs, tab)
	self:_fitTabList()
	if not self.CurrentTab then self:SelectTab(tab, true) end
	return tab
end

function Window:RefreshDependencies()
	local boxes = self.DependencyBoxes
	if not boxes then return end
	for _, box in boxes do
		local active = box.Mode ~= "Any" or #box.Depends == 0
		for _, condition in box.Depends do
			local met = dependencyMet(self, condition)
			if box.Mode == "Any" then
				if met then active = true break end
			elseif not met then
				active = false
				break
			end
		end
		box.Active = active
	end
	local dirty = {}
	for _, box in boxes do
		for _, item in box.Items do
			local show = item.UserVisible ~= false and dependencyChainActive(item.Box)
			if item.Visible ~= show then
				item.Visible = show
				item.Frame.Visible = show
				dirty[item.Section] = true
			end
		end
	end
	for section in dirty do section:Layout(self.Visible ~= false and not self.LoadingConfig) end
end

function Window:SelectTab(tab, instant)
	self:ClosePane()
	if self.CurrentTab == tab then return end
	local previous = self.CurrentTab
	self.CurrentTab = tab
	self:CloseFloating()
	if previous then
		previous.Page.Visible = false
		previous.Paint()
	end
	tab.Page.Visible = true
	tab.Paint()
	self.Indicator.Visible = true
	place(self.Indicator, "Position", Offset(Metrics.Pad + 1, tab.Y + 1 - self.TabListTop), not instant, "Soft")
	if not instant then
		self.Veil.BackgroundTransparency = 0
		animate(self.Veil, "BackgroundTransparency", 1, "Soft")
		tab.Page.Position = Offset(0, 10)
		animate(tab.Page, "Position", Offset(0, 0), "Soft")
	end
end

function Window:SetHotkeyActive(object, active)
	local entry = self.HotkeyEntries[object]
	local shouldShow = active and object.Key ~= nil
	if shouldShow and not entry then
		local frame = new("Frame", { Bg = "Background", Size = Offset(40, 24), Radius = Metrics.FloatRadius, Border = "Outline", Visible = false }, self.Hotkeys)
		new("Frame", { Bg = "Accent", Position = Offset(1, 5), Size = Offset(2, 14), Radius = Metrics.SmallRadius }, frame)
		local text = label(frame, { TextSize = 12, X = Metrics.Pad, RowH = 24, Weight = Enum.FontWeight.SemiBold })
		entry = { Frame = frame, Label = text, Fader = newFader(frame) }
		self.HotkeyEntries[object] = entry
		table.insert(self.HotkeyOrder, object)
		text:GetPropertyChangedSignal("TextBounds"):Connect(function()
			frame.Size = Offset(math.ceil(text.TextBounds.X) + Metrics.Pad * 2, 24)
		end)
		setText(text, (object.Name or "Key") .. " - " .. keyName(object.Key))
		frame.Size = Offset(math.ceil(text.TextBounds.X) + Metrics.Pad * 2, 24)
		frame.Position = Offset(-14, 33 * #self.HotkeyOrder + 1)
		entry.Fader:Show()
	elseif entry and shouldShow then
		setText(entry.Label, (object.Name or "Key") .. " - " .. keyName(object.Key))
		return
	elseif entry then
		self.HotkeyEntries[object] = nil
		table.remove(self.HotkeyOrder, table.find(self.HotkeyOrder, object))
		animate(entry.Frame, "Position", Offset(-14, entry.Frame.Position.Y.Offset), "Smooth")
		entry.Fader:Hide(function() entry.Frame:Destroy() end)
	else
		return
	end
	for index, key in self.HotkeyOrder do
		animate(self.HotkeyEntries[key].Frame, "Position", Offset(1, 33 * index + 1), "Settle")
	end
end

local NotifyKinds = {
	success = { Icon = "check", Color = RGB(112, 205, 132) },
	error = { Icon = "cross", Color = RGB(255, 92, 92), Border = RGB(122, 46, 50), Duration = 5 },
	warning = { Icon = "alert", Color = RGB(245, 184, 76), Border = RGB(112, 86, 40), Duration = 4 },
	info = { Icon = "info", Color = RGB(113, 159, 226) },
}

function Window:Notify(options)
	if self.Quiet then return end
	if type(options) == "string" then options = { Text = options } end
	local kindName = string.lower(tostring(options.Type or (options.Error and "error") or "success"))
	local kind = NotifyKinds[kindName] or NotifyKinds.success
	local frame = new("Frame", { Bg = "Background", Size = Offset(60, 28), Radius = Metrics.FloatRadius, Border = kind.Border and function() return kind.Border end or "Outline", Visible = false }, self.Notifications)
	makeIcon(frame, options.Icon or kind.Icon, 14, function() return kind.Color end, "Background", { Position = Offset(8, 7) })
	local text = label(frame, { Text = tostring(options.Text or ""), TextSize = 12, X = 28, RowH = 28, W = 560 })
	text.TextWrapped = true
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Size = Offset(560, 2000)
	local action
	if options.Action and options.OnAction then
		action = new("TextButton", { Bg = "Element", AnchorPoint = Vec2(1, 0.5), Position = Dim2(1, -5, 0.5, 0), Size = Offset(42, 20), Radius = Metrics.Radius }, frame)
		centeredLabel(action, 42, { Text = options.Action, RowH = 20 })
	end
	local entry = { Frame = frame, Fader = newFader(frame), Height = 28 }
	local stack
	local function fit()
		local lines = math.max(math.ceil(text.TextBounds.Y), 14)
		local height = math.max(28, lines + 14)
		entry.Height = height
		frame.Size = Offset(math.min(math.ceil(text.TextBounds.X), 560) + 38 + (action and 48 or 0), height)
		text.Position = Offset(28, math.floor((height - lines) / 2))
		if stack then stack() end
	end
	text:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	fit()
	table.insert(self.NotifyStack, 1, entry)
	stack = function()
		local y = 0
		for index = #self.NotifyStack, 1, -1 do
			local item = self.NotifyStack[index]
			if not item.Placed then
				item.Placed = true
				item.Frame.Position = Offset(-36, y)
			end
			animate(item.Frame, "Position", Offset(0, y), "Settle")
			y = y + item.Height + 8
		end
	end
	function entry.Dismiss()
		if entry.Gone then return end
		entry.Gone = true
		table.remove(self.NotifyStack, table.find(self.NotifyStack, entry))
		animate(frame, "Position", Offset(-36, frame.Position.Y.Offset), "Smooth")
		entry.Fader:Hide(function() frame:Destroy() end)
		stack()
	end
	if action then
		action.Activated:Connect(function()
			if entry.Gone then return end
			entry.Dismiss()
			options.OnAction()
		end)
	end
	stack()
	entry.Fader:Show()
	if #self.NotifyStack > 6 then self.NotifyStack[#self.NotifyStack].Dismiss() end
	task.delay(options.Duration or kind.Duration or 3, entry.Dismiss)
end

function Window:NotifyError(text, duration)
	return self:Notify({ Text = text, Duration = duration, Type = "error" })
end

function Window:ApplyTheme(name, silent)
	local theme = Themes[name]
	if not theme then return end
	for key, value in theme do Current[key] = value end
	self.ThemeName = name
	-- Off-screen pages take the new colours immediately, so only what's visible animates.
	local hidden = {}
	for _, tab in self.Tabs do
		if tab ~= self.CurrentTab then
			for _, inst in tab.Page:GetDescendants() do hidden[inst] = true end
		end
	end
	for inst in Bound do refresh(inst, not hidden[inst] and "Soft" or false) end
	for _, row in self.ThemeRows do row.Color:Set(Current[row.Key], nil, true) end
	self:_applyThemeLogo(name)
	self:_refreshLogo()
	if not silent then self:Notify(('Applied "%s" theme.'):format(name)) end
end

-- Dragging a theme colour would otherwise repaint hundreds of instances per mouse movement.
function Window:SetThemeColor(key, color)
	Current[key] = color
	self.PendingThemeKeys[key] = true
end

function Window:_flushThemeColors(dt)
	self.ThemeClock += dt
	if next(self.PendingThemeKeys) == nil or self.ThemeClock < 1 / 30 then return end
	self.ThemeClock = 0
	for key in self.PendingThemeKeys do
		local set = ByKey[key]
		if set then
			for inst, prop in set do snap(inst, prop, Current[key]) end
		end
		self.PendingThemeKeys[key] = nil
	end
	for inst in Dynamic do refresh(inst, false) end
end

function Window:SetCasing(name, silent)
	Casing = name
	applyTextSettings()
	if not silent then self:Notify(('Set casing to "%s".'):format(name)) end
end

function Window:SetFont(name)
	FontFamily = Fonts[name] or name
	applyTextSettings()
end

local function currentFontName()
	for name, value in pairs(Fonts) do
		if value == FontFamily then return name end
	end
	return "Builder Sans"
end

function Window:SetTextWeight(name)
	BodyWeight = Enum.FontWeight[name]
	applyTextSettings()
end

function Window:CloseFloating()
	if self.OpenDropdown then self.OpenDropdown:Toggle(false) end
	self:ClosePopup()
end

function Window:ClosePopup()
	local popup = self.ActivePopup
	if not popup then return end
	self.ActivePopup = nil
	self.LastPopupAnchor, self.LastPopupTime = popup.Anchor, os.clock()
	if popup.OnClose then popup.OnClose() end
	local position = popup.Frame.Position
	animate(popup.Frame, "Position", Offset(position.X.Offset, position.Y.Offset - 4), "Fast")
	popup.Fader:Hide(popup.Dispose and function() popup.Frame:Destroy() end or nil)
end

function Window:_openPopup(popup, anchor, absolute)
	if self.LastPopupAnchor == anchor and os.clock() - self.LastPopupTime < 0.2 then return false end
	self:ClosePopup()
	local point = toLayer(absolute)
	local viewport, size = self.Screen.AbsoluteSize, popup.Frame.Size
	local x = math.clamp(floor(point.X), 8, math.max(8, viewport.X - size.X.Offset - 8))
	local y = math.clamp(floor(point.Y), 8, math.max(8, viewport.Y - size.Y.Offset - 8))
	popup.Anchor = anchor
	popup.Frame.Position = Offset(x, y - 6)
	animate(popup.Frame, "Position", Offset(x, y), "Settle")
	popup.Fader:Show()
	self.ActivePopup = popup
	return true
end

function Window:OpenKeybindMenu(chip, object)
	local menu = self.KeybindMenu
	menu.Target = object
	menu.Paint(false)
	local p, s = chip.AbsolutePosition, chip.AbsoluteSize
	self:_openPopup(menu, chip, Vec2(p.X, p.Y + s.Y + Metrics.Gap))
end

function Window:OpenPicker(swatch, color)
	local picker = self.Picker
	if self.LastPopupAnchor == swatch and os.clock() - self.LastPopupTime < 0.2 then return end
	local p, s = swatch.AbsolutePosition, swatch.AbsoluteSize
	picker.Target = color
	picker.Sync()
	self:_openPopup(picker, swatch, Vec2(p.X - 8, p.Y + s.Y + Metrics.Pad))
end

function Window:_clamped(target, x, y)
	local screen, size, anchor = self.Screen.AbsoluteSize, target.AbsoluteSize, target.AnchorPoint
	local keep = math.min(60, size.X)
	local left = math.clamp(x - anchor.X * size.X, keep - size.X, math.max(keep - size.X, screen.X - keep))
	local top = math.clamp(y - anchor.Y * size.Y, 0, math.max(0, screen.Y - 30))
	return Offset(round(left + anchor.X * size.X), round(top + anchor.Y * size.Y))
end

local function evenClamp(value, minimum, maximum)
	local clamped = math.clamp(floor(value), minimum, math.max(minimum, maximum))
	return clamped - clamped % 2
end

-- The tab list and search box must both fit, however many tabs were added.
function Window:_minHeight()
	return evenClamp(self.MinSize.Y, 0, math.huge)
end

function Window:_applySize(width, height)
	self.Width, self.Height = width, height
	self.ColumnW = (width - Metrics.ContentX - Metrics.Pad * 3) / 2
	self.Holder.Size = Offset(width, height)
	for _, tab in self.Tabs do
		for index, column in tab.Columns do
			local x = Metrics.Pad + (index - 1) * (self.ColumnW + Metrics.Pad)
			column.Scroll.Position = Offset(x, 0)
			column.Scroll.Size = Dim2(0, self.ColumnW, 1, 0)
			column.FadeTop.Position, column.FadeTop.Size = Offset(x, 0), Offset(self.ColumnW, 14)
			column.FadeBottom.Position, column.FadeBottom.Size = Dim2(0, x, 1, -14), Offset(self.ColumnW, 14)
			column:ClampScroll()
			if column.Scroll.CanvasPosition.Y > column.Target then
				snap(column.Scroll, "CanvasPosition", Vec2(0, column.Target))
			end
		end
	end
	for _, job in self.ResizeJobs do job() end
	if self.ActivePane then self.ActivePane.Render() end
end

-- Resizes from code, keeping the window's top-left corner where it is.
function Window:SetSize(width, height)
	width = evenClamp(width, self.MinSize.X, math.huge)
	height = evenClamp(height, self:_minHeight(), math.huge)
	local position = self.Holder.Position
	snap(self.Holder, "Position", Offset(position.X.Offset + (width - self.Width) / 2, position.Y.Offset + (height - self.Height) / 2))
	self.Moved[self.Holder] = true
	self:_applySize(width, height)
end

function Window:_beginResize(axisX, axisY, onEnd)
	self:CloseFloating()
	local start, startW, startH = mousePos(), self.Width, self.Height
	local minHeight = self:_minHeight()
	local position = self.Holder.Position
	local left, top = position.X.Offset - startW / 2, position.Y.Offset - startH / 2
	beginDrag(function(point)
		local delta, screen = point - start, self.Screen.AbsoluteSize
		local width = axisX == 1 and evenClamp(startW + delta.X, self.MinSize.X, screen.X - left - 4) or startW
		local height = axisY == 1 and evenClamp(startH + delta.Y, minHeight, screen.Y - top - 4) or startH
		if width == self.Width and height == self.Height then return end
		self.Moved[self.Holder] = true
		snap(self.Holder, "Position", Offset(left + width / 2, top + height / 2))
		self:_applySize(width, height)
	end, onEnd)
end

function Window:_buildResize()
	local hovering, resizing = 0, false
	local color = function() return (hovering > 0 or resizing) and Current.InactiveText or Current.Outline end
	local grip = makeIcon(self.Root, "grip", 12, color, "Tab", { AnchorPoint = Vec2(1, 1), Position = Dim2(1, -2, 1, -2), ZIndex = 15 })
	local function handle(name, position, size, anchor, axisX, axisY)
		local button = new("TextButton", { Name = name, AnchorPoint = anchor, Position = position, Size = size, ZIndex = 16 }, self.Root)
		hoverable(button, function() hovering += 1; grip.Update() end, function() hovering -= 1; grip.Update() end)
		button.MouseButton1Down:Connect(function()
			resizing = true
			grip.Update()
			self:_beginResize(axisX, axisY, function()
				resizing = false
				grip.Update()
			end)
		end)
		table.insert(self.ResizeHandles, button)
	end
	handle("ResizeRight", Dim2(1, 3, 0, 12), Dim2(0, 6, 1, -30), Vec2(1, 0), 1, 0)
	handle("ResizeBottom", Dim2(0, 12, 1, 3), Dim2(1, -30, 0, 6), Vec2(0, 1), 0, 1)
	handle("ResizeCorner", Dim2(1, 3, 1, 3), Offset(18, 18), Vec2(1, 1), 1, 1)
end

function Window:_makeDraggable(handle, target, allowed)
	handle.InputBegan:Connect(function(input)
		if not isClick(input) then return end
		local start, origin = mousePos(), target.Position
		if allowed and not allowed(start) then return end
		beginDrag(function(point)
			local delta = point - start
			if delta.Magnitude < 1 and not self.Moved[target] then return end
			self.Moved[target] = true
			animate(target, "Position", self:_clamped(target, origin.X.Offset + delta.X, origin.Y.Offset + delta.Y), "Follow")
		end)
	end)
end

-- Input can reach the window background through anything above it, so check the pointer directly.
function Window:_overControl(point)
	if self.ActivePane and inside(self.ActivePane.Frame, point) then return true end
	if self.OpenDropdown and inside(self.OpenDropdown.Panel, point) then return true end
	if self.ActivePopup and inside(self.ActivePopup.Frame, point) then return true end
	if inside(self.SearchButton, point) then return true end
	for _, handle in self.ResizeHandles do
		if inside(handle, point) then return true end
	end
	for _, tab in self.Tabs do
		if inside(tab.Button, point) then return true end
	end
	if self.CurrentTab then
		for _, column in self.CurrentTab.Columns do
			if inside(column.Scroll, point) then
				for _, section in column.Sections do
					if inside(section.Root, point) then return true end
				end
			end
		end
	end
	return false
end

function Window:_popupFrame(width, height)
	local wrapper = new("Frame", { Size = Offset(width, height), Visible = false, Active = true }, self.Popups)
	-- A button, so nothing beneath the popup can take the click.
	local body = new("TextButton", { Bg = "Background", Size = Dim2(1, 0, 1, 0), Radius = Metrics.PopupRadius, Border = "Outline" }, wrapper)
	addShadow(body, "Large")
	local controls = {}
	self:_makeDraggable(body, wrapper, function(point)
		for _, control in controls do
			if inside(control, point, 6) then return false end
		end
		return true
	end)
	return wrapper, body, controls
end

function Window:_buildKeybindMenu()
	local pad, gap, rowH = Metrics.Pad, Metrics.Gap, Metrics.InputH
	local width = 202
	local inner = width - pad * 2
	local half = (inner - gap) / 2
	local frame, body, controls = self:_popupFrame(width, pad * 2 + rowH * 2 + gap)
	local menu = { Frame = frame, Fader = newFader(frame), Target = nil }
	local pill = new("Frame", { Bg = "Accent", Size = Offset(half - 2, rowH - 2), Position = Offset(pad + half + gap + 1, pad + 1), Radius = Metrics.Radius, Border = "Outline" }, body)
	addGradient(pill)
	local onToggle = new("TextButton", { Position = Offset(pad, pad), Size = Offset(half, rowH), ZIndex = 2 }, body)
	centeredLabel(onToggle, half, { Text = "On Toggle", RowH = rowH })
	local onHold = new("TextButton", { Position = Offset(pad + half + gap, pad), Size = Offset(half, rowH), ZIndex = 2 }, body)
	centeredLabel(onHold, half, { Text = "On Hold", RowH = rowH })
	local reset = new("TextButton", { Position = Offset(pad + 1, pad + rowH + gap + 1), Size = Offset(inner - 2, rowH - 2), Radius = Metrics.Radius, Border = "Outline", BackgroundTransparency = 0 }, body)
	interactive(reset, "Element")
	addGradient(reset)
	table.insert(controls, onToggle)
	table.insert(controls, onHold)
	table.insert(controls, reset)
	local center = floor(inner / 2)
	makeIcon(reset, "reset", 14, "Text", "Element", { Position = Offset(center - 32, 5) })
	label(reset, { Text = "Reset", X = center - 12, RowH = rowH - 2, W = 50 })

	function menu.Paint(animated)
		local target = menu.Target
		if not target then return end
		local x = target.Mode == "Hold" and pad + half + gap or pad
		place(pill, "Position", Offset(x + 1, pad + 1), animated, "Knob")
	end
	onToggle.MouseButton1Click:Connect(function()
		if menu.Target then menu.Target.Mode = "Toggle"; menu.Paint(true) end
	end)
	onHold.MouseButton1Click:Connect(function()
		if menu.Target then menu.Target.Mode = "Hold"; menu.Paint(true) end
	end)
	reset.MouseButton1Click:Connect(function()
		if menu.Target then menu.Target:Set(nil) end
		self:ClosePopup()
	end)
	self.KeybindMenu = menu
end

function Window:_buildPicker()
	local pad, gap = Metrics.Pad, Metrics.Gap
	local width = 216
	local svW, svH, barW = width - pad * 3 - 12, 168, 12
	local alphaY = pad + svH + pad
	local labelY = alphaY + barW + pad
	local inputY = labelY + Metrics.Row + gap
	local frame, body, controls = self:_popupFrame(width, inputY + Metrics.InputH + pad)
	local picker = { Frame = frame, Fader = newFader(frame), Target = nil, H = 0, S = 0, V = 1, Alpha = 0, Dragging = false }

	local sv = new("Frame", { BackgroundTransparency = 0, Position = Offset(pad + 1, pad + 1), Size = Offset(svW - 2, svH - 2), Radius = Metrics.Radius, Border = "Outline" }, body)
	local white = new("Frame", { BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1), Size = Dim2(1, 0, 1, 0), Radius = Metrics.Radius }, sv)
	new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, white)
	local black = new("Frame", { BackgroundTransparency = 0, BackgroundColor3 = Color3.new(0, 0, 0), Size = Dim2(1, 0, 1, 0), Radius = Metrics.Radius }, sv)
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, black)

	local function ringKnob(parent)
		local size = Metrics.PickerKnob
		local knob = new("Frame", { Name = "Knob", BackgroundTransparency = 0, AnchorPoint = Vec2(0.5, 0.5), Size = Offset(size, size), Radius = FULL, ZIndex = 3 }, parent)
		local ring = new("UIStroke", { Thickness = 2 }, knob)
		bind(ring, "Color", "Text")
		addShadow(knob, "PickerKnob")
		return knob
	end
	local svKnob = ringKnob(sv)
	picker.SVKnob = svKnob
	-- The knob's centre travels 6px inside each edge, matching the original.
	local INSET = (Metrics.PickerKnob + 4) / 2 - 1
	local function along(scale) return round(INSET - INSET * 2 * scale) end
	local function fromPointer(position, origin, length)
		return clamp01((position - origin - INSET) / (length - INSET * 2))
	end

	local hue = new("Frame", { BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1), Position = Offset(pad * 2 + svW + 1, pad + 1), Size = Offset(barW - 2, svH - 2), Radius = Metrics.Radius, Border = "Outline" }, body)
	local keys = {}
	for index = 0, 6 do
		table.insert(keys, ColorSequenceKeypoint.new(index / 6, Color3.fromHSV((index / 6) % 1, 1, 1)))
	end
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(keys) }, hue)
	local hueKnob = ringKnob(hue)

	local alphaBar = new("Frame", { Bg = "Background", Position = Offset(pad + 1, alphaY + 1), Size = Offset(width - pad * 2 - 2, barW - 2), Radius = Metrics.Radius, Border = "Outline" }, body)
	-- A CanvasGroup is the only container whose UICorner clips its children, so the square
	-- checker cells stay inside the rounded ends.
	local alphaClip = new("CanvasGroup", { Name = "AlphaClip", BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1), Size = Dim2(1, 0, 1, 0), Radius = Metrics.Radius }, alphaBar)
	for column = 0, 48 do
		for row = 0, 2 do
			if (column + row) % 2 == 1 then
				new("Frame", { BackgroundTransparency = 0, BackgroundColor3 = RGB(190, 190, 190), Position = Offset(column * 4, row * 4), Size = Offset(4, 4) }, alphaClip)
			end
		end
	end
	local alphaFill = new("Frame", { BackgroundTransparency = 0, Size = Dim2(1, 0, 1, 0) }, alphaClip)
	new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, alphaFill)
	local alphaKnob = ringKnob(alphaBar)

	label(body, { Text = "Animations", X = pad, Y = labelY })
	local holder = new("Frame", { Position = Offset(pad, inputY), Size = Offset(width - pad * 2, Metrics.InputH) }, body)
	for _, control in { sv, hue, alphaBar, holder } do table.insert(controls, control) end

	local function paint()
		local color = Color3.fromHSV(picker.H, picker.S, picker.V)
		local pure = Color3.fromHSV(picker.H, 1, 1)
		sv.BackgroundColor3 = pure
		svKnob.BackgroundColor3 = color
		svKnob.Position = Dim2(picker.S, along(picker.S), 1 - picker.V, along(1 - picker.V))
		hueKnob.Position = Dim2(0.5, 0, picker.H, along(picker.H))
		hueKnob.BackgroundColor3 = pure
		alphaFill.BackgroundColor3 = color
		alphaKnob.Position = Dim2(picker.Alpha, along(picker.Alpha), 0.5, 0)
		alphaKnob.BackgroundColor3 = color
	end

	local function commit()
		paint()
		if picker.Target then picker.Target:Set(Color3.fromHSV(picker.H, picker.S, picker.V), picker.Alpha) end
	end

	function picker.Sync()
		local target = picker.Target
		if not target then return end
		local h, s, v = target.Value:ToHSV()
		if s > 0 and v > 0 then picker.H = h end
		picker.S, picker.V, picker.Alpha = s, v, target.Alpha or 0
		paint()
		if picker.Animation then picker.Animation:Set(target.Animation or "None", true) end
	end

	-- Each hit area overhangs its control so knobs resting on an edge can still be grabbed.
	local function dragArea(area, knob, update)
		local hit = new("TextButton", { Position = Offset(-6, -6), Size = Dim2(1, 12, 1, 12), ZIndex = 5 }, area)
		hit.InputBegan:Connect(function(input)
			if not isClick(input) then return end
			picker.Dragging = true
			update(mousePos())
			beginDrag(update, function() picker.Dragging = false end)
		end)
	end
	dragArea(sv, svKnob, function(point)
		picker.S = fromPointer(point.X, sv.AbsolutePosition.X, sv.AbsoluteSize.X)
		picker.V = 1 - fromPointer(point.Y, sv.AbsolutePosition.Y, sv.AbsoluteSize.Y)
		commit()
	end)
	dragArea(hue, hueKnob, function(point)
		picker.H = math.min(fromPointer(point.Y, hue.AbsolutePosition.Y, hue.AbsoluteSize.Y), 0.9999)
		commit()
	end)
	dragArea(alphaBar, alphaKnob, function(point)
		picker.Alpha = fromPointer(point.X, alphaBar.AbsolutePosition.X, alphaBar.AbsoluteSize.X)
		commit()
	end)

	self.Picker = picker
	picker.Animation = buildDropdown(self, holder, {
		Options = { "None", "Rainbow", "Pulse" }, Default = "None", MaxRows = 3,
		Callback = function(value)
			if picker.Target then picker.Target.Animation = value end
		end,
	})
	picker.OnClose = function() picker.Animation:Toggle(false) end
end

local function shortText(value, limit)
	local text = tostring(value)
	return #text > limit and string.sub(text, 1, limit - 3) .. "..." or text
end

local function configText(object, value)
	if object.Swatch then return "#" .. value[1]:ToHex() end
	if object.Chip then
		if not value[1] then return "Unbound" end
		return value[1].Name .. (value[2] == "Hold" and " (Hold)" or "")
	end
	if object.Format and value ~= nil then return object.Format(value) end
	if type(value) == "boolean" then return value and "On" or "Off" end
	if type(value) == "table" then return #value > 0 and table.concat(value, ", ") or "None" end
	if value == nil or value == "" then return "None" end
	return tostring(value)
end

local function touchOnly()
	return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

function Window:_buildPane()
	local frame = new("TextButton", { Name = "Pane", Bg = "Tab", Size = Dim2(1, 0, 1, 0), Radius = Metrics.WindowRadius, Visible = false, ZIndex = 6 }, self.Content)
	new("Frame", { Bg = "Tab", Size = Dim2(0, 12, 1, 0) }, frame)
	local pane = { Frame = frame }
	pane.Top = new("Frame", { Size = Dim2(1, 0, 0, 0), ZIndex = 2 }, frame)
	pane.Scroll = new("ScrollingFrame", {
		CanvasSize = Offset(0, 0), ScrollBarThickness = 2, ScrollingDirection = Enum.ScrollingDirection.Y,
		ClipsDescendants = true, ElasticBehavior = Enum.ElasticBehavior.WhenScrollable,
	}, frame)
	bind(pane.Scroll, "ScrollBarImageColor3", "Outline")
	function pane.Render() end
	function pane.Layout(topH)
		local bottom = 1
		if UserInputService.OnScreenKeyboardVisible then
			local edge = frame.AbsolutePosition.Y + frame.AbsoluteSize.Y
			bottom = math.clamp(edge - UserInputService.OnScreenKeyboardPosition.Y, 1, math.max(1, self.Height - topH - 60))
		end
		pane.Top.Size = Dim2(1, 0, 0, topH)
		pane.Scroll.Position = Offset(0, topH)
		pane.Scroll.Size = Dim2(1, -2, 1, -(topH + bottom))
	end
	function pane.Clear()
		for _, child in pane.Scroll:GetChildren() do child:Destroy() end
	end
	return pane
end

function Window:OpenPane(pane)
	if self.ActivePane == pane then return end
	self:ClosePane()
	self:CloseFloating()
	self.ActivePane = pane
	pane.Frame.Visible = true
	self.Pages.Visible = false
	pane.Render()
	pane.Top.Position, pane.Scroll.CanvasPosition = Offset(0, 8), Vec2(0, 0)
	animate(pane.Top, "Position", Offset(0, 0), "Soft")
end

function Window:ClosePane()
	local pane = self.ActivePane
	if not pane then return end
	self.ActivePane = nil
	pane.Frame.Visible = false
	self.Pages.Visible = true
	self.Veil.BackgroundTransparency = 0
	animate(self.Veil, "BackgroundTransparency", 1, "Soft")
	if pane.OnClose then pane.OnClose() end
end

local function paneCard(parent, x, y, width, icon, title, detail)
	makeIcon(parent, icon, 16, "InactiveText", "Tab", { Position = Offset(x, y) })
	local side = detail and floor(width * 0.4) or 0
	label(parent, { Fg = "InactiveText", Text = title, X = x + 27, Y = y, W = width - 27 - side, Truncate = Enum.TextTruncate.AtEnd })
	if detail then
		local text = label(parent, { Fg = "InactiveText", Text = detail, TextSize = 11, X = x + width - side, Y = y, W = side - 2, Truncate = Enum.TextTruncate.AtEnd })
		text.TextXAlignment = Enum.TextXAlignment.Right
	end
	return new("Frame", {
		Bg = "Inline", Position = Offset(x + 1, y + Metrics.HeaderH + 1), Size = Offset(width - 2, 0), Radius = Metrics.CardRadius, Border = "Outline",
	}, parent)
end

local function paneButton(parent, text, accent)
	local height = touchOnly() and 34 or Metrics.ButtonH
	local button = new("TextButton", { Size = Offset(60, height - 2), Radius = Metrics.Radius, Border = "Outline", BackgroundTransparency = 0 }, parent)
	if accent then bind(button, "BackgroundColor3", "Accent") else interactive(button, "Element", "HoveredElement", "Inline") end
	addGradient(button)
	centeredLabel(button, 60, { Text = text, TextSize = 13, RowH = height - 2, Fg = accent and function()
		local color = Current.Accent
		return color.R * 0.299 + color.G * 0.587 + color.B * 0.114 > 0.62 and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
	end or "Text" })
	return button
end

function Window:CreatePane()
	return self:_buildPane()
end

function Window:GetKit()
	return {
		New = new, Bind = bind, Label = label, CenteredLabel = centeredLabel, Button = paneButton,
		Icon = function(parent, name, ...) return makeIcon(parent, pickIcon(name), ...) end,
		Card = function(parent, x, y, width, icon, ...) return paneCard(parent, x, y, width, pickIcon(icon), ...) end,
		Gradient = addGradient, Interactive = interactive, Animate = animate, Touch = touchOnly, Metrics = Metrics,
		Theme = function() return Current end,
	}
end

function Window:_itemValue(item)
	local object = self.FlagOwners[item]
	if not object or item.Kind == "Textbox" or item.Kind == "Button" then return nil end
	local ok, text = pcall(function()
		if object.Swatch then return object.Value end
		if object.Chip then return keyName(object.Key) end
		if object.Multi then
			local count, last = 0, nil
			for option, enabled in object.Value do
				if enabled then count, last = count + 1, option end
			end
			return count == 0 and "None" or count == 1 and tostring(last) or count .. " selected"
		end
		return configText(object, object.Value)
	end)
	return ok and text or nil
end

function Window:_buildSearch()
	local pane = self:_buildPane()
	local touch = touchOnly()
	local fieldH = touch and 36 or 30
	local topH = Metrics.Pad + fieldH + Metrics.Pad
	local field = new("Frame", { Bg = "Element", Position = Offset(Metrics.Pad + 1, Metrics.Pad + 1), Size = Dim2(1, -Metrics.Pad * 2 - 2, 0, fieldH - 2), Radius = Metrics.Radius, Border = "Outline" }, pane.Top)
	addGradient(field)
	makeIcon(field, "search", 14, "InactiveText", "Element", { Position = Offset(9, floor((fieldH - 16) / 2)) })
	local box = new("TextBox", {
		Fg = "Text", PlaceholderText = "Search", TextSize = 13, ClearTextOnFocus = false, ClipsDescendants = true,
		Position = Offset(32, 0), Size = Dim2(1, -32 - fieldH, 1, 0), TextYAlignment = Enum.TextYAlignment.Center,
	}, field)
	bind(box, "PlaceholderColor3", "InactiveText")
	local clear = new("TextButton", { AnchorPoint = Vec2(1, 0), Position = Dim2(1, 0, 0, 0), Size = Offset(fieldH, fieldH - 2) }, field)
	local clearHover = false
	local clearIcon = makeIcon(clear, "cross", 10, function() return clearHover and Current.Text or Current.InactiveText end, "Element", { Position = Offset(floor((fieldH - 10) / 2), floor((fieldH - 12) / 2)) })
	hoverable(clear, function() clearHover = true; clearIcon.Update() end, function() clearHover = false; clearIcon.Update() end)
	local empty = new("TextLabel", {
		Fg = "InactiveText", Text = "", TextSize = 13, Position = Offset(Metrics.Pad, topH + 28), Size = Dim2(1, -Metrics.Pad * 2, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Visible = false,
	}, pane.Frame)
	local search = { Pane = pane, Overlay = pane.Frame, Open = false, Dirty = false, Box = box, Order = {}, Selected = 0 }

	local function goTo(entry)
		self:CloseSearch()
		local section = entry.Section or entry
		self:SelectTab(section.Tab)
		local item = entry.Section and entry.Visible and entry or nil
		section.Column:ScrollTo(section.Y + (item and section.HeaderH + item.Y or 0) - 40)
		if item then
			local flash = new("Frame", {
				Bg = "Accent", BackgroundTransparency = 0.7, Position = Offset(-6, -3), Size = Dim2(1, 12, 1, 6), Radius = Metrics.Radius, ZIndex = 0,
			}, item.Frame)
			task.delay(0.2, function()
				animate(flash, "BackgroundTransparency", 1, "Soft", { Done = function() flash:Destroy() end })
			end)
		end
	end

	local function selectRow(index, scroll)
		local previous, row = search.Order[search.Selected], search.Order[index]
		if previous then previous.Back.Visible = false end
		search.Selected = row and index or 0
		if not row then return end
		row.Back.Visible = true
		if scroll then
			local view = pane.Scroll.AbsoluteSize.Y
			local y = pane.Scroll.CanvasPosition.Y
			pane.Scroll.CanvasPosition = Vec2(0, math.clamp(y, math.max(0, row.Y + 34 - view), math.max(0, row.Y - 34)))
		end
	end

	local function collect(query)
		local groups = {}
		if query == "" then
			for _, tab in self.Tabs do
				local group = { Icon = tab.IconName, Title = tab.Name, Rows = {} }
				for _, section in self.Sections do
					if section.Tab == tab then table.insert(group.Rows, { Name = section.Name, Entry = section }) end
				end
				if #group.Rows > 0 then table.insert(groups, group) end
			end
			return groups
		end
		local words, owned = {}, {}
		for word in query:gmatch("%S+") do table.insert(words, word) end
		local function matches(text)
			for _, word in words do
				if not text:find(word, 1, true) then return false end
			end
			return true
		end
		for _, item in self.Index do
			local list = owned[item.Section]
			if not list then list = {}; owned[item.Section] = list end
			table.insert(list, item)
		end
		for order, section in self.Sections do
			local sectionName = string.lower(section.Name or "")
			local path = string.lower(section.Tab.Name or "") .. " " .. sectionName .. " "
			local group = { Icon = section.IconName, Title = section.Name, Detail = section.Tab.Name, Rows = {}, Order = order, Rank = matches(sectionName) and 2 or 5 }
			for _, item in owned[section] or {} do
				local name = string.lower(item.Name)
				if matches(path .. name) then
					local at = name:find(query, 1, true)
					local rank = name == query and 1 or at == 1 and 2 or at and 3 or matches(name) and 4 or 5
					group.Rank = math.min(group.Rank, rank)
					table.insert(group.Rows, { Name = item.Name, Entry = item, Value = self:_itemValue(item), Rank = rank, Order = #group.Rows })
				end
			end
			if #group.Rows == 0 and matches(path) then table.insert(group.Rows, { Name = section.Name, Entry = section, Rank = 5, Order = 0 }) end
			if #group.Rows > 0 then
				table.sort(group.Rows, function(a, b)
					if a.Rank == b.Rank then return a.Order < b.Order end
					return a.Rank < b.Rank
				end)
				table.insert(groups, group)
			end
		end
		table.sort(groups, function(a, b)
			if a.Rank == b.Rank then return a.Order < b.Order end
			return a.Rank < b.Rank
		end)
		return groups
	end

	local function sync()
		search.Dirty = false
		if not search.Open then return end
		pane.Clear()
		pane.Layout(topH)
		local query = string.lower(box.Text):match("^%s*(.-)%s*$")
		local groups = collect(query)
		local rowH = touch and 32 or 22
		local pad = touch and 4 or 7
		local width, heights, left = self.ColumnW, { 0, 0 }, 60
		search.Order, search.Selected = {}, 0
		for _, group in groups do
			if left <= 0 then break end
			local side = heights[2] < heights[1] and 2 or 1
			local x, y = Metrics.Pad + (side - 1) * (width + Metrics.Pad), heights[side]
			local count = math.min(#group.Rows, left)
			left -= count
			local card = paneCard(pane.Scroll, x, y, width, group.Icon, group.Title, group.Detail)
			local height = count * rowH + pad * 2
			card.Size = Offset(width - 2, height - 2)
			for index = 1, count do
				local data = group.Rows[index]
				local hit = new("TextButton", { Position = Offset(4, pad - 1 + (index - 1) * rowH), Size = Dim2(1, -8, 0, rowH) }, card)
				local row = { Entry = data.Entry, Y = y + Metrics.HeaderH + pad + (index - 1) * rowH }
				row.Back = new("Frame", { Bg = "HoveredElement", Size = Dim2(1, 0, 1, 0), Radius = Metrics.Radius, Visible = false }, hit)
				local value, side2 = data.Value, 5
				if typeof(value) == "Color3" then
					new("Frame", { BackgroundColor3 = value, BackgroundTransparency = 0, AnchorPoint = Vec2(1, 0), Position = Dim2(1, -6, 0, floor((rowH - 12) / 2)), Size = Offset(12, 12), Radius = Metrics.Radius, Border = "Outline" }, hit)
					side2 = 26
				elseif value then
					side2 = floor(width * 0.36)
					local text = label(hit, { Fg = "InactiveText", Text = value, TextSize = 12, RowH = rowH, X = width - 10 - side2, W = side2 - 6, Truncate = Enum.TextTruncate.AtEnd })
					text.TextXAlignment = Enum.TextXAlignment.Right
				end
				label(hit, { Text = data.Name, X = 5, RowH = rowH, Right = side2 + 4, Truncate = Enum.TextTruncate.AtEnd })
				table.insert(search.Order, row)
				local position = #search.Order
				hit.MouseMoved:Connect(function()
					if search.Open and search.Selected ~= position and not touch then selectRow(position, false) end
				end)
				hit.MouseButton1Click:Connect(function()
					if search.Open then goTo(row.Entry) end
				end)
			end
			heights[side] = y + Metrics.HeaderH + height + Metrics.SectionGap
		end
		pane.Scroll.CanvasSize = Offset(0, math.max(heights[1], heights[2]))
		pane.Scroll.CanvasPosition = Vec2(0, 0)
		empty.Visible = #search.Order == 0
		setText(empty, ('Nothing found for "%s"'):format(shortText(box.Text, 40)))
		if query ~= "" and not touch then selectRow(1, false) end
	end
	pane.Render = sync
	pane.OnClose = function()
		search.Open = false
		if box:IsFocused() then box:ReleaseFocus() end
		pane.Clear()
		search.Order, search.Selected = {}, 0
	end

	clear.MouseButton1Click:Connect(function()
		if box.Text == "" then self:CloseSearch() return end
		box.Text = ""
		box:CaptureFocus()
	end)
	local stroke = field:FindFirstChildOfClass("UIStroke")
	bind(stroke, "Color", function() return box:IsFocused() and Current.Accent or Current.Outline end)
	box.Focused:Connect(function() animate(stroke, "Color", Current.Accent, "Fast") end)
	box:GetPropertyChangedSignal("Text"):Connect(function() search.Dirty = search.Open end)
	table.insert(self.Connections, UserInputService:GetPropertyChangedSignal("OnScreenKeyboardVisible"):Connect(function()
		if search.Open then pane.Layout(topH) end
	end))
	table.insert(self.Connections, UserInputService.InputBegan:Connect(function(input)
		if not search.Open or not self.Visible then return end
		local key = input.KeyCode
		if key == Enum.KeyCode.Escape then self:CloseSearch() return end
		if key ~= Enum.KeyCode.Down and key ~= Enum.KeyCode.Up then return end
		if search.Dirty then sync() end
		local total = #search.Order
		if total > 0 then
			local step = key == Enum.KeyCode.Down and 1 or -1
			selectRow(search.Selected == 0 and (step == 1 and 1 or total) or (search.Selected - 1 + step) % total + 1, true)
		end
	end))
	box.FocusLost:Connect(function(enterPressed)
		animate(stroke, "Color", Current.Outline, "Fast")
		if not search.Open then return end
		if UserInputService:IsKeyDown(Enum.KeyCode.Escape) then
			self:CloseSearch()
		elseif enterPressed and not touch then
			if search.Dirty then sync() end
			local selected = search.Order[search.Selected]
			if selected then goTo(selected.Entry) else box:CaptureFocus() end
		end
	end)
	search.Sync = sync
	self.Search = search
end

function Window:OpenSearch()
	local search = self.Search
	if search.Open then search.Box:CaptureFocus() return end
	self:ClosePane()
	search.Box.Text = ""
	search.Open = true
	self:OpenPane(search.Pane)
	search.Box:CaptureFocus()
end

function Window:CloseSearch()
	if self.Search.Open then self:ClosePane() end
end

function Window:SetVisible(visible)
	if self.Visible == visible then return end
	self.Visible = visible
	if visible and self.Quiet then
		self.Quiet = false
		if self.OverlaysReady then self:_fadeInOverlays() end
	end
	self:CloseFloating()
	if not visible and self.Search and self.Search.Open then self:CloseSearch() end
	self.ModalButton.Visible = visible
	self:_setCursor(visible)
	if not self.Scale.Parent then
		if not visible then self.Scale.Scale = 1 end
		self.Scale.Parent = self.Holder
	end
	if visible then
		animate(self.Scale, "Scale", 1, "Smooth", {
			-- A UIScale is removed once idle so text is never resampled at rest.
			Done = function()
				if self.Visible then self.Scale.Parent = nil end
			end,
		})
		self.Fader:Show()
	else
		animate(self.Scale, "Scale", 0.97, "Fast")
		self.Fader:Hide()
	end
end

function Window:_setCursor(visible)
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then return end
	local bindName = "BlossomCursor" .. tostring(self.Screen)
	pcall(function() RunService:UnbindFromRenderStep(bindName) end)
	if not visible then
		if self.SavedMouseIcon ~= nil then
			pcall(function() UserInputService.MouseIconEnabled = self.SavedMouseIcon end)
			self.SavedMouseIcon = nil
		end
		return
	end
	if self.SavedMouseIcon == nil then self.SavedMouseIcon = UserInputService.MouseIconEnabled end
	RunService:BindToRenderStep(bindName, Enum.RenderPriority.Last.Value, function()
		UserInputService.MouseIconEnabled = true
	end)
end

function Window:Toggle()
	self:SetVisible(not self.Visible)
end

local ConfigMemory = {}

local function hasFileApi()
	return typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
end

local function ensureFolder(path)
	if typeof(isfolder) ~= "function" or typeof(makefolder) ~= "function" then return end
	local built = ""
	for part in string.gmatch(path, "[^/\\]+") do
		built = built == "" and part or built .. "/" .. part
		if not isfolder(built) then makefolder(built) end
	end
end

function Window:_configPath(name)
	return self.ConfigFolder .. "/" .. name .. ".json"
end

local MenuKeyFlag = "BlossomMenuKey"
local OverlayFlags = { Watermark = "BlossomWatermark", Hotkeys = "BlossomHotkeyList" }

local function withoutPersonalFlags(json)
	local ok, data = pcall(HttpService.JSONDecode, HttpService, json)
	if not ok or type(data) ~= "table" then return json end
	data[MenuKeyFlag] = nil
	for _, flag in OverlayFlags do data[flag] = nil end
	return HttpService:JSONEncode(data)
end

function Window:_serialize()
	local data = {}
	for flag, object in self.Flags do
		if flag == OverlayFlags.Hotkeys and not self.OverlayChosen.Hotkeys then continue end
		local value = object.Value
		if object.Swatch then
			value = { Color = object.Value:ToHex(), Alpha = object.Alpha }
		elseif object.Chip then
			value = { Key = object.Key and object.Key.Name or false, Mode = object.Mode }
		elseif object.Multi then
			local list = {}
			for option, enabled in object.Value do
				if enabled then table.insert(list, option) end
			end
			value = list
		end
		if value ~= nil then data[flag] = value end
	end
	return HttpService:JSONEncode(data)
end

local function configValue(object, saved, current)
	local kind = object.Item and object.Item.Kind
	if object.Swatch then
		if current then return { object.Value, object.Alpha } end
		assert(saved.Alpha == nil or type(saved.Alpha) == "number", "Invalid color alpha")
		return { Color3.fromHex(saved.Color), saved.Alpha or object.Alpha }
	elseif object.Chip then
		if current then return { object.Key or false, object.Mode } end
		local key
		if saved.Key then
			local ok, found = pcall(function()
				return string.find(saved.Key, "MouseButton", 1, true) and Enum.UserInputType[saved.Key] or Enum.KeyCode[saved.Key]
			end)
			key = ok and found
		end
		return { key or false, saved.Mode or object.Mode }
	elseif object.Multi then
		local selected = {}
		if current then
			for option, enabled in object.Value do
				if enabled then table.insert(selected, option) end
			end
		else
			for _, option in saved do
				assert(type(option) == "string" or type(option) == "number", "Invalid selection")
				if not table.find(selected, option) then table.insert(selected, option) end
			end
		end
		table.sort(selected, function(a, b)
			if type(a) ~= type(b) then return type(a) < type(b) end
			return a < b
		end)
		return selected
	elseif current then
		return object.Value
	elseif object.Normalize then
		return object.Normalize(saved)
	elseif kind == "Range Slider" then
		return { math.min(saved[1], saved[2]), math.max(saved[1], saved[2]) }
	elseif kind == "Toggle" then
		return saved == true
	end
	assert(type(saved) ~= "table", "Invalid setting value")
	return saved
end

local function sameConfigValue(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	if #a ~= #b then return false end
	for i, value in a do
		if b[i] ~= value then return false end
	end
	return true
end

function Window:_configRows(json)
	local data = HttpService:JSONDecode(json)
	assert(type(data) == "table", "Invalid config")
	local rows = {}
	for flag, saved in data do
		local object = self.Flags[flag]
		if object then
			local before = configValue(object, nil, true)
			local after = configValue(object, saved, false)
			table.insert(rows, { Flag = flag, Object = object, Before = before, After = after, Changed = not sameConfigValue(before, after) })
		end
	end
	table.sort(rows, function(a, b) return tostring(a.Flag) < tostring(b.Flag) end)
	return rows
end

local function setConfigValue(object, value)
	if object.Swatch then
		object:Set(value[1], value[2])
	elseif object.Chip then
		object.Mode = value[2]
		object:Set(value[1] or nil)
	else
		local before = object.Value
		local kind = object.Item and object.Item.Kind
		object:Set(value)
		if (kind == "Toggle" or kind == "Slider") and object.Value == before then fire(object.Callback, object.Value) end
	end
end

local function wrapLines(text, width, count)
	local lines, line = {}, ""
	for word in string.gmatch(text or "", "%S+") do
		if line == "" then
			line = word
		elseif #line + 1 + #word <= width then
			line ..= " " .. word
		else
			table.insert(lines, line)
			line = word
		end
	end
	if line ~= "" then table.insert(lines, line) end
	if #lines > count then
		lines[count] = string.sub(lines[count], 1, width - 3) .. "..."
	end
	local result = {}
	for index = 1, count do result[index] = lines[index] or "" end
	return result
end

local function diffText(object, before, after)
	if not object.Multi then return configText(object, before), configText(object, after) end
	if #before + #after <= 4 or #before == 0 or #after == 0 then return configText(object, before), configText(object, after) end
	local added, removed = {}, {}
	for _, option in after do
		if not table.find(before, option) then table.insert(added, "+" .. tostring(option)) end
	end
	for _, option in before do
		if not table.find(after, option) then table.insert(removed, "-" .. tostring(option)) end
	end
	table.move(removed, 1, #removed, #added + 1, added)
	return #before .. " selected", table.concat(added, ", ")
end

local function ownedName(name, suffix)
	local lowered = string.lower(suffix)
	for word in string.gmatch(string.lower(name), "%w+") do
		if #word > 2 and string.find(lowered, word, 1, true) then return suffix end
	end
	return name .. " " .. suffix
end

function Window:_previewConfig(json, name)
	local ok, rows = pcall(self._configRows, self, json)
	if not ok then self:NotifyError("Could not preview this config."); return end
	local groups, byKey, changes = {}, {}, 0
	for _, row in rows do
		if not row.Changed then continue end
		changes += 1
		local object = row.Object
		local item = object.Item or object.Owner
		local section = item and item.Section
		local key = section or "Other"
		local group = byKey[key]
		if not group then
			group = { Title = section and section.Name or "Other", Detail = section and section.Tab.Name, Icon = section and section.IconName or "cube", Order = section and table.find(self.Sections, section) or math.huge, Rows = {} }
			byKey[key] = group
			table.insert(groups, group)
		end
		local title = item and item.Name or object.Name or row.Flag
		if not object.Item and object.Suffix and item and item.Name then
			title = ownedName(item.Name, object.Suffix)
		end
		local before, after = diffText(object, row.Before, row.After)
		table.insert(group.Rows, { Name = tostring(title), Before = before, After = after, Object = object, Row = row, Order = (item and section and table.find(section.Items, item) or 0) + (object.Item and 0 or 0.5) })
	end
	table.sort(groups, function(a, b) return a.Order < b.Order end)
	for _, group in groups do
		table.sort(group.Rows, function(a, b)
			if a.Order == b.Order then return a.Name < b.Name end
			return a.Order < b.Order
		end)
	end

	local pane = self.PreviewPane
	if not pane then
		pane = self:_buildPane()
		self.PreviewPane = pane
	end
	self:ClosePane()
	local touch = touchOnly()
	local buttonH = touch and 34 or Metrics.ButtonH
	local topH = Metrics.Pad + buttonH + Metrics.Pad + (changes > 0 and 18 or 0)
	pane.OnClose = function()
		pane.Clear()
		for _, child in pane.Top:GetChildren() do child:Destroy() end
	end
	for _, child in pane.Top:GetChildren() do child:Destroy() end
	local right = Metrics.Pad + 1
	if changes > 0 then
		local load = paneButton(pane.Top, "Load", true)
		load.AnchorPoint, load.Position = Vec2(1, 0), Dim2(1, -right, 0, Metrics.Pad + 1)
		load.MouseButton1Click:Connect(function()
			self:ClosePane()
			if self:_applyConfig(json, name) then self:_notifyLoaded(name) else self:NotifyError("Could not load this config.") end
		end)
		right += 60 + Metrics.Gap + 2
	end
	local back = paneButton(pane.Top, changes > 0 and "Cancel" or "Back")
	back.AnchorPoint, back.Position = Vec2(1, 0), Dim2(1, -right, 0, Metrics.Pad + 1)
	back.MouseButton1Click:Connect(function() self:ClosePane() end)
	right += 60 + Metrics.Pad
	local title = new("TextLabel", {
		Fg = "Text", Text = name, TextSize = 15, Weight = Enum.FontWeight.SemiBold, TextTruncate = Enum.TextTruncate.AtEnd,
		Position = Offset(Metrics.Pad, Metrics.Pad - 1), Size = Dim2(1, -Metrics.Pad - right, 0, 17),
	}, pane.Top)
	title.TextYAlignment = Enum.TextYAlignment.Center
	label(pane.Top, { Fg = "InactiveText", Text = changes == 0 and "Same as your current settings" or changes .. (changes == 1 and " setting changes" or " settings change"), TextSize = 12, X = Metrics.Pad, Y = Metrics.Pad + 15, RowH = 14, Right = right, Truncate = Enum.TextTruncate.AtEnd })

	if changes > 0 then
		local width = self.Width - Metrics.ContentX - Metrics.Pad * 2
		local valueW = floor(width * 0.28)
		local x = Metrics.Pad * 2 + width - 2 - valueW * 2 - Metrics.Pad * 2
		label(pane.Top, { Fg = "InactiveText", Text = "Now", TextSize = 11, X = x, Y = topH - 18, RowH = 14, W = valueW - 10 })
		label(pane.Top, { Fg = "InactiveText", Text = "After", TextSize = 11, X = x + valueW, Y = topH - 18, RowH = 14, W = valueW - 10 })
	end

	function pane.Render()
		pane.Clear()
		pane.Layout(topH)
		local rowH = touch and 28 or 22
		local pad = 6
		local width = self.Width - Metrics.ContentX - Metrics.Pad * 2
		local valueW = floor(width * 0.28)
		local nameW = width - 2 - valueW * 2 - Metrics.Pad * 2
		local y = 0
		for _, group in groups do
			local card = paneCard(pane.Scroll, Metrics.Pad, y, width, group.Icon, group.Title, group.Detail)
			local height = pad
			for index, data in group.Rows do
				if index > 1 then new("Frame", { Bg = "Outline", BackgroundTransparency = 0.5, Position = Offset(0, height), Size = Dim2(1, 0, 0, 1) }, card) end
				local top = height + (index > 1 and 1 or 0)
				local perLine = math.max(8, floor((valueW - 12) / 6.2))
				local lines = wrapLines(data.After, perLine, 4)
				local count = 1
				while count < 4 and lines[count + 1] ~= "" do count += 1 end
				label(card, { Text = data.Name, X = Metrics.Pad - 1, Y = top, RowH = rowH, W = nameW - 8, Truncate = Enum.TextTruncate.AtEnd })
				local function cell(x, text, fg, color, line)
					local inset = color and 18 or 0
					if color then
						new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0, Position = Offset(x, top + floor((rowH - 12) / 2)), Size = Offset(12, 12), Radius = Metrics.Radius, Border = "Outline" }, card)
					end
					label(card, { Fg = fg, Text = text, X = x + inset, Y = top + (line or 0) * 15, RowH = rowH, W = valueW - 10 - inset, Truncate = Enum.TextTruncate.AtEnd })
				end
				local swatch = data.Object.Swatch
				cell(Metrics.Pad + nameW, data.Before, "InactiveText", swatch and data.Row.Before[1])
				for line = 1, count do
					cell(Metrics.Pad + nameW + valueW, lines[line], "Text", line == 1 and swatch and data.Row.After[1] or nil, line - 1)
				end
				height = top + rowH + (count - 1) * 15
			end
			height += pad
			card.Size = Offset(width - 2, height)
			y += Metrics.HeaderH + height + 2 + Metrics.SectionGap
		end
		pane.Scroll.CanvasSize = Offset(0, y)
	end
	self:OpenPane(pane)
end

function Window:ListConfigs()
	local names = {}
	if hasFileApi() and typeof(listfiles) == "function" and typeof(isfolder) == "function" then
		pcall(function()
			if not isfolder(self.ConfigFolder) then return end
			for _, path in listfiles(self.ConfigFolder) do
				local name = string.match(path, "([^/\\]+)%.json$")
				if name then table.insert(names, name) end
			end
		end)
	else
		local prefix = self.ConfigFolder .. "/"
		for key in ConfigMemory do
			if string.sub(key, 1, #prefix) == prefix then table.insert(names, string.sub(key, #prefix + 1)) end
		end
	end
	table.sort(names)
	return names
end

function Window:_writeConfig(name, json)
	if hasFileApi() then
		ensureFolder(self.ConfigFolder)
		writefile(self:_configPath(name), json)
	else
		ConfigMemory[self.ConfigFolder .. "/" .. name] = json
	end
end

function Window:SaveConfig(name)
	self:_writeConfig(name, self:_serialize())
end

function Window:_applyConfig(json, name)
	if self.LoadingConfig then return false end
	local ok, rows = pcall(self._configRows, self, json)
	if not ok then return false end
	local undo = {}
	self.LoadingConfig = true
	for _, row in rows do
		if row.Changed then table.insert(undo, row) end
		local applied, err = pcall(setConfigValue, row.Object, row.After)
		if not applied then
			for i = #undo, 1, -1 do pcall(setConfigValue, undo[i].Object, undo[i].Before) end
			self.LoadingConfig = false
			warn("[Blossom] config " .. tostring(name) .. ": " .. tostring(err))
			return false
		end
	end
	self.LoadingConfig = false
	self.LastLoadChanged = #undo > 0
	if self.LastLoadChanged then self.ConfigUndo = undo end
	return true
end

function Window:UndoConfigLoad()
	local undo = self.ConfigUndo
	if not undo or self.LoadingConfig then return false end
	self.LoadingConfig = true
	while #undo > 0 do
		local row = undo[#undo]
		if not pcall(setConfigValue, row.Object, row.Before) then
			self.LoadingConfig = false
			return false
		end
		table.remove(undo)
	end
	self.ConfigUndo = nil
	self.LoadingConfig = false
	return true
end

function Window:_notifyLoaded(name)
	local undo = self.LastLoadChanged and self.ConfigUndo
	self:Notify({ Text = ('Loaded "%s".'):format(name), Action = undo and "Undo", OnAction = function()
		if self.ConfigUndo ~= undo then return end
		if self:UndoConfigLoad() then self:Notify("Config load undone.") else self:NotifyError("Could not undo this load.") end
	end })
end

function Window:_readConfig(name)
	local json
	if hasFileApi() then
		local ok, result = pcall(function() return isfile(self:_configPath(name)) and readfile(self:_configPath(name)) or nil end)
		json = ok and result or nil
	else
		json = ConfigMemory[self.ConfigFolder .. "/" .. name]
	end
	return json
end

function Window:LoadConfig(name)
	local json = self:_readConfig(name)
	return json ~= nil and self:_applyConfig(json, name)
end

local CloudDefaultUrl = "https://nobulem-configs.fazelsa3.workers.dev"

local function cloudSender()
	local candidates = {
		typeof(syn) == "table" and syn.request or nil,
		typeof(http) == "table" and http.request or nil,
		http_request, request,
		typeof(fluxus) == "table" and fluxus.request or nil,
	}
	for index = 1, 5 do
		if typeof(candidates[index]) == "function" then return candidates[index] end
	end
	return nil
end

local function cloudKey()
	local env = typeof(getgenv) == "function" and getgenv() or {}
	local key = env.script_key or rawget(_G, "script_key")
	if typeof(key) ~= "string" then return nil end
	key = (string.gsub(key, "%s", ""))
	return key ~= "" and key or nil
end

local function urlEncode(text)
	return (string.gsub(tostring(text), "[^%w%-_%.~]", function(char) return string.format("%%%02X", string.byte(char)) end))
end

local function validCloudName(name)
	return typeof(name) == "string" and #name >= 1 and #name <= 40 and string.match(name, "^[%w _%.%-%(%)]+$") ~= nil
end

function Window:_cloudUrl()
	local env = typeof(getgenv) == "function" and getgenv() or {}
	local url = self.CloudUrl or env.NobulemCloudUrl or CloudDefaultUrl
	if typeof(url) ~= "string" or url == "" then return nil end
	return (string.gsub(url, "/+$", ""))
end

function Window:CloudAvailable()
	return self:_cloudUrl() ~= nil and cloudKey() ~= nil and cloudSender() ~= nil
end

function Window:_cloud(method, path, body)
	local base, key, send = self:_cloudUrl(), cloudKey(), cloudSender()
	if not base then return false, "Cloud configs aren't set up." end
	if not key then return false, "Cloud configs need a key." end
	if not send then return false, "Your executor can't send web requests." end
	local ok, response = pcall(send, {
		Url = base .. path, Method = method, Body = body,
		Headers = { ["Content-Type"] = "application/json", ["X-Nobulem-Key"] = key },
	})
	if not ok or typeof(response) ~= "table" then return false, "Couldn't reach the config server." end
	local decoded
	pcall(function() decoded = HttpService:JSONDecode(response.Body) end)
	local status = tonumber(response.StatusCode) or 0
	if status < 200 or status >= 300 or typeof(decoded) ~= "table" or decoded.ok ~= true then
		return false, typeof(decoded) == "table" and typeof(decoded.error) == "string" and decoded.error or ("The config server answered with " .. status .. ".")
	end
	return true, decoded
end

function Window:_cloudScope()
	return "?scope=" .. urlEncode(self.ConfigFolder)
end

function Window:CloudList()
	local ok, result = self:_cloud("GET", "/configs" .. self:_cloudScope())
	if not ok then return false, result end
	local names = {}
	for _, entry in typeof(result.configs) == "table" and result.configs or {} do
		if typeof(entry) == "table" and typeof(entry.name) == "string" then table.insert(names, entry.name) end
	end
	return true, names
end

function Window:CloudSave(name)
	if not validCloudName(name) then return false, "Config names can use letters, numbers, spaces and _ . - ( ) up to 40 characters." end
	return self:_cloud("PUT", "/configs/" .. urlEncode(name) .. self:_cloudScope(), self:_serialize())
end

function Window:CloudFetch(name)
	local ok, result = self:_cloud("GET", "/configs/" .. urlEncode(name) .. self:_cloudScope())
	if not ok then return false, result end
	if typeof(result.data) ~= "string" then return false, "That cloud config is empty." end
	return true, result.data
end

function Window:CloudLoad(name)
	local ok, data = self:CloudFetch(name)
	if not ok then return false, data end
	if not self:_applyConfig(data, name) then return false, "That cloud config couldn't be applied." end
	return true
end

function Window:CloudDelete(name)
	return self:_cloud("DELETE", "/configs/" .. urlEncode(name) .. self:_cloudScope())
end

function Window:CloudShare(name)
	local ok, result = self:_cloud("POST", "/share" .. self:_cloudScope() .. "&name=" .. urlEncode(name), "{}")
	if not ok then return false, result end
	return true, result.code
end

function Window:CloudImport(code)
	code = string.upper((string.gsub(tostring(code or ""), "[^%w]", "")))
	if #code ~= 8 then return false, "Share codes are 8 letters and numbers." end
	local ok, result = self:_cloud("GET", "/share/" .. code .. self:_cloudScope())
	if not ok then return false, result end
	if typeof(result.data) ~= "string" then return false, "That share code is empty." end
	local name = self:_uniqueConfigName(result.name, "shared")
	self:_writeConfig(name, withoutPersonalFlags(result.data))
	return true, name
end

function Window:_uniqueConfigName(wanted, fallback)
	local base = validCloudName(wanted) and wanted or fallback
	local existing = {}
	for _, name in self:ListConfigs() do existing[name] = true end
	local name, index = base, 2
	while existing[name] do
		name = base .. " " .. index
		index += 1
	end
	return name
end

function Window:MarketList(sort, query, mine)
	local path = "/market" .. self:_cloudScope() .. "&sort=" .. urlEncode(sort or "popular")
	if query and query ~= "" then path ..= "&q=" .. urlEncode(query) end
	if mine then path ..= "&mine=1" end
	local ok, result = self:_cloud("GET", path)
	if not ok then return false, result end
	return true, typeof(result.listings) == "table" and result.listings or {}
end

function Window:MarketFetch(id)
	local ok, result = self:_cloud("GET", "/market/" .. urlEncode(id) .. self:_cloudScope())
	if not ok then return false, result end
	if typeof(result.data) ~= "string" then return false, "That listing is empty." end
	return true, withoutPersonalFlags(result.data), result.listing
end

function Window:MarketPublish(title, description, author)
	local ok, result = self:_cloud("POST", "/market" .. self:_cloudScope(), HttpService:JSONEncode({
		title = title, description = description, author = author, data = withoutPersonalFlags(self:_serialize()),
	}))
	if not ok then return false, result end
	return true, result.id
end

function Window:MarketUpdate(id)
	return self:_cloud("PUT", "/market/" .. urlEncode(id), HttpService:JSONEncode({ data = withoutPersonalFlags(self:_serialize()) }))
end

function Window:MarketDelete(id)
	return self:_cloud("DELETE", "/market/" .. urlEncode(id))
end

function Window:MarketLike(id)
	local ok, result = self:_cloud("POST", "/market/" .. urlEncode(id) .. "/like", "{}")
	if not ok then return false, result end
	return true, result.liked == true, tonumber(result.likes) or 0
end

function Window:MarketReport(id)
	return self:_cloud("POST", "/market/" .. urlEncode(id) .. "/report", "{}")
end

function Window:_buildMarketplace(job, refreshLocal)
	local market = self:Tab({ Name = "Marketplace", Icon = lucideData("store") and "store" or "cube" })
	local sortNames = { Popular = "popular", Newest = "new", ["Most Liked"] = "liked" }
	local sort, query = "popular", ""
	local shown, current = {}, nil
	local mineShown, mineSelected = {}, nil

	local browse = market:Section({ Name = "Browse", Icon = "cube", Side = 1 })
	browse:Dropdown({ Name = "Sort", Options = { "Popular", "Newest", "Most Liked" }, Default = "Popular", NoSave = true, Callback = function(value)
		sort = sortNames[value] or "popular"
		job(function() self._marketSearch(false) end)
	end })
	browse:Textbox({ Placeholder = "Search configs", NoSave = true, Callback = function(value)
		if value == query then return end
		query = value
		job(function() self._marketSearch(false) end)
	end })
	local results = browse:Listbox({ Height = 265, Empty = "No configs found", Options = {}, Callback = function(value)
		current = shown[value]
		self._marketShow()
	end })
	browse:Button({ Name = "Refresh", Callback = function()
		job(function() self._marketSearch(false) end)
	end })

	local selected = market:Section({ Name = "Selected", Icon = "cube", Side = 2 })
	local titleLabel = selected:Label({ Name = "Pick a config" })
	local authorLabel = selected:Label({ Name = " " })
	local statsLabel = selected:Label({ Name = " " })
	local descLabels = {}
	for index = 1, 3 do descLabels[index] = selected:Label({ Name = " " }) end

	function self._marketShow()
		if not current then
			titleLabel:Set("Pick a config")
			authorLabel:Set(" ")
			statsLabel:Set(" ")
			for _, item in descLabels do item:Set(" ") end
			return
		end
		titleLabel:Set(tostring(current.title))
		authorLabel:Set("By " .. tostring(current.author))
		local updated = tonumber(current.updated)
		local date = updated and os.date("%d %b %Y", math.floor(updated / 1000)) or "?"
		statsLabel:Set(("%d uses  ·  %d likes%s  ·  %s"):format(tonumber(current.downloads) or 0, tonumber(current.likes) or 0, current.liked and " (you)" or "", date))
		local lines = wrapLines(current.description ~= "" and current.description or "No description.", 34, 3)
		for index, item in descLabels do item:Set(lines[index] ~= "" and lines[index] or " ") end
	end

	local function needCurrent()
		if not current then self:Notify({ Type = "warning", Text = "Pick a config first." }) end
		return current
	end
	local function loadListing(preview)
		local listing = needCurrent()
		if not listing then return end
		job(function()
			local ok, data, fresh = self:MarketFetch(listing.id)
			if not ok then self:NotifyError(data); return end
			if typeof(fresh) == "table" then listing.downloads = fresh.downloads end
			self._marketShow()
			if preview then
				self:_previewConfig(data, listing.title)
			elseif self:_applyConfig(data, listing.title) then
				self:_notifyLoaded(listing.title)
			else
				self:NotifyError("That config couldn't be applied.")
			end
		end)
	end
	selected:Button({ Name = "Preview Changes", Callback = function() loadListing(true) end })
	selected:Button({ Name = "Load Config", Callback = function() loadListing(false) end })
	selected:Button({ Name = "Save To My Configs", Callback = function()
		local listing = needCurrent()
		if not listing then return end
		job(function()
			local ok, data = self:MarketFetch(listing.id)
			if not ok then self:NotifyError(data); return end
			local name = self:_uniqueConfigName(listing.title, "market")
			self:_writeConfig(name, data)
			refreshLocal()
			self:Notify(('Saved "%s" to your configs.'):format(name))
		end)
	end })
	selected:Button({ Name = "Like", Callback = function()
		local listing = needCurrent()
		if not listing then return end
		job(function()
			local ok, liked, likes = self:MarketLike(listing.id)
			if not ok then self:NotifyError(liked); return end
			listing.liked, listing.likes = liked, likes
			self._marketShow()
			self:Notify(liked and ('Liked "%s".'):format(listing.title) or "Like removed.")
		end)
	end })
	selected:Button({ Name = "Report", Callback = function()
		local listing = needCurrent()
		if not listing then return end
		job(function()
			local ok, err = self:MarketReport(listing.id)
			if ok then self:Notify("Thanks, it's been reported.") else self:NotifyError(err) end
		end)
	end })

	local publish = market:Section({ Name = "Publish", Icon = "cube", Side = 2 })
	local titleBox = publish:Textbox({ Placeholder = "Title", NoSave = true })
	local descBox = publish:Textbox({ Placeholder = "Description", NoSave = true })
	local authorBox = publish:Textbox({ Placeholder = "Author name (optional)", NoSave = true })
	publish:Button({ Name = "Publish Current Settings", Callback = function()
		local title = titleBox.Instance.Text
		if #title < 3 then self:Notify({ Type = "warning", Text = "Titles need at least 3 characters." }); return end
		local description, author = descBox.Instance.Text, authorBox.Instance.Text
		job(function()
			local ok, id = self:MarketPublish(title, description, author)
			if not ok then self:NotifyError(id); return end
			titleBox:Set("", true)
			descBox:Set("", true)
			self._marketSearch(true)
			self:Notify(('Published "%s".'):format(title))
		end)
	end })
	publish:Label({ Name = "Your listings" })
	local mine = publish:Listbox({ Height = 97, Empty = "Nothing published yet", Options = {}, Callback = function(value)
		mineSelected = mineShown[value]
	end })
	publish:Button({ Name = "Update With Current Settings", Callback = function()
		local listing = mineSelected
		if not listing then self:Notify({ Type = "warning", Text = "Pick one of your listings first." }); return end
		job(function()
			local ok, err = self:MarketUpdate(listing.id)
			if not ok then self:NotifyError(err); return end
			self._marketSearch(true)
			self:Notify(('Updated "%s".'):format(listing.title))
		end)
	end })
	publish:Button({ Name = "Unpublish", Callback = function()
		local listing = mineSelected
		if not listing then self:Notify({ Type = "warning", Text = "Pick one of your listings first." }); return end
		job(function()
			local ok, err = self:MarketDelete(listing.id)
			if not ok then self:NotifyError(err); return end
			mineSelected = nil
			if current and current.id == listing.id then current = nil end
			self._marketSearch(true)
			self:Notify(('Unpublished "%s".'):format(listing.title))
		end)
	end })

	local function labelled(list, format)
		local map, names, used = {}, {}, {}
		for _, listing in list do
			if typeof(listing) == "table" and typeof(listing.id) == "string" then
				local name = format(listing)
				if used[name] then name ..= " #" .. listing.id end
				used[name] = true
				map[name] = listing
				table.insert(names, name)
			end
		end
		return map, names
	end

	function self._marketSearch(quiet)
		local ok, list = self:MarketList(sort, query, false)
		if not ok then
			if not quiet then self:NotifyError(list) end
		else
			local names
			shown, names = labelled(list, function(listing) return tostring(listing.title) .. "  ·  " .. tostring(listing.author) end)
			local keep
			for name, listing in shown do
				if current and listing.id == current.id then keep = name end
			end
			current = keep and shown[keep] or nil
			results:SetOptions(names)
			results:Set(keep, true)
			self._marketShow()
		end
		local okMine, own = self:MarketList("new", "", true)
		if okMine then
			local names
			mineShown, names = labelled(own, function(listing) return tostring(listing.title) .. (listing.hidden and " (hidden)" or "") end)
			local keep
			for name, listing in mineShown do
				if mineSelected and listing.id == mineSelected.id then keep = name end
			end
			mineSelected = keep and mineShown[keep] or nil
			mine:SetOptions(names)
			mine:Set(keep, true)
		end
	end
end

function Window:DeleteConfig(name)
	if typeof(delfile) == "function" and hasFileApi() then
		pcall(function()
			if isfile(self:_configPath(name)) then delfile(self:_configPath(name)) end
		end)
	end
	ConfigMemory[self.ConfigFolder .. "/" .. name] = nil
end

local AutoloadMemory = {}

local function readAutoload(win)
	local path = win.ConfigFolder .. "/autoload.txt"
	if hasFileApi() then
		local ok, name = pcall(function() return isfile(path) and readfile(path) or nil end)
		return ok and name ~= "" and name or nil
	end
	return AutoloadMemory[path]
end

local function writeAutoload(win, name)
	local path = win.ConfigFolder .. "/autoload.txt"
	if not hasFileApi() then
		AutoloadMemory[path] = name
	elseif name then
		ensureFolder(win.ConfigFolder)
		writefile(path, name)
	elseif typeof(delfile) == "function" and isfile(path) then
		delfile(path)
	end
end

local AutoCloseMemory = {}

local function readAutoClose(win)
	local path = win.ConfigFolder .. "/autoclose.txt"
	if hasFileApi() then
		local ok, text = pcall(function() return isfile(path) and readfile(path) or nil end)
		return ok and tonumber(text) or 0
	end
	return AutoCloseMemory[path] or 0
end

local function writeAutoClose(win, seconds)
	local path = win.ConfigFolder .. "/autoclose.txt"
	if hasFileApi() then
		ensureFolder(win.ConfigFolder)
		pcall(writefile, path, tostring(seconds))
	else
		AutoCloseMemory[path] = seconds
	end
end

local SilentFolder = "nobulem"
local SilentPath = SilentFolder .. "/silent.txt"

local function readSilent()
	if hasFileApi() then
		local ok, text = pcall(function() return isfile(SilentPath) and readfile(SilentPath) or nil end)
		return ok and text == "1"
	end
	return typeof(getgenv) == "function" and getgenv().NobulemSilentExecute == true
end

local function writeSilent(enabled)
	if hasFileApi() then
		pcall(function()
			ensureFolder(SilentFolder)
			writefile(SilentPath, enabled and "1" or "0")
		end)
	elseif typeof(getgenv) == "function" then
		getgenv().NobulemSilentExecute = enabled
	end
end

function Window:_overlayWanted(overlay)
	if not self.OverlayOn[overlay] then return false end
	return not (overlay == "Hotkeys" and self.HotkeysPending and not self.OverlayChosen.Hotkeys and #self.HotkeyOrder == 0)
end

function Window:_applyOverlays()
	if self.Quiet or not self.OverlaysReady then return end
	for overlay in OverlayFlags do self[overlay].Visible = self:_overlayWanted(overlay) end
end

function Window:_fadeInOverlays()
	for overlay in OverlayFlags do
		if self:_overlayWanted(overlay) then newFader(self[overlay]):Show() end
	end
end

function Window:_setOverlay(overlay, value)
	self.OverlayOn[overlay], self.OverlayChosen[overlay] = value, true
	self:_applyOverlays()
end

function Window:_readOverlays()
	local name = readAutoload(self)
	local json = name and self:_readConfig(name)
	if not json then return end
	local ok, data = pcall(HttpService.JSONDecode, HttpService, json)
	if not ok or type(data) ~= "table" then return end
	for overlay, flag in OverlayFlags do
		if type(data[flag]) == "boolean" then self:_setOverlay(overlay, data[flag]) end
	end
end

function Window:_showOverlays()
	if self.OverlaysReady or self.Screen.Parent == nil then return end
	if not self.SettingsBuilt then self:_readOverlays() end
	self.OverlaysReady = true
	if not self.Quiet then self:_fadeInOverlays() end
end

function Window:_settleHotkeys()
	self.HotkeysPending = false
	if not self.OverlayChosen.Hotkeys and #self.HotkeyOrder == 0 then
		self.OverlayOn.Hotkeys = false
		if self.HotkeyToggle then self.HotkeyToggle:Set(false, true) end
	end
	self:_applyOverlays()
end

function Window:LoadAutoload()
	local saved = readAutoload(self)
	if saved and self:LoadConfig(saved) then
		self:Notify(('Autoloaded "%s".'):format(saved))
		return true
	end
	return false
end

function Window:BuildSettings(tab)
	local selected
	local saved = readAutoload(self)
	local autoloadOn, autoloadName = saved ~= nil, saved
	local autoloadList
	local profiles = tab:Section({ Name = "Profiles", Icon = "cube", Side = 1 })
	profiles:Label({ Name = "Configs" })
	local listbox = profiles:Listbox({ Height = 177, Empty = "No configs yet", Options = self:ListConfigs(), Callback = function(value) selected = value end })
	local nameBox = profiles:Textbox({ Placeholder = "Config name", NoSave = true })
	local function refreshList()
		local names = self:ListConfigs()
		listbox:SetOptions(names)
		autoloadList:SetOptions(names)
	end
	profiles:Button({ Name = "Create", Callback = function()
		local name = nameBox.Instance.Text
		if name == "" then self:Notify({ Type = "warning", Text = "Enter a config name first." }); return end
		self:SaveConfig(name)
		refreshList()
		self:Notify(('Created "%s".'):format(name))
	end })
	profiles:Button({ Name = "Preview Changes", Callback = function()
		if not selected then self:Notify("Pick a config first."); return end
		self:_previewConfig(self:_readConfig(selected), selected)
	end })
	profiles:Button({ Name = "Undo Config Load", Callback = function()
		if not self.ConfigUndo then self:Notify("No config load to undo."); return end
		if self:UndoConfigLoad() then self:Notify("Config load undone.") else self:NotifyError("Could not undo this load.") end
	end })
	profiles:Button({ Name = "Load", Callback = function()
		if not selected then return end
		if self:LoadConfig(selected) then self:_notifyLoaded(selected) else self:NotifyError(('Could not load "%s".'):format(selected)) end
	end })
	profiles:Button({ Name = "Delete", Callback = function()
		if selected then
			self:DeleteConfig(selected)
			self:Notify(('Deleted "%s".'):format(selected))
			selected = nil
			refreshList()
		end
	end })
	profiles:Button({ Name = "Overwrite", Callback = function()
		if selected then
			self:SaveConfig(selected)
			self:Notify(('Overwrote "%s".'):format(selected))
		end
	end })

	local function storeAutoload() writeAutoload(self, autoloadOn and autoloadName or nil) end
	local autoload = tab:Section({ Name = "Autoload", Icon = "cube", Side = 1 })
	autoload:Toggle({ Name = "Load on start", Default = autoloadOn, NoSave = true, Callback = function(value)
		autoloadOn = value
		storeAutoload()
	end })
	autoloadList = autoload:Dropdown({ Name = "Config", Options = self:ListConfigs(), Default = saved, Empty = "No configs yet", NoSave = true, Callback = function(value)
		autoloadName = value
		storeAutoload()
	end })

	if self:CloudAvailable() then
		local cloudSelected
		local cloudBusy = false
		local cloud = tab:Section({ Name = "Cloud", Icon = "cube", Side = 1 })
		local cloudList = cloud:Listbox({ Height = 121, Empty = "No cloud configs yet", Options = {}, Callback = function(value) cloudSelected = value end })
		local cloudName = cloud:Textbox({ Placeholder = "Cloud config name", NoSave = true })
		local function cloudJob(job)
			if cloudBusy then return end
			cloudBusy = true
			task.spawn(function()
				local ok, err = pcall(job)
				cloudBusy = false
				if not ok then self:NotifyError(tostring(err)) end
			end)
		end
		local function refreshCloud(quiet)
			local ok, names = self:CloudList()
			if not ok then
				if not quiet then self:NotifyError(names) end
				return
			end
			if not table.find(names, cloudSelected) then cloudSelected = nil end
			cloudList:SetOptions(names)
			cloudList:Set(cloudSelected, true)
		end
		local function needSelected()
			if not cloudSelected then self:Notify({ Type = "warning", Text = "Pick a cloud config first." }) end
			return cloudSelected
		end
		cloud:Button({ Name = "Save To Cloud", Callback = function()
			local name = cloudName.Instance.Text ~= "" and cloudName.Instance.Text or cloudSelected
			if not name then self:Notify({ Type = "warning", Text = "Enter a name or pick a cloud config first." }); return end
			cloudJob(function()
				local ok, err = self:CloudSave(name)
				if not ok then self:NotifyError(err); return end
				cloudSelected = name
				refreshCloud(true)
				self:Notify(('Saved "%s" to the cloud.'):format(name))
			end)
		end })
		cloud:Button({ Name = "Preview Changes", Callback = function()
			local name = needSelected()
			if not name then return end
			cloudJob(function()
				local ok, data = self:CloudFetch(name)
				if ok then self:_previewConfig(data, name) else self:NotifyError(data) end
			end)
		end })
		cloud:Button({ Name = "Load From Cloud", Callback = function()
			local name = needSelected()
			if not name then return end
			cloudJob(function()
				local ok, err = self:CloudLoad(name)
				if ok then self:_notifyLoaded(name) else self:NotifyError(err) end
			end)
		end })
		cloud:Button({ Name = "Download To Local", Callback = function()
			local name = needSelected()
			if not name then return end
			cloudJob(function()
				local ok, data = self:CloudFetch(name)
				if not ok then self:NotifyError(data); return end
				self:_writeConfig(name, data)
				refreshList()
				self:Notify(('Downloaded "%s" to your configs.'):format(name))
			end)
		end })
		cloud:Button({ Name = "Delete From Cloud", Callback = function()
			local name = needSelected()
			if not name then return end
			cloudJob(function()
				local ok, err = self:CloudDelete(name)
				if not ok then self:NotifyError(err); return end
				cloudSelected = nil
				refreshCloud(true)
				self:Notify(('Deleted "%s" from the cloud.'):format(name))
			end)
		end })
		cloud:Button({ Name = "Refresh", Callback = function()
			cloudJob(function() refreshCloud(false) end)
		end })

		local sharing = tab:Section({ Name = "Sharing", Icon = "cube", Side = 1 })
		sharing:Button({ Name = "Copy Share Code", Callback = function()
			local name = needSelected()
			if not name then return end
			cloudJob(function()
				local ok, code = self:CloudShare(name)
				if not ok then self:NotifyError(code); return end
				local copied = typeof(setclipboard) == "function" and pcall(setclipboard, code)
				self:Notify(copied and ('Share code %s copied.'):format(code) or ('Share code: %s'):format(code))
			end)
		end })
		local shareCode = sharing:Textbox({ Placeholder = "Share code", NoSave = true })
		sharing:Button({ Name = "Import Code", Callback = function()
			local code = shareCode.Instance.Text
			if code == "" then self:Notify({ Type = "warning", Text = "Paste a share code first." }); return end
			cloudJob(function()
				local ok, name = self:CloudImport(code)
				if not ok then self:NotifyError(name); return end
				shareCode:Set("", true)
				refreshList()
				self:Notify(('Imported "%s" into your configs.'):format(name))
			end)
		end })

		self:_buildMarketplace(cloudJob, refreshList)
		cloudJob(function()
			refreshCloud(true)
			self._marketSearch(true)
		end)
	end

	local theming = tab:Section({ Name = "Theming", Icon = "cube", Side = 2 })
	theming:Dropdown({ Name = "Theme", Options = ThemeOrder, Default = self.ThemeName, MaxRows = 11, NoSave = true, Callback = function(value) self:ApplyTheme(value) end })
	theming:Dropdown({ Name = "Casing", Options = Casings, Default = "Lower Case", NoSave = true, Callback = function(value) self:SetCasing(value) end })
	theming:Divider()
	for _, pair in ThemeKeys do
		local key = pair[2]
		local color = theming:Colorpicker({ Name = pair[1], Default = Current[key], NoSave = true, Callback = function(value) self:SetThemeColor(key, value) end })
		table.insert(self.ThemeRows, { Key = key, Color = color })
	end

	local menu = tab:Section({ Name = "Menu", Icon = "cube", Side = 2 })
	local menuBind = menu:Keybind({ Name = "Menu Key", Default = self.MenuKey, Flag = MenuKeyFlag })
	menuBind.OnKeyChanged = function()
		if menuBind.Key then
			self.MenuKey = menuBind.Key
		elseif not menuBind.Listening and self.MenuKey then
			menuBind:Set(self.MenuKey)
		end
	end
	self:_readOverlays()
	self.SettingsBuilt = true
	menu:Toggle({ Name = "Watermark", Default = self.OverlayOn.Watermark, Flag = OverlayFlags.Watermark, Callback = function(value) self:_setOverlay("Watermark", value) end })
	self.HotkeyToggle = menu:Toggle({ Name = "Hotkey List", Default = self.OverlayOn.Hotkeys, Flag = OverlayFlags.Hotkeys, Callback = function(value) self:_setOverlay("Hotkeys", value) end })
	if self.Started then self:_showOverlays() end
	menu:Toggle({ Name = "Snowfall", Default = self.SnowLayer ~= nil and self.SnowLayer.Visible, NoSave = true, Callback = function(value) self:SetSnow(value) end })
	menu:Toggle({ Name = "Silent Execute", Default = readSilent(), NoSave = true, Callback = writeSilent })
	menu:Slider({ Name = "Auto Close Next Execute", Min = 0, Max = 60, Default = readAutoClose(self), Suffix = "s", NoSave = true, Callback = function(value) writeAutoClose(self, value) end })
	menu:Dropdown({ Name = "Font", Options = FontOrder, Default = currentFontName(), NoSave = true, Callback = function(value) self:SetFont(value) end })
	menu:Dropdown({ Name = "Text Weight", Options = WeightOrder, Default = BodyWeight.Name, NoSave = true, Callback = function(value) self:SetTextWeight(value) end })

	local closeAfter = readAutoClose(self)
	if closeAfter > 0 and not self.Quiet then
		task.delay(closeAfter, function()
			if self.Screen.Parent ~= nil and self.Visible then self:SetVisible(false) end
		end)
	end

	if saved and not self.ManualAutoload then
		task.defer(function() self:LoadAutoload() end)
	end
end

function Window:_buildWatermark(options)
	local player = Players.LocalPlayer
	local frame = new("Frame", { Bg = "Background", Size = Offset(298, 28), Radius = Metrics.FloatRadius, Border = "Outline", Active = true }, self.Screen)
	self:_trackLogo(makeIcon(frame, self.Logo or "logo", 16, self.LogoColor, "Background", { Position = Offset(8, 6) }))
	local function text(value, size, weight)
		return label(frame, { Text = value, TextSize = size, Weight = weight, RowH = 28, W = 10 })
	end
	local function sep()
		return new("Frame", { Bg = "Outline", Position = Offset(0, 7), Size = Offset(1, 14) }, frame)
	end
	local first, firstSep = text(options.Script or "blossom.lua", 12, Enum.FontWeight.Medium), sep()
	local userIcon = makeIcon(frame, "user", 13, "Text", "Background")
	local third = text(("%s (@%s)"):format(player.DisplayName, player.Name), 11, Enum.FontWeight.SemiBold)
	local blocks = {}
	local layout
	local function block(index)
		local entry = blocks[index]
		if entry then return entry end
		entry = { text("", 12, index == 1 and Enum.FontWeight.SemiBold or Enum.FontWeight.Medium), sep() }
		entry[1]:GetPropertyChangedSignal("TextBounds"):Connect(function() layout() end)
		blocks[index] = entry
		return entry
	end
	function self:SetWatermarkBuild(value)
		local parts = {}
		for part in (tostring(value or "") .. "|"):gmatch("(.-)|") do
			part = part:match("^%s*(.-)%s*$")
			if part ~= "" then table.insert(parts, part) end
		end
		for index = 1, math.max(#parts, #blocks) do
			local entry = block(index)
			local part = parts[index]
			entry[1].Text = part or ""
			entry[1].Visible, entry[2].Visible = part ~= nil, part ~= nil
		end
		layout()
	end
	function layout()
		local x = 31
		local entries = { { first, firstSep } }
		for _, entry in blocks do
			if entry[1].Visible then table.insert(entries, entry) end
		end
		for _, entry in entries do
			local width = math.ceil(entry[1].TextBounds.X)
			entry[1].Size = Offset(width + 1, 28)
			entry[1].Position = Offset(x, entry[1].Position.Y.Offset)
			x += width + 8
			entry[2].Position = Offset(x, 7)
			x += 9
		end
		userIcon.Root.Position = Offset(x, 7)
		x += 20
		local width = math.ceil(third.TextBounds.X)
		third.Size = Offset(width + 1, 28)
		third.Position = Offset(x, third.Position.Y.Offset)
		frame.Size = Offset(x + width + Metrics.Pad, 28)
		self:_placeOverlays()
	end
	for _, entry in { first, third } do
		entry:GetPropertyChangedSignal("TextBounds"):Connect(layout)
	end
	self.Watermark = frame
	self.WatermarkLayout = layout
	self:SetWatermarkBuild(options.Build or "release")
	self:_makeDraggable(frame, frame)
end

function Window:_buildHotkeys()
	local holder = new("Frame", { Size = Offset(200, 300) }, self.Screen)
	local head = new("Frame", { Bg = "Background", Position = Offset(1, 1), Size = Offset(88, 25), Radius = Metrics.FloatRadius, Border = "Outline", Active = true }, holder)
	makeIcon(head, "key", 14, "Accent", "Background", { Position = Offset(9, 5) })
	local text = label(head, { Text = "Hotkeys", TextSize = 12, Weight = Enum.FontWeight.SemiBold, X = 31, RowH = 25 })
	local function fit() head.Size = Offset(math.ceil(text.TextBounds.X) + 41, 25) end
	text:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	fit()
	self.Hotkeys = holder
	self:_makeDraggable(head, holder)
end

-- Everything anchored to the screen is placed at whole pixels, the main defence against blurry text.
function Window:_placeOverlays()
	local size = self.Screen.AbsoluteSize
	if size.X <= 0 then return end
	if not self.Moved[self.Holder] then self.Holder.Position = Offset(floor(size.X / 2), floor(size.Y / 2)) end
	if self.Watermark and not self.Moved[self.Watermark] then
		self.Watermark.Position = Offset(floor((size.X - self.Watermark.Size.X.Offset) / 2), size.Y - 44)
	end
	if self.Hotkeys and not self.Moved[self.Hotkeys] then self.Hotkeys.Position = Offset(14, floor((size.Y - 300) / 2)) end
end

function Window:Destroy()
	pcall(function() self:_setCursor(false) end)
	for _, connection in self.Connections do connection:Disconnect() end
	table.clear(Jobs)
	table.clear(HoverSet)
	for _, entry in Active do entry.Dead = true end
	table.clear(Active)
	table.clear(Tracks)
	if FrameConnection then
		FrameConnection:Disconnect()
		FrameConnection = nil
	end
	if Focus == self then Focus = nil end
	if ScreenRef == self.Screen then ScreenRef = nil end
	self.Screen:Destroy()
end

local function customAsset(path)
	local loader = getcustomasset or getsynasset
	if typeof(loader) ~= "function" then return nil end
	local ok, asset = pcall(loader, path)
	return ok and type(asset) == "string" and asset ~= "" and asset or nil
end

local ThemeLogoAssets, ThemeLogoLoading = {}, {}
local ImageSignatures = {
	{ "png", function(body) return string.sub(body, 2, 4) == "PNG" end },
	{ "jpg", function(body) return string.sub(body, 1, 3) == "\255\216\255" end },
	{ "gif", function(body) return string.sub(body, 1, 4) == "GIF8" end },
	{ "webp", function(body) return string.sub(body, 1, 4) == "RIFF" and string.sub(body, 9, 12) == "WEBP" end },
}

local function isAssetUri(value)
	return type(value) == "string" and string.find(value, "rbxasset", 1, true) ~= nil
end

local function logoSlug(text)
	local slug = string.lower(tostring(text)):gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
	return slug ~= "" and slug or "theme"
end

local function logoChecksum(text)
	local value = 5381
	for index = 1, #text do
		value = (value * 33 + string.byte(text, index)) % 4294967296
	end
	return tostring(math.floor(value))
end

local function cachedLogoAsset(base)
	if not hasFileApi() then return nil end
	for _, entry in ipairs(ImageSignatures) do
		local path = base .. "." .. entry[1]
		local ok, exists = pcall(isfile, path)
		if ok and exists then
			local asset = customAsset(path)
			if asset then return asset end
		end
	end
	return nil
end

local function themeLogoAsset(themeName, url, onReady)
	if isAssetUri(url) then return url end
	local cached = ThemeLogoAssets[url]
	if cached then return cached end
	local base = "nobulem_assets/nobulem-" .. logoSlug(themeName) .. "-" .. logoChecksum(url)
	local existing = cachedLogoAsset(base)
	if existing then
		ThemeLogoAssets[url] = existing
		return existing
	end
	if not hasFileApi() or typeof(isfile) ~= "function" or typeof(writefile) ~= "function" then return nil end
	if ThemeLogoLoading[url] then
		if onReady then table.insert(ThemeLogoLoading[url], onReady) end
		return nil
	end
	ThemeLogoLoading[url] = onReady and { onReady } or {}
	task.spawn(function()
		local fetched, body = pcall(function() return game:HttpGet(url) end)
		local waiting = ThemeLogoLoading[url]
		ThemeLogoLoading[url] = nil
		if not fetched or type(body) ~= "string" then return end
		local ext
		for _, entry in ipairs(ImageSignatures) do
			if entry[2](body) then ext = entry[1] break end
		end
		if not ext then return end
		ensureFolder("nobulem_assets")
		local path = base .. "." .. ext
		if not pcall(writefile, path, body) then return end
		local loaded = customAsset(path)
		if not loaded then return end
		ThemeLogoAssets[url] = loaded
		for _, callback in ipairs(waiting) do task.spawn(callback, loaded) end
	end)
	return nil
end

function Window:_trackLogo(icon)
	local image = icon
	if type(icon) == "table" then image = icon.Parts and icon.Parts[1] end
	if typeof(image) == "Instance" and (image:IsA("ImageLabel") or image:IsA("ImageButton")) then
		table.insert(self.LogoImages, image)
	end
	return icon
end

function Window:_refreshLogo()
	if not self.Logo then return end
	local image = self.ThemeLogo or self.Logo
	for _, inst in self.LogoImages do
		if inst.Parent then inst.Image = image end
	end
end

function Window:GetThemeLogo(themeName)
	if type(themeName) ~= "string" then return nil end
	if self.ThemeLogos[themeName] then return self.ThemeLogos[themeName] end
	if themeName == "Christmas" and self.Logo and string.find(self.Logo, NOBULEM_LOGO_ID, 1, true) then
		return CHRISTMAS_LOGO_URL
	end
	return nil
end

function Window:_applyThemeLogo(themeName)
	self.ThemeLogoToken = (self.ThemeLogoToken or 0) + 1
	local token = self.ThemeLogoToken
	self.ThemeLogo = nil
	local logo = self:GetThemeLogo(themeName)
	if not logo or not self.Logo then return end
	local immediate = themeLogoAsset(themeName, logo, function(asset)
		if self.ThemeLogoToken ~= token or self.ThemeName ~= themeName then return end
		self.ThemeLogo = asset
		if self.Screen and self.Screen.Parent ~= nil then self:_refreshLogo() end
	end)
	if immediate then self.ThemeLogo = immediate end
end

function Window:SetThemeLogo(themeName, url)
	if type(themeName) ~= "string" or themeName == "" then return false end
	if url == nil or url == "" then
		self.ThemeLogos[themeName] = nil
	elseif type(url) == "string" then
		self.ThemeLogos[themeName] = url
	else
		return false
	end
	if self.ThemeName == themeName then
		self:_applyThemeLogo(themeName)
		self:_refreshLogo()
	end
	return true
end

function Window:_buildSnow(enabled)
	local layer = new("Frame", { Name = "Snow", Size = Dim2(1, 0, 1, 0), ClipsDescendants = true, ZIndex = 8, Visible = enabled }, self.Root)
	self.SnowLayer = layer
	local rng = Random.new()
	local white = Color3.new(1, 1, 1)
	local flakes = {}
	for index = 1, 48 do
		local size = rng:NextInteger(2, 5)
		local frame = new("Frame", {
			Bg = function() return white end, Size = Offset(size, size), Radius = FULL,
			BackgroundTransparency = 1,
		}, layer)
		NoFade[frame] = true
		table.insert(flakes, {
			Frame = frame, X = rng:NextNumber(), Y = rng:NextNumber(-20, self.Height),
			Speed = 14 + size * 7 + rng:NextNumber(0, 10), Sway = rng:NextNumber(4, 14), Rate = rng:NextNumber(0.6, 1.6),
			Phase = rng:NextNumber(0, math.pi * 2), Base = 0.25 + (5 - size) * 0.1 + rng:NextNumber(0, 0.15),
		})
	end
	local function step(dt)
		if not layer.Visible or not self.Holder.Visible then return end
		local alpha = self.Fader.Alpha
		local area = layer.AbsoluteSize
		if area.X <= 0 then return end
		for _, flake in flakes do
			flake.Y += flake.Speed * dt
			flake.Phase += flake.Rate * dt
			if flake.Y > area.Y + 6 then
				flake.Y = -6
				flake.X = rng:NextNumber()
			end
			flake.Frame.Position = Offset(round(flake.X * area.X + math.sin(flake.Phase) * flake.Sway), round(flake.Y))
			flake.Frame.BackgroundTransparency = 1 - (1 - flake.Base) * alpha
		end
	end
	Jobs[step] = true
	table.insert(self.Jobs, step)
end

function Window:SetSnow(enabled)
	if self.SnowLayer then self.SnowLayer.Visible = enabled == true end
end

local Blossom = { Themes = Themes, ThemeOrder = ThemeOrder, Metrics = Metrics, Fonts = Fonts, Current = Current, SeasonalTheme = SeasonalTheme }

local LastWindow

function Blossom.new(options)
	options = options or {}
	local globalEnv = typeof(getgenv) == "function" and getgenv() or nil
	local previous = LastWindow or (globalEnv and globalEnv.__BlossomWindow)
	if previous then pcall(previous.Destroy, previous) end
	local startTheme = options.Theme and Themes[options.Theme] and options.Theme or DefaultTheme
	for key, value in Themes[startTheme] do Current[key] = value end
	if options.Font then FontFamily = Fonts[options.Font] or options.Font end
	local minSize = options.MinSize or Vec2(Metrics.MinWindowW, Metrics.MinWindowH)
	minSize = Vec2(minSize.X - minSize.X % 2, minSize.Y - minSize.Y % 2)
	local startSize = options.Size or Vec2(Metrics.WindowW, Metrics.WindowH)
	local startW, startH = evenClamp(startSize.X, minSize.X, math.huge), evenClamp(startSize.Y, minSize.Y, math.huge)
	local win = setmetatable({
		Width = startW, Height = startH, MinSize = minSize, ColumnW = (startW - Metrics.ContentX - Metrics.Pad * 3) / 2,
		ResizeJobs = {}, ResizeHandles = {},
		Title = options.Title or "Blossom", Tabs = {}, Sections = {}, Columns = {}, Index = {}, Binds = {}, Colors = {}, Flags = {},
		ThemeRows = {}, HotkeyEntries = {}, HotkeyOrder = {}, WheelBlockers = setmetatable({}, { __mode = "k" }), NotifyStack = {}, Connections = {}, Jobs = {}, Moved = {}, PendingThemeKeys = {}, FlagOwners = {},
		ThemeClock = 0, SidebarY = Metrics.FirstCategory, SidebarHasTabs = false, SidebarAfterCategory = false,
		Visible = true, ThemeName = startTheme, LogoImages = {}, ThemeLogos = {}, ThemeLogo = nil, ThemeLogoToken = 0, ConfigFolder = options.ConfigFolder or "Blossom", CloudUrl = options.CloudUrl, ManualAutoload = options.ManualAutoload == true, MenuKey = options.MenuKey or Enum.KeyCode.Delete,
		LastPopupTime = 0, DropdownClosedAt = 0,
		OverlayOn = { Watermark = true, Hotkeys = true }, OverlayChosen = {}, HotkeysPending = options.HotkeysWhenUsed == true,
		Quiet = readSilent() and (options.TouchButton == true or not touchOnly()),
	}, Window)
	if options.Logo then
		local logo = tostring(options.Logo)
		win.Logo = string.find(logo, "rbxasset", 1, true) and logo or "rbxassetid://" .. logo
		win.LogoColor = options.LogoTint and "Accent" or function() return Color3.new(1, 1, 1) end
	else
		win.LogoColor = "Accent"
	end
	local function addThemeLogos(source)
		if type(source) ~= "table" then return end
		for name, url in pairs(source) do
			if type(name) == "string" and name ~= "" and type(url) == "string" and url ~= "" then
				win.ThemeLogos[name] = url
			end
		end
	end
	addThemeLogos(options.ThemeLogos or options.EventLogos)
	if type(options.EventLogo) == "string" and options.EventLogo ~= "" then
		win.ThemeLogos[startTheme] = options.EventLogo
	else
		addThemeLogos(options.EventLogo)
	end
	ensureLoop()
	LastWindow, Focus = win, win
	if globalEnv then globalEnv.__BlossomWindow = win end

	local screen = new("ScreenGui", { Name = "Blossom", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 100 })
	guiParent(screen)
	win.Screen = screen
	ScreenRef = screen

	local holder = new("Frame", {
		Name = "Window", AnchorPoint = Vec2(0.5, 0.5), Size = Offset(win.Width, win.Height), ZIndex = 10,
	}, screen)
	win.Holder = holder
	win.Scale = new("UIScale", { Scale = 0.97 })
	local root = new("Frame", { Bg = "Background", Active = true, Size = Dim2(1, 0, 1, 0), Radius = Metrics.WindowRadius, Border = "Outline" }, holder)
	addShadow(root, "Large")
	win.Root = root
	win.Fader = newFader(holder)
	-- A Modal button frees the cursor from first-person camera lock while the menu is open.
	win.ModalButton = new("TextButton", { Modal = true, Size = Offset(1, 1) }, holder)

	local sidebar = new("Frame", { Size = Dim2(0, Metrics.SidebarW, 1, 0) }, root)
	win.Sidebar = sidebar
	local logoSize = options.Logo and 26 or 20
	local logoX = options.Logo and Metrics.Pad + 2 or Metrics.Pad * 2
	win:_trackLogo(makeIcon(sidebar, win.Logo or "logo", logoSize, win.LogoColor, "Background", { Position = Offset(logoX, 25 - logoSize / 2) }))
	local titleX = logoX + logoSize + 8
	local titleW = Metrics.SidebarW - titleX - Metrics.Pad
	local title = label(sidebar, { Text = win.Title, TextSize = 16, Weight = Enum.FontWeight.Bold, X = titleX, Y = 11, RowH = 28, W = titleW })
	Cased[title].FixedSize = true
	local function fitTitle()
		local size = 16
		title.TextSize = size
		while size > 11 and title.TextBounds.X > titleW do
			size -= 1
			title.TextSize = size
		end
		title.Position = Offset(titleX, 11 + capOffset(28, size))
	end
	title:GetPropertyChangedSignal("TextBounds"):Connect(function()
		if title.TextBounds.X > titleW and title.TextSize > 11 then fitTitle() end
	end)
	fitTitle()
	win.TabListTop = 44
	win.TabList = new("ScrollingFrame", {
		Name = "Tabs", Position = Offset(0, win.TabListTop), Size = Dim2(1, 0, 1, -(win.TabListTop + Metrics.Pad + Metrics.SearchH + Metrics.Gap)),
		ScrollBarThickness = 0, CanvasSize = Offset(0, 0), ClipsDescendants = true, ScrollingDirection = Enum.ScrollingDirection.Y,
	}, sidebar)
	win.Indicator = new("Frame", { Bg = "Inline", Size = Offset(Metrics.TabW - 2, Metrics.TabH - 2), Radius = Metrics.PillRadius, Border = "Outline", Visible = false }, win.TabList)
	local searchButton = new("TextButton", {
		Position = Dim2(0, Metrics.Pad + 1, 1, -(Metrics.Pad + Metrics.SearchH) + 1), Size = Offset(Metrics.TabW - 2, Metrics.SearchH - 2), Radius = Metrics.PillRadius, Border = "Outline", BackgroundTransparency = 0,
	}, sidebar)
	interactive(searchButton, "Inline")
	win.SearchButton = searchButton
	makeIcon(searchButton, "search", 14, "InactiveText", "Inline", { Position = Offset(6, 6) })
	win.SearchLabel = label(searchButton, { Fg = "InactiveText", Text = "Search", X = 28, RowH = Metrics.SearchH - 2, Right = 6 })
	searchButton.MouseButton1Click:Connect(function() win:OpenSearch() end)

	new("Frame", { Bg = "Outline", Position = Offset(Metrics.SidebarW, 0), Size = Dim2(0, 1, 1, 0) }, root)
	local content = new("Frame", { Bg = "Tab", Position = Offset(Metrics.ContentX, 0), Size = Dim2(1, -Metrics.ContentX, 1, 0), Radius = Metrics.WindowRadius }, root)
	win.Content = content
	new("Frame", { Name = "CornerPatch", Bg = "Tab", Size = Dim2(0, 12, 1, 0) }, content)
	win.Pages = new("Frame", {
		Name = "Pages", Position = Offset(0, Metrics.Pad), Size = Dim2(1, 0, 1, -Metrics.Pad * 2), ClipsDescendants = true,
	}, content)
	win.Veil = new("Frame", { Bg = "Tab", BackgroundTransparency = 1, Size = Dim2(1, 0, 1, 0), ZIndex = 5 }, win.Pages)

	win.DragLayer = new("Frame", { Name = "Drag", Size = Dim2(1, 0, 1, 0), ZIndex = 30 }, screen)
	win.Popups = new("Frame", { Name = "Popups", Size = Dim2(1, 0, 1, 0), ZIndex = 40 }, screen)
	win.Dropdowns = new("Frame", { Name = "Dropdowns", Size = Dim2(1, 0, 1, 0), ZIndex = 45 }, screen)
	win.Notifications = new("Frame", { Name = "Notifications", Position = Offset(16, 16), Size = Offset(600, 600), ZIndex = 50 }, screen)

	win:_buildSnow(options.Snow == nil and startTheme == "Christmas" and not (UserInputService.TouchEnabled and not UserInputService.MouseEnabled) or options.Snow == true)
	win:_buildWatermark(options)
	win:_buildHotkeys()
	win:_buildKeybindMenu()
	win:_buildPicker()
	win:_buildSearch()
	if options.Resizable ~= false then win:_buildResize() end
	win:_placeOverlays()
	win.WatermarkLayout()
	win:_applyThemeLogo(startTheme)
	win:_refreshLogo()
	table.insert(win.Connections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() win:_placeOverlays() end))

	win:_makeDraggable(root, holder, function(point) return not win:_overControl(point) end)

	table.insert(win.Connections, UserInputService.InputBegan:Connect(function(input, processed)
		if isClick(input) then
			local point = mousePos()
			local dropdown = win.OpenDropdown
			local overDropdown = dropdown and inside(dropdown.Panel, point)
			if dropdown and not overDropdown then
				if inside(dropdown.Input, point) then
					win.DropdownClosedBy, win.DropdownClosedAt = dropdown.Input, os.clock()
				end
				dropdown:Toggle(false)
			end
			if win.ActivePopup and not overDropdown and not inside(win.ActivePopup.Frame, point, 6) then
				win:ClosePopup()
			end
		end
		local listening = win.Listening
		if listening then
			local isKey = input.UserInputType == Enum.UserInputType.Keyboard
			local isMouse = input.UserInputType == Enum.UserInputType.MouseButton2 or input.UserInputType == Enum.UserInputType.MouseButton3
			if isKey or isMouse then
				win.Listening = nil
				listening.Listening = false
				if isKey and input.KeyCode == Enum.KeyCode.Escape then
					listening.Key = nil
				else
					listening.Key = isKey and input.KeyCode or input.UserInputType
				end
				listening.Refresh()
			elseif isClick(input) then
				win.Listening = nil
				listening.Listening = false
				listening.Refresh()
			end
			return
		end
		if processed then return end
		if input.KeyCode == win.MenuKey or input.UserInputType == win.MenuKey then win:Toggle() end
		for _, object in win.Binds do
			if object.Key and (object.Key == input.KeyCode or object.Key == input.UserInputType) and object.OnPress then
				object.OnPress()
			end
		end
	end))

	table.insert(win.Connections, UserInputService.InputEnded:Connect(function(input)
		for _, object in win.Binds do
			if object.Key and (object.Key == input.KeyCode or object.Key == input.UserInputType) and object.OnRelease then
				object.OnRelease()
			end
		end
	end))

	table.insert(win.Connections, UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseWheel or not win.Visible or win.ActivePane or not win.CurrentTab then return end
		local point = mousePos()
		local dropdown = win.OpenDropdown
		if dropdown then
			if inside(dropdown.Panel, point) then return end
			dropdown:Toggle(false)
		end
		for blocker in win.WheelBlockers do
			if blocker.Parent and blocker.Visible and isShown(blocker) and inside(blocker, point) and blocker.AbsoluteCanvasSize.Y > blocker.AbsoluteWindowSize.Y + 1 then return end
		end
		for _, column in win.CurrentTab.Columns do
			if inside(column.Scroll, point) then
				column:ScrollTo(column.Target - input.Position.Z * 60)
			end
		end
	end))

	local clock, colorClock = 0, 0
	local function perFrame(dt)
		clock += dt
		colorClock += dt
		win:_flushThemeColors(dt)
		if win.OpenDropdown then win.OpenDropdown.Follow() end
		if win.CurrentTab then
			for _, column in win.CurrentTab.Columns do
				local y = column.Scroll.CanvasPosition.Y
				local showTop, showBottom = y > 1, y < column.ContentH - column.Scroll.AbsoluteSize.Y - 1
				if showTop ~= column.ShowTop then
					column.ShowTop = showTop
					animate(column.FadeTop, "BackgroundTransparency", showTop and 0 or 1, "Fast")
				end
				if showBottom ~= column.ShowBottom then
					column.ShowBottom = showBottom
					animate(column.FadeBottom, "BackgroundTransparency", showBottom and 0 or 1, "Fast")
				end
			end
		end
		if win.Search.Dirty then
			win.Search.Dirty = false
			win.Search.Sync()
		end
		if colorClock >= 1 / 30 then
			colorClock = 0
			for _, color in win.Colors do
				if color.Animation == "Rainbow" then
					local _, s, v = color.Value:ToHSV()
					color:Set(Color3.fromHSV((clock * 0.25) % 1, math.max(s, 0.5), math.max(v, 0.6)))
				elseif color.Animation == "Pulse" then
					local h, s = color.Value:ToHSV()
					color:Set(Color3.fromHSV(h, s, 0.65 + math.sin(clock * 4) * 0.35))
				end
			end
		end
	end
	Jobs[perFrame] = true
	table.insert(win.Jobs, perFrame)

	holder.Visible, win.Visible = false, false
	win.Watermark.Visible, win.Hotkeys.Visible = false, false
	task.defer(function()
		if win.Screen.Parent == nil then return end
		win.Started = true
		if not win.Quiet then win:SetVisible(true) end
		if options.LateConfigFolder and not win.SettingsBuilt then
			task.delay(5, function() win:_showOverlays() end)
		else
			win:_showOverlays()
		end
	end)

	return win
end

local LucideIcons = {
	home = "home", house = "home", ["house-plus"] = "home", eye = "eye", ["scan-eye"] = "eye", ["eye-off"] = "eye", glasses = "eye",
	user = "user", ["user-round"] = "user", ["user-cog"] = "user", ["circle-user"] = "user", contact = "user",
	users = "users", ["users-round"] = "users", ["user-plus"] = "users", ["person-standing"] = "user",
	settings = "gear", ["settings-2"] = "gear", cog = "gear", sliders = "gear", ["sliders-horizontal"] = "gear", gauge = "gear",
	wrench = "wrench", hammer = "wrench", ["pocket-knife"] = "wrench", construction = "wrench", package = "cube", box = "cube", boxes = "cube",
	crosshair = "target", target = "target", locate = "target", ["locate-fixed"] = "target", focus = "target", radar = "target", scan = "target",
	swords = "sword", sword = "sword", axe = "sword", skull = "target", ghost = "smile", smile = "smile", laugh = "smile",
	shield = "shield", ["shield-check"] = "shield", ["shield-alert"] = "shield", ["shield-half"] = "shield", ["shield-plus"] = "shield",
	zap = "bolt", bolt = "bolt", flame = "bolt", rocket = "bolt", sparkles = "bolt", wand = "bolt", ["wand-sparkles"] = "bolt", activity = "list",
	car = "car", ["car-front"] = "car", truck = "car", plane = "car", tractor = "car", bike = "car", ship = "car", helicopter = "car",
	list = "list", ["list-checks"] = "list", ["list-todo"] = "list", ["clipboard-list"] = "list", ["scroll-text"] = "list", menu = "list",
	["layout-grid"] = "layout", layout = "layout", ["layout-dashboard"] = "layout", grid = "layout", ["panels-top-left"] = "layout",
	heart = "heart", ["heart-pulse"] = "heart", ["heart-handshake"] = "heart", pill = "heart", syringe = "heart",
	coins = "coin", coin = "coin", ["dollar-sign"] = "coin", ["circle-dollar-sign"] = "coin", gem = "coin", gift = "coin", wheat = "coin",
	["shopping-cart"] = "coin", ["shopping-bag"] = "coin", store = "coin", banknote = "coin", wallet = "coin", trophy = "coin", crown = "coin",
	map = "globe", globe = "globe", ["map-pin"] = "globe", compass = "globe", sun = "globe", earth = "globe", mountain = "globe", navigation = "globe",
	bot = "robot", cpu = "robot", play = "robot", ["circle-play"] = "robot", repeat2 = "reset", timer = "reset", clock = "reset",
	key = "key", keyboard = "key", lock = "key", ["key-round"] = "key", ["mouse-pointer"] = "key", ["mouse-pointer-click"] = "key",
	bomb = "bomb", ["bow-arrow"] = "bullet", bullet = "bullet", gun = "bullet",
	file = "file", ["file-text"] = "file", info = "file", ["book-open"] = "file", ["graduation-cap"] = "file", ["message-square"] = "file", bell = "file",
	search = "search", check = "check", ["check-circle"] = "check", ["circle-check"] = "check", ["badge-check"] = "check",
	["refresh-cw"] = "reset", ["repeat"] = "reset", ["rotate-ccw"] = "reset", ["rotate-cw"] = "reset", ["git-branch"] = "layout",
	dices = "cube", dice = "cube", palette = "eye", paintbrush = "eye", brush = "eye", image = "eye", ["trending-up"] = "robot", server = "globe",
	route = "globe", navigation = "globe", orbit = "globe", wind = "globe", snowflake = "globe", ["cloud-rain"] = "globe", mountain = "globe",
	egg = "coin", trophy = "coin", award = "coin", landmark = "coin", ["badge-dollar-sign"] = "coin", store = "coin",
	radar = "target", scan = "target", flag = "target", move = "bolt", footprints = "bolt", dumbbell = "heart",
	["mouse-pointer-click"] = "key", ["volume-2"] = "key", radio = "key", ["flask-conical"] = "bomb", bug = "bomb",
	["eye-off"] = "eye", video = "eye", ["video-off"] = "eye", camera = "eye", ["scan-eye"] = "eye",
	["user-cog"] = "user", shirt = "user", ["paw-print"] = "smile", bird = "smile", handshake = "users",
	["triangle-alert"] = "shield", ["shield-off"] = "shield", ["circle-plus"] = "check", plus = "check", ["check-check"] = "check",
	puzzle = "cube", inbox = "cube", monitor = "layout", layers = "layout", ["list-ordered"] = "list", ["arrow-right-left"] = "reset",
}

for name, icon in {
	fish = "fish", anchor = "fish", skull = "skull", snowflake = "snowflake", wind = "wind", mountain = "flag",
	["mountain-snow"] = "flag", flag = "flag", route = "pin", ["map-pin"] = "pin", map = "pin", bird = "bird", dumbbell = "dumbbell",
	flame = "flame", moon = "moon", swords = "swords", compass = "compass", award = "trophy", trophy = "trophy", medal = "trophy",
	activity = "pulse", ["heart-pulse"] = "pulse", navigation = "navigate", ["navigation-2"] = "navigate", footprints = "navigate",
} do
	LucideIcons[name] = icon
end

local function blossomIcon(name)
	if type(name) ~= "string" or name == "" then return "cube" end
	if string.find(name, "rbxasset", 1, true) then return name end
	local picked = pickIcon(name)
	if string.sub(picked, 1, 7) == "lucide:" then return picked end
	if string.sub(picked, 1, 7) == "vector:" then return Icons[string.sub(picked, 8)] and picked or "cube" end
	if Icons[picked] then return picked end
	return LucideIcons[name] or LucideIcons[string.lower(name)] or "cube"
end

local SchemeKeys = {
	BackgroundColor = "Background", MainColor = "Inline", AccentColor = "Accent", OutlineColor = "Outline",
	FontColor = "Text", DarkColor = "Tab", SecondaryColor = "Element", InactiveColor = "InactiveText",
}

local function parseKey(name)
	if typeof(name) == "EnumItem" then return name end
	if type(name) ~= "string" or name == "" or name == "None" then return nil end
	local mouse = { MB1 = "MouseButton1", MB2 = "MouseButton2", MB3 = "MouseButton3" }
	local input = mouse[name] or (string.find(name, "MouseButton", 1, true) and name)
	if input then
		local ok, value = pcall(function() return Enum.UserInputType[input] end)
		return ok and value or nil
	end
	local ok, value = pcall(function() return Enum.KeyCode[name] end)
	return ok and value or nil
end

local function keyString(key)
	if not key then return "None" end
	local short = { MouseButton1 = "MB1", MouseButton2 = "MB2", MouseButton3 = "MB3" }
	return short[key.Name] or key.Name
end

function Blossom.Obsidian(defaults)
	defaults = defaults or {}
	local Library = {
		Options = {}, Toggles = {}, Registry = {}, Unloaded = false, Toggled = true, CornerRadius = 6,
		IsMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled,
		ForceCheckbox = false, ShowCustomCursor = false, ShowToggleFrameInKeybinds = true, NotifySide = "Left",
		Blossom = Blossom,
	}
	local Options, Toggles = Library.Options, Library.Toggles
	local win, WindowObject
	local boxes, unloadCallbacks, connections = {}, {}, {}
	local lastCategory

	Library.Registry = setmetatable({}, {
		__index = function(_, inst)
			if not Bound[inst] then return nil end
			return setmetatable({}, {
				__index = function(_, prop)
					local source = Bound[inst] and Bound[inst][prop]
					if type(source) ~= "string" then return source end
					for key, mapped in pairs(SchemeKeys) do
						if mapped == source then return key end
					end
					return source
				end,
				__newindex = function(_, prop, key)
					if key == nil then
						unbind(inst, prop)
					elseif type(key) == "function" then
						bind(inst, prop, key)
					elseif SchemeKeys[key] then
						bind(inst, prop, SchemeKeys[key])
					end
				end,
			})
		end,
	})

	Library.Scheme = setmetatable({}, {
		__index = function(_, key)
			if key == "Font" then return fontOf(Enum.FontWeight.Medium) end
			if key == "RedColor" then return RGB(255, 88, 88) end
			if key == "WhiteColor" then return Color3.new(1, 1, 1) end
			local mapped = SchemeKeys[key]
			return mapped and Current[mapped] or nil
		end,
	})

	function Library:SafeCallback(callback, ...)
		if type(callback) ~= "function" then return end
		local ok, err = pcall(callback, ...)
		if not ok then warn("[Blossom] callback error: " .. tostring(err)) end
	end

	function Library:AddToRegistry(inst, props)
		for prop, key in pairs(props or {}) do
			if key == "Font" then
				pcall(function() inst[prop] = fontOf(Enum.FontWeight.Medium) end)
			elseif type(key) == "function" then
				bind(inst, prop, key)
			elseif SchemeKeys[key] then
				bind(inst, prop, SchemeKeys[key])
			end
		end
	end

	function Library:RemoveFromRegistry(inst)
		forget(inst)
	end

	function Library:UpdateColorsUsingRegistry() end
	function Library:SetDPIScale() end
	function Library:SetNotifySide(side) self.NotifySide = side end
	function Library:SetCornerRadius() end
	function Library:SetFont(name)
		if type(name) ~= "string" or name == "" then return end
		defaults.Font = name
		if win then win:SetFont(name) end
	end
	function Library:GetCustomIcon() return nil end
	function Library:OnUnload(callback) table.insert(unloadCallbacks, callback) end

	function Library:Notify(info, duration, kind)
		local text, time
		if type(info) == "table" then
			local description = info.Description ~= nil and tostring(info.Description) or ""
			text = description ~= "" and description or info.Title or info.Text
			time = info.Time or info.Duration
			kind = info.Type or (info.Error and "error") or kind
		else
			text, time = info, duration
		end
		text = tostring(text or "")
		if not win then
			print("[nobulem.wtf] " .. text)
			return
		end
		if typeof(time) ~= "number" then time = kind == "error" and 5 or 4 end
		pcall(win.Notify, win, { Text = text, Duration = time, Type = kind })
	end

	function Library:NotifyError(info, duration)
		if type(info) == "table" then
			info.Type = "error"
			return self:Notify(info)
		end
		return self:Notify(info, duration, "error")
	end

	function Library:Toggle(visible)
		if not win then return end
		if visible == nil then win:Toggle() else win:SetVisible(visible == true) end
	end

	function Library:Unload()
		if self.Unloaded then return end
		self.Unloaded = true
		for _, callback in ipairs(unloadCallbacks) do self:SafeCallback(callback) end
		for _, connection in ipairs(connections) do pcall(function() connection:Disconnect() end) end
		if win then pcall(win.Destroy, win) end
	end

	function Library:MakeLine(parent, props)
		local line = new("Frame", { Bg = "Outline", Size = Dim2(1, 0, 0, 1) }, parent)
		for key, value in pairs(props or {}) do pcall(function() line[key] = value end) end
		return line
	end

	function Library:AddOutline(inst)
		local stroke = new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 1 }, inst)
		bind(stroke, "Color", "Outline")
		return stroke
	end

	function Library:AddDraggableLabel(info)
		local proxy = { Visible = true }
		function proxy:SetVisible(visible)
			self.Visible = visible
		end
		function proxy:SetText() end
		return proxy
	end

	function Library:AddDraggableMenu(title)
		local holder = new("Frame", { Name = tostring(title), Bg = "Background", Radius = Metrics.FloatRadius, Border = "Outline", Active = true, AutomaticSize = Enum.AutomaticSize.Y, Size = Offset(180, 0), ZIndex = 5 }, win.Screen)
		new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 8) }, holder)
		new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
		local header = new("Frame", { Name = "Header", Size = Dim2(1, 0, 0, 22), LayoutOrder = -1000 }, holder)
		new("Frame", { Bg = "Accent", Position = Offset(0, 5), Size = Offset(2, 12), Radius = Metrics.SmallRadius }, header)
		label(header, { Text = tostring(title), X = 9, RowH = 22, TextSize = 13, Weight = Enum.FontWeight.SemiBold })
		new("Frame", { Bg = "Outline", AnchorPoint = Vec2(0, 1), Position = Dim2(0, 0, 1, 2), Size = Dim2(1, 0, 0, 1) }, header)
		local container = new("Frame", { Name = "Container", AutomaticSize = Enum.AutomaticSize.Y, Size = Dim2(1, 0, 0, 0), LayoutOrder = 0 }, holder)
		local layout = new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder }, container)
		local function fitWidth()
			local width = math.max(160, math.ceil(layout.AbsoluteContentSize.X))
			if holder.Size.X.Offset ~= width + 20 then holder.Size = Offset(width + 20, 0) end
		end
		layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fitWidth)
		fitWidth()
		holder.Position = Offset(math.floor(win.Screen.AbsoluteSize.X - 270), 80)
		win:_makeDraggable(holder, holder)
		return holder, container
	end

	local function boxShown(box)
		while box do
			if not box.Active then return false end
			box = box.Parent
		end
		return true
	end

	local function applyItem(item)
		local show = item.UserVisible ~= false and boxShown(item.Box)
		if item.Visible == show then return false end
		item.Visible = show
		item.Frame.Visible = show
		return true
	end

	local function refreshDeps()
		for _, box in ipairs(boxes) do
			local active = true
			for _, dep in ipairs(box.Deps) do
				local element, expected = dep[1], dep[2]
				local current = element and element.Value
				if type(expected) == "function" then
					if not expected(current) then active = false break end
				elseif type(current) == "table" and type(expected) ~= "table" then
					if not current[expected] then active = false break end
				elseif current ~= expected then
					active = false
					break
				end
			end
			box.Active = active
		end
		local dirty = {}
		for _, box in ipairs(boxes) do
			for _, item in ipairs(box.Items) do
				if applyItem(item) then dirty[item.Section] = true end
			end
		end
		for section in pairs(dirty) do section:Layout(true) end
	end
	Library.UpdateDependencyBoxes = refreshDeps

	local function setDisabled(item, disabled)
		if disabled and not item.Blocker then
			item.Blocker = new("TextButton", { Bg = "Inline", BackgroundTransparency = 0.4, Position = Offset(-4, -2), Size = Dim2(1, 8, 1, 4), ZIndex = 9 }, item.Frame)
		elseif not disabled and item.Blocker then
			item.Blocker:Destroy()
			item.Blocker = nil
		end
	end

	local function fitLabel(section, item, inst)
		inst.TextTruncate = Enum.TextTruncate.None
		inst.TextWrapped = true
		local measuring, pending = false, false
		local fit
		fit = function()
			local rich = string.find(inst.Text, "<%a") ~= nil or string.find(inst.Text, "</", 1, true) ~= nil
			if inst.RichText ~= rich then inst.RichText = rich end
			if inst.AbsoluteSize.X <= 0 then return end
			if measuring then pending = true return end
			measuring, pending = true, false
			task.spawn(function()
				local ok, bounds = pcall(function()
					local params = Instance.new("GetTextBoundsParams")
					params.Text = inst.ContentText ~= "" and inst.ContentText or inst.Text
					params.Font = inst.FontFace
					params.Size = inst.TextSize
					params.Width = inst.AbsoluteSize.X
					return game:GetService("TextService"):GetTextBoundsAsync(params)
				end)
				measuring = false
				if pending then return fit() end
				local height = math.max(Metrics.Row, math.ceil(ok and bounds.Y or inst.TextBounds.Y) + 3)
				if item.Height == height then return end
				item.Height = height
				item.Frame.Size = Dim2(1, 0, 0, height)
				inst.Size = Dim2(inst.Size.X.Scale, inst.Size.X.Offset, 0, height)
				section:Layout(true)
			end)
		end
		inst:GetPropertyChangedSignal("Text"):Connect(fit)
		inst:GetPropertyChangedSignal("TextSize"):Connect(fit)
		inst:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	end

	local function playerNames(exclude)
		local names = {}
		for _, player in ipairs(Players:GetPlayers()) do
			if not (exclude and player == Players.LocalPlayer) then table.insert(names, player.Name) end
		end
		table.sort(names)
		return names
	end

	local makeContainer

	local function element(object, container, idx, store, kind, callback, items)
		object.Type = kind
		object.Changed = {}
		object.Items = items or { object.Item }
		for _, item in ipairs(object.Items) do
			item.Box = container.Box
			if container.Box then table.insert(container.Box.Items, item) end
		end
		object.Callback = function(...)
			if callback then Library:SafeCallback(callback, ...) end
			for _, fn in ipairs(object.Changed) do Library:SafeCallback(fn, ...) end
			refreshDeps()
		end
		function object:OnChanged(fn) table.insert(self.Changed, fn) end
		function object:SetVisible(visible)
			local dirty = false
			for _, item in ipairs(self.Items) do
				item.UserVisible = visible ~= false
				if applyItem(item) then dirty = true end
			end
			if dirty then container.Section:Layout(true) end
		end
		function object:SetDisabled(disabled)
			self.Disabled = disabled == true
			for _, item in ipairs(self.Items) do setDisabled(item, self.Disabled) end
		end
		if idx ~= nil then store[idx] = object end
		object.Idx = idx
		return object
	end

	local function setup(object, info)
		if info.Visible == false then object:SetVisible(false) else
			for _, item in ipairs(object.Items) do applyItem(item) end
		end
		if info.Disabled then object:SetDisabled(true) end
	end

	local function addColor(container, item, idx, info)
		info = info or {}
		local color = attachColor(container.Section, item, { Default = info.Default or Color3.new(1, 1, 1), Alpha = info.Transparency or 0 })
		color.Type = "ColorPicker"
		color.Transparency = color.Alpha
		color.Changed = {}
		local callback = info.Callback
		color.Callback = function(value, alpha)
			color.Transparency = color.Alpha
			if callback then Library:SafeCallback(callback, value, alpha) end
			for _, fn in ipairs(color.Changed) do Library:SafeCallback(fn, value, alpha) end
		end
		function color:OnChanged(fn) table.insert(self.Changed, fn) end
		function color:SetValueRGB(value, transparency) self:Set(value, transparency) end
		function color:SetValue(value, transparency)
			if typeof(value) == "Color3" then
				self:Set(value, transparency)
			elseif type(value) == "table" then
				self:Set(Color3.fromHSV(value[1] or 0, value[2] or 0, value[3] or 1), transparency)
			end
		end
		if idx ~= nil then
			Options[idx] = color
			win.Flags[idx] = color
			color.Owner, color.Suffix = item, info.Title or "Color"
			color.Flag = idx
		end
		return color
	end

	local function addKey(container, item, idx, info, toggle)
		info = info or {}
		local picker = {
			Type = "KeyPicker", Mode = info.Mode or "Toggle", Toggled = false, Changed = {}, Clicked = {},
			SyncToggleState = info.SyncToggleState == true, Text = info.Text,
		}
		if idx == "MenuKeybind" then
			local key = parseKey(info.Default) or win.MenuKey
			win.MenuKey = key
			picker.Value = keyString(key)
			function picker:GetState() return false end
			function picker:SetValue(value)
				local nextKey = parseKey(type(value) == "table" and value[1] or value)
				if nextKey then win.MenuKey = nextKey self.Value = keyString(nextKey) end
			end
			function picker:OnChanged(fn) table.insert(self.Changed, fn) end
			function picker:OnClick(fn) table.insert(self.Clicked, fn) end
			Options[idx] = picker
			return picker
		end
		local blossomMode = picker.Mode == "Hold" and "Hold" or "Toggle"
		local keybind
		if info.NoUI then
			keybind = { Key = parseKey(info.Default), Mode = blossomMode, Name = info.Text or idx, Listening = false }
			function keybind.Refresh() if keybind.OnKeyChanged then keybind.OnKeyChanged() end end
			function keybind:Set(key) keybind.Key = key keybind.Refresh() end
			table.insert(win.Binds, keybind)
		else
			keybind = attachKeybind(container.Section, item, { Key = parseKey(info.Default), Mode = blossomMode, Name = info.Text or (toggle and item.Name) or idx })
		end
		picker.Bind = keybind
		picker.Value = keyString(keybind.Key)
		local function mode()
			if picker.Mode == "Always" then return "Always" end
			return keybind.Mode
		end
		local function fireClicked(state)
			if info.Callback then Library:SafeCallback(info.Callback, state) end
			for _, fn in ipairs(picker.Clicked) do Library:SafeCallback(fn, state) end
		end
		keybind.OnPress = function()
			local current = mode()
			if toggle and picker.SyncToggleState then
				if current == "Hold" then toggle:SetValue(true) else toggle:SetValue(not toggle.Value) end
				picker.Toggled = toggle.Value
			elseif current == "Toggle" then
				picker.Toggled = not picker.Toggled
			else
				picker.Toggled = true
			end
			if not toggle then win:SetHotkeyActive(keybind, picker.Toggled) end
			fireClicked(picker.Toggled)
		end
		keybind.OnRelease = function()
			if mode() ~= "Hold" then return end
			if toggle and picker.SyncToggleState then toggle:SetValue(false) end
			picker.Toggled = false
			if not toggle then win:SetHotkeyActive(keybind, false) end
			fireClicked(false)
		end
		keybind.OnKeyChanged = function()
			picker.Value = keyString(keybind.Key)
			if toggle then
				win:SetHotkeyActive(keybind, toggle.Value)
			elseif keybind.Chip then
				win:SetHotkeyActive(keybind, picker.Toggled)
			end
			if info.ChangedCallback then Library:SafeCallback(info.ChangedCallback, keybind.Key) end
			for _, fn in ipairs(picker.Changed) do Library:SafeCallback(fn, keybind.Key) end
		end
		if toggle then
			toggle.Keybind = keybind
			win:SetHotkeyActive(keybind, toggle.Value)
		end
		function picker:GetState()
			local current = mode()
			if current == "Always" then return true end
			if current == "Hold" then
				local key = keybind.Key
				if not key then return false end
				if UserInputService:GetFocusedTextBox() then return false end
				if key.EnumType == Enum.UserInputType then return UserInputService:IsMouseButtonPressed(key) end
				return UserInputService:IsKeyDown(key)
			end
			if toggle and picker.SyncToggleState then return toggle.Value end
			return picker.Toggled
		end
		function picker:SetValue(value)
			local key, newMode = value, nil
			if type(value) == "table" then key, newMode = value[1], value[2] end
			if newMode then
				picker.Mode = newMode
				keybind.Mode = newMode == "Hold" and "Hold" or "Toggle"
			end
			keybind:Set(parseKey(key))
		end
		function picker:OnChanged(fn) table.insert(self.Changed, fn) end
		function picker:OnClick(fn) table.insert(self.Clicked, fn) end
		function picker:Update() end
		function picker:SetText(text) keybind.Name = text end
		if idx ~= nil then
			Options[idx] = picker
			if not info.NoUI then
				win.Flags[idx] = keybind
				keybind.Owner, keybind.Suffix = item, "Key"
				keybind.Flag = idx
			end
		end
		return picker
	end

	local function inlineMethods(object, container, toggle)
		function object:AddColorPicker(idx, info)
			addColor(container, self.Item, idx, info)
			return self
		end
		function object:AddKeyPicker(idx, info)
			addKey(container, self.Item, idx, info, toggle and self or nil)
			return self
		end
	end

	makeContainer = function(section, box)
		local container = { Section = section, Box = box }

		function container:AddToggle(idx, info)
			info = info or {}
			local toggle = section:Toggle({ Name = info.Text or tostring(idx), Default = info.Default == true, Flag = idx, NoSave = info.NoSave })
			element(toggle, self, idx, Toggles, "Toggle", info.Callback)
			toggle.Text = info.Text
			function toggle:SetValue(value)
				value = value == true
				if value == self.Value then
					self.Callback(self.Value)
				else
					self:Set(value)
				end
			end
			function toggle:SetText(text) setText(self.Item.Label, text) end
			inlineMethods(toggle, self, true)
			setup(toggle, info)
			return toggle
		end
		container.AddCheckbox = container.AddToggle

		function container:AddSlider(idx, info)
			info = info or {}
			local minimum, maximum = info.Min or 0, info.Max or 100
			local slider = section:Slider({
				Name = info.Text or tostring(idx), Min = minimum, Max = maximum, Default = info.Default or minimum,
				Decimals = info.Rounding or 0, Suffix = info.Suffix, Flag = idx, NoSave = info.NoSave,
			})
			element(slider, self, idx, Options, "Slider", info.Callback)
			slider.Min, slider.Max, slider.Rounding = minimum, maximum, info.Rounding or 0
			function slider:SetValue(value) self:Set(tonumber(value) or self.Value) end
			function slider:SetText() end
			function slider:SetMin() end
			function slider:SetMax() end
			function slider:SetSuffix() end
			setup(slider, info)
			return slider
		end

		function container:AddDropdown(idx, info)
			info = info or {}
			local values = info.Values or {}
			if info.SpecialType == "Player" then values = playerNames(info.ExcludeLocalPlayer) end
			local default = info.Default
			if info.Multi then
				local list = {}
				if type(default) == "table" then
					for key, value in pairs(default) do
						if type(key) == "number" then
							table.insert(list, type(value) == "number" and values[value] or value)
						elseif value then
							table.insert(list, key)
						end
					end
				elseif default ~= nil then
					table.insert(list, type(default) == "number" and values[default] or default)
				end
				default = list
			elseif type(default) == "number" and values[default] ~= nil and not table.find(values, default) then
				default = values[default]
			end
			local dropdown = section:Dropdown({
				Name = info.Text or tostring(idx), Options = values, Default = default, Multi = info.Multi == true,
				MaxRows = 8, Flag = idx, NoSave = info.NoSave, Search = info.Searchable,
			})
			element(dropdown, self, idx, Options, "Dropdown", info.Callback)
			dropdown.Values = values
			dropdown.Text = info.Text
			function dropdown:SetValue(value)
				if self.Multi then
					local list = {}
					if type(value) == "table" then
						for key, on in pairs(value) do
							if type(key) == "number" then table.insert(list, on) elseif on then table.insert(list, key) end
						end
					elseif value ~= nil then
						table.insert(list, value)
					end
					self:Set(list)
				else
					self:Set(value)
				end
			end
			function dropdown:SetValues(list)
				self.Values = list or {}
				self:SetOptions(self.Values)
			end
			function dropdown:AddValues(list)
				local merged = table.clone(self.Values)
				for _, value in ipairs(type(list) == "table" and list or { list }) do
					if not table.find(merged, value) then table.insert(merged, value) end
				end
				self:SetValues(merged)
			end
			function dropdown:GetActiveValues()
				if not self.Multi then return self.Value ~= nil and 1 or 0 end
				local list = {}
				for option, on in pairs(self.Value) do if on then table.insert(list, option) end end
				return list
			end
			function dropdown:SetText(text) setText(self.Item.Frame:FindFirstChildOfClass("TextLabel"), text) end
			function dropdown:SetDisabledValues() end
			if info.SpecialType == "Player" then
				local function refresh() dropdown:SetValues(playerNames(info.ExcludeLocalPlayer)) end
				table.insert(connections, Players.PlayerAdded:Connect(refresh))
				table.insert(connections, Players.PlayerRemoving:Connect(function() task.defer(refresh) end))
			end
			setup(dropdown, info)
			return dropdown
		end

		function container:AddInput(idx, info)
			info = info or {}
			local items = {}
			if info.Text and info.Text ~= "" then
				local caption = section:Label({ Name = info.Text })
				table.insert(items, caption.Item)
			end
			local box = section:Textbox({ Name = info.Text or tostring(idx), Placeholder = info.Placeholder or info.Text or "", Default = tostring(info.Default or ""), Flag = idx, NoSave = info.NoSave })
			table.insert(items, box.Item)
			local callback = info.Callback
			local last = box.Value
			element(box, self, idx, Options, "Input", function(value)
				if info.Numeric and value ~= "" and not tonumber(value) then
					box.Instance.Text = last
					box.Value = last
					return
				end
				if info.MaxLength and #value > info.MaxLength then
					value = string.sub(value, 1, info.MaxLength)
					box.Instance.Text = value
					box.Value = value
				end
				last = value
				if callback then callback(value) end
			end, items)
			box.Instance.ClearTextOnFocus = info.ClearTextOnFocus == true
			if not info.Finished then
				box.Instance:GetPropertyChangedSignal("Text"):Connect(function()
					if box.Instance:IsFocused() and box.Instance.Text ~= box.Value then
						box.Value = box.Instance.Text
						box.Callback(box.Value)
					end
				end)
			end
			function box:SetValue(value) self:Set(tostring(value or "")) end
			function box:SetText() end
			setup(box, info)
			return box
		end
		container.AddTextbox = container.AddInput

		function container:AddButton(a, b)
			local info = type(a) == "table" and a or { Text = a, Func = b }
			local button = section:Button({ Name = info.Text or "Button" })
			element(button, self, info.Idx, Options, "Button", nil)
			local caption = button.Instance:FindFirstChildOfClass("TextLabel")
			local armed = false
			button.Text = info.Text
			button.Func = info.Func or info.Callback
			button.Callback = function()
				if button.Disabled then return end
				if info.DoubleClick and not armed then
					armed = true
					if caption then setText(caption, "Are you sure?") end
					task.delay(2, function()
						if armed then
							armed = false
							if caption then setText(caption, button.Text) end
						end
					end)
					return
				end
				if armed and caption then setText(caption, button.Text) end
				armed = false
				Library:SafeCallback(button.Func)
				refreshDeps()
			end
			function button:SetText(text)
				self.Text = text
				if caption then setText(caption, text) end
			end
			function button:AddButton(...) return container:AddButton(...) end
			setup(button, info)
			return button
		end

		function container:AddLabel(a, b)
			local idx, info
			if type(a) == "table" then
				info = a
			elseif type(b) == "table" then
				idx, info = a, b
			else
				info = { Text = a, DoesWrap = b }
			end
			local object = section:Label({ Name = tostring(info.Text or "") })
			element(object, self, idx, Options, "Label", nil)
			object.Text = info.Text
			fitLabel(section, object.Item, object.Instance)
			function object:SetText(text)
				text = tostring(text or "")
				if self.Text == text then return end
				self.Text = text
				self:Set(text)
			end
			inlineMethods(object, self, false)
			setup(object, info)
			return object
		end

		function container:AddDivider()
			local item = section:Divider()
			local object = { Item = item }
			element(object, self, nil, Options, "Divider", nil)
			return object
		end

		function container:AddImage(idx, info)
			info = info or {}
			local height = info.Height or 200
			local item = section:_item(height, "Image", nil, false)
			local image = new("ImageLabel", {
				Size = Dim2(1, 0, 1, 0), Image = info.Image or "", ScaleType = info.ScaleType or Enum.ScaleType.Fit,
				ImageColor3 = info.Color or Color3.new(1, 1, 1), ImageTransparency = info.Transparency or 0, Radius = Metrics.Radius,
			}, item.Frame)
			if info.RectOffset then image.ImageRectOffset = info.RectOffset end
			if info.RectSize then image.ImageRectSize = info.RectSize end
			local object = { Item = item, Instance = image, Image = image }
			element(object, self, idx, Options, "Image", nil)
			function object:SetImage(value) image.Image = value end
			function object:SetColor(value) image.ImageColor3 = value end
			function object:SetHeight(value)
				item.Height = value
				item.Frame.Size = Dim2(1, 0, 0, value)
				section:Layout(true)
			end
			setup(object, info)
			return object
		end

		function container:AddViewport(idx, info)
			info = info or {}
			local height = info.Height or 200
			local item = section:_item(height, "Viewport", nil, false)
			local frame = new("Frame", { Bg = "Element", Position = Offset(1, 1), Size = Dim2(1, -2, 1, -2), Radius = Metrics.Radius, Border = "Outline" }, item.Frame)
			local viewport = new("ViewportFrame", { Size = Dim2(1, 0, 1, 0), BackgroundTransparency = 1, Ambient = Color3.fromRGB(200, 200, 200), LightColor = Color3.new(1, 1, 1) }, frame)
			local camera = info.Camera or Instance.new("Camera")
			camera.Parent = viewport
			viewport.CurrentCamera = camera
			local object = { Item = item, Viewport = viewport, Camera = camera, Object = nil, Interactive = info.Interactive == true }
			element(object, self, idx, Options, "Viewport", nil)
			function object:SetObject(model, clone)
				if self.Object and self.Object.Parent == viewport then self.Object:Destroy() end
				if model and clone then model = model:Clone() end
				self.Object = model
				if model then model.Parent = viewport end
				if info.AutoFocus ~= false then self:Focus() end
			end
			function object:SetCamera(newCamera)
				self.Camera = newCamera
				newCamera.Parent = viewport
				viewport.CurrentCamera = newCamera
			end
			function object:Focus()
				local model = self.Object
				if not model then return end
				local ok, cframe, size = pcall(function()
					if model:IsA("Model") then return model:GetBoundingBox() end
					return model.CFrame, model.Size
				end)
				if not ok then return end
				local radius = math.max(size.Magnitude / 2, 0.5)
				local distance = radius / math.tan(math.rad((self.Camera.FieldOfView or 70) / 2)) * 1.15
				self.Camera.CFrame = CFrame.lookAt(cframe.Position + Vector3.new(0, radius * 0.15, -distance), cframe.Position)
			end
			function object:SetInteractive(value) self.Interactive = value == true end
			function object:SetHeight(value)
				item.Height = value
				item.Frame.Size = Dim2(1, 0, 0, value)
				section:Layout(true)
			end
			function object:Destroy()
				item.Frame:Destroy()
				local index = table.find(section.Items, item)
				if index then table.remove(section.Items, index) end
				section:Layout(true)
			end
			viewport.InputBegan:Connect(function(input)
				if not object.Interactive or not isClick(input) then return end
				local last = mousePos()
				beginDrag(function(point)
					local model = object.Object
					local delta = point - last
					last = point
					if not model then return end
					local ok, center = pcall(function()
						if model:IsA("Model") then return model:GetBoundingBox().Position end
						return model.Position
					end)
					if not ok then return end
					local cam = object.Camera
					local offset = cam.CFrame.Position - center
					local turned = CFrame.Angles(0, -math.rad(delta.X * 0.6), 0) * offset
					cam.CFrame = CFrame.lookAt(center + turned, center)
				end)
			end)
			if info.Object then object:SetObject(info.Object, info.Clone ~= false) end
			setup(object, info)
			return object
		end

		function container:AddDependencyBox()
			local depBox = { Parent = box, Items = {}, Deps = {}, Active = true }
			table.insert(boxes, depBox)
			local inner = makeContainer(section, depBox)
			function inner:SetupDependencies(deps)
				depBox.Deps = deps or {}
				refreshDeps()
			end
			return inner
		end
		container.AddDependencyGroupbox = container.AddDependencyBox

		function container:SetupDependencies(deps)
			if box then
				box.Deps = deps or {}
				refreshDeps()
			end
		end

		function container:Resize() end

		setmetatable(container, {
			__index = function(self, key)
				if key ~= "Container" then return nil end
				local item = section:_item(Metrics.Row, "Custom", nil, false)
				item.Box = box
				if box then table.insert(box.Items, item) end
				local frame = item.Frame
				local layout = new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, frame)
				local function fit()
					local height = math.max(1, math.ceil(layout.AbsoluteContentSize.Y))
					if item.Height == height then return end
					item.Height = height
					frame.Size = Dim2(1, 0, 0, height)
					section:Layout(true)
				end
				layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
				frame.DescendantAdded:Connect(function(inst)
					if inst:IsA("ScrollingFrame") then win.WheelBlockers[inst] = true end
				end)
				rawset(self, "Container", frame)
				return frame
			end,
		})
		function container:SetVisible(visible) section.Root.Visible = visible ~= false end

		return container
	end

	local function makeTab(tab)
		local Tab = { Blossom = tab, Name = tab.Name }
		function Tab:AddLeftGroupbox(name, icon)
			return makeContainer(tab:Section({ Name = name, Icon = blossomIcon(icon), Side = 1 }), nil)
		end
		function Tab:AddRightGroupbox(name, icon)
			return makeContainer(tab:Section({ Name = name, Icon = blossomIcon(icon), Side = 2 }), nil)
		end
		Tab.AddGroupbox = function(self, info)
			info = type(info) == "table" and info or { Name = info }
			return makeContainer(tab:Section({ Name = info.Name, Icon = blossomIcon(info.IconName or info.Icon), Side = info.Side == 2 and 2 or 1 }), nil)
		end
		local function tabbox(side, name)
			local holder = {}
			function holder:AddTab(tabName, icon)
				return makeContainer(tab:Section({ Name = tabName, Description = name, Icon = blossomIcon(icon), Side = side }), nil)
			end
			return holder
		end
		function Tab:AddLeftTabbox(name) return tabbox(1, name) end
		function Tab:AddRightTabbox(name) return tabbox(2, name) end
		function Tab:UpdateWarningBox() end
		function Tab:SetVisible() end
		function Tab:Show() win:SelectTab(tab) end
		return Tab
	end

	function Library:CreateWindow(info)
		info = info or {}
		local camera = workspace.CurrentCamera
		local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
		local width = math.clamp(math.floor(view.X - 40), 480, defaults.Width or 700)
		local height = math.clamp(math.floor(view.Y - 40), 300, defaults.Height or 540)
		local build = defaults.Build or info.Footer or ""
		win = Blossom.new({
			Title = defaults.Title or info.Title or "Blossom", Logo = defaults.Logo or info.Icon,
			Script = defaults.Script or info.Title or "Blossom", Build = build, Theme = defaults.Theme, Snow = defaults.Snow,
			Font = defaults.Font or info.Font, ThemeLogos = defaults.ThemeLogos or defaults.EventLogos, EventLogo = defaults.EventLogo,
			ConfigFolder = defaults.ConfigFolder, CloudUrl = defaults.CloudUrl, ManualAutoload = true, MenuKey = parseKey(defaults.MenuKey),
			TouchButton = true, HotkeysWhenUsed = true, LateConfigFolder = defaults.ConfigFolder == nil,
			Size = Vector2.new(width, height), MinSize = Vector2.new(math.min(520, width), math.min(380, height)),
		})
		if defaults.Parent then pcall(function() win.Screen.Parent = defaults.Parent end) end
		Library.Window = win
		Library.ScreenGui = win.Screen
		Library.KeybindFrame = win.Hotkeys
		Library.Toggled = not win.Quiet
		local setVisible = win.SetVisible
		win.SetVisible = function(self, visible)
			setVisible(self, visible)
			Library.Toggled = self.Visible
		end
		WindowObject = { Blossom = win }
		function WindowObject:SetFooter(text)
			win:SetWatermarkBuild(text)
		end
		function WindowObject:SetThemeLogo(themeName, url)
			return win:SetThemeLogo(themeName, url)
		end
		function WindowObject:SetFont(name)
			win:SetFont(name)
		end
		function WindowObject:AddCategory(name)
			lastCategory = name
			win:Category(name)
		end
		local settingsTab
		function WindowObject:GetSettingsTab()
			if not settingsTab then
				local category = defaults.Categories and defaults.Categories[defaults.SettingsTab or "Settings"]
				if category and category ~= lastCategory then self:AddCategory(category) end
				settingsTab = makeTab(win:Tab({ Name = defaults.SettingsTab or "Settings", Icon = blossomIcon("settings") }))
			end
			return settingsTab
		end
		function WindowObject:AddTab(name, icon)
			if type(name) == "table" then name, icon = name.Name, name.Icon end
			if name == "Misc" then
				return setmetatable({}, { __index = function(_, key)
					local real = self:GetSettingsTab()
					local value = real[key]
					if type(value) == "function" then
						return function(_, ...) return value(real, ...) end
					end
					return value
				end })
			end
			local category = defaults.Categories and defaults.Categories[name]
			if category and category ~= lastCategory then self:AddCategory(category) end
			return makeTab(win:Tab({ Name = name, Icon = blossomIcon(icon) }))
		end
		function WindowObject:AddKeyTab(name, icon) return self:AddTab(name, icon) end
		function WindowObject:Toggle() win:Toggle() end
		function WindowObject:SetSize(x, y) win:SetSize(x, y) end

		if UserInputService.TouchEnabled then
			local button = new("ImageButton", {
				Name = "MenuButton", Bg = "Background", AutoButtonColor = false, Size = Offset(44, 44), Position = Offset(16, 120),
				Image = win.Logo or "", ScaleType = Enum.ScaleType.Fit, Radius = 8, Border = "Outline", ZIndex = 60,
			}, win.Screen)
			if win.Logo then
				win:_trackLogo(button)
				win:_refreshLogo()
				new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, button)
			else
				makeIcon(button, "logo", 24, "Accent", "Background", { Position = Offset(10, 10) })
			end
			button.InputBegan:Connect(function(input)
				if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
				local start, origin, moved = input.Position, button.Position, false
				local move, done
				move = UserInputService.InputChanged:Connect(function(change)
					if change.UserInputType ~= Enum.UserInputType.Touch and change.UserInputType ~= Enum.UserInputType.MouseMovement then return end
					local delta = change.Position - start
					if delta.Magnitude > 6 then moved = true end
					if moved then button.Position = Offset(origin.X.Offset + delta.X, origin.Y.Offset + delta.Y) end
				end)
				done = input.Changed:Connect(function()
					if input.UserInputState ~= Enum.UserInputState.End then return end
					move:Disconnect()
					done:Disconnect()
					if not moved then win:Toggle() end
				end)
			end)
			Library.MobileButton = button
		end

		task.delay(0.6, function()
			if win and win.Hotkeys then win:_settleHotkeys() end
		end)
		return WindowObject
	end

	local SaveManager = { Folder = "Blossom", SubFolder = "", Ignore = {} }
	function SaveManager:SetLibrary() end
	function SaveManager:IgnoreThemeSettings() end
	function SaveManager:SetIgnoreIndexes(list)
		for _, idx in ipairs(list or {}) do self.Ignore[idx] = true end
	end
	function SaveManager:SetFolder(folder) self.Folder = folder end
	function SaveManager:SetSubFolder(folder) self.SubFolder = folder end

	function SaveManager:_migrate(oldFolder)
		if not (hasFileApi() and typeof(listfiles) == "function" and typeof(isfolder) == "function") then return end
		if not isfolder(oldFolder) or #win:ListConfigs() > 0 then return end
		local moved = 0
		for _, file in ipairs(listfiles(oldFolder)) do
			local name = string.match(tostring(file), "([^/\\]+)%.json$")
			local ok, decoded = pcall(function() return HttpService:JSONDecode(readfile(file)) end)
			if name and ok and type(decoded) == "table" and type(decoded.objects) == "table" then
				local data = {}
				for _, saved in ipairs(decoded.objects) do
					local idx = type(saved) == "table" and saved.idx
					local target = idx and not self.Ignore[idx] and win.Flags[idx]
					if target then
						if saved.type == "Toggle" then
							data[idx] = saved.value == true
						elseif saved.type == "Slider" then
							data[idx] = tonumber(saved.value)
						elseif saved.type == "Dropdown" then
							if saved.multi and type(saved.value) == "table" then
								local list = {}
								for option, on in pairs(saved.value) do if on then table.insert(list, option) end end
								data[idx] = list
							elseif not saved.multi and saved.value ~= nil then
								data[idx] = saved.value
							end
						elseif saved.type == "ColorPicker" and type(saved.value) == "string" then
							data[idx] = { Color = saved.value, Alpha = tonumber(saved.transparency) or 0 }
						elseif saved.type == "KeyPicker" then
							local key = parseKey(saved.key)
							data[idx] = { Key = key and key.Name or false, Mode = saved.mode == "Hold" and "Hold" or "Toggle" }
						elseif saved.type == "Input" then
							data[idx] = tostring(saved.text or "")
						end
					end
				end
				ensureFolder(win.ConfigFolder)
				writefile(win:_configPath(name), HttpService:JSONEncode(data))
				moved += 1
			end
		end
		local oldAuto = oldFolder .. "/autoload.txt"
		if moved > 0 and isfile(oldAuto) and not readAutoload(win) then
			local name = readfile(oldAuto)
			if type(name) == "string" and name ~= "" and isfile(win:_configPath(name)) then writeAutoload(win, name) end
		end
	end

	function SaveManager:BuildConfigSection()
		if self.Built or not win then return end
		self.Built = true
		local base = self.Folder .. (self.SubFolder ~= "" and "/" .. self.SubFolder or "")
		if not defaults.ConfigFolder then win.ConfigFolder = base .. "/blossom" end
		pcall(self._migrate, self, self.Folder .. "/settings" .. (self.SubFolder ~= "" and "/" .. self.SubFolder or ""))
		local tab = WindowObject:GetSettingsTab()
		win:BuildSettings(tab.Blossom)
	end

	function SaveManager:LoadAutoloadConfig()
		if win then
			self:BuildConfigSection()
			win:LoadAutoload()
			refreshDeps()
		end
	end
	function SaveManager:Load(name) return win and win:LoadConfig(name) end
	function SaveManager:Save(name) if win then win:SaveConfig(name) return true end end
	function SaveManager:RefreshConfigList() return win and win:ListConfigs() or {} end

	local ThemeManager = { Folder = "Blossom" }
	function ThemeManager:SetLibrary() end
	function ThemeManager:SetFolder(folder) self.Folder = folder end
	function ThemeManager:ApplyToTab() end
	function ThemeManager:ApplyToGroupbox() end
	function ThemeManager:BuildThemeSection() end
	function ThemeManager:SetDefaultTheme(theme)
		if type(theme) == "string" and Themes[theme] and win then win:ApplyTheme(theme, true) end
	end
	function ThemeManager:ApplyTheme(theme)
		if type(theme) == "string" and Themes[theme] and win then win:ApplyTheme(theme, true) end
	end

	return Library, ThemeManager, SaveManager
end

return Blossom

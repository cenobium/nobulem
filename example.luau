--!nocheck
-- Blossom UI test script for Delta executor.
-- Loads the hosted Nobulem copy and builds a window with the main UI elements.

local REPO_RAW = "https://raw.githubusercontent.com/cenobium/nobulem/main/"
local BLOSSOM_URL = REPO_RAW .. "ui/blossom.luau?v=" .. tostring(os.time())

local fetched, source = pcall(function()
	return game:HttpGet(BLOSSOM_URL)
end)
if not fetched or type(source) ~= "string" or source == "" then
	error("[Example] Could not download " .. BLOSSOM_URL .. ": " .. tostring(source))
end

local loaded, Blossom = pcall(loadstring(source))
if not loaded or type(Blossom) ~= "table" or type(Blossom.Obsidian) ~= "function" then
	error("[Example] Blossom did not load from " .. BLOSSOM_URL)
end

local Library, ThemeManager, SaveManager = Blossom.Obsidian({
	Title = "Nobulem UI Test",
	Script = "example.luau",
	Build = "v1.0",
	Theme = "Christmas",
	Snow = false,
	Logo = "138831083704120",
})

local Window = Library:CreateWindow({
	Title = "Nobulem UI Test",
	Footer = "example.luau v1.0",
})

SaveManager:SetLibrary(Library)
SaveManager:SetFolder("nobulem")
ThemeManager:SetLibrary(Library)

Window:AddCategory("Main")
local MainTab = Window:AddTab("Main", "home")
local ComponentsTab = Window:AddTab("Components", "layout")
Window:AddCategory("Settings")
Window:GetSettingsTab()
SaveManager:BuildConfigSection()

Library:OnUnload(function()
	print("[Example] UI unloaded.")
end)

-- Main tab: left groupbox with common elements and a dependency box.
local General = MainTab:AddLeftGroupbox("General", "gear")

General:AddLabel("Blossom UI loaded from " .. BLOSSOM_URL)
General:AddDivider()

local exampleToggle = General:AddToggle("ExampleToggle", {
	Text = "Example Toggle",
	Default = false,
	Callback = function(enabled)
		print("[Example] Toggle:", enabled)
		Library:Notify({
			Title = "Example",
			Description = enabled and "Example Toggle is ON" or "Example Toggle is OFF",
			Time = 3,
		})
	end,
})
exampleToggle:AddKeyPicker("ExampleToggleKey", {
	Default = "G",
	Mode = "Toggle",
	SyncToggleState = true,
	Text = "Example Toggle",
	Callback = function(state)
		print("[Example] Toggle key:", state)
	end,
})

local Dependent = General:AddDependencyBox()
Dependent:AddSlider("ExtraSlider", {
	Text = "Extra Slider",
	Min = 0,
	Max = 10,
	Default = 5,
	Rounding = 1,
	Callback = function(value)
		print("[Example] Extra Slider:", value)
	end,
})
Dependent:SetupDependencies({ { exampleToggle, true } })

General:AddSlider("ExampleSlider", {
	Text = "Slider",
	Min = 0,
	Max = 100,
	Default = 50,
	Rounding = 0,
	Suffix = "%",
	Callback = function(value)
		print("[Example] Slider:", value)
	end,
})

General:AddDropdown("ExampleDropdown", {
	Text = "Dropdown",
	Values = { "Alpha", "Bravo", "Charlie" },
	Default = "Alpha",
	Callback = function(value)
		print("[Example] Dropdown:", value)
	end,
})

General:AddDropdown("ExampleMultiDropdown", {
	Text = "Multi Dropdown",
	Values = { "One", "Two", "Three" },
	Default = { "One" },
	Multi = true,
	Callback = function(value)
		local names = {}
		for name, on in pairs(value) do
			if on then table.insert(names, name) end
		end
		print("[Example] Multi Dropdown:", table.concat(names, ", "))
	end,
})

General:AddInput("ExampleInput", {
	Text = "Textbox",
	Placeholder = "Type here",
	Default = "",
	Callback = function(text)
		print("[Example] Textbox:", text)
	end,
})

General:AddButton({
	Text = "Send Notification",
	Func = function()
		Library:Notify({
			Title = "Example",
			Description = "Notification works.",
			Time = 3,
		})
	end,
})

-- Main tab: right groupbox with inline color picker and key picker.
local Appearance = MainTab:AddRightGroupbox("Appearance", "eye")

local colorToggle = Appearance:AddToggle("ColorToggle", {
	Text = "Custom Accent Color",
	Default = false,
	Callback = function(enabled)
		print("[Example] Color toggle:", enabled)
	end,
})
colorToggle:AddColorPicker("AccentColor", {
	Title = "Accent",
	Default = Color3.fromRGB(113, 159, 226),
	Callback = function(color, alpha)
		print("[Example] Accent color:", color, alpha)
		if Library.Window then
			Library.Window:SetThemeColor("Accent", color)
		end
	end,
})

local keyLabel = Appearance:AddLabel("Keybind:")
keyLabel:AddKeyPicker("ExampleKeybind", {
	Default = "F",
	Mode = "Toggle",
	Text = "Example Keybind",
	Callback = function(state)
		print("[Example] Keybind state:", state)
	end,
	ChangedCallback = function(key)
		print("[Example] Keybind changed:", key)
	end,
})

Appearance:AddDivider()
Appearance:AddButton({
	Text = "Switch Theme",
	Func = function()
		local nextTheme = Library.Window and Library.Window.ThemeName == "Christmas" and "Obsidian" or "Christmas"
		if Library.Window then
			Library.Window:ApplyTheme(nextTheme)
		end
		Library:Notify({
			Title = "Theme",
			Description = "Theme set to " .. tostring(nextTheme),
			Time = 3,
		})
	end,
})

-- Components tab: core Section elements, image, viewport and a tabbox.
local CoreElements = ComponentsTab:AddLeftGroupbox("Core Section Elements", "list")
local core = CoreElements.Section

core:RangeSlider({
	Name = "Range Slider",
	Min = 0,
	Max = 100,
	Default = { 25, 75 },
	Suffix = "%",
	Callback = function(value)
		print("[Example] Range:", value[1], value[2])
	end,
})

core:Listbox({
	Name = "Listbox",
	Options = { "Alpha", "Bravo", "Charlie" },
	Height = 88,
	Callback = function(value)
		print("[Example] Listbox:", value)
	end,
})

core:Keybind({
	Name = "Keybind",
	Default = Enum.KeyCode.H,
	Mode = "Toggle",
	Callback = function()
		print("[Example] Keybind pressed")
	end,
})

core:Colorpicker({
	Name = "Color Picker",
	Default = Color3.fromRGB(255, 120, 120),
	Callback = function(color, alpha)
		print("[Example] Color:", color, alpha)
	end,
})

local Visuals = ComponentsTab:AddRightGroupbox("Visuals", "cube")
Visuals:AddImage("ExampleImage", {
	Image = "rbxassetid://138831083704120",
	Height = 120,
})

local partOk, part = pcall(function()
	local model = Instance.new("Part")
	model.Size = Vector3.new(4, 1, 4)
	model.Color = Color3.fromRGB(113, 159, 226)
	model.Anchored = true
	return model
end)
if partOk and part then
	Visuals:AddViewport("ExampleViewport", {
		Height = 140,
		Object = part,
		Clone = true,
	})
end

Visuals:AddButton({
	Text = "Unload UI",
	DoubleClick = true,
	Func = function()
		Library:Unload()
	end,
})

local SubTabs = ComponentsTab:AddRightTabbox("Sub Tabs")
local subOne = SubTabs:AddTab("Tabbox A", "pin")
subOne:AddLabel("Elements inside a tabbox.")
subOne:AddButton("Hello from Tabbox A", function()
	Library:Notify({ Text = "Tabbox button works.", Time = 3 })
end)
local subTwo = SubTabs:AddTab("Tabbox B", "flag")
subTwo:AddToggle("TabboxToggle", {
	Text = "Tabbox toggle",
	Default = true,
	Callback = function(value)
		print("[Example] Tabbox toggle:", value)
	end,
})

print("[Example] Blossom UI ready.")

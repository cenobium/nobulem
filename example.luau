--!nocheck
-- Blossom UI example for Delta executor.
-- Loads the library from GitHub and shows one window, one tab, one groupbox and one toggle.

local BLOSSOM_URL = "https://raw.githubusercontent.com/cenobium/iuc.cc/main/blossom.luau"

local source = game:HttpGet(BLOSSOM_URL)
local Blossom = loadstring(source)()
if type(Blossom) ~= "table" or type(Blossom.Obsidian) ~= "function" then
	error("[Example] Blossom did not load from " .. BLOSSOM_URL)
end

local Library = Blossom.Obsidian({
	Title = "Example",
	Script = "example.luau",
	Build = "1.0",
	Theme = "Blossom",
})

local Window = Library:CreateWindow({
	Title = "Example",
	Footer = "Example v1.0",
})

local MainTab = Window:AddTab("Main", "home")
local General = MainTab:AddLeftGroupbox("General", "gear")

local Toggle = General:AddToggle("ExampleToggle", {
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

print("[Example] Blossom UI ready.")

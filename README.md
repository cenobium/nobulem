# Nobulem UI (Blossom hosted copy)

Single-file Blossom UI library for Roblox and the Delta executor. This copy comes from the UI library used by the Nobulem loader. It keeps the original Nobulem features, themes, icons, cloud configs and the Obsidian-compatible API.

## Files

| Path | What it is |
|---|---|
| `ui/blossom.luau` | Full Blossom UI library. |
| `example.luau` | Delta test script. It loads `ui/blossom.luau` from GitHub and builds a window with the main elements. |
| `assets/nobulem-christmas.png` | Copy of the original external Christmas logo (512 x 512 PNG). |
| `assets/lucide.luau` | Copy of the original external Lucide icon source. |

Raw URLs:

- `https://raw.githubusercontent.com/cenobium/nobulem/main/ui/blossom.luau`
- `https://raw.githubusercontent.com/cenobium/nobulem/main/example.luau`
- `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-christmas.png`
- `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/lucide.luau`

## External loader content

The original loader fetched two files from outside repositories. Both are copied into `assets/`, and `ui/blossom.luau` now points to this repository:

| Original URL | Now loaded from | Used for |
|---|---|---|
| `https://raw.githubusercontent.com/Emplic/nobulem-v3/main/assets/nobulem-christmas.png` | `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-christmas.png` | Christmas logo. It loads when the `Christmas` theme is active and `Logo` contains the Nobulem logo id `138831083704120`. It is cached as `nobulem_assets/nobulem-christmas-v1.png` when the executor has file APIs and `getcustomasset`. |
| `https://raw.githubusercontent.com/notpoiu/lucide-roblox-direct/refs/heads/main/source.lua` | `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/lucide.luau` | Lucide icon pack. The library loads it once with `loadstring` and caches it in `getgenv().NobulemLucide`. Built-in vector icons still work if Lucide cannot load. |

Other external values that stay live (not static files):

- Cloud configs and marketplace use `https://nobulem-configs.fazelsa3.workers.dev`. Override it with `CloudUrl` in the window options or `getgenv().NobulemCloudUrl`.
- Roblox fonts use `rbxasset://fonts/...` and Roblox image ids use `rbxassetid://...`.
- Environment hooks: `getgenv().NobulemLucide` (preloaded Lucide table), `getgenv().NobulemCloudUrl` (cloud server URL), `getgenv().NobulemSilentExecute` (quiet load).

## Quick start (Delta executor)

```lua
local Blossom = loadstring(game:HttpGet("https://raw.githubusercontent.com/cenobium/nobulem/main/ui/blossom.luau"))()

-- Blossom window API
local Window = Blossom.new({ Title = "Blossom", Script = "script.luau", Build = "v1.0", Theme = "Blossom" })
Window:Category("Main")
local Tab = Window:Tab({ Name = "Home", Icon = "home" })
local Section = Tab:Section({ Name = "General", Icon = "gear", Side = 1 })
Section:Toggle({ Name = "Enabled", Default = false, Callback = print })
```

```lua
-- Obsidian-compatible API (used by the example script and touch devices)
local Library = Blossom.Obsidian({ Title = "My Script", Script = "script.luau", Build = "v1.0", Theme = "Blossom" })
local Window = Library:CreateWindow({ Title = "My Script", Footer = "v1.0" })
Window:AddCategory("Main")
local Tab = Window:AddTab("Main", "home")
local Group = Tab:AddLeftGroupbox("General", "gear")
Group:AddToggle("MyToggle", { Text = "Enabled", Default = false, Callback = print })
```

## API: `Blossom.new(options)`

Creates and returns a Blossom window.

### Options

| Option | Type | Default | Notes |
|---|---|---|---|
| `Title` | string | `"Blossom"` | Sidebar title and watermark title. |
| `Script` | string | `"blossom.lua"` | Watermark script name. |
| `Build` | string | `"release"` | Watermark build text. Use `|` to add extra blocks. |
| `Theme` | string | `Christmas` in December, else `Obsidian` | Must be a key in `Blossom.Themes`. |
| `Font` | string or font asset | `Builder Sans` | Key in `Blossom.Fonts` or a font family asset string. |
| `Size` | `Vector2` | `586 x 466` | Window size. |
| `MinSize` | `Vector2` | `520 x 380` | Minimum window size. |
| `Resizable` | boolean | `true` | Set `false` to hide resize handles. |
| `Logo` | string | built-in logo icon | Roblox logo id (prefixed with `rbxassetid://`) or `rbxasset` asset string. Nobulem id: `138831083704120`. |
| `LogoTint` | boolean | `false` | Tint the logo with the accent color. |
| `Snow` | boolean | `true` for `Christmas` on desktop | Show snowfall. |
| `MenuKey` | key or input enum | `Enum.KeyCode.Delete` | Toggle key. |
| `ConfigFolder` | string | `"Blossom"` | Config folder name. |
| `CloudUrl` | string | `https://nobulem-configs.fazelsa3.workers.dev` | Cloud config server URL. |
| `ManualAutoload` | boolean | `false` | Do not autoload a config automatically. |
| `HotkeysWhenUsed` | boolean | `false` | Show the hotkey overlay only after use. |
| `TouchButton` | boolean | `false` | Quiet startup for the mobile button mode. |
| `LateConfigFolder` | boolean | `false` | Delay overlay reveal by 5 seconds. |

### Window methods

| Method | Notes |
|---|---|
| `Window:Category(name)` | Adds a sidebar category label. |
| `Window:Tab({ Name, Icon })` | Adds a sidebar tab and returns a Tab object. |
| `Window:SelectTab(tab, instant)` | Selects a tab. |
| `Window:Toggle()` / `Window:SetVisible(visible)` | Show or hide the window. |
| `Window:SetSize(width, height)` | Resizes the window. |
| `Window:ApplyTheme(name, silent)` | Switches theme. |
| `Window:SetThemeColor(key, color)` | Overrides one theme color (`Background`, `Tab`, `Outline`, `Inline`, `Text`, `InactiveText`, `Accent`, `Element`, `Gradient`, `Shadow`, `HoveredElement`). |
| `Window:SetCasing(name, silent)` | `Normal`, `Lower Case`, `Upper Case`, `Bold Case`. |
| `Window:SetFont(name)` / `Window:SetTextWeight(name)` | Font key/asset and `Regular`, `Medium`, `SemiBold`, `Bold`. |
| `Window:SetSnow(enabled)` | Shows or hides snowfall. |
| `Window:SetWatermarkBuild(text)` | Updates the watermark build text. |
| `Window:Notify(options)` | `Text` or string, `Type` (`success`, `error`, `warning`, `info`), `Error = true`, `Duration`, `Icon`, `Action`, `OnAction`. |
| `Window:NotifyError(text, duration)` | Error notification. |
| `Window:RefreshDependencies()` | Rechecks dependency boxes. |
| `Window:ListConfigs()` | Returns saved config names. |
| `Window:SaveConfig(name)` / `Window:LoadConfig(name)` / `Window:DeleteConfig(name)` | Local configs. |
| `Window:LoadAutoload()` / `Window:UndoConfigLoad()` | Autoload and undo a config load. |
| `Window:CloudAvailable()` | Checks URL, key and request function. |
| `Window:CloudList()` / `Window:CloudSave(name)` / `Window:CloudFetch(name)` / `Window:CloudLoad(name)` / `Window:CloudDelete(name)` | Cloud configs. |
| `Window:CloudShare(name)` / `Window:CloudImport(code)` | Share codes (8 letters or numbers). |
| `Window:MarketList(sort, query, mine)` / `Window:MarketFetch(id)` / `Window:MarketPublish(title, description, author)` / `Window:MarketUpdate(id)` / `Window:MarketDelete(id)` / `Window:MarketLike(id)` / `Window:MarketReport(id)` | Config marketplace. |
| `Window:BuildSettings(tab)` | Builds the Profiles, Cloud, Sharing, Marketplace, Theming and Menu sections inside a settings tab. |
| `Window:OpenSearch()` / `Window:CloseSearch()` | Sidebar search. |
| `Window:GetKit()` | Returns helper constructors (`New`, `Bind`, `Label`, `CenteredLabel`, `Button`, `Icon`, `Card`, `Gradient`, `Interactive`, `Animate`, `Touch`, `Metrics`, `Theme`) for custom panes. |
| `Window:CreatePane()` / `Window:OpenPane(pane)` / `Window:ClosePane()` | Builds and shows a custom pane. |
| `Window:Destroy()` | Destroys the window and screen GUI. |

## API: Window tab and Section

`Window:Tab({ Name, Icon })` returns a Tab with `Tab:Section(options)`.

Section options: `Name`, `Icon`, `Side` (`1` = left column, `2` = right column), `Description`.

### Section elements

| Method | Options | Returned object |
|---|---|---|
| `Section:Toggle(options)` | `Name`, `Default`, `Callback(value)`, `Flag`, `NoSave`, `Keybind`, `KeybindMode` (`Toggle`/`Hold`), `KeybindName`, `Color`, `ColorAlpha`, `ColorCallback` | `:Set(value, silent)`, `.Value`, `.Keybind`, `.Color` |
| `Section:Slider(options)` | `Name`, `Min`, `Max`, `Default`, `Decimals`, `Suffix`, `Callback(value)`, `Flag`, `NoSave` | `:Set(value, silent, animated)`, `:Normalize(value)`, `:Format(value)`, `.Value` |
| `Section:RangeSlider(options)` | `Name`, `Min`, `Max`, `Default = { low, high }`, `Decimals`, `Suffix`, `Callback(value)`, `Flag`, `NoSave` | `:Set(value, silent, animated)`, `:Format(value)`, `.Value` |
| `Section:Dropdown(options)` | `Name`, `Options`, `Default`, `Multi`, `Callback(value)`, `Search`, `MaxRows`, `Empty`, `Flag`, `NoSave` | `:Set(value, silent)`, `:SetOptions(list)`, `:Toggle(open)`, `.Value`, `.Options` |
| `Section:Colorpicker(options)` | `Name`, `Default`, `Alpha`, `Callback(color, alpha)`, `Flag`, `NoSave`, `Indexed` | `:Set(color, alpha, silent)`, `.Value`, `.Alpha`, `.Swatch` |
| `Section:Keybind(options)` | `Name`, `Default` (key enum or name), `Mode` (`Toggle`/`Hold`), `Callback()`, `Flag`, `NoSave` | `:Set(key)`, `:Refresh()`, `.Key`, `.Mode`, `.Listening` |
| `Section:Button(options)` | `Name`, `Callback` | `.Instance`, `.Callback` |
| `Section:Textbox(options)` | `Name`, `Placeholder`, `Default`, `Callback(text)`, `Flag`, `NoSave` | `:Set(text, silent)`, `.Value`, `.Instance` |
| `Section:Label(options)` | `Name` or `Text`, `Keybind`, `KeybindMode`, `KeybindName`, `Color`, `ColorAlpha`, `ColorCallback` | `:Set(text)` |
| `Section:Divider()` | none | Section item |
| `Section:Listbox(options)` | `Name`, `Options`, `Height`, `Empty`, `Callback(value)` | `:Set(value, silent)`, `:SetOptions(list)`, `.Value`, `.Options` |
| `Section:DependencyBox(options)` | `Depends`, `Mode` (`All`/`Any`), `Line`, `Accent`, `Build(box)` | Box with all Section methods, `:SetDepends(deps)` (alias `:SetupDependencies(deps)`), `:IsActive()`, `:DependencyBox(options)` |

Notes:

- Element `Flag` defaults to `Tab/Section/Name`. Set `NoSave = true` to keep an element out of configs.
- `KeybindMode` is `"Toggle"` or `"Hold"`. Key strings accept key names (`"F"`), mouse names (`"MB1"`, `"MB2"`, `"MB3"`) or key enums.
- `DependencyBox` dependencies are `{ elementOrFlagName, expected }` pairs. `expected` can be a value, a table key, or a function that returns a boolean.
- `RangeSlider` value is `{ low, high }`. `Dropdown` with `Multi = true` gives a table keyed by selected option.
- `DropDown` search turns on by default when there are more than 6 options. Set `Search = true/false` to force it.

## API: `Blossom.Obsidian(defaults)` compatibility wrapper

Returns `Library, ThemeManager, SaveManager` and exposes the classic Obsidian-style API.

Defaults: `Title`, `Script`, `Build`, `Theme`, `Logo`, `Snow`, `ConfigFolder`, `CloudUrl`, `MenuKey`, `Width` (max 700), `Height` (max 540), `Parent`, `Categories` (tab name to category name map), `SettingsTab` (default `"Settings"`).

Example: `local Library = Blossom.Obsidian({ Title = "Script", Script = "script.luau", Build = "v1.0", Theme = "Blossom" })`.

### Library

Fields: `Options`, `Toggles`, `Registry`, `Scheme`, `Window`, `ScreenGui`, `KeybindFrame`, `IsMobile`, `Toggled`, `NotifySide`, `CornerRadius`, `ForceCheckbox`, `ShowCustomCursor`, `ShowToggleFrameInKeybinds`, `Unloaded`, `Blossom`.

| Method | Notes |
|---|---|
| `Library:CreateWindow(info)` | Creates the window. `info`: `Title`, `Footer` (watermark build), `Icon` (logo). Returns a `WindowObject`. |
| `Library:Notify(info, duration, kind)` | Table form: `Title`, `Description` or `Text`, `Time` or `Duration`, `Type`, `Error`. |
| `Library:NotifyError(info, duration)` | Error notification. |
| `Library:Toggle(visible)` | Toggles or sets window visibility. |
| `Library:Unload()` | Runs unload callbacks, disconnects events and destroys the window. |
| `Library:OnUnload(callback)` | Adds an unload callback. |
| `Library:SafeCallback(callback, ...)` | Runs a callback inside `pcall`. |
| `Library:AddToRegistry(inst, props)` / `RemoveFromRegistry(inst)` | Theme binding helpers. |
| `Library:SetNotifySide(side)` | Notification side. |
| `Library:AddDraggableMenu(title)` | Creates a floating draggable menu. Returns `holder, container`. |
| `Library:AddDraggableLabel(info)` | Compatibility stub that returns a proxy with `:SetVisible` and `:SetText`. |
| `Library:AddOutline(inst)` / `MakeLine(parent, props)` | Creates an outline or divider frame. |
| `Library:UpdateDependencyBoxes()` | Rechecks wrapper dependency boxes. |
| `Library:UpdateColorsUsingRegistry()`, `SetDPIScale()`, `SetCornerRadius()`, `SetFont()`, `GetCustomIcon()` | Compatibility no-ops. |

### WindowObject

Fields: `Blossom` (the core window).

| Method | Notes |
|---|---|
| `Window:SetFooter(text)` | Updates watermark build text. |
| `Window:AddCategory(name)` | Adds a sidebar category. |
| `Window:AddTab(name, icon)` | Adds a tab. Accepts a table `{ Name, Icon }`. Tab name `"Misc"` returns a proxy to the settings tab. Uses `defaults.Categories` when set. |
| `Window:AddKeyTab(name, icon)` | Alias of `AddTab`. |
| `Window:GetSettingsTab()` | Returns the settings tab, created on demand. |
| `Window:Toggle()` / `Window:SetSize(x, y)` | Window visibility and size. |

On touch devices, `CreateWindow` also creates a draggable floating logo button that toggles the window (`Library.MobileButton`).

### Tab object

| Method | Notes |
|---|---|
| `Tab:AddLeftGroupbox(name, icon)` | Groupbox in the left column. Returns a container. |
| `Tab:AddRightGroupbox(name, icon)` | Groupbox in the right column. Returns a container. |
| `Tab:AddGroupbox(info)` | `info`: `Name`, `Icon` or `IconName`, `Side` (`1` or `2`). |
| `Tab:AddLeftTabbox(name)` / `Tab:AddRightTabbox(name)` | Returns a holder with `holder:AddTab(tabName, icon)`. |
| `Tab:Show()` | Selects this tab. |
| `Tab:UpdateWarningBox()` / `Tab:SetVisible()` | Compatibility no-ops. |

### Container elements

All wrapper elements support `Visible` and `Disabled` options, plus `:OnChanged(fn)`, `:SetVisible(bool)`, `:SetDisabled(bool)` and `.Value` where the element has a value.

| Method | Options | Extra methods |
|---|---|---|
| `container:AddToggle(idx, info)` (alias `AddCheckbox`) | `Text`, `Default`, `Callback`, `NoSave` | `:SetValue(value)`, `:SetText(text)`, `:AddColorPicker(idx, info)`, `:AddKeyPicker(idx, info)` |
| `container:AddSlider(idx, info)` | `Text`, `Min`, `Max`, `Default`, `Rounding`, `Suffix`, `Callback`, `NoSave` | `:SetValue(value)`, `:SetMin`, `:SetMax`, `:SetSuffix`, `:SetText` |
| `container:AddDropdown(idx, info)` | `Text`, `Values`, `Default`, `Multi`, `Searchable`, `SpecialType = "Player"`, `ExcludeLocalPlayer`, `Callback`, `NoSave` | `:SetValue(value)`, `:SetValues(list)`, `:AddValues(list)`, `:GetActiveValues()`, `:SetText(text)`, `:SetDisabledValues()` |
| `container:AddInput(idx, info)` (alias `AddTextbox`) | `Text`, `Placeholder`, `Default`, `Numeric`, `MaxLength`, `Finished`, `ClearTextOnFocus`, `Callback`, `NoSave` | `:SetValue(value)`, `:SetText` |
| `container:AddButton(a, b)` or `AddButton(info)` | `Text`, `Func` or `Callback`, `DoubleClick`, `Idx` | `:SetText(text)`, `:AddButton(...)` |
| `container:AddLabel(a, b)` or `AddLabel(info)` | `Text` | `:SetText(text)`, `:AddColorPicker(idx, info)`, `:AddKeyPicker(idx, info)` |
| `container:AddDivider()` | none | none |
| `container:AddImage(idx, info)` | `Image`, `Height`, `ScaleType`, `Color`, `Transparency`, `RectOffset`, `RectSize` | `:SetImage(value)`, `:SetColor(color)`, `:SetHeight(value)` |
| `container:AddViewport(idx, info)` | `Height`, `Camera`, `Object`, `Clone`, `Interactive`, `AutoFocus` | `:SetObject(model, clone)`, `:SetCamera(camera)`, `:Focus()`, `:SetInteractive(bool)`, `:SetHeight(value)`, `:Destroy()` |
| `container:AddDependencyBox()` (alias `AddDependencyGroupbox`) | Returns an inner container | `inner:SetupDependencies(deps)` |
| `container:SetupDependencies(deps)` | Sets dependencies on the container's own box | none |
| `container.Container` | Raw frame for custom children | none |
| `container:SetVisible(visible)` / `container:Resize()` | Visibility, resize no-op | none |

Inline picker options:

- `object:AddColorPicker(idx, info)`: `Title`, `Default` (Color3), `Transparency`, `Callback(color, alpha)`.
- `object:AddKeyPicker(idx, info)`: `Default`, `Mode` (`Toggle`/`Hold`), `Text`, `SyncToggleState`, `NoUI`, `Callback(state)`, `ChangedCallback(key)`.
- Dropdown with `SpecialType = "Player"` fills options with player names and refreshes when players join or leave.

### SaveManager and ThemeManager

| Object | Methods |
|---|---|
| `SaveManager` | `SetLibrary()`, `IgnoreThemeSettings()`, `SetIgnoreIndexes(list)`, `SetFolder(folder)`, `SetSubFolder(folder)`, `BuildConfigSection()`, `LoadAutoloadConfig()`, `Load(name)`, `Save(name)`, `RefreshConfigList()`. Default folder is `"Blossom"`. |
| `ThemeManager` | `SetLibrary()`, `SetFolder(folder)`, `ApplyToTab()`, `ApplyToGroupbox()`, `BuildThemeSection()`, `SetDefaultTheme(theme)`, `ApplyTheme(theme)`. |

`SaveManager:BuildConfigSection()` sets the config folder to `Folder/SubFolder/blossom` (when `ConfigFolder` is not set), migrates old configs and builds the settings tab sections.

## Built-in settings tab

`Window:BuildSettings(tab)` or `SaveManager:BuildConfigSection()` fills the settings tab with:

- **Profiles**: local config list, create, preview changes, undo load, load, delete, overwrite, autoload.
- **Cloud**: list, save, preview, load, download to local, delete, refresh.
- **Sharing**: copy share code and import code.
- **Marketplace**: browse, publish and manage shared configs using the cloud server.
- **Theming**: theme, casing and all 11 theme color pickers.
- **Menu**: menu key, watermark toggle, hotkey list toggle, snowfall toggle, silent execute toggle, auto close timeout, font and text weight.

## Themes, fonts and icons

- **Themes** (`Blossom.Themes`, `Blossom.ThemeOrder`): `Christmas`, `Blossom`, `Afterglow`, `Frostbite`, `Volt`, `Obsidian`, `Sakura Drift`, `Neon Mirage`, `Copper Dust`, `Abyss`, `Porcelain`, `Graphite`.
- **Fonts** (`Blossom.Fonts`): `Inter`, `Builder Sans`, `Roboto`, `Montserrat`, `Source Sans Pro`, `Ubuntu`, `Nunito`, `Arimo`.
- **Casing**: `Normal`, `Lower Case`, `Upper Case`, `Bold Case`.
- **Text weights**: `Regular`, `Medium`, `SemiBold`, `Bold`.
- **Built-in vector icons** (`Icons`): `logo`, `target`, `bullet`, `smile`, `globe`, `bomb`, `file`, `gear`, `robot`, `wrench`, `cube`, `search`, `user`, `key`, `grip`, `check`, `cross`, `alert`, `info`, `layout`, `reset`, `eye`, `home`, `users`, `shield`, `bolt`, `list`, `heart`, `coin`, `car`, `sword`, `fish`, `skull`, `snowflake`, `wind`, `flag`, `pin`, `bird`, `dumbbell`, `flame`, `moon`, `swords`, `compass`, `trophy`, `pulse`, `navigate`.
- **Lucide icon names** also work when `assets/lucide.luau` loads (for example `store`, `settings`, `zap`, `map-pin`). If Lucide is unavailable, names map to the closest built-in vector icon.
- **Icon option** accepts a built-in name, a Lucide name, or an `rbxasset` / `rbxassetid://` string.

## Test script

Run `example.luau` in Delta. It:

1. Loads `ui/blossom.luau` from this repository with `game:HttpGet` and `loadstring`.
2. Creates a window with a `Main` tab, a `Components` tab and the built-in `Settings` tab.
3. Tests toggle, key picker, dependency box, slider, dropdown, multi dropdown, textbox, button, notifications, color picker, label key picker, theme switching, range slider, listbox, keybind, color picker, image, viewport and tabbox.
4. Loads the Christmas logo from `assets/nobulem-christmas.png` in the `Christmas` theme.
5. Has an unload button (double click) that runs `Library:Unload()`.

# Nobulem UI (Blossom hosted copy)

Single-file Blossom UI library for Roblox and the Delta executor. This copy comes from the UI library used by the Nobulem loader. It keeps the original Nobulem features, themes, icons, cloud configs and the Obsidian-compatible API.

## AI quick reference

Read this first if you are an AI agent writing or editing a script that uses this UI.

- Load: `local Blossom = loadstring(game:HttpGet("https://raw.githubusercontent.com/cenobium/nobulem/main/ui/blossom.luau?v=" .. os.time()))()`
- Entry points: `Blossom.new(options)` returns a native `Window`. `Blossom.Obsidian(defaults)` returns `Library, ThemeManager, SaveManager` and wraps the same window.
- Module exports: `Blossom.new`, `Blossom.Obsidian`, `Blossom.Themes`, `Blossom.ThemeOrder`, `Blossom.Fonts`, `Blossom.Metrics`, `Blossom.Current`, `Blossom.SeasonalTheme`.
- Icons on tabs, sections and notifications: `Icon = "home"` (built-in), `Icon = "settings"` (Lucide), `Icon = "rbxasset://..."` or `Icon = "rbxassetid://..."`. Unknown names fall back to `cube`.
- ⚠️ **Strict icon rule:** never edit `ui/blossom.luau` for game icons. Pass `Icon` values from the game script. Edit the icon code only to add a new icon pack that the library cannot draw yet. Read "⚠️ Strict icon rule" below before you touch any icon code.
- Event or theme logo: set `Logo` and `ThemeLogos = { ThemeName = "<url or rbxasset>" }` in `Blossom.new`, or call `Window:SetThemeLogo(theme, source)`. The same active logo shows in the sidebar, watermark and wrapper touch panel button. See "Make and host a new event logo image". No library edit needed.
- Custom event theme: copy an existing theme into `Blossom.Themes`, edit its colors, add the name to `Blossom.ThemeOrder`, then use `Theme = "Name"` or `Window:ApplyTheme("Name")`.
- Font: `Font = "Ubuntu"` in options, or `Window:SetFont(name)` and `Window:SetTextWeight(name)`. Casing: `Window:SetCasing(name)`.
- Element flags: `Flag` defaults to `Tab/Section/Name`. Set `NoSave = true` to keep an element out of saved configs.
- Global hooks: `getgenv().NobulemLucide` (preloaded Lucide table), `getgenv().NobulemCloudUrl` (cloud server URL), `getgenv().NobulemSilentExecute` (quiet load), `getgenv().__BlossomWindow` (last created window).
- Every option, method, element and wrapper call is listed below.

## Files

| Path | What it is |
|---|---|
| `ui/blossom.luau` | Full Blossom UI library. |
| `example.luau` | Delta test script. It loads `ui/blossom.luau` from GitHub and builds a window with the main elements. |
| `assets/nobulem-christmas.png` | Copy of the original external Christmas logo (512 x 512 PNG, pink eagle with Santa hat). |
| `assets/nobulem-eagle.png` | Base white eagle logo (420 x 420 transparent PNG), copied from Roblox image asset id `138831083704120`. Use it as the reference image for AI event logo edits. |
| `assets/lucide.luau` | Copy of the original external Lucide icon source. |

Raw URLs:

- `https://raw.githubusercontent.com/cenobium/nobulem/main/ui/blossom.luau`
- `https://raw.githubusercontent.com/cenobium/nobulem/main/example.luau`
- `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-christmas.png`
- `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-eagle.png`
- `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/lucide.luau`

Raw GitHub caches files for 5 minutes (`cache-control: max-age=300`). Add `?v=` plus a number (or use the full commit hash in place of `main`) to get the newest file at once. `example.luau` does this with `os.time()`.

## External loader content

The original loader fetched two files from outside repositories. Both are copied into `assets/`, and `ui/blossom.luau` now points to this repository:

| Original URL | Now loaded from | Used for |
|---|---|---|
| `https://raw.githubusercontent.com/Emplic/nobulem-v3/main/assets/nobulem-christmas.png` | `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-christmas.png` | Built-in default logo for the `Christmas` theme. It loads when that theme is active and `Logo` contains the Nobulem logo id `138831083704120`. You can map a logo to any other theme with `ThemeLogos` / `SetThemeLogo` (see below). URL logos are cached as `nobulem_assets/nobulem-<theme>-<hash>.<ext>` when the executor has file APIs and `getcustomasset`. |
| `https://raw.githubusercontent.com/notpoiu/lucide-roblox-direct/refs/heads/main/source.lua` | `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/lucide.luau` | Lucide icon pack. The library loads it once with `loadstring` and caches it in `getgenv().NobulemLucide`. Built-in vector icons still work if Lucide cannot load. |

Other external values that stay live (not static files):

- Cloud configs and marketplace use `https://nobulem-configs.fazelsa3.workers.dev`. Override it with `CloudUrl` in the window options or `getgenv().NobulemCloudUrl`.
- Roblox fonts use `rbxasset://fonts/...` and Roblox image ids use `rbxassetid://...`.
- Environment hooks: `getgenv().NobulemLucide` (preloaded Lucide table), `getgenv().NobulemCloudUrl` (cloud server URL), `getgenv().NobulemSilentExecute` (quiet load).

## Quick start (Delta executor)

```lua
local Blossom = loadstring(game:HttpGet("https://raw.githubusercontent.com/cenobium/nobulem/main/ui/blossom.luau?v=" .. os.time()))()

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

## ⚠️ Strict icon rule

⚠️ **Do not edit `ui/blossom.luau` to add, change or replace icons for a game script. Icons belong in the game script through the `Icon` field.**

⚠️ **One edit to `ui/blossom.luau` changes every game and script that loads the raw URL.** The library is shared. A game-specific icon name, image id or URL inside the library breaks other games.

Use the `Icon` field for icons. The library already mixes built-in names, Lucide names and image assets in one window, per tab, per section and per notification:

```lua
Window:AddCategory("Main")
local Combat = Window:AddTab("Combat", "swords")                 -- built-in name
local Gear = Window:AddTab("Gear", "settings")                   -- Lucide name
local Other = Window:AddTab("Other", "lucide:zap")               -- forced Lucide name
local Custom = Window:AddTab("Custom", "rbxassetid://123456789")  -- game image, tinted by the theme

Combat:AddLeftGroupbox("Combat Options", "gear")
Other:AddRightGroupbox("Extras", "rbxasset://icons/custom.png")

Window:Notify({ Text = "Done", Icon = "check" })
```

| You want | Pass as `Icon` | Edit `ui/blossom.luau`? |
|---|---|---|
| Built-in name | `"home"`, `"gear"`, `"swords"` | No |
| Lucide outline icon | `"settings"`, `"zap"`, `"lucide:zap"` | No |
| Your own game image | `"rbxassetid://..."` or `"rbxasset://..."` | No |
| A new outline pack on a spritesheet | None | Yes, library icon code only |
| A built-in name forced to stay vector while Lucide is loaded | None | Yes, library icon code only |

⚠️ **Edit `ui/blossom.luau` icon code only when** a script needs a new icon pack that the library cannot render, or a built-in name must stay vector while Lucide is loaded. Keep that change generic. Do not hard-code game names, image ids or URLs into the library.

⚠️ **Do not rename, remove or rewrite** `IconAliases`, `pickIcon`, `makeIcon`, `Icons`, `LucideIcons` or `blossomIcon`. Do not replace the Lucide loader or the vector fallback to fit one game. Those parts keep all icon kinds working together.

⚠️ **Use white images for `rbxassetid://` icons.** The library tints each image with the current icon color.

## How to set an icon and an event logo

There are two separate things:

- An **icon** is a small glyph on a tab, a section or a notification. It uses the `Icon` field.
- An **event logo** is the image at the sidebar corner, on the watermark and on the `Blossom.Obsidian` touch panel button. It replaces the base `Logo` image while a chosen theme is active. It uses `ThemeLogos` or `Window:SetThemeLogo`.

### 1. Set an icon on a tab, section or notification

⚠️ Follow the strict icon rule above: pass `Icon` values from the game script. Do not edit `ui/blossom.luau` for game icons.

```lua
Window:Category("Main")
local Tab = Window:Tab({ Name = "Home", Icon = "home" })                      -- built-in vector icon
local Section = Tab:Section({ Name = "General", Icon = "settings", Side = 1 }) -- Lucide name

Window:Notify({ Text = "Done", Type = "success", Icon = "check" })
```

`Icon` accepts three kinds of value:

1. A built-in vector icon name from the list in "Themes, fonts and icons" (for example `home`, `gear`, `robot`, `flame`).
2. A Lucide icon name from `assets/lucide.luau` (for example `store`, `settings`, `zap`, `map-pin`). The library loads Lucide once and caches it in `getgenv().NobulemLucide`.
3. An `rbxasset://...` or `rbxassetid://...` string. It becomes an `ImageLabel` and takes the theme icon color.

Rules:

- `Icon` works on `Window:Tab`, `Tab:Section` and `Window:Notify`. Toggles, sliders, buttons, dropdowns and textboxes have no `Icon` option.
- An unknown name falls back to `cube`.
- In the `Blossom.Obsidian` wrapper, pass the icon as the second argument of `Tab:AddLeftGroupbox(name, icon)`, `Tab:AddRightGroupbox(name, icon)`, `Window:AddTab(name, icon)` or `holder:AddTab(name, icon)`.

### 2. Set an event or theme logo

Steps:

1. Set `Logo` in the window options. It is the base logo and must be present. Use a Roblox image id such as `"138831083704120"` (the library adds `rbxassetid://`) or an `rbxasset://` / `rbxassetid://` string.
2. Add `ThemeLogos = { ThemeName = source }` in the window options. `source` is a URL (PNG, JPEG, GIF or WebP) or an `rbxasset://` / `rbxassetid://` string.
3. Select that theme with `Theme = "ThemeName"` or `Window:ApplyTheme("ThemeName")`. The theme logo shows while that theme is active. Other themes show `Logo`.

Built-in theme logo example:

```lua
local Window = Blossom.new({
    Title = "Nobulem",
    Logo = "138831083704120",
    Theme = "Christmas",
    ThemeLogos = {
        Christmas = "https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-christmas.png",
    },
})
```

Custom event theme example (any event name, for example Halloween):

```lua
-- 1. Add a custom theme by copying a built-in one
Blossom.Themes.Halloween = table.clone(Blossom.Themes.Afterglow)
Blossom.Themes.Halloween.Accent = Color3.fromRGB(255, 140, 0)
table.insert(Blossom.ThemeOrder, 4, "Halloween")

-- 2. Use it and map its logo
local Window = Blossom.new({
    Title = "Nobulem",
    Logo = "138831083704120",
    Theme = "Halloween",
    ThemeLogos = {
        Halloween = "https://example.com/nobulem-halloween.png",
    },
})
```

Change or remove the logo at runtime:

```lua
Window:SetThemeLogo("Halloween", "rbxassetid://123456789") -- set or replace
Window:SetThemeLogo("Halloween", nil)                      -- remove; falls back to Logo
local source = Window:GetThemeLogo("Halloween")             -- read the configured source
```

### 3. Make and host a new event logo image

⚠️ A new event logo needs no edit to `ui/blossom.luau`. Make the image, host it, then set `Logo` and `ThemeLogos` in the game script.

Image:

- Square transparent PNG, 256 x 256 or 512 x 512. Use transparency, not a white or colored box.
- Keep the shape bold, centered and inside a safe margin. It shows at 16 px on the watermark, 20–26 px in the sidebar corner and 32 px inside the 44 px panel button. Thin details disappear at these sizes.
- Keep the file small (under about 200 KB).
- White shape on transparent for `LogoTint = true`: the theme accent color tints it.
- Colored image (for example a pink eagle) with `LogoTint = false` (the default): the original colors stay.
- The success notification checkmark is not a logo. It is the notification icon `Icon = "check"`.

Where the eagle logo comes from:

- Base eagle: Roblox image asset id `138831083704120` (`https://create.roblox.com/store/asset/138831083704120`). It is a white eagle with wings, five stars and a shield on a transparent background.
- Repo copy of the base eagle: `assets/nobulem-eagle.png` (420 x 420 transparent PNG). Attach this file to an AI image tool as the reference.
- Christmas example: `assets/nobulem-christmas.png` (512 x 512 transparent PNG). It is the same eagle colored pink with a Santa hat, small stars, snowflakes and a soft glow.

#### Make an event eagle variant with an AI image tool

Use an AI tool that accepts an attached reference image and can edit that image. A text-only prompt will not keep the same eagle shape.

1. Attach `assets/nobulem-eagle.png` as the reference. Attach `assets/nobulem-christmas.png` too if you want the tool to copy that event style.
2. Paste this prompt and replace the bracketed parts with your event:

```text
Use the attached eagle emblem as the exact reference. Keep the eagle pose, wing feathers, five stars and shield shape the same. Recolor the emblem to [orange and gold] with a soft [orange] outer glow. Add [a black pointed witch hat with an orange band] on the eagle's head. Keep the emblem centered with the same margins and bold shape. Output a square image on a pure solid white background. No text. No extra objects.
```

3. Generate 2–4 versions. Pick the one that keeps the eagle shape and stays readable at small size.
4. Remove the background. AI tools usually return a solid background, not transparency. Use a background remover or a photo editor, then fix the edges by hand. Keep the soft glow by keeping a feathered edge.
5. Resize to 512 x 512. Zoom out to 16 px and check the logo on both a dark and a light background. Keep the file under about 200 KB.
6. Save it as `assets/nobulem-<event>.png` in this repository, or upload it to Roblox and use `rbxassetid://<id>`.
7. Wire it with `ThemeLogos` in the game script (examples below). Do not edit `ui/blossom.luau`.

Prompt tips:

- Keep “exact reference”, “same eagle pose”, “same shield shape” in every prompt.
- Ask for one color palette and one accessory per event. More changes make the AI redraw the eagle.
- Keep the art inside the center 80% of the square so no wing or hat touches the edge.
- If the AI distorts the eagle, keep the original eagle and recolor it in an editor. Generate only the accessory and place it on top.
- For white silhouette logos used with `LogoTint = true`, do not use an AI generator. Recolor `assets/nobulem-eagle.png` in an editor. White art on a white background is hard to cut out.

Event prompt ideas:

| Event | Palette | Accessory | Prompt fragment |
|---|---|---|---|
| Halloween | orange, gold, black | witch hat or small pumpkin | `Add a black pointed witch hat with an orange band on the eagle's head.` |
| Easter | pastel pink, mint, yellow | bunny ears or painted egg | `Add pastel bunny ears on the eagle's head and small painted eggs around the shield.` |
| Summer | cyan, yellow, coral | sunglasses or flower lei | `Add black sunglasses on the eagle and a flower lei around its neck.` |
| Valentine | red, pink, white | hearts or bow | `Add a red ribbon bow on the shield and small hearts around the stars.` |
| New Year | gold, silver, black | crown or fireworks | `Add a small gold crown on the eagle's head and gold sparkles around the shield.` |
| Nobulem base | white only | none | Recolor `assets/nobulem-eagle.png` to pure white on transparent; do not generate. |

Hosting, two choices:

| Choice | How to host | Use as | Download and cache |
|---|---|---|---|
| Repo file URL | Add `assets/nobulem-<event>.png` to this repository | `https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-<event>.png` | Yes, once into `nobulem_assets/` |
| Roblox image asset | Upload the PNG as a Roblox image asset | `rbxassetid://<id>` | No |

Base `Logo` vs `ThemeLogos`:

- `Logo` is the base logo. It shows when the active theme has no theme logo. It must be a Roblox image id (the library adds `rbxassetid://`) or an `rbxasset://` / `rbxassetid://` string.
- `ThemeLogos = { [theme] = source }` is the override for one theme. It accepts a raw URL or an `rbxasset` / `rbxassetid://` string. It shows only while that theme is active.
- ⚠️ Do not put a raw URL in `Logo`. The library turns it into `rbxassetid://https://...`, which is broken. Put raw URLs in `ThemeLogos`. To use a URL as the base logo for every theme, add that URL under each theme name in `ThemeLogos`, or upload the base logo to Roblox and use its id.
- `Window:SetThemeLogo(theme, nil)` removes the override, so `Logo` shows again.
- For a repo-hosted event logo, add the PNG under `assets/` and set its raw URL in `ThemeLogos` in the game script. Do not hard-code the event logo in the library.

Where the active logo shows:

- The sidebar corner and the watermark. If `Logo` is missing, they show the built-in vector `logo` icon.
- The panel button on touch devices in `Blossom.Obsidian`. It has no separate logo setting. It uses the same active logo as the sidebar and watermark. When `Logo` is missing, it shows the built-in vector `logo` icon.
- `Window:SetThemeLogo(theme, source)` and `Window:ApplyTheme(theme)` update all of these places at once.

Set a colored base logo and one event override:

```lua
local Window = Blossom.new({
    Title = "Nobulem",
    Logo = "138831083704120",           -- base eagle logo (white silhouette)
    Theme = "Halloween",
    LogoTint = false,                    -- keep the event art colors
    ThemeLogos = {
        Halloween = "https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-halloween.png",
    },
})
```

In `Blossom.Obsidian`, pass the same values in the defaults table. The wrapper forwards `Logo` and `ThemeLogos` (or `EventLogos` / `EventLogo`) to the window and its panel button:

```lua
local Library = Blossom.Obsidian({
    Title = "Nobulem",
    Logo = "138831083704120",
    Theme = "Halloween",
    ThemeLogos = {
        Halloween = "https://raw.githubusercontent.com/cenobium/nobulem/main/assets/nobulem-halloween.png",
    },
})
local Window = Library:CreateWindow({ Title = "Nobulem" })
```

Options and aliases:

- `ThemeLogos = { [theme] = source }` is the main option.
- `EventLogos = { ... }` works the same as `ThemeLogos`.
- `EventLogo = "<source>"` sets the logo for the start theme. `EventLogo = { ... }` works the same as `ThemeLogos`.
- In `Blossom.Obsidian`, pass `Logo`, `ThemeLogos`, `EventLogos` or `EventLogo` in the defaults table. The wrapper window also has `Window:SetThemeLogo(theme, source)` and `Window:SetFont(name)`.

Loading and caching:

- A URL logo is fetched once with `game:HttpGet`, checked by file signature, written to `nobulem_assets/nobulem-<theme>-<hash>.<ext>`, then loaded with `getcustomasset` (or `getsynasset`).
- The hash is made from the URL, so a new URL gets a new cache file.
- This path needs the executor to provide `isfile`, `writefile` and `getcustomasset`. Without them, the base `Logo` shows and URL logos do not load. `rbxasset://` and `rbxassetid://` sources never download.
- The built-in `Christmas` logo loads by itself when `Theme` is `Christmas` and `Logo` contains the Nobulem id `138831083704120`. No `ThemeLogos` entry is needed for it.
- `LogoTint = true` multiplies the image by the theme accent color. Use a white shape on transparent for this. With `LogoTint = false` (default), the image keeps its own colors, so colored logos work.
- The theme logo replaces the logo image in the sidebar, the watermark and the wrapper's touch panel button (when that button uses `Logo`).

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
| `Logo` | string | built-in logo icon | Roblox logo id (prefixed with `rbxassetid://`) or `rbxasset` asset string. Nobulem id: `138831083704120`. Required for theme logos to show. Raw URLs go in `ThemeLogos`, not here. |
| `LogoTint` | boolean | `false` | Tint the logo with the accent color. |
| `ThemeLogos` | table | `{}` | Map of theme name to logo. Value is a URL (PNG, JPEG, GIF or WebP, cached on disk) or an `rbxasset` / `rbxassetid://` string. The logo swaps in while that theme is active. Alias: `EventLogos` or `EventLogo` (string sets the current theme, table works like `ThemeLogos`). |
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
| `Window:SetThemeLogo(theme, source)` / `Window:GetThemeLogo(theme)` | Sets, changes or clears (pass `nil`) the logo for a theme. A URL string, or an `rbxasset` / `rbxassetid://` string. Applies at once if that theme is active. |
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

Defaults: `Title`, `Script`, `Build`, `Theme`, `Font`, `Logo`, `ThemeLogos` / `EventLogo`, `Snow`, `ConfigFolder`, `CloudUrl`, `MenuKey`, `Width` (max 700), `Height` (max 540), `Parent`, `Categories` (tab name to category name map), `SettingsTab` (default `"Settings"`).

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
| `Library:SetFont(name)` | Sets the font for the window. Also saved for a later `CreateWindow`. |
| `Library:AddDraggableMenu(title)` | Creates a floating draggable menu. Returns `holder, container`. |
| `Library:AddDraggableLabel(info)` | Compatibility stub that returns a proxy with `:SetVisible` and `:SetText`. |
| `Library:AddOutline(inst)` / `MakeLine(parent, props)` | Creates an outline or divider frame. |
| `Library:UpdateDependencyBoxes()` | Rechecks wrapper dependency boxes. |
| `Library:UpdateColorsUsingRegistry()`, `SetDPIScale()`, `SetCornerRadius()`, `GetCustomIcon()` | Compatibility no-ops. |

### WindowObject

Fields: `Blossom` (the core window).

| Method | Notes |
|---|---|
| `Window:SetFooter(text)` | Updates watermark build text. |
| `Window:SetThemeLogo(theme, source)` / `Window:SetFont(name)` | Theme logo and font shortcuts on the wrapper. |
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
- **Force a vector icon**: prefix a built-in name with `vector:` to keep its vector shape while Lucide is loaded (for example `vector:layout`).
- **Lucide icon names** also work when `assets/lucide.luau` loads (for example `store`, `settings`, `zap`, `map-pin`). If Lucide is unavailable, names map to the closest built-in vector icon.
- **Icon look**: when Lucide is loaded, built-in names use the matching Lucide icon so tabs, sections and sidebar buttons share one outline style. Examples: `home` uses `house`, `layout` uses `panels-top-left`, `gear` uses `settings`, `reset` uses `rotate-ccw`, `cube` uses `box`, `alert` uses `triangle-alert`, `coin` uses `coins`, `robot` uses `bot`, `pulse` uses `activity`, `navigate` uses `navigation`. Only `logo` and `bullet` stay as vector shapes.
- **Icon option** accepts a built-in name, a Lucide name, or an `rbxasset` / `rbxassetid://` string. It is used on tabs, sections and notifications.
- **Theme keys** (`Background`, `Tab`, `Outline`, `Inline`, `Text`, `InactiveText`, `Accent`, `Element`, `Gradient`, `Shadow`, `HoveredElement`) are the fields of each theme table. Copy a theme with `table.clone(Blossom.Themes.Obsidian)` to make a new one.

## Test script

Run `example.luau` in Delta. It:

1. Loads `ui/blossom.luau` from this repository with `game:HttpGet` and `loadstring`.
2. Creates a window with a `Main` tab, a `Components` tab and the built-in `Settings` tab.
3. Tests toggle, key picker, dependency box, slider, dropdown, multi dropdown, textbox, button, notifications, color picker, label key picker, theme switching, range slider, listbox, keybind, color picker, image, viewport and tabbox.
4. Loads the Christmas logo from `assets/nobulem-christmas.png` in the `Christmas` theme.
5. Has an unload button (double click) that runs `Library:Unload()`.

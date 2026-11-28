# MatchaTools

## MatchaUI

A minimal, performance-first Drawing UI library for Matcha LuaVM scripts.

- Every Drawing object is created once, when the element is created. Nothing is created or removed while the menu is open.
- No per-frame loops while idle. A loop only runs while you drag a slider or the window, and it stops when you let go.
- Switching tabs only shows/hides and repositions objects.
- Plain Lua syntax (no `+=`, `continue` or type annotations).

### Load

```lua
local MatchaUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/bugthethug79/MatchaTools/main/MatchaUI.lua"))()
```

### Quick start

```lua
local win = MatchaUI.new({ Title = "matcha.ui", Position = Vector2.new(60, 60), Width = 280 })

local combat = win:Tab("Combat")
local aimbot = combat:Section("Aimbot")

aimbot:Toggle({ Name = "Enabled", Flag = "aim_on", Default = true, Callback = function(v) end })
aimbot:Slider({ Name = "FOV", Flag = "aim_fov", Min = 0, Max = 500, Default = 120 })

-- read values anywhere
if MatchaUI.Flags.aim_on then
    -- ...
end
```

See `example.lua` for a full menu.

### Window

| Option | Default |
|---|---|
| `Title` | `"matcha.ui"` |
| `Position` | `Vector2.new(60, 60)` |
| `Width` | `280` |
| `Accent` | light gray |
| `MenuKey` | `Enum.KeyCode.RightShift` |

Methods: `win:Tab(name)`, `win:SelectTab(tab)`, `win:SetVisible(bool)`, `win:Toggle()`, `win:SetAccent(Color3)`, `win:Unload()`.

Drag the window by its title bar.

### Elements

Every element takes a table. `Flag` defaults to `Name` and stores the value in `MatchaUI.Flags`. Elements with a value have `:Set(v)` and `:Get()`.

| Element | Options | Notes |
|---|---|---|
| `Toggle` | `Name, Flag, Default, Callback(bool)` | |
| `Slider` | `Name, Flag, Min, Max, Default, Decimals, Suffix, Callback(number)` | click or drag |
| `Dropdown` | `Name, Flag, Options, Default, Callback(option)` | left click = next, right click = previous. `:SetOptions(list, value)` |
| `Keybind` | `Name, Flag, Default (KeyCode), Callback(key), Changed(key)` | `Callback` fires when the key is pressed; click then press a key to rebind; Esc/Backspace clears |
| `ColorPicker` | `Name, Flag, Default, Colors, Callback(Color3)` | cycles through `Colors` presets |
| `TextBox` | `Name, Flag, Default, Width, MaxLength, Callback(text)` | `Callback` fires on Enter or click away |
| `Button` | `Name, Callback()` | |
| `Label` | `section:Label("text")` | `:Set(text)` |

### Theme

Edit `MatchaUI.Theme` before calling `MatchaUI.new` to change colors.

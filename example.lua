-- Example: rebuilds the mockup menu with MatchaUI.
-- Swap the loadstring line for a local require/readfile if you prefer.
local MatchaUI = loadstring(game:HttpGet("https://raw.githubusercontent.com/bugthethug79/MatchaTools/main/MatchaUI.lua"))()

local win = MatchaUI.new({
    Title = "matcha.ui",
    Position = Vector2.new(60, 60),
    Width = 280,
    MenuKey = Enum.KeyCode.RightShift,
})

-- Combat ---------------------------------------------------------------
local combat = win:Tab("Combat")

local aimbot = combat:Section("Aimbot")
aimbot:Toggle({ Name = "Enabled", Flag = "aim_on", Default = true, Callback = function(v) print("aimbot", v) end })
aimbot:Slider({ Name = "FOV", Flag = "aim_fov", Min = 0, Max = 500, Default = 120, Callback = function(v) end })
aimbot:Slider({ Name = "Smoothing", Flag = "aim_smooth", Min = 1, Max = 20, Default = 6 })
aimbot:Dropdown({ Name = "Target Part", Flag = "aim_part", Options = { "Head", "Torso", "Closest" }, Default = "Head" })
aimbot:Keybind({ Name = "Aim Key", Flag = "aim_key", Default = Enum.KeyCode.E, Callback = function(key) print("aim key pressed") end })

local trigger = combat:Section("Triggerbot")
trigger:Toggle({ Name = "Enabled", Flag = "tb_on", Default = false })
trigger:Slider({ Name = "Delay", Flag = "tb_delay", Min = 0, Max = 500, Default = 80, Suffix = "ms" })
trigger:Toggle({ Name = "Team Check", Flag = "tb_team", Default = true })

-- Visuals --------------------------------------------------------------
local visuals = win:Tab("Visuals")

local esp = visuals:Section("ESP")
esp:Toggle({ Name = "Boxes", Flag = "esp_box", Default = true })
esp:Toggle({ Name = "Names", Flag = "esp_name", Default = true })
esp:Toggle({ Name = "Health Bars", Flag = "esp_hp", Default = false })
esp:ColorPicker({ Name = "Box Color", Flag = "esp_col", Default = Color3.fromRGB(239, 83, 80) })
esp:Dropdown({ Name = "Box Style", Flag = "esp_style", Options = { "2D", "Corner", "3D" }, Default = "2D" })

local world = visuals:Section("World")
world:Slider({ Name = "Max Distance", Flag = "w_dist", Min = 0, Max = 2000, Default = 800 })
world:Toggle({ Name = "Fullbright", Flag = "w_bright", Default = false })

-- Movement -------------------------------------------------------------
local movement = win:Tab("Movement")

local move = movement:Section("Movement")
move:Toggle({ Name = "Speed", Flag = "m_speed", Default = false })
move:Slider({ Name = "Walk Speed", Flag = "m_ws", Min = 16, Max = 200, Default = 32 })
local flyToggle = move:Toggle({ Name = "Fly", Flag = "m_fly", Default = false })
move:Keybind({ Name = "Fly Key", Flag = "m_flykey", Default = Enum.KeyCode.F, Callback = function()
    -- flip the Fly toggle (and its checkbox) when the key is pressed
    flyToggle:Set(not flyToggle:Get())
end })

-- Settings -------------------------------------------------------------
local settings = win:Tab("Settings")

local menu = settings:Section("Menu")
menu:ColorPicker({ Name = "Accent", Callback = function(c) win:SetAccent(c) end })

local config = settings:Section("Config")
config:TextBox({ Name = "Name", Flag = "cfg_name", Default = "default" })
config:Button({ Name = "Print Flags", Callback = function()
    for k, v in pairs(MatchaUI.Flags) do print(k, v) end
end })
config:Button({ Name = "Unload", Callback = function() win:Unload() end })

-- Reading values from your own loops:
--   if MatchaUI.Flags.aim_on then ... end

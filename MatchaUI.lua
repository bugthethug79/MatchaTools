--[[
    MatchaUI
    Minimal, performance-first Drawing UI library for Matcha LuaVM.

    Design rules:
      * Every Drawing object is created ONCE, when the element is created.
        Nothing is created or destroyed while the menu is in use.
      * No per-frame loops while idle. A loop only runs while you drag a
        slider or the window, and it stops on mouse release.
      * Switching tabs only toggles .Visible and repositions objects.
      * Plain Lua syntax (no +=, no continue, no type annotations).

    Usage: see example.lua / README.md
]]

local MatchaUI = { Flags = {} }
MatchaUI.__index = MatchaUI

local Tab = {}
Tab.__index = Tab
local Section = {}
Section.__index = Section

local UIS = game:GetService("UserInputService")
local Players = game:GetService("Players")

local wait_ = (task and task.wait) or wait
local spawn_ = (task and task.spawn) or spawn
local warn_ = warn or print

---------------------------------------------------------------------------
-- Theme / metrics
---------------------------------------------------------------------------
MatchaUI.Theme = {
    Background = Color3.fromRGB(22, 22, 22),
    Border     = Color3.fromRGB(51, 51, 51),
    Text       = Color3.fromRGB(221, 221, 221),
    Muted      = Color3.fromRGB(136, 136, 136),
    TabActive  = Color3.fromRGB(34, 34, 34),
    Field      = Color3.fromRGB(13, 13, 13),
    Track      = Color3.fromRGB(42, 42, 42),
    BoxBorder  = Color3.fromRGB(85, 85, 85),
    Button     = Color3.fromRGB(30, 30, 30),
}
local THEME = MatchaUI.Theme

local TEXT_SIZE = 13
local ROW = 18        -- standard row height
local PAD = 8         -- inner window padding
local GAP = 4         -- gap between rows
local HEADER_H = 22   -- title bar / tab bar height
local CHAR_W = 7      -- fallback text width per character

local FONT = 0
pcall(function() FONT = Drawing.Fonts.UI end)

local DEFAULT_COLORS = {
    Color3.fromRGB(204, 204, 204),
    Color3.fromRGB(122, 162, 247),
    Color3.fromRGB(156, 204, 101),
    Color3.fromRGB(239, 83, 80),
    Color3.fromRGB(255, 213, 79),
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function fire(cb, ...)
    if not cb then return end
    local ok, err = pcall(cb, ...)
    if not ok then warn_("[MatchaUI] callback error: " .. tostring(err)) end
end

local function v2(x, y) return Vector2.new(x, y) end

local function place(o, x, y, w, h)
    o.Position = v2(x, y)
    if w then o.Size = v2(w, h) end
end

local function inside(mx, my, r)
    return r and mx >= r[1] and mx <= r[1] + r[3] and my >= r[2] and my <= r[2] + r[4]
end

local function textWidth(t)
    local ok, b = pcall(function() return t.TextBounds end)
    if ok and b and b.X and b.X > 0 then return b.X end
    return #t.Text * CHAR_W
end

local function keyName(key)
    if key == nil then return "None" end
    local ok, n = pcall(function() return key.Name end)
    if ok and n then return n end
    return tostring(key):match("([%w_]+)$") or tostring(key)
end

local mouseObj
local function getMouse()
    local ok, pos = pcall(function() return UIS:GetMouseLocation() end)
    if ok and pos then return pos.X, pos.Y end
    if not mouseObj then mouseObj = Players.LocalPlayer:GetMouse() end
    return mouseObj.X, mouseObj.Y
end

-- Matcha may report mouse buttons through UserInputType or KeyCode,
-- so check both, each in its own pcall.
local function isMouse(input, n)
    local ok, r = pcall(function()
        return input.UserInputType == Enum.UserInputType["MouseButton" .. n]
    end)
    if ok and r then return true end
    ok, r = pcall(function()
        return input.KeyCode == Enum.KeyCode["MouseButton" .. n]
    end)
    return ok and r or false
end

local function shiftDown()
    local ok, r = pcall(function()
        return UIS:IsKeyDown(Enum.KeyCode.LeftShift) or UIS:IsKeyDown(Enum.KeyCode.RightShift)
    end)
    return ok and r
end

local KEYCHARS = {
    Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
    Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
    Space = " ", Minus = "-", Equals = "=", Period = ".", Comma = ",",
    Slash = "/", Semicolon = ";", Quote = "'", LeftBracket = "[", RightBracket = "]",
}
local SHIFTED = {
    ["1"] = "!", ["2"] = "@", ["3"] = "#", ["4"] = "$", ["5"] = "%",
    ["6"] = "^", ["7"] = "&", ["8"] = "*", ["9"] = "(", ["0"] = ")",
    ["-"] = "_", ["="] = "+", ["/"] = "?", [";"] = ":", ["."] = ">",
    [","] = "<", ["'"] = "\"", ["["] = "{", ["]"] = "}",
}
local function keyToChar(key)
    local name = keyName(key)
    local c
    if #name == 1 then c = name:lower() else c = KEYCHARS[name] end
    if not c then return nil end
    if shiftDown() then c = SHIFTED[c] or c:upper() end
    return c
end

local function round(v, decimals)
    local m = 10 ^ (decimals or 0)
    return math.floor(v * m + 0.5) / m
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
function MatchaUI.new(opts)
    opts = opts or {}
    local self = setmetatable({}, MatchaUI)

    self.X = opts.Position and opts.Position.X or 60
    self.Y = opts.Position and opts.Position.Y or 60
    self.Width = opts.Width or 280
    self.Height = 0
    self.Accent = opts.Accent or DEFAULT_COLORS[1]
    self.MenuKey = opts.MenuKey or Enum.KeyCode.RightShift
    self.Visible = true

    self.Tabs = {}
    self.Current = nil
    self.Keybinds = {}
    self.AccentObjs = {}
    self.AllObjs = {}
    self.Connections = {}

    self.bg = self:_square(THEME.Background, true, 1)
    self.outline = self:_square(THEME.Border, false, 2)
    self.title = self:_text(opts.Title or "matcha.ui", THEME.Text)
    self.sep1 = self:_square(THEME.Border, true, 2)
    self.sep2 = self:_square(THEME.Border, true, 2)

    local began = UIS.InputBegan:Connect(function(input) self:_inputBegan(input) end)
    local ended = UIS.InputEnded:Connect(function(input)
        if isMouse(input, 1) then self.Dragging = false end
    end)
    table.insert(self.Connections, began)
    table.insert(self.Connections, ended)

    self:_layout()
    return self
end

-- Drawing factories (every object is registered so Unload can remove it)
function MatchaUI:_square(color, filled, z)
    local o = Drawing.new("Square")
    o.Color = color
    o.Filled = filled
    o.Thickness = 1
    o.ZIndex = z or 1
    o.Visible = false
    table.insert(self.AllObjs, o)
    return o
end

function MatchaUI:_text(str, color, center)
    local o = Drawing.new("Text")
    o.Text = str
    o.Color = color
    o.Size = TEXT_SIZE
    o.Font = FONT
    o.Outline = false
    o.Center = center or false
    o.ZIndex = 3
    o.Visible = false
    table.insert(self.AllObjs, o)
    return o
end

function MatchaUI:_accent(o)
    o.Color = self.Accent
    table.insert(self.AccentObjs, o)
    return o
end

function MatchaUI:SetAccent(color)
    self.Accent = color
    for _, o in ipairs(self.AccentObjs) do o.Color = color end
end

function MatchaUI:SetVisible(v)
    self.Visible = v and true or false
    if not self.Visible then
        self.Dragging = false
        if self.Focused then self.Focused:_blur() end
        self.Focused = nil
        if self.Listening then self.Listening:_cancel() end
        self.Listening = nil
    end
    self:_layout()
end

function MatchaUI:Toggle()
    self:SetVisible(not self.Visible)
end

function MatchaUI:Unload()
    self.Unloaded = true
    self.Dragging = false
    for _, c in ipairs(self.Connections) do pcall(function() c:Disconnect() end) end
    for _, o in ipairs(self.AllObjs) do pcall(function() o:Remove() end) end
    self.Connections = {}
    self.AllObjs = {}
end

function MatchaUI:Tab(name)
    local tab = setmetatable({ Window = self, Name = name, Sections = {} }, Tab)
    tab.bg = self:_square(THEME.TabActive, true, 2)
    tab.label = self:_text(name, THEME.Muted, true)
    table.insert(self.Tabs, tab)
    if not self.Current then self.Current = tab end
    self:_queueLayout()
    return tab
end

function MatchaUI:SelectTab(tab)
    if self.Listening then self.Listening:_cancel() end
    self.Listening = nil
    self.Current = tab
    self:_layout()
end

-- Batches layout calls made while the UI is being built.
function MatchaUI:_queueLayout()
    if self._queued then return end
    self._queued = true
    spawn_(function()
        wait_()
        self._queued = false
        if not self.Unloaded then self:_layout() end
    end)
end

function MatchaUI:_layout()
    if self.Unloaded then return end
    local vis = self.Visible
    local x, y, w = self.X, self.Y, self.Width
    local cy = y

    place(self.title, x + PAD, cy + 4)
    self.titleRect = { x, y, w, HEADER_H }
    cy = cy + HEADER_H
    place(self.sep1, x, cy, w, 1)

    local n = #self.Tabs
    local tw = n > 0 and w / n or w
    for i, tab in ipairs(self.Tabs) do
        local tx = x + (i - 1) * tw
        local active = tab == self.Current
        place(tab.bg, tx, cy + 1, tw, HEADER_H - 1)
        place(tab.label, tx + tw / 2, cy + 5)
        tab.rect = { tx, cy, tw, HEADER_H }
        tab.label.Color = active and THEME.Text or THEME.Muted
        tab.bg.Visible = vis and active
        tab.label.Visible = vis
    end
    cy = cy + HEADER_H
    place(self.sep2, x, cy, w, 1)
    cy = cy + 1 + GAP

    local ix, iw = x + PAD, w - PAD * 2
    for _, tab in ipairs(self.Tabs) do
        local active = tab == self.Current
        for _, sec in ipairs(tab.Sections) do
            if active then
                place(sec.header, ix, cy + 5)
                cy = cy + ROW + 2
            end
            sec.header.Visible = vis and active
            for _, el in ipairs(sec.Elements) do
                if active then
                    el:Layout(ix, cy, iw)
                    cy = cy + el.Height + GAP
                end
                el:SetVisible(vis and active)
            end
        end
    end

    self.Height = cy - y + PAD - GAP
    place(self.bg, x, y, w, self.Height)
    place(self.outline, x, y, w, self.Height)
    self.bg.Visible = vis
    self.outline.Visible = vis
    self.title.Visible = vis
    self.sep1.Visible = vis
    self.sep2.Visible = vis
end

-- Runs fn(mouseX, mouseY) every frame until the left mouse button is released.
function MatchaUI:_drag(fn)
    self.Dragging = true
    spawn_(function()
        while self.Dragging and not self.Unloaded do
            local mx, my = getMouse()
            fn(mx, my)
            wait_()
        end
    end)
end

function MatchaUI:_hitElement(mx, my)
    if not self.Current then return nil end
    for _, sec in ipairs(self.Current.Sections) do
        for _, el in ipairs(sec.Elements) do
            if inside(mx, my, el.rect) then return el end
        end
    end
    return nil
end

function MatchaUI:_click(mx, my, btn)
    local winRect = { self.X, self.Y, self.Width, self.Height }
    local target = inside(mx, my, winRect) and self:_hitElement(mx, my) or nil

    if self.Focused and self.Focused ~= target then
        local f = self.Focused
        self.Focused = nil
        f:_blur()
    end
    if self.Listening and self.Listening ~= target then
        self.Listening:_cancel()
        self.Listening = nil
    end

    if not inside(mx, my, winRect) then return end

    if btn == 1 and inside(mx, my, self.titleRect) then
        local ox, oy = mx - self.X, my - self.Y
        self:_drag(function(px, py)
            self.X = px - ox
            self.Y = py - oy
            self:_layout()
        end)
        return
    end

    if btn == 1 then
        for _, tab in ipairs(self.Tabs) do
            if inside(mx, my, tab.rect) then
                if tab ~= self.Current then self:SelectTab(tab) end
                return
            end
        end
    end

    if target and target.Click then target:Click(mx, my, btn) end
end

function MatchaUI:_inputBegan(input)
    if self.Unloaded then return end

    local m1, m2 = isMouse(input, 1), isMouse(input, 2)
    if m1 or m2 then
        if not self.Visible then return end
        local mx, my = getMouse()
        self:_click(mx, my, m1 and 1 or 2)
        return
    end

    local key = input.KeyCode
    if key == nil or key == Enum.KeyCode.Unknown then return end

    if self.Focused then
        self.Focused:_key(key)
        return
    end
    if self.Listening then
        local l = self.Listening
        self.Listening = nil
        l:_bind(key)
        return
    end
    if key == self.MenuKey then
        self:Toggle()
        return
    end
    for _, kb in ipairs(self.Keybinds) do
        if kb.Value == key then fire(kb.Callback, key) end
    end
end

---------------------------------------------------------------------------
-- Tab / Section
---------------------------------------------------------------------------
function Tab:Section(name)
    local win = self.Window
    local sec = setmetatable({ Tab = self, Window = win, Name = name, Elements = {} }, Section)
    sec.header = win:_text(name, THEME.Muted)
    table.insert(self.Sections, sec)
    win:_queueLayout()
    return sec
end

function Section:_add(el, flag, value)
    el.Window = self.Window
    el.Flag = flag
    if flag then MatchaUI.Flags[flag] = value end
    table.insert(self.Elements, el)
    self.Window:_queueLayout()
    return el
end

local function setFlag(el, value)
    if el.Flag then MatchaUI.Flags[el.Flag] = value end
end

---------------------------------------------------------------------------
-- Toggle      label ................ [■]
---------------------------------------------------------------------------
function Section:Toggle(o)
    local win = self.Window
    local el = { Height = ROW, Value = o.Default and true or false, Callback = o.Callback }
    el.label = win:_text(o.Name or "Toggle", THEME.Text)
    el.fill = win:_accent(win:_square(win.Accent, true, 2))
    el.box = win:_square(THEME.BoxBorder, false, 3)

    function el:Layout(x, y, w)
        place(self.label, x, y + 2)
        place(self.fill, x + w - 10, y + 4, 10, 10)
        place(self.box, x + w - 10, y + 4, 10, 10)
        self.rect = { x, y, w, ROW }
    end
    function el:SetVisible(v)
        self.Shown = v
        self.label.Visible = v
        self.box.Visible = v
        self.fill.Visible = v and self.Value
    end
    function el:Set(v)
        self.Value = v and true or false
        self.fill.Visible = self.Shown and self.Value or false
        setFlag(self, self.Value)
        fire(self.Callback, self.Value)
    end
    function el:Get() return self.Value end
    function el:Click(_, _, btn) if btn == 1 then self:Set(not self.Value) end end

    return self:_add(el, o.Flag or o.Name, el.Value)
end

---------------------------------------------------------------------------
-- Slider      label ............... 120
--             [=======-----------------]
---------------------------------------------------------------------------
function Section:Slider(o)
    local win = self.Window
    local el = {
        Height = 26,
        Min = o.Min or 0, Max = o.Max or 100,
        Decimals = o.Decimals or 0, Suffix = o.Suffix or "",
        Callback = o.Callback,
    }
    el.Value = round(math.max(el.Min, math.min(el.Max, o.Default or el.Min)), el.Decimals)
    el.label = win:_text(o.Name or "Slider", THEME.Text)
    el.valueText = win:_text("", THEME.Muted)
    el.track = win:_square(THEME.Track, true, 2)
    el.fill = win:_accent(win:_square(win.Accent, true, 3))

    function el:_refresh()
        self.valueText.Text = self:_fmt()
        if self.lx then
            local pct = (self.Value - self.Min) / (self.Max - self.Min)
            place(self.valueText, self.lx + self.lw - textWidth(self.valueText), self.ly + 1)
            self.fill.Size = v2(math.max(0, self.lw * pct), 4)
        end
    end
    function el:Layout(x, y, w)
        self.lx, self.ly, self.lw = x, y, w
        place(self.label, x, y + 1)
        place(self.track, x, y + 18, w, 4)
        place(self.fill, x, y + 18, 0, 4)
        self.rect = { x, y, w, self.Height }
        self:_refresh()
    end
    function el:SetVisible(v)
        self.label.Visible = v
        self.valueText.Visible = v
        self.track.Visible = v
        self.fill.Visible = v
    end
    function el:Set(v)
        v = round(math.max(self.Min, math.min(self.Max, v)), self.Decimals)
        if v == self.Value then return end
        self.Value = v
        self:_refresh()
        setFlag(self, v)
        fire(self.Callback, v)
    end
    function el:Get() return self.Value end
    function el:_fromMouse(mx)
        local pct = math.max(0, math.min(1, (mx - self.lx) / self.lw))
        self:Set(self.Min + pct * (self.Max - self.Min))
    end
    function el:Click(mx, _, btn)
        if btn ~= 1 then return end
        self:_fromMouse(mx)
        self.Window:_drag(function(px) self:_fromMouse(px) end)
    end

    function el:_fmt()
        if self.Decimals == 0 then return string.format("%d", self.Value) .. self.Suffix end
        return string.format("%." .. self.Decimals .. "f", self.Value) .. self.Suffix
    end
    el.valueText.Text = el:_fmt()
    return self:_add(el, o.Flag or o.Name, el.Value)
end

---------------------------------------------------------------------------
-- Dropdown    label ........... < Head >
-- Left click = next option, right click = previous option.
---------------------------------------------------------------------------
function Section:Dropdown(o)
    local win = self.Window
    local el = { Height = ROW, Options = o.Options or {}, Callback = o.Callback }
    el.Index = 1
    for i, opt in ipairs(el.Options) do
        if opt == o.Default then el.Index = i end
    end
    el.Value = el.Options[el.Index]
    el.label = win:_text(o.Name or "Dropdown", THEME.Text)
    el.valueText = win:_text("", THEME.Muted)

    function el:_refresh()
        self.valueText.Text = "< " .. tostring(self.Value) .. " >"
        if self.lx then
            place(self.valueText, self.lx + self.lw - textWidth(self.valueText), self.ly + 2)
        end
    end
    function el:Layout(x, y, w)
        self.lx, self.ly, self.lw = x, y, w
        place(self.label, x, y + 2)
        self.rect = { x, y, w, ROW }
        self:_refresh()
    end
    function el:SetVisible(v)
        self.label.Visible = v
        self.valueText.Visible = v
    end
    function el:Set(value)
        for i, opt in ipairs(self.Options) do
            if opt == value then
                self.Index = i
                self.Value = opt
                self:_refresh()
                setFlag(self, opt)
                fire(self.Callback, opt)
                return
            end
        end
    end
    function el:SetOptions(list, value)
        self.Options = list
        self.Index = 1
        self.Value = list[1]
        if value then self:Set(value) else self:_refresh() end
    end
    function el:Get() return self.Value end
    function el:Click(_, _, btn)
        local n = #self.Options
        if n == 0 then return end
        local i = btn == 2 and self.Index - 1 or self.Index + 1
        if i > n then i = 1 elseif i < 1 then i = n end
        self:Set(self.Options[i])
    end

    return self:_add(el, o.Flag or o.Name, el.Value)
end

---------------------------------------------------------------------------
-- Keybind     label ................ [F]
-- Click it, then press a key. Escape / Backspace clears the bind.
-- Callback(key) fires when the bound key is pressed.
-- Changed(key) fires when the bind is changed.
---------------------------------------------------------------------------
function Section:Keybind(o)
    local win = self.Window
    local el = { Height = ROW, Value = o.Default, Callback = o.Callback, Changed = o.Changed }
    el.label = win:_text(o.Name or "Keybind", THEME.Text)
    el.keyText = win:_text("", THEME.Muted)

    function el:_refresh(listening)
        self.keyText.Text = "[" .. (listening and "..." or keyName(self.Value)) .. "]"
        if self.lx then
            place(self.keyText, self.lx + self.lw - textWidth(self.keyText), self.ly + 2)
        end
    end
    function el:Layout(x, y, w)
        self.lx, self.ly, self.lw = x, y, w
        place(self.label, x, y + 2)
        self.rect = { x, y, w, ROW }
        self:_refresh(self.Window.Listening == self)
    end
    function el:SetVisible(v)
        self.label.Visible = v
        self.keyText.Visible = v
    end
    function el:Set(key)
        self.Value = key
        self:_refresh(false)
        setFlag(self, key)
        fire(self.Changed, key)
    end
    function el:Get() return self.Value end
    function el:_bind(key)
        if key == Enum.KeyCode.Escape or key == Enum.KeyCode.Backspace then key = nil end
        self:Set(key)
    end
    function el:_cancel() self:_refresh(false) end
    function el:Click(_, _, btn)
        if btn ~= 1 then return end
        if self.Window.Listening == self then
            self.Window.Listening = nil
            self:_cancel()
        else
            self.Window.Listening = self
            self:_refresh(true)
        end
    end

    table.insert(win.Keybinds, el)
    return self:_add(el, o.Flag or o.Name, el.Value)
end

---------------------------------------------------------------------------
-- ColorPicker label ............... [██]
-- Left click = next preset color, right click = previous.
---------------------------------------------------------------------------
function Section:ColorPicker(o)
    local win = self.Window
    local el = { Height = ROW, Colors = o.Colors or DEFAULT_COLORS, Callback = o.Callback }
    el.Value = o.Default or el.Colors[1]
    el.Index = 1
    for i, c in ipairs(el.Colors) do
        if c == el.Value then el.Index = i end
    end
    el.label = win:_text(o.Name or "Color", THEME.Text)
    el.swatch = win:_square(el.Value, true, 2)
    el.box = win:_square(THEME.BoxBorder, false, 3)

    function el:Layout(x, y, w)
        place(self.label, x, y + 2)
        place(self.swatch, x + w - 20, y + 4, 20, 10)
        place(self.box, x + w - 20, y + 4, 20, 10)
        self.rect = { x, y, w, ROW }
    end
    function el:SetVisible(v)
        self.label.Visible = v
        self.swatch.Visible = v
        self.box.Visible = v
    end
    function el:Set(c)
        self.Value = c
        self.swatch.Color = c
        for i, pc in ipairs(self.Colors) do
            if pc == c then self.Index = i end
        end
        setFlag(self, c)
        fire(self.Callback, c)
    end
    function el:Get() return self.Value end
    function el:Click(_, _, btn)
        local n = #self.Colors
        local i = btn == 2 and self.Index - 1 or self.Index + 1
        if i > n then i = 1 elseif i < 1 then i = n end
        self:Set(self.Colors[i])
    end

    return self:_add(el, o.Flag or o.Name, el.Value)
end

---------------------------------------------------------------------------
-- TextBox     label      [ default    ]
-- Click to focus, type, Enter / click elsewhere to confirm.
-- Callback(text) fires when the box loses focus.
---------------------------------------------------------------------------
function Section:TextBox(o)
    local win = self.Window
    local el = {
        Height = 20, Value = o.Default or "", Callback = o.Callback,
        MaxLength = o.MaxLength or 64, FieldWidth = o.Width or 120,
    }
    el.label = win:_text(o.Name or "TextBox", THEME.Text)
    el.field = win:_square(THEME.Field, true, 2)
    el.box = win:_square(THEME.Border, false, 3)
    el.valueText = win:_text("", THEME.Text)

    function el:_refresh()
        local focused = self.Window.Focused == self
        local shown = self.Value .. (focused and "_" or "")
        local maxChars = math.floor((self.FieldWidth - 8) / CHAR_W)
        if #shown > maxChars then shown = shown:sub(#shown - maxChars + 1) end
        self.valueText.Text = shown
        self.box.Color = focused and THEME.Muted or THEME.Border
    end
    function el:Layout(x, y, w)
        local fx = x + w - self.FieldWidth
        place(self.label, x, y + 3)
        place(self.field, fx, y + 1, self.FieldWidth, 18)
        place(self.box, fx, y + 1, self.FieldWidth, 18)
        place(self.valueText, fx + 4, y + 3)
        self.rect = { x, y, w, self.Height }
        self:_refresh()
    end
    function el:SetVisible(v)
        self.label.Visible = v
        self.field.Visible = v
        self.box.Visible = v
        self.valueText.Visible = v
    end
    function el:Set(text)
        self.Value = tostring(text)
        self:_refresh()
        setFlag(self, self.Value)
        fire(self.Callback, self.Value)
    end
    function el:Get() return self.Value end
    function el:_blur()
        if self.Window.Focused == self then self.Window.Focused = nil end
        self:Set(self.Value)
    end
    function el:_key(key)
        if key == Enum.KeyCode.Return or key == Enum.KeyCode.Escape then
            self.Window.Focused = nil
            self:_blur()
        elseif key == Enum.KeyCode.Backspace then
            self.Value = self.Value:sub(1, -2)
            self:_refresh()
        else
            local c = keyToChar(key)
            if c and #self.Value < self.MaxLength then
                self.Value = self.Value .. c
                self:_refresh()
            end
        end
    end
    function el:Click(_, _, btn)
        if btn ~= 1 then return end
        self.Window.Focused = self
        self:_refresh()
    end

    return self:_add(el, o.Flag or o.Name, el.Value)
end

---------------------------------------------------------------------------
-- Button      [        Save        ]
---------------------------------------------------------------------------
function Section:Button(o)
    local win = self.Window
    local el = { Height = 20, Callback = o.Callback }
    el.bg = win:_square(THEME.Button, true, 2)
    el.box = win:_square(THEME.Border, false, 3)
    el.label = win:_text(o.Name or "Button", THEME.Text, true)

    function el:Layout(x, y, w)
        place(self.bg, x, y, w, self.Height)
        place(self.box, x, y, w, self.Height)
        place(self.label, x + w / 2, y + 3)
        self.rect = { x, y, w, self.Height }
    end
    function el:SetVisible(v)
        self.bg.Visible = v
        self.box.Visible = v
        self.label.Visible = v
    end
    function el:Click(_, _, btn)
        if btn == 1 then fire(self.Callback) end
    end

    return self:_add(el, nil)
end

---------------------------------------------------------------------------
-- Label       plain text line
---------------------------------------------------------------------------
function Section:Label(textStr)
    local win = self.Window
    local el = { Height = ROW }
    el.label = win:_text(textStr or "", THEME.Text)

    function el:Layout(x, y) place(self.label, x, y + 2) end
    function el:SetVisible(v) self.label.Visible = v end
    function el:Set(t) self.label.Text = tostring(t) end

    return self:_add(el, nil)
end

return MatchaUI

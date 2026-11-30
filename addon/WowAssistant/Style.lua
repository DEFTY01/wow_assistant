-- WoW Assistant: fonts and the look of the windows.
--
-- Fonts: the game's own fonts have no ő and ű (they show as boxes), so the addon brings its own:
-- Fira Sans for text and Cinzel for titles (Fonts/, SIL Open Font License). Chat and tooltips keep
-- the game's font, so text sent there gets ő -> ö and ű -> ü.
--
-- Styles (Options, or /wa style rune | wow | flat; shown after /reload):
--   rune  the default: dark slate with a thin glowing blue rune line, diamond studs in the corners,
--         soft gold titles, flat buttons;
--   wow   the game's dialog border and dark stone background, the game's own buttons and tabs;
--   flat  the plain dark panel with a thin gold edge (close to Daylight UI).

local _, WA = ...
local L = WA.L
local S = {}
WA.Style = S

local FONT_DIR = "Interface\\AddOns\\WowAssistant\\Fonts\\"
S.BODY = FONT_DIR .. "FiraSans-Medium.ttf"
S.TITLE = FONT_DIR .. "Cinzel-Black.ttf"
S.GOLD = { 1, 0.82, 0 }

---------------------------------------------------------------------------
-- fonts
---------------------------------------------------------------------------
local function MakeFont(name, path, size, r, g, b)
  local f = CreateFont(name)
  -- a missing file (e.g. an install from the browser, which cannot copy fonts) falls back to the game's font
  if f:SetFont(path, size, "") == false or not f:GetFont() then f:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "") end
  f:SetTextColor(r, g, b)
  f:SetShadowColor(0, 0, 0, 1)
  f:SetShadowOffset(1, -1)
  return f
end
-- The same names as the game's font objects, with "WowAssistant" in front.
-- Colours: one set, used everywhere (gold for titles, parchment white for text, muted brown-grey).
S.C = {
  gold = { 1, 0.82, 0 }, text = { 0.93, 0.9, 0.82 }, muted = { 0.62, 0.57, 0.48 },
  bg = { 0.055, 0.047, 0.04 }, panel = { 0.095, 0.08, 0.062 }, card = { 0.12, 0.1, 0.075 },
  edge = { 0.55, 0.43, 0.2 },
}
S.HEX = { gold = "ffd100", text = "ede6d1", muted = "9e917a", good = "5ee05e", warn = "ff9933", bad = "ff5a5a" }

-- The same names as the game's font objects, with "WowAssistant" in front. Body text is at least 12.
MakeFont("WowAssistantFontTitle", S.TITLE, 16, 1, 0.82, 0)
MakeFont("WowAssistantFontPage", S.TITLE, 19, 1, 0.82, 0)
MakeFont("WowAssistantFontHeader", S.TITLE, 13, 1, 0.82, 0)
MakeFont("WowAssistantFontNav", S.TITLE, 13, 0.93, 0.9, 0.82)
MakeFont("WowAssistantFontBig", S.BODY, 21, 1, 1, 1)
MakeFont("WowAssistantFontNormal", S.BODY, 13, 1, 0.82, 0)
MakeFont("WowAssistantFontNormalSmall", S.BODY, 12, 1, 0.82, 0)
MakeFont("WowAssistantFontHighlight", S.BODY, 13, 0.93, 0.9, 0.82)
MakeFont("WowAssistantFontHighlightSmall", S.BODY, 12, 0.93, 0.9, 0.82)
MakeFont("WowAssistantFontMuted", S.BODY, 12, 0.62, 0.57, 0.48)
MakeFont("WowAssistantFontDisableSmall", S.BODY, 11, 0.62, 0.57, 0.48)

-- For text shown in the game's own font (chat, tooltips).
local FIX = { ["ő"] = "ö", ["ű"] = "ü", ["Ő"] = "Ö", ["Ű"] = "Ü", ["→"] = "->", ["»"] = "»", ["↑"] = "^", ["↓"] = "v", ["…"] = "...", ["≈"] = "~" }
function S.Fix(s)
  if type(s) ~= "string" then return s end
  return (s:gsub("[\226\197][\128-\191][\128-\191]?", function(c) return FIX[c] end))
end
WA.Fix = S.Fix

-- string.upper works on bytes, so it leaves the accented letters lower case (BECSüLT).
local UPPER = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ö"] = "Ö", ["ő"] = "Ő", ["ú"] = "Ú", ["ü"] = "Ü", ["ű"] = "Ű" }
function S.Upper(s)
  s = tostring(s or ""):upper()
  return (s:gsub("[\195\197][\128-\191]", function(c) return UPPER[c] end))
end
local LOWER = {}
for k, v in pairs(UPPER) do LOWER[v] = k end
function S.Lower(s)
  s = tostring(s or ""):lower()
  return (s:gsub("[\195\197][\128-\191]", function(c) return LOWER[c] end))
end

---------------------------------------------------------------------------
-- style
---------------------------------------------------------------------------
function S.Name()
  local st = WA.db and WA.db.style
  if st == "wow" or st == "flat" then return st end
  return "rune"
end
function S.Wow() return S.Name() == "wow" end
function S.Rune() return S.Name() == "rune" end
S.NAMES = WA.LR { { "rune", L"Runestone" }, { "wow", L"Game frame" }, { "flat", L"Flat" } }

-- Tints for highlights, selections and rules: kind -> colour; the caller gives the alpha.
-- wow and flat keep the warm gold of 2.36; rune is cool slate with the rune blue.
S.T = { accent = { 1, 0.82, 0 }, hover = { 1, 0.9, 0.7 }, rule = { 1, 0.82, 0 }, cardbg = { 0.14, 0.115, 0.08 } }
local RUNE = {
  C = { gold = { 0.91, 0.76, 0.42 }, text = { 0.89, 0.9, 0.92 }, muted = { 0.6, 0.64, 0.68 },
    bg = { 0.082, 0.094, 0.11 }, panel = { 0.094, 0.11, 0.13 }, card = { 0.106, 0.125, 0.15 },
    edge = { 0.42, 0.5, 0.58 } },
  T = { accent = { 0.37, 0.83, 1 }, hover = { 0.55, 0.8, 1 }, rule = { 0.45, 0.55, 0.65 }, cardbg = { 0.106, 0.125, 0.15 } },
  HEX = { text = "e3e6ea", muted = "9aa3ad" },
}
local FONT_ROLE = {
  WowAssistantFontTitle = "gold", WowAssistantFontPage = "gold", WowAssistantFontHeader = "gold",
  WowAssistantFontNav = "text", WowAssistantFontNormal = "gold", WowAssistantFontNormalSmall = "gold",
  WowAssistantFontHighlight = "text", WowAssistantFontHighlightSmall = "text",
  WowAssistantFontMuted = "muted", WowAssistantFontDisableSmall = "muted",
}

-- The chosen style's colours, once the saved setting is known. The tables are changed in place,
-- so code holding S.C, S.T or S.HEX sees the new values.
function S.Apply()
  if not S.Rune() then return end
  for k, v in pairs(RUNE.C) do S.C[k] = v end
  for k, v in pairs(RUNE.T) do S.T[k] = v end
  for k, v in pairs(RUNE.HEX) do S.HEX[k] = v end
  for name, role in pairs(FONT_ROLE) do
    local f, c = _G[name], S.C[role]
    if f and f.SetTextColor then f:SetTextColor(c[1], c[2], c[3]) end
  end
end
table.insert(WA.onLoad, 1, S.Apply)

function S.Tint(tex, kind, alpha)
  local c = S.T[kind] or S.T.accent
  tex:SetColorTexture(c[1], c[2], c[3], alpha or 1)
  return tex
end

-- A frame of the addon's own (the session bar, its panel) in the chosen style.
function S.Skin(f, alpha)
  if not (S.Rune() and f.SetBackdropColor) then return end
  local bg, ac = S.C.bg, S.T.accent
  f:SetBackdropColor(bg[1], bg[2], bg[3], alpha or 0.9)
  f:SetBackdropBorderColor(ac[1], ac[2], ac[3], 0.45)
end

local function Rotate(tex, rad)
  return tex.SetRotation ~= nil and pcall(tex.SetRotation, tex, rad)
end

-- rune: a flat square close button with an X.
function S.CloseButton(f)
  local b = CreateFrame("Button", nil, f, "BackdropTemplate")
  b:SetSize(24, 24)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    b:SetBackdropColor(S.C.card[1], S.C.card[2], S.C.card[3], 1)
    b:SetBackdropBorderColor(S.C.edge[1], S.C.edge[2], S.C.edge[3], 0.8)
  end
  local drawn = true
  for _, r in ipairs({ math.pi / 4, -math.pi / 4 }) do
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetSize(12, 2)
    t:SetPoint("CENTER")
    t:SetColorTexture(0.79, 0.81, 0.83, 1)
    if not Rotate(t, r) then t:Hide() drawn = false end
  end
  if not drawn then
    local x = b:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlight")
    x:SetPoint("CENTER", 0, 1)
    x:SetText("x")
  end
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", 1, -1)
  hl:SetPoint("BOTTOMRIGHT", -1, 1)
  S.Tint(hl, "hover", 0.15)
  b:SetScript("OnClick", function() f:Hide() end)
  return b
end

-- rune: the window's edge, its two lines and the four diamond studs.
local function RuneFrame(f)
  local bg, ac = S.C.bg, S.T.accent
  f:SetBackdrop(S.FLAT)
  f:SetBackdropColor(bg[1], bg[2], bg[3], 0.97)
  f:SetBackdropBorderColor(0.03, 0.035, 0.045, 1)
  -- the stone is lighter towards the top
  local shade = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  shade:SetPoint("TOPLEFT", 1, -1)
  shade:SetPoint("TOPRIGHT", -1, -1)
  shade:SetHeight(160)
  shade:SetColorTexture(1, 1, 1, 1)
  local ok = shade.SetGradient and CreateColor
    and pcall(shade.SetGradient, shade, "VERTICAL", CreateColor(0.2, 0.23, 0.27, 0), CreateColor(0.2, 0.23, 0.27, 0.35))
  if not ok then shade:SetColorTexture(0.2, 0.23, 0.27, 0.12) end
  if type(f.art) ~= "table" then f.art = {} end
  table.insert(f.art, shade)
  local function Line(inset, r, g, b, a)
    local l = CreateFrame("Frame", nil, f, "BackdropTemplate")
    table.insert(f.art, l)
    l:SetPoint("TOPLEFT", inset, -inset)
    l:SetPoint("BOTTOMRIGHT", -inset, inset)
    if l.SetBackdrop then
      l:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
      l:SetBackdropBorderColor(r, g, b, a)
    end
    return l
  end
  Line(2, 0.23, 0.27, 0.31, 1)
  f.glow = Line(4, ac[1], ac[2], ac[3], 0.45)
  local studs = CreateFrame("Frame", nil, f)
  table.insert(f.art, studs)
  studs:SetAllPoints()
  studs:SetFrameLevel(f.glow:GetFrameLevel() + 1)
  f.studs = {} -- corner -> its textures (a resizable window gives the bottom right one to its grip)
  for _, p in ipairs({ { "TOPLEFT", 9, -9 }, { "TOPRIGHT", -9, -9 }, { "BOTTOMLEFT", 9, 9 }, { "BOTTOMRIGHT", -9, 9 } }) do
    f.studs[p[1]] = {}
    for i, d in ipairs({ { 18, ac[1], ac[2], ac[3], 0.18 }, { 11, ac[1], ac[2], ac[3], 1 }, { 6, 0.055, 0.165, 0.21, 1 } }) do
      local t = studs:CreateTexture(nil, "OVERLAY", nil, i)
      t:SetSize(d[1], d[1])
      t:SetPoint("CENTER", f, p[1], p[2], p[3])
      t:SetColorTexture(d[2], d[3], d[4], d[5])
      if not Rotate(t, math.pi / 4) and i == 1 then t:Hide() end
      f.studs[p[1]][i] = t
    end
  end
end

local function Try(kind, name, parent, template)
  local ok, f = pcall(CreateFrame, kind, name, parent, template)
  if ok and f then return f end
  return nil
end

local DIALOG = {
  bgFile = "Interface\\Buttons\\WHITE8x8",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
  tile = false, edgeSize = 32,
  insets = { left = 11, right = 11, top = 11, bottom = 11 },
}
local FLAT = { bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 }
S.FLAT = FLAT

-- A plain panel: solid colour with a 1 px edge (cards, the side menu).
function S.Panel(f, color, edge, edgeAlpha)
  if not f.SetBackdrop then return f end
  f:SetBackdrop(FLAT)
  local c, e = color or S.C.panel, edge or S.C.edge
  f:SetBackdropColor(c[1], c[2], c[3], 0.95)
  f:SetBackdropBorderColor(e[1], e[2], e[3], edgeAlpha or 0.35)
  return f
end

-- A movable window with a title and a close button. Returns the frame; frame.inset is how far
-- content keeps from the edges, frame.top where content may start.
-- wow: dark stone with the gold dialog border and the title banner on the top edge.
function S.Window(name, w, h, title)
  local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
  local banner
  f:SetSize(w, h)
  f:SetPoint("CENTER")
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetClampedToScreen(true)
  tinsert(UISpecialFrames, name)
  f.title = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontTitle")
  local close
  if S.Rune() then
    RuneFrame(f)
    f.emblem = f:CreateTexture(nil, "ARTWORK")
    f.emblem:SetTexture("Interface\\AddOns\\WowAssistant\\Media\\Waystone")
    f.emblem:SetSize(24, 24)
    f.emblem:SetPoint("TOPLEFT", 16, -11)
    f.title:SetPoint("LEFT", f.emblem, "RIGHT", 8, 0)
    local rule = f:CreateTexture(nil, "ARTWORK")
    S.Tint(rule, "rule", 0.45)
    rule:SetHeight(1)
    rule:SetPoint("TOPLEFT", 12, -42)
    rule:SetPoint("TOPRIGHT", -12, -42)
    if type(f.art) ~= "table" then f.art = {} end
    table.insert(f.art, rule)
    close = S.CloseButton(f)
    close:SetPoint("TOPRIGHT", -18, -10)
    f.inset = 16
    f.top = 52
  elseif S.Wow() then
    close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f:SetBackdrop(DIALOG)
    f:SetBackdropColor(S.C.bg[1], S.C.bg[2], S.C.bg[3], 0.97)
    -- a warm glow from the top, so the stone is not flat black
    local glow = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetPoint("TOPLEFT", 11, -11)
    glow:SetPoint("TOPRIGHT", -11, -11)
    glow:SetHeight(120)
    glow:SetColorTexture(0.55, 0.4, 0.18, 0.08)
    if type(f.art) ~= "table" then f.art = {} end
    table.insert(f.art, glow)
    -- the title banner sits on the top edge
    banner = f:CreateTexture(nil, "ARTWORK")
    banner:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    banner:SetPoint("TOP", 0, 12)
    f.banner = banner
    f.title:SetPoint("TOP", banner, "TOP", 0, -14)
    f.inset = 16
    close:SetPoint("TOPRIGHT", -4, -4)
    f.top = 34
  else
    close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f:SetBackdrop(FLAT)
    f:SetBackdropColor(0.05, 0.04, 0.03, 0.96)
    f:SetBackdropBorderColor(0.45, 0.35, 0.15, 1)
    f.inset = 10
    f.title:SetFontObject("WowAssistantFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -8)
    close:SetPoint("TOPRIGHT", 2, 2)
    f.top = 26
  end
  f.title:SetText(title or "")
  if banner then
    -- Only the middle ~55% of the banner texture is the plate the text sits on (the rest is the
    -- curled ends), so size it from the measured text and never wider than the window.
    local bw = math.max(256, f.title:GetStringWidth() / 0.55 + 20)
    if w and w > 0 then bw = math.min(bw, w - 20) end
    banner:SetSize(bw, 64)
  end
  f.close = close
  return f
end

-- A window of S.Window shown inside another (the main window): without its frame, close button,
-- emblem and resize grip, filling the parent, not movable and not closed by Escape on its own.
function S.Embed(f, parent)
  if f.embedded == true then return f end
  f.embedded = true
  f:SetParent(parent)
  f:ClearAllPoints()
  f:SetAllPoints(parent)
  if f.SetFrameStrata and parent.GetFrameStrata then f:SetFrameStrata(parent:GetFrameStrata() or "HIGH") end
  if f.SetFrameLevel and parent.GetFrameLevel then f:SetFrameLevel((tonumber(parent:GetFrameLevel()) or 1) + 2) end
  if f.SetToplevel then f:SetToplevel(false) end
  f:SetMovable(false)
  f:SetScript("OnDragStart", nil)
  f:SetScript("OnDragStop", nil)
  if f.SetBackdrop then f:SetBackdrop(nil) end
  for _, x in ipairs(type(f.art) == "table" and f.art or {}) do x:Hide() end
  for _, k in ipairs({ "close", "emblem", "banner", "grip" }) do if type(f[k]) == "table" then f[k]:Hide() end end
  local name = f.GetName and f:GetName()
  for i = #(UISpecialFrames or {}), 1, -1 do
    if name and UISpecialFrames[i] == name then table.remove(UISpecialFrames, i) end
  end
  return f
end

local function FontButton(b)
  b:SetNormalFontObject("WowAssistantFontNormal")
  b:SetHighlightFontObject("WowAssistantFontHighlight")
  b:SetDisabledFontObject("WowAssistantFontDisableSmall")
  return b
end

function S.Button(parent, text, w, onClick)
  local b
  if S.Rune() then
    -- flat: slate with a thin edge, the rune blue under the mouse
    b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w, 22)
    if b.SetBackdrop then
      b:SetBackdrop(FLAT)
      b:SetBackdropColor(S.C.card[1], S.C.card[2], S.C.card[3], 1)
      b:SetBackdropBorderColor(S.C.edge[1], S.C.edge[2], S.C.edge[3], 0.7)
    end
    local fs = b:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlight")
    fs:SetPoint("LEFT", 6, 0)
    fs:SetPoint("RIGHT", -6, 0)
    fs:SetWordWrap(false)
    b:SetFontString(fs)
    b:SetNormalFontObject("WowAssistantFontHighlight")
    b:SetHighlightFontObject("WowAssistantFontHighlight")
    b:SetDisabledFontObject("WowAssistantFontDisableSmall")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    S.Tint(hl, "hover", 0.14)
    if b.SetPushedTextOffset then b:SetPushedTextOffset(1, -1) end
  else
    b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    FontButton(b)
  end
  b:SetText(text)
  if onClick then b:SetScript("OnClick", onClick) end
  return b
end

function S.Check(parent, label, onClick)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(22, 22)
  c.label = c:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
  c.label:SetPoint("LEFT", c, "RIGHT", 1, 0)
  c.label:SetText(label)
  local tick = S.Rune() and c.GetCheckedTexture and c:GetCheckedTexture()
  if tick then
    -- the rune style's tick is the rune blue
    if tick.SetDesaturated then tick:SetDesaturated(true) end
    tick:SetVertexColor(S.T.accent[1], S.T.accent[2], S.T.accent[3])
  end
  if onClick then c:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end) end
  return c
end

-- A search box with its label on the left.
function S.Search(parent, label, w, onChange)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20)
  e:SetAutoFocus(false)
  e:SetFontObject("WowAssistantFontHighlightSmall")
  e:SetScript("OnTextChanged", function(self) onChange(self:GetText() or "") end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e.label = parent:CreateFontString(nil, "OVERLAY", "WowAssistantFontNormalSmall")
  e.label:SetPoint("RIGHT", e, "LEFT", -8, 0)
  e.label:SetText(label)
  return e
end

-- Dropdown: items() -> { { value, label }, ... }; get() -> current value; set(value).
-- The game's current dropdown where it exists, the older UIDropDownMenu otherwise, and a button
-- that steps through the values as a last resort. :Refresh() updates the shown text.
local ddCount = 0
function S.Dropdown(parent, w, items, get, set)
  local function LabelOf(v)
    for _, it in ipairs(items()) do if it[1] == v then return it[2] end end
    return tostring(v)
  end
  local dd = Try("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
  if dd and dd.SetupMenu then
    dd:SetWidth(w)
    dd:SetupMenu(function(_, root)
      for _, it in ipairs(items()) do
        root:CreateRadio(it[2], function() return get() == it[1] end, function() set(it[1]) end)
      end
    end)
    if type(dd.Text) == "table" and dd.Text.SetFontObject then dd.Text:SetFontObject("WowAssistantFontHighlightSmall") end
    function dd:Refresh() if self.GenerateMenu then self:GenerateMenu() end end
    return dd
  end
  ddCount = ddCount + 1
  dd = UIDropDownMenu_Initialize and Try("Frame", "WowAssistantDropdown" .. ddCount, parent, "UIDropDownMenuTemplate")
  if dd then
    UIDropDownMenu_SetWidth(dd, w - 20)
    UIDropDownMenu_Initialize(dd, function()
      for _, it in ipairs(items()) do
        local info = UIDropDownMenu_CreateInfo()
        info.text, info.checked = it[2], get() == it[1]
        info.func = function() set(it[1]) UIDropDownMenu_SetText(dd, it[2]) CloseDropDownMenus() end
        UIDropDownMenu_AddButton(info)
      end
    end)
    function dd:Refresh() UIDropDownMenu_SetText(self, LabelOf(get())) end
    dd:Refresh()
    return dd
  end
  local b = S.Button(parent, "", w)
  b:SetScript("OnClick", function()
    local list = items()
    for i, it in ipairs(list) do
      if it[1] == get() then set(list[i % #list + 1][1]) b:Refresh() return end
    end
    if list[1] then set(list[1][1]) end
    b:Refresh()
  end)
  function b:Refresh() self:SetText(LabelOf(get())) end
  b:Refresh()
  return b
end

-- Page tabs. wow: the game's tabs under the window; flat: a row of buttons at the top.
-- Returns { Select(id) }; .height is the room the tabs take at the top (0 for wow).
function S.Tabs(f, list, onSelect)
  local T = { buttons = {}, height = 0 }
  local wow = S.Wow() and PanelTemplates_SetTab and f:GetName()
  if wow then
    f.Tabs = {}
    for i, t in ipairs(list) do
      local b = Try("Button", f:GetName() .. "Tab" .. i, f, "PanelTabButtonTemplate")
      if not b then wow = false break end
      b:SetID(i)
      b:SetText(t[2])
      if PanelTemplates_TabResize then PanelTemplates_TabResize(b, 0) end
      if i == 1 then b:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, 6)
      else b:SetPoint("LEFT", f.Tabs[i - 1], "RIGHT", -12, 0) end
      b:SetScript("OnClick", function() onSelect(t[1]) end)
      f.Tabs[i] = b
      T.buttons[t[1]] = i
    end
    if wow then
      f.numTabs = #list
      PanelTemplates_SetNumTabs(f, #list)
      function T.Select(id) PanelTemplates_SetTab(f, T.buttons[id] or 1) end
      return T
    end
  end
  T.height = 28
  for i, t in ipairs(list) do
    local b = S.Button(f, t[2], 112, function() onSelect(t[1]) end)
    b:SetPoint("TOPLEFT", f.inset + (i - 1) * 116, -f.top)
    T.buttons[t[1]] = b
  end
  function T.Select(id) for k, b in pairs(T.buttons) do b:SetEnabled(k ~= id) end end
  return T
end

S.BAR = 10 -- a list's scroll bar is this wide, 4 px right of the last column

-- Where the columns of a table `width` wide go: { x, w } each. The columns marked to stretch
-- (c[5]) share what the fixed ones leave, in proportion to their base width (c[2]), but keep at
-- least half of it.
function S.Columns(cols, width, gap)
  local fixed, flex = 0, 0
  for _, c in ipairs(cols) do
    if c[5] then flex = flex + c[2] else fixed = fixed + c[2] end
  end
  local free = width - fixed - gap * (#cols - 1)
  local out, x = {}, 0
  for i, c in ipairs(cols) do
    local w = c[2]
    if c[5] and flex > 0 then w = math.max(math.floor(c[2] / 2), math.floor(free * c[2] / flex)) end
    out[i] = { x = x, w = w }
    x = x + w + gap
  end
  return out
end

-- A slim scroll bar for a list that shows `visible` of `total` entries from `offset`: drag the
-- thumb or click the track. onChange(offset) when the user moves it; bar:Set(offset, total,
-- visible) after each refresh. With nothing to scroll the thumb hides and clicks pass through.
function S.ScrollBar(parent, onChange)
  local bar = CreateFrame("Slider", nil, parent)
  bar:SetWidth(S.BAR)
  bar:SetOrientation("VERTICAL")
  bar:SetValueStep(1)
  if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
  bar:SetMinMaxValues(0, 0)
  bar:SetValue(0)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints()
  S.Tint(track, "rule", 0.18)
  local thumb = bar:CreateTexture(nil, "OVERLAY")
  thumb:SetSize(S.BAR, 30)
  S.Tint(thumb, "accent", 0.5)
  bar:SetThumbTexture(thumb)
  bar.thumb, bar.value, bar.setting = thumb, 0, false
  bar:SetScript("OnEnter", function() S.Tint(thumb, "accent", 0.85) end)
  bar:SetScript("OnLeave", function() S.Tint(thumb, "accent", 0.5) end)
  bar:SetScript("OnValueChanged", function(self, v)
    if self.setting then return end
    v = math.floor((tonumber(v) or 0) + 0.5)
    if v == self.value then return end
    self.value = v
    onChange(v)
  end)
  function bar:Set(offset, total, visible)
    local max = math.max(0, total - visible)
    offset = math.max(0, math.min(offset, max))
    self.setting = true
    self:SetMinMaxValues(0, max)
    self:SetValue(offset)
    self.setting = false
    self.value = offset
    local h = tonumber(self:GetHeight()) or 0
    thumb:SetHeight(math.max(20, total > visible and math.floor(h * visible / total) or h))
    thumb:SetAlpha(max > 0 and 1 or 0)
    self:EnableMouse(max > 0)
  end
  return bar
end

-- A scroll area with the slim scroll bar on its right; the bar hides while everything fits.
-- Returns scroll, child: set child.h to the content's height, then call scroll.Update(). The
-- wheel moves a quarter of the view a notch, a page with Shift.
function S.Scroll(f, left, top, right, bottom, width)
  local scroll = CreateFrame("ScrollFrame", nil, f)
  scroll:SetPoint("TOPLEFT", left, -top)
  scroll:SetPoint("BOTTOMRIGHT", -(right + S.BAR + 6), bottom)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(width, 10)
  scroll:SetScrollChild(child)
  local function Range()
    local total = math.floor(tonumber(child.h) or 0)
    local visible = math.floor(tonumber(scroll:GetHeight()) or 0)
    return total, visible, math.max(0, total - visible)
  end
  local bar = S.ScrollBar(scroll, function(v) scroll.ScrollTo(v) end)
  bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
  bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
  scroll.bar, scroll.offset = bar, 0
  function scroll.ScrollTo(px)
    local total, visible, max = Range()
    local v = math.max(0, math.min(max, math.floor((tonumber(px) or 0) + 0.5)))
    scroll.offset = v
    scroll:SetVerticalScroll(v)
    bar:Set(v, total, visible)
    bar:SetShown(max > 0)
  end
  function scroll.Update() scroll.ScrollTo(scroll.offset) end
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(_, delta)
    local _, visible = Range()
    local step = IsShiftKeyDown and IsShiftKeyDown() and math.max(20, visible - 40) or math.max(40, math.floor(visible / 4))
    scroll.ScrollTo(scroll.offset - delta * step)
  end)
  scroll:SetScript("OnSizeChanged", function() scroll.Update() end)
  scroll:SetScript("OnScrollRangeChanged", function() scroll.Update() end)
  return scroll, child
end

-- The wheel over a list: five entries a notch, a page with Shift. Returns the new offset.
function S.Wheel(offset, delta, total, visible)
  local step = IsShiftKeyDown and IsShiftKeyDown() and math.max(1, visible - 1) or 5
  return math.max(0, math.min(math.max(0, total - visible), offset - delta * step))
end

-- The grip in the bottom right corner of f (`corner` px in; by default where the window's border
-- ends), with its tooltip: `text`, and with reset the right click line. The rune style tints it
-- and gives it the corner's stud.
function S.Grip(f, text, reset, corner)
  local g = CreateFrame("Button", nil, f)
  g:SetSize(16, 16)
  g:SetFrameLevel((tonumber(f:GetFrameLevel()) or 1) + 20)
  corner = corner or (S.Rune() and 6 or S.Wow() and 7 or 2)
  g:SetPoint("BOTTOMRIGHT", -corner, corner)
  g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  if S.Rune() then
    -- the grip takes the corner's stud, in the rune blue
    for _, t in ipairs(type(f.studs) == "table" and f.studs.BOTTOMRIGHT or {}) do t:Hide() end
    local ac = S.T.accent
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture" }) do
      local t = g[get] and g[get](g)
      if t and t.SetDesaturated then
        t:SetDesaturated(true)
        t:SetVertexColor(ac[1], ac[2], ac[3])
      end
    end
  end
  g:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(WA.Fix(text), 1, 1, 1)
    if reset then GameTooltip:AddLine(WA.Fix(L"Right-click: back to the default size."), 0.6, 0.8, 1) end
    GameTooltip:Show()
  end)
  g:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return g
end

-- A grip in the bottom right corner that resizes the window: onStart() before a drag, onDone()
-- after it, onReset() on a right click (back to the default size).
function S.ResizeGrip(f, onDone, onReset, onStart)
  f:SetResizable(true)
  local g = S.Grip(f, L"Drag: resize the window.", onReset ~= nil)
  g:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    if onStart then onStart() end
    f.sizing = true
    f:StartSizing("BOTTOMRIGHT")
  end)
  local function Stop()
    f.sizing = nil
    f:StopMovingOrSizing()
    if onDone then onDone() end
  end
  g:SetScript("OnMouseUp", function(_, button)
    if f.sizing == true then
      Stop()
    elseif button == "RightButton" and onReset then
      onReset()
    end
  end)
  -- the window closes mid-drag (Escape): the drag ends there
  g:SetScript("OnHide", function() if f.sizing == true then Stop() end end)
  f.grip = g
  return g
end

-- Makes window f resizable from its bottom right corner and keeps its size in WA.db.sizes[key].
-- opt.w, opt.h: the default size; opt.minW, opt.minH: the least one (numbers, or functions that
-- give one); opt.onSize(w, h) lays the window out, at once and after every change. The size
-- stays within the screen; a right click on the grip brings back the default.
function S.Resizable(f, key, opt)
  local function N(v)
    if type(v) == "function" then v = v() end
    return tonumber(v) or 0
  end
  local function Bounds()
    local minW, minH = N(opt.minW), N(opt.minH)
    local maxW = math.max(minW, tonumber(UIParent:GetWidth()) or 0)
    local maxH = math.max(minH, tonumber(UIParent:GetHeight()) or 0)
    if f.SetResizeBounds then
      f:SetResizeBounds(minW, minH, maxW, maxH)
    elseif f.SetMinResize then
      f:SetMinResize(minW, minH)
      f:SetMaxResize(maxW, maxH)
    end
    return minW, minH, maxW, maxH
  end
  local function Layout(w, h)
    w, h = tonumber(w) or N(opt.w), tonumber(h) or N(opt.h)
    f.size = { w = w, h = h }
    if opt.onSize then opt.onSize(w, h) end
  end
  local function Apply(size)
    local minW, minH, maxW, maxH = Bounds()
    local w = math.max(minW, math.min(maxW, size and tonumber(size.w) or N(opt.w)))
    local h = math.max(minH, math.min(maxH, size and tonumber(size.h) or N(opt.h)))
    f:SetSize(w, h)
    Layout(w, h)
  end
  f.ApplySize = Apply
  S.ResizeGrip(f, function()
    if not WA.db or type(f.size) ~= "table" then return end
    if type(WA.db.sizes) ~= "table" then WA.db.sizes = {} end
    WA.db.sizes[key] = { w = math.floor(f.size.w + 0.5), h = math.floor(f.size.h + 0.5) }
  end, function()
    if WA.db and type(WA.db.sizes) == "table" then WA.db.sizes[key] = nil end
    Apply(nil)
  end, Bounds)
  f:SetScript("OnSizeChanged", function(_, w, h) Layout(w, h) end)
  local saved = WA.db and type(WA.db.sizes) == "table" and WA.db.sizes[key]
  Apply(type(saved) == "table" and saved or nil)
end

-- The setting; the windows change at the next /reload.
function S.Set(name)
  if name ~= "wow" and name ~= "flat" then name = "rune" end
  WA.db.style = name ~= "rune" and name or nil
  WA.Print(L"window style: " .. name .. L" (shown after /reload)")
end

WA.Command("style", function(rest)
  rest = (rest or ""):lower()
  if rest ~= "rune" and rest ~= "wow" and rest ~= "flat" then
    WA.Print(L"/wa style rune | wow | flat – now: " .. S.Name())
    return
  end
  S.Set(rest)
end, L"/wa style rune | wow | flat – window style (Runestone, game frame or flat)")

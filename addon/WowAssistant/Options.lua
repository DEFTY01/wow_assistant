-- WoW Assistant: the Options window.
--
-- Everything a /wa command switches can be switched here too. Each control runs the same
-- command (WA.Dispatch), so an option and its command always do the same thing, and it reads its
-- state from the saved setting that command writes. The tooltip names the command.
-- /wa options opens it; so do the gear on the main window, Ctrl + click on the minimap button and
-- the game's own AddOns settings.

local _, WA = ...
local L = WA.L
local O = {}
WA.Options = O

local W, H = 720, 500
local LABEL_W, GAP = 140, 24
local MIN_COL = 320 -- a column narrower than this cuts the button texts
local MIN_BTN = 84  -- a row that wraps keeps its buttons at least this wide
local frame
local controls = {} -- everything with a :Refresh()
local loadedStyle -- the style the windows were built in (a change shows after /reload)

local function St() return WA.Style end

function O.Refresh()
  if not frame then return end
  for _, c in ipairs(controls) do c:Refresh() end
end

-- Runs a /wa command, then shows the settings it changed.
local function Run(cmd)
  WA.Dispatch(cmd)
  O.Refresh()
end
O.Run = Run

local function Tip(w, text, cmd)
  local hook = w.HookScript and "HookScript" or "SetScript"
  w[hook](w, "OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if text then GameTooltip:AddLine(WA.Fix(WA.Clean(text)), 1, 1, 1, true) end
    if cmd then GameTooltip:AddLine(WA.Fix(L"Command: ") .. cmd, 0.6, 0.8, 1) end
    GameTooltip:Show()
  end)
  w[hook](w, "OnLeave", function() GameTooltip:Hide() end)
end

local function Refreshing(w, fn)
  w.Refresh = fn
  controls[#controls + 1] = w
  return w
end

---------------------------------------------------------------------------
-- layout: a column fills from the top down, in a box of its own, so the window can put the
-- boxes side by side or one under the other. What depends on the width is laid out again by the
-- box's fits: fit(w, shift) places its widgets `shift` lower (rows above it wrapped) and returns
-- how much taller it got.
---------------------------------------------------------------------------
local function Column(parent)
  local box = CreateFrame("Frame", nil, parent)
  box.fits = {}
  return { f = box, x = 0, y = 0 }
end

local function Fit(c, fn) c.f.fits[#c.f.fits + 1] = fn end

-- Lays a box out at width w; returns its height.
local function LayoutBox(box, w)
  box:SetWidth(w)
  local shift = 0
  for _, fn in ipairs(box.fits) do shift = shift + (fn(w, shift) or 0) end
  box.h = box.base + shift
  box:SetHeight(math.max(1, box.h))
  return box.h
end

local function Section(c, title)
  local h = c.f:CreateFontString(nil, "OVERLAY", "WowAssistantFontHeader")
  h:SetPoint("TOPLEFT", c.x, c.y)
  h:SetText(title)
  local rule = St().Tint(c.f:CreateTexture(nil, "ARTWORK"), "rule", 0.3)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", c.x, c.y - 20)
  rule:SetPoint("TOPRIGHT", c.f, "TOPRIGHT", 0, c.y - 20)
  c.y = c.y - 28
end

local function Label(c, text)
  local fs = c.f:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
  fs:SetPoint("TOPLEFT", c.x, c.y - 5)
  fs:SetWidth(LABEL_W - 6)
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  fs:SetText(text)
  return fs
end

local function CheckRow(c, label, get, set, tip, cmd)
  local cb = St().Check(c.f, label, set)
  cb:SetPoint("TOPLEFT", c.x - 3, c.y)
  Tip(cb, tip, cmd)
  Refreshing(cb, function(self) self:SetChecked(get() and true or false) end)
  c.y = c.y - 26
  return cb
end

local function DropRow(c, label, w, items, get, set, tip, cmd)
  Label(c, label)
  local dd = St().Dropdown(c.f, w, items, get, set)
  dd:SetPoint("TOPLEFT", c.x + LABEL_W, c.y + 1)
  Tip(dd, tip, cmd)
  controls[#controls + 1] = dd
  c.y = c.y - 30
  return dd
end

-- A row of buttons sharing the width: list = { { text, onClick, tip, cmd }, ... }. With wrap
-- (true, or the least width its texts need), a narrow box puts them on more lines (only rows that
-- wrap may follow it in its box).
local function ButtonRow(c, label, list, wrap)
  local fs = label and Label(c, label)
  local x0, y0 = c.x + (label and LABEL_W or 0), c.y
  local out = {}
  for i, b in ipairs(list) do
    out[i] = St().Button(c.f, b[1], 80, b[2])
    Tip(out[i], b[3], b[4])
  end
  Fit(c, function(w, shift)
    local avail = w - x0
    local per = #list
    if wrap then
      local least = tonumber(wrap) or MIN_BTN
      per = math.max(1, math.min(#list, math.floor((avail + 6) / (least + 6))))
    end
    local bw = math.floor((avail - (per - 1) * 6) / per)
    if fs then
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", c.x, y0 - shift - 5)
    end
    for i, btn in ipairs(out) do
      local col, line = (i - 1) % per, math.floor((i - 1) / per)
      btn:SetWidth(bw)
      btn:ClearAllPoints()
      btn:SetPoint("TOPLEFT", x0 + col * (bw + 6), y0 - shift - line * 30)
    end
    return (math.ceil(#list / per) - 1) * 30
  end)
  c.y = c.y - 30
  return out
end

local function Edit(parent, w, onEnter)
  local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  e:SetSize(w, 20)
  e:SetAutoFocus(false)
  e:SetFontObject("WowAssistantFontHighlightSmall")
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() onEnter() end)
  return e
end

---------------------------------------------------------------------------
-- reading the saved settings (the same fields the commands write)
---------------------------------------------------------------------------
local function SessionDB() return WA.db.session or {} end
local function Goals() return WA.charDB and WA.charDB.session and WA.charDB.session.goals or {} end

local function Gold(copper)
  local g, s = math.floor(copper / 10000), math.floor(copper % 10000 / 100)
  return s > 0 and ("%dg %ds"):format(g, s) or ("%dg"):format(g)
end

local function GoalText()
  local g, parts = Goals(), {}
  local function Until(goal) return goal.deadline and (L" until %s"):format(date("%H:%M", goal.deadline)) or "" end
  if g.gold and g.gold.target then parts[#parts + 1] = (L"gold %s"):format(Gold(g.gold.target)) .. Until(g.gold) end
  if g.level and g.level.target then parts[#parts + 1] = (L"level %d"):format(g.level.target) .. Until(g.level) end
  if #parts == 0 then return L"No goal set." end
  return (L"Goals: %s"):format(table.concat(parts, " · "))
end

---------------------------------------------------------------------------
-- the window
---------------------------------------------------------------------------
local function General(c)
  Section(c, L"General")
  DropRow(c, L"Language", 150, function() return { { "en", "English" }, { "hu", "Magyar (partial)" } } end,
    function() return WA.lang == "hu" and "hu" or "en" end,
    function(v) if v ~= (WA.lang == "hu" and "hu" or "en") then Run("lang " .. v) end end,
    L"The addon's language. Changing it reloads the interface. English is complete; the Hungarian translation is partial: what is new shows in English.", "/wa lang en | hu")

  local style = DropRow(c, L"Window style", 130, function() return St().NAMES end,
    function() return St().Name() end,
    function(v) if v ~= St().Name() then Run("style " .. v) end end,
    L"Runestone: dark slate with the rune light. Game frame: the game's gold border. Flat: plain. Shown after a reload.",
    "/wa style rune | wow | flat")
  local reload = St().Button(c.f, L"Reload", 80, function()
    if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end
  end)
  reload:SetPoint("LEFT", style, "RIGHT", 6, 0)
  Fit(c, function(w) reload:SetWidth(w - LABEL_W - 136) end)
  Tip(reload, L"Reloads the interface, so the windows are drawn in the chosen style.", "/reload")
  Refreshing(reload, function(self) self:SetEnabled(St().Name() ~= loadedStyle) end)

  CheckRow(c, L"Minimap button",
    function() return not (WA.db.minimap and WA.db.minimap.hide) end,
    function(on) Run(on and "minimap show" or "minimap hide") end,
    L"The Waystone button on the edge of the minimap.", "/wa minimap show | hide")
  DropRow(c, L"Minimap icon", 150, function() return WA.Minimap.Icons() end,
    function() return WA.Minimap.Icon() end,
    function(v) WA.Minimap.SetIcon(v) O.Refresh() end,
    L"The picture on the minimap button.", "/wa minimap icon")
  CheckRow(c, L"Item levels on items",
    function() return WA.ItemLevel.On() end,
    function(on) Run("ilvl " .. (on and "on" or "off")) end,
    L"An item's level on its tooltip (when the game does not write it) and on the slots of the character window. /wa ilvl alone prints your average item level.",
    "/wa ilvl on | off")
  CheckRow(c, L"Item level on the pictures",
    function() return not (WA.db and WA.db.ilvlIcons == false) end,
    function(on) Run("ilvl icons " .. (on and "on" or "off")) end,
    L"The number on the item's picture in the character window. Off: the level stays in the tooltip only.",
    "/wa ilvl icons on | off")
  CheckRow(c, L"Combat log",
    function() return WA.db.logCombat end,
    function(on) if (on and true or false) ~= (WA.db.logCombat and true or false) then Run("log") end end,
    L"Writes the game's combat log file (Logs\\WoWCombatLog.txt); starts by itself on every login while on.",
    "/wa log")
  Section(c, L"Plan and Gear filters")
  DropRow(c, L"Role", 190, function()
      return { { "auto", L"Automatic (by talents)" }, { "dps", L"Damage (DPS)" }, { "tank", "Tank" }, { "healer", L"Healer" } }
    end,
    function() return WA.charDB and WA.charDB.role or "auto" end,
    function(v) Run("role " .. v) end,
    L"What the Plan, Gear and enchants count for. A tank (for example a Feral druid in Bear Form) values items with the tank's stat weights: stamina, armor, defense, dodge; a damage dealer with the damage model.",
    "/wa role auto | dps | tank | healer")
  DropRow(c, L"Source", 190, function()
      local out = {}
      for _, v in ipairs(WA.Game.SOURCES) do out[#out + 1] = { v, WA.UI.SourceName(v) } end
      return out
    end,
    function() return WA.Game.Filter().source end,
    function(v) Run("filter source " .. v) end,
    L"Which kind of source the Plan and Gear pages list: dungeon drops, quest rewards, vendors, reputation vendors, world drops, rare NPC drops, crafted items, auction house offers or what you own already.",
    "/wa filter source all | dungeon | quest | vendor | rep | world | rare | craft | ah | owned")
  DropRow(c, L"Dungeon", 190, function()
      local list = { { 0, L"All dungeons" } }
      for _, z in ipairs(WA.Game.FilterZones()) do list[#list + 1] = { z.id, z.name } end
      return list
    end,
    function() return WA.Game.Filter().zone or 0 end,
    function(v)
      local name = "all"
      for _, z in ipairs(WA.Game.FilterZones()) do if z.id == v then name = z.name end end
      Run("filter zone " .. name)
    end,
    L"Lists only this dungeon's items on the Plan and Gear pages.",
    "/wa filter zone <name> | all")
  DropRow(c, L"Slot", 190, function()
      local list = { { "all", L"All slots" } }
      for _, s in ipairs(WA.Model.FILTER_SLOTS) do list[#list + 1] = { s, WA.UI.SlotName(s) } end
      return list
    end,
    function() return WA.Game.Filter().slot or "all" end,
    function(v) Run("filter slot " .. (v == "all" and "all" or WA.UI.SlotName(v))) end,
    L"Lists only this slot's items on the Plan and Gear pages.",
    "/wa filter slot <name> | all")
  DropRow(c, L"Dungeons count from", 190, function()
      return { { "entry", L"Entry level" }, { "middle", L"Middle of the range" }, { "top", L"Top of the range" } }
    end,
    function() return WA.Game.Filter().fit end,
    function(v) Run("filter fit " .. v) end,
    L"A dungeon's level range, for example 46–56: Entry level lists it from 46 (you may walk in), Middle of the range from 51, Top of the range from 56. The middle is the default: at the low end the mobs are a stretch.",
    "/wa filter fit entry | middle | top")
  ButtonRow(c, nil, {
    { L"Reset filters", function() Run("filter reset") end, L"Every Plan and Gear filter back to all, and the dungeons from the middle of their range.", "/wa filter reset" },
  })

  Section(c, L"Guild map")
  CheckRow(c, L"Show guild members on the world map",
    function() return WA.GuildMap and WA.GuildMap.Showing() end,
    function(on) Run("map show " .. (on and "on" or "off")) end,
    L"Guild members who run Waystone and share their position appear as dots on the world map; hover a dot for the name.",
    "/wa map show on | off")
  CheckRow(c, L"Share my position with the guild",
    function() return WA.GuildMap and WA.GuildMap.Sharing() end,
    function(on) Run("map share " .. (on and "on" or "off")) end,
    L"Sends where you stand (map and coordinates, no more) to the guild members who run Waystone, at least every 30 seconds, never inside an instance. Off until you turn it on.",
    "/wa map share on | off")

  Section(c, L"Battleground invite")
  CheckRow(c, L"Countdown to accept the invite",
    function() return WA.BGTimer and WA.BGTimer.On() end,
    function(on) Run("bg " .. (on and "on" or "off")) end,
    L"While a battleground invite is up, a small panel counts down the time you have left to accept it; for the last 10 seconds a big number takes over at its own place.",
    "/wa bg on | off")
  DropRow(c, L"Sound, last 10 seconds", 150, function()
      return { { "on", L"Battleground tick" }, { "off", L"No sound" } }
    end,
    function() return WA.BGTimer.Sound() end,
    function(v) Run("bg sound " .. v) end,
    L"The game's own battleground countdown tick, once for each of the last 10 seconds of the invite. Picking it plays it once.",
    "/wa bg sound on | off")
  ButtonRow(c, nil, {
    { L"Move the countdowns", function() Run("bg move") end, L"Shows both with sample numbers: drag them where you want them. Click again when done.", "/wa bg move" },
    { L"Reset places", function() Run("bg reset") end, L"Both countdowns back to their first places.", "/wa bg reset" },
  })
end

local function Chronicle(c)
  Section(c, L"Azeroth Chronicle")
  CheckRow(c, L"Share my weekly results with the guild",
    function() return WA.db.chronicle and WA.db.chronicle.share end,
    function(on) Run("azc share " .. (on and "on" or "off")) end,
    L"The guild's other Chronicle users see your week: XP, levels, gold, skills, quests, deaths.",
    "/wa azc share on | off")
  ButtonRow(c, nil, {
    { L"Weekly contest", function() Run("azc") end, L"The weekly contest window.", "/wa azc" },
    { L"Sync", function() Run("azc sync") end, L"Sends your week and asks the guild for theirs.", "/wa azc sync" },
    { L"This week", function() Run("azc week") end, L"Your characters' gains this week, in chat.", "/wa azc week" },
  })
end

-- The group loot feed (Loot.lua): who in the party looted what, as floating text.
local function LootFeedDB() return WA.db.lootfeed or {} end
local function GroupLoot(c)
  CheckRow(c, L"Show who looted what as floating text",
    function() return not LootFeedDB().off end,
    function(on) Run("lootfeed " .. (on and "on" or "off")) end,
    L"In a party or raid, each item a member loots rises on the screen, the name in its class color.",
    "/wa lootfeed on | off")
  CheckRow(c, L"Your own loot too",
    function() return LootFeedDB().self ~= false end,
    function(on) Run("lootfeed self " .. (on and "on" or "off")) end,
    "Your own items (every quality) and looted money, in a group or alone.", "/wa lootfeed self on | off")
  CheckRow(c, L"Who took each rolled item",
    function() return not LootFeedDB().norolls end,
    function(on) Run("lootfeed rolls " .. (on and "on" or "off")) end,
    L"When a roll ends: the item, who took it and how (Need or Greed, with the roll), or that everyone passed. The Farming page keeps the last ones.",
    "/wa lootfeed rolls on | off")
  DropRow(c, L"From quality", 150, function()
      local t = {}
      for q = 0, 4 do t[#t + 1] = { q, WA.Loot.QualityName(q) } end
      return t
    end,
    function() return LootFeedDB().quality or 1 end,
    function(v) Run("lootfeed quality " .. tostring(v)) end,
    "The others' items below this quality are not shown; yours are all shown.", "/wa lootfeed quality 0-4")
end

local function SessionBar(c)
  Section(c, L"Session bar")
  CheckRow(c, L"Show the session bar",
    function() return not SessionDB().hidden end,
    function(on) Run(on and "sbar show" or "sbar hide") end,
    L"The bar with playtime, XP and gold per hour and your goals.", "/wa sbar show | hide")
  CheckRow(c, L"Lock its position",
    function() return SessionDB().locked end,
    function(on) Run(on and "sbar lock" or "sbar unlock") end,
    L"A locked bar cannot be dragged.", "/wa sbar lock | unlock")
  CheckRow(c, L"Summary in chat at login",
    function() return SessionDB().summary ~= false end,
    function(on) Run("sbar autosummary " .. (on and "on" or "off")) end,
    L"The last session's summary when you log in.", "/wa sbar autosummary on | off")
  DropRow(c, L"Expanded view", 150, function() return { { "min", L"Minimal" }, { "detail", L"Detailed" }, { "loot", L"Loot" } } end,
    function() local d = SessionDB() return d.view or (d.detail and "detail") or "min" end,
    function(v) Run("sbar view " .. v) end,
    L"What the opened session bar lists. Minimal: the numbers you play by and your loot by mob. Detailed: every number. Loot: group rolls, who looted what, your loot. The bar also has a View line to switch.",
    "/wa sbar view min | detail | loot")
  CheckRow(c, L"View switcher on the bar",
    function() return SessionDB().switcher end,
    function(on) Run("sbar switcher " .. (on and "on" or "off")) end,
    L"Three tabs under the session bar to change the view there too. Off: the view is chosen only here.",
    "/wa sbar switcher on | off")
  DropRow(c, L"Loot lines stay", 150, function() return { { "15", L"15 seconds" }, { "30", L"30 seconds" }, { "60", L"1 minute" }, { "0", "Until pushed out" } } end,
    function() return tostring(SessionDB().lootStay or 30) end,
    function(v) Run("sbar lootstay " .. v) end,
    "How long a line stays in the session bar's loot view; it fades out at the end. Alone it shows your own loot and money.",
    "/wa sbar lootstay 15 | 30 | 60 | 0")
  CheckRow(c, L"Roll window",
    function() return not (WA.db.lootfeed and WA.db.lootfeed.rollwin == false) end,
    function(on) Run("rollwin " .. (on and "on" or "off")) end,
    L"A small window with who needed, greeded and rolled what; it opens by itself on a group roll. /wa rollwin shows or hides it.",
    "/wa rollwin on | off")
  GroupLoot(c)
  DropRow(c, L"Loot direction", 150, function() return { { "down", L"Top to bottom" }, { "up", L"Bottom to top" } } end,
    function() return (WA.db.lootfeed and WA.db.lootfeed.dir) == "up" and "up" or "down" end,
    function(v) Run("lootfeed dir " .. v) end,
    L"Which way the group's loot comes in, in the floating text and in the session bar's loot view.", "/wa lootfeed dir up | down")
  ButtonRow(c, nil, {
    { L"Test rolls", function() Run("rollwin test") end,
      L"Shows the roll window with a made-up roll, so you can see it and drag it where you want it. Nothing is saved.", "/wa rollwin test" },
    { L"Test text", function() Run("lootfeed test") end, L"Two example lines where the feed shows.", "/wa lootfeed test" },
    { L"Move text", function() Run("lootfeed move") end, L"Shows the feed's box to drag; click again to lock it.", "/wa lootfeed move" },
    { L"Farming page", function() Run("loot") end, L"What you looted, where and from what.", "/wa loot" },
  })

  -- scale: 0.5 to 2 in steps of 0.1
  Label(c, L"Scale")
  local function Scale() return tonumber(SessionDB().scale) or 1 end
  local function Step(d)
    local v = math.floor((Scale() + d) * 10 + 0.5) / 10
    Run(("sbar scale %.1f"):format(math.min(2, math.max(0.5, v))))
  end
  local minus = St().Button(c.f, "-", 24, function() Step(-0.1) end)
  minus:SetPoint("TOPLEFT", c.x + LABEL_W, c.y)
  local value = c.f:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlight")
  value:SetPoint("LEFT", minus, "RIGHT", 6, 0)
  value:SetWidth(34)
  local plus = St().Button(c.f, "+", 24, function() Step(0.1) end)
  plus:SetPoint("LEFT", value, "RIGHT", 6, 0)
  Tip(minus, L"Smaller session bar.", "/wa sbar scale 0.5-2")
  Tip(plus, L"Bigger session bar.", "/wa sbar scale 0.5-2")
  Refreshing(value, function(self) self:SetText(("%.1f"):format(Scale())) end)
  c.y = c.y - 30

  -- goals: an amount (or level) and an optional HH:MM deadline
  local function GoalRow(label, kind, tip, cmd)
    Label(c, label)
    local amount, deadline
    local function Set()
      local a = strtrim(amount:GetText() or ""):gsub("%s", "")
      local d = strtrim(deadline:GetText() or "")
      Run(("sbar goal %s %s%s"):format(kind, a, d ~= "" and (" " .. d) or ""))
    end
    local set = St().Button(c.f, L"Set", 60, function() Set() end)
    set:SetPoint("TOPRIGHT", c.f, "TOPRIGHT", 0, c.y)
    deadline = Edit(c.f, 46, Set)
    deadline:SetPoint("RIGHT", set, "LEFT", -8, 0)
    local untilText = c.f:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
    untilText:SetPoint("RIGHT", deadline, "LEFT", -8, 0)
    untilText:SetText(L"until")
    amount = Edit(c.f, 40, Set)
    amount:SetPoint("LEFT", c.f, "TOPLEFT", c.x + LABEL_W + 4, c.y - 11)
    amount:SetPoint("RIGHT", untilText, "LEFT", -8, 0)
    Tip(amount, tip, cmd)
    Tip(deadline, L"Optional deadline today, as HH:MM (e.g. 22:00).", cmd)
    Tip(set, tip, cmd)
    c.y = c.y - 30
    return amount, deadline
  end
  GoalRow(L"Gold goal", "gold", L"A gold balance to reach, e.g. 100; +50 means 50 on top of what you have now.",
    "/wa sbar goal gold 100 [22:00]")
  GoalRow(L"Level goal", "level", L"The level to reach, e.g. 40.", "/wa sbar goal level 40 [22:00]")

  local goals = c.f:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
  goals:SetPoint("TOPLEFT", c.x, c.y - 2)
  goals:SetPoint("TOPRIGHT", c.f, "TOPRIGHT", 0, c.y - 2)
  goals:SetJustifyH("LEFT")
  goals:SetWordWrap(false)
  Refreshing(goals, function(self) self:SetText(GoalText()) end)
  c.y = c.y - 22

  ButtonRow(c, nil, {
    { L"Summary", function() WA.UI.ShowTab("session", 1) end, L"This session so far, on the Session page.", "/wa sbar summary" },
    { L"Advice", function() WA.UI.ShowTab("session", 2) end, L"Where your gold and XP could come from faster, on the Session page.", "/wa sbar advice" },
    { L"Zones", function() WA.UI.ShowTab("session", 3) end, L"Your best zones for gold and XP per hour, on the Session page.", "/wa sbar zones" },
    { L"History", function() WA.UI.ShowTab("session", 4) end, L"Your earlier sessions, on the Session page.", "/wa sbar history" },
  })

  -- a new session takes two clicks: the current one goes to the history
  local armed = 0
  local reset
  reset = St().Button(c.f, L"Start a new session", 200, function(self)
    if armed == 0 then
      local token = math.random(1, 2 ^ 30)
      armed = token
      self:SetText(L"Click again to close this session")
      C_Timer.After(4, function()
        if armed == token then armed = 0 reset:SetText(L"Start a new session") end
      end)
      return
    end
    armed = 0
    self:SetText(L"Start a new session")
    Run("sbar reset")
  end)
  reset:SetPoint("TOPLEFT", c.x, c.y)
  Fit(c, function(w) reset:SetWidth(w - 106) end)
  Tip(reset, L"Closes this session (its summary goes to chat and the history) and starts a new one.", "/wa sbar reset")
  local clear = St().Button(c.f, L"Clear goals", 100, function() Run("sbar goal clear") end)
  clear:SetPoint("TOPRIGHT", c.f, "TOPRIGHT", 0, c.y)
  Tip(clear, L"Removes the gold and level goals.", "/wa sbar goal clear [gold | level]")
  c.y = c.y - 30
end

local function AuctionHouse(c)
  Section(c, L"Auction house")
  CheckRow(c, L"Scan when the auction house opens",
    function() return WA.AHScan and WA.AHScan.Auto() end,
    function(on) Run("ah auto " .. (on and "on" or "off")) end,
    L"A full scan a few seconds after the auction house opens, when the server allows one (every 15 minutes, for every addon together). An addon that downloads the list first is not asked again: Waystone reads its list. Off: the \"Scan the AH\" button on the auction house starts it.",
    "/wa ah auto on | off")
  CheckRow(c, L"Auction house prices in item tooltips",
    function() return WA.db.ahTooltip ~= false end,
    function(on) Run("ah tooltip " .. (on and "on" or "off")) end,
    L"The cheapest price of the last full scan on an item's tooltip, and what a crafted item brings after the 5% auction house cut.",
    "/wa ah tooltip on | off")
  CheckRow(c, L"Writs: subtract the coin pouch",
    function() return WA.Writs and WA.Writs.PouchOn() end,
    function(on) Run("writs pouch " .. (on and "on" or "off")) end,
    L"AH » vendor, Writs: takes what the coin pouch of a hand-in held (the median of the pouches you opened, per tier) off the cost of a point of reputation. Nothing is subtracted for a tier you have not measured yet.",
    "/wa writs pouch on | off")
end

local function Tools(c)
  Section(c, L"Windows and tools")
  ButtonRow(c, L"Open", {
    { L"Main window", function() Run("") end, nil, "/wa" },
    { L"Craft & sell", function() Run("vendor") end, L"AH » vendor: what is worth crafting for a merchant.", "/wa vendor" },
    { L"Buy & resell", function() Run("flip") end, L"AH » vendor: auctions below the merchant price.", "/wa flip" },
    { L"Writs", function() Run("writs") end, L"AH » vendor: Craftsman's Writs, the cost of a point of reputation.", "/wa writs" },
    { L"Talents", function() Run("talents") end, L"The talent calculator.", "/wa talents" },
  }, 104) -- "Gyártás, eladás"
  ButtonRow(c, L"Tools", {
    { L"Status", function() Run("status") end, L"Gold, bags, trainer and combat log state, in chat.", "/wa status" },
    { L"Scan the AH", function() Run("ah") end, L"A full auction house scan (the auction house must be open).", "/wa ah" },
    { L"Slow scan", function() Run("ah slow") end, L"Scans gear item by item, for when the full scan is not allowed yet. AH » vendor needs the full scan.", "/wa ah slow" },
    { L"Talent data", function() Run("talent") end, L"Your talent trees and whether Wowhead Forever's data matches the game, in chat.", "/wa talent" },
    { L"Meter data", function() Run("meter") end, L"What the client gave about the last fight (for debugging), in chat.", "/wa meter" },
    { L"Save", function() Run("save") end, L"Saves the addon's data now (reloads the interface).", "/wa save" },
  }, true)
end

local function Build()
  local S = St()
  local f = S.Window("WowAssistantOptionsFrame", W, H, L"Options")
  frame = f
  local inset, top = f.inset, f.top
  -- the settings scroll when the window is low; the scroll bar sits in the right margin
  -- one tab per group of settings; a tab shows its own box
  local TABS = { { "general", L"General" }, { "chronicle", L"Chronicle" }, { "ah", L"Auction house" },
    { "sbar", L"Session bar" }, { "tools", L"Windows and tools" } }
  local tabs
  local boxes = {}
  local shown = WA.db.optionsTab or "general"
  local function ShowTab() end -- set below
  tabs = S.Tabs(f, TABS, function(id) ShowTab(id) end)
  local scroll, child = S.Scroll(f, inset, top + 6 + tabs.height, inset - 6, inset + 30, W - 2 * inset - 10)
  f.scroll, f.child = scroll, child

  for _, t in ipairs({ { "general", General }, { "chronicle", Chronicle }, { "ah", AuctionHouse },
    { "sbar", SessionBar }, { "tools", Tools } }) do
    local c = Column(child)
    t[2](c)
    c.f.base = -c.y
    boxes[t[1]] = c.f
  end

  local note = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
  note:SetPoint("BOTTOMLEFT", inset, inset)
  note:SetPoint("RIGHT", f, "RIGHT", -(inset + 130), 0)
  note:SetJustifyH("LEFT")
  note:SetWordWrap(false)
  note:SetText(L"Each option runs the same /wa command; the tooltip shows which.")
  local help = S.Button(f, L"All commands", 120, function() Run("help") end)
  help:SetPoint("BOTTOMRIGHT", -inset, inset - 4)
  Tip(help, L"Lists every /wa command in chat.", "/wa help")

  -- the shown tab's box fills the window's width
  local width = W
  local function Layout(w)
    width = w
    local cw = math.floor(w - 2 * inset - 10)
    child:SetWidth(cw)
    local box = boxes[shown] or boxes.general
    for id, b in pairs(boxes) do b:SetShown(b == box) end
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", child, "TOPLEFT", 0, 0)
    child.h = LayoutBox(box, cw) + 4
    child:SetHeight(child.h)
    note:SetShown(w >= 600)
    scroll.Update()
  end
  function ShowTab(id)
    shown = boxes[id] and id or "general"
    WA.db.optionsTab = shown
    tabs.Select(shown)
    Layout(width)
  end
  O.ShowTab = function(id) if frame then ShowTab(id) end end
  S.Resizable(f, "options", {
    w = W, h = H,
    minW = MIN_COL + 2 * inset + 10, minH = top + 6 + tabs.height + 150 + inset + 30,
    onSize = Layout,
  })

  f:SetScript("OnShow", O.Refresh)
  ShowTab(shown)
  f:Hide()
  return f
end

function O.Frame()
  frame = frame or Build()
  return frame
end

function O.Show()
  if WA.UI and WA.UI.ShowView then WA.UI.ShowView("options") end
end

function O.Toggle()
  if WA.UI and WA.UI.ToggleView then WA.UI.ToggleView("options") end
end

---------------------------------------------------------------------------
-- the game's AddOns settings: a page with a button to this window
---------------------------------------------------------------------------
local function RegisterSettings()
  local p = CreateFrame("Frame")
  p.name = "Waystone"
  local t = p:CreateFontString(nil, "OVERLAY", "WowAssistantFontTitle")
  t:SetPoint("TOPLEFT", 16, -16)
  t:SetText("Waystone")
  local d = p:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlight")
  d:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -10)
  d:SetText(L"Waystone's settings are in the Waystone window.")
  local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  b:SetSize(220, 24)
  b:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, -12)
  b:SetText(WA.Fix(L"Open Waystone options"))
  b:SetScript("OnClick", function()
    local panel = (SettingsPanel and SettingsPanel:IsShown() and SettingsPanel)
      or (InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() and InterfaceOptionsFrame)
    if panel then if HideUIPanel then HideUIPanel(panel) else panel:Hide() end end
    O.Show()
  end)
  if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(p, "Waystone"))
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(p)
  end
end

table.insert(WA.onLoad, function()
  loadedStyle = St().Name()
  local ok, err = pcall(RegisterSettings)
  if not ok and WA.debug then WA.Print("options: " .. tostring(err)) end
end)

local function Toggle() O.Toggle() end
WA.Command("options", Toggle, L"/wa options – the Options window: every setting the commands switch")
WA.Command("config", Toggle)
WA.Command("settings", Toggle)

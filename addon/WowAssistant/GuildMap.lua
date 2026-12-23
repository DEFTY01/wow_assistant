-- Waystone: guild members who run the addon show up on the world map. Everyone who turns
-- "Share my position" on sends where they stand to the guild channel (an addon message nobody sees in
-- the chat) and everyone sees the others' dots on the map, with the name on a tooltip. Off by
-- default: nothing leaves the game until you turn sharing on (/wa map share on).
--
-- What is sent: "1;<map id>;<x>;<y>;<class>" (x and y in ten-thousandths of the map), every
-- SEND_EVERY seconds while you move, and every HEARTBEAT seconds at the latest, so a dot is never
-- more than about half a minute behind. Nothing is sent inside an instance (the game gives no position there)
-- or without a guild. Positions are kept in memory only; a dot goes away when its owner has been
-- silent for EXPIRE seconds.
local _, WA = ...
local GM = {}
WA.GuildMap = GM
local L, Print = WA.L, WA.Print

local PREFIX = "WSMAP"
local SEND_EVERY = 15  -- seconds between two positions while the player moves
local HEARTBEAT = 30   -- seconds at the latest between two messages while sharing
local MOVED = 0.002    -- how far (of the map) counts as moving
local EXPIRE = 100     -- seconds without news after which a dot is dropped
local MIN_GAP = 3      -- seconds: faster messages from one sender are ignored
local MAX_SENDERS = 200

local seen = {}        -- sender -> { map, x, y, class, at }
local last = { map = nil, x = nil, y = nil, at = -1000 }

local function Now() return GetTime() end

local function DB()
  WowAssistantDB = WowAssistantDB or {}
  WowAssistantDB.map = WowAssistantDB.map or {}
  return WowAssistantDB.map
end

function GM.Sharing() return DB().share == true end
function GM.Showing() return DB().show ~= false end

-- The message of a position: a plain string of numbers.
function GM.Encode(map, x, y, class)
  return ("1;%d;%d;%d;%s"):format(map, math.floor(x * 10000 + 0.5), math.floor(y * 10000 + 0.5), tostring(class or ""))
end

-- The position of a message, or nil when it is not a well formed one: map, x, y (0..1), class.
function GM.Decode(text)
  if type(text) ~= "string" or #text > 60 then return nil end
  local v, map, x, y, class = text:match("^(%d+);(%d+);(%d+);(%d+);(%u*)$")
  if v ~= "1" or #class > 12 then return nil end
  map, x, y = tonumber(map), tonumber(x), tonumber(y)
  if not (map and x and y) or map < 1 or map > 100000 or x > 10000 or y > 10000 then return nil end
  return map, x / 10000, y / 10000, class ~= "" and class or nil
end

local function Plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

-- Where the player stands: map, x, y (0..1); nil without a position (instances, loading screens).
function GM.Here()
  if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
  local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
  map = ok and Plain(map) or nil
  if type(map) ~= "number" then return nil end
  local ok2, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
  if not ok2 or type(pos) ~= "table" or not pos.GetXY then return nil end
  local ok3, x, y = pcall(pos.GetXY, pos)
  x, y = ok3 and Plain(x) or nil, ok3 and Plain(y) or nil
  if type(x) ~= "number" or type(y) ~= "number" or (x == 0 and y == 0) or x < 0 or x > 1 or y < 0 or y > 1 then return nil end
  return map, x, y
end

-- Whether a position goes out now: it moved and SEND_EVERY has passed, or HEARTBEAT has.
function GM.Due(map, x, y, now)
  local age = now - last.at
  if age >= HEARTBEAT then return true end
  local moved = map ~= last.map or math.abs(x - (last.x or 0)) + math.abs(y - (last.y or 0)) > MOVED
  return moved and age >= SEND_EVERY
end

local function Send(msg)
  if not C_ChatInfo or not C_ChatInfo.SendAddonMessage then return false end
  local ok, result = pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, "GUILD")
  return ok and (result == nil or result == true or result == 0)
end

-- One look at where we are: sends when it is time. force: now, whatever the timers say.
function GM.Tick(force)
  if not GM.Sharing() or not IsInGuild or not IsInGuild() then return false end
  if IsInInstance and IsInInstance() then return false end
  local map, x, y = GM.Here()
  if not map then return false end
  local now = Now()
  if not (force or GM.Due(map, x, y, now)) then return false end
  local _, class = UnitClass("player")
  if Send(GM.Encode(map, x, y, class)) then
    last.map, last.x, last.y, last.at = map, x, y, now
    return true
  end
  return false
end

local function Short(name) return Ambiguate and Ambiguate(name, "guild") or name end

local function IsMe(sender)
  local me = UnitName and UnitName("player")
  return me ~= nil and Short(sender) == me
end

-- An addon message: a position from a guild member.
function GM.Receive(prefix, text, channel, sender)
  if prefix ~= PREFIX or channel ~= "GUILD" or type(sender) ~= "string" or sender == "" or IsMe(sender) then return false end
  local map, x, y, class = GM.Decode(text)
  if not map then return false end
  local now = Now()
  local old = seen[sender]
  if old and now - old.at < MIN_GAP then return false end
  if not old then
    local n = 0
    for _ in pairs(seen) do n = n + 1 end
    if n >= MAX_SENDERS then
      GM.Members() -- drops the ones gone quiet
      n = 0
      for _ in pairs(seen) do n = n + 1 end
      if n >= MAX_SENDERS then return false end
    end
  end
  seen[sender] = { map = map, x = x, y = y, class = class, at = now }
  if GM.Refresh then GM.Refresh() end
  return true
end

-- The dots to show: { name, map, x, y, class, age }, the ones that went quiet dropped.
function GM.Members()
  local now, out = Now(), {}
  for sender, p in pairs(seen) do
    if now - p.at > EXPIRE then seen[sender] = nil
    else out[#out + 1] = { name = Short(sender), map = p.map, x = p.x, y = p.y, class = p.class, age = now - p.at } end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

function GM.Forget() seen = {} end

function GM.SetSharing(on)
  DB().share = on and true or false
  if on then GM.Tick(true) end
  if not on then last.at = -1000 end
end

function GM.SetShowing(on)
  if on then DB().show = nil else DB().show = false end -- (on and nil or false would always be false)
  if GM.Refresh then GM.Refresh() end
end

---------------------------------------------------------------------------
-- the dots on the world map
---------------------------------------------------------------------------
local pins = {}
local shownPins = 0

-- A position of map `map` on the map that is shown: x, y or nil when it is not on it.
function GM.OnMap(map, x, y, shown)
  if map == shown then return x, y end
  if not (C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D) then return nil end
  local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
  if not ok or not continent or not world then return nil end
  local ok2, pos = pcall(C_Map.GetMapPosFromWorldPos, continent, world, shown)
  if not ok2 or type(pos) ~= "table" or not pos.GetXY then return nil end
  local px, py = pos:GetXY()
  if type(px) ~= "number" or type(py) ~= "number" or px < 0 or px > 1 or py < 0 or py > 1 then return nil end
  return px, py
end

local function Canvas()
  local f = WorldMapFrame
  if not f then return nil end
  if f.GetCanvas then return f:GetCanvas() end
  return f.ScrollContainer and f.ScrollContainer.Child or nil
end

local function ClassColor(class)
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c then return c.r, c.g, c.b end
  return 0.9, 0.8, 0.3
end

-- A dot is a round one: the game's round portrait mask drawn as a texture, black under it for the
-- 1 pixel edge and the class colour on top.
local ROUND = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local DOT_SIZE = 10 -- the dot's width on screen, in the map window's units, whatever the zoom

-- The dots sit on the map's canvas, which grows when the map is zoomed in, and the dots with it.
-- The size and the 1 pixel edge in the canvas' units, so that the dot keeps DOT_SIZE on screen.
function GM.DotSize(canvas, frame)
  local ce = canvas and canvas.GetEffectiveScale and canvas:GetEffectiveScale() or 1
  local fe = frame and frame.GetEffectiveScale and frame:GetEffectiveScale() or ce
  if not (ce and ce > 0 and fe and fe > 0) then return DOT_SIZE, 1 end
  local height = 768
  if GetPhysicalScreenSize then
    local ok, _, h = pcall(GetPhysicalScreenSize)
    if ok and type(h) == "number" and h > 0 then height = h end
  end
  return DOT_SIZE * fe / ce, 768 / (height * ce)
end

local function Fit(p, size, px)
  p:SetSize(size, size)
  p.dot:ClearAllPoints()
  p.dot:SetPoint("TOPLEFT", px, -px)
  p.dot:SetPoint("BOTTOMRIGHT", -px, px)
end

local function Pin(i, canvas)
  local p = pins[i]
  if p then return p end
  p = CreateFrame("Frame", nil, canvas)
  p:SetSize(DOT_SIZE, DOT_SIZE)
  p:SetFrameStrata("HIGH")
  p:EnableMouse(true)
  p.edge = p:CreateTexture(nil, "BACKGROUND")
  p.edge:SetAllPoints()
  p.edge:SetTexture(ROUND)
  p.edge:SetVertexColor(0, 0, 0, 1)
  p.dot = p:CreateTexture(nil, "ARTWORK")
  p.dot:SetTexture(ROUND)
  Fit(p, DOT_SIZE, 1)
  p:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(WA.Fix(self.info.name), ClassColor(self.info.class))
    local zone
    if C_Map and C_Map.GetMapInfo then
      local ok, info = pcall(C_Map.GetMapInfo, self.info.map)
      zone = ok and type(info) == "table" and info.name or nil
    end
    if zone then GameTooltip:AddLine(WA.Fix(zone), 0.8, 0.8, 0.8) end
    GameTooltip:AddLine((L"seen %d s ago"):format(math.floor(self.info.age)), 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  p:SetScript("OnLeave", function() GameTooltip:Hide() end)
  pins[i] = p
  return p
end

function GM.Refresh()
  local f = WorldMapFrame
  local canvas = Canvas()
  local n = 0
  if f and f:IsShown() and canvas and GM.Showing() then
    local shown = f.GetMapID and f:GetMapID() or nil
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    if shown and w and w > 0 then
      local size, px = GM.DotSize(canvas, f)
      for _, m in ipairs(GM.Members()) do
        local x, y = GM.OnMap(m.map, m.x, m.y, shown)
        if x then
          n = n + 1
          local p = Pin(n, canvas)
          p.info = m
          p.dot:SetVertexColor(ClassColor(m.class))
          Fit(p, size, px)
          p:ClearAllPoints()
          p:SetPoint("CENTER", canvas, "TOPLEFT", x * w, -y * h)
          p:Show()
        end
      end
    end
  end
  for i = n + 1, #pins do pins[i]:Hide() end
  shownPins = n
  return n
end

function GM.Pins() return shownPins end

-- Zooming changes the canvas' scale between two refreshes: the shown dots take their new size at
-- once. Checked every frame only while the map is open (the watcher is a child of the map window).
local lastScale
local function Rescale()
  if shownPins == 0 then return end
  local canvas = Canvas()
  local scale = canvas and canvas:GetEffectiveScale()
  if not scale or scale == lastScale then return end
  lastScale = scale
  local size, px = GM.DotSize(canvas, WorldMapFrame)
  for i = 1, shownPins do Fit(pins[i], size, px) end
end

local hooked = false
local function Hook()
  if hooked or not WorldMapFrame then return end
  hooked = true
  if WorldMapFrame.HookScript then pcall(WorldMapFrame.HookScript, WorldMapFrame, "OnShow", GM.Refresh) end
  if hooksecurefunc and WorldMapFrame.OnMapChanged then pcall(hooksecurefunc, WorldMapFrame, "OnMapChanged", GM.Refresh) end
  local watch = CreateFrame("Frame", nil, WorldMapFrame)
  watch:SetScript("OnUpdate", Rescale)
end

local started = false
local function Start()
  if started then return end
  started = true
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
  Hook()
  if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(5, function() Hook() GM.Tick(false) end)
    C_Timer.NewTicker(2, function() if WorldMapFrame and WorldMapFrame:IsShown() then GM.Refresh() end end)
  end
  -- said once: sharing is off until the player turns it on
  local db = DB()
  if db.hinted == nil then
    db.hinted = true
    Print(L"Guild map: guild members who run Waystone can show up on each other's world map. Nothing is sent until you turn it on: /wa map share on")
  end
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_ADDON" then GM.Receive(...)
  elseif event == "PLAYER_ENTERING_WORLD" then
    Start()
    last.at = -1000 -- a new place: the next look sends it
    if GM.Sharing() then C_Timer.After(3, function() GM.Tick(true) end) end
  end
end)
for _, e in ipairs({ "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end

WA.Command("map", function(rest)
  local what, arg = (rest or ""):lower():match("^%s*(%a*)%s*(%a*)")
  if what == "share" and (arg == "on" or arg == "off") then GM.SetSharing(arg == "on")
  elseif what == "show" and (arg == "on" or arg == "off") then GM.SetShowing(arg == "on")
  end
  Print((L"Guild map: sharing my position %s, showing guild members on the world map %s. %d guild member(s) seen."):format(
    GM.Sharing() and L"on" or L"off", GM.Showing() and L"on" or L"off", #GM.Members()))
end, L"/wa map [share on | off] [show on | off] – guild members with the addon on the world map; sharing your own position is off until you turn it on")

-- Loot log and group loot feed (2.38.0).
-- What you loot, from what and where. Each loot window's slots name their source
-- (GetLootSourceInfo: the corpse, object or opened item they came from); the coin a window gives
-- is the money change while it is open, and the items are the slots you take. Values are the
-- client's merchant price (GetItemInfo), read when they are shown. The session bar shows this
-- session's mobs and best drop, the Farming page all of it.
-- The group loot feed shows the party's "receives loot" chat lines as floating text.
-- Combat events cannot be read in this client, and a GUID or name may come as a secret value
-- (issecretvalue): those are left out. A corpse whose name the client does not give takes the
-- last kill's name from the chat, marked as a guess that a sure name replaces.

local _, WA = ...
local L = WA.L
local LT = {}
WA.Loot = LT

local LOG_MAX = 100        -- loot windows kept in the log
local SEEN_MAX = 300       -- corpses remembered, so a second window on one corpse is not a new one
local KILL_NAME_FOR = 120  -- s: an unnamed corpse looted this soon after a kill takes its name
local CAST_FOR = 30        -- s: a gathering cast names the object looted this soon after it
local MONEY_GRACE = 1.5    -- s: coin that arrives this soon after the window closed is still its own
local ITEM, MONEY = 1, 2   -- LootSlotType

local db, store            -- WA.db.lootfeed, WA.charDB.loot
local names = {}           -- npc id -> name, learned from the target, mouseover and nameplates
local win                  -- the open (or just closed) loot window
local lastMoney
local lastCast             -- { name, t }: the player's last cast (Mining, Herb Gathering, Fishing...)
local seen, seenOrder = {}, {}

---------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------
-- A value the client keeps secret is unknown here.
local function Plain(v)
  if v == nil then return nil end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function Zone()
  local z = GetRealZoneText and Plain(GetRealZoneText()) or ""
  if not z or z == "" then z = GetZoneText and Plain(GetZoneText()) or "" end
  if not z or z == "" then z = "?" end
  return z
end

-- "Creature-0-server-instance-zone-npcID-spawn": the kind and the npc (or object) id.
local function ParseGUID(guid)
  if type(guid) ~= "string" then return nil end
  local kind, _, _, _, _, id = strsplit("-", guid)
  return kind, tonumber(id)
end

local function ItemId(link)
  return tonumber(type(link) == "string" and link:match("item:(%d+)") or nil)
end

-- The merchant price of qty items (0 until the client has the item).
function LT.Price(id)
  if not id then return 0 end
  local p = select(11, GetItemInfo(id))
  if p == nil and WA.LoadItem then WA.LoadItem(id) end
  return tonumber(p) or 0
end
local Price = LT.Price

local function ItemsValue(items)
  local v = 0
  for id, qty in pairs(items or {}) do v = v + Price(id) * qty end
  return v
end
LT.ItemsValue = ItemsValue

local function Learn(unit)
  local guid = UnitGUID and Plain(UnitGUID(unit))
  if type(guid) ~= "string" then return nil end
  local kind, id = ParseGUID(guid)
  if (kind == "Creature" or kind == "Vehicle") and id then
    local name = Plain(UnitName(unit))
    if type(name) == "string" and name ~= "" and name ~= UNKNOWNOBJECT then names[id] = name end
  end
  return guid
end

-- Where a slot came from: { key, name, kind, guess }. A creature is named from the target or the
-- mouseover when that is the corpse, from a name seen before, or (marked as a guess) from the
-- last kill's chat line; an object by the gathering cast before it.
local function Source(guid)
  local kind, id = ParseGUID(guid)
  if kind == "Creature" or kind == "Vehicle" then
    for _, u in ipairs({ "target", "mouseover" }) do
      if UnitGUID and Plain(UnitGUID(u)) == guid then Learn(u) end
    end
    local name, guess = id and names[id], nil
    local k = WA.lastKill
    if not name and k and time() - k.t <= KILL_NAME_FOR then name, guess = k.name, true end
    return { key = "npc:" .. (id or 0), name = name or (id and (L"NPC %d"):format(id)) or L"Unknown", kind = "npc", guess = guess or not name }
  elseif kind == "GameObject" then
    local what = lastCast and time() - lastCast.t <= CAST_FOR and lastCast.name or nil
    return { key = "obj:" .. (what or "?"), name = what or L"Objects (chests, nodes)", kind = "obj" }
  elseif kind == "Item" then
    return { key = "item", name = L"Opened items", kind = "item" }
  end
  return { key = "?", name = L"Unknown source", kind = "?" }
end

---------------------------------------------------------------------------
-- the store
---------------------------------------------------------------------------
local function NewSess(id) return { id = id, mobs = {}, items = {}, coin = 0, n = 0 } end

-- This session's part: started again with each session bar session.
local function Sess()
  local s = WA.SessionState and WA.SessionState()
  local id = s and s.start or 0
  if not store.sess or store.sess.id ~= id then store.sess = NewSess(id) end
  return store.sess
end
LT.Sess = function() return store and Sess() end

local function Mob(t, src, zone)
  local m = t[src.key]
  if not m then
    m = { name = src.name, guess = src.guess, kind = src.kind, n = 0, coin = 0, items = {} }
    t[src.key] = m
  end
  -- a sure name replaces a guessed one, a guess never replaces a sure one
  if not src.guess or m.guess then m.name, m.guess = src.name, src.guess end
  m.zone = zone
  return m
end

local function Seen(guid)
  if seen[guid] then return true end
  seen[guid] = true
  seenOrder[#seenOrder + 1] = guid
  if #seenOrder > SEEN_MAX then seen[table.remove(seenOrder, 1)] = nil end
  return false
end

-- One loot: coin (copper) or an item slot { id, qty, q }, from the source of guid.
local function Record(guid, coin, item)
  if not store or not win then return end
  local src = (guid and win.src[guid]) or win.src[win.guid or ""] or Source(nil)
  local zone = Zone()
  local sess = Sess()
  local fresh
  if guid then fresh = not Seen(guid)
  else fresh = not win.counted win.counted = true end
  for _, t in ipairs({ store.mobs, sess.mobs }) do
    local m = Mob(t, src, zone)
    if fresh then m.n = m.n + 1 end
    if coin then m.coin = m.coin + coin end
    if item then m.items[item.id] = (m.items[item.id] or 0) + item.qty end
  end
  local z = store.zones[zone] or { n = 0, coin = 0, items = {} }
  store.zones[zone] = z
  if fresh then z.n = z.n + 1 sess.n = sess.n + 1 end
  if coin then z.coin = z.coin + coin sess.coin = sess.coin + coin end
  if item then
    z.items[item.id] = (z.items[item.id] or 0) + item.qty
    local a = store.items[item.id] or { n = 0, zones = {}, from = {} }
    store.items[item.id] = a
    a.n, a.q, a.last = a.n + item.qty, item.q or a.q, time()
    a.zones[zone] = (a.zones[zone] or 0) + item.qty
    a.from[src.key] = (a.from[src.key] or 0) + item.qty
    local b = sess.items[item.id] or { n = 0 }
    sess.items[item.id] = b
    b.n, b.q = b.n + item.qty, item.q or b.q
  end
  -- the log: one entry per window and source
  local e = win.entries[src.key]
  if not e then
    e = { t = time(), zone = zone, key = src.key, name = src.name, coin = 0, items = {} }
    win.entries[src.key] = e
    table.insert(store.log, 1, e)
    while #store.log > LOG_MAX do table.remove(store.log) end
  end
  if coin then e.coin = e.coin + coin end
  if item then e.items[#e.items + 1] = { item.id, item.qty, item.q } end
  if LT.onChange then LT.onChange() end
end

---------------------------------------------------------------------------
-- the loot window
---------------------------------------------------------------------------
local function Snapshot()
  if not store or not GetNumLootItems then return end
  local n = Plain(GetNumLootItems())
  if type(n) ~= "number" then return end
  if not win or win.closed then win = { slots = {}, money = {}, src = {}, entries = {}, at = time() } end
  -- in a group the items that go to a roll are not yours yet (the session bar skips them too)
  local threshold = IsInGroup and IsInGroup() and GetLootThreshold and Plain(GetLootThreshold()) or nil
  for i = 1, n do
    local kind = GetLootSlotType and Plain(GetLootSlotType(i)) or ITEM
    local guid
    if GetLootSourceInfo then
      local ok, g = pcall(GetLootSourceInfo, i)
      guid = ok and Plain(g) or nil
      if type(guid) ~= "string" then guid = nil end
    end
    if guid and not win.src[guid] then win.src[guid] = Source(guid) end
    if guid and not win.guid then win.guid = guid end
    if kind == MONEY then
      win.slots[i] = { money = true, guid = guid }
      win.money[#win.money + 1] = guid or false
    elseif kind == ITEM then
      local link = Plain(GetLootSlotLink(i))
      local id = ItemId(link)
      if id then
        local _, _, qty, _, q = GetLootSlotInfo(i)
        q = tonumber(Plain(q)) or select(3, GetItemInfo(id))
        if not (threshold and q and q >= threshold) then
          win.slots[i] = { id = id, qty = tonumber(Plain(qty)) or 1, q = q, guid = guid }
        end
      end
    end
  end
end

local function SlotCleared(slot)
  local s = win and not win.closed and slot and win.slots[slot]
  if not s then return end
  win.slots[slot] = nil
  if s.money then win.lastMoney = s.guid return end
  Record(s.guid, nil, s)
end

-- Coin: the money change while a window with coin in it is open (or just closed), credited to the
-- coin slot taken last, else the window's first coin.
local function MoneyChanged()
  local m = GetMoney()
  local d = lastMoney and (m - lastMoney) or 0
  lastMoney = m
  if d <= 0 or not win or #win.money == 0 then return end
  if win.closed and GetTime() - win.closed > MONEY_GRACE then return end
  local guid = win.lastMoney or win.money[1] or nil
  Record(guid or nil, d, nil)
end

---------------------------------------------------------------------------
-- reading it (session bar, Farming page)
---------------------------------------------------------------------------
-- Mobs (or objects) of a table, the most valuable first: { key, name, zone, n, coin, value,
-- items, best = id, bestValue }.
function LT.Mobs(t)
  local list = {}
  for key, m in pairs(t or {}) do
    local value, best, bestV = 0, nil, -1
    for id, qty in pairs(m.items) do
      local v = Price(id) * qty
      value = value + v
      if v > bestV then best, bestV = id, v end
    end
    list[#list + 1] = { key = key, name = m.name, zone = m.zone, kind = m.kind, n = m.n, coin = m.coin, value = value,
      items = m.items, best = best, bestValue = bestV, guess = m.guess }
  end
  table.sort(list, function(a, b)
    local va, vb = a.coin + a.value, b.coin + b.value
    if va ~= vb then return va > vb end
    return (a.name or "") < (b.name or "")
  end)
  return list
end

-- Items of a table, the most valuable first: { id, n, value, q, zone (where most dropped),
-- from (the source that dropped most) }.
function LT.Items(t, mobs)
  local list = {}
  for id, a in pairs(t or {}) do
    local zone, zn = nil, -1
    for z, n in pairs(a.zones or {}) do if n > zn then zone, zn = z, n end end
    local from, fn = nil, -1
    for k, n in pairs(a.from or {}) do if n > fn then from, fn = k, n end end
    local m = from and mobs and mobs[from]
    list[#list + 1] = { id = id, n = a.n, value = Price(id) * a.n, q = a.q, zone = zone, from = m and m.name or nil }
  end
  table.sort(list, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return a.n > b.n
  end)
  return list
end

function LT.Store() return store end

-- The item link (or its id while the client loads it), in its quality's color.
function LT.Link(id)
  local name, link = GetItemInfo(id)
  if link then return link end
  if WA.LoadItem then WA.LoadItem(id) end
  return name or ("item " .. tostring(id))
end

---------------------------------------------------------------------------
-- group loot feed: who looted what, as floating text
---------------------------------------------------------------------------
-- The chat line formats: a pattern with the name, item and count capture positions.
local FEED_FORMATS = {
  { "LOOT_ITEM_MULTIPLE", false }, { "LOOT_ITEM_PUSHED_MULTIPLE", false },
  { "LOOT_ITEM", false }, { "LOOT_ITEM_PUSHED", false },
  { "LOOT_ITEM_SELF_MULTIPLE", true }, { "LOOT_ITEM_PUSHED_SELF_MULTIPLE", true },
  { "LOOT_ITEM_SELF", true }, { "LOOT_ITEM_PUSHED_SELF", true },
}
local feedPatterns

-- "%s receives loot: %sx%d." -> "^(.+) receives loot: (.+)x(%d+)%.$", with where each capture
-- goes (positional "%2$s" formats too).
local function Pattern(fmt, self)
  local order = {}
  for pos in fmt:gmatch("%%(%d?)%$?[sd]") do order[#order + 1] = tonumber(pos) or (#order + 1) end
  local p = fmt:gsub("%%%d%$([sd])", "%%%1")
  p = p:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
  p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
  -- the arguments in the format's own order: self formats have (item[, count]), others (name, item[, count])
  local roles = self and { "item", "count" } or { "name", "item", "count" }
  local map = {}
  for capture, pos in ipairs(order) do map[roles[pos] or ("x" .. pos)] = capture end
  return { p = "^" .. p .. "$", map = map, self = self }
end
LT.Pattern = Pattern

local function FeedPatterns()
  if feedPatterns then return feedPatterns end
  feedPatterns = {}
  for _, f in ipairs(FEED_FORMATS) do
    local fmt = _G[f[1]]
    if type(fmt) == "string" then feedPatterns[#feedPatterns + 1] = Pattern(fmt, f[2]) end
  end
  if #feedPatterns == 0 then
    feedPatterns = { Pattern("%s receives loot: %sx%d.", false), Pattern("%s receives loot: %s.", false),
      Pattern("You receive loot: %sx%d.", true), Pattern("You receive loot: %s.", true) }
  end
  return feedPatterns
end

-- "Name receives loot: [Item]x2." -> name (nil for you), link, count.
function LT.ParseLoot(msg)
  if type(msg) ~= "string" then return nil end
  for _, fp in ipairs(FeedPatterns()) do
    local caps = { msg:match(fp.p) }
    if caps[1] then
      local link = caps[fp.map.item]
      if link and link:find("|H", 1, true) then
        return fp.self and nil or caps[fp.map.name], link, tonumber(caps[fp.map.count or 0] or "") or 1, fp.self
      end
    end
  end
  return nil
end

local QUALITY_HEX = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5, e6cc80 = 6 }
local function LinkQuality(link)
  local q = tonumber(link:match("|cnIQ(%d+):") or "")
  if q then return q end
  local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
  q = hex and QUALITY_HEX[hex:lower()]
  if q then return q end
  return select(3, GetItemInfo(link))
end

-- The class color of a group member by name (white when not found).
local function NameColor(name)
  local short = name:match("^([^%-]+)") or name
  local units = {}
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
  else
    for i = 1, 4 do units[#units + 1] = "party" .. i end
  end
  units[#units + 1] = "player"
  for _, u in ipairs(units) do
    local n = Plain(UnitName(u))
    if n == short then
      local _, cls = UnitClass(u)
      local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
      if c then
        if c.colorStr then return "|c" .. c.colorStr .. short .. "|r" end
        return ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, short)
      end
      break
    end
  end
  return short
end

local FEED_LIFE, FEED_FADE, FEED_MAX, FEED_LINE = 6, 1.5, 8, 18
local feed, feedLines = nil, {}

local function FeedFrame()
  if feed then return feed end
  feed = CreateFrame("Frame", "WowAssistantLootFeed", UIParent, "BackdropTemplate")
  feed:SetSize(360, FEED_LINE * FEED_MAX)
  feed:SetFrameStrata("HIGH")
  feed:SetMovable(true)
  feed:SetClampedToScreen(true)
  feed:EnableMouse(false)
  feed:RegisterForDrag("LeftButton")
  local pos = db and db.pos
  if pos then feed:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  else feed:SetPoint("CENTER", UIParent, "CENTER", 0, 200) end
  feed:SetScript("OnDragStart", function(self) self:StartMoving() end)
  feed:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    db.pos = { p, rp, x, y }
  end)
  feed.pool = {}
  feed:SetScript("OnUpdate", function(self)
    local now = GetTime()
    for i = #feedLines, 1, -1 do
      local ln = feedLines[i]
      local age = now - ln.t
      if age >= FEED_LIFE then
        ln.fs:Hide()
        self.pool[#self.pool + 1] = ln.fs
        table.remove(feedLines, i)
      else
        ln.fs:SetAlpha(age > FEED_LIFE - FEED_FADE and (FEED_LIFE - age) / FEED_FADE or 1)
      end
    end
    -- the newest at the bottom, the older ones rising above it
    for i, ln in ipairs(feedLines) do
      local age = now - ln.t
      ln.fs:ClearAllPoints()
      ln.fs:SetPoint("BOTTOM", self, "BOTTOM", 0, (#feedLines - i) * FEED_LINE + math.min(age, 1) * 6)
    end
    if #feedLines == 0 and not self.moving then self:Hide() end
  end)
  feed:Hide()
  return feed
end

function LT.Feed(text)
  local f = FeedFrame()
  local fs = table.remove(f.pool)
  if not fs then
    fs = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontNormal")
    if STANDARD_TEXT_FONT then fs:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE") end
    fs:SetJustifyH("CENTER")
  end
  fs:SetText(text)
  fs:SetAlpha(1)
  fs:Show()
  feedLines[#feedLines + 1] = { fs = fs, t = GetTime() }
  while #feedLines > FEED_MAX do
    local old = table.remove(feedLines, 1)
    old.fs:Hide()
    f.pool[#f.pool + 1] = old.fs
  end
  f:Show()
end

local function FeedOn() return db and not db.off end

local function OnLootChat(msg)
  if not FeedOn() or not (IsInGroup and IsInGroup()) then return end
  msg = Plain(msg)
  local name, link, count, self = LT.ParseLoot(msg)
  if not link then return end
  if self and not db.self then return end
  local q = LinkQuality(link)
  if q and q < (db.quality or 1) then return end
  local who = self and NameColor(Plain(UnitName("player")) or (YOU or "You")) or NameColor(name or "?")
  LT.Feed(who .. ": " .. link .. (count > 1 and (" x" .. count) or ""))
end

---------------------------------------------------------------------------
-- events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local H = {}
H.LOOT_READY = Snapshot
H.LOOT_OPENED = Snapshot
H.LOOT_SLOT_CLEARED = SlotCleared
function H.LOOT_CLOSED() if win then win.closed = GetTime() end end
H.PLAYER_MONEY = MoneyChanged
H.CHAT_MSG_LOOT = OnLootChat
function H.PLAYER_TARGET_CHANGED() Learn("target") end
function H.UPDATE_MOUSEOVER_UNIT() Learn("mouseover") end
function H.NAME_PLATE_UNIT_ADDED(unit) if unit then Learn(unit) end end
function H.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellId)
  if unit ~= "player" then return end
  spellId = Plain(spellId)
  if not spellId then return end
  local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellId)
  if not name and GetSpellInfo then name = GetSpellInfo(spellId) end
  name = Plain(name)
  if type(name) == "string" then lastCast = { name = name, t = time() } end
end

ev:SetScript("OnEvent", function(_, event, ...)
  local h = H[event]
  if not h then return end
  local ok, err = pcall(h, ...)
  if not ok and not LT.errShown then
    LT.errShown = true
    WA.Print(L"loot log error: " .. tostring(err))
  end
end)
for e in pairs(H) do
  if e == "UNIT_SPELLCAST_SUCCEEDED" then pcall(ev.RegisterUnitEvent, ev, e, "player")
  else pcall(ev.RegisterEvent, ev, e) end
end

WA.onLoad[#WA.onLoad + 1] = function()
  WA.db.lootfeed = WA.db.lootfeed or {}
  db = WA.db.lootfeed
  WA.charDB.loot = WA.charDB.loot or {}
  store = WA.charDB.loot
  store.since = store.since or time()
  store.mobs, store.items, store.zones, store.log = store.mobs or {}, store.items or {}, store.zones or {}, store.log or {}
  WA.db.npcNames = WA.db.npcNames or {}
  names = WA.db.npcNames
  lastMoney = GetMoney()
end

---------------------------------------------------------------------------
-- /wa lootfeed, /wa loot
---------------------------------------------------------------------------
local QUALITY_NAMES = { [0] = "Poor (grey)", "Common (white)", "Uncommon (green)", "Rare (blue)", "Epic (purple)" }
function LT.QualityName(q) return L(QUALITY_NAMES[q] or "Common (white)") end

function LT.SetMoving(on)
  local f = FeedFrame()
  f.moving = on and true or nil
  f:EnableMouse(on and true or false)
  if on then
    if f.SetBackdrop then
      f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
      f:SetBackdropColor(0.2, 0.6, 1, 0.25)
    end
    LT.Feed(L"Drag this box; /wa lootfeed move again locks it")
    f:Show()
  elseif f.SetBackdrop then
    f:SetBackdrop(nil)
  end
end

local function FeedCommand(rest)
  local args = {}
  for w in strtrim(rest or ""):lower():gmatch("%S+") do args[#args + 1] = w end
  local cmd, arg = args[1], args[2]
  if cmd == "on" or cmd == "off" then
    db.off = cmd == "off" or nil
    WA.Print(L"group loot feed: " .. (db.off and L"off" or L"on"))
  elseif cmd == "self" then
    db.self = arg == "on" or nil
    WA.Print(L"your own loot in the feed: " .. (db.self and L"on" or L"off"))
  elseif cmd == "quality" and tonumber(arg) then
    db.quality = math.max(0, math.min(4, math.floor(tonumber(arg))))
    WA.Print(L"group loot feed from: " .. LT.QualityName(db.quality))
  elseif cmd == "test" then
    local me = NameColor(Plain(UnitName("player")) or "You")
    local _, link = GetItemInfo(2589)
    LT.Feed(L"[Test] " .. me .. ": " .. (link or "|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r") .. " x3")
    local _, link2 = GetItemInfo(2075)
    LT.Feed(L"[Test] " .. "|cfffff569Rogue|r: " .. (link2 or "|cff1eff00|Hitem:2075::::::::|h[Priest's Mace]|h|r"))
  elseif cmd == "move" then
    LT.SetMoving(not (feed and feed.moving))
  else
    WA.Print((L"group loot feed: %s · from %s · your own loot %s"):format(FeedOn() and L"on" or L"off",
      LT.QualityName(db.quality or 1), db.self and L"on" or L"off"))
    WA.Print("/wa lootfeed on | off | self on|off | quality 0-4 | test | move")
  end
end
LT.Command = FeedCommand
WA.Command("lootfeed", FeedCommand, L"/wa lootfeed on | off | self on|off | quality 0-4 | test | move – who in your group looted what, as floating text")
WA.Command("loot", function()
  if WA.UI and WA.UI.Show then WA.UI.Show("farm") end
end, L"/wa loot – the Farming page: what you looted, where and from what")

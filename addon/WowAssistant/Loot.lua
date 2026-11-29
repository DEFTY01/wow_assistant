-- Loot log and group loot feed (2.38.0).
-- What you loot, from what and where. Each loot window's slots name their source
-- (GetLootSourceInfo: the corpse, object or opened item they came from); the coin a window gives
-- is the money change while it is open, and the items are the slots you take. Values are the
-- client's merchant price (GetItemInfo), read when they are shown. The session bar shows this
-- session's mobs and best drop, the Farming page all of it.
-- The group loot feed shows the party's "receives loot" chat lines as floating text, and for each
-- rolled item who took it in the end and how (Need, Greed), or that everyone passed (2.41.0).
-- Combat events cannot be read in this client, and a GUID or name may come as a secret value
-- (issecretvalue): those are left out. A corpse is named by the npc id in its GUID.

local _, WA = ...
local L = WA.L
local LT = {}
WA.Loot = LT

local LOG_MAX = 100        -- loot windows kept in the log
local SEEN_MAX = 300       -- corpses remembered, so a second window on one corpse is not a new one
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

-- A creature's exact name by its npc id: seen on the target, mouseover or a nameplate, else the
-- client's tooltip for it, else Wowhead Forever's (NpcNames.lua). In a dungeon the client keeps
-- enemy names secret, so there the table names the corpse. nil when none knows it.
local function NpcName(id)
  if not id then return nil end
  if names[id] then return names[id] end
  if C_TooltipInfo and C_TooltipInfo.GetHyperlink then
    local ok, d = pcall(C_TooltipInfo.GetHyperlink, ("unit:Creature-0-0-0-0-%d-0000000000"):format(id))
    local line = ok and d and d.lines and d.lines[1]
    local name = line and Plain(line.leftText)
    if type(name) == "string" and name ~= "" and name ~= UNKNOWNOBJECT then
      names[id] = name
      return name
    end
  end
  return WA.NpcNames and WA.NpcNames[id] or nil
end
LT.NpcName = NpcName

-- the name of a stored source: a creature's is looked up again by its id, so one recorded without
-- it (or with a guessed one, 2.41.0 and earlier) gets the exact name once it is known
local function SourceName(key, m)
  local id = tonumber((key or ""):match("^npc:(%d+)$"))
  if not id then return m and m.name end
  local name = NpcName(id)
  if name then return name end
  if m and not m.guess then return m.name end
  return (L"NPC %d"):format(id)
end
LT.SourceName = SourceName

-- Where a slot came from: { key, name, kind, guess }. A creature is named by its npc id (above); an
-- object by the gathering cast before it.
local function Source(guid)
  local kind, id = ParseGUID(guid)
  if kind == "Creature" or kind == "Vehicle" then
    for _, u in ipairs({ "target", "mouseover" }) do
      if UnitGUID and Plain(UnitGUID(u)) == guid then Learn(u) end
    end
    local name = NpcName(id)
    return { key = "npc:" .. (id or 0), name = name or (id and (L"NPC %d"):format(id)) or L"Unknown", kind = "npc", guess = not name }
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

-- The Forever client can say 0 money while it logs in or out (Session.lua saw it at logout): a 0 is
-- no balance, else the first change after it would count your whole gold as loot.
local function Balance()
  local m = GetMoney and Plain(GetMoney()) or nil
  if type(m) == "number" and m > 0 then return m end
  return nil
end

-- Loot recorded before that was known (2.41.0 and earlier) can hold a whole balance as one window's
-- coin: no creature or chest drops 10 gold, so such a window's coin is taken back out, once.
local BAD_COIN = 10 * 10000
local function RepairCoin()
  if store.coinFixed then return end
  store.coinFixed = true
  for _, e in ipairs(store.log) do
    local c = e.coin or 0
    if c >= BAD_COIN then
      local sess = store.sess
      for _, t in ipairs({ store.mobs, sess and sess.mobs or nil }) do
        local m = t and t[e.key]
        if m and (m.coin or 0) >= c then
          m.coin = m.coin - c
          if t ~= store.mobs then sess.coin = math.max(0, (sess.coin or 0) - c) end
        end
      end
      local z = store.zones[e.zone]
      if z then z.coin = math.max(0, (z.coin or 0) - c) end
      e.coin = 0
    end
  end
end

-- Coin: the money change while a window with coin in it is open (or just closed), credited to the
-- coin slot taken last, else the window's first coin.
local function MoneyChanged()
  local m = Balance()
  if not m then return end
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
    list[#list + 1] = { key = key, name = SourceName(key, m), zone = m.zone, kind = m.kind, n = m.n, coin = m.coin, value = value,
      items = m.items, best = best, bestValue = bestV }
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
    list[#list + 1] = { id = id, n = a.n, value = Price(id) * a.n, q = a.q, zone = zone, from = m and SourceName(from, m) or nil }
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

-- "Name-Realm" -> "Name".
local function Short(name)
  if type(name) ~= "string" or name == "" then return nil end
  return name:match("^([^%-]+)") or name
end

-- The class (its file name, "ROGUE") of a group member by name, nil when not in the group.
local function ClassOf(short)
  if not short then return nil end
  local units = {}
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
  else
    for i = 1, 4 do units[#units + 1] = "party" .. i end
  end
  units[#units + 1] = "player"
  for _, u in ipairs(units) do
    if Plain(UnitName(u)) == short then
      local _, cls = UnitClass(u)
      return Plain(cls)
    end
  end
  return nil
end

-- A name in its class color (as it is without a class).
local function Colored(name, cls)
  local c = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
  if not c or not name then return name end
  if c.colorStr then return "|c" .. c.colorStr .. name .. "|r" end
  return ("|cff%02x%02x%02x%s|r"):format(c.r * 255, c.g * 255, c.b * 255, name)
end
LT.Colored = Colored

-- The class color of a group member by name (white when not found).
local function NameColor(name)
  local short = Short(name) or name
  return Colored(short, ClassOf(short))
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

---------------------------------------------------------------------------
-- group rolls: who took each item in the end, and how (2.41.0)
---------------------------------------------------------------------------
-- From the client only: the roll's chat lines (its LOOT_ROLL_* formats: the winner, in newer
-- formats with the pick and the number; each roller's "Need Roll - 87 for ..." line before it)
-- and its Loot History (C_LootHistory, where this client has it). One drop is one entry, whichever
-- source names the winner first; the other only fills in what the first left out. The line says
-- who took the item and how, or that everyone passed; the others' picks are in the tooltip.
local ROLL_MAX = 60     -- finished rolls kept
local ROLL_SAME = 60    -- s: the other source's report of the same item and winner this soon is the same drop
local WON_FOLD = 15     -- s: the winner's "receives loot" line this soon after the win is folded into it
local OPEN_FOR = 300    -- s: picks of a roll with no result after this long are dropped

-- how -> the client's group loot button art
LT.ROLL_ICON = { need = "Interface\\Buttons\\UI-GroupLoot-Dice-Up", greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up",
  de = "Interface\\Buttons\\UI-GroupLoot-DE-Up", pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" }
-- the game's own words for the picks, kept in English in every language (as players say them)
local ROLL_NAME = { need = "Need", greed = "Greed", de = "Disenchant", transmog = "Transmog", pass = "Pass" }
function LT.RollName(how) return how and (ROLL_NAME[how] or how) or nil end

-- The roll formats in the order they are tried: "You won: %s" also fits "%s won: %s", "Everyone
-- passed on: %s" fits "%s passed on: %s", and a format with the pick fits the plain one.
-- { global, kind, how, self, off spec }
local ROLL_FORMATS = {
  { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED_OFF_SPEC", "won", "need", true, true }, { "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "won", "need", true },
  { "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "won", "greed", true }, { "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "won", "de", true },
  { "LOOT_ROLL_YOU_WON_NO_SPAM_TRANSMOG", "won", "transmog", true },
  { "LOOT_ROLL_WON_NO_SPAM_NEED_OFF_SPEC", "won", "need", false, true }, { "LOOT_ROLL_WON_NO_SPAM_NEED", "won", "need" },
  { "LOOT_ROLL_WON_NO_SPAM_GREED", "won", "greed" }, { "LOOT_ROLL_WON_NO_SPAM_DE", "won", "de" },
  { "LOOT_ROLL_WON_NO_SPAM_TRANSMOGRIFICATION", "won", "transmog" },
  { "LOOT_ROLL_YOU_WON", "won", nil, true }, { "LOOT_ROLL_WON", "won" },
  { "LOOT_ROLL_ALL_PASSED", "allpassed" },
  { "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "pick", "need" }, { "LOOT_ROLL_ROLLED_NEED", "pick", "need" },
  { "LOOT_ROLL_ROLLED_GREED", "pick", "greed" }, { "LOOT_ROLL_ROLLED_DE", "pick", "de" },
  { "LOOT_ROLL_ROLLED_TRANSMOG", "pick", "transmog" },
  { "LOOT_ROLL_NEED_SELF_OFF_SPEC", "pick", "need", true, true }, { "LOOT_ROLL_NEED_SELF", "pick", "need", true },
  { "LOOT_ROLL_GREED_SELF", "pick", "greed", true }, { "LOOT_ROLL_DISENCHANT_SELF", "pick", "de", true },
  { "LOOT_ROLL_PASSED_SELF_AUTO", "pick", "pass", true }, { "LOOT_ROLL_PASSED_SELF", "pick", "pass", true },
  { "LOOT_ROLL_NEED", "pick", "need" }, { "LOOT_ROLL_GREED", "pick", "greed" }, { "LOOT_ROLL_DISENCHANT", "pick", "de" },
  { "LOOT_ROLL_PASSED_AUTO", "pick", "pass" }, { "LOOT_ROLL_PASSED_AUTO_FEMALE", "pick", "pass" },
  { "LOOT_ROLL_PASSED", "pick", "pass" },
}
local rollPatterns

-- Each format's pattern, and what each capture is: "s" (the item when it is an item link, else
-- the name), "id" (the number of a lootHistory link) or "roll" (any other number).
local function RollPatterns()
  if rollPatterns then return rollPatterns end
  rollPatterns = {}
  for _, f in ipairs(ROLL_FORMATS) do
    local fmt = _G[f[1]]
    if type(fmt) == "string" and fmt:find("%", 1, true) then
      local kinds = {}
      for before, spec in fmt:gmatch("(.-)%%%d?%$?([sd])") do
        kinds[#kinds + 1] = spec == "s" and "s" or (before:find("lootHistory:$") and "id" or "roll")
      end
      rollPatterns[#rollPatterns + 1] = { p = Pattern(fmt).p, kinds = kinds, kind = f[2], how = f[3], self = f[4], off = f[5] }
    end
  end
  return rollPatterns
end

-- A roll chat line -> { kind = "won" | "allpassed" | "pick", how, self, off, name, link, roll, hid }.
function LT.ParseRoll(msg)
  if type(msg) ~= "string" or not msg:find("|Hitem:", 1, true) then return nil end
  for _, rp in ipairs(RollPatterns()) do
    local caps = { msg:match(rp.p) }
    if caps[1] and #caps == #rp.kinds then
      local r = { kind = rp.kind, how = rp.how, self = rp.self, off = rp.off }
      for i, k in ipairs(rp.kinds) do
        local c = caps[i]
        if k == "s" then
          if c:find("|Hitem:", 1, true) then r.link = c elseif not c:find("|H", 1, true) then r.name = c end
        elseif k == "roll" then r.roll = tonumber(c)
        else r.hid = tonumber(c) end
      end
      if r.link and (r.self or r.kind == "allpassed" or r.name) then return r end
    end
  end
  return nil
end

local function Me() return Plain(UnitName("player")) or YOU or "You" end

local function ItemIcon(id, size)
  local tex = id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
    or select(10, GetItemInfo(id)))
  tex = Plain(tex)
  if not tex then return "" end
  return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t "):format(tostring(tex), size, size)
end
LT.ItemIcon = ItemIcon

local function RollIcon(how, size)
  local tex = how and LT.ROLL_ICON[how]
  return tex and ("|T%s:%d:%d|t "):format(tex, size, size) or ""
end
LT.RollIcon = RollIcon

local function Hex(kind)
  local S = WA.Style
  return S and S.HEX and S.HEX[kind] or "ffffff"
end
local HOW_HEX = { need = "gold", greed = "good", de = "text", transmog = "text", pass = "muted" }

-- "Need 87", "Greed (off spec)", or only the number when the pick is not known.
function LT.HowText(e)
  if e.passed then return L"everyone passed" end
  local s = e.how and LT.RollName(e.how) or nil
  if s and e.off then s = s .. L" (off spec)" end
  if e.roll then s = (s and (s .. " ") or "") .. e.roll end
  return s
end

-- The roll's line: the item, who took it and how (its button art and its pick in that color).
function LT.RollText(e, size)
  size = size or 14
  local item = ItemIcon(e.id, size) .. (e.link or LT.Link(e.id))
  local sep = "  |cff" .. Hex("muted") .. "»|r  "
  if e.passed then
    return item .. sep .. RollIcon("pass", size) .. "|cff" .. Hex("muted") .. LT.HowText(e) .. "|r"
  end
  local how = LT.HowText(e)
  return item .. sep .. RollIcon(e.how, size) .. (Colored(e.winner, e.class) or "?")
    .. (how and ("  |cff" .. Hex(HOW_HEX[e.how] or "muted") .. how .. "|r") or "")
end

-- The others' picks, for the tooltip: "Need 87: Name, Greed 12: Name2, Pass: Name3".
function LT.PicksText(e)
  if type(e.picks) ~= "table" then return nil end
  local list = {}
  for who, p in pairs(e.picks) do list[#list + 1] = { who = who, how = p.how, roll = p.roll or -1 } end
  if #list == 0 then return nil end
  local ORDER = { need = 1, greed = 2, de = 3, transmog = 4, pass = 5 }
  table.sort(list, function(a, b)
    local oa, ob = ORDER[a.how] or 6, ORDER[b.how] or 6
    if oa ~= ob then return oa < ob end
    if a.roll ~= b.roll then return a.roll > b.roll end
    return a.who < b.who
  end)
  local parts = {}
  for _, p in ipairs(list) do
    parts[#parts + 1] = (LT.RollName(p.how) or "?") .. (p.roll >= 0 and (" " .. p.roll) or "") .. ": " .. p.who
  end
  return table.concat(parts, "\n")
end

local open = {}      -- key -> a roll still going: { t, picks = { name -> { how, roll, off } } }
local histDone = {}  -- Loot History drops already taken

local function DropKey(r) return r.hid and ("h" .. r.hid) or ("i" .. tostring(ItemId(r.link) or r.link)) end

local function RollsOn() return FeedOn() and not db.norolls end

local function RollFeed(e)
  if not RollsOn() then return end
  local q = LinkQuality(e.link or "")
  if q and q < (db.quality or 1) then return end
  e.shown = true
  LT.Feed(LT.RollText(e, 16))
end

-- A drop's result { link, src, winner, class, how, roll, off, passed, picks, me }: a new entry, or
-- what the other source's report of it left out.
local function Finish(res)
  local id = ItemId(res.link)
  if not id or not store then return nil end
  store.rolls = store.rolls or {}
  local now = time()
  for _, e in ipairs(store.rolls) do
    if now - e.t > ROLL_SAME then break end
    if e.id == id and not e.src[res.src] and e.winner == res.winner and (not e.passed) == (not res.passed) then
      e.src[res.src] = true
      e.how, e.roll, e.off = e.how or res.how, e.roll or res.roll, e.off or res.off
      e.class, e.picks = e.class or res.class, e.picks or res.picks
      if LT.onChange then LT.onChange() end
      return e, false
    end
  end
  local e = { t = now, id = id, link = res.link, winner = res.winner, class = res.class, how = res.how, roll = res.roll,
    off = res.off, passed = res.passed, picks = res.picks, me = res.me, src = { [res.src] = true } }
  table.insert(store.rolls, 1, e)
  while #store.rolls > ROLL_MAX do table.remove(store.rolls) end
  RollFeed(e)
  if LT.onChange then LT.onChange() end
  return e, true
end
LT.FinishRoll = Finish

local function OnRoll(r)
  local key = DropKey(r)
  local now = time()
  if r.kind == "pick" then
    for k, d in pairs(open) do if now - d.t > OPEN_FOR then open[k] = nil end end
    local d = open[key]
    if not d then d = { t = now, picks = {} } open[key] = d end
    local who = r.self and Me() or Short(r.name)
    if not who then return end
    local p = d.picks[who] or {}
    d.picks[who] = p
    p.how = r.how or p.how
    p.roll = r.roll or p.roll
    p.off = r.off or p.off
    return
  end
  local d = open[key]
  open[key] = nil
  local res = { link = r.link, src = "chat", picks = d and d.picks or nil }
  if r.kind == "allpassed" then
    res.passed = true
  else
    res.winner = r.self and Me() or Short(r.name)
    res.me = r.self or nil
    local p = d and res.winner and d.picks[res.winner]
    res.how = r.how or (p and p.how)
    res.roll = r.roll or (p and p.roll)
    res.off = r.off or (p and p.off)
    res.class = ClassOf(res.winner)
  end
  Finish(res)
end

-- Enum.EncounterLootDropRollState -> how, by the names the client gives its values.
local stateHow, stateOff
local function StateHow(state)
  if not stateHow then
    stateHow, stateOff = {}, {}
    local E = Enum and Enum.EncounterLootDropRollState
    for name, v in pairs(type(E) == "table" and E or {}) do
      local n = tostring(name):lower()
      stateHow[v] = (n:find("^need") and "need") or (n:find("greed") and "greed") or (n:find("transmog") and "transmog")
        or (n:find("disenchant") and "de") or (n == "pass" and "pass") or nil
      stateOff[v] = n:find("offspec") and true or nil
    end
  end
  if state == nil then return nil end
  return stateHow[state], stateOff[state]
end

-- The Loot History of newer clients: one drop's rolls and winner (LOOT_HISTORY_UPDATE_DROP).
local function HistoryDrop(encounterID, lootListID)
  local get = C_LootHistory and C_LootHistory.GetSortedInfoForDrop
  if not get or encounterID == nil or lootListID == nil then return end
  local key = "e" .. tostring(encounterID) .. ":" .. tostring(lootListID)
  if histDone[key] then return end
  local ok, info = pcall(get, encounterID, lootListID)
  if not ok or type(info) ~= "table" then return end
  local link = Plain(info.itemHyperlink)
  if type(link) ~= "string" then return end
  local res = { link = link, src = "history" }
  local w = info.winner
  if type(w) == "table" then
    res.winner = Short(Plain(w.playerName))
    if not res.winner then return end
    res.class = Plain(w.playerClass)
    res.roll = tonumber(Plain(w.roll))
    res.how, res.off = StateHow(Plain(w.state))
    res.me = (Plain(w.isSelf) == true or res.winner == Me()) or nil
  elseif Plain(info.allPassed) == true then
    res.passed = true
  else
    return
  end
  local picks = {}
  for _, r in ipairs(type(info.rollInfos) == "table" and info.rollInfos or {}) do
    local who = type(r) == "table" and Short(Plain(r.playerName))
    if who then
      local how, off = StateHow(Plain(r.state))
      picks[who] = { how = how, roll = tonumber(Plain(r.roll)), off = off }
    end
  end
  if next(picks) then res.picks = picks end
  histDone[key] = true
  Finish(res)
end

-- The Loot History of older clients: every finished roll it holds (LOOT_HISTORY_ROLL_COMPLETE).
local TYPE_HOW
local function HistoryItems(prime)
  local CH = C_LootHistory
  if not (CH and CH.GetItem and CH.GetPlayerInfo and CH.GetNumItems) then return end
  TYPE_HOW = TYPE_HOW or { [LOOT_ROLL_TYPE_NEED or 1] = "need", [LOOT_ROLL_TYPE_GREED or 2] = "greed",
    [LOOT_ROLL_TYPE_DISENCHANT or 3] = "de", [LOOT_ROLL_TYPE_PASS or 0] = "pass" }
  local okN, n = pcall(CH.GetNumItems)
  n = okN and tonumber(Plain(n)) or 0
  for i = 1, n do
    local ok, rollID, link, numPlayers, isDone, winnerIdx, isMasterLoot = pcall(CH.GetItem, i)
    rollID, link, numPlayers, isDone, winnerIdx = Plain(rollID), Plain(link), tonumber(Plain(numPlayers)), Plain(isDone), Plain(winnerIdx)
    local key = rollID and ("r" .. tostring(rollID))
    if ok and key and isDone and not histDone[key] then
      histDone[key] = true
      -- a master looter's item was not rolled for: no winner here does not mean everyone passed
      if not prime and type(link) == "string" and Plain(isMasterLoot) ~= true then
        local res = { link = link, src = "history", picks = {} }
        for j = 1, numPlayers or 0 do
          local okP, name, class, rollType, roll = pcall(CH.GetPlayerInfo, i, j)
          local who = okP and Short(Plain(name))
          if who then
            local p = { how = TYPE_HOW[Plain(rollType)], roll = tonumber(Plain(roll)), class = Plain(class) }
            res.picks[who] = p
            if j == winnerIdx then res.winner, res.class, res.how, res.roll = who, p.class, p.how, p.roll end
          end
        end
        if not next(res.picks) then res.picks = nil end
        if res.winner then res.me = res.winner == Me() or nil else res.passed = true end
        Finish(res)
      end
    end
  end
end

-- The winner's "receives loot" line right after the roll line that said it: folded into it.
local function Folded(id, who)
  if not store or not store.rolls or not id then return false end
  local now = time()
  for _, e in ipairs(store.rolls) do
    if now - e.t > WON_FOLD then break end
    if e.id == id and e.winner == who and e.shown and not e.folded then
      e.folded = true
      return true
    end
  end
  return false
end

local function OnLootChat(msg)
  msg = Plain(msg)
  if type(msg) ~= "string" then return end
  local r = LT.ParseRoll(msg)
  if r then OnRoll(r) return end
  if not FeedOn() or not (IsInGroup and IsInGroup()) then return end
  local name, link, count, self = LT.ParseLoot(msg)
  if not link then return end
  if Folded(ItemId(link), self and Me() or Short(name)) then return end
  if self and not db.self then return end
  local q = LinkQuality(link)
  if q and q < (db.quality or 1) then return end
  local who = self and NameColor(Me()) or NameColor(name or "?")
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
function H.PLAYER_ENTERING_WORLD()
  lastMoney = Balance() or lastMoney
  if C_Timer and C_Timer.After then C_Timer.After(5, function() lastMoney = lastMoney or Balance() end) end
end
H.CHAT_MSG_LOOT = OnLootChat
H.LOOT_HISTORY_UPDATE_DROP = HistoryDrop
function H.LOOT_HISTORY_ROLL_COMPLETE() HistoryItems(false) end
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
  store.rolls = store.rolls or {}
  pcall(HistoryItems, true) -- the rolls the Loot History already holds (after a reload) are not new
  WA.db.npcNames = WA.db.npcNames or {}
  names = WA.db.npcNames
  RepairCoin()
  lastMoney = Balance()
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
  elseif cmd == "rolls" then
    db.norolls = arg == "off" or nil
    WA.Print(L"who took each rolled item, in the feed: " .. (db.norolls and L"off" or L"on"))
  elseif cmd == "quality" and tonumber(arg) then
    db.quality = math.max(0, math.min(4, math.floor(tonumber(arg))))
    WA.Print(L"group loot feed from: " .. LT.QualityName(db.quality))
  elseif cmd == "test" then
    local me = NameColor(Plain(UnitName("player")) or "You")
    local _, link = GetItemInfo(2589)
    LT.Feed(L"[Test] " .. me .. ": " .. (link or "|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r") .. " x3")
    local _, link2 = GetItemInfo(2075)
    link2 = link2 or "|cff1eff00|Hitem:2075::::::::|h[Priest's Mace]|h|r"
    LT.Feed(L"[Test] " .. "|cfffff569Rogue|r: " .. link2)
    LT.Feed(L"[Test] " .. LT.RollText({ id = 2075, link = link2, winner = "Rogue", class = "ROGUE", how = "need", roll = 87 }, 16))
    LT.Feed(L"[Test] " .. LT.RollText({ id = 2075, link = link2, passed = true }, 16))
  elseif cmd == "move" then
    LT.SetMoving(not (feed and feed.moving))
  else
    WA.Print((L"group loot feed: %s · from %s · your own loot %s · rolls %s"):format(FeedOn() and L"on" or L"off",
      LT.QualityName(db.quality or 1), db.self and L"on" or L"off", db.norolls and L"off" or L"on"))
    WA.Print("/wa lootfeed on | off | self on|off | rolls on|off | quality 0-4 | test | move")
  end
end
LT.Command = FeedCommand
WA.Command("lootfeed", FeedCommand, L"/wa lootfeed on | off | self on|off | rolls on|off | quality 0-4 | test | move – who in your group looted what, and who took each rolled item and how, as floating text")
WA.Command("loot", function()
  if WA.UI and WA.UI.Show then WA.UI.Show("farm") end
end, L"/wa loot – the Farming page: what you looted, where and from what")

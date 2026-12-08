-- WoW Assistant core: the shared namespace, the character key, SavedVariables and their
-- migration from the separate SessionBar and AzerothChronicle addons, and the /wa command.
--
-- SavedVariables
--   WowAssistantDB (account)
--     version, last            last = key of the character played last
--     chars[key]               exporter data per character (Exporter.lua), key = Name-Realm or Name#id
--     market                   auction order books (VendorCraft.lua)
--     session                  SessionBar settings (bar position, scale, ...)
--     chronicle                Azeroth Chronicle: chars[key] snapshots/weeks, guild standings, share
--     migrated                 what was taken over from the old addons, and when
--   WowAssistantCharDB (per character)
--     id                       random id telling same-name characters apart when the realm is empty
--     known                    recipes known per profession (VendorCraft.lua)
--     session                  SessionBar: current session, history, goals
--     migrated                 per-character migration marks

local ADDON_NAME, WA = ...
WowAssistant = WA -- for /dump and for tests outside the game

-- The old global API names are Blizzard's fallbacks, switched off by default (the CVar
-- loadDeprecationFallbacks): they exist only when something switches them on, so a player with
-- Waystone alone has none. Everything reads these through here: the C_ function first, the old name
-- only for a client without it. scripts/check-addon-api.mjs stops a release that goes around this.
function WA.GetItemInfo(item)
  local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
  if f then return f(item) end
end
function WA.GetItemInfoInstant(item)
  local f = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
  if f then return f(item) end
end
-- -> function(spellId) saying whether you know the spell, or nil when the client has no way to say
function WA.SpellCheck()
  local f = C_SpellBook and C_SpellBook.IsSpellKnown
  local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
  if f then return function(id) return f(id, bank) end end
  local old = _G.IsPlayerSpell or _G.IsSpellKnown
  if old then return function(id) return old(id) end end
end
-- The temporary enchants of both hands, in the old call's order:
-- has, time left (ms), charges, enchant id for the main hand, then the same for the off hand.
function WA.WeaponEnchantInfo()
  local get = C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo
  if not get then
    local old = _G.GetWeaponEnchantInfo
    if old then return old() end
    return nil
  end
  local out = {}
  for i, slot in ipairs({ INVSLOT_MAINHAND or 16, INVSLOT_OFFHAND or 17 }) do
    local e = get(slot)
    local at = (i - 1) * 4
    out[at + 1] = e ~= nil
    if e then out[at + 2], out[at + 3], out[at + 4] = e.remainingTimeMs, e.chargesRemaining, e.enchantID end
  end
  return unpack(out, 1, 8)
end
local GetItemInfo = WA.GetItemInfo

WA.DB_VERSION = 7
WA.onLoad = {}   -- run once the SavedVariables are ready (ADDON_LOADED), in file order
WA.onLogin = {}  -- run at PLAYER_LOGIN, once the character key is known
WA.commands = {} -- /wa <name> ... handlers: fn(rest, msg)
WA.help = {}     -- lines for /wa help

---------------------------------------------------------------------------
-- language
---------------------------------------------------------------------------
-- The code is written in English. With Hungarian chosen (WowAssistantDB.lang = "hu", /wa lang hu)
-- L looks every text up in WA.HU (Locale_hu.lua). The files run before the SavedVariables load,
-- so texts written into tables at load time are registered with WA.LR (values) or WA.LRK (keys)
-- and translated in place once the setting is known (ADDON_LOADED).
WA.lang = "en"
WA.HU = WA.HU or {}
function WA.L(s)
  if WA.lang == "hu" then return WA.HU[s] or s end
  return s
end
local L = WA.L
local valueRoots, keyRoots = {}, {}
function WA.LR(t) valueRoots[#valueRoots + 1] = t return t end
function WA.LRK(t) keyRoots[#keyRoots + 1] = t return t end

local function TranslateValues(t, seen)
  if seen[t] then return end
  seen[t] = true
  for k, v in pairs(t) do
    if type(v) == "string" then
      local hu = WA.HU[v]
      if hu then t[k] = hu end
    elseif type(v) == "table" then
      TranslateValues(v, seen)
    end
  end
end

local function TranslateKeys(t)
  local moved = {}
  for k, v in pairs(t) do
    if type(k) == "string" and WA.HU[k] then moved[k] = v end
  end
  for k, v in pairs(moved) do
    t[k] = nil
    t[WA.HU[k]] = v
  end
end

local function ApplyLanguage(db)
  WA.lang = db.lang == "hu" and "hu" or "en"
  if WA.lang ~= "hu" then return end
  local seen = {}
  for _, t in ipairs(valueRoots) do TranslateValues(t, seen) end
  TranslateValues(WA.help, seen)
  for _, t in ipairs(keyRoots) do TranslateKeys(t) end
end

-- Saves the choice and reloads the interface, so every text is built again in that language.
function WA.SetLanguage(lang)
  if lang ~= "hu" then lang = "en" end
  WA.db.lang = lang
  WA.Print(L("language: %s (reloading the interface)"):format(L(lang == "hu" and "Hungarian" or "English")))
  if C_UI and C_UI.Reload then C_UI.Reload() elseif ReloadUI then ReloadUI() end
end

-- Chat uses the game's font, which has no ő and ű: WA.Fix (Style.lua) swaps them for ö and ü.
function WA.Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cfff0c040Waystone:|r " .. (WA.Fix and WA.Fix(msg) or msg)) end

local function Copy(v, seen)
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local t = {}
  seen[v] = t
  for k, x in pairs(v) do t[Copy(k, seen)] = Copy(x, seen) end
  return t
end

---------------------------------------------------------------------------
-- long jobs without freezing the game
---------------------------------------------------------------------------
-- A long job (the full auction house scan reads tens of thousands of auctions) works a slice of
-- every frame: while WA.SliceOver(t0, done) is false, where t0 = WA.SliceStart() at the frame's
-- start and done counts the units worked. A fixed count a frame cannot do this: on a slow
-- machine, or when a unit costs more, the frame grows and the game stutters.
WA.SLICE_MS = 10        -- milliseconds of a frame (a 60 fps frame is 16.7)
local SLICE_FIRST = 16  -- units always worked, so a coarse clock still moves the job on
local SLICE_COUNT = 200 -- units a frame when the client has no millisecond clock
-- With the auction house open the game works for the window too (its own lists, tooltips and the
-- searches it sends): a slice of 4 ms leaves the frame to it, and item data is asked for at 200 a
-- second instead of 1000.
WA.SLICE_MS_AH = 4
local clock = debugprofilestop
local sliceMs = WA.SLICE_MS
function WA.AHOpen()
  local f = AuctionHouseFrame
  return f and f.IsShown and f:IsShown() and true or false
end
function WA.SliceStart()
  sliceMs = WA.AHOpen() and WA.SLICE_MS_AH or WA.SLICE_MS
  return clock and clock() or 0
end
function WA.SliceOver(t0, done)
  if done < SLICE_FIRST then return false end
  if clock then return clock() - t0 >= sliceMs end
  return done >= SLICE_COUNT
end

-- Item data asked from the client a few at a time. Every item it loads answers with a
-- GET_ITEM_INFO_RECEIVED event that each addon's handlers run for: a full scan meets thousands of
-- items, and asking for all at once stalls the game for seconds. GetItemInfo asks too, so a
-- caller that only wants to know whether an item is there checks WA.ItemCached first.
local LOAD_PER_TICK = 50    -- requests a tick
local LOAD_PER_TICK_AH = 10 -- with the auction house open: 200 items a second
local LOAD_TICK = 0.05      -- seconds between ticks: at most 1000 items a second
local LOAD_SETTLE = 2    -- seconds the answers may still arrive after the last request
local loadQueue, inQueue, loadHead, loadTail = {}, {}, 1, 0
local loadTicking, loadUntil, loadNext = false, 0, 0

-- true or false when the client says whether the item is loaded; nil when it cannot tell (then
-- GetItemInfo is the way to find out).
function WA.ItemCached(id)
  local fn = C_Item and C_Item.IsItemDataCachedByID
  if not fn then return nil end
  local ok, cached = pcall(fn, id)
  if not ok then return nil end
  return cached and true or false
end

local function LoadTick()
  local req = C_Item and C_Item.RequestLoadItemDataByID
  local n = 0
  local per = WA.AHOpen() and LOAD_PER_TICK_AH or LOAD_PER_TICK
  while loadHead <= loadTail and n < per do
    local id = loadQueue[loadHead]
    loadQueue[loadHead] = nil
    loadHead = loadHead + 1
    if inQueue[id] then -- (an item moved to the front stays behind as a spent copy)
      inQueue[id] = nil
      if req then pcall(req, id) end
      n = n + 1
    end
  end
  loadUntil = GetTime() + LOAD_SETTLE
  loadNext = GetTime() + LOAD_TICK -- an emptied queue refilled at once still waits its tick
  if loadHead > loadTail then
    loadQueue, loadHead, loadTail, loadTicking = {}, 1, 0, false
  else
    C_Timer.After(LOAD_TICK, LoadTick)
  end
end

-- Asks the client for the item's data, in its turn; first puts it at the front of the queue
-- (an item a job waits for, ahead of thousands that only fill in prices).
function WA.LoadItem(id, first)
  if type(id) ~= "number" or (inQueue[id] and not first) then return end
  inQueue[id] = true
  if first then
    loadHead = loadHead - 1
    loadQueue[loadHead] = id
  else
    loadTail = loadTail + 1
    loadQueue[loadTail] = id
  end
  if not loadTicking then
    loadTicking = true
    C_Timer.After(math.max(0, loadNext - GetTime()), LoadTick)
  end
end

-- Items still waiting for their turn.
function WA.ItemsQueued() return loadTail - loadHead + 1 end

-- Searches the auction house for a name, on its Buy page, as if typed in its search box (the
-- client's AuctionHouseFrame.SearchBar). false when the auction house is not open.
function WA.SearchAH(name)
  local f = AuctionHouseFrame
  local bar = f and f.SearchBar
  if not (name and name ~= "" and f and f.IsShown and f:IsShown() and bar and bar.SearchBox) then return false end
  if f.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then
    pcall(f.SetDisplayMode, f, AuctionHouseFrameDisplayMode.Buy)
  end
  bar.SearchBox:SetText(name)
  if bar.StartSearch then pcall(bar.StartSearch, bar) end
  return true
end

-- Shift + left click on an item in a Waystone window, as in the game's own windows: at the
-- auction house the item is searched there at once, elsewhere its link goes into the chat box
-- (when one is open). A shift + left click on an item is always taken (true): the row's own click
-- is skipped even when there was nowhere to put the link.
function WA.ItemClick(id, button)
  if button and button ~= "LeftButton" then return false end
  if not (IsShiftKeyDown and IsShiftKeyDown()) then return false end
  id = tonumber(id)
  if not id then return false end
  local name, link = GetItemInfo(id)
  name = name or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
  if not name then
    WA.LoadItem(id, true)
    local R = WowAssistantRecipes
    name = R and R.names and R.names[id]
  end
  if WA.SearchAH(name) then return true end
  if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
  return true
end

-- Whether a wave of item data is under way: our queue, a full scan's item loading, and a moment
-- after them. Windows hold their redraws on GET_ITEM_INFO_RECEIVED meanwhile (one at the end).
function WA.ItemWave()
  if loadTicking or GetTime() < loadUntil then return true end
  if WA.Flip and WA.Flip.Loading and WA.Flip.Loading() then return true end
  return WA.AHScan and WA.AHScan.Busy and WA.AHScan.Busy() or false
end

-- Runs fn after delay seconds, or once the wave is over if one is under way then; a call still
-- waiting is not doubled.
local waiting = {}
function WA.AfterWave(fn, delay)
  if waiting[fn] then return end
  waiting[fn] = true
  local function Try()
    if WA.ItemWave() then C_Timer.After(1, Try) return end
    waiting[fn] = nil
    fn()
  end
  C_Timer.After(delay or 0, Try)
end

---------------------------------------------------------------------------
-- character key
---------------------------------------------------------------------------
-- The Forever client can report an empty realm name. Characters are then told apart by an id
-- kept in the per-character SavedVariables, and their key becomes "Name#id".
function WA.RealmName()
  local r = GetNormalizedRealmName and GetNormalizedRealmName()
  if not r or r == "" then r = ((GetRealmName and GetRealmName()) or ""):gsub("%s", "") end
  if r == "" and UnitFullName then r = select(2, UnitFullName("player")) or "" end
  return r
end

function WA.CharKey()
  local name = UnitName("player")
  local realm = WA.RealmName()
  if realm ~= "" then return name .. "-" .. realm end
  return name .. "#" .. WA.charDB.id
end

---------------------------------------------------------------------------
-- migration from SessionBar and AzerothChronicle
---------------------------------------------------------------------------
-- The old addons' SavedVariables are only loaded while an addon that declares them is enabled.
-- Their folders are therefore replaced by small shims (same TOC SavedVariables, no code), and
-- this addon loads after them (OptionalDeps). Everything is copied, never moved: the old files
-- stay as they were, as a backup, until the shim folders are removed.
local function MigrateAccount(db)
  db.migrated = db.migrated or {}
  local m = db.migrated
  if not m.sessionBar and type(SessionBarDB) == "table" then
    db.session = Copy(SessionBarDB)
    m.sessionBar = time()
  end
  if not m.chronicle and type(AzerothChronicleDB) == "table" then
    local old = Copy(AzerothChronicleDB)
    local cur = db.chronicle or {}
    -- Keep anything already recorded by this addon; the old data fills the rest.
    old.chars = old.chars or {}
    for k, v in pairs(cur.chars or {}) do old.chars[k] = v end
    old.guild = old.guild or {}
    for g, weeks in pairs(cur.guild or {}) do
      old.guild[g] = old.guild[g] or {}
      for wk, members in pairs(weeks) do
        old.guild[g][wk] = old.guild[g][wk] or {}
        for name, e in pairs(members) do old.guild[g][wk][name] = e end
      end
    end
    if cur.share ~= nil then old.share = cur.share end
    db.chronicle = old
    m.chronicle = time()
  end
end

local function MigrateCharacter(c)
  c.migrated = c.migrated or {}
  local m = c.migrated
  if not m.sessionBar and type(SessionBarCharDB) == "table" then
    c.session = Copy(SessionBarCharDB)
    m.sessionBar = time()
  end
  if not m.chronicle and type(AzerothChronicleCharDB) == "table" then
    -- The id keeps "Name#id" keys stable, so it must be the one the old addon used.
    if AzerothChronicleCharDB.id then c.id = AzerothChronicleCharDB.id end
    m.chronicle = time()
  end
end

-- Versions before 7 stored the exporter data under the first name only, so same-name
-- characters on other realms shared it. The first character that plausibly continues the old
-- record (same class, level not lower and at most one higher) takes it over; its old key is kept
-- in formerKeys. Otherwise the record stays where it is, and readers treat a key without "-" or
-- "#" as such a legacy record.
local function AdoptLegacyChar(db, key)
  local name = UnitName("player")
  local c = db.chars[name]
  if not c or name == key or db.chars[key] then return end
  local class = select(2, UnitClass("player"))
  local level = UnitLevel("player")
  if c.class ~= class or not c.level or level < c.level or level > c.level + 1 then return end
  c.formerKeys = c.formerKeys or {}
  table.insert(c.formerKeys, name)
  db.chars[key] = c
  db.chars[name] = nil
end

---------------------------------------------------------------------------
-- load and login
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" then
    if name ~= ADDON_NAME then return end
    WowAssistantDB = WowAssistantDB or {}
    WowAssistantCharDB = WowAssistantCharDB or {}
    local db, c = WowAssistantDB, WowAssistantCharDB
    db.chars = db.chars or {}
    MigrateAccount(db)
    MigrateCharacter(c)
    db.session = db.session or {}
    db.chronicle = db.chronicle or {}
    c.session = c.session or {}
    c.known = c.known or {}
    if not c.id then c.id = ("%08x%04x"):format(time() % 2 ^ 32, math.random(0, 0xffff)) end
    WA.db, WA.charDB = db, c
    ApplyLanguage(db)
    for _, fn in ipairs(WA.onLoad) do
      local ok, err = pcall(fn)
      if not ok then WA.Print(L"error while loading: " .. tostring(err)) end
    end
  elseif event == "PLAYER_LOGIN" then
    local db = WA.db
    WA.key = WA.CharKey()
    AdoptLegacyChar(db, WA.key)
    db.version = WA.DB_VERSION
    db.last = WA.key
    for _, fn in ipairs(WA.onLogin) do
      local ok, err = pcall(fn)
      if not ok then WA.Print(L"error at login: " .. tostring(err)) end
    end
  end
end)

---------------------------------------------------------------------------
-- /wa
---------------------------------------------------------------------------
function WA.Command(name, fn, help)
  WA.commands[name] = fn
  if help then WA.help[#WA.help + 1] = help end
end

local function Dispatch(msg)
  msg = strtrim(msg or "")
  local cmd, rest = msg:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  local fn = WA.commands[cmd]
  if fn then return fn(rest, msg) end
  if cmd == "help" or cmd == "?" then
    for _, line in ipairs(WA.help) do WA.Print(line) end
    return
  end
  -- Anything else goes to the default handler (the exporter's status and scans).
  if WA.commands[""] then return WA.commands[""](msg, msg) end
end
WA.Dispatch = Dispatch

WA.Command("lang", function(rest)
  rest = (rest or ""):lower()
  if rest == "hu" or rest == "magyar" or rest == "hungarian" then WA.SetLanguage("hu")
  elseif rest == "en" or rest == "angol" or rest == "english" then WA.SetLanguage("en")
  else WA.SetLanguage(WA.lang == "hu" and "en" or "hu") end
end, "/wa lang en | hu – the addon's language (English; the Hungarian translation is partial)")

SLASH_WOWASSISTANT1 = "/wa"
SLASH_WOWASSISTANT2 = "/waystone"
SLASH_WOWASSISTANT3 = "/wowassistant"
SlashCmdList.WOWASSISTANT = Dispatch

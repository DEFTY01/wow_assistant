-- WoW Assistant exporter: gold, bags, bank, skills, spells, trainer, XP samples, auction scans.
-- Addons cannot talk to the network: everything is written to SavedVariables, which the
-- game saves on logout or /reload. The uploader script then sends that file to the web app,
-- and the in-game windows (UI.lua) read the same tables live.

local _, WA = ...
local GetItemInfo, GetItemInfoInstant = WA.GetItemInfo, WA.GetItemInfoInstant
local L = WA.L
local frame = CreateFrame("Frame")
local char -- this character's table: WowAssistantDB.chars[WA.key]
local bankOpen = false

local Print = WA.Print

-- Important progress also goes to the middle of the screen, where it cannot be missed.
local function Announce(msg)
  Print(msg)
  if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage("Waystone: " .. WA.Fix(msg), 1, 0.82, 0.25) end
end

-- Run one scan; a failure is stored for the web app instead of breaking the others.
local function Safe(name, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok and char then
    char.errors = char.errors or {}
    char.errors[name] = tostring(err)
  end
  return ok
end

-- ------------------------------------------------------------------ inventory

-- Container API moved into C_Container in newer clients; support both.
local function NumSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then
    return C_Container.GetContainerNumSlots(bag) or 0
  end
  return GetContainerNumSlots(bag) or 0  -- fallback
end

local function SlotItem(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if info then return info.itemID, info.stackCount end
    return nil
  end
  local _, count, _, _, _, _, _, _, _, itemID = GetContainerItemInfo(bag, slot)  -- fallback
  return itemID, count
end

-- Sum item counts over a list of bag IDs: { [itemID] = count }.
local function ScanBags(bags)
  local items = {}
  for _, bag in ipairs(bags) do
    for slot = 1, NumSlots(bag) do
      local id, count = SlotItem(bag, slot)
      if id then items[id] = (items[id] or 0) + (count or 1) end
    end
  end
  return items
end

local function ScanInventory()
  local bags = { 0, 1, 2, 3, 4 }
  -- the reagent bag (retail engine) holds items too
  local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if type(reagent) == "number" and reagent > 4 then bags[#bags + 1] = reagent end
  char.bags = ScanBags(bags)
  char.bagsAt = time()
end

local function ScanBank()
  local bags = { BANK_CONTAINER or -1 }
  -- bank bags come after every bag the character wears (the reagent bag included)
  local last = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
  local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if type(reagent) == "number" and reagent > last then last = reagent end
  local first = last + 1
  for bag = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do bags[#bags + 1] = bag end
  char.bank = ScanBags(bags)
  char.bankAt = time()
end

local function ScanMoney()
  char.money = GetMoney()
  char.level = UnitLevel("player")
  char.at = time()
end

-- ------------------------------------------------------------------ skills, spells, trainer

-- Skill lines include weapon skills, professions and defense (Classic-style API).
local function ScanSkills()
  if not GetNumSkillLines then return end
  local skills = {}
  for i = 1, GetNumSkillLines() do
    local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
    if name and not isHeader then skills[name] = { rank = rank, max = maxRank } end
  end
  char.skills = skills
end

-- Your professions as the client gives them (Game.lua G.MyProfessions: the skill line API, else the
-- profession API): skill, cap and the ranks the spellbook names. Saved so the numbers can be checked.
local function ScanProfessions()
  local G = WA.Game
  if not (G and G.MyProfessions) then return end
  local list = {}
  for name, p in pairs(G.MyProfessions()) do
    if type(name) == "string" then
      local ranks = {}
      for r in pairs(p.ranks or {}) do ranks[#ranks + 1] = r end
      table.sort(ranks)
      list[name] = { skill = p.skill, cap = p.cap, skillLine = p.skillLine, ranks = ranks }
    end
  end
  char.professions = list
end

local function ScanSpells()
  local spells = {}
  if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
    -- Modern spellbook API.
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    for tab = 1, C_SpellBook.GetNumSpellBookSkillLines() do
      local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
      if line then
        for i = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
          local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
          if info and info.name then
            spells[#spells + 1] = { name = info.name, rank = info.subName or "", id = info.spellID or info.actionID }
          end
        end
      end
    end
  elseif GetNumSpellTabs then
    for tab = 1, GetNumSpellTabs() do
      local _, _, offset, count = GetSpellTabInfo(tab)
      for i = offset + 1, offset + count do
        local name, sub = GetSpellBookItemName(i, BOOKTYPE_SPELL or "spell")  -- fallback
        local _, id = GetSpellBookItemInfo(i, BOOKTYPE_SPELL or "spell")  -- fallback
        if name then spells[#spells + 1] = { name = name, rank = sub or "", id = id } end
      end
    end
  else
    return
  end
  char.spells = spells
end

-- The names in this character's spellbook, to tell its trainer's list from another's.
local function KnownSpells()
  local known = {}
  for _, sp in ipairs(char.spells or {}) do if sp.name then known[sp.name] = true end end
  return known
end
-- Your class's spells from Wowhead Forever (LearnData.lua), when the addon has them.
local function ClassNames()
  local learn = WA.Game and WA.Game.ClassLearn and WA.Game.ClassLearn()
  return learn and learn.names
end

-- Reads whatever the open trainer window lists. Tick every box in the trainer's
-- "Filter" menu to export everything it can teach.
-- Only your own: a list your class's spells do not match (another class's trainer, a pet trainer)
-- is not saved, and each row carries your class. Your class trainer's list replaces the rows saved
-- before 2.38.1 and the learnable or learned rows it no longer shows (M.TrainerVerdict).
local function ScanTrainer()
  if not GetNumTrainerServices then return end
  char.trainer = char.trainer or {}
  local class = select(2, UnitClass("player"))
  local tradeskill = IsTradeskillTrainer and IsTradeskillTrainer() and true or false
  local found, list = {}, {}
  for i = 1, GetNumTrainerServices() do
    -- Classic returns (name, rank text, category); the Forever client returns (name, category, icon).
    local name, a, b = GetTrainerServiceInfo(i)
    local sub, category = a, b
    if a == "available" or a == "unavailable" or a == "used" or a == "header" then
      sub, category = "", a
    end
    local level = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i) or 0
    if name and category ~= "header" then
      local row = {
        name = name,
        rank = sub or "",
        state = category, -- available / unavailable / used
        cost = GetTrainerServiceCost(i) or 0,
        level = level,
        tradeskill = tradeskill,
        class = class,
        at = time(),
      }
      found[name .. "|" .. (sub or "") .. "|" .. level] = row
      list[#list + 1] = row
    end
  end
  if #list == 0 then return end
  if not tradeskill then
    local M = WA.Model
    local names = ClassNames()
    local verdict = M and M.TrainerVerdict(list, KnownSpells(), names) or "mine"
    -- only your class's list rejects a window: the spellbook can lag behind what you just learned
    if verdict == "foreign" and names then return end
    local kind = verdict == "mine" and "class" or "other"
    for _, row in pairs(found) do row.kind = kind end
    if kind == "class" then
      for key, t in pairs(char.trainer) do
        if not t.tradeskill and not found[key] and not (M and M.WEAPON_SKILL_NAMES[t.name or ""])
          and (not t.class or (t.kind == "class" and t.state ~= "unavailable")) then
          char.trainer[key] = nil
        end
      end
    end
  end
  for key, row in pairs(found) do char.trainer[key] = row end
end

-- Drops the saved trainer rows that are not this character's (M.ForeignTrainerKeys): another
-- class's, or a list saved before 2.38.1 that this character's spellbook does not match.
local function CleanTrainer()
  if not char.trainer or not WA.Model then return end
  local drop = WA.Model.ForeignTrainerKeys(char.trainer, KnownSpells(), select(2, UnitClass("player")), ClassNames())
  for key in pairs(drop) do char.trainer[key] = nil end
end

-- Which client APIs exist, so the web app can tell "not supported" from "not scanned".
local function ScanApi()
  local version, build, _, interface = GetBuildInfo()
  char.api = {
    version = version,
    build = build,
    interface = interface,
    skillLines = GetNumSkillLines ~= nil,
    professions = GetProfessions ~= nil and GetProfessionInfo ~= nil,
    spellTabs = GetNumSpellTabs ~= nil,
    cSpellBook = C_SpellBook ~= nil and C_SpellBook.GetNumSpellBookSkillLines ~= nil,
    trainer = GetNumTrainerServices ~= nil,
    damageMeter = C_DamageMeter ~= nil,
    loggingCombat = LoggingCombat ~= nil,
    auctionBrowse = C_AuctionHouse ~= nil and C_AuctionHouse.SendBrowseQuery ~= nil,
    auctionReplicate = C_AuctionHouse ~= nil and C_AuctionHouse.ReplicateItems ~= nil,
    auctionBuy = C_AuctionHouse ~= nil and C_AuctionHouse.PlaceBid ~= nil,
    commodityBuy = C_AuctionHouse ~= nil and C_AuctionHouse.StartCommoditiesPurchase ~= nil
      and C_AuctionHouse.ConfirmCommoditiesPurchase ~= nil,
    itemStats = (C_Item ~= nil and C_Item.GetItemStats ~= nil) or GetItemStats ~= nil,
    tooltipInfo = C_TooltipInfo ~= nil and C_TooltipInfo.GetHyperlink ~= nil,
    avgItemLevel = GetAverageItemLevel ~= nil,
    detailedItemLevel = (C_Item ~= nil and C_Item.GetDetailedItemLevelInfo ~= nil) or GetDetailedItemLevelInfo ~= nil,
  }
  -- the game's average item level (equipped, and with the best of the bags)
  local eq, all = WA.ItemLevel and WA.ItemLevel.Average()
  char.itemLevel = eq and { equipped = math.floor(eq * 10 + 0.5) / 10, best = all and math.floor(all * 10 + 0.5) / 10 or nil } or nil
end

local function ScanAll()
  Safe("money", ScanMoney)
  Safe("inventory", ScanInventory)
  Safe("skills", ScanSkills)
  Safe("professions", ScanProfessions)
  Safe("spells", ScanSpells)
  Safe("trainer", CleanTrainer)
  Safe("api", ScanApi)
end

-- ------------------------------------------------------------------ combat logging

-- The Forever client does not let addons read combat events (COMBAT_LOG_EVENT_UNFILTERED is
-- reserved for the Blizzard UI). The game can still write the full combat log to
-- Logs/WoWCombatLog*.txt, which the uploader script parses instead.
local function ApplyLogging()
  if not LoggingCombat then return end
  if WA.db.logCombat then LoggingCombat(true) end
  char.logging = LoggingCombat() and true or false
end

-- ------------------------------------------------------------------ experience tracking

-- One sample per XP change (at most one every 20 seconds): enough to compute XP per hour by zone.
local lastXpSample = 0
local function SampleXp()
  local now = time()
  char.xp = char.xp or {}
  local n = #char.xp
  local level = UnitLevel("player")
  if n > 0 and now - lastXpSample < 20 and char.xp[n][3] == level then
    char.xp[n][1], char.xp[n][2] = now, UnitXP("player")
    return
  end
  lastXpSample = now
  char.xp[n + 1] = { now, UnitXP("player"), level, UnitXPMax("player"), GetRealZoneText and GetRealZoneText() or "" }
  while #char.xp > 1500 do table.remove(char.xp, 1) end
end

-- ------------------------------------------------------------------ auction house scan

-- "/wa ah" with the auction house open: lists the weapons and armor around your level, then
-- looks each one up for its cheapest buyout and its real stats (including random suffixes,
-- which the web API cannot tell apart). Everything goes through the game's own throttle.
local ah = nil -- the running scan

-- What each class can equip: armor subclasses (0 misc, 1 cloth, 2 leather, 3 mail, 4 plate,
-- 6 shield) and weapon subclasses.
local USABLE = {
  ROGUE = { armor = { [0] = true, [1] = true, [2] = true }, weapon = { [4] = true, [7] = true, [13] = true, [15] = true, [2] = true, [3] = true, [16] = true, [18] = true } },
  -- mail from level 40; the plan checks the level, the scan keeps it for the levels ahead
  HUNTER = { armor = { [0] = true, [1] = true, [2] = true, [3] = true }, weapon = { [0] = true, [1] = true, [2] = true, [3] = true, [6] = true,
    [7] = true, [8] = true, [10] = true, [13] = true, [15] = true, [16] = true, [18] = true } },
  SHAMAN = { armor = { [0] = true, [1] = true, [2] = true, [3] = true, [6] = true },
    weapon = { [0] = true, [1] = true, [4] = true, [5] = true, [10] = true, [13] = true, [15] = true } },
  DRUID = { armor = { [0] = true, [1] = true, [2] = true }, weapon = { [4] = true, [5] = true, [10] = true, [13] = true, [15] = true } },
  WARLOCK = { armor = { [0] = true, [1] = true }, weapon = { [7] = true, [10] = true, [15] = true, [19] = true } },
  MAGE = { armor = { [0] = true, [1] = true }, weapon = { [7] = true, [10] = true, [15] = true, [19] = true } },
  PRIEST = { armor = { [0] = true, [1] = true }, weapon = { [4] = true, [10] = true, [15] = true, [19] = true } },
  PALADIN = { armor = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [6] = true }, weapon = { [0] = true, [1] = true, [4] = true,
    [5] = true, [6] = true, [7] = true, [8] = true } },
  WARRIOR = { armor = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [6] = true }, weapon = { [0] = true, [1] = true, [2] = true,
    [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true, [16] = true, [18] = true } },
}

local function Usable(classID, subID)
  local rules = USABLE[char.class]
  if not rules then return true end -- unknown class: keep everything, the web app filters
  if classID == 2 then return rules.weapon[subID] == true end
  if classID == 4 then return rules.armor[subID] == true end
  return false
end

local function Sorts(order)
  if not Enum or not Enum.AuctionHouseSortOrder or order == nil then return {} end
  return { { sortOrder = order, reverseSort = false } }
end

-- Damage range and speed are only in the tooltip text.
local function WeaponNumbers(link)
  if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
  local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
  if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
  local min, max, speed
  for _, line in ipairs(data.lines) do
    for _, text in ipairs({ line.leftText, line.rightText }) do
      if type(text) == "string" then
        local a, b = text:match("(%d+) %- (%d+)")
        if a and not min and text:find("Damage") then min, max = tonumber(a), tonumber(b) end
        local s = text:match("Speed (%d+%.%d+)")
        if s then speed = tonumber(s) end
      end
    end
  end
  if min and speed then return { min, max, speed } end
  return nil
end
WA.WeaponNumbers = WeaponNumbers

local function FinishScan(reason)
  if not ah then return end
  -- Keep the full price list of an earlier full scan: this slow scan does not collect one.
  local prev = char.ah
  char.ah = { at = time(), items = ah.items, note = reason, dbg = ah.dbg, mode = "search",
    prices = prev and prev.prices, qty = prev and prev.qty, pricesAt = prev and (prev.pricesAt or prev.at) }
  Announce(string.format(L"AH scan done: %d items%s. Save: /wa save", #ah.items, reason and (" (" .. reason .. ")") or ""))
  ah = nil
end

local function NextSearch()
  if not ah or ah.phase ~= "search" then return end
  if C_AuctionHouse.IsThrottledMessageSystemReady and not C_AuctionHouse.IsThrottledMessageSystemReady() then
    ah.waiting = true
    return
  end
  ah.waiting = nil
  ah.index = ah.index + 1
  local entry = ah.queue[ah.index]
  if not entry then return FinishScan() end
  if ah.index % 25 == 0 then Print(string.format(L"AH scan: %d / %d, %d items so far", ah.index, #ah.queue, #ah.items)) end
  ah.current = entry
  local order = Enum and Enum.AuctionHouseSortOrder and (Enum.AuctionHouseSortOrder.Buyout or Enum.AuctionHouseSortOrder.Price)
  local ok = pcall(C_AuctionHouse.SendSearchQuery, entry.key, Sorts(order), false)
  if not ok then C_Timer.After(0.15, NextSearch) end
  -- A query that never answers must not stall the scan.
  local index = ah.index
  C_Timer.After(3, function()
    if ah and ah.phase == "search" and ah.index == index and ah.current then
      ah.dbg.stalled = ah.dbg.stalled + 1
      ah.current.retried = true
      Safe("ah", ah.harvest)
    end
  end)
end

local function OnItemResults(itemKey)
  if not ah or ah.phase ~= "search" or not ah.current then return end
  local entry = ah.current
  ah.dbg.events = ah.dbg.events + 1
  if type(itemKey) == "table" and itemKey.itemID ~= entry.key.itemID then return end
  local best
  local n = C_AuctionHouse.GetNumItemSearchResults(entry.key) or 0
  -- The first event can arrive before the listings do: give it one more chance (the stall
  -- timer moves on if nothing ever comes).
  if n == 0 and not entry.retried then
    entry.retried = true
    return
  end
  for i = 1, math.min(n, 20) do
    local r = C_AuctionHouse.GetItemSearchResultInfo(entry.key, i)
    local buyout = r and tonumber(r.buyoutAmount) or 0
    if r and buyout > 0 and not r.containsOwnerItem and r.itemLink and (not best or buyout < best.buyout) then
      best = { buyout = buyout, link = r.itemLink }
    end
  end
  ah.current = nil
  if not best then ah.dbg.empty = ah.dbg.empty + 1 end
  if best then
    local name, _, quality, _, minLevel = GetItemInfo(best.link)
    local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
    local stats = getStats and getStats(best.link) or nil
    ah.items[#ah.items + 1] = {
      id = entry.key.itemID,
      suffix = entry.key.itemSuffix or 0,
      ilvl = entry.key.itemLevel or 0,
      name = name or entry.name,
      q = quality,
      req = minLevel,
      slot = entry.slot,
      cls = entry.cls,
      sub = entry.sub,
      price = best.buyout,
      count = entry.count,
      st = stats,
      dmg = entry.cls == 2 and WeaponNumbers(best.link) or nil,
    }
  end
  C_Timer.After(0.12, NextSearch)
end

local function OnBrowseResults()
  if not ah or ah.phase ~= "browse" then return end
  if C_AuctionHouse.HasFullBrowseResults and not C_AuctionHouse.HasFullBrowseResults() then
    C_AuctionHouse.RequestMoreBrowseResults()
    return
  end
  local seen = {}
  for _, r in ipairs(C_AuctionHouse.GetBrowseResults() or {}) do
    local key = r.itemKey
    local id = key and key.itemID
    local tag = id and (id .. ":" .. tostring(key.itemSuffix or 0) .. ":" .. tostring(key.itemLevel or 0))
    if id and not seen[tag] then
      seen[tag] = true
      local _, _, _, equipLoc, _, classID, subID = GetItemInfoInstant(id)
      if equipLoc and equipLoc ~= "" and Usable(classID, subID) then
        ah.queue[#ah.queue + 1] = { key = key, slot = equipLoc, cls = classID, sub = subID, count = r.totalQuantity, price = r.minPrice }
      end
    end
  end
  -- Cheapest first, and a cap so one scan stays within a few minutes.
  table.sort(ah.queue, function(a, b) return (a.price or 0) < (b.price or 0) end)
  while #ah.queue > 500 do table.remove(ah.queue) end
  ah.dbg.browse = #(C_AuctionHouse.GetBrowseResults() or {})
  ah.dbg.queued = #ah.queue
  Announce(string.format(L"AH scan: querying %d items (about %d minutes). Keep the auction house open.", #ah.queue, math.ceil(#ah.queue * 0.4 / 60)))
  ah.phase = "search"
  ah.index = 0
  ah.harvest = OnItemResults
  NextSearch()
end

local function StartSlowScan()
  if not (C_AuctionHouse and C_AuctionHouse.SendBrowseQuery and C_AuctionHouse.GetBrowseResults) then
    Print(L"This client does not support querying the auction house from an addon.")
    return
  end
  if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
    Print(L"Open the auction house, then type it again: /wa ah")
    return
  end
  local level = UnitLevel("player")
  ah = { phase = "browse", queue = {}, items = {}, index = 0, dbg = { browse = 0, queued = 0, events = 0, empty = 0, stalled = 0 } }
  local order = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price
  C_AuctionHouse.SendBrowseQuery({
    searchString = "",
    sorts = Sorts(order),
    minLevel = math.max(1, level - 8),
    maxLevel = level + 4,
    filters = {},
    itemClassFilters = { { classID = 2 }, { classID = 4 } },
  })
  Announce(L"AH scan started: requesting the offers...")
  -- If the browse never completes, say so instead of hanging silently.
  C_Timer.After(20, function()
    if ah and ah.phase == "browse" then
      if #(C_AuctionHouse.GetBrowseResults() or {}) > 0 then OnBrowseResults() else FinishScan(L"the offers did not arrive") end
    end
  end)
end

-- ------------------------------------------------------------------ full auction house scan

-- One request downloads every auction (C_AuctionHouse.ReplicateItems), then the list is read
-- locally. The server allows this once every 15 minutes. Every step works a slice of a frame
-- (WA.SliceOver: a few milliseconds, not a fixed count), so the game keeps its frame rate; items
-- the client has not loaded are asked for a few at a time (WA.LoadItem). Only the cheapest price
-- per item is kept, not every auction.
local FULL_COOLDOWN = 15 * 60
local GEAR_MAX = 1500      -- cap on gear offers stored for the web app

local function Plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end
local full = nil           -- the running full scan
-- When this visit's full list arrived (Waystone's request or another addon's: the client holds one
-- list for everyone), and whether Waystone read it. Forgotten when the auction house closes.
local listAt, listRead

-- One rule with every addon that downloads the whole auction house (Auctionator, Profession
-- Master, ...): the client holds one full list, and the server sends one every 15 minutes
-- for all of them together.
--   1. Waystone never asks while a list is here or on its way, whoever asked: it reads that list.
--   2. Every request counts, whoever sent it (C_AuctionHouse.ReplicateItems is watched), so the
--      15 minutes run from the last list that arrived.
--   3. When the auction house opens, Waystone waits AUTO_DELAY seconds before it asks, so an addon
--      that scans on opening goes first, and Waystone reads its list.
--   4. Waystone asks only once the 15 minutes have passed.
local AUTO_DELAY = 4
local FOREIGN_WAIT = 90  -- how long a list another addon asked for may take to arrive
local asking = false     -- Waystone's own request is going out (the watch skips it)
local foreignAt          -- when another addon asked for the full list; nil once it arrived
local readNext = false   -- Scan was pressed while another addon's list was on its way
local visit = 0          -- one more each time the auction house opens or closes
local function ForeignPending() return foreignAt ~= nil and time() - foreignAt < FOREIGN_WAIT end
local function AutoOn() return not (WA.db and WA.db.ahAuto == false) end

local function Now() return (GetTimePreciseSec and GetTimePreciseSec()) or GetTime() end
-- A step that raised ends the scan, in chat, so the next /wa ah can start (it waited forever before).
local function Later(fn, delay)
  C_Timer.After(delay or 0, function()
    if Safe("ah", fn) then return end
    full, listRead = nil, nil
    if WA.Flip then WA.Flip.Abort() end
    Print(L"The full AH scan stopped with an error: " .. tostring(char and char.errors and char.errors.ah))
  end)
end

-- Random suffix ("of the Tiger") is the 7th number of the item link.
local function LinkSuffix(link)
  return tonumber(link and link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)")) or 0
end

local equipCache = {}
-- Slot, class and subclass for gear this character can use, or nil.
local function Equip(itemID)
  local e = equipCache[itemID]
  if e == nil then
    local _, _, _, equipLoc, _, classID, subID = GetItemInfoInstant(itemID)
    if equipLoc and equipLoc ~= "" and Usable(classID, subID) then
      e = { equipLoc, classID, subID }
    else
      e = false
    end
    equipCache[itemID] = e
  end
  if e then return e[1], e[2], e[3] end
end

local function AddGear(id, buyout, count, slot, cls, sub, link)
  local suffix = LinkSuffix(link)
  local key = id .. ":" .. suffix
  local g = full.gear[key]
  if not g then
    g = { id = id, suffix = suffix, slot = slot, cls = cls, sub = sub, count = 0 }
    full.gear[key] = g
  end
  g.count = g.count + count
  if not g.price or buyout < g.price then g.price, g.link = buyout, link end
end

local function FinishFull()
  if not full then return end
  local f = full
  full = nil
  -- the auctions are as the list showed them when it arrived
  local at = f.listAt or time()
  local priced = 0
  for _ in pairs(f.prices) do priced = priced + 1 end
  local note = f.closed and (L"the auction house closed, partial") or nil
  char.ah = {
    at = at, mode = "full", note = note, items = f.items,
    prices = f.prices, qty = f.qty, pricesAt = at,
    -- incomplete: rows blank or without their item data in the first pass; blank: still so at the end
    dbg = { auctions = f.n, read = f.i, priced = priced, gear = #f.items, unresolved = f.unresolved or 0, blank = f.blanks or 0,
      incomplete = f.incomplete or 0,
      seconds = math.floor(Now() - f.t0 + 0.5),
      -- the reading alone (the first pass over the list) and the frames it took
      readSeconds = f.readSec and math.floor(f.readSec * 10 + 0.5) / 10 or nil, frames = f.frames },
  }
  -- after the prices: Craft & sell computes again here and shows the products' AH price too
  if WowAssistantVC and f.flat then WowAssistantVC.SetBooks(f.flat, at, true) end
  Announce(string.format(L"Full AH scan done in %d s: %d auctions, %d item prices, %d gear items%s. Save: /wa save",
    char.ah.dbg.seconds, f.i, priced, #f.items, note and (" (" .. note .. ")") or ""))
  -- AH → vendor last: an error there cannot cost the prices above, and it is said in chat
  if WA.Flip then
    local ok, err = pcall(WA.Flip.Finish, at, f.closed or (f.blanks or 0) > 0)
    if not ok then
      char.errors = char.errors or {}
      char.errors.flip = tostring(err)
      Print(L"AH » vendor stopped with an error: " .. tostring(err))
    end
  end
end

-- The reagents' order books for vendor crafting: every price once with its units, cheapest
-- first (VendorCraft's flat { unit, units, 0, ... }), a slice of every frame.
local function BookStep()
  if not full then return end
  local ids, books, flat = full.bookIds, full.books, full.flat
  local t0, done = WA.SliceStart(), 0
  while full.bi <= #ids and not WA.SliceOver(t0, done) do
    local id = ids[full.bi]
    local units, prices = books[id], {}
    for unit in pairs(units) do prices[#prices + 1] = unit end
    table.sort(prices)
    local book = {}
    for k, unit in ipairs(prices) do book[3 * k - 2], book[3 * k - 1], book[3 * k] = unit, units[unit], 0 end
    flat[id] = book
    full.bi, done = full.bi + 1, done + #prices
  end
  if full.bi <= #ids then Later(BookStep) else FinishFull() end
end

local function StartBooks()
  local ids = {}
  for id in pairs(full.books) do ids[#ids + 1] = id end
  full.bookIds, full.bi, full.flat, full.phase = ids, 1, {}, "books"
  BookStep()
end

-- Stats of the gear offers (from the item link, no auction house traffic).
local function DetailStep()
  if not full then return end
  local list = full.gearList
  local level = full.level
  local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats
  local t0, done = WA.SliceStart(), 0
  local i = full.di
  while i < #list and not WA.SliceOver(t0, done) do
    i, done = i + 1, done + 1
    local g = list[i]
    local name, _, quality, ilvl, minLevel = GetItemInfo(g.link)
    if name and (minLevel or 0) >= level - 8 and (minLevel or 0) <= level + 4 then
      full.items[#full.items + 1] = {
        id = g.id, suffix = g.suffix, ilvl = ilvl or 0, name = name, q = quality, req = minLevel,
        slot = g.slot, cls = g.cls, sub = g.sub, price = g.price, count = g.count,
        st = getStats and getStats(g.link) or nil,
        dmg = g.cls == 2 and WeaponNumbers(g.link) or nil,
      }
    end
  end
  full.di = i
  if i < #list then Later(DetailStep) else StartBooks() end
end

-- The detail step starts once the gear items asked for below arrived (10 s at most). They went
-- to the front of the queue: the merchant prices AH -> vendor asked for meanwhile do not hold
-- them up. A client that cannot tell whether an item is loaded waits for the whole queue.
local function WaitDetails(tries)
  if not full then return end
  tries = tries or 0
  if tries < 20 then
    local missing, unknown = false, false
    for _, g in ipairs(full.gearList) do
      local cached = WA.ItemCached(g.id)
      if cached == false then missing = true break end
      if cached == nil then unknown = true end
    end
    if missing or (unknown and WA.ItemsQueued() > 0) then
      Later(function() WaitDetails(tries + 1) end, 0.5)
      return
    end
  end
  DetailStep()
end

local function StartDetails()
  local list = {}
  for _, g in pairs(full.gear) do list[#list + 1] = g end
  table.sort(list, function(a, b) return a.price < b.price end)
  while #list > GEAR_MAX do table.remove(list) end
  local asked = 0
  for _, g in ipairs(list) do
    if WA.ItemCached(g.id) ~= true then WA.LoadItem(g.id, true) asked = asked + 1 end
  end
  full.gearList, full.di, full.phase = list, 0, "detail"
  Print(string.format(L"AH: reading the data of %d gear items...", #list))
  Later(WaitDetails, asked > 0 and 1 or 0) -- a moment for the item data requested above
end

-- Gear auctions whose link was not loaded yet: ask the client for the item data and retry, a
-- slice of every frame.
local function ResolvePending(tries, k, still)
  if not full then return end
  k, still = k or 1, still or {}
  local list = full.pending
  if not full.closed then
    local t0, done = WA.SliceStart(), 0
    while k <= #list and not WA.SliceOver(t0, done) do
      local rec = list[k]
      k, done = k + 1, done + 1
      local link = Plain(C_AuctionHouse.GetReplicateItemLink(rec.idx))
      if type(link) == "string" then
        AddGear(rec.id, rec.buyout, rec.count, rec.slot, rec.cls, rec.sub, link)
      else
        still[#still + 1] = rec
      end
    end
    if k <= #list then
      Later(function() ResolvePending(tries, k, still) end)
      return
    end
  end
  full.pending = still
  if #still > 0 and tries < 3 and not full.closed then
    for _, rec in ipairs(still) do WA.LoadItem(rec.id) end
    Later(function() ResolvePending(tries + 1) end, 3)
    return
  end
  full.unresolved = #still
  StartDetails()
end

-- One auction of the downloaded list; false when its row is still blank or incomplete (the client
-- fills such rows in later). A row whose item the client has not loaded yet (hasAllInfo false)
-- is not read: its count is not the auction's, and a whole stack's buyout divided by 1 went in as
-- the unit price (Elixir of Firepower: 699 copper instead of 35). It is read again once the item
-- has loaded, as Auctionator does.
local function ReadAuction(i)
  local AH = C_AuctionHouse
  local _, _, count, _, _, reqLevel, _, _, _, buyout, _, _, _, owner, _, _, itemID, hasAll = AH.GetReplicateItemInfo(i)
  itemID, buyout, count, reqLevel, owner = Plain(itemID), Plain(buyout), Plain(count), Plain(reqLevel), Plain(owner)
  if type(itemID) ~= "number" then return false end
  if Plain(hasAll) == false then
    WA.LoadItem(itemID)
    return false
  end
  if type(buyout) ~= "number" or buyout <= 0 then return true end -- bid only
  -- The AH → vendor list (Flip.lua) gets every auction; it tells whether the auction is yours,
  -- and hands back its link when it read it. Your own auctions cannot be bought: they are left
  -- out of the prices you could pay.
  local mine, link = false, nil
  if WA.Flip then mine, link = WA.Flip.Add(itemID, buyout, count, owner, i, hasAll) end
  if mine then return true end
  count = (type(count) == "number" and count > 0) and count or 1
  local unit = math.floor(buyout / count)
  local p = full.prices[itemID]
  if not p or unit < p then full.prices[itemID] = unit end
  full.qty[itemID] = (full.qty[itemID] or 0) + count
  -- Every listing of a crafting reagent, for the vendor-craft calculator (VendorCraft.lua):
  -- units per unit price (sorted into a book at the end). Reagents stack, so they are
  -- commodities and can be bought in any amount.
  if WowAssistantVC and WowAssistantVC.reagents[itemID] then
    local b = full.books[itemID]
    if not b then b = {} full.books[itemID] = b end
    local each = buyout / count
    b[each] = (b[each] or 0) + count
  end
  local level = full.level
  local slot, cls, sub = Equip(itemID)
  if slot and (type(reqLevel) ~= "number" or reqLevel == 0 or (reqLevel >= level - 8 and reqLevel <= level + 4)) then
    if link == nil and hasAll then link = Plain(AH.GetReplicateItemLink(i)) end
    if type(link) == "string" then
      AddGear(itemID, buyout, count, slot, cls, sub, link)
    else
      full.pending[#full.pending + 1] = { id = itemID, buyout = buyout, count = count, slot = slot, cls = cls, sub = sub, idx = i }
    end
  end
  return true
end

-- Rows that were blank or incomplete in the first pass, read again while the list is still there
-- (a slice of every frame), every BLANK_WAIT seconds: for as long as rows keep coming in (their
-- items load at a few hundred a second), until BLANK_STALLS rounds brought none, BLANK_MAX at most.
local BLANK_WAIT, BLANK_STALLS, BLANK_MAX = 2, 3, 90
local function BlankPass(tries, k, still)
  if not full then return end
  k, still = k or 1, still or {}
  local list = full.blank
  if tries == 0 and k == 1 then
    full.incomplete = #list
    if #list > 0 then Print(string.format(L"AH: %d auctions wait for their item data, keep the auction house open...", #list)) end
  end
  if not full.closed then
    local t0, done = WA.SliceStart(), 0
    while k <= #list and not WA.SliceOver(t0, done) do
      local i = list[k]
      k, done = k + 1, done + 1
      if not ReadAuction(i) then still[#still + 1] = i end
    end
    if k <= #list then
      Later(function() BlankPass(tries, k, still) end)
      return
    end
  end
  full.stalls = (#still < #list) and 0 or (full.stalls or 0) + 1
  full.blank = still
  if #still > 0 and tries < BLANK_MAX and full.stalls < BLANK_STALLS and not full.closed then
    Later(function() BlankPass(tries + 1) end, BLANK_WAIT)
    return
  end
  full.blanks = #still
  full.phase = "pending"
  ResolvePending(0)
end

-- Read the downloaded list, a slice of every frame. Replicate indices start at 0.
local function ScanStep()
  if not full then return end
  local AH = C_AuctionHouse
  -- the list can still grow after its first event
  local now = not full.closed and Plain(AH.GetNumReplicateItems()) or 0
  if type(now) == "number" and now > full.n then full.n = now end
  local i, n = full.i, full.closed and full.i or full.n
  local t0, done = WA.SliceStart(), 0
  while i < n and not WA.SliceOver(t0, done) do
    if not ReadAuction(i) then full.blank[#full.blank + 1] = i end
    i, done = i + 1, done + 1
  end
  full.frames = (full.frames or 0) + 1
  local before = full.i
  full.i = i
  if i < full.n and not full.closed then
    if math.floor(i / 40000) > math.floor(before / 40000) then
      Print(string.format(L"AH: %d / %d auctions processed", i, full.n))
    end
    Later(ScanStep)
  else
    full.readSec = Now() - (full.readT0 or full.t0)
    BlankPass(0)
  end
end

-- The list arrives in parts: the scan starts once its size held still for a second (10 s at most).
local function Settle(last, still)
  if not full or full.phase ~= "settle" then return end
  local n = Plain(C_AuctionHouse.GetNumReplicateItems()) or 0
  if full.closed then return end
  still = (n == last and n > 0) and still + 1 or 0
  if still < 2 and Now() - full.settleT < 10 then
    Later(function() Settle(n, still) end, 0.5)
    return
  end
  full.phase, full.n, full.readT0 = "scan", n, Now()
  Announce(string.format(L"AH: %d auctions arrived (%d s), processing...", n, math.floor(Now() - full.t0 + 0.5)))
  ScanStep()
end

local function NewFull()
  full = { phase = "wait", level = UnitLevel("player"), prices = {}, qty = {}, gear = {}, pending = {}, items = {}, books = {},
    blank = {}, i = 0, n = 0, t0 = Now() }
  if WA.Flip then WA.Flip.Begin() end
end

-- The full list is in the client already (asked for earlier this visit, maybe by another addon):
-- it is read without a new request.
local function ReadList(foreign)
  NewFull()
  full.listAt, listRead = listAt, true
  full.phase, full.settleT = "settle", Now()
  Print(foreign and L"AH: another addon downloaded every auction; Waystone reads that list too..."
    or L"AH: the full list is here already, reading it...")
  Settle(Plain(C_AuctionHouse.GetNumReplicateItems()) or 0, 0)
end

local function OnReplicateList()
  local n = Plain(C_AuctionHouse.GetNumReplicateItems()) or 0
  if type(n) ~= "number" or n == 0 then return end
  local mine = full and full.phase == "wait"
  foreignAt = nil
  if not listAt then
    listAt = time()
    -- the server's 15 minutes run from this list, whoever asked for it
    if not mine then WA.db.lastFullScan = math.max(WA.db.lastFullScan or 0, listAt) end
  end
  if mine then
    full.listAt, listRead = listAt, true
    full.phase, full.settleT = "settle", Now()
    Settle(n, 0)
  elseif not full and not ah and not listRead and AuctionHouseFrame and AuctionHouseFrame:IsShown()
    and (AutoOn() or readNext) then
    -- another addon's list: read on its own only with the scan on opening on (or after Scan)
    readNext = false
    ReadList(true)
  end
end

-- quiet: the scan on opening, which says nothing when it may not ask (the button shows why).
local function StartFullScan(quiet)
  if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then
    if not quiet then Print(L"Open the auction house, then type it again: /wa ah") end
    return
  end
  if full or ah then
    if not quiet then Print(L"A scan is already running.") end
    return
  end
  local have = Plain(C_AuctionHouse.GetNumReplicateItems and C_AuctionHouse.GetNumReplicateItems()) or 0
  if listAt and time() - listAt < FULL_COOLDOWN and type(have) == "number" and have > 0 then
    if quiet and listRead then return end
    return ReadList(false)
  end
  if ForeignPending() then
    readNext = true
    if not quiet then Print(L"Another addon is downloading every auction now; Waystone reads that list when it arrives.") end
    return
  end
  local wait = FULL_COOLDOWN - (time() - (WA.db.lastFullScan or 0))
  if wait > 0 then
    if not quiet then
      Print(string.format(L"A full scan is allowed once every 15 minutes (for every addon together): %d more minutes.", math.ceil(wait / 60)))
    end
    return
  end
  local before = { listAt, listRead, WA.db.lastFullScan }
  NewFull()
  listAt, listRead = nil, nil
  WA.db.lastFullScan = time()
  asking = true
  local ok, err = pcall(C_AuctionHouse.ReplicateItems)
  asking = false
  if not ok then
    -- the request did not go out: no scan waits for a list, and the 15 minutes did not start
    full = nil
    if WA.Flip then WA.Flip.Abort() end
    listAt, listRead, WA.db.lastFullScan = before[1], before[2], before[3]
    error(err, 0)
  end
  Announce(L"Full AH scan: downloading every auction... Keep the auction house open.")
  -- The server sends nothing while the 15-minute cooldown runs (also after a scan by another addon).
  C_Timer.After(90, function()
    if full and full.phase == "wait" then
      full = nil
      if WA.Flip then WA.Flip.Abort() end
      Announce(L"The full list did not arrive: the server allows one every 15 minutes, for every addon together (an addon that scans when the auction house opens uses it up). Try again later.")
    end
  end)
end

-- Where the scan stands, for the AH → vendor window: phase ("wait", "settle", "scan", "pending",
-- "detail", "books", "slow" or nil), auctions read and listed, seconds running, seconds until the server
-- allows the next full scan, and when an unread full list arrived (nil when there is none).
WA.AHScan = {}
-- Whether a full scan is reading or loading what it read (not while it waits for the list).
function WA.AHScan.Busy() return full ~= nil and full.phase ~= "wait" end

function WA.AHScan.State()
  local s = { left = math.max(0, FULL_COOLDOWN - (time() - ((WA.db and WA.db.lastFullScan) or 0))) }
  if full then
    s.phase, s.i, s.n, s.t = full.phase, full.i, full.n, math.floor(Now() - full.t0)
  elseif ah then
    s.phase, s.i, s.n = "slow", ah.index or 0, #(ah.queue or {})
  elseif listAt and not listRead and time() - listAt < FULL_COOLDOWN and C_AuctionHouse and C_AuctionHouse.GetNumReplicateItems then
    local have = Plain(C_AuctionHouse.GetNumReplicateItems()) or 0
    if type(have) == "number" and have > 0 then s.ready = listAt end
  end
  return s
end

-- Another addon asked for the full list: it is on its way, and the one here (if any) goes. Within
-- the 15 minutes after the last list the server refuses it and sends nothing, so the list here
-- stays readable (an addon's scan button pressed again must not hide it).
-- Profession Master and DaylightUI_AuctionHouse call C_AuctionHouse.ReplicateItems through the
-- table, so the hook sees them; an addon that kept the function in a local before Waystone
-- loaded is not seen (Waystone then asks too, and reads the one list that comes).
local function OnForeignRequest()
  if asking then return end
  if time() - (WA.db and WA.db.lastFullScan or 0) < FULL_COOLDOWN then return end
  foreignAt = time()
  if not full then listAt, listRead = nil, nil end
end
if hooksecurefunc and C_AuctionHouse and C_AuctionHouse.ReplicateItems then
  hooksecurefunc(C_AuctionHouse, "ReplicateItems", function() Safe("ah", OnForeignRequest) end)
end

-- The scan on opening (rule 3 above): once the other addons had their turn.
local function AutoScan(token)
  if token ~= visit or not AutoOn() or full or ah then return end
  if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return end
  if ForeignPending() then return end -- its list is read when it arrives
  if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems and C_AuctionHouse.GetReplicateItemInfo) then return end
  StartFullScan(true)
end

-- Whether Waystone scans when the auction house opens (on unless turned off).
function WA.AHScan.Auto() return AutoOn() end
function WA.AHScan.SetAuto(on)
  WA.db.ahAuto = on and true or false
  if on and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
    visit = visit + 1
    local token = visit
    C_Timer.After(0, function() Safe("ah", AutoScan, token) end)
  end
end
-- Another addon's list is on its way (Waystone waits for it).
function WA.AHScan.Foreign() return ForeignPending() end

local function OnAuctionOpened()
  visit = visit + 1
  local token = visit
  C_Timer.After(AUTO_DELAY, function() Safe("ah", AutoScan, token) end)
end

local function OnAuctionClosed()
  listAt, listRead = nil, nil
  visit, readNext = visit + 1, false
  if full then
    if full.phase == "wait" or full.phase == "settle" then
      full = nil
      if WA.Flip then WA.Flip.Abort() end
      Print(L"Full AH scan interrupted: you closed the auction house.")
    else
      full.closed = true -- the downloaded list is gone; finish with what was read
    end
  end
  if ah then FinishScan(L"the auction house closed, partial") end
end

-- Full scan when the client supports it, otherwise the item-by-item search.
local function StartScan(mode)
  if full or ah then Print(L"An AH scan is already running, wait until it finishes.") return end
  if mode ~= "slow" and C_AuctionHouse and C_AuctionHouse.ReplicateItems and C_AuctionHouse.GetReplicateItemInfo then
    return StartFullScan()
  end
  return StartSlowScan()
end

-- ------------------------------------------------------------------ events

WA.onLogin[#WA.onLogin + 1] = function()
  local db = WA.db
  db.chars[WA.key] = db.chars[WA.key] or {}
  char = db.chars[WA.key]
  -- The record belongs to the class the client reports, not to a name: one saved by another class
  -- (characters of the same name once shared a record) is not this character's, so nothing in it
  -- is kept.
  local class = select(2, UnitClass("player"))
  if char.class and char.class ~= class then
    for k in pairs(char) do char[k] = nil end
  end
  WA.char = char
  char.key = WA.key
  char.name = UnitName("player")
  char.realm = WA.RealmName()
  char.id = WA.charDB.id
  char.class = class
  char.errors = nil
end

frame:SetScript("OnEvent", function(_, event, ...)
  if not char then
    return
  elseif event == "PLAYER_ENTERING_WORLD" then
    ScanAll()
    Safe("logging", ApplyLogging)
    Safe("xp", SampleXp)
  elseif event == "PLAYER_MONEY" then
    Safe("money", ScanMoney)
  elseif event == "BAG_UPDATE_DELAYED" then
    Safe("inventory", ScanInventory)
  elseif event == "BANKFRAME_OPENED" then
    bankOpen = true
    Safe("bank", ScanBank)
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen = false
  elseif event == "PLAYERBANKSLOTS_CHANGED" then
    -- Away from the banker the bank reads as almost empty; only trust a scan while it is open.
    if bankOpen then Safe("bank", ScanBank) end
  elseif event == "SKILL_LINES_CHANGED" or event == "PLAYER_LEVEL_UP" then
    Safe("money", ScanMoney)
    Safe("skills", ScanSkills)
    Safe("professions", ScanProfessions)
  elseif event == "SPELLS_CHANGED" then
    Safe("spells", ScanSpells)
    Safe("professions", ScanProfessions)
    Safe("trainer", CleanTrainer)
  elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
    Safe("trainer", ScanTrainer)
  elseif event == "PLAYER_XP_UPDATE" then
    Safe("xp", SampleXp)
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
    Safe("ah", OnBrowseResults)
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_ADDED" then
    Safe("ah", OnItemResults, ...)
  elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then
    if ah and ah.waiting then Safe("ah", NextSearch) end
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
    Safe("ah", OnReplicateList)
  elseif event == "AUCTION_HOUSE_CLOSED" then
    Safe("ah", OnAuctionClosed)
  elseif event == "AUCTION_HOUSE_SHOW" then
    Safe("ah", OnAuctionOpened)
  end
  -- Nothing is scanned on PLAYER_LOGOUT: at that point the Forever client already reports
  -- zero gold and empty bags, which would overwrite the good data.
end)

for _, event in ipairs({
  "PLAYER_ENTERING_WORLD", "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
  "PLAYERBANKSLOTS_CHANGED", "SKILL_LINES_CHANGED", "PLAYER_LEVEL_UP", "SPELLS_CHANGED",
  "TRAINER_SHOW", "TRAINER_UPDATE", "PLAYER_XP_UPDATE", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
  "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "ITEM_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_ADDED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY",
  "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE", "AUCTION_HOUSE_SHOW",
}) do
  pcall(frame.RegisterEvent, frame, event) -- an event unknown to this client must not break the rest
end

-- /wa status (and /wa ah, /wa log, /wa save): the exporter's own commands.
local function Status(msg)
  if not char then return end
  msg = (msg or ""):lower()
  ScanAll()
  if msg == "ah" or msg == "ah slow" then
    char.errors = char.errors or {}
    char.errors.ah = nil
    Safe("ah", StartScan, msg == "ah slow" and "slow" or nil)
    if char.errors and char.errors.ah then Print(L"error (ah): " .. char.errors.ah) end
    return
  end
  if msg == "log" then
    WA.db.logCombat = not WA.db.logCombat
    if LoggingCombat then LoggingCombat(WA.db.logCombat and true or false) end
    Print(WA.db.logCombat and (L"combat log ON (starts by itself on every login).") or (L"combat log off."))
    return
  end
  if msg == "save" then
    ReloadUI() -- the only way to write SavedVariables without logging out
    return
  end
  local bagCount, trainerCount, errCount = 0, 0, 0
  for _ in pairs(char.bags or {}) do bagCount = bagCount + 1 end
  for _ in pairs(char.trainer or {}) do trainerCount = trainerCount + 1 end
  for _ in pairs(char.errors or {}) do errCount = errCount + 1 end
  Print(string.format(L"%s, %d kinds of items in your bags, %d trainer skills, combat log: %s, bank: %s.",
    GetCoinText and GetCoinText(char.money or 0) or tostring(char.money),
    bagCount, trainerCount, (LoggingCombat and LoggingCombat()) and (L"running") or "all (/wa log)", char.bankAt and (L"read") or (L"not yet")))
  if errCount > 0 then
    for name, err in pairs(char.errors) do Print(L"error (" .. name .. "): " .. err) end
  end
  Print(L"Auction house: /wa ah (full scan, every 15 minutes), /wa ah slow (item by item). Save: /wa save. Every command: /wa help")
end
WA.Status = Status
WA.Command("status", function() Status("") end, L"/wa status – gold, bags, trainer, combat log state")
-- "lassu" is the old (Hungarian) spelling of "slow", still accepted
WA.Command("ah", function(rest)
  rest = (rest or ""):lower()
  local auto = rest:match("^auto%s*(%a*)$")
  if auto then
    local on = auto == "on" or auto == "be" or (auto ~= "off" and auto ~= "ki" and not AutoOn())
    WA.AHScan.SetAuto(on)
    Print(on and L"Scan when the auction house opens: on." or L"Scan when the auction house opens: off. The \"Scan the AH\" button on the auction house starts one.")
    if WA.AHScan.Changed then WA.AHScan.Changed() end
    return
  end
  local tip = rest:match("^tooltip%s*(%a*)$")
  if tip then
    local on = tip == "on" or tip == "be" or (tip ~= "off" and tip ~= "ki" and WA.db.ahTooltip == false)
    WA.db.ahTooltip = on
    Print(on and L"Auction house prices in item tooltips: on." or L"Auction house prices in item tooltips: off.")
    return
  end
  Status((rest == "slow" or rest == "lassu") and "ah slow" or "ah")
end, L"/wa ah [slow] – auction house scan (full or item by item)")
WA.help[#WA.help + 1] = L"/wa ah auto on | off – scan when the auction house opens"
WA.help[#WA.help + 1] = L"/wa ah tooltip on | off – auction house prices in item tooltips"
WA.Command("log", function() Status("log") end, L"/wa log – combat log on/off")
WA.Command("save", function() Status("save") end, L"/wa save – save (/reload)")
-- Plain /wa: the main window once UI.lua is loaded, else the status line.
WA.Command("", function(msg) if WA.ToggleMain then WA.ToggleMain() else Status(msg) end end)

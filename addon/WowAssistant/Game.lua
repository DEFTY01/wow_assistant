-- WoW Assistant: what the game client knows, in the shape the engines (Model, Routes, Plan,
-- Combat) take. The web app gets the same facts from the Blizzard API and the uploads; here they
-- are read live, so the windows are up to date without /reload.

local _, WA = ...
local GetItemInfo, GetItemInfoInstant = WA.GetItemInfo, WA.GetItemInfoInstant
local L = WA.L
local G = {}
WA.Game = G
local M = WA.Model

local QUALITY = { [0] = "POOR", "COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY" }
local SCAN_FRESH = 12 * 3600 -- the web app uses in-game scans younger than 12 hours

local function R() return WowAssistantRecipes end

---------------------------------------------------------------------------
-- items
---------------------------------------------------------------------------
local requested = {}
local function Request(id)
  if not requested[id] then
    requested[id] = true
    WA.LoadItem(id) -- in its turn: a page can meet hundreds of items
  end
end

function G.ItemName(id)
  local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or GetItemInfo(id)
  if not name then Request(id) end
  return name or (R() and R().names[id]) or ("Item #" .. id)
end

-- Vendor price of one piece: the client's own value when the item is loaded.
function G.SellPrice(id)
  local sell = select(11, GetItemInfo(id))
  if sell then return sell end
  Request(id)
  return R() and R().sell[id] or 0
end

local getStats = (C_Item and C_Item.GetItemStats) or GetItemStats

-- A piece of gear as the plan sees it (GearItem), or nil when it is not loaded yet or not gear.
local gearCache = {}
function G.GearItem(idOrLink)
  local cached = gearCache[idOrLink]
  if cached ~= nil then return cached or nil end
  local name, link, quality, ilvl, minLevel, _, _, _, equipLoc, _, _, classID, subID = GetItemInfo(idOrLink)
  if not name then
    if type(idOrLink) == "number" then Request(idOrLink) end
    return nil
  end
  local item = false
  if equipLoc and equipLoc ~= "" and (classID == 2 or classID == 4) then
    local st = getStats and getStats(link) or nil
    local dmg = classID == 2 and WA.WeaponNumbers and WA.WeaponNumbers(link) or nil
    item = {
      itemId = tonumber(link:match("item:(%d+)")) or idOrLink, name = name, slot = equipLoc:gsub("^INVTYPE_", ""),
      itemClass = classID, subclass = subID, reqLevel = minLevel or 0, itemLevel = ilvl or 0,
      quality = QUALITY[quality or 1] or "COMMON", stats = M.GameStats(st, dmg),
    }
    if not M.Usable(G.Class(), item) then
      item = false
    else
      local locked = G.ClassLocked(link)
      -- the tooltip is not loaded yet: not kept, asked again next time (a class-locked item must
      -- not stay "usable" for the session)
      if locked == nil then return nil end
      if locked then item = false else G.WithExpertise(item.stats, link) end
    end
  end
  gearCache[idOrLink] = item
  return item or nil
end

---------------------------------------------------------------------------
-- character
---------------------------------------------------------------------------
-- Blizzard slot names (as in the web app) -> inventory slot ids.
G.SLOTS = {
  { "HEAD", 1 }, { "NECK", 2 }, { "SHOULDER", 3 }, { "BACK", 15 }, { "CHEST", 5 }, { "WRIST", 9 }, { "HANDS", 10 },
  { "WAIST", 6 }, { "LEGS", 7 }, { "FEET", 8 }, { "FINGER_1", 11 }, { "FINGER_2", 12 }, { "TRINKET_1", 13 },
  { "TRINKET_2", 14 }, { "MAIN_HAND", 16 }, { "OFF_HAND", 17 }, { "RANGED", 18 },
}

function G.Equipped()
  local equipped, order = {}, {}
  for _, s in ipairs(G.SLOTS) do
    local link = GetInventoryItemLink("player", s[2])
    if link then
      local id = tonumber(link:match("item:(%d+)"))
      local st = getStats and getStats(link) or nil
      local dmg = (s[1] == "MAIN_HAND" or s[1] == "OFF_HAND" or s[1] == "RANGED") and WA.WeaponNumbers and WA.WeaponNumbers(link) or nil
      local sub, classID, equipLoc
      do
        local _, _, _, loc, _, cls, sc = GetItemInfoInstant(link)
        sub, classID, equipLoc = sc, cls, loc
      end
      -- the enchant on it: the second field of the item link (item:id:enchant:...), 0 or empty when none
      local enchant = tonumber(link:match("item:%d+:(%d*)") or "")
      local name, _, _, ilvl = GetItemInfo(link)
      -- ilvl: lighter armor is compared with the worn piece of the right type (M.ArmorFilter)
      equipped[s[1]] = { id = id, name = name or link:match("%[(.-)%]") or ("Item #" .. tostring(id)), ilvl = ilvl,
        stats = G.WithExpertise(M.GameStats(st, dmg), link),
        link = link, sub = sub, item = { classID = classID, sub = sub, equipLoc = equipLoc },
        enchant = enchant and enchant > 0 and enchant or nil }
      order[#order + 1] = s[1]
    end
  end
  return equipped, order
end

-- The spec (WA-030, Model.lua M.Spec): the points of every talent tab from the client, the
-- talents for the proof, and the spec chosen by hand on the Harc page (WA.charDB.spec).
function G.Spec()
  local pts, any = {}, false
  local tree = WA.Talent and WA.Talent.ReadTree()
  for tab, t in ipairs(tree and tree.tabs or {}) do pts[tab], any = t.points or 0, true end
  local tal = G.Talents()
  return M.Spec(G.Class(), any and pts or nil, tal and tal.list, WA.charDB and WA.charDB.spec)
end

-- The spec's talent tab (1-3) and its points; nil before the first talent point (unless chosen by hand).
function G.MainTalentTab()
  local s = G.Spec()
  return s.tab, s.tab and (s.points[s.tab] or 0) or 0
end

-- Talent values the model uses: every talent of every tab with its rank, turned into the model's
-- numbers by Talent.lua (T.Effects: the rank's numbers from the Wowhead Forever data, and for each
-- talent whether the model counts it, or why not).
function G.Talents()
  if not WA.Talent then return { ranks = {}, status = {} } end
  -- the active talent set: Forever's trait tree or the Classic talent API (Talent.lua T.ReadTree)
  local ranks = {}
  for tab, t in ipairs(WA.Talent.ReadTree().tabs or {}) do
    for _, x in ipairs(t.talents) do ranks[#ranks + 1] = { name = x.name, tab = tab, rank = x.rank or 0, max = x.max } end
  end
  return WA.Talent.Effects(G.Class(), ranks)
end

-- Professions: the skill line API where the client has it, else the profession API.
function G.Professions()
  local byName = {}
  for id, name in pairs(R() and R().professions or {}) do byName[name] = id end
  -- each profession once: the profession API can give the same one in two of its slots
  local out, seen = {}, {}
  if GetNumSkillLines then
    for i = 1, GetNumSkillLines() do
      local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
      local id = name and not isHeader and byName[name]
      if id and not seen[id] then
        seen[id] = true
        out[#out + 1] = { id = id, name = name, skill = rank, cap = maxRank }
      end
    end
  end
  if #out == 0 and GetProfessions and GetProfessionInfo then
    -- prof1, prof2, archaeology, fishing, cooking, first aid: any of them can be empty (nil)
    local slots = { GetProfessions() }
    for i = 1, 10 do
      local index = slots[i]
      if index then
        local name, _, rank, maxRank, _, _, skillLine = GetProfessionInfo(index)
        local id = (R() and R().professions[skillLine]) and skillLine or byName[name]
        if id and not seen[id] then
          seen[id] = true
          out[#out + 1] = { id = id, name = R().professions[id] or name, skill = rank or 0, cap = maxRank or 0 }
        end
      end
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  for _, p in ipairs(out) do p.known = WA.charDB and WA.charDB.known[p.id] or {} end
  return out
end

function G.Owned()
  local c = WA.char or {}
  local owned = {}
  for _, src in ipairs({ c.bags or {}, c.bank or {} }) do
    for id, n in pairs(src) do owned[tonumber(id)] = (owned[tonumber(id)] or 0) + n end
  end
  return owned
end

-- What your class learns outside the trainer, and the names of its spells, from Wowhead Forever
-- (LearnData.lua, generated by scripts/build-learn.mjs). Only your class's part is built; the
-- other classes' parts are dropped, so they take no memory. nil without the file.
local classLearn
function G.ClassLearn()
  if classLearn ~= nil then return classLearn or nil end
  local class = G.Class()
  if not class then return nil end
  local data = WowAssistantLearn
  local build = data and data.classes and data.classes[class]
  classLearn = build and build() or false
  if data then data.classes = nil end
  return classLearn or nil
end

-- Wowhead's quest masks: bit (id - 1) for the client's race and class ids. No mask: everyone.
local function HasBit(mask, id)
  if not mask or mask <= 0 or not id then return true end
  return math.floor(mask / 2 ^ (id - 1)) % 2 == 1
end
-- Your side as Wowhead numbers it (1 Alliance, 2 Horde), race id and class id, from the client.
local function Me()
  local faction = UnitFactionGroup("player")
  local _, _, raceId = UnitRace("player")
  local _, _, classId = UnitClass("player")
  return faction == "Alliance" and 1 or (faction == "Horde" and 2 or 0), raceId, classId
end
-- Whether the client says you know a spell id. Only a yes counts: a no is not trusted (the
-- Forever client does not answer it for every spell, see G.WeaponSkills).
local function ClientKnows(id)
  local isSpell = WA.SpellCheck()
  if not isSpell or not id then return false end
  local ok, v = pcall(isSpell, id)
  return ok and v and true or false
end
-- A quest of LearnData: { id, name, side (1, 2, 3 both), level, race mask, class mask, starts at,
-- zone, kind, need = { { "item" | "npc" | "object", id, name, count, mobs, their zone } } }.
function G.QuestFits(q, side, raceId, classId)
  if (q[3] == 1 or q[3] == 2) and side ~= 0 and q[3] ~= side then return false end
  return HasBit(q[5], raceId) and HasBit(q[6], classId)
end
local function QuestWhere(q)
  local at = (q[7] or "") ~= "" and q[7] .. (((q[8] or "") ~= "") and (", " .. q[8]) or "") or nil
  return (L"Quest: %s"):format(q[2]) .. (((q[4] or 0) > 0) and (L" (from level %d)"):format(q[4]) or "")
    .. (at and (L" · starts at " .. at) or "")
end
-- What a quest asks for (Wowhead Forever's quest page): each item with how many you have (bags and
-- bank) and its price (G.Book: a vendor's, else the auction house's from your scans), the mobs it
-- drops from; the mobs to kill and the objects to use. cost: the copper of the items you miss;
-- unpriced: an item you miss has no price.
local function QuestNeeds(q, ctx)
  local needs, cost, unpriced = {}, 0, false
  for _, n in ipairs(q.need or {}) do
    local e = { kind = n[1], id = n[2], name = n[3] or "?", qty = n[4] or 1, mobs = n[5] or "", zone = n[6] or "" }
    if e.kind == "item" and e.id then
      e.have = math.min(ctx.owned[e.id] or 0, e.qty)
      local p = ctx.book.unit(e.id)
      if p then
        e.price, e.source = p.price, p.source
        cost = cost + (e.qty - e.have) * p.price
      elseif e.qty > e.have then unpriced = true end
    end
    needs[#needs + 1] = e
  end
  return needs, cost, unpriced
end
-- What a vendor asks besides gold (Wowhead Forever's cost): { { "currency" | "item", id, count,
-- name } } as "30× Merchant's Favor".
local function PayText(pay)
  local t = {}
  for _, x in ipairs(pay or {}) do t[#t + 1] = (x[3] or 1) .. "× " .. (x[4] or "?") end
  return table.concat(t, ", ")
end
-- How much of a currency you have (the client's currency API); nil when it does not say.
local function CurrencyHave(id)
  local get = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
  if not get or not id then return nil end
  local ok, info = pcall(get, id)
  return ok and type(info) == "table" and tonumber(info.quantity) or nil
end
-- A vendor that asks currencies or items: its copper plus the items you miss at their price
-- (G.Book); priced false when you miss a currency or an item that has no price. needs: each
-- currency and item with what you have.
local function Offer(v, ctx)
  local copper, priced, needs = v[5] or 0, true, {}
  for _, x in ipairs(v[6] or {}) do
    local e = { kind = x[1], id = x[2], qty = x[3] or 1, name = x[4] or "?", mobs = "", zone = "" }
    if e.kind == "item" then
      e.have = math.min(ctx.owned[e.id] or 0, e.qty)
      local p = ctx.book.unit(e.id)
      if p then
        e.price, e.source = p.price, p.source
        copper = copper + (e.qty - e.have) * p.price
      elseif e.qty > e.have then priced = false end
    else
      e.have = CurrencyHave(e.id)
      if not e.have or e.have < e.qty then priced = false end
    end
    needs[#needs + 1] = e
  end
  return { copper = copper, priced = priced, needs = needs, pay = PayText(v[6]) }
end
-- An item that teaches: who sells it on your side (and for what), the quests that give it, whether
-- it drops; the price is the cheapest of the vendors on your side and the auction house (your
-- scans). A vendor that asks a currency or items counts when no gold price beats it. nil when
-- Wowhead Forever names no way to get it.
local function ItemWay(it, side, raceId, classId, ctx)
  local parts, vendorCost, offer = {}, nil, nil
  for _, v in ipairs(it.vendors or {}) do
    if side == 0 or (side == 1 and v[3]) or (side == 2 and v[4]) then
      local pay = PayText(v[6])
      if #parts < 2 then
        parts[#parts + 1] = L"sold by " .. v[1] .. (((v[2] or "") ~= "") and (", " .. v[2]) or "")
          .. (pay ~= "" and (L" for " .. pay) or "")
      end
      if pay == "" then
        if (v[5] or 0) > 0 and (not vendorCost or v[5] < vendorCost) then vendorCost = v[5] end
      else
        local o = Offer(v, ctx)
        if not offer or (o.priced and (not offer.priced or o.copper < offer.copper)) then offer = o end
      end
    end
  end
  local questNeeds
  for _, q in ipairs(it.quests or {}) do
    if G.QuestFits(q, side, raceId, classId) then
      parts[#parts + 1] = QuestWhere(q)
      questNeeds = q
      break
    end
  end
  if it.drop then parts[#parts + 1] = L"drops from mobs" .. (((it.dropFrom or "") ~= "") and (": " .. it.dropFrom) or "") end
  local p = ctx.book.unit(it.id)
  local ah = p and p.source == "AH" and p.price or nil
  if ah then parts[#parts + 1] = L"on the auction house" end
  if #parts == 0 then return nil end
  local have = math.min(ctx.owned[it.id] or 0, 1)
  local price, source = vendorCost, vendorCost and "vendor" or nil
  if ah and (not price or ah < price) then price, source = ah, "AH" end
  local useOffer = offer and not vendorCost and (not ah or (offer.priced and offer.copper <= ah)) or false
  if useOffer then price, source = nil, nil end
  local needs = { { kind = "item", id = it.id, name = it.name, qty = 1, have = have, price = price, source = source,
    pay = useOffer and offer.pay or nil, mobs = "", zone = "" } }
  local cost, unpriced, pay = 0, false, nil
  if have == 0 then
    if price then cost = price
    elseif useOffer then
      for _, e in ipairs(offer.needs) do needs[#needs + 1] = e end
      cost, unpriced, pay = offer.copper, not offer.priced, offer.pay
    elseif questNeeds then
      -- no vendor or auction for the book: what its quest asks for
      local qn, qc, qu = QuestNeeds(questNeeds, ctx)
      for _, e in ipairs(qn) do needs[#needs + 1] = e end
      cost, unpriced = qc, qu
    else unpriced = true end
  end
  return { text = (L"Item: %s"):format(it.name) .. " · " .. table.concat(parts, " · "), how = "item",
    needs = needs, cost = cost, unpriced = unpriced, pay = pay }
end
-- The ways to learn one LearnData spell that fit you: quests first, else the items.
-- { { text, how = "quest" | "item", needs, cost, unpriced, pay (what a vendor asks besides gold) } }
local function Ways(x, side, raceId, classId, ctx)
  local ways = {}
  for _, q in ipairs(x.quests or {}) do
    if G.QuestFits(q, side, raceId, classId) then
      local needs, cost, unpriced = QuestNeeds(q, ctx)
      ways[#ways + 1] = { text = QuestWhere(q), how = "quest", needs = needs, cost = cost, unpriced = unpriced }
    end
  end
  if #ways == 0 then
    for _, it in ipairs(x.items or {}) do
      local w = ItemWay(it, side, raceId, classId, ctx)
      if w then ways[#ways + 1] = w end
    end
  end
  return ways
end
local function Texts(ways)
  local t = {}
  for _, w in ipairs(ways) do t[#t + 1] = w.text end
  return table.concat(t, "\n")
end
-- A row's how, where, what it needs and costs: from its first way.
local function Fill(row, ways)
  local w = ways[1]
  row.how, row.where, row.tip = w and w.how or "?", w and w.text or "?", Texts(ways)
  row.needs = w and w.needs or {}
  row.cost = w and (w.cost > 0 or not w.unpriced) and w.cost or nil
  row.unpriced = w and w.unpriced or false
  row.pay = w and w.pay or nil
  return row
end
local function Ctx() return { owned = G.Owned(), book = G.Book() } end

-- Your class's spells that a quest or an item teaches and you do not know yet (a higher rank
-- counts as known, and so does a spell the client says you know), with where: only the quests
-- your side, race and class can take, what they ask for and what that costs.
-- { { name, rank, level, how = "quest" | "item", where, tip, needs, cost, unpriced } } by level.
function G.ClassLearnRows()
  local learn = G.ClassLearn()
  if not learn then return {} end
  local side, raceId, classId = Me()
  local best = {}
  for _, sp in ipairs(WA.char and WA.char.spells or {}) do
    if sp.name then best[sp.name] = math.max(best[sp.name] or -1, tonumber((sp.rank or ""):match("(%d+)")) or 0) end
  end
  local ctx = Ctx()
  local rows = {}
  for _, x in ipairs(learn.spells or {}) do
    local want = tonumber((x.rank or ""):match("^Rank (%d+)$"))
    local known = (best[x.name] ~= nil and (not want or best[x.name] >= want)) or ClientKnows(x.id)
    if not known then
      local ways = Ways(x, side, raceId, classId, ctx)
      if #ways > 0 then rows[#rows + 1] = Fill({ name = x.name, rank = x.rank or "", level = x.level or 0 }, ways) end
    end
  end
  M.Stable(rows, function(a, b) return a.level < b.level end)
  return rows
end

-- Your professions from the client: the skill line API where the client has it, else the
-- profession API (the Forever client has no skill lines) with the profession's spells in the
-- spellbook (their subtext names the rank, "Expert"). { [name] = { skill, cap, skillLine, ranks } },
-- also by skill line id.
function G.MyProfessions()
  local mine = {}
  if GetNumSkillLines then
    for i = 1, GetNumSkillLines() do
      local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
      if name and not isHeader then mine[name] = { skill = rank or 0, cap = maxRank or 0, ranks = {} } end
    end
  end
  if GetProfessions and GetProfessionInfo then
    local slots = { GetProfessions() }
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    for i = 1, 10 do
      local index = slots[i]
      local name, _, rank, maxRank, numSpells, offset, skillLine
      if index then name, _, rank, maxRank, numSpells, offset, skillLine = GetProfessionInfo(index) end
      if name and not mine[name] then
        local e = { skill = rank or 0, cap = maxRank or 0, skillLine = skillLine, ranks = {} }
        for k = 1, numSpells or 0 do
          local sub
          if C_SpellBook and C_SpellBook.GetSpellBookItemInfo then
            local ok, info = pcall(C_SpellBook.GetSpellBookItemInfo, (offset or 0) + k, bank)
            sub = ok and info and info.subName
          elseif GetSpellBookItemName then  -- fallback
            local ok, _, s = pcall(GetSpellBookItemName, (offset or 0) + k, BOOKTYPE_PROFESSION or "professions")  -- fallback
            sub = ok and s
          end
          if sub and sub ~= "" then e.ranks[sub] = true end
        end
        mine[name] = e
        if skillLine then mine[skillLine] = e end
      end
    end
  end
  return mine
end
-- The profession trainer names a rank "<Rank> <Profession>"; on Forever also "Apprentice
-- Blacksmith", "Apprentice Engineer": the same word stem.
local function SameProf(word, prof)
  if word == prof then return true end
  local n = 0
  while n < #word and n < #prof and word:byte(n + 1) == prof:byte(n + 1) do n = n + 1 end
  return n >= 3 and n >= math.min(#word, #prof) - 3
end

-- Your professions' ranks and the spells a quest or an item teaches in them (specializations,
-- recipes), with where, what the quest asks for and what it costs. Your professions, skill and
-- cap come from the client (G.MyProfessions); all: every profession of LearnData, yours first.
-- { { name, skill, cap, mine, ranks = { { rank, level, cap, how = "trainer" | "quest" | "item" | "?",
--       where, tip, needs, cost, unpriced, state = "have" | "next" | "later" | "?" } },
--     spells = { { name, skill, level, how, where, tip, needs, cost, unpriced, known } } } }
function G.ProfLearn(all)
  local data = WowAssistantLearn and WowAssistantLearn.professions
  -- built on first use: the recipes take memory only once a page asks for them
  if type(data) == "function" then data = data() WowAssistantLearn.professions = data end
  if not data then return {} end
  local side, raceId, classId = Me()
  local mine = G.MyProfessions()
  local trainer = {}
  for _, t in pairs(WA.char and WA.char.trainer or {}) do
    if t.tradeskill and t.name then trainer[#trainer + 1] = t end
  end
  local ctx = Ctx()
  local out = {}
  for _, p in ipairs(data) do
    local have = mine[p.name] or mine[p.skill]
    if have or all then
      -- the trainer window's rows of this profession: rank -> state ("used" learned)
      local byRank = {}
      for _, t in ipairs(trainer) do
        local rank, rest = t.name:match("^(%S+) (.+)$")
        if rank and SameProf(rest, p.name) then byRank[rank] = t.state end
      end
      local known = WA.charDB and WA.charDB.known and WA.charDB.known[p.skill] or {}
      local e = { name = p.name, skillLine = p.skill, skill = have and have.skill or 0, cap = have and have.cap or 0,
        mine = have ~= nil, ranks = {}, spells = {} }
      -- the rank you have: the first comes with the profession; a higher one when the trainer marks
      -- it learned, the spellbook names it, the client knows its spell, or your skill cap (client)
      -- reaches its cap (Wowhead Forever)
      local haveI = have and 1 or 0
      for i, r in ipairs(p.ranks or {}) do
        local t = byRank[r.rank]
        if have and (t == "used" or have.ranks[r.rank] or ClientKnows(r.id)
          or (t == nil and (r.cap or 0) > 0 and have.cap >= r.cap)) then haveI = i end
      end
      local prev
      for i, r in ipairs(p.ranks or {}) do
        local ways = Ways(r, side, raceId, classId, ctx)
        if #ways == 0 and r.trainer then ways = { { text = L"at the trainer", how = "trainer", needs = {}, cost = 0 } } end
        local state
        if i <= haveI then state = "have"
        elseif i == haveI + 1 then
          -- not learned yet: you do not have the profession, the trainer offers it, or your cap is below it
          local t = byRank[r.rank]
          local notYet = not have or (t ~= nil and t ~= "used") or ((r.cap or 0) > 0 and have.cap < r.cap)
          state = notYet and "next" or "?"
        else state = prev == "?" and "?" or "later" end
        prev = state
        -- no trainer, quest or item in the data: not guessed ("?")
        local row = Fill({ rank = r.rank, level = r.level or 0, cap = r.cap or 0, state = state }, ways)
        if row.how == "trainer" then row.cost = nil end
        e.ranks[#e.ranks + 1] = row
      end
      for _, x in ipairs(p.spells or {}) do
        local ways = Ways(x, side, raceId, classId, ctx)
        if #ways > 0 then
          e.spells[#e.spells + 1] = Fill({ name = x.name, skill = x.skill or 0, level = x.level or 0,
            known = known[x.name] == true or ClientKnows(x.id) }, ways)
        end
      end
      M.Stable(e.spells, function(a, b) return a.skill < b.skill end)
      out[#out + 1] = e
    end
  end
  M.Stable(out, function(a, b) return a.mine and not b.mine end)
  return out
end

-- Only this character's trainer rows: never another class's spells (M.ForeignTrainerKeys).
function G.Trainer()
  local rows = {}
  local STATES = { available = true, unavailable = true, used = true }
  local trainer = WA.char and WA.char.trainer or {}
  local known = {}
  for _, sp in ipairs(WA.char and WA.char.spells or {}) do if sp.name then known[sp.name] = true end end
  local learn = G.ClassLearn()
  local drop = M.ForeignTrainerKeys(trainer, known, G.Class(), learn and learn.names)
  for key, t in pairs(trainer) do
    if not drop[key] then
      local state = STATES[t.state] and t.state or (STATES[t.rank] and t.rank or "unavailable")
      rows[#rows + 1] = { name = t.name, required_level = t.level or 0, cost_copper = t.cost or 0, state = state,
        tradeskill = t.tradeskill and 1 or 0 }
    end
  end
  table.sort(rows, function(a, b)
    if a.required_level ~= b.required_level then return a.required_level < b.required_level end
    return a.name < b.name
  end)
  return rows
end

---------------------------------------------------------------------------
-- prices
---------------------------------------------------------------------------
local DEPTH = 40
-- Average price of the cheapest 40 units of an order book (the web app's "depth" price).
local function Depth(b)
  local need, cost = DEPTH, 0
  for i = 1, #b, 3 do
    local take = math.min(need, b[i + 1])
    cost = cost + take * b[i]
    need = need - take
    if need <= 0 then break end
  end
  local bought = DEPTH - need
  return bought > 0 and M.Round(cost / bought) or nil
end

-- unit(id): vendor price for the reagents vendors sell when cheaper, else the auction depth price
-- (order books of the full scan, refreshed live), else the cheapest unit price of the last scan.
function G.Book()
  local market = WowAssistantDB and WowAssistantDB.market or {}
  local books = market.books or {}
  local prices = WA.char and WA.char.ah and WA.char.ah.prices or {}
  local rd = R() or {}
  local cache = {}
  return {
    unit = function(id)
      local c = cache[id]
      if c ~= nil then return c or nil end
      local auction = books[id] and #books[id] > 0 and Depth(books[id]) or prices[id]
      local vendor = rd.vendorReagents and rd.vendorReagents[id] and rd.vendor[id] or nil
      if vendor and vendor > 0 and (not auction or vendor <= auction) then c = { price = vendor, source = "vendor" }
      elseif auction and auction > 0 then c = { price = auction, source = "AH" }
      else c = false end
      cache[id] = c
      return c or nil
    end,
    vendorSell = G.SellPrice,
    name = G.ItemName,
  }
end

---------------------------------------------------------------------------
-- fights and the model
---------------------------------------------------------------------------
-- Combat-log fights written by the uploader (Fights.lua), plus the ones the damage meter saw in
-- this session that the log does not have yet.
-- the log's fights with healing in them, newest first as the uploader writes them
function G.HealFights()
  local list = {}
  for _, f in ipairs(WowAssistantFights and WA.key and WowAssistantFights[WA.key] or {}) do
    if f.heals or f.absorbs then list[#list + 1] = f end
  end
  return list
end

-- "dps" / "tank" / "healer": the same decision the enchants and boosts use (talents, or the role
-- chosen on the page)
function G.Role()
  local role = WA.Enchant.Role(G.Class(), (G.MainTalentTab()), nil, WA.charDB and WA.charDB.role or nil)
  return role
end

function G.Fights()
  local list = {}
  local fromLog = WowAssistantFights and WA.key and WowAssistantFights[WA.key] or {}
  -- a fight in which you only healed says nothing about damage (G.HealFights has those)
  for _, f in ipairs(fromLog) do if not f.healOnly then list[#list + 1] = f end end
  for _, f in ipairs(WA.charDB and WA.charDB.meterFights or {}) do
    local covered = false
    for _, l in ipairs(fromLog) do
      if f.start >= l.start - 5 and f.start <= l.start + l.dur + 5 then covered = true break end
    end
    if not covered then list[#list + 1] = f end
  end
  return list
end

-- Only fights with hit counts calibrate the model (the damage meter may report totals only).
-- forModel: the fights the model calibrates from; level: weighted by how far each fight is from
-- it (WA-004), and the report carries where the numbers come from (r.calibration).
function G.CombatReport(forModel, level)
  local list = G.Fights()
  local info
  if forModel then
    local detailed = {}
    -- log fights always; in-game fights only with hit counts (the damage meter alone has none)
    for _, f in ipairs(list) do if (f.source ~= "meter" and f.source ~= "live") or f.detailed then detailed[#detailed + 1] = f end end
    list = detailed
    if level then list, info = M.WeighFights(list, level) end
  end
  local r = WA.Combat.Report(list)
  if r then r.calibration = info end
  return r
end

-- "Adds 4.5 damage per second" on an ammo tooltip.
local function AmmoDps(link)
  if not (link and C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return nil end
  local ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
  if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
  for _, line in ipairs(data.lines) do
    local t = type(line.leftText) == "string" and line.leftText or ""
    local v = t:match("Adds ([%d%.]+) damage per second")
    if v then return tonumber(v) end
  end
  return nil
end

-- An item only other classes may use: the tooltip's "Classes: Warrior" line (the client's
-- ITEM_CLASSES_ALLOWED) without this character's class. Kept per item once the tooltip is whole;
-- nil while it is not loaded yet (not kept), false when the client has no tooltip data at all.
-- The same read keeps the expertise line, "Equip: Reduces chance to be Dodged or Parried by 1.0%."
-- (Wowhead Forever's text), for a client whose GetItemStats has no expertise key.
local classLocked, tipExpertise = {}, {}
local EXPERTISE_TEXT = "Reduces chance to be Dodged or Parried by ([%d%.]+)%%"
local function ClassesPattern()
  local fmt = type(ITEM_CLASSES_ALLOWED) == "string" and ITEM_CLASSES_ALLOWED or "Classes: %s"
  local p = fmt:gsub("%%s", "\1"):gsub("[%%%(%)%.%+%-%*%?%[%]%^%$]", "%%%0"):gsub("\1", "(.+)")
  return "^" .. p .. "$"
end
function G.ClassLocked(idOrLink)
  local key = type(idOrLink) == "string" and tonumber(idOrLink:match("item:(%d+)")) or idOrLink
  if classLocked[key] ~= nil then return classLocked[key] end
  if not (key and C_TooltipInfo and C_TooltipInfo.GetHyperlink) then return false end
  local ok, data = pcall(C_TooltipInfo.GetHyperlink, type(idOrLink) == "string" and idOrLink or ("item:" .. key))
  if not ok or type(data) ~= "table" or type(data.lines) ~= "table" or #data.lines < 2 then return nil end
  -- this class's name as the client writes it: some languages have a male and a female form
  local localName, classFile = UnitClass("player")
  local mine = { [localName or ""] = true }
  for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
    if classFile and names[classFile] then mine[names[classFile]] = true end
  end
  local pattern = ClassesPattern()
  local locked, exp = false, 0
  for _, line in ipairs(data.lines) do
    local text = type(line.leftText) == "string" and line.leftText or ""
    exp = exp + (tonumber(text:match(EXPERTISE_TEXT)) or 0)
    local list = text:match(pattern)
    if list then
      locked = true
      for name in list:gmatch("[^,]+") do
        if mine[name:match("^%s*(.-)%s*$")] then locked = false end
      end
    end
  end
  classLocked[key], tipExpertise[key] = locked, exp
  return locked
end

-- The class locks of many items (the gear of a full AH scan: thousands) read a slice of every frame,
-- as the scan reads its auctions, not all at once; the windows redraw when some were read.
-- G.ClassLockKnown: true / false once read, nil until then (and the item is queued).
local lockQueue, lockQueued, lockFrame = {}, {}, nil
local function LockStep(self)
  local t0, done, read = WA.SliceStart(), 0, 0
  while #lockQueue > 0 and not WA.SliceOver(t0, done) do
    local id = table.remove(lockQueue)
    lockQueued[id] = nil
    if G.ClassLocked(id) ~= nil then read = read + 1 end -- nil: not loaded, queued again when asked
    done = done + 1
  end
  if #lockQueue == 0 then self:SetScript("OnUpdate", nil) end
  -- only reads that gave an answer redraw (a tooltip that never loads must not redraw forever)
  if read > 0 and #lockQueue == 0 and WA.UI and WA.UI.Refresh then WA.UI.Refresh() end
end
function G.ClassLockKnown(id)
  local key = tonumber(id)
  if not key then return false end
  local v = classLocked[key]
  if v ~= nil then return v end
  if not (C_TooltipInfo and C_TooltipInfo.GetHyperlink and CreateFrame) then return G.ClassLocked(key) or false end
  if not lockQueued[key] then
    lockQueued[key] = true
    lockQueue[#lockQueue + 1] = key
    lockFrame = lockFrame or CreateFrame("Frame")
    lockFrame:SetScript("OnUpdate", LockStep)
  end
  return nil
end

-- The expertise (dodge and parry chance less, in %) on an item's tooltip, 0 when none or not loaded.
function G.TooltipExpertise(idOrLink)
  local key = type(idOrLink) == "string" and tonumber(idOrLink:match("item:(%d+)")) or idOrLink
  if tipExpertise[key] == nil then G.ClassLocked(idOrLink) end
  return tipExpertise[key] or 0
end

-- GetItemStats' expertise, or else the tooltip's.
local function WithExpertise(stats, idOrLink)
  if (stats.exp or 0) == 0 then stats.exp = G.TooltipExpertise(idOrLink) end
  return stats
end
G.WithExpertise = WithExpertise

-- Spells in the spellbook (Exporter's scan), by name; nil when the book was never read.
local function KnownSpells()
  local list = WA.char and WA.char.spells
  if not list or #list == 0 then return nil end
  local known = {}
  for _, s in ipairs(list) do known[s.name] = true end
  return known
end

-- In combat the client may hand out secret numbers (issecretvalue): they cannot be added or
-- compared, and touching them taints the addon. Each read keeps its last readable values, and a
-- secret one is replaced by the last readable value of that read (nil before the first one).
local readable = {}
local function Clear(key, v)
  if issecretvalue and issecretvalue(v) then return readable[key] end
  if type(v) == "number" then readable[key] = v end
  return v
end
-- fn(...)'s results, each made readable; key names the call and its arguments.
function G.Read(key, fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { n = 0 }
  local function Pack(...) r.n = select("#", ...) for i = 1, r.n do r[i] = Clear(key .. "#" .. i, (select(i, ...))) end end
  Pack(fn(...))
  return unpack(r, 1, r.n)
end
local Read = G.Read

-- The same by spell id (a book's rank is a spell of its own); nil when the book was never read.
local function KnownSpellIds()
  local list = WA.char and WA.char.spells
  if not list or #list == 0 then return nil end
  local known = {}
  for _, s in ipairs(list) do if s.id then known[s.id] = true end end
  return known
end

-- Which weapon types this character has learned: { [subclass] = true / false }, nil when the
-- game does not tell. With skill lines the class models check them themselves (nil here). Else:
-- the weapon skill spells (IsPlayerSpell), trusted only when every weapon you wear reads as
-- known (you cannot wear one you have not learned); else what the weapon master's window
-- showed (Exporter's trainer list: "used" learned, "available" not yet). A worn weapon is known.
function G.WeaponSkills(equipped)
  local skills = WA.char and WA.char.skills
  if type(skills) == "table" and next(skills) then return nil end
  local worn = {}
  for _, slot in ipairs({ "MAIN_HAND", "OFF_HAND", "RANGED" }) do
    local e = equipped and equipped[slot]
    if e and e.item and e.item.classID == 2 and e.sub and M.WEAPON_SPELLS[e.sub] then worn[e.sub] = true end
  end
  local out, any = {}, false
  local isSpell = WA.SpellCheck()
  if isSpell and next(worn) then
    local trusted = true
    for sub in pairs(worn) do
      local ok, v = pcall(isSpell, M.WEAPON_SPELLS[sub][1])
      if not (ok and v) then trusted = false end
    end
    if trusted then
      for sub, s in pairs(M.WEAPON_SPELLS) do
        local ok, v = pcall(isSpell, s[1])
        if ok then out[sub] = v and true or false any = true end
      end
    end
  end
  if not any then
    local byName = {}
    for sub, s in pairs(M.WEAPON_SPELLS) do byName[s[2]] = sub end
    for _, t in pairs(WA.char and WA.char.trainer or {}) do
      local sub = byName[t.name or ""]
      if sub and t.state == "used" then out[sub] = true any = true
      elseif sub and t.state == "available" and out[sub] == nil then out[sub] = false any = true end
    end
  end
  for sub in pairs(worn) do out[sub] = true any = true end
  return any and out or nil
end

function G.Class() return select(2, UnitClass("player")) end
function G.IsRogue() return G.Class() == "ROGUE" end
-- Classes the damage model (and with it the plan and the gear page) knows.
function G.Supported() return M.CLASSES[G.Class() or ""] ~= nil end

function G.ModelInput()
  local equipped, order = G.Equipped()
  local _, agi = Read("stat2", UnitStat, "player", 2)
  local _, str = Read("stat1", UnitStat, "player", 1)
  local base, pos, neg = Read("ap", UnitAttackPower, "player")
  local input = {
    class = G.Class(),
    level = Read("level", UnitLevel, "player"), agi = agi or 0, str = str or 0, ap = (base or 0) + (pos or 0) + (neg or 0),
    crit = Read("crit", GetCritChance) or 0, hit = Read("hit", GetHitModifier) or 0,
    equipped = equipped, slotOrder = order, talents = G.Talents(), combat = G.CombatReport(true, Read("level", UnitLevel, "player")),
    buffs = WA.charDB and WA.charDB.buffs or {}, skills = WA.char and WA.char.skills,
    weapons = G.WeaponSkills(equipped), faction = UnitFactionGroup and UnitFactionGroup("player") or nil,
  }
  if input.class == "HUNTER" then
    local rb, rp, rn = Read("rap", UnitRangedAttackPower, "player")
    input.rap = (rb or 0) + (rp or 0) + (rn or 0)
    input.rangedCrit = Read("rcrit", GetRangedCritChance) or input.crit
    local w = equipped.RANGED and equipped.RANGED.stats.weapon
    local speed = Read("rspeed", UnitRangedDamage, "player")
    if w and speed and speed > 0 then input.haste = w.speed / speed end
    local ammoLink = GetInventoryItemLink("player", INVSLOT_AMMO or 0)
    input.ammoDps = AmmoDps(ammoLink) or 0
    input.ammoId = ammoLink and tonumber(ammoLink:match("item:(%d+)")) or nil
    -- the spellbook's ids tell a book's rank (Serpent Sting rank 9, Rotation.lua)
    input.knownIds = KnownSpellIds()
    local known = KnownSpells()
    if known then
      input.known = { ["Aimed Shot"] = known["Aimed Shot"] or nil, ["Arcane Shot"] = known["Arcane Shot"] or false,
        ["Multi-Shot"] = known["Multi-Shot"] or false }
      if (input.level or 0) >= 10 and not known["Call Pet"] then input.hasPet = false end
    end
  elseif input.class == "SHAMAN" then
    local _, int = Read("stat4", UnitStat, "player", 4)
    input.int = int or 0
    -- nature (school 4): Lightning Bolt and Earth Shock
    input.sp = Read("sp4", GetSpellBonusDamage, 4) or 0
    input.spellCrit = Read("scrit4", GetSpellCritChance, 4) or 0
    input.spellHit = Read("shit", GetSpellHitModifier) or 0
    input.knownIds = KnownSpellIds()
    local known = KnownSpells()
    if known then input.known = { Stormstrike = known.Stormstrike or nil } end
  elseif input.class == "DRUID" then
    local _, int = Read("stat4", UnitStat, "player", 4)
    input.int = int or 0
    -- nature (school 4): Wrath and Moonfire's nature part
    input.sp = Read("sp4", GetSpellBonusDamage, 4) or 0
    -- arcane (school 7): Moonfire and Starfire; the spellbook tells a book's Starfire (Rotation.lua)
    input.spArcane = Read("sp7", GetSpellBonusDamage, 7)
    input.spellCritArcane = Read("scrit7", GetSpellCritChance, 7)
    input.knownIds = KnownSpellIds()
    input.spellCrit = Read("scrit4", GetSpellCritChance, 4) or 0
    input.spellHit = Read("shit", GetSpellHitModifier) or 0
    input.tab = (G.MainTalentTab())
    -- the shapeshift form now (1 Cat, 5 Bear, 8 Dire Bear, 31 Moonkin): attack power read in Cat
    -- Form is kept for when the sheet is read in another form
    local id = Read("form", GetShapeshiftFormID)
    input.form = id == 1 and "cat" or (id == 5 or id == 8) and "bear" or id == 31 and "moonkin" or id and "other" or "caster"
    if input.form == "cat" and WA.charDB then WA.charDB.catAp = input.ap end
    input.catAp = WA.charDB and WA.charDB.catAp or nil
    local known = KnownSpells()
    if known then input.known = { ["Cat Form"] = known["Cat Form"] or false } end
  elseif input.class == "WARLOCK" then
    local _, int = Read("stat4", UnitStat, "player", 4)
    input.int = int or 0
    -- shadow (school 6): Shadow Bolt, Corruption, Bane of Agony
    input.sp = Read("sp6", GetSpellBonusDamage, 6) or 0
    input.spellCrit = Read("scrit6", GetSpellCritChance, 6) or 0
    -- fire (school 3) beside it: Malevolence is shadow crit, so the gap tells whether the sheet has it
    input.spellCritFire = Read("scrit3", GetSpellCritChance, 3)
    input.spellHit = Read("shit", GetSpellHitModifier) or 0
    -- the spellbook's ids tell a book's rank (Shadow Bolt, Corruption, Immolate; Rotation.lua)
    input.knownIds = KnownSpellIds()
  elseif input.class == "MAGE" then
    local _, int = Read("stat4", UnitStat, "player", 4)
    input.int = int or 0
    -- fire (school 3): Fireball; frost (school 5): Frostbolt. Mage.lua picks the main nuke's.
    input.spFire = Read("sp3", GetSpellBonusDamage, 3) or 0
    input.spFrost = Read("sp5", GetSpellBonusDamage, 5) or 0
    input.spellCrit = math.max(Read("scrit3", GetSpellCritChance, 3) or 0, Read("scrit5", GetSpellCritChance, 5) or 0)
    input.spellCritFire = Read("scrit3", GetSpellCritChance, 3)
    input.spellCritFrost = Read("scrit5", GetSpellCritChance, 5)
    -- arcane (school 7): Arcane Blast, Arcane Missiles, Arcane Wrath; Arcane Wrath also counts 5% of
    -- your maximum mana. The spellbook's ids tell a book's rank (Rotation.lua).
    input.spArcane = Read("sp7", GetSpellBonusDamage, 7) or 0
    input.spellCritArcane = Read("scrit7", GetSpellCritChance, 7)
    input.maxMana = Read("maxmana", UnitPowerMax, "player", 0)
    input.knownIds = KnownSpellIds()
    input.spellHit = Read("shit", GetSpellHitModifier) or 0
    input.tab = (G.MainTalentTab())
  elseif input.class == "WARRIOR" then
    input.knownIds = KnownSpellIds()
    input.tab = (G.MainTalentTab())
  elseif input.class == "PRIEST" then
    local _, int = Read("stat4", UnitStat, "player", 4)
    input.int = int or 0
    -- holy (school 2): Smite, Holy Fire; shadow (school 6): Mind Blast, Shadow Word: Pain, Mind Flay
    input.spHoly = Read("sp2", GetSpellBonusDamage, 2) or 0
    input.spShadow = Read("sp6", GetSpellBonusDamage, 6) or 0
    -- the spellbook tells racial and quest spells (Rotation.lua); the hit modifier
    input.knownIds = KnownSpellIds()
    input.spellCrit = math.max(Read("scrit2", GetSpellCritChance, 2) or 0, Read("scrit6", GetSpellCritChance, 6) or 0)
    -- by school too: Holy Specialization is holy crit, so the gap tells whether the sheet has it
    input.spellCritHoly = Read("scrit2", GetSpellCritChance, 2)
    input.spellCritShadow = Read("scrit6", GetSpellCritChance, 6)
    input.spellHit = Read("shit", GetSpellHitModifier) or 0
    input.tab = (G.MainTalentTab())
  elseif input.class == "PALADIN" then
    local _, int = Read("stat4", UnitStat, "player", 4)
    input.int = int or 0
    -- holy (school 2): Holy Strike's flat part, Seal of Righteousness, Seal of Command
    input.spHoly = Read("sp2", GetSpellBonusDamage, 2) or 0
    -- holy spell crit and hit: Consecration, Holy Shock (Rotation.lua)
    input.spellCrit = Read("scrit2", GetSpellCritChance, 2) or 0
    input.spellHit = Read("shit", GetSpellHitModifier) or 0
    input.tab = (G.MainTalentTab())
  end
  -- healing power and the crit of the healing school (Rotation.lua, the healer specs)
  local healSchool = ({ PRIEST = 2, PALADIN = 2, DRUID = 4, SHAMAN = 4 })[input.class]
  if healSchool then
    input.healing = Read("healing", GetSpellBonusHealing) or 0
    input.healCrit = Read("hcrit", GetSpellCritChance, healSchool) or 0
    input.spellCrit = input.spellCrit or input.healCrit
    input.knownIds = input.knownIds or KnownSpellIds()
  end
  -- Feral: the spellbook (Omen of Clarity), mana and what a Shifting Power costs now
  if input.class == "DRUID" then
    input.knownIds = input.knownIds or KnownSpellIds()
    input.maxMana = Read("maxmana", UnitPowerMax, "player", 0)
    local ok, costs = pcall((C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost, 1322605)
    for _, c in ipairs(ok and type(costs) == "table" and costs or {}) do
      if c.type == 0 then input.shiftCost = c.cost end
    end
  end
  -- every class gets the spec (WA-030); the models that branch on it read input.tab
  input.spec = G.Spec()
  input.tab = input.spec.tab
  return input
end

-- Enchants for what you wear, for your role (Enchant.lua). ctx: the damage model's context, nil
-- for a class it does not know yet.
function G.EnchantReport(ctx)
  local equipped, order = G.Equipped()
  local form
  if G.Class() == "DRUID" and GetShapeshiftFormID then
    local id = GetShapeshiftFormID()
    form = (id == 5 or id == 8) and "bear" or id == 1 and "cat" or nil
  end
  return WA.Enchant.Report({
    class = G.Class(), level = UnitLevel("player"), tab = (G.MainTalentTab()), form = form,
    override = WA.charDB and WA.charDB.role or nil, equipped = equipped, slotOrder = order, ctx = ctx, book = G.Book(),
  })
end

-- The stones, oils, kits and scopes for what you wear (Boost.lua), with the role the enchants use.
function G.BoostReport(ctx)
  local equipped, order = G.Equipped()
  local form
  if G.Class() == "DRUID" and GetShapeshiftFormID then
    local id = GetShapeshiftFormID()
    form = (id == 5 or id == 8) and "bear" or id == 1 and "cat" or nil
  end
  -- the temporary enchant on each hand: GetWeaponEnchantInfo gives has, time left (ms), charges, id
  local we = {}
  local hasMh, mhMs, _, mhId, hasOh, ohMs, _, ohId = WA.WeaponEnchantInfo()
  if hasMh and mhId then we.MAIN_HAND = { id = mhId, ms = mhMs } end
  if hasOh and ohId then we.OFF_HAND = { id = ohId, ms = ohMs } end
  local isSpell = WA.SpellCheck()
  return WA.Boost.Report({
    class = G.Class(), level = UnitLevel("player"), tab = (G.MainTalentTab()), form = form,
    override = WA.charDB and WA.charDB.role or nil, equipped = equipped, slotOrder = order, ctx = ctx, book = G.Book(),
    known = isSpell and function(id) return isSpell(id) and true or false end or nil, weaponEnchant = we,
  })
end

-- The talents' effect on the stat weights, as one note line (WA-033); kept until the level, the
-- gear, the talents or the recorded fights change.
local shiftCache = {}
local function TalentNote(input, ctx)
  if not (WA.Talent and WA.Talent.TalentShift) then return nil end
  local key = {}
  key[#key + 1] = tostring(input.level) .. ":" .. tostring(input.form) .. ":" .. tostring(input.combat and input.combat.seconds)
  for _, r in ipairs(input.talents and input.talents.list or {}) do if r.rank > 0 then key[#key + 1] = r.name .. r.rank end end
  for slot, it in pairs(input.equipped or {}) do key[#key + 1] = slot .. tostring(it.id) end
  table.sort(key)
  local k = table.concat(key, "|")
  if shiftCache.key ~= k then
    local shift = WA.Talent.TalentShift(input.class, input, M.Context, ctx)
    local bits = {}
    for _, w in ipairs(shift) do
      bits[#bits + 1] = ("%s %s » %s DPS / %d"):format(w.label, WA.Talent.F2(w.without), WA.Talent.F2(w.with), w.per)
    end
    shiftCache = { key = k, note = #bits > 0 and (L"Your talents change the stats' values (without talents » with them): %s. Details: /wa talent."):format(table.concat(bits, ", ")) or nil }
  end
  return shiftCache.note
end

-- mode "damage": always the damage model (the Combat page and the talent calculator are about damage);
-- otherwise a tank's context counts in EP with the spec's weights (M.TankMode).
function G.Context(mode)
  if not G.Supported() then return nil end
  local input = G.ModelInput()
  local ctx = M.Context(input)
  if ctx and mode ~= "damage" and G.Role() == "tank" and WA.Enchant then
    local profile, why = WA.Enchant.Profile(G.Class(), (G.MainTalentTab()), "tank", true)
    if profile then
      M.TankMode(ctx, profile, why)
      local notes = ctx.params and ctx.params.notes
      if notes then notes[#notes + 1] = (L"Tank: items are valued with the stat weights of the %s, in EP: a point of stamina is worth about one, the rest relative to it.%s"):format(
        profile.name, why and (" " .. why .. ".") or "") end
    end
  end
  ctx.ammoId = input.ammoId
  -- the rotation (WA-006) reads the talents and the spec from the input
  ctx.input = input
  local note = TalentNote(input, ctx)
  if note and ctx.params and ctx.params.notes then ctx.params.notes[#ctx.params.notes + 1] = note end
  -- WA-004: where the calibration comes from (which levels, how much of it counts)
  local cal = input.combat and M.CalibrationNote(input.combat.calibration)
  if cal and ctx.params and ctx.params.notes then ctx.params.notes[#ctx.params.notes + 1] = cal end
  -- WA-030: which spec the model counts for, first among the notes
  local sp = input.spec
  if sp and ctx.params and ctx.params.notes then
    table.insert(ctx.params.notes, 1, ("Spec: %s – %s."):format(sp.name or (L"not yet"), sp.from or ""))
  end
  return ctx
end

-- Ammo the vendors sell (General Goods, Bowyer, Gunsmith): arrows and bullets by level.
G.VENDOR_AMMO = { 2512, 2515, 3030, 11285, 2516, 2519, 3033, 11284 }
local AMMO_KIND = { [2] = "arrow", [3] = "bullet" }

-- { itemId, name, kind, reqLevel, dps, current } for the vendor ammo plus what is in the ammo
-- slot; items the client has not loaded yet are left out (they load for the next draw).
function G.Ammo(currentId)
  local out, seen, ids = {}, {}, {}
  for _, id in ipairs(G.VENDOR_AMMO) do ids[#ids + 1] = id end
  if currentId then ids[#ids + 1] = currentId end
  for _, id in ipairs(ids) do
    if not seen[id] then
      seen[id] = true
      local name, link, _, _, minLevel, _, _, _, _, _, _, classID, subID = GetItemInfo(id)
      if not name then
        Request(id)
      elseif classID == 6 and AMMO_KIND[subID] then
        local dps = AmmoDps(link)
        if dps then
          local price, source = G.AmmoPrice(id)
          out[#out + 1] = { itemId = id, name = name, kind = AMMO_KIND[subID], reqLevel = minLevel or 0, dps = dps, current = id == currentId,
            price = price, priceSource = source }
        end
      end
    end
  end
  return out
end

function G.Routes(target)
  return WA.Routes.Plan({
    profs = G.Professions(), recipes = WA.Routes.FromRecipeData(), book = G.Book(), owned = G.Owned(),
    level = UnitLevel("player"), target = target,
  })
end

-- Auction house gear from the in-game scan (char.ah), when it is fresh enough.
function G.Offers()
  local ah = WA.char and WA.char.ah
  local out = {}
  if not ah or not ah.at or time() - ah.at > SCAN_FRESH then return out, ah and ah.at end
  for _, it in ipairs(ah.items or {}) do
    local item = {
      itemId = it.id, name = it.name or G.ItemName(it.id), slot = tostring(it.slot or ""):gsub("^INVTYPE_", ""),
      itemClass = it.cls or 0, subclass = it.sub or 0, reqLevel = it.req or 0, itemLevel = it.ilvl or 0,
      quality = QUALITY[it.q or 1] or "COMMON", stats = M.GameStats(it.st, it.dmg),
    }
    -- an offer whose class lock is not read yet waits for it (read a slice a frame, then redrawn)
    if not (item.itemClass == 2 and not item.stats.weapon) and M.Usable(G.Class(), item) and (it.price or 0) > 0
      and G.ClassLockKnown(it.id) == false then
      G.WithExpertise(item.stats, it.id)
      out[#out + 1] = { item = item, price = it.price, listings = it.count or 0, where = L"Auction house (scanned in game)" }
    end
  end
  return out, ah.at
end

-- The filters of the Plan and Gear pages (WowAssistantDB.gearFilter): when a dungeon counts (fit),
-- the source (SOURCES), one dungeon (zone) and one slot group, or all.
local FITS = { entry = true, middle = true, top = true }
G.SOURCES = { "all", "dungeon", "quest", "vendor", "rep", "world", "rare", "craft", "ah", "owned" }
local SOURCE_OK = {}
for _, s in ipairs(G.SOURCES) do SOURCE_OK[s] = true end
function G.Filter()
  local f = WowAssistantDB and WowAssistantDB.gearFilter or {}
  return { fit = FITS[f.fit] and f.fit or "middle", source = SOURCE_OK[f.source] and f.source or "all",
    zone = type(f.zone) == "number" and f.zone > 0 and f.zone or nil,
    slot = type(f.slot) == "string" and f.slot ~= "" and f.slot or nil }
end
function G.SetFilter(key, value)
  WowAssistantDB.gearFilter = WowAssistantDB.gearFilter or {}
  local f = WowAssistantDB.gearFilter
  if key == "fit" then f.fit = FITS[value] and value or nil
  elseif key == "source" then f.source = SOURCE_OK[value] and value ~= "all" and value or nil
  elseif key == "zone" then f.zone = type(value) == "number" and value > 0 and value or nil
  elseif key == "slot" then f.slot = type(value) == "string" and value ~= "all" and value or nil
  end
  if WA.UI and WA.UI.Refresh then WA.UI.Refresh() end
end
function G.ResetFilter()
  if WowAssistantDB then WowAssistantDB.gearFilter = nil end
  if WA.UI and WA.UI.Refresh then WA.UI.Refresh() end
end

-- The role the pages count for: "dps", "tank" or "healer" chosen by hand, or nil: by the talents
-- (Enchant.Role). A tank's Plan and Gear value items with its stat weights (M.TankMode).
function G.SetRole(role)
  if not WA.charDB then return end
  WA.charDB.role = (role == "dps" or role == "tank" or role == "healer") and role or nil
  if WA.UI then WA.UI.cache = {} end
  if WA.UI and WA.UI.Refresh then WA.UI.Refresh() end
end

-- The dungeons the filter can pick, by name: { { id, name }, ... }
function G.FilterZones()
  local out = {}
  local D = WowAssistantData or {}
  for id, d in pairs(D.dungeons or {}) do out[#out + 1] = { id = id, name = d[1] } end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Your standing with each faction the reputation list shows (name -> 1 Hated .. 8 Exalted). A faction
-- under a collapsed header is not in the list: it is simply absent, and its items stay listed.
local STANDING_ID = { hated = 1, hostile = 2, unfriendly = 3, neutral = 4, friendly = 5, honored = 6, revered = 7, exalted = 8 }
function G.Standings()
  local out = {}
  if not (GetNumFactions and GetFactionInfo) then return out end
  for i = 1, GetNumFactions() or 0 do
    local ok, name, _, id = pcall(GetFactionInfo, i)
    if ok and type(name) == "string" and tonumber(id) then out[name] = tonumber(id) end
  end
  return out
end

-- Whether the standing a reputation item asks for ("Faction – Honored", several joined by ", ": the
-- two sides' factions of a battleground, so any one counts) is reached: false only when every
-- faction named is listed and each of them is lower; one that is not listed counts as met.
function G.StandingMet(text, standings)
  if type(text) ~= "string" or text == "" then return true end
  local named, low = 0, 0
  for part in text:gmatch("[^,]+") do
    local faction, need = part:match("^%s*(.-)%s+–%s+(%a+)%s*$")
    local have, want = faction and standings[faction], need and STANDING_ID[need:lower()]
    if faction and want then
      named = named + 1
      if have and have < want then low = low + 1 end
    end
  end
  return named == 0 or low < named
end

function G.PlanInput(ctx)
  local level = ctx.level
  local standings = G.Standings()
  local filter = G.Filter()
  local owned = G.Owned()
  local ownedGear = {}
  local ids = {}
  for id in pairs(owned) do ids[#ids + 1] = id end
  table.sort(ids)
  for _, id in ipairs(ids) do
    local g = G.GearItem(id)
    if g then ownedGear[#ownedGear + 1] = g end
  end
  local profs = G.Professions()
  local crafts = {}
  local recipes = WA.Routes.FromRecipeData()
  for _, p in ipairs(profs) do
    local list = {}
    for _, r in ipairs(recipes) do
      if r.prof == p.id and r.product ~= 0 and r.orange <= p.skill then
        list[#list + 1] = { name = r.name, product = r.product, reagents = r.reagents, trainingCost = r.trainingCost,
          fromTrainer = r.fromTrainer, item = G.GearItem(r.product) }
      end
    end
    crafts[#crafts + 1] = { name = p.name, known = p.known, recipes = list }
  end
  local side = UnitFactionGroup("player") == "Alliance" and 1 or 2
  local quest = {}
  local D = WowAssistantData or {}
  for _, r in ipairs(D.loot or {}) do
    -- a dungeon's quest only once the dungeon counts for this level (Model.DungeonReady)
    if (filter.source == "all" or filter.source == "quest") and (not filter.zone or filter.zone == r[2]) and r[12] == "quest" and (r[6] or 0) <= level and (r[14] or 0) <= level
      and (r[13] == 0 or r[13] == side) and D.dungeons[r[2]] and (M.DungeonReady(D, r[2], filter.fit) or 0) <= level then
      local row = {}
      for i = 1, M.LOOT_FIELDS do row[i] = r[i] end
      row.zone = D.dungeons[r[2]][1]
      row.standing, row.rangeLo, row.rangeHi = M.DungeonStanding(D, r[2], level)
      quest[#quest + 1] = row
    end
  end
  -- quest rewards, vendors, reputation vendors, world drops and rare NPCs (ExtraLoot.lua): outdoor
  -- sources, so no dungeon needs to count; the dungeon filter leaves them out
  for _, r in ipairs(D.extra or {}) do
    if (filter.source == "all" or filter.source == r[12]) and not filter.zone and (r[6] or 0) <= level and (r[13] == 0 or r[13] == side)
      and (r[12] ~= "rep" or G.StandingMet(r[30], standings)) then
      local row = {}
      for i = 1, M.LOOT_FIELDS + 7 do row[i] = r[i] end
      row.zone = r[28]
      quest[#quest + 1] = row
    end
  end
  local offers, scanAt = G.Offers()
  local trainer = G.Trainer()
  local warnings = {}
  local c = WA.char or {}
  if not c.bankAt then warnings[#warnings + 1] = L"The bank's contents are unknown: open the bank once." end
  local classHu = ({ ROGUE = "rogue", HUNTER = "hunter", SHAMAN = "shaman", DRUID = "druid", WARLOCK = "warlock", MAGE = "mage", WARRIOR = "warrior", PRIEST = "priest", PALADIN = "paladin" })[ctx.class] or "class"
  if #trainer == 0 then warnings[#warnings + 1] = (L"No trainer data: open the %s trainer's window with every filter on."):format(classHu) end
  if ctx.class == "HUNTER" and not (WA.char and WA.char.spells and #WA.char.spells > 0) then
    warnings[#warnings + 1] = L"Your spellbook is not read yet: after /reload the addon checks what you know (Aimed Shot, Multi-Shot, pet)."
  end
  if not scanAt then
    warnings[#warnings + 1] = L"You have not scanned the auction house yet: /wa ah at the auction house. Without it there are no AH offers or prices."
  elseif #offers == 0 then
    warnings[#warnings + 1] = L"Your auction house scan is more than 12 hours old: /wa ah at the auction house."
  end
  if not ctx.combat then warnings[#warnings + 1] = L"No recorded fights: the model uses textbook values. /wa log, and keep the uploader running." end
  if not WowAssistantData then warnings[#warnings + 1] = L"GameData.lua is missing (dungeon loot): npm run addon:recipes" end
  local routes = WA.Routes.Plan({ profs = profs, recipes = recipes, book = G.Book(), owned = owned, level = level, target = 300 })
  return {
    filter = filter, ctx = ctx, gold = GetMoney(), offers = offers, ownedGear = ownedGear, crafts = crafts, owned = owned, book = G.Book(),
    trainer = trainer, questLoot = quest, routes = routes, warnings = warnings, name = UnitName("player"),
    ammo = ctx.class == "HUNTER" and G.Ammo(ctx.ammoId) or nil,
    learn = G.ClassLearnRows(), profLearn = G.ProfLearn(),
  }
end

---------------------------------------------------------------------------
-- hunter: the pet, Beast Training and ammo prices
---------------------------------------------------------------------------
local function Try(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { n = 0 }
  local function Pack(...) r.n = select("#", ...) for i = 1, r.n do r[i] = (select(i, ...)) end end
  Pack(pcall(fn, ...))
  if not r[1] then return nil end
  return unpack(r, 2, r.n)
end

-- Name and rank of the i-th spell in the pet's spellbook, whichever API this client has.
local function PetSpell(i)
  local bank = (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet) or BOOKTYPE_PET or "pet"
  local name, sub
  if C_SpellBook and C_SpellBook.GetSpellBookItemName then name, sub = Try(C_SpellBook.GetSpellBookItemName, i, bank) end
  if not name then name, sub = Try(GetSpellBookItemName, i, BOOKTYPE_PET or "pet") end  -- fallback
  if not name then name, sub = Try(GetSpellName, i, BOOKTYPE_PET or "pet") end
  return name, sub and tonumber(tostring(sub):match("(%d+)")) or nil
end

-- The pet out now: { name, family, level, tp, tpSpent, loyalty, happiness, known, at }; it is
-- also saved (char.pet) so the page works with the pet dismissed.
function G.Pet()
  local c = WA.char
  if not Try(UnitExists, "pet") or G.Class() ~= "HUNTER" then return c and c.pet or nil end
  local pet = { name = Try(UnitName, "pet"), family = Try(UnitCreatureFamily, "pet"), level = Try(UnitLevel, "pet"), known = {}, at = time() }
  pet.tp, pet.tpSpent = Try((C_PetInfo and C_PetInfo.GetPetTrainingPoints) or GetPetTrainingPoints)
  pet.loyalty = Try((C_PetInfo and C_PetInfo.GetPetLoyalty) or GetPetLoyalty)
  pet.happiness = Try((C_PetInfo and C_PetInfo.GetPetHappiness) or GetPetHappiness)
  local n = Try(HasPetSpells) or 0
  if C_SpellBook and C_SpellBook.HasPetSpells then n = Try(C_SpellBook.HasPetSpells) or n end
  for i = 1, math.min(tonumber(n) or 0, 40) do
    local name, rank = PetSpell(i)
    if name then pet.known[name] = math.max(pet.known[name] or 0, rank or 1) end
  end
  if c then c.pet = pet end
  return pet
end

-- Beast Training (the hunter's craft window): the highest rank you can teach of each ability.
local function ScanBeastTraining()
  local line = Try(GetCraftDisplaySkillLine) or Try(GetCraftName)
  if line ~= "Beast Training" or not WA.char then return end
  local taught = {}
  for i = 1, Try(GetNumCrafts) or 0 do
    local name, sub, kind = Try(GetCraftInfo, i)
    if name and kind ~= "header" then
      local rank = sub and tonumber(tostring(sub):match("(%d+)")) or 1
      taught[name] = math.max(taught[name] or 0, rank)
    end
  end
  if next(taught) then WA.char.beastTraining = { ranks = taught, at = time() } end
end
function G.Taught()
  local t = WA.char and WA.char.beastTraining
  return t and t.ranks or nil
end

-- Ammo prices from the vendors you visit: db.ammoPrices[item] = copper per piece.
local function ScanMerchant()
  local n = Try(GetMerchantNumItems) or 0
  WA.db.ammoPrices = WA.db.ammoPrices or {}
  for i = 1, n do
    local link = Try(GetMerchantItemLink, i)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then
      local _, _, _, _, _, classID = Try(GetItemInfoInstant, id)
      if classID == 6 then
        local price, quantity
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
          local info = Try(C_MerchantFrame.GetItemInfo, i)
          if type(info) == "table" then price, quantity = info.price, info.stackCount end
        end
        if not price then
          local _, _, p, q = Try(GetMerchantItemInfo, i)
          price, quantity = p, q
        end
        if price and price > 0 then WA.db.ammoPrices[id] = price / math.max(1, quantity or 1) end
      end
    end
  end
end

-- Price of one piece of ammo: { price, source } from a vendor you visited, the auction house,
-- or an estimate from the vendor sell price (vendors sell for 4 × what they pay).
function G.AmmoPrice(id)
  local seen = WA.db and WA.db.ammoPrices and WA.db.ammoPrices[id]
  if seen then return seen, "vendor" end
  local book = G.Book().unit(id)
  if book then return book.price, book.source end
  local sell = select(11, GetItemInfo(id))
  if sell and sell > 0 then return sell * 4, L"estimate" end
  return nil, nil
end

local hunterFrame = CreateFrame("Frame")
hunterFrame:SetScript("OnEvent", function(_, event)
  if not WA.char then return end
  if event == "CRAFT_SHOW" or event == "CRAFT_UPDATE" then pcall(ScanBeastTraining)
  elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then pcall(ScanMerchant)
  else pcall(G.Pet) end
end)
for _, e in ipairs({ "CRAFT_SHOW", "CRAFT_UPDATE", "MERCHANT_SHOW", "MERCHANT_UPDATE", "UNIT_PET", "PET_BAR_UPDATE", "PLAYER_ENTERING_WORLD" }) do
  pcall(hunterFrame.RegisterEvent, hunterFrame, e)
end

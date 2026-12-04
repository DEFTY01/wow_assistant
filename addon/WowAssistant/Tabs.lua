-- The pages in tabs (2.43.0): the sections each page already has, grouped. A page's cards stay on
-- top in every tab. "side": the tabs are a list on the left, the section beside it.

local _, WA = ...
local L = WA.L
local UI = WA.UI
local G = WA.Game

-- page -> { side = bool, lead = tab of the blocks before the first section (not the cards),
-- tabs = { { label, section ids (a trailing "." matches every id that starts so) } } }
local PAGES = {
  plan = { tabs = {
    { L"Next steps", "plan.buy", "plan.free", "plan.skills", "plan.learn", "plan.ammo", "plan.rot" },
    { L"Where to go", "plan.farm", "plan.quest", "plan.road" },
    { L"Professions", "plan.prof", "plan.cons" },
    { L"Advice", "plan.combat", "plan.wish" },
  } },
  combat = { tabs = {
    { L"Rotation", "combat.rot", "combat.cd" },
    { L"Fights", "combat.list", "combat.score", "combat.fab", "combat.casts", "combat.prov" },
    { L"All fights", "combat.all", "combat.advice", "combat.hunter", "combat.shaman", "combat.druid", "combat.warlock",
      "combat.mage", "combat.priest", "combat.paladin", "combat.warrior" },
    { L"Model", "combat.models" },
  } },
  gear = { tabs = {
    { L"Upgrades", "gear.best", "gear.later" },
    { L"What you wear", "gear.worn" },
    { L"Enchants & oils", "gear.enchant", "gear.boost" },
    { L"Dungeons", "gear.dungeons" },
    { L"Buffs & model", "gear.buffs", "gear.model" },
  } },
  pet = { tabs = {
    { L"Training", "pet.train", "pet.ranks" },
    { L"Best pets", "pet.best", "pet.tank" },
    { L"All beasts", "pet.fam", "pet.all" },
  } },
  prof = { side = true, lead = 1, tabs = {
    { L"Route", "prof.route.", "prof.shop." },
    { L"Ranks", "prof.learn" },
    { L"Specializations", "prof.extra" },
    { L"Sell on AH", "prof.ah." },
  } },
  talent = { side = true, lead = 1, tabs = {
    { L"My build" },
    { L"Leveling path", "talent.guide" },
    { L"Compare", "talent.diff" },
    { L"Import / Export", "talent.share" },
  } },
  farm = { tabs = {
    { L"Now", "farm.sess" },
    { L"Group loot", "farm.rolls" },
    { L"Where it pays", "farm.mobs", "farm.zones" },
    { L"Log", "farm.items", "farm.log" },
  }, hide = { ["farm.money"] = true, ["farm.hist"] = true, ["farm.advice"] = true } },
  session = { tabs = {
    { L"Summary", "farm.money" },
    { L"Advice", "farm.advice" },
    { L"Zones", "session.zones" },
    { L"History", "farm.hist" },
  } },
}
UI.PAGE_TABS = PAGES
UI.sub = {} -- page -> the tab shown

local function Matches(tab, id)
  for i = 2, #tab do
    local want = tab[i]
    if id == want or (want:sub(-1) == "." and id:sub(1, #want) == want) then return true end
  end
  return false
end

local function Plain(c) return type(c) == "table" and c[1] or c end

-- the next upgrade of each slot as small cards, from the Best upgrades table
local function SlotCards(section)
  local t
  for _, b in ipairs(section.blocks or {}) do if b.table then t = b.table end end
  if not t then return nil end
  local cards, seen = {}, {}
  for _, r in ipairs(t.rows or {}) do
    local cells = r.cells or r
    local slot = Plain(cells[1])
    if slot and not seen[slot] and #cards < 9 then
      seen[slot] = true
      cards[#cards + 1] = { label = slot, value = Plain(cells[2]), sub = (Plain(cells[4]) or "") .. " DPS · " .. (Plain(cells[5]) or ""), tip = r.tip }
    end
  end
  if #cards == 0 then return nil end
  return { cards = cards, perRow = 3, small = true }
end

-- cards for the pages that had none
local function Cards(page)
  if page == "prof" and G.Professions then
    local list = {}
    for _, p in ipairs(G.Professions() or {}) do
      if #list < 4 then
        list[#list + 1] = { label = p.name or "?", value = ("%s / %s"):format(p.skill or "?", p.cap or "?"),
          sub = (p.cap and p.skill and p.cap - p.skill <= 25 and p.cap < 300) and L"learn the next rank soon" or "" }
      end
    end
    if #list > 0 then return { cards = list } end
  elseif page == "combat" and G.Fights then
    local fights = G.Fights() or {}
    if #fights == 0 then return nil end
    local sum, best, n = 0, 0, 0
    for _, f in ipairs(fights) do
      if (f.dur or 0) > 0 then
        local dps = f.dmg / f.dur
        sum, n, best = sum + dps, n + 1, math.max(best, dps)
      end
    end
    if n == 0 then return nil end
    local last = fights[1]
    for _, f in ipairs(fights) do if (f.start or 0) > (last.start or 0) then last = f end end
    return { cards = {
      { label = L"Last fight DPS", value = (last.dur or 0) > 0 and ("%.1f"):format(last.dmg / last.dur) or "–", sub = last.target or "" },
      { label = L"Average DPS", value = ("%.1f"):format(sum / n), sub = (L"%d fights"):format(n) },
      { label = L"Best DPS", value = ("%.1f"):format(best), sub = "" },
    } }
  end
end

-- the second row of key numbers: what the page's own sections and the session say
local function KeyRow(page, blocks)
  local count = {}
  for _, b in ipairs(blocks) do if b.section then count[b.section.id or ""] = b.section.count or 0 end end
  if page == "plan" then
    local cards = {
      { label = L"To buy", value = tostring(count["plan.buy"] or 0), sub = L"in Next steps" },
      { label = L"To learn", value = tostring((count["plan.skills"] or 0) + (count["plan.learn"] or 0)), sub = L"trainer, quests, items" },
    }
    local D = WA.Session and WA.Session.Data and WA.Session.Data()
    if D and not D.maxed then
      local rph = D.Rate(D.session.xp, D.session.active or 0, 60) or 0
      local max = UnitXPMax("player") or 0
      local left = max - (UnitXP("player") or 0)
      local h = rph > 0 and left / rph or nil
      cards[#cards + 1] = { label = L"Next level", value = h and ("%d:%02d"):format(math.floor(h), math.floor(h * 60) % 60) or "–",
        sub = (L"%d XP / hour"):format(math.floor(rph + 0.5)) }
      cards[#cards + 1] = { label = L"Gold", value = WA.Session.Money(GetMoney()), sub = (L"%s this session"):format(WA.Session.Money(D.net)) }
    end
    return { cards = cards }
  elseif page == "combat" then
    local ctx = G.Context and G.Context()
    local rot = ctx and WA.Rotation and WA.Rotation.Build(ctx)
    if not rot then return nil end
    if rot.heal then
      local f, c = rot.fastest, rot.cheapest
      return { cards = {
        { label = "Healing power", value = ("%d"):format(rot.power or 0), sub = rot.spec or "" },
        { label = "In a hurry", value = f and ("%d/s"):format(f.quick) or "–", sub = f and f.name or "" },
        { label = "Per mana", value = c and ("%.1f"):format(c.hpm) or "–", sub = c and c.name or "" },
      } }
    end
    local best
    for _, r in ipairs(rot.rows or {}) do if r.diff and r.diff > 0 and (not best or r.diff > best.diff) then best = r end end
    return { cards = {
      { label = L"Suggested DPS", value = ("%.1f"):format(rot.dps or 0), sub = rot.spec or "" },
      { label = L"Your rates", value = rot.now and ("%.1f"):format(rot.now) or "–", sub = rot.now and L"the same model" or L"no fights yet" },
      { label = L"Biggest gain", value = best and ("+%.1f"):format(best.diff) or "–", sub = best and best.name or "" },
    } }
  end
end

-- blocks of a page -> what is drawn: { top = blocks in every tab, body = the tab's blocks,
-- side = { labels } or nil, tabs = labels, current }
function UI.Layout(page, blocks)
  local def = PAGES[page]
  if not def or (UI.filter or "") ~= "" then return { body = blocks } end
  local top, groups = {}, {}
  for i = 1, #def.tabs do groups[i] = {} end
  local current
  for _, b in ipairs(blocks) do
    if b.section then
      local id = b.section.id or ""
      if def.hide and def.hide[id] then
        current = 0
      else
        current = nil
        for i, tab in ipairs(def.tabs) do if Matches(tab, id) then current = i break end end
        current = current or 1
        if id == "gear.best" then
          local cards = SlotCards(b.section)
          if cards then table.insert(groups[current], cards) end
        end
        table.insert(groups[current], b)
      end
    elseif current == nil then
      if b.cards or b.empty or not def.lead then top[#top + 1] = b
      else table.insert(groups[def.lead], b) end
    elseif current > 0 then
      table.insert(groups[current], b)
    end
  end
  local extra = Cards(page)
  if extra then table.insert(top, 1, extra) end
  local ok, row = pcall(KeyRow, page, blocks)
  if ok and row then
    -- under the page's first cards
    local at = 1
    while top[at] and top[at].cards do at = at + 1 end
    table.insert(top, at, row)
  end
  -- only the tabs that have something
  local shown = {}
  for i, tab in ipairs(def.tabs) do
    if #groups[i] > 0 then shown[#shown + 1] = { index = i, label = tab[1] } end
  end
  if #shown == 0 then return { body = top } end
  local want = UI.sub[page] or shown[1].index
  if #groups[want] == 0 then want = shown[1].index end
  local body = groups[want]
  -- a tab's only section is open
  for _, b in ipairs(body) do
    if b.section then b.section.open = true end
  end
  local function Pick(i)
    return function()
      UI.sub[page] = i
      UI.Draw()
    end
  end
  local tabs = {}
  for _, s in ipairs(shown) do
    tabs[#tabs + 1] = { label = s.label, active = s.index == want, onClick = Pick(s.index), width = 128 }
  end
  if def.side then return { top = top, body = body, side = tabs } end
  local out = {}
  for _, b in ipairs(top) do out[#out + 1] = b end
  out[#out + 1] = { buttons = tabs }
  for _, b in ipairs(body) do out[#out + 1] = b end
  return { body = out }
end

function UI.ShowTab(page, i)
  UI.sub[page] = i
  if UI.cache then UI.cache[page] = nil end
  UI.Show(page)
end

---------------------------------------------------------------------------
-- the Session page: what the session bar knows, beyond the chat
---------------------------------------------------------------------------
local function Money(c) return WA.Session.Money and WA.Session.Money(c) or tostring(c) end

function UI.pages.session()
  UI.head.session = { L"Session", L"Your session bar's numbers: this session, advice, zones and earlier sessions" }
  local D = WA.Session and WA.Session.Data and WA.Session.Data()
  if not D then
    return { { empty = { L"Still loading", L"The session data is not ready yet: try again in a few seconds." } } }
  end
  local s, a = D.session, D.session.active or 0
  local function PerHour(v) return D.Rate(v, a, 60) or 0 end
  local hidden = WA.db.session and WA.db.session.hidden
  local out = { { cards = {
    { label = L"XP / hour", value = tostring(math.floor(PerHour(s.xp) + 0.5)), sub = (L"%d XP this session"):format(s.xp or 0) },
    { label = L"Net / hour", value = Money(PerHour(D.net)), sub = (L"net %s"):format(Money(D.net)) },
    { label = L"Kills", value = tostring(s.kills or 0), sub = "" },
    { label = L"Zone", value = D.here or "?", sub = "" },
  } }, { buttons = {
    { label = hidden and L"Show the bar" or L"Hide the bar", width = 128, onClick = function()
      WA.Session.Command(hidden and "show" or "hide") UI.cache.session = nil UI.Draw() end },
    { label = L"New session", width = 128, onClick = function() WA.Session.Command("reset") UI.cache.session = nil UI.Draw() end },
  } } }
  -- the money, advice and history sections of the Farming page
  for _, b in ipairs(UI.pages.farm()) do
    local id = b.section and b.section.id
    if id == "farm.money" or id == "farm.advice" or id == "farm.hist" then out[#out + 1] = b end
  end
  UI.head.farm = UI.head.farm or { L"Farming" }
  local rows = {}
  for _, z in ipairs(D.zones or {}) do
    if (z.active or 0) >= 60 then
      rows[#rows + 1] = { z.name, ("%d"):format(math.floor(z.active / 60 + 0.5)),
        { tostring(math.floor(D.Rate(z.xp or 0, z.active, 60) or 0)), D.Rate(z.xp or 0, z.active, 60) or 0 },
        { Money(D.Rate(z.farm or 0, z.active, 60) or 0), D.Rate(z.farm or 0, z.active, 60) or 0 },
        { tostring(z.kills or 0), z.kills or 0 } }
    end
  end
  out[#out + 1] = { section = { id = "session.zones", title = L"Your zones (every saved session)", open = true, count = #rows, blocks = { {
    table = { id = "session.zones", cols = { { L"Zone", 0, flex = true }, { L"Minutes", 60, "RIGHT" }, { "XP / h", 80, "RIGHT" },
      { L"Farm / h", 110, "RIGHT" }, { L"Kills", 60, "RIGHT" } }, rows = rows, limit = 15, empty = L"Play a few minutes in a zone first." } } } } }
  return out
end

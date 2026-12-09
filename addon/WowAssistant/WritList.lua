-- Waystone: Craftsman's Writs, the "Writs" tab of the AH » vendor window: what one point of
-- reputation costs through each writ. A writ's price is the writ itself plus the items it asks
-- for, from the last full auction house scan (and the live searches since); your own auctions
-- are left out. The writ data is Writs.lua (scripts/build-writs.mjs).

local _, WA = ...
local GetItemInfo = WA.GetItemInfo
local WL = {}
WA.Writs = WL
local L, Print = WA.L, WA.Print
local data = WowAssistantWrits or {}

local ROWS, MIN_ROWS, ROW_H, HEAD, BOTTOM = 15, 5, 20, 84, 100
local LIVE_TOP = 10 -- the live price button asks for this many writs
local TIER = WA.LR { L"Journeyman", L"Expert", L"Artisan" }

local frame
local rows, offset, tierShown = {}, 0, 0
local selected, RowOf -- the selected row's writ id; RowOf(id) is defined with the buying below
local sortCol, sortDesc = nil, false -- the clicked column (1..7) and its direction; nil: the default order

-- live searches and the scan's listing books cover the writs and what they ask for too
if WA.VC and WA.VC.reagents then
  for _, w in ipairs(data) do WA.VC.reagents[w[1]], WA.VC.reagents[w[5]] = true, true end
end

local function Count(id)
  local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
  return fn and fn(id, true) or 0
end

-- What n pieces cost from the cheapest listings up; nil when there are not that many.
function WL.Cost(id, n)
  local m = WowAssistantDB and WowAssistantDB.market
  local book = m and m.books and m.books[id]
  if book then
    local cost, left = 0, n
    for i = 1, #book, 3 do
      local unit, units, whole = book[i], book[i + 1], book[i + 2]
      -- a listing sold only whole is paid in full, however few of it are needed
      local take = (whole and whole ~= 0) and units or math.min(units, left)
      cost, left = cost + unit * take, left - take
      if left <= 0 then return math.ceil(cost) end
    end
    return nil
  end
  local ah = WA.char and WA.char.ah
  local unit = ah and ah.prices and ah.prices[id]
  if not unit or (ah.qty and (ah.qty[id] or 0) < n) then return nil end
  return unit * n
end

-- What this character measured (WA.char.writs): the reputation a hand-in really gave, per tier
-- (the guides' 75/125/200 are only the starting point), and what the coin pouches held.
local function Meas()
  if not WA.char then return {} end
  WA.char.writs = WA.char.writs or {}
  local m = WA.char.writs
  m.rep, m.pouch, m.pouchIds = m.rep or {}, m.pouch or {}, m.pouchIds or {}
  return m
end

local function Median(t)
  if #t == 0 then return nil end
  local c = {}
  for i, v in ipairs(t) do c[i] = v end
  table.sort(c)
  local n = #c
  return n % 2 == 1 and c[(n + 1) / 2] or (c[n / 2] + c[n / 2 + 1]) / 2
end

-- Reputation of a tier: measured when this character handed one in, else the guides' figure.
function WL.RepOf(tier, guide)
  local v = Meas().rep[tier]
  if type(v) == "number" and v > 0 then return v, true end
  return guide, false
end

-- Copper a tier's coin pouch held (median of what was measured), nil without a measurement.
function WL.Pouch(tier)
  local list = Meas().pouch[tier]
  return list and Median(list) or nil, list and #list or 0
end

local function PouchOn() return WowAssistantDB and WowAssistantDB.writsPouch == true end
function WL.PouchOn() return PouchOn() end
function WL.SetPouch(on)
  WowAssistantDB.writsPouch = on and true or false
  WL.Refresh()
end

local function Flag(fn, quest)
  if not fn then return false end
  local ok, yes = pcall(fn, quest)
  return ok and yes == true
end

-- The list: writs you can still do and can price first, cheapest point first; then the ones with a
-- price missing; the ones handed in today last. tier: 1..3, or 0 for all.
-- The name of a zone's map, from the game (in the game's language); nil for 0 / unknown.
local zoneNames = {}
function WL.ZoneName(map)
  if type(map) ~= "number" or map <= 0 then return nil end
  local name = zoneNames[map]
  if name == nil then
    if C_Map and C_Map.GetMapInfo then
      local ok, info = pcall(C_Map.GetMapInfo, map)
      if ok and type(info) == "table" and type(info.name) == "string" and info.name ~= "" then name = info.name end
    end
    zoneNames[map] = name -- only a name is kept: the map data may not be ready yet
  end
  return name or nil
end

-- What each column sorts by (nothing priced sorts last, in either direction)
local SORT = {
  function(r) return r.name:lower() end, function(r) return r.tier end, function(r) return r.rep end,
  function(r) return r.writ end, function(r) return r.item end, function(r) return r.total end, function(r) return r.zone and r.zone:lower() end,
  function(r) return r.perRep end,
}

function WL.List(tier, col, desc)
  local out = {}
  local Q = C_QuestLog or {}
  for _, w in ipairs(data) do
    local id, quest, t, rep, need, count, name, map = w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8]
    if not tier or tier == 0 or tier == t then
      local measured
      rep, measured = WL.RepOf(t, rep)
      local r = { id = id, quest = quest, tier = t, rep = rep, measured = measured, need = need, count = count, name = name, zone = WL.ZoneName(map) }
      r.writ, r.item = WL.Cost(id, 1), WL.Cost(need, count)
      r.hasWrit = Count(id) > 0 or Flag(Q.IsOnQuest, quest)
      r.hasItem = Count(need) >= count
      r.done = Flag(Q.IsQuestFlaggedCompleted, quest)
      if r.writ and r.item then
        r.total = r.writ + r.item
        -- the coin pouch you get back, only from a measurement and only when switched on
        local pouch = PouchOn() and WL.Pouch(t) or nil
        r.pouch = pouch
        r.perRep = math.max(0, r.total - (pouch or 0)) / rep
      end
      r.group = r.done and 3 or r.total and 1 or 2
      out[#out + 1] = r
    end
  end
  local key = col and SORT[col]
  if key then
    table.sort(out, function(a, b)
      local x, y = key(a), key(b)
      if x == nil or y == nil then
        if (x == nil) ~= (y == nil) then return x ~= nil end
      elseif x ~= y then
        if desc then return x > y end
        return x < y
      end
      return a.id < b.id
    end)
    return out
  end
  table.sort(out, function(a, b)
    if a.group ~= b.group then return a.group < b.group end
    if a.perRep ~= b.perRep and a.perRep and b.perRep then return a.perRep < b.perRep end
    return a.id < b.id
  end)
  return out
end

local function Open() return frame ~= nil and WA.Vendor ~= nil and WA.Vendor.IsOpen("writs") end

local function Money(c)
  if not c then return "|cff888888–|r" end
  return WA.VC and WA.VC.Short and WA.VC.Short(c) or tostring(math.floor(c + 0.5))
end

local function WritName(r)
  return (GetItemInfo(r.id)) or ("Craftsman's Writ: " .. r.name)
end

local COLS = WA.LR {
  { L"Hand in", 220, "LEFT", L"What the writ asks for. + before it: you have the writ and the items.", true },
  { L"Tier", 80, "LEFT", L"The writ's tier.", true },
  { L"Rep", 44, "RIGHT", L"Reputation with your trading company for handing it in (once a day per writ). *: measured on your own hand-in; otherwise the figure of the community guides." },
  { L"Writ", 74, "RIGHT", L"The cheapest writ on the auction house. +: you have it, or its quest." },
  { L"Items", 80, "RIGHT", L"The items it asks for, from the cheapest listings up. +: you have enough." },
  { L"Total", 80, "RIGHT", L"Writ plus items." },
  { L"Zone", 130, "LEFT", L"The zone where this writ's quest is handed in (its customer). Empty: not known.", true },
  { L"Per rep", 70, "RIGHT", L"Total divided by the reputation. The coin pouch you get back is subtracted only when you switched that on (/wa writs pouch) and a pouch was measured." },
}

local function Texts(r)
  local plus = "|cff40ff40+|r"
  local label = r.name .. (r.count > 1 and (" ×" .. r.count) or "")
  if r.done then label = "|cff66ccff" .. L"done today" .. "|r |cff888888" .. label .. "|r"
  elseif r.hasWrit and r.hasItem then label = plus .. " " .. label end
  return { label, TIER[r.tier] or "", r.rep .. (r.measured and "*" or ""), (r.hasWrit and plus or "") .. Money(r.writ),
    (r.hasItem and plus or "") .. Money(r.item), Money(r.total), r.zone or "|cff888888–|r", Money(r.perRep) }
end

function WL.Refresh()
  if not Open() then return end
  rows = WL.List(tierShown, sortCol, sortDesc)
  offset = math.min(offset, math.max(0, #rows - frame.visible))
  frame.tier:SetText(L"Tier: " .. (tierShown == 0 and L"all" or TIER[tierShown]))
  for i = 1, frame.visible do
    local row, r = frame.rows[i], rows[offset + i]
    if not row then break end
    row.data = r
    row.sel:SetShown(r ~= nil and r.id == selected)
    if r then
      for k, text in ipairs(Texts(r)) do row.cells[k]:SetText(text) end
      row:Show()
    else
      row:Hide()
    end
  end
  frame.bar:Set(offset, #rows, frame.visible)
  local sel = RowOf(selected)
  frame.hand:SetText(sel and WA.Fix(WL.HandInText(sel)) or "")
  for i, h in ipairs(frame.heads) do
    h.text:SetText(h.label .. (sortCol == i and (sortDesc and " v" or " ^") or ""))
  end
  for _, b in ipairs({ { frame.buyWrit, "writ" }, { frame.buyItem, "need" } }) do
    local text, can = WL.BuyState(b[2])
    b[1]:SetText(text)
    b[1]:SetEnabled(can and true or false)
  end
  local ah = WA.char and WA.char.ah
  if #data == 0 then
    frame.status:SetText(L"Writ data is missing (Writs.lua): node scripts/build-writs.mjs --install")
  elseif not (ah and ah.prices) then
    frame.status:SetText(L"No prices yet. At the auction house click Full AH scan above.")
  else
    local priced = 0
    for _, r in ipairs(rows) do if r.total then priced = priced + 1 end end
    frame.status:SetText((L"%d of %d writs have both prices. Scan of %s."):format(priced, #rows, date("%m-%d %H:%M", ah.pricesAt or ah.at or 0)))
  end
end

-- Live prices of the cheapest writs still to do (background searches: yours come first).
function WL.RequestLive()
  local ids, n = {}, 0
  for _, r in ipairs(WL.List(tierShown)) do
    if not r.done and r.total then
      ids[#ids + 1], ids[#ids + 2] = r.id, r.need
      n = n + 1
      if n == LIVE_TOP then break end
    end
  end
  if n == 0 then Print(L"Nothing to check yet: scan the auction house first.") return 0 end
  if WA.VC then WA.VC.RequestPrices(ids) end
  return n
end

local function Zones()
  WowAssistantDB.writZones = WowAssistantDB.writZones or {}
  return WowAssistantDB.writZones
end

-- Where to hand a writ's quest in, from what the game itself says: the map marker of the quest
-- in your log (its zone), else where you handed this writ in before. nil when neither is known.
function WL.HandIn(quest)
  local Q = C_QuestLog
  if Q and Q.GetNextWaypoint and C_Map and C_Map.GetMapInfo then
    local ok, mapID = pcall(Q.GetNextWaypoint, quest)
    if ok and type(mapID) == "number" then
      local okInfo, info = pcall(C_Map.GetMapInfo, mapID)
      if okInfo and type(info) == "table" and info.name then return info.name, "map" end
    end
  end
  local zone = Zones()[quest]
  if zone then return zone, "before" end
  for _, w in ipairs(data) do
    if w[2] == quest then
      local name = WL.ZoneName(w[8])
      if name then return name, "data" end
    end
  end
  return nil
end

-- The line for a selected writ: where its quest is handed in.
function WL.HandInText(r)
  if not r then return "" end
  local zone, how = WL.HandIn(r.quest)
  if zone then
    return (how == "map" and L"Hand it in at: %s (the quest's marker on your map)"
      or how == "data" and L"Hand it in at: %s"
      or L"Hand it in at: %s (where you handed it in last time)"):format(zone)
  end
  return L"Hand it in: the map marks the place once you took the quest."
end

local function Tooltip(row)
  local r = row.data
  if not r then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(WritName(r), 0, 0.44, 0.87)
  GameTooltip:AddLine(WA.Fix(r.name .. " ×" .. r.count .. " (" .. L"you have " .. Count(r.need) .. ")"), 1, 1, 1)
  GameTooltip:AddLine(WA.Fix(WL.HandInText(r)), 0.8, 0.8, 0.8, true)
  GameTooltip:AddLine(WA.Fix(L"Click: search the writ on the auction house. Right click: search the item."), 0.6, 0.8, 1, true)
  GameTooltip:Show()
end

function WL.Click(r, button)
  WL.Select(r.id)
  -- the clicked writ's writ and items: a live price right away, ahead of the background searches
  if WA.VC and WA.VC.RequestPrices and WA.AHLine and WA.AHLine.IsOpen() then WA.VC.RequestPrices({ r.id, r.need }, true, true) end
  WL.Refresh()
  local name = button == "RightButton" and ((GetItemInfo(r.need)) or r.name) or WritName(r)
  if not WA.SearchAH(name) then Print(L"Open the auction house to search it.") end
  WL.Preview(r.id)
end

---------------------------------------------------------------------------
-- buying: the writ and the items it asks for, one step a click (WA-039)
---------------------------------------------------------------------------
-- The same care as Buy & resell: the auctions are searched again first (a click on the row asks
-- for both prices) and the button shows what they cost now, so its first click buys; gear is one auction a click (PlaceBid at its buyout); stackable items are quoted
-- by the game first, and the second click confirms only the total the button showed, and only
-- while it is not more than RISE times what the search saw. Your own auctions are left out.
local BUY_WAIT = 10     -- seconds for a purchase's answer
local LATE = 60         -- seconds a purchase that lost its answer may still land
local SETTLE = 1.5      -- seconds the confirm button waits after the game's total moved
local PREVIEW_AGE = 60 -- seconds a row click's price may stand before it is asked again
local HOLD = 20         -- seconds the background searches stand back around a purchase
local RISE = 1.10       -- the quote may be this much above the live search before it is refused
local buy = {}          -- phase: nil | "search" | "ready" | "failed" | "buying" | "quote" | "confirm"
WL.buy = buy
local preview = {}      -- which -> { rowId, target, plan }: the prices asked when the row was clicked
local lost = {}

local function Plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end
local function Line() return WA.AHLine end
local function AHOpen() return Line() ~= nil and Line().IsOpen() end
local function GoldNow()
  local m = GetMoney and Plain(GetMoney())
  return type(m) == "number" and m or nil
end
local function Busy() return buy.phase == "buying" or buy.phase == "quote" or buy.phase == "confirm" end
local function ItemLabel(id) return (GetItemInfo(id)) or ("Item #" .. id) end

function RowOf(id)
  if not id then return nil end
  for _, w in ipairs(data) do
    if w[1] == id then
      for _, r in ipairs(WL.List(0)) do if r.id == id then return r end end
    end
  end
end

-- What there is to buy for a row: which = "writ" (one) or "need" (what you still lack).
local function Target(r, which)
  if not r then return nil end
  if which == "writ" then
    if r.hasWrit or r.done then return nil end
    return { id = r.id, units = 1, expected = r.writ, which = which }
  end
  local units = r.count - Count(r.need)
  if units <= 0 or r.done then return nil end
  return { id = r.need, units = units, expected = WL.Cost(r.need, units), which = which }
end

local function Refresh() if WL.Refresh then WL.Refresh() end end

local function Lose(p)
  lost[#lost + 1] = { kind = p.kind, id = p.id, auctionID = p.auctionID, units = p.units, cost = p.cost, at = GetTime() }
end
local function Found(kind, auctionID)
  local now = GetTime()
  for i = #lost, 1, -1 do
    local l = lost[i]
    if now - l.at > LATE then
      table.remove(lost, i)
    elseif l.kind == kind and (kind ~= "item" or l.auctionID == auctionID) then
      table.remove(lost, i)
      return l
    end
  end
end

local function Bought(id, units, cost)
  Print((L"Bought %d × %s for %s."):format(units, ItemLabel(id), WA.VC and WA.VC.Short and WA.VC.Short(cost) or tostring(cost)))
end

local Check

-- The purchase ended: ok true (bought), false (not), nil (no answer: may land later). The item is
-- searched again, unless quiet.
local function Done(ok, why, quiet)
  local p = buy.pending
  if not p then return end
  buy.pending = nil
  preview[p.which] = nil -- its auctions may be gone now
  if p.release then p.release() end
  if ok then
    Bought(p.id, p.units, p.cost)
    if p.which == "writ" then
      local r = RowOf(p.rowId)
      if r then Print(L"Craftsman's Writ bought. " .. WL.HandInText(r)) end
    end
  elseif ok == nil then
    Lose(p)
    Print(L"No answer to the purchase yet; if it goes through within a minute it is counted.")
  elseif why then
    Print(why)
  end
  if p.kind == "commodity" and not ok and not p.confirmed and C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then
    pcall(C_AuctionHouse.CancelCommoditiesPurchase)
  end
  buy.phase = nil
  if AHOpen() and not quiet then Check(p.which, p.rowId) else Refresh() end
end

local function Expect(p, seconds, fn)
  C_Timer.After(seconds, function() if buy.pending == p then fn() end end)
end

-- What the target's units cost in a live answer, cheapest listings first, yours left out.
local function PlanFor(t, res)
  if res.commodity then
    local left, cost = t.units, 0
    for _, r in ipairs(res.rows) do
      local avail = (r.qty or 0) - (r.own or 0)
      if avail > 0 and left > 0 then
        local take = math.min(avail, left)
        cost, left = cost + r.unit * take, left - take
      end
    end
    return { commodity = true, units = t.units - left, cost = cost, short = left }
  end
  for _, r in ipairs(res.rows) do
    if r.buyout and not r.own and (r.qty or 1) > 0 then
      return { units = 1, cost = r.buyout, auctionID = r.auctionID, short = 0 }
    end
  end
  return { units = 0, cost = 0, short = t.units }
end

local function OnLive(token, res, reason)
  if buy.token ~= token or buy.phase ~= "search" then return end
  if not res then
    buy.phase, buy.reason = "failed", reason
    Print((L"The price check got no answer (%s)."):format(tostring(reason)))
    return Refresh()
  end
  buy.plan, buy.phase = PlanFor(buy.target, res), "ready"
  Refresh()
end

-- A row was clicked: the writ's and the items' price are asked at once.
local function Preview(rowId)
  if not AHOpen() or Busy() then return end
  Line().Hold(HOLD)
  local r = RowOf(rowId)
  for _, which in ipairs({ "writ", "need" }) do
    local t = Target(r, which)
    preview[which] = nil
    if t then
      local p = { rowId = r.id, target = t }
      preview[which] = p
      if buy.which == which then buy.phase, buy.plan, buy.token = nil, nil, nil end
      Line().Search(t.id, function(res)
        if preview[which] ~= p then return end
        if res then p.plan, p.at = PlanFor(t, res), GetTime() else preview[which] = nil end
        Refresh()
      end, { priority = true })
    end
  end
end

-- The row click's price for a button, while it still fits what there is to buy and the button
-- has no check of its own.
local function Previewed(which, t)
  local p = preview[which]
  if not p or p.rowId ~= selected or p.target.id ~= t.id or p.target.units ~= t.units then return nil end
  if p.at and GetTime() - p.at > PREVIEW_AGE then preview[which] = nil return nil end -- too old: asked again
  if buy.which == which and buy.rowId == selected and buy.phase then return nil end
  return p
end

-- Search the target again (the live price); which: "writ" | "need".
function Check(which, rowId)
  if not AHOpen() then Print(L"Open the auction house for live prices.") return end
  if Busy() then return end
  local r = RowOf(rowId or selected)
  local t = Target(r, which)
  if not t then Refresh() return end
  preview[which] = nil
  local token = {}
  buy.token, buy.target, buy.plan, buy.reason, buy.pending = token, t, nil, nil, nil
  buy.which, buy.rowId, buy.phase = which, r.id, "search"
  Line().Search(t.id, function(res, reason) OnLive(token, res, reason) end, { priority = true })
  Refresh()
end

-- One click: the live check, then (gear) the purchase, or (stackable) the game's quote, then its
-- confirmation.
function WL.Buy(which)
  local AH = C_AuctionHouse
  if not AHOpen() then Print(L"Open the auction house to buy.") return end
  Line().Hold(HOLD)
  local p = buy.pending
  if buy.phase == "confirm" and p and buy.which == which then
    if p.total ~= p.shown or (p.moved and GetTime() - p.moved < SETTLE) then return Refresh() end
    if p.limit and p.total > p.limit then return Done(false, L"The price rose above the live search: nothing was bought.") end
    local money = GoldNow()
    if money and p.total > money then Print(L"Not enough gold") return end
    if AH.GetQuoteDurationRemaining then
      local left = Plain(AH.GetQuoteDurationRemaining())
      if type(left) == "number" and left <= 0 then return Done(false, L"The game's price ran out; checking the item again.") end
    end
    if not Line().CanAct() then Print(L"The auction house is busy, click again in a moment.") return end
    p.release = Line().Reserve()
    p.confirmed, p.cost = true, p.total
    buy.phase = "buying"
    if not pcall(AH.ConfirmCommoditiesPurchase, p.id, p.units) then return Done(false, L"The purchase did not go through.") end
    Expect(p, BUY_WAIT, function() Done(nil) end)
    return Refresh()
  end
  if Busy() then return end
  local t = Target(RowOf(selected), which)
  local seen = t and Previewed(which, t)
  if seen then
    if not seen.plan then return end -- still being asked
    buy.which, buy.rowId, buy.target, buy.plan, buy.phase, buy.token = which, selected, seen.target, seen.plan, "ready", nil
  end
  if buy.phase ~= "ready" or buy.which ~= which or not buy.plan or buy.rowId ~= selected then
    return Check(which) -- no price on the button yet: what it costs now
  end
  local plan
  plan, t = buy.plan, buy.target
  if plan.units == 0 or plan.short > 0 then return end
  local money = GoldNow()
  if money and plan.cost > money then Print(L"Not enough gold") return end
  if not Line().CanAct() then Print(L"The auction house is busy, click again in a moment.") return end
  if not plan.commodity then
    if not AH.PlaceBid then Print(L"This client cannot buy from an addon.") return end
    p = { kind = "item", id = t.id, auctionID = plan.auctionID, units = 1, cost = plan.cost, which = which, rowId = buy.rowId }
    p.release = Line().Reserve()
    buy.pending, buy.phase = p, "buying"
    if not pcall(AH.PlaceBid, plan.auctionID, plan.cost) then return Done(false, L"The purchase did not go through.") end
    Expect(p, BUY_WAIT, function() Done(nil) end)
  else
    if not (AH.StartCommoditiesPurchase and AH.ConfirmCommoditiesPurchase) then Print(L"This client cannot buy from an addon.") return end
    p = { kind = "commodity", id = t.id, units = plan.units, cost = plan.cost, which = which, rowId = buy.rowId,
      limit = math.floor(plan.cost * RISE) }
    p.release = Line().Reserve()
    buy.pending, buy.phase = p, "quote"
    -- the unit price the game's own buy frame passes: the average, rounded up
    if not pcall(AH.StartCommoditiesPurchase, p.id, p.units, math.ceil(plan.cost / plan.units)) then
      return Done(false, L"The purchase did not go through.")
    end
    Expect(p, BUY_WAIT, function() if buy.phase == "quote" then Done(false, L"No answer from the auction house; checking the item again.") end end)
  end
  Refresh()
end

-- The game's total for the units (again when it moves while you look).
local function OnPrice(_, total)
  local p = buy.pending
  total = Plain(total)
  if not p or p.kind ~= "commodity" or p.confirmed or type(total) ~= "number" then return end
  if p.release then p.release() p.release = nil end -- the quote waits for the player; the line is free
  local money = GoldNow()
  if money and total > money then return Done(false, L"Not enough gold") end
  if p.limit and total > p.limit then return Done(false, L"The price rose above the live search: nothing was bought.") end
  if p.total and p.total ~= total then
    p.moved = GetTime()
    C_Timer.After(SETTLE + 0.05, function() if buy.pending == p then Refresh() end end)
  end
  p.total = total
  buy.phase = "confirm"
  Refresh()
end

-- Leaving the row while its quote is held lets the quote go.
function WL.Select(id)
  if selected == id then return end
  selected = id
  preview = {}
  if buy.pending and buy.pending.kind == "commodity" and not buy.pending.confirmed then Done(false, nil, true) end
  buy.phase, buy.plan, buy.target, buy.token = nil, nil, nil, nil
end

WL.Preview = Preview

-- The button's text and whether it can be clicked, for which = "writ" | "need".
function WL.BuyState(which)
  local Short = WA.VC and WA.VC.Short or tostring
  local r = RowOf(selected)
  local title = which == "writ" and L"Buy the writ" or L"Buy the items"
  if not r then return title, false end
  local t = Target(r, which)
  if not t then return title .. " – " .. (r.done and L"done today" or L"you have it"), false end
  if not AHOpen() then return title, false end
  local can = true -- never greyed for a busy line: a click then says so, and the next one buys
  local p = buy.pending
  local function Offer(plan, bought)
    if plan.units == 0 then return title .. " – " .. L"not on the auction house", false end
    if plan.short > 0 then return (L"Only %d of %d on the auction house"):format(plan.units, bought.units), false end
    local money = GoldNow()
    local text = (L"Buy %d for %s"):format(plan.units, Short(plan.cost))
    if bought.expected and plan.cost > bought.expected * RISE then text = text .. " (" .. L"scan: " .. Short(bought.expected) .. ")" end
    return text, can and not (money and plan.cost > money)
  end
  local seen = not Busy() and Previewed(which, t)
  if seen then
    if not seen.plan then return L"Checking the price...", false end
    return Offer(seen.plan, seen.target)
  end
  if buy.which == which and buy.rowId == selected then
    if buy.phase == "confirm" and p then
      p.shown = p.total
      return (L"Confirm: %d for %s"):format(p.units, Short(p.total)), can
    elseif buy.phase == "search" then return L"Checking the price...", false
    elseif Busy() then return L"Buying...", false
    elseif buy.phase == "failed" then return title .. " – " .. L"try again", true
    elseif buy.phase == "ready" and buy.plan then
      return Offer(buy.plan, t)
    end
  end
  return title .. " (" .. L"check the price" .. ")", not Busy()
end

local function Build(f)
  local St = WA.Style
  local inset, y0 = f.inset, -f.top
  f.tier = St.Button(f, L"Tier: " .. L"all", 150, function()
    tierShown = (tierShown + 1) % 4
    offset = 0
    WL.Refresh()
  end)
  f.tier:SetPoint("TOPLEFT", inset, y0)
  f.live = St.Button(f, L"Live prices of the best 10", 200, function() WL.RequestLive() end)
  f.live:SetPoint("LEFT", f.tier, "RIGHT", 8, 0)
  -- the buy buttons sit under the first row, where the tier button is: always in sight
  f.buyWrit = St.Button(f, L"Buy the writ", 250, function() WL.Buy("writ") end)
  f.buyWrit:SetPoint("TOPLEFT", inset, y0 - 28)
  f.buyItem = St.Button(f, L"Buy the items", 250, function() WL.Buy("need") end)
  f.buyItem:SetPoint("LEFT", f.buyWrit, "RIGHT", 8, 0)
  f.hand = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
  f.hand:SetPoint("TOPLEFT", inset, y0 - 56)
  f.hand:SetPoint("RIGHT", f, "RIGHT", -(inset + 12), 0)
  f.hand:SetJustifyH("LEFT")
  f.hand:SetWordWrap(false)
  local headY = y0 - HEAD + 4
  f.heads = {}
  for i, c in ipairs(COLS) do
    local h = CreateFrame("Button", nil, f)
    h:SetHeight(18)
    local t = h:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
    t:SetAllPoints()
    t:SetJustifyH(c[3])
    t:SetText(St.Upper(c[1]))
    h.text, h.label = t, St.Upper(c[1])
    -- a click sorts by the column; again turns it round; a third time is the default order
    h:SetScript("OnClick", function()
      if sortCol ~= i then sortCol, sortDesc = i, false
      elseif not sortDesc then sortDesc = true
      else sortCol = nil end
      offset = 0
      WL.Refresh()
    end)
    h:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(WA.Fix(c[1]), 1, 0.82, 0)
      GameTooltip:AddLine(WA.Fix(c[4]), 1, 1, 1, true)
      GameTooltip:AddLine(WA.Fix(L"Click: sort by this column (again: the other way, a third time: the default order)."), 0.6, 0.8, 1, true)
      GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.heads[i] = h
  end

  f.rows, f.visible = {}, ROWS
  local function NewRow(i)
    local row = CreateFrame("Button", nil, f)
    row:SetHeight(ROW_H)
    local zebra = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    zebra:SetAllPoints()
    St.Tint(zebra, "hover", i % 2 == 0 and 0.035 or 0)
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    St.Tint(row.sel, "accent", 0.18)
    row.sel:Hide()
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    St.Tint(hl, "hover", 0.08)
    row.cells = {}
    for k, c in ipairs(COLS) do
      local t = row:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
      t:SetJustifyH(c[3])
      t:SetWordWrap(false)
      row.cells[k] = t
    end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(b, button) if b.data then WL.Click(b.data, button) end end)
    row:SetScript("OnEnter", Tooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.rows[i] = row
    return row
  end
  f.bar = St.ScrollBar(f, function(v)
    offset = v
    WL.Refresh()
  end)
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, delta)
    offset = St.Wheel(offset, delta, #rows, f.visible)
    WL.Refresh()
  end)
  f.status = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
  f.status:SetPoint("RIGHT", -(inset + 12), 0)
  f.status:SetJustifyH("LEFT")
  f.note = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
  f.note:SetPoint("BOTTOMLEFT", inset, St.Wow() and 16 or 8)
  f.note:SetPoint("RIGHT", -(inset + 12), 0)
  f.note:SetJustifyH("LEFT")
  f.note:SetText(L"A writ is a daily quest: open it, craft or buy what it asks for, and hand both to the customer. A click on a row selects it, searches it and checks both prices live; then the two buttons buy the writ and the items (stackable items ask for a second, confirming click). Prices come from the last scan and live searches; your skill and the travel are not counted.")
  f.onShow = function()
    WL.Refresh()
  end

  local rowsTop = f.top + HEAD + 18
  function f.Layout(w, h)
    local inner = w - 2 * inset
    local listW = inner - St.BAR - 4
    local cols = St.Columns(COLS, listW, 4)
    for i, hd in ipairs(f.heads) do
      hd:SetWidth(cols[i].w)
      hd:SetPoint("TOPLEFT", inset + cols[i].x, headY)
    end
    local before = f.visible
    f.visible = math.max(1, math.floor((h - rowsTop - 10 - BOTTOM) / ROW_H))
    for i = 1, f.visible do
      local row = f.rows[i] or NewRow(i)
      row:SetWidth(listW)
      row:SetPoint("TOPLEFT", inset, -(rowsTop + (i - 1) * ROW_H))
      for k, t in ipairs(row.cells) do
        t:SetPoint("LEFT", cols[k].x, 0)
        t:SetWidth(cols[k].w)
      end
    end
    for i = f.visible + 1, #f.rows do f.rows[i]:Hide() end
    f.bar:SetPoint("TOPRIGHT", -inset, -rowsTop)
    f.bar:SetHeight(f.visible * ROW_H)
    f.status:SetPoint("TOPLEFT", inset, -(rowsTop + f.visible * ROW_H + 10))
    if f.visible ~= before then WL.Refresh() end
  end
  f.minHeight = HEAD + 18 + MIN_ROWS * ROW_H + 10 + BOTTOM
  return HEAD + 18 + ROWS * ROW_H + 10 + BOTTOM
end

function WL.BuildPanel(p)
  frame = p
  return Build(p)
end

function WL.Toggle() WA.Vendor.Toggle("writs") end

---------------------------------------------------------------------------
-- measuring: the reputation of a hand-in and what a coin pouch held (WA-040)
---------------------------------------------------------------------------
local WINDOW = 4        -- seconds between the hand-in and its reputation message / its pouch
local OPEN_WINDOW = 10  -- seconds after a pouch left the bags in which the money is its content
local SAMPLES = 20      -- pouch measurements kept per tier
local turn, lastRep, bagCounts, opened, moneyBefore = nil, nil, nil, nil, nil

local TierOf = {}
for _, w in ipairs(data) do TierOf[w[2]] = w[3] end

-- The reputation message is "... increased by 75"; the game's own text gives its shape.
local repPattern
local function RepAmount(msg)
  if type(msg) ~= "string" then return nil end
  if not repPattern and FACTION_STANDING_INCREASED then
    local esc = FACTION_STANDING_INCREASED:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    repPattern = esc:gsub("%%s", ".+"):gsub("%%d", "(%%d+)")
  end
  local n = repPattern and msg:match("^" .. repPattern .. "$")
  return tonumber(n) or tonumber(msg:match("by (%d+)"))
end

local function SaveRep(tier, amount)
  if not (tier and amount and amount > 0) then return end
  local m = Meas()
  m.rep[tier] = amount
  m.repAt = time()
end

local function Bags()
  local t = {}
  local C = C_Container
  if not (C and C.GetContainerNumSlots) then return t end
  local last = NUM_BAG_SLOTS or 4
  local reagent = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if type(reagent) == "number" and reagent > last then last = reagent end
  for bag = 0, last do
    for slot = 1, Plain(C.GetContainerNumSlots(bag)) or 0 do
      local info = C.GetContainerItemInfo(bag, slot)
      local id = type(info) == "table" and Plain(info.itemID)
      local n = type(info) == "table" and Plain(info.stackCount)
      if type(id) == "number" and type(n) == "number" then t[id] = (t[id] or 0) + n end
    end
  end
  return t
end

-- A coin pouch is learned from what arrives in the bags with a hand-in; one that leaves the bags
-- opens, and the money that comes in right after is its content (the median of the last SAMPLES).
local function OnBags()
  local now = Bags()
  local m = Meas()
  if bagCounts then
    for id, n in pairs(now) do
      if turn and GetTime() - turn.at <= WINDOW and n > (bagCounts[id] or 0) and not m.pouchIds[id] then
        local name = GetItemInfo(id)
        if type(name) == "string" and name:lower():find("coin pouch", 1, true) then m.pouchIds[id] = turn.tier end
      end
    end
    for id, before in pairs(bagCounts) do
      local tier = m.pouchIds[id]
      if tier and (now[id] or 0) < before then
        opened = { tier = tier, at = GetTime() }
        moneyBefore = moneyBefore or GoldNow()
      end
    end
  end
  bagCounts = now
end

local function OnMoney()
  local money = GoldNow()
  local before = moneyBefore
  moneyBefore = money
  if not (opened and money and before) then return end
  if GetTime() - opened.at > OPEN_WINDOW then opened = nil return end
  local gain = money - before
  if gain <= 0 then return end
  local m = Meas()
  local list = m.pouch[opened.tier] or {}
  list[#list + 1] = gain
  while #list > SAMPLES do table.remove(list, 1) end
  m.pouch[opened.tier] = list
  opened = nil
end

---------------------------------------------------------------------------
-- events
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local pending = false
ev:SetScript("OnEvent", function(_, event, a, b, c)
  local function Safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
  if event == "QUEST_TURNED_IN" then
    -- where this writ was handed in, for its tooltip
    for _, w in ipairs(data) do
      if w[2] == a then
        local zone = GetZoneText and GetZoneText()
        if zone and zone ~= "" then Zones()[a] = zone end
      end
    end
    if TierOf[a] then
      turn = { quest = a, tier = TierOf[a], at = GetTime() }
      if lastRep and GetTime() - lastRep.at <= WINDOW then SaveRep(turn.tier, lastRep.amount) lastRep = nil end
    end
  elseif event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
    local amount = RepAmount(a)
    if amount then
      if turn and GetTime() - turn.at <= WINDOW then
        SaveRep(turn.tier, amount)
      else
        lastRep = { amount = amount, at = GetTime() }
      end
    end
  elseif event == "QUEST_ACCEPTED" then
    -- the writ's quest is in your log: its marker names where to hand it in
    local quest = type(b) == "number" and b or a
    if TierOf[quest] then Print(WL.HandInText({ quest = quest })) end
  elseif event == "BAG_UPDATE_DELAYED" then
    Safe(OnBags)
  elseif event == "PLAYER_MONEY" then
    Safe(OnMoney)
  elseif event == "COMMODITY_PRICE_UPDATED" then
    Safe(OnPrice, a, b)
  elseif event == "COMMODITY_PRICE_UNAVAILABLE" then
    local p = buy.pending
    if p and p.kind == "commodity" and not p.confirmed then Done(false, L"The game cannot hold that price now; checking the item again.") end
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" then
    local p = buy.pending
    if p and p.kind == "commodity" and p.confirmed then
      Done(true)
    else
      local l = Found("commodity")
      if l then Bought(l.id, l.units, l.cost) Refresh() end
    end
  elseif event == "COMMODITY_PURCHASE_FAILED" then
    local p = buy.pending
    if p and p.kind == "commodity" and p.confirmed then
      Done(false, L"The purchase did not go through: the auctions were gone.")
    else
      Found("commodity")
    end
  elseif event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
    local auctionID = Plain(a)
    local p = buy.pending
    if p and p.kind == "item" and auctionID == p.auctionID then
      Done(true)
    else
      local l = Found("item", auctionID)
      if l then Bought(l.id, l.units, l.cost) Refresh() end
    end
  elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
    local p = buy.pending
    if p and (p.kind == "item" or p.confirmed or buy.phase == "quote") then
      Done(false, L"The purchase did not go through: the auctions were gone.")
    end
  elseif event == "AUCTION_HOUSE_CLOSED" then
    -- a held quote goes with the window; a confirmed purchase may still land (LATE)
    local p = buy.pending
    if p then
      buy.pending = nil
      if p.kind == "item" or p.confirmed then Lose(p) end
    end
    buy.phase, buy.plan, buy.token = nil, nil, nil
    preview = {}
  end
  -- live prices, bags or quests changed: drawn again once, a moment later
  if not pending and Open() then
    pending = true
    C_Timer.After(1, function() pending = false WL.Refresh() end)
  end
end)
for _, e in ipairs({ "QUEST_TURNED_IN", "BAG_UPDATE_DELAYED", "QUEST_ACCEPTED", "COMMODITY_SEARCH_RESULTS_UPDATED",
  "ITEM_SEARCH_RESULTS_UPDATED", "CHAT_MSG_COMBAT_FACTION_CHANGE", "PLAYER_MONEY", "COMMODITY_PRICE_UPDATED",
  "COMMODITY_PRICE_UNAVAILABLE", "COMMODITY_PURCHASE_SUCCEEDED", "COMMODITY_PURCHASE_FAILED",
  "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR", "AUCTION_HOUSE_CLOSED" }) do
  pcall(ev.RegisterEvent, ev, e)
end

if WA.AHLine and WA.AHLine.OnChange then WA.AHLine.OnChange(function() if Open() then WL.Refresh() end end) end

WA.Command("writs", function(rest)
  local arg = (rest or ""):lower():match("^pouch%s*(%a*)")
  if arg then
    if arg == "on" or arg == "off" then WL.SetPouch(arg == "on") end
    Print((L"Coin pouch subtracted from the prices: %s."):format(PouchOn() and L"on" or L"off"))
    for t = 1, 3 do
      local v, n = WL.Pouch(t)
      Print(("  %s: %s"):format(TIER[t], v and ((L"%s (median of %d)"):format(WA.VC and WA.VC.Short and WA.VC.Short(v) or tostring(v), n)) or L"not measured yet"))
    end
    return
  end
  WL.Toggle()
end, L"/wa writs [pouch on | off] – AH » vendor, Writs: what a point of reputation costs through each Craftsman's Writ; pouch: subtract the measured coin pouch")

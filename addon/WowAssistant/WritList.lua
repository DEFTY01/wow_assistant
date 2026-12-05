-- Waystone: Craftsman's Writs, the "Writs" tab of the AH » vendor window: what one point of
-- reputation costs through each writ. A writ's price is the writ itself plus the items it asks
-- for, from the last full auction house scan (and the live searches since); your own auctions
-- are left out. The writ data is Writs.lua (scripts/build-writs.mjs).

local _, WA = ...
local WL = {}
WA.Writs = WL
local L, Print = WA.L, WA.Print
local data = WowAssistantWrits or {}

local ROWS, MIN_ROWS, ROW_H, HEAD, BOTTOM = 15, 5, 20, 40, 100
local LIVE_TOP = 10 -- the live price button asks for this many writs
local TIER = WA.LR { L"Journeyman", L"Expert", L"Artisan" }

local frame
local rows, offset, tierShown = {}, 0, 0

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

local function Flag(fn, quest)
  if not fn then return false end
  local ok, yes = pcall(fn, quest)
  return ok and yes == true
end

-- The list: writs you can still do and can price first, cheapest point first; then the ones with a
-- price missing; the ones handed in today last. tier: 1..3, or 0 for all.
function WL.List(tier)
  local out = {}
  local Q = C_QuestLog or {}
  for _, w in ipairs(data) do
    local id, quest, t, rep, need, count, name = w[1], w[2], w[3], w[4], w[5], w[6], w[7]
    if not tier or tier == 0 or tier == t then
      local r = { id = id, quest = quest, tier = t, rep = rep, need = need, count = count, name = name }
      r.writ, r.item = WL.Cost(id, 1), WL.Cost(need, count)
      r.hasWrit = Count(id) > 0 or Flag(Q.IsOnQuest, quest)
      r.hasItem = Count(need) >= count
      r.done = Flag(Q.IsQuestFlaggedCompleted, quest)
      if r.writ and r.item then
        r.total = r.writ + r.item
        r.perRep = r.total / rep
      end
      r.group = r.done and 3 or r.total and 1 or 2
      out[#out + 1] = r
    end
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
  { L"Rep", 44, "RIGHT", L"Reputation with your trading company for handing it in (once a day per writ)." },
  { L"Writ", 74, "RIGHT", L"The cheapest writ on the auction house. +: you have it, or its quest." },
  { L"Items", 80, "RIGHT", L"The items it asks for, from the cheapest listings up. +: you have enough." },
  { L"Total", 80, "RIGHT", L"Writ plus items." },
  { L"Per rep", 70, "RIGHT", L"Total divided by the reputation. The coin pouch you get back is not subtracted." },
}

local function Texts(r)
  local plus = "|cff40ff40+|r"
  local label = r.name .. (r.count > 1 and (" ×" .. r.count) or "")
  if r.done then label = "|cff66ccff" .. L"done today" .. "|r |cff888888" .. label .. "|r"
  elseif r.hasWrit and r.hasItem then label = plus .. " " .. label end
  return { label, TIER[r.tier] or "", r.rep, (r.hasWrit and plus or "") .. Money(r.writ),
    (r.hasItem and plus or "") .. Money(r.item), Money(r.total), Money(r.perRep) }
end

function WL.Refresh()
  if not Open() then return end
  rows = WL.List(tierShown)
  offset = math.min(offset, math.max(0, #rows - frame.visible))
  frame.tier:SetText(L"Tier: " .. (tierShown == 0 and L"all" or TIER[tierShown]))
  for i = 1, frame.visible do
    local row, r = frame.rows[i], rows[offset + i]
    if not row then break end
    row.data = r
    if r then
      for k, text in ipairs(Texts(r)) do row.cells[k]:SetText(text) end
      row:Show()
    else
      row:Hide()
    end
  end
  frame.bar:Set(offset, #rows, frame.visible)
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

local function Tooltip(row)
  local r = row.data
  if not r then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(WritName(r), 0, 0.44, 0.87)
  GameTooltip:AddLine(WA.Fix(r.name .. " ×" .. r.count .. " (" .. L"you have " .. Count(r.need) .. ")"), 1, 1, 1)
  local zone = Zones()[r.quest]
  GameTooltip:AddLine(WA.Fix(zone and (L"You handed it in at: " .. zone) or L"Where to hand it in: the map shows it once you took the quest."), 0.8, 0.8, 0.8, true)
  GameTooltip:AddLine(WA.Fix(L"Click: search the writ on the auction house. Right click: search the item."), 0.6, 0.8, 1, true)
  GameTooltip:Show()
end

function WL.Click(r, button)
  local name = button == "RightButton" and ((GetItemInfo(r.need)) or r.name) or WritName(r)
  if not WA.SearchAH(name) then Print(L"Open the auction house to search it.") end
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
  local headY = y0 - HEAD + 4
  f.heads = {}
  for i, c in ipairs(COLS) do
    local h = CreateFrame("Button", nil, f)
    h:SetHeight(18)
    local t = h:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
    t:SetAllPoints()
    t:SetJustifyH(c[3])
    t:SetText(St.Upper(c[1]))
    h:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(WA.Fix(c[1]), 1, 0.82, 0)
      GameTooltip:AddLine(WA.Fix(c[4]), 1, 1, 1, true)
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
  f.note:SetText(L"A writ is a daily quest: open it, craft or buy what it asks for, and hand both to the customer. Buy on the auction house yourself: a click on a row searches it. Prices come from the last scan and live searches; your skill and the travel are not counted.")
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

local ev = CreateFrame("Frame")
local pending = false
ev:SetScript("OnEvent", function(_, event, a)
  if event == "QUEST_TURNED_IN" then
    -- where this writ was handed in, for its tooltip
    for _, w in ipairs(data) do
      if w[2] == a then
        local zone = GetZoneText and GetZoneText()
        if zone and zone ~= "" then Zones()[a] = zone end
      end
    end
  end
  -- live prices, bags or quests changed: drawn again once, a moment later
  if not pending and Open() then
    pending = true
    C_Timer.After(1, function() pending = false WL.Refresh() end)
  end
end)
for _, e in ipairs({ "QUEST_TURNED_IN", "BAG_UPDATE_DELAYED", "QUEST_ACCEPTED", "COMMODITY_SEARCH_RESULTS_UPDATED",
  "ITEM_SEARCH_RESULTS_UPDATED" }) do
  pcall(ev.RegisterEvent, ev, e)
end

WA.Command("writs", function() WL.Toggle() end, L"/wa writs – AH » vendor, Writs: what a point of reputation costs through each Craftsman's Writ")

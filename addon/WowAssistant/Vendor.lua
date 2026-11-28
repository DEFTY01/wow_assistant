-- Waystone: the AH → vendor window.
--
-- One window, two tabs, both about selling to a merchant for more than the auction house asks:
--   * "Craft & sell" (VendorCraft.lua): buy the materials, craft, sell the product;
--   * "Buy & resell" (Flip.lua): buy an auction below the merchant price and sell it as it is.
-- Both live on the auction house's prices, so the row on top runs the full auction house scan
-- (/wa ah) and says where it stands: downloading, reading, loading the merchant prices, or when
-- the server allows the next one.
--
-- /wa vendor and /wa flip open the window on their tab; at the auction house there is a button.
-- The grip in the bottom right corner resizes it: the lists show as many rows as fit, and the
-- wide columns take the room.

local _, WA = ...
local L = WA.L
local V = {}
WA.Vendor = V

local W = 900       -- the default width; the default height fits each tab's usual rows
local MIN_W = 800   -- narrower, the filters of Craft & sell would run into each other
local POLL = 0.5 -- seconds between looks at the scan while the window is open
local TABS = WA.LR {
  { "craft", L"Craft & sell" },
  { "flip", L"Buy & resell" },
}

local host, tabs, current, entered
local panels = {}
local need, minH = 0, 0 -- the default height and the least one

local function AHOpen() return WA.AHLine and WA.AHLine.IsOpen() end

-- The tab that was open last runs its leave work (Flip: cancel a purchase, let searches go) once.
local function Enter()
  local p = panels[current]
  entered = current
  if p and p.onShow then p.onShow() end
end
local function Leave()
  local p = entered and panels[entered]
  entered = nil
  if p and p.onHide then p.onHide() end
end

local function Place()
  host:ClearAllPoints()
  if AHOpen() and AuctionHouseFrame and AuctionHouseFrame:IsShown() then
    host:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 4, 0)
  else
    host:SetPoint("CENTER")
  end
end

-- What the scan row says, and whether its button can start a scan now.
local function Status()
  local s = WA.AHScan and WA.AHScan.State() or {}
  local loading = WA.Flip and WA.Flip.Loading and WA.Flip.Loading()
  if s.phase == "wait" then return (L"Downloading every auction... (%d s)"):format(s.t or 0), false end
  if s.phase == "settle" then return (L"%d auctions arrived, waiting for the rest..."):format(s.n or 0), false end
  if s.phase == "scan" then return (L"Reading the auctions: %d / %d"):format(s.i or 0, s.n or 0), false end
  if s.phase == "pending" or s.phase == "detail" then return L"Reading the data of the gear...", false end
  if s.phase == "slow" then
    return (L"Slow scan, gear only (it does not fill Buy & resell): %d / %d"):format(s.i or 0, s.n or 0), false
  end
  if loading then return (L"Loading the merchant prices, items left: %d"):format(loading), false end
  if not AHOpen() then return L"Open the auction house to scan it.", false end
  if s.ready then return (L"The full list from %s is here: click to read it."):format(date("%H:%M", s.ready)), true end
  if (s.left or 0) > 0 then
    return (L"Next full scan in %d min: the server allows one every 15 minutes."):format(math.ceil(s.left / 60)), false
  end
  return L"Ready: one full scan reads every auction.", true
end

function V.Update()
  if not host or not host:IsShown() then return end
  local text, can = Status()
  host.status:SetText(text)
  host.scan:SetEnabled(can and true or false)
end

-- Lays both tabs out for the window's size (the hidden one too, so switching shows it right).
local function Relayout(w, h)
  w, h = tonumber(w) or W, tonumber(h) or need
  host.size = { w = w, h = h }
  for _, t in ipairs(TABS) do
    local p = panels[t[1]]
    if p and p.Layout then p.Layout(w, h) end
  end
end

local function Bounds()
  local sw, sh = tonumber(UIParent:GetWidth()) or 0, tonumber(UIParent:GetHeight()) or 0
  return MIN_W, minH, math.max(MIN_W, sw), math.max(minH, sh)
end

-- The saved size, or the default one, kept within what fits.
local function ApplySize(size)
  local minW, minH2, maxW, maxH = Bounds()
  local w = math.max(minW, math.min(maxW, size and tonumber(size.w) or W))
  local h = math.max(minH2, math.min(maxH, size and tonumber(size.h) or need))
  host:SetSize(w, h)
  Relayout(w, h)
end

local BUILD = {
  craft = function(p) return WA.VC and WA.VC.BuildPanel and WA.VC.BuildPanel(p) end,
  flip = function(p) return WA.Flip and WA.Flip.BuildPanel and WA.Flip.BuildPanel(p) end,
}

local function Build()
  if host then return end
  local St = WA.Style
  host = St.Window("WowAssistantVendorFrame", W, 200, L"AH → vendor")
  tabs = St.Tabs(host, TABS, function(id) V.Show(id) end)
  -- the scan row: right of the tabs when they are buttons on top, else on its own
  local y = host.top
  host.scan = St.Button(host, L"Full AH scan", 140, function()
    WA.Dispatch("ah")
    V.Update()
  end)
  host.scan:SetPoint("TOPLEFT", host.inset + (tabs.height > 0 and #TABS * 116 + 12 or 0), -y)
  host.scan:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(WA.Fix(L"Full AH scan"), 1, 0.82, 0)
    GameTooltip:AddLine(WA.Fix(L"Downloads every auction at once (the server allows it once every 15 minutes, for every addon together). Both tabs use it. When another addon downloaded the list, Waystone reads that one."), 1, 1, 1, true)
    GameTooltip:AddLine(WA.Fix(L"Command: " .. "/wa ah"), 0.6, 0.8, 1)
    GameTooltip:Show()
  end)
  host.scan:HookScript("OnLeave", function() GameTooltip:Hide() end)
  host.status = host:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
  host.status:SetPoint("LEFT", host.scan, "RIGHT", 10, 0)
  host.status:SetPoint("RIGHT", host, "RIGHT", -host.inset, 0)
  host.status:SetJustifyH("LEFT")
  host.status:SetWordWrap(false)
  local body = y + math.max(tabs.height, 24) + 8

  for _, t in ipairs(TABS) do
    local p = CreateFrame("Frame", nil, host)
    p:SetAllPoints(host)
    p.inset, p.top, p.close, p.host = host.inset, body, host.close, host
    p:Hide()
    panels[t[1]] = p
    local h = body + (BUILD[t[1]](p) or 60)
    need = math.max(need, h)
    minH = math.max(minH, tonumber(p.minHeight) and body + p.minHeight or h)
  end
  -- resizing: from the bottom right corner, within the screen; the size is kept
  local minW, minH2, maxW, maxH = Bounds()
  if host.SetResizeBounds then
    host:SetResizeBounds(minW, minH2, maxW, maxH)
  elseif host.SetMinResize then
    host:SetMinResize(minW, minH2)
    host:SetMaxResize(maxW, maxH)
  end
  St.ResizeGrip(host, function()
    if WA.db and host.size then
      WA.db.vendorSize = { w = math.floor(host.size.w + 0.5), h = math.floor(host.size.h + 0.5) }
    end
  end, function()
    if WA.db then WA.db.vendorSize = nil end
    ApplySize(nil)
  end)
  host:SetScript("OnSizeChanged", function(_, w, h) Relayout(w, h) end)
  ApplySize(WA.db and WA.db.vendorSize)
  host:SetScript("OnHide", function()
    if host.sizing == true then
      host.sizing = nil
      host:StopMovingOrSizing()
    end
    Leave()
  end)
  local wait = 0
  host:SetScript("OnUpdate", function(_, elapsed)
    wait = wait + (elapsed or 0)
    if wait < POLL then return end
    wait = 0
    V.Update()
  end)
  host:Hide()
end

-- Opens the window on a tab ("craft" or "flip"; nil: the one open last time).
function V.Show(id)
  Build()
  if not panels[id] then id = current or (WA.db and WA.db.vendorTab) end
  if not panels[id] then id = TABS[1][1] end
  local open = host:IsShown()
  if open and id == current then return end
  if open then Leave() end
  current = id
  if WA.db then WA.db.vendorTab = id end
  for k, p in pairs(panels) do p:SetShown(k == id) end
  tabs.Select(id)
  if not open then
    Place()
    host:Show()
  end
  Enter()
  V.Update()
end

function V.Toggle(id)
  if host and host:IsShown() and (id == nil or id == current) then
    Leave()
    host:Hide()
    return
  end
  V.Show(id)
end

-- Whether the window is open (on that tab, when one is named).
function V.IsOpen(id)
  return host ~= nil and host:IsShown() and (id == nil or id == current) or false
end

function V.Frame() Build() return host, panels end

-- The default size and the least one.
function V.Sizes() Build() return W, need, MIN_W, minH end

---------------------------------------------------------------------------
-- the auction house: one button for the window, and the window moves next to it
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local ahButton
ev:SetScript("OnEvent", function(_, event)
  if event == "AUCTION_HOUSE_SHOW" then
    if not ahButton and AuctionHouseFrame then
      ahButton = CreateFrame("Button", nil, AuctionHouseFrame, "UIPanelButtonTemplate")
      ahButton:SetSize(120, 22)
      ahButton:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -30, -1)
      ahButton:SetText(WA.Fix(L"AH → vendor")) -- the game's font has no arrow
      ahButton:SetScript("OnClick", function() V.Toggle() end)
    end
    if host and host:IsShown() then Place() end
  end
  V.Update()
end)
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end

-- WoW Assistant: the main window (/wa). The web app's pages in game:
--   Haditerv     plan.ts        what to buy, learn, farm and craft with the gold you have
--   Harc         combat.ts      the recorded fights: score, abilities, advice
--   Felszerelés  gear.ts        the next upgrade for every slot, buffs and consumables
--   Mesterségek  planRoutes     the cheapest way to skill each profession
--   Talentek     (WA-034)       the talent trees, a plan and what each talent is worth with your gear
--
-- Layout: a side menu (character, pages, the addon's other windows) and the page on the right.
-- A page shows the few numbers that matter as cards, then sections. Only the important sections
-- are open, tables show their key columns and first rows; the rest is one click away (open a
-- section, "Több oszlop", "Mutasd mind"), and the search box filters every table of the page.
-- Which sections are open and which show more columns is remembered.

local _, WA = ...
local GetItemInfo, GetItemInfoInstant = WA.GetItemInfo, WA.GetItemInfoInstant
local L = WA.L
local UI = {}
WA.UI = UI
local G = WA.Game

local W, H = 1000, 640
local NAV_W = 190
local ROW_H = 20
local GAP = 8          -- between table columns
local ROWS_SHOWN = 8   -- rows before "Mutasd mind"
local ROWS_MAX = 200
local CONTENT_W = 700  -- the page's width: set by the window's size
local CONTENT_MIN = 570 -- narrower, the talent trees would not fit side by side

---------------------------------------------------------------------------
-- formatting
---------------------------------------------------------------------------
local HEX = WA.Style.HEX
local function Color(hex, s) return "|cff" .. hex .. tostring(s) .. "|r" end
local function Muted(s) return Color(HEX.muted, s) end
local function Money(c)
  if not c then return Muted("–") end
  local neg = c < 0
  c = math.floor(math.abs(c) + 0.5)
  local g, s, k = math.floor(c / 10000), math.floor(c % 10000 / 100), c % 100
  local t
  if g > 0 then t = ("%d|cffffd700g|r %02d|cffc7c7cfs|r"):format(g, s)
  elseif s > 0 then t = ("%d|cffc7c7cfs|r %02d|cffeda55fc|r"):format(s, k)
  else t = ("%d|cffeda55fc|r"):format(k) end
  return neg and ("-" .. t) or t
end
local function F1(n) return n and ("%.1f"):format(n) or "–" end
local function Pct(n) return n and (("%.1f%%"):format(n)) or "–" end
local function Gain(g) return g and Color(HEX.good, ("+%.1f"):format(g)) or "–" end
local QCOLOR = { POOR = "9d9d9d", COMMON = "ffffff", UNCOMMON = "1eff00", RARE = "0070dd", EPIC = "a335ee", LEGENDARY = "ff8000" }
local QNUM = { [0] = "POOR", "COMMON", "UNCOMMON", "RARE", "EPIC", "LEGENDARY" }
local function Item(name, quality)
  if type(quality) == "number" then quality = QNUM[quality] end
  return "|cff" .. (QCOLOR[quality or "COMMON"] or "ffffff") .. (name or "?") .. "|r"
end
local function Plain(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
UI.Money, UI.Item = Money, Item

-- cell: plain text, or { text, sort value }
local function Cell(text, value) return { text, value } end

---------------------------------------------------------------------------
-- state
---------------------------------------------------------------------------
local frame
UI.tab = "plan"
UI.filter = ""
UI.sort = {}       -- table id -> { column, direction }
UI.more = {}       -- table id -> true: every row (this session)
UI.target = 300    -- profession route target
UI.cache = {}      -- tab -> blocks (cleared by Refresh)
UI.head = {}       -- tab -> { title, subtitle } (set by the page)

local function State()
  WA.db.ui = WA.db.ui or {}
  local s = WA.db.ui
  s.open, s.detail = s.open or {}, s.detail or {}
  return s
end

local PAGES = WA.LR {
  { "plan", L"Plan", "Interface\\Icons\\INV_Misc_Map_01" },
  { "combat", L"Combat", "Interface\\Icons\\Ability_Rogue_Eviscerate" },
  { "gear", L"Gear", "Interface\\Icons\\INV_Chest_Leather_09" },
  { "pet", "Pet", "Interface\\Icons\\Ability_Hunter_BeastTaming", class = "HUNTER" },
  { "prof", L"Professions", "Interface\\Icons\\Trade_Engineering" },
  { "talent", L"Talents", "Interface\\Icons\\Ability_Marksmanship" },
  { "farm", L"Farming", "Interface\\Icons\\INV_Misc_Coin_01" },
  { "session", L"Session", "Interface\\Icons\\INV_Misc_PocketWatch_01" },
}
local WINDOWS = WA.LR {
  { L"AH » vendor", "Interface\\Icons\\INV_Misc_Coin_02", function() UI.ToggleView("vendor") end, view = "vendor" },
  { "Chronicle", "Interface\\Icons\\INV_Misc_Book_09", function() UI.ToggleView("chronicle") end, view = "chronicle" },
  { L"Options", "Interface\\Icons\\INV_Misc_Gear_01", function() UI.ToggleView("options") end, view = "options" },
}

---------------------------------------------------------------------------
-- pooled widgets (the page is redrawn from blocks; frames are reused)
---------------------------------------------------------------------------
local pools, used = {}, {}
local function Acquire(kind, make)
  pools[kind] = pools[kind] or {}
  used[kind] = (used[kind] or 0) + 1
  local o = pools[kind][used[kind]]
  if not o then
    o = make()
    pools[kind][used[kind]] = o
  end
  o:ClearAllPoints()
  o:Show()
  return o
end

local function Text(parent, font)
  local t = Acquire("text", function()
    local fs = parent:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    return fs
  end)
  t:SetFontObject(font or "WowAssistantFontHighlightSmall")
  t:SetWordWrap(true)
  return t
end

local function Height(fs, fallback)
  local h = tonumber(fs:GetStringHeight())
  return (h and h > 0) and h or fallback
end

local function Fill(tex, r, g, b, a) tex:SetColorTexture(r, g, b, a) return tex end
local function Tint(tex, kind, a) return WA.Style.Tint(tex, kind, a) end

---------------------------------------------------------------------------
-- the window
---------------------------------------------------------------------------
local function NavButton(parent, label, icon, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(NAV_W - 16, 34)
  b.sel = Tint(b:CreateTexture(nil, "BACKGROUND"), "accent", 0.13)
  b.sel:SetAllPoints()
  b.bar = Tint(b:CreateTexture(nil, "ARTWORK"), "accent", 0.9)
  b.bar:SetPoint("TOPLEFT")
  b.bar:SetPoint("BOTTOMLEFT")
  b.bar:SetWidth(3)
  local hl = Tint(b:CreateTexture(nil, "HIGHLIGHT"), "hover", 0.07)
  hl:SetAllPoints()
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(24, 24)
  b.icon:SetPoint("LEFT", 10, 0)
  b.icon:SetTexture(icon)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.label = b:CreateFontString(nil, "OVERLAY", "WowAssistantFontNav")
  b.label:SetPoint("LEFT", b.icon, "RIGHT", 10, 0)
  b.label:SetPoint("RIGHT", -6, 0)
  b.label:SetJustifyH("LEFT")
  b.label:SetWordWrap(false)
  b.label:SetText(label)
  b:SetScript("OnClick", onClick)
  function b:SetSelected(on)
    self.sel:SetShown(on)
    self.bar:SetShown(on)
    self.label:SetFontObject(on and "WowAssistantFontHeader" or "WowAssistantFontNav")
  end
  b:SetSelected(false)
  return b
end

local function Build()
  local St = WA.Style
  local f = St.Window("WowAssistantMainFrame", W, H, "Waystone")
  local inset, top = f.inset, f.top

  -- language switch: English / Hungarian; the choice reloads the interface
  local lang = St.Button(f, WA.lang == "hu" and "HU" or "EN", 36, function() WA.SetLanguage(WA.lang == "hu" and "en" or "hu") end)
  lang:SetPoint("RIGHT", f.close, "LEFT", -2, 0)
  lang:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(WA.Fix(L"Language: English. Click: Hungarian, a partial translation (reloads the interface)."), 1, 1, 1, true)
    GameTooltip:Show()
  end)
  lang:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.lang = lang

  -- the Options window (every setting the /wa commands switch)
  local opt = St.Button(f, "", 24, function() UI.ToggleView("options") end)
  opt:SetPoint("RIGHT", lang, "LEFT", -2, 0)
  local gear = opt:CreateTexture(nil, "ARTWORK")
  gear:SetSize(16, 16)
  gear:SetPoint("CENTER")
  gear:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
  gear:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  opt:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(WA.Fix(L"Options"), 1, 1, 1)
    GameTooltip:Show()
  end)
  opt:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f.options = opt

  -- side menu: who, the pages, the other windows
  local nav = CreateFrame("Frame", nil, f, "BackdropTemplate")
  nav:SetPoint("TOPLEFT", inset, -top)
  nav:SetPoint("BOTTOMLEFT", inset, inset)
  nav:SetWidth(NAV_W)
  St.Panel(nav, St.C.panel, St.C.edge, 0.3)
  f.portrait = nav:CreateTexture(nil, "ARTWORK")
  f.portrait:SetSize(46, 46)
  f.portrait:SetPoint("TOPLEFT", 10, -12)
  local ring = nav:CreateTexture(nil, "OVERLAY")
  ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  ring:SetSize(80, 80)
  ring:SetPoint("TOPLEFT", f.portrait, "TOPLEFT", -6, 5)
  if St.Rune() then
    -- the rune style's ring glows blue
    if ring.SetDesaturated then ring:SetDesaturated(true) end
    ring:SetVertexColor(St.T.accent[1], St.T.accent[2], St.T.accent[3])
  end
  f.name = nav:CreateFontString(nil, "OVERLAY", "WowAssistantFontHeader")
  f.name:SetPoint("TOPLEFT", f.portrait, "TOPRIGHT", 10, -2)
  f.name:SetPoint("RIGHT", -8, 0)
  f.name:SetJustifyH("LEFT")
  f.name:SetWordWrap(false)
  f.level = nav:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
  f.level:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
  f.money = nav:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
  f.money:SetPoint("TOPLEFT", f.level, "BOTTOMLEFT", 0, -3)

  local y = -76
  local rule = Tint(nav:CreateTexture(nil, "ARTWORK"), "rule", 0.25)
  rule:SetHeight(1)
  rule:SetPoint("TOPLEFT", 8, y)
  rule:SetPoint("TOPRIGHT", -8, y)
  y = y - 8
  f.nav = {}
  for _, p in ipairs(PAGES) do
    if not p.class or p.class == G.Class() then
      local b = NavButton(nav, p[2], p[3], function() UI.Show(p[1]) end)
      b:SetPoint("TOPLEFT", 8, y)
      f.nav[p[1]] = b
      y = y - 36
    end
  end
  y = y - 10
  local other = nav:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
  other:SetPoint("TOPLEFT", 14, y)
  other:SetText("TOOLS")
  y = y - 18
  for _, w in ipairs(WINDOWS) do
    local b = NavButton(nav, w[1], w[2], w[3])
    b:SetHeight(30)
    b.icon:SetSize(20, 20)
    b.label:SetFontObject("WowAssistantFontHighlightSmall")
    if w.view then
      if type(f.viewNav) ~= "table" then f.viewNav = {} end
      f.viewNav[w.view] = b
    else
      b.SetSelected = function() end
    end
    b.sel:Hide() b.bar:Hide()
    b:SetPoint("TOPLEFT", 8, y)
    y = y - 32
  end
  f.note = nav:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
  f.note:SetPoint("BOTTOMLEFT", 12, 10)
  f.note:SetPoint("RIGHT", -10, 0)
  f.note:SetJustifyH("LEFT")
  f.note:SetJustifyV("BOTTOM")

  -- page header: title, one line about the page, search
  local left = inset + NAV_W + 18
  f.pageTitle = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontPage")
  f.pageTitle:SetPoint("TOPLEFT", left, -(top + 4))
  f.pageSub = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
  f.pageSub:SetPoint("TOPLEFT", f.pageTitle, "BOTTOMLEFT", 0, -4)
  f.pageSub:SetPoint("RIGHT", f, "RIGHT", -(inset + 260), 0)
  f.pageSub:SetJustifyH("LEFT")
  f.pageSub:SetWordWrap(false)
  local search = St.Search(f, L"Search", 170, function(text) UI.filter = text UI.Draw() end)
  search:SetPoint("TOPRIGHT", -(inset + 6), -(top + 8))
  f.search = search
  local headRule = Tint(f:CreateTexture(nil, "ARTWORK"), "rule", 0.3)
  f.headRule = headRule
  headRule:SetHeight(1)
  headRule:SetPoint("TOPLEFT", left, -(top + 52))
  headRule:SetPoint("TOPRIGHT", -(inset + 4), -(top + 52))

  local host = CreateFrame("Frame", nil, f)
  host:SetPoint("TOPLEFT", left - 8, -top)
  host:SetPoint("BOTTOMRIGHT", -inset, inset)
  host:Hide()
  f.viewHost = host
  local scrollTop = top + 62
  CONTENT_W = W - left - inset - 24
  f.scroll, f.child = St.Scroll(f, left, scrollTop, inset + 4, inset + 2, CONTENT_W)

  -- resizing: the page takes the width (it is drawn again), the scroll area the height; the side
  -- menu's last button sets the least height, and the note under it shows when there is room
  local navNeed = top + inset - y + 4
  local dirty, wait = false, 0
  St.Resizable(f, "main", {
    w = W, h = H,
    minW = left + inset + 24 + CONTENT_MIN, minH = navNeed,
    onSize = function(w, h)
      f.note:SetShown(h >= navNeed + 28)
      local cw = math.floor(w - left - inset - 24)
      if cw ~= CONTENT_W then
        CONTENT_W = cw
        f.child:SetWidth(cw)
        if f.sizing == true then dirty = true else UI.Draw() end
      end
      f.scroll.Update()
    end,
  })
  -- while the corner is dragged, the page is drawn again at most ten times a second
  f:SetScript("OnUpdate", function(_, elapsed)
    if not dirty then return end
    wait = wait + (elapsed or 0)
    if f.sizing == true and wait < 0.1 then return end
    dirty, wait = false, 0
    UI.Draw()
  end)
  f:Hide()
  return f
end

---------------------------------------------------------------------------
-- drawing blocks
---------------------------------------------------------------------------
local function Matches(cells, needle)
  if needle == "" then return true end
  for _, c in pairs(cells) do
    local t = type(c) == "table" and c[1] or c
    if WA.Style.Lower(Plain(t)):find(needle, 1, true) then return true end
  end
  return false
end

-- While searching, a section is shown only when something in it matches.
local SectionHits
local function BlockHits(b, needle)
  if b.table then
    for _, r in ipairs(b.table.rows or {}) do if Matches(r.cells or r, needle) then return true end end
  elseif b.p then return Matches({ b.p }, needle)
  elseif b.h then return Matches({ b.h }, needle)
  elseif b.tips then
    for _, a in ipairs(b.tips) do if Matches({ a.title or "", a.text or "" }, needle) then return true end end
  elseif b.checks then
    for _, c in ipairs(b.checks) do if Matches({ c.label or "" }, needle) then return true end end
  elseif b.chain then
    for _, c in ipairs(b.chain.items or {}) do if Matches({ c.label or "", c.top or "" }, needle) then return true end end
  elseif b.section then return SectionHits(b.section, needle)
  end
  return false
end
function SectionHits(s, needle)
  if Matches({ s.title or "" }, needle) then return true end
  for _, b in ipairs(s.blocks or {}) do if BlockHits(b, needle) then return true end end
  return false
end

local function SortValue(c)
  if type(c) == "table" then
    if c[2] ~= nil then return c[2] end
    c = c[1]
  end
  return Plain(c):lower()
end

local function Less(a, b)
  local ta, tb = type(a), type(b)
  if ta ~= tb then return ta == "number" end
  return a < b
end

-- Which columns show, and how wide: the extra ones only with "Több oszlop"; flex columns share
-- what is left.
local function Layout(cols, w, detail)
  local vis, fixed, flex = {}, 0, 0
  for i, c in ipairs(cols) do
    if detail or not c.extra then
      vis[#vis + 1] = { i = i, c = c }
      if c.flex then flex = flex + 1 else fixed = fixed + c[2] end
    end
  end
  local gaps = (#vis - 1) * GAP
  -- too narrow (a small window): the fixed columns give up width in proportion, down to half
  local scale = 1
  if fixed > 0 and fixed + gaps + 80 * flex > w then scale = math.max(0.5, (w - gaps - 80 * flex) / fixed) end
  local used = 0
  for _, v in ipairs(vis) do
    if not v.c.flex then
      v.w = math.floor(v.c[2] * scale)
      used = used + v.w
    end
  end
  local rest = math.max(80 * flex, w - used - gaps)
  for _, v in ipairs(vis) do if v.c.flex then v.w = math.floor(rest / math.max(1, flex)) end end
  return vis
end

local function HasExtra(cols)
  for _, c in ipairs(cols) do if c.extra then return true end end
  return false
end

local function MoreButton(child)
  return Acquire("more", function()
    local b = CreateFrame("Button", nil, child)
    b:SetHeight(20)
    b.text = b:CreateFontString(nil, "OVERLAY", "WowAssistantFontNormalSmall")
    b.text:SetPoint("LEFT", 4, 0)
    local hl = Tint(b:CreateTexture(nil, "HIGHLIGHT"), "hover", 0.06)
    hl:SetAllPoints()
    return b
  end)
end

local function DrawTable(child, b, x, y, w, detail)
  local needle = WA.Style.Lower(UI.filter)
  local rows = {}
  for _, r in ipairs(b.rows) do if Matches(r.cells or r, needle) then rows[#rows + 1] = r end end
  local s = UI.sort[b.id]
  if s then
    local idx = {}
    for i, r in ipairs(rows) do idx[r] = i end
    table.sort(rows, function(p, q)
      local va, vb = SortValue((p.cells or p)[s[1]]), SortValue((q.cells or q)[s[1]])
      if va == vb then return idx[p] < idx[q] end
      if s[2] > 0 then return Less(va, vb) end
      return Less(vb, va)
    end)
  end
  local vis = Layout(b.cols, w, detail)

  -- header: click to sort
  local cx = x
  for _, v in ipairs(vis) do
    local c, i = v.c, v.i
    local h = Acquire("head", function()
      local btn = CreateFrame("Button", nil, child)
      btn:SetHeight(18)
      btn.text = btn:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
      btn.text:SetAllPoints()
      btn.text:SetWordWrap(false)
      return btn
    end)
    h:SetWidth(v.w)
    h:SetPoint("TOPLEFT", child, "TOPLEFT", cx, -y)
    h.text:SetJustifyH(c[3] or "LEFT")
    h.text:SetText(WA.Style.Upper(c[1]) .. ((s and s[1] == i) and (s[2] > 0 and " |TInterface\\Buttons\\Arrow-Up-Up:12|t" or " |TInterface\\Buttons\\Arrow-Down-Up:12|t") or ""))
    h:SetScript("OnClick", function()
      local cur = UI.sort[b.id]
      if cur and cur[1] == i then cur[2] = -cur[2]
      else UI.sort[b.id] = { i, (c[3] == "RIGHT") and -1 or 1 } end
      UI.Draw()
    end)
    cx = cx + v.w + GAP
  end
  y = y + 18
  local line = Acquire("line", function() return Tint(child:CreateTexture(nil, "ARTWORK"), "rule", 0.18) end)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
  line:SetWidth(w)
  y = y + 3

  local limit = UI.more[b.id] and ROWS_MAX or (b.limit or ROWS_SHOWN)
  for n, r in ipairs(rows) do
    if n > limit then break end
    local row = Acquire("row", function()
      local btn = CreateFrame("Button", nil, child)
      btn:SetHeight(ROW_H)
      btn.bg = btn:CreateTexture(nil, "BACKGROUND")
      btn.bg:SetAllPoints()
      local hl = Tint(btn:CreateTexture(nil, "HIGHLIGHT"), "hover", 0.08)
      hl:SetAllPoints()
      btn.cells = {}
      btn:SetScript("OnEnter", function(self)
        if not self.itemId and not self.invSlot and not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
        if self.invSlot then pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", self.invSlot)
        elseif self.itemId then pcall(GameTooltip.SetItemByID, GameTooltip, self.itemId) end
        if self.tip and self.tip ~= "" then GameTooltip:AddLine(WA.Fix(WA.Clean(self.tip)), 1, 0.82, 0.5, true) end
        GameTooltip:Show()
      end)
      btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
      return btn
    end)
    row:SetWidth(w)
    row:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
    if r.selected then Tint(row.bg, "accent", 0.16) row.bg:Show()
    else Tint(row.bg, "hover", 0.035) row.bg:SetShown(n % 2 == 0) end
    row.itemId, row.tip, row.invSlot = r.itemId, r.tip, r.invSlot
    local onClick = r.onClick
    row:SetScript("OnClick", function(self, button, ...)
      if self.itemId and WA.ItemClick(self.itemId, button) then return end -- shift: search it on the AH
      if onClick then return onClick(self, button, ...) end
    end)
    local cells = r.cells or r
    local px = 0
    for k, v in ipairs(vis) do
      local fs = row.cells[k]
      if not fs then
        fs = row:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
        fs:SetWordWrap(false)
        row.cells[k] = fs
      end
      fs:ClearAllPoints()
      fs:SetPoint("LEFT", row, "LEFT", px + 2, 0)
      fs:SetWidth(v.w - 2)
      fs:SetJustifyH(v.c[3] or "LEFT")
      local val = cells[v.i]
      fs:SetText(type(val) == "table" and val[1] or val or "")
      fs:Show()
      px = px + v.w + GAP
    end
    for k = #vis + 1, #row.cells do row.cells[k]:Hide() end
    y = y + ROW_H
  end
  if #rows == 0 then
    local t = Text(child, "WowAssistantFontMuted")
    t:SetWidth(w)
    t:SetPoint("TOPLEFT", child, "TOPLEFT", x + 2, -(y + 3))
    t:SetText(needle ~= "" and (L"No row matches the search.") or (b.empty or (L"No data.")))
    y = y + 22
  elseif #rows > (b.limit or ROWS_SHOWN) then
    local m = MoreButton(child)
    m:SetWidth(w)
    m:SetPoint("TOPLEFT", child, "TOPLEFT", x, -(y + 2))
    if UI.more[b.id] then m.text:SetText(L"Fewer rows")
    else m.text:SetText((L"Show all (%d more)"):format(#rows - limit)) end
    m:SetScript("OnClick", function() UI.more[b.id] = not UI.more[b.id] or nil UI.Draw() end)
    y = y + 24
  end
  return y + 6
end

local function DrawCards(child, b, x, y, w)
  local n = #b.cards
  if n == 0 then return y end
  local per = b.perRow or n
  local cw = math.floor((w - (per - 1) * 10) / per)
  for i, c in ipairs(b.cards) do
    local card = Acquire("card", function()
      local fr = CreateFrame("Frame", nil, child, "BackdropTemplate")
      WA.Style.Panel(fr, WA.Style.C.card, WA.Style.C.edge, 0.4)
      fr:SetHeight(70)
      fr.label = fr:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
      fr.label:SetPoint("TOPLEFT", 10, -8)
      fr.label:SetPoint("RIGHT", -8, 0)
      fr.label:SetJustifyH("LEFT")
      fr.label:SetWordWrap(false)
      fr.value = fr:CreateFontString(nil, "OVERLAY", "WowAssistantFontBig")
      fr.value:SetPoint("TOPLEFT", fr.label, "BOTTOMLEFT", 0, -3)
      fr.value:SetPoint("RIGHT", -8, 0)
      fr.value:SetJustifyH("LEFT")
      fr.value:SetWordWrap(false)
      fr.sub = fr:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
      fr.sub:SetPoint("BOTTOMLEFT", 10, 7)
      fr.sub:SetPoint("RIGHT", -8, 0)
      fr.sub:SetJustifyH("LEFT")
      fr.sub:SetWordWrap(false)
      return fr
    end)
    card:SetWidth(cw)
    card:SetPoint("TOPLEFT", child, "TOPLEFT", x + ((i - 1) % per) * (cw + 10), -(y + math.floor((i - 1) / per) * 78))
    card.value:SetFontObject(b.small and "WowAssistantFontHighlight" or "WowAssistantFontBig")
    card.label:SetText(WA.Style.Upper(c.label))
    card.value:SetText(c.value or "–")
    card.sub:SetText(c.sub or "")
    card.tip = c.tip
    card:SetScript("OnEnter", c.tip and function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(WA.Fix(WA.Clean(self.tip)), 1, 0.82, 0.5, true)
      GameTooltip:Show()
    end or nil)
    card:SetScript("OnLeave", c.tip and function() GameTooltip:Hide() end or nil)
  end
  return y + math.ceil(n / per) * 78 + 4
end

local TIP_COLOR = { fix = HEX.bad, warn = HEX.warn, tip = HEX.gold, info = HEX.muted, good = HEX.good }
local function DrawTips(child, b, x, y, w)
  local needle = WA.Style.Lower(UI.filter or "")
  for _, a in ipairs(b.tips) do
    if Matches({ a.title or "", a.text or "" }, needle) then
    local mark = Acquire("mark", function() return child:CreateTexture(nil, "ARTWORK") end)
    local c = TIP_COLOR[a.level] or HEX.gold
    mark:SetColorTexture(tonumber(c:sub(1, 2), 16) / 255, tonumber(c:sub(3, 4), 16) / 255, tonumber(c:sub(5, 6), 16) / 255, 0.9)
    mark:SetSize(3, 14)
    mark:SetPoint("TOPLEFT", child, "TOPLEFT", x, -(y + 1))
    local t = Text(child)
    t:SetWidth(w - 12)
    t:SetPoint("TOPLEFT", child, "TOPLEFT", x + 10, -y)
    t:SetText(a.title and (Color(c, a.title) .. (a.text and a.text ~= "" and ("  " .. a.text) or "")) or a.text)
    y = y + Height(t, 14) + 6
    end
  end
  return y + 2
end

local function DrawChecks(child, b, x, y, w)
  local per = b.perRow or 3
  local cw = w / per
  for i, c in ipairs(b.checks) do
    local cb = Acquire("check", function()
      local btn = CreateFrame("CheckButton", nil, child, "UICheckButtonTemplate")
      btn:SetSize(22, 22)
      btn.label = btn:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
      btn.label:SetPoint("LEFT", btn, "RIGHT", 2, 0)
      btn.label:SetJustifyH("LEFT")
      btn.label:SetWordWrap(false)
      return btn
    end)
    local col, line = (i - 1) % per, math.floor((i - 1) / per)
    cb:SetPoint("TOPLEFT", child, "TOPLEFT", x + col * cw, -(y + line * 24))
    cb.label:SetWidth(cw - 28)
    cb.label:SetText(c.label)
    cb:SetChecked(c.checked and true or false)
    cb:SetEnabled(not c.disabled)
    cb:SetScript("OnClick", function(self) c.onClick(self:GetChecked() and true or false) end)
  end
  return y + math.ceil(#b.checks / per) * 24 + 6
end

-- Dropdowns, two to a row: b.dropdowns = { { label, items() -> { { value, text } }, get(), set(value) } }.
-- The pooled boxes keep their dropdown; what it shows comes from the cfg set on each draw.
local function DrawDropdowns(child, b, x, y, w)
  local per = w >= 560 and 2 or 1
  local cw = math.floor(w / per)
  for i, d in ipairs(b.dropdowns) do
    local box = Acquire("dropdown", function()
      local f = CreateFrame("Frame", nil, child)
      f:SetHeight(26)
      f.label = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
      f.label:SetPoint("LEFT", 0, 0)
      f.label:SetWidth(120)
      f.label:SetJustifyH("LEFT")
      f.label:SetWordWrap(false)
      f.dd = WA.Style.Dropdown(f, 170, function() return f.cfg.items() end, function() return f.cfg.get() end,
        function(v) f.cfg.set(v) end)
      f.dd:SetPoint("LEFT", 126, 0)
      return f
    end)
    box.cfg = d
    box:SetWidth(cw - 8)
    local col, line = (i - 1) % per, math.floor((i - 1) / per)
    box:SetPoint("TOPLEFT", child, "TOPLEFT", x + col * cw, -(y + line * 30))
    box.label:SetText(d.label)
    if box.dd.Refresh then box.dd:Refresh() end
  end
  return y + math.ceil(#b.dropdowns / per) * 30 + 4
end

local function DrawButtons(child, b, x, y)
  for _, c in ipairs(b.buttons) do
    local btn = Acquire("button", function() return WA.Style.Button(child, "", 120) end)
    btn:SetSize(c.width or 120, 22)
    btn:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
    btn:SetText(c.label)
    btn:SetEnabled(true)
    if c.active then btn:LockHighlight() else btn:UnlockHighlight() end
    btn:SetScript("OnClick", c.onClick)
    x = x + (c.width or 120) + 6
  end
  return y + 30
end

-- A text box with a button after it (b.edit = { text, button, onEnter(text), width }): the text is
-- selected when the box gets the focus, so it can be copied; Enter or the button hands it back.
local function DrawEdit(child, b, x, y, w)
  local e = Acquire("edit", function()
    local box = CreateFrame("EditBox", nil, child, "InputBoxTemplate")
    box:SetHeight(20)
    box:SetAutoFocus(false)
    box:SetFontObject("WowAssistantFontHighlightSmall")
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    return box
  end)
  local bw = b.button and 110 or 0
  e:SetWidth(b.width or (w - bw - 24))
  e:SetPoint("TOPLEFT", child, "TOPLEFT", x + 6, -y)
  -- a redraw while you type or paste keeps your text
  if not (e.HasFocus and e:HasFocus() == true) then e:SetText(b.text or "") end
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() if b.onEnter then b.onEnter(self:GetText() or "") end end)
  if b.button then
    local btn = Acquire("button", function() return WA.Style.Button(child, "", 120) end)
    btn:SetSize(bw, 22)
    btn:SetPoint("LEFT", e, "RIGHT", 10, 0)
    btn:SetText(b.button)
    btn:SetEnabled(true)
    btn:UnlockHighlight()
    btn:SetScript("OnClick", function() if b.onEnter then b.onEnter(e:GetText() or "") end end)
  end
  return y + 30
end

-- A slider for a whole number (b.slider = { min, max, value, label, text (shown on the right),
-- onChange(v), marks = { { value, text } } under the bar, you = a value marked in green,
-- button = { label, onClick } }): drag it, click the bar, or step with ‹ ›.
local SLIDER_THUMB = 12
local function DrawSlider(child, b, x, y, w)
  local f = Acquire("slider", function()
    local fr = CreateFrame("Frame", nil, child)
    fr:SetHeight(40)
    fr.label = fr:CreateFontString(nil, "OVERLAY", "WowAssistantFontNormal")
    fr.label:SetPoint("TOPLEFT", 0, -4)
    fr.label:SetWidth(64)
    fr.label:SetJustifyH("LEFT")
    fr.label:SetWordWrap(false)
    fr.down = WA.Style.Button(fr, "‹", 22)
    fr.up = WA.Style.Button(fr, "›", 22)
    local bar = CreateFrame("Slider", nil, fr)
    bar:SetOrientation("HORIZONTAL")
    bar:SetHeight(18)
    bar:SetValueStep(1)
    if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT", 0, 0)
    track:SetPoint("RIGHT", 0, 0)
    track:SetHeight(4)
    Tint(track, "rule", 0.35)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(SLIDER_THUMB, 18)
    Tint(thumb, "accent", 0.95)
    bar:SetThumbTexture(thumb)
    local filled = bar:CreateTexture(nil, "ARTWORK")
    filled:SetPoint("LEFT", track, "LEFT", 0, 0)
    filled:SetPoint("RIGHT", thumb, "CENTER", 0, 0)
    filled:SetHeight(4)
    Tint(filled, "accent", 0.6)
    bar:SetScript("OnEnter", function() Tint(thumb, "hover", 1) end)
    bar:SetScript("OnLeave", function() Tint(thumb, "accent", 0.95) end)
    bar:SetScript("OnValueChanged", function(self, v)
      if self.setting then return end
      v = math.floor((tonumber(v) or 0) + 0.5)
      if v == self.cur then return end
      self.cur = v
      if self.onChange then self.onChange(v) end
    end)
    fr.bar = bar
    fr.you = fr:CreateTexture(nil, "ARTWORK")
    fr.you:SetSize(3, 10)
    Fill(fr.you, 0.25, 0.85, 0.25, 1)
    fr.value = fr:CreateFontString(nil, "OVERLAY", "WowAssistantFontHeader")
    fr.value:SetJustifyH("LEFT")
    fr.value:SetWordWrap(false)
    fr.button = WA.Style.Button(fr, "", 100)
    fr.marks = {}
    return fr
  end)
  local s = b.slider
  local bw = s.button and 100 or 0
  f:SetWidth(w)
  f:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
  f.label:SetText(s.label or "")
  f.down:ClearAllPoints()
  f.down:SetPoint("TOPLEFT", f, "TOPLEFT", 68, 0)
  local valueW = 96
  local barW = math.max(60, w - 68 - 22 - 8 - 8 - 22 - 10 - valueW - (bw > 0 and bw + 6 or 0))
  local bar = f.bar
  bar:ClearAllPoints()
  bar:SetPoint("LEFT", f.down, "RIGHT", 8, 0)
  bar:SetWidth(barW)
  f.up:ClearAllPoints()
  f.up:SetPoint("LEFT", bar, "RIGHT", 8, 0)
  f.value:ClearAllPoints()
  f.value:SetPoint("LEFT", f.up, "RIGHT", 10, 0)
  f.value:SetWidth(valueW)
  f.value:SetText(s.text or tostring(s.value))
  f.button:ClearAllPoints()
  f.button:SetShown(bw > 0)
  if bw > 0 then
    f.button:SetPoint("LEFT", f.value, "RIGHT", 6, 0)
    f.button:SetText(s.button.label)
    f.button:SetScript("OnClick", s.button.onClick)
  end
  local lo, hi = s.min or 0, s.max or 100
  local v = math.max(lo, math.min(hi, s.value or lo))
  bar.setting = true
  bar:SetMinMaxValues(lo, hi)
  bar:SetValue(v)
  bar.setting = false
  bar.cur, bar.onChange = v, s.onChange
  f.down:SetEnabled(v > lo)
  f.up:SetEnabled(v < hi)
  f.down:SetScript("OnClick", function() if s.onChange and v > lo then s.onChange(v - 1) end end)
  f.up:SetScript("OnClick", function() if s.onChange and v < hi then s.onChange(v + 1) end end)
  -- where a value sits under the bar (the thumb's middle travels between its half-widths)
  local function At(val)
    if hi <= lo then return SLIDER_THUMB / 2 end
    return SLIDER_THUMB / 2 + (val - lo) / (hi - lo) * (barW - SLIDER_THUMB)
  end
  for i, m in ipairs(s.marks or {}) do
    local t = f.marks[i]
    if not t then
      t = f:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
      t:SetWidth(40)
      t:SetJustifyH("CENTER")
      f.marks[i] = t
    end
    t:ClearAllPoints()
    t:SetPoint("TOP", bar, "BOTTOMLEFT", At(m[1]), -2)
    t:SetText(m[2])
    t:Show()
  end
  for i = #(s.marks or {}) + 1, #f.marks do f.marks[i]:Hide() end
  f.you:ClearAllPoints()
  f.you:SetShown(s.you ~= nil and s.you >= lo and s.you <= hi)
  if s.you then f.you:SetPoint("BOTTOM", bar, "TOPLEFT", At(s.you), -2) end
  return y + 44
end

-- A row of icons with their names under them, arrows between when it is a sequence (b.chain =
-- { items = { { icon, label, top (a line above), badge (on the icon's corner), state = "active"
-- (gold frame and glow) | "done" (green) | "todo" (dimmed) | nil, spell (a spell id for the
-- game's tooltip), itemId (an item's tooltip; shift-click searches it on the AH), tip (text, or function(tooltip)), onClick } }, arrows, loop (circling arrows
-- after the last one: it starts over) }). Lines wrap.
local CHAIN_ICON, CHAIN_W, CHAIN_ARROW = 36, 88, 22
local function DrawChain(child, b, x, y, w)
  local c = b.chain
  local items = c.items or {}
  if #items == 0 then return y end
  local aw = c.arrows and CHAIN_ARROW or 6
  -- room for an arrow after every one, the last on a line too (the sequence goes on below)
  local per = math.max(1, math.floor((w + (c.arrows and 0 or aw)) / (CHAIN_W + aw)))
  local hasTop = false
  for _, it in ipairs(items) do if it.top then hasTop = true end end
  local top = hasTop and 14 or 0
  local cellH = top + CHAIN_ICON + 4 + 26
  local lines = math.ceil(#items / per)
  for i, it in ipairs(items) do
    local col, line = (i - 1) % per, math.floor((i - 1) / per)
    local cx, cy = x + col * (CHAIN_W + aw), y + line * (cellH + 8)
    local cell = Acquire("chainCell", function()
      local bt = CreateFrame("Button", nil, child)
      bt:SetSize(CHAIN_W, 80)
      bt.top = bt:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
      bt.top:SetPoint("TOP", 0, 0)
      bt.top:SetWidth(CHAIN_W)
      bt.top:SetJustifyH("CENTER")
      bt.top:SetWordWrap(false)
      bt.edge = bt:CreateTexture(nil, "BACKGROUND")
      bt.icon = bt:CreateTexture(nil, "ARTWORK")
      bt.icon:SetSize(CHAIN_ICON, CHAIN_ICON)
      bt.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      bt.edge:SetPoint("TOPLEFT", bt.icon, "TOPLEFT", -2, 2)
      bt.edge:SetPoint("BOTTOMRIGHT", bt.icon, "BOTTOMRIGHT", 2, -2)
      bt.glow = bt:CreateTexture(nil, "OVERLAY")
      bt.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
      bt.glow:SetBlendMode("ADD")
      bt.glow:SetPoint("TOPLEFT", bt.icon, "TOPLEFT", -6, 6)
      bt.glow:SetPoint("BOTTOMRIGHT", bt.icon, "BOTTOMRIGHT", 6, -6)
      bt.badgeBg = Fill(bt:CreateTexture(nil, "OVERLAY"), 0, 0, 0, 0.85)
      bt.badgeBg:SetSize(28, 13)
      bt.badgeBg:SetPoint("BOTTOMRIGHT", bt.icon, "BOTTOMRIGHT", 8, -5)
      bt.badge = bt:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
      bt.badge:SetPoint("CENTER", bt.badgeBg, "CENTER", 0, 0)
      bt.label = bt:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
      bt.label:SetWidth(CHAIN_W)
      bt.label:SetJustifyH("CENTER")
      bt.label:SetJustifyV("TOP")
      bt.label:SetWordWrap(true)
      local hl = Fill(bt:CreateTexture(nil, "HIGHLIGHT"), 1, 1, 1, 0.12)
      hl:SetAllPoints(bt.icon)
      bt:SetScript("OnEnter", function(self)
        local d = self.item
        if not d or (not d.tip and not d.spell and not d.itemId) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local used = d.spell and GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, d.spell)
        if not used and d.itemId then used = pcall(GameTooltip.SetItemByID, GameTooltip, d.itemId) end
        if not used and d.label then GameTooltip:AddLine(d.label, 1, 0.82, 0) end
        if type(d.tip) == "function" then d.tip(GameTooltip)
        elseif d.tip then GameTooltip:AddLine(WA.Fix(d.tip), 1, 0.82, 0.5, true) end
        GameTooltip:Show()
      end)
      bt:SetScript("OnLeave", function() GameTooltip:Hide() end)
      bt:SetScript("OnClick", function(self, button)
        local d = self.item
        if d and d.itemId and WA.ItemClick(d.itemId, button) then return end -- shift: search it on the AH
        if d and d.onClick then d.onClick() end
      end)
      return bt
    end)
    cell.item = it
    cell:SetHeight(cellH)
    cell:SetPoint("TOPLEFT", child, "TOPLEFT", cx, -cy)
    cell.top:SetText(it.top or "")
    cell.top:SetShown(hasTop)
    cell.icon:ClearAllPoints()
    cell.icon:SetPoint("TOP", cell, "TOP", 0, -top)
    cell.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
    cell.icon:SetDesaturated(it.state == "todo")
    cell.icon:SetAlpha(it.state == "todo" and 0.6 or 1)
    if it.state == "active" then Fill(cell.edge, 1, 0.82, 0, 1)
    elseif it.state == "done" then Fill(cell.edge, 0.25, 0.85, 0.25, 1)
    else Fill(cell.edge, 0.3, 0.28, 0.24, 1) end
    cell.glow:SetShown(it.state == "active")
    cell.badge:SetText(it.badge or "")
    cell.badgeBg:SetShown(it.badge ~= nil and it.badge ~= "")
    cell.badge:SetShown(it.badge ~= nil and it.badge ~= "")
    cell.label:ClearAllPoints()
    cell.label:SetPoint("TOP", cell.icon, "BOTTOM", 0, -5)
    cell.label:SetText(it.state == "active" and Color(HEX.gold, it.label or "") or (it.state == "todo" and Muted(it.label or "") or (it.label or "")))
    -- the arrow after it (the body font has it, the title font not), and after the last the
    -- game's circling arrows when it starts over
    if c.arrows and i < #items then
      local a = Text(child, "WowAssistantFontBig")
      a:SetWidth(CHAIN_ARROW)
      a:SetJustifyH("CENTER")
      a:SetWordWrap(false)
      a:SetPoint("TOPLEFT", child, "TOPLEFT", cx + CHAIN_W, -(cy + top + CHAIN_ICON / 2 - 12))
      a:SetText(Color(HEX.gold, "»"))
    elseif c.arrows and c.loop then
      local a = Acquire("chainLoop", function()
        local tx = child:CreateTexture(nil, "ARTWORK")
        tx:SetTexture("Interface\\Buttons\\UI-RefreshButton")
        tx:SetSize(16, 16)
        return tx
      end)
      a:SetPoint("TOPLEFT", child, "TOPLEFT", cx + CHAIN_W + 3, -(cy + top + CHAIN_ICON / 2 - 8))
    end
  end
  return y + lines * (cellH + 8) + 2
end

-- The talent trees (WA-034): three panels side by side, each talent an icon at its row and column
-- with its rank, the prerequisite lines, the open talents lit, the best next point marked.
--   b.talents = { tabs (T.PlanTrees), ranks (the plan), cur (now), open(name) -> bool,
--                 best = name, tip(x, tooltip), onClick(x, button) }
local TICON, TCX, TCY, THEAD = 34, 54, 46, 28
local function DrawTalents(child, b, x, y, w)
  local tb = b.talents
  local n = #tb.tabs
  if n == 0 then return y end
  local gap = 12
  local tw = math.floor((w - (n - 1) * gap) / n)
  local tiers = 1
  for _, tab in ipairs(tb.tabs) do for _, t in ipairs(tab.talents) do if t.tier > tiers then tiers = t.tier end end end
  local th = THEAD + tiers * TCY + 8
  local needle = WA.Style.Lower(UI.filter or "")
  local lvl = (child.GetFrameLevel and child:GetFrameLevel() or 1)
  for i, tab in ipairs(tb.tabs) do
    local px = x + (i - 1) * (tw + gap)
    local panel = Acquire("talentTree", function()
      local fr = CreateFrame("Frame", nil, child, "BackdropTemplate")
      WA.Style.Panel(fr, WA.Style.C.card, WA.Style.C.edge, 0.4)
      fr.icon = fr:CreateTexture(nil, "ARTWORK")
      fr.icon:SetSize(18, 18)
      fr.icon:SetPoint("TOPLEFT", 8, -6)
      fr.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
      fr.title = fr:CreateFontString(nil, "OVERLAY", "WowAssistantFontHeader")
      fr.title:SetPoint("LEFT", fr.icon, "RIGHT", 6, 0)
      fr.title:SetJustifyH("LEFT")
      fr.title:SetWordWrap(false)
      fr.points = fr:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
      fr.points:SetPoint("TOPRIGHT", -8, -9)
      fr.lines = {}
      return fr
    end)
    panel:SetFrameLevel(lvl + 1)
    panel:SetSize(tw, th)
    panel:SetPoint("TOPLEFT", child, "TOPLEFT", px, -y)
    panel.icon:SetTexture(tab.icon or (tab.talents[1] and tab.talents[1].icon))
    panel.title:SetText(tab.name or "")
    local pts, ptsNow = WA.Talent.TabPoints(tab, tb.ranks), WA.Talent.TabPoints(tab, tb.cur)
    panel.points:SetText(pts ~= ptsNow and (L"%d points (now %d)"):format(pts, ptsNow) or (L"%d points"):format(pts))
    -- where a talent sits inside the panel (in a narrow window the columns move closer)
    local cx = math.max(TICON + 6, math.min(TCX, math.floor((tw - 16) / 4)))
    local left = math.floor((tw - 4 * cx) / 2) + math.floor((cx - TICON) / 2)
    local function At(t) return left + (t.col - 1) * cx, THEAD + (t.tier - 1) * TCY end
    -- prerequisite lines: from the required talent across to the column, then down to the talent
    local nl = 0
    local function Line(lx, ly, lw, lh, on)
      nl = nl + 1
      local l = panel.lines[nl]
      if not l then l = panel:CreateTexture(nil, "ARTWORK") panel.lines[nl] = l end
      l:ClearAllPoints()
      l:SetPoint("TOPLEFT", panel, "TOPLEFT", lx, -ly)
      l:SetSize(math.max(1, lw), math.max(1, lh))
      if on then l:SetColorTexture(1, 0.82, 0, 0.85) else l:SetColorTexture(0.45, 0.42, 0.36, 0.7) end
      l:Show()
    end
    local byName = {}
    for _, t in ipairs(tab.talents) do byName[t.name] = t end
    for _, t in ipairs(tab.talents) do
      local r = t.req and byName[t.req]
      if r then
        local on = (tb.ranks[r.name] or 0) >= (t.reqRank or 1)
        local rx, ry = At(r)
        local ax, ay = At(t)
        local mid = math.floor(TICON / 2) - 1
        if r.tier == t.tier then
          local a, z = math.min(rx, ax) + TICON, math.max(rx, ax)
          Line(a, ry + mid, z - a, 3, on)
        else
          if r.col ~= t.col then
            local a, z = math.min(rx, ax) + mid, math.max(rx, ax) + mid
            if rx < ax then a = rx + TICON end
            if rx > ax then z = rx end
            Line(a, ry + mid, z - a + 3, 3, on)
            Line(ax + mid, ry + mid, 3, ay - ry - mid, on)
          else
            Line(ax + mid, ry + TICON, 3, ay - ry - TICON, on)
          end
          Line(ax + mid - 2, ay - 5, 7, 4, on) -- the arrowhead
        end
      end
    end
    for k = nl + 1, #panel.lines do panel.lines[k]:Hide() end
    -- the talents
    for _, t in ipairs(tab.talents) do
      local btn = Acquire("talentBtn", function()
        local bt = CreateFrame("Button", nil, child)
        bt:SetSize(TICON, TICON)
        if bt.RegisterForClicks then bt:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
        bt.edge = bt:CreateTexture(nil, "BACKGROUND")
        bt.edge:SetPoint("TOPLEFT", -2, 2)
        bt.edge:SetPoint("BOTTOMRIGHT", 2, -2)
        bt.icon = bt:CreateTexture(nil, "ARTWORK")
        bt.icon:SetAllPoints()
        bt.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        bt.glow = bt:CreateTexture(nil, "OVERLAY")
        bt.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        bt.glow:SetBlendMode("ADD")
        bt.glow:SetPoint("TOPLEFT", -6, 6)
        bt.glow:SetPoint("BOTTOMRIGHT", 6, -6)
        bt.rankBg = Fill(bt:CreateTexture(nil, "OVERLAY"), 0, 0, 0, 0.85)
        bt.rankBg:SetSize(26, 13)
        bt.rankBg:SetPoint("BOTTOMRIGHT", 6, -5)
        bt.rank = bt:CreateFontString(nil, "OVERLAY", "WowAssistantFontHighlightSmall")
        bt.rank:SetPoint("CENTER", bt.rankBg, "CENTER", 0, 0)
        local hl = Fill(bt:CreateTexture(nil, "HIGHLIGHT"), 1, 1, 1, 0.15)
        hl:SetAllPoints()
        bt:SetScript("OnEnter", function(self)
          if not self.talent or not self.tipFn then return end
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          self.tipFn(self.talent, GameTooltip)
          GameTooltip:Show()
        end)
        bt:SetScript("OnLeave", function() GameTooltip:Hide() end)
        bt:SetScript("OnClick", function(self, button) if self.clickFn then self.clickFn(self.talent, button) end end)
        return bt
      end)
      btn:SetFrameLevel(lvl + 3)
      local ix, iy = At(t)
      btn:SetPoint("TOPLEFT", child, "TOPLEFT", px + ix, -(y + iy))
      local r, now = tb.ranks[t.name] or 0, tb.cur[t.name] or 0
      local open = tb.open(t.name)
      btn.talent, btn.tipFn, btn.clickFn = t, tb.tip, tb.onClick
      btn.icon:SetTexture(t.icon)
      btn.icon:SetDesaturated(r == 0 and not open)
      -- the edge: gold full, green with points or open, grey locked
      if r >= t.max then Fill(btn.edge, 1, 0.82, 0, 1)
      elseif r > 0 or open then Fill(btn.edge, 0.25, 0.85, 0.25, 1)
      else Fill(btn.edge, 0.3, 0.28, 0.24, 1) end
      local rc = r >= t.max and HEX.gold or ((r > 0 or open) and HEX.good or HEX.muted)
      if r ~= now then rc = "66ccff" end -- the plan differs from now here
      btn.rank:SetText(Color(rc, ("%d/%d"):format(r, t.max)))
      btn.glow:SetShown(tb.best == t.name)
      local hit = needle == "" or WA.Style.Lower(t.name):find(needle, 1, true)
      if needle ~= "" and hit then UI.hits = (UI.hits or 0) + 1 end
      btn:SetAlpha(hit and 1 or 0.25)
    end
  end
  return y + th + 12
end

local DrawBlocks

-- A section: a header bar (click: open/close; "Több oszlop" when its table has extra columns)
-- and its blocks under it.
local function DrawSection(child, s, x, y, w)
  local st = State()
  local open = st.open[s.id]
  if open == nil then open = s.open and true or false end
  if UI.filter ~= "" then
    if not SectionHits(s, WA.Style.Lower(UI.filter)) then return y end
    open = true
    UI.hits = (UI.hits or 0) + 1
  end
  local detail = st.detail[s.id] and true or false
  local hasExtra = false
  for _, b in ipairs(s.blocks or {}) do if b.table and HasExtra(b.table.cols) then hasExtra = true end end

  local h = Acquire("section", function()
    local btn = CreateFrame("Button", nil, child)
    btn:SetHeight(28)
    btn.bg = Tint(btn:CreateTexture(nil, "BACKGROUND"), "cardbg", 0.9)
    btn.bg:SetAllPoints()
    local hl = Tint(btn:CreateTexture(nil, "HIGHLIGHT"), "hover", 0.06)
    hl:SetAllPoints()
    btn.edge = Tint(btn:CreateTexture(nil, "ARTWORK"), "accent", 0.35)
    btn.edge:SetPoint("BOTTOMLEFT")
    btn.edge:SetPoint("BOTTOMRIGHT")
    btn.edge:SetHeight(1)
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetSize(14, 14)
    btn.icon:SetPoint("LEFT", 8, 0)
    btn.title = btn:CreateFontString(nil, "OVERLAY", "WowAssistantFontHeader")
    btn.title:SetPoint("LEFT", btn.icon, "RIGHT", 8, 0)
    btn.title:SetJustifyH("LEFT")
    btn.title:SetWordWrap(false)
    btn.count = btn:CreateFontString(nil, "OVERLAY", "WowAssistantFontMuted")
    btn.count:SetPoint("LEFT", btn.title, "RIGHT", 8, 0)
    btn.detail = CreateFrame("Button", nil, btn)
    btn.detail:SetSize(110, 22)
    btn.detail:SetPoint("RIGHT", -6, 0)
    btn.detail.text = btn.detail:CreateFontString(nil, "OVERLAY", "WowAssistantFontNormalSmall")
    btn.detail.text:SetPoint("RIGHT", -2, 0)
    local dhl = Tint(btn.detail:CreateTexture(nil, "HIGHLIGHT"), "hover", 0.08)
    dhl:SetAllPoints()
    return btn
  end)
  h:SetWidth(w)
  h:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
  h.icon:SetTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
  h.title:SetText(s.title)
  h.count:SetText(s.count and s.count > 0 and ("(" .. s.count .. ")") or "")
  h:SetScript("OnClick", function()
    st.open[s.id] = not open
    UI.Draw()
  end)
  h.detail:SetShown(open and hasExtra)
  h.detail.text:SetText(detail and (L"Fewer columns") or (L"More columns"))
  h.detail:SetScript("OnClick", function()
    st.detail[s.id] = not detail or nil
    UI.Draw()
  end)
  y = y + 28 + 8
  if open then
    y = DrawBlocks(child, s.blocks or {}, x + 6, y, w - 6, detail)
    y = y + 6
  end
  return y + 4
end

function DrawBlocks(child, blocks, x, y, w, detail)
  for _, b in ipairs(blocks) do
    if b.cards then
      y = DrawCards(child, b, x, y, w)
    elseif b.section then
      y = DrawSection(child, b.section, x, y, w)
    elseif b.h then
      local t = Text(child, "WowAssistantFontNormal")
      t:SetWidth(w)
      t:SetPoint("TOPLEFT", child, "TOPLEFT", x, -(y + 2))
      t:SetText(b.h)
      y = y + 22
    elseif b.p then
      local t = Text(child, b.muted and "WowAssistantFontMuted" or "WowAssistantFontHighlightSmall")
      t:SetWidth(w)
      t:SetPoint("TOPLEFT", child, "TOPLEFT", x, -y)
      t:SetText(b.p)
      y = y + Height(t, 14) + 8
    elseif b.tips then
      y = DrawTips(child, b, x, y, w)
    elseif b.table then
      y = DrawTable(child, b.table, x, y, w, detail)
    elseif b.checks then
      y = DrawChecks(child, b, x, y, w)
    elseif b.buttons then
      y = DrawButtons(child, b, x, y)
    elseif b.dropdowns then
      y = DrawDropdowns(child, b, x, y, w)
    elseif b.edit then
      y = DrawEdit(child, b.edit, x, y, w)
    elseif b.talents then
      y = DrawTalents(child, b, x, y, w)
    elseif b.slider then
      y = DrawSlider(child, b, x, y, w)
    elseif b.chain then
      y = DrawChain(child, b, x, y, w)
    elseif b.empty then
      local t = Text(child, "WowAssistantFontHeader")
      t:SetWidth(w)
      t:SetPoint("TOPLEFT", child, "TOPLEFT", x, -(y + 30))
      t:SetJustifyH("CENTER")
      t:SetText(b.empty[1])
      local t2 = Text(child, "WowAssistantFontMuted")
      t2:SetWidth(w - 120)
      t2:SetPoint("TOPLEFT", child, "TOPLEFT", x + 60, -(y + 56))
      t2:SetJustifyH("CENTER")
      t2:SetText(b.empty[2] or "")
      y = y + 56 + Height(t2, 14) + 20
    end
  end
  return y
end

function UI.Draw()
  if not frame or not frame:IsShown() or UI.view then return end
  for k in pairs(used) do used[k] = 0 end
  local blocks = UI.cache[UI.tab]
  if not blocks then
    local ok, res = pcall(UI.pages[UI.tab])
    blocks = ok and res or { { empty = { L"Error", Color(HEX.bad, tostring(res)) } } }
    blocks = WA.CleanBlocks and WA.CleanBlocks(blocks) or blocks -- no outside source names on screen
    UI.cache[UI.tab] = blocks
  end
  local child = frame.child
  UI.hits = 0
  local lay = UI.Layout and UI.Layout(UI.tab, blocks) or { body = blocks }
  local y = 4
  if lay.side then
    -- the cards over everything, then the list on the left and the section beside it
    y = DrawBlocks(child, lay.top, 0, y, CONTENT_W, false)
    local sy = y
    for _, t in ipairs(lay.side) do
      sy = DrawButtons(child, { buttons = { t } }, 0, sy) - 4
    end
    local by = DrawBlocks(child, lay.body, 140, y, CONTENT_W - 140, false)
    y = math.max(by, sy)
  else
    y = DrawBlocks(child, lay.body, 0, y, CONTENT_W, false)
  end
  if UI.filter ~= "" and UI.hits == 0 then
    y = DrawBlocks(child, { { empty = { L"No results", (L"Nothing on this page contains “%s”."):format(UI.filter) } } }, 0, y, CONTENT_W, false)
  end
  for kind, list in pairs(pools) do
    for i = (used[kind] or 0) + 1, #list do list[i]:Hide() end
  end
  child.h = y + 10
  child:SetHeight(math.max(10, y + 10))
  frame.scroll.Update()

  for id, b in pairs(frame.nav) do b:SetSelected(id == UI.tab) end
  local head = UI.head[UI.tab] or {}
  frame.pageTitle:SetText(head[1] or "")
  frame.pageSub:SetText(WA.Clean(head[2] or ""))
  pcall(SetPortraitTexture, frame.portrait, "player")
  frame.name:SetText(UnitName("player") or "")
  local class = UnitClass and UnitClass("player")
  frame.level:SetText((L"Level %d%s"):format(UnitLevel("player") or 0, class and (" · " .. class) or ""))
  frame.money:SetText(Money(GetMoney()))
  frame.note:SetText(WA.Clean(UI.status or ""))
end

-- Recomputes the current page (new prices, fights, gear...).
function UI.Refresh()
  UI.cache = {}
  UI.Draw()
end

-- Options, AH → vendor and Chronicle are drawn inside the main window, in place of the page.
local VIEWS = {
  options = function() return WA.Options and WA.Options.Frame() end,
  vendor = function() return WA.Vendor and WA.Vendor.Frame() end,
  chronicle = function() return WA.Chronicle and WA.Chronicle.Frame and WA.Chronicle.Frame() end,
}
local embedded = {}
local function PageShown(on)
  for _, x in ipairs({ frame.pageTitle, frame.pageSub, frame.search, frame.headRule, frame.scroll }) do
    if on then x:Show() else x:Hide() end
  end
end
local function HideView()
  if not (frame and UI.view) then return end
  local x = embedded[UI.view]
  UI.view = nil
  if x then x:Hide() end
  frame.viewHost:Hide()
  PageShown(true)
  for _, b in pairs(type(frame.viewNav) == "table" and frame.viewNav or {}) do b:SetSelected(false) end
end

-- arg: the vendor tab ("craft" or "flip")
function UI.ShowView(id, arg)
  frame = frame or Build()
  local make = VIEWS[id]
  local x = embedded[id] or (make and make())
  if not x then return false end
  if not embedded[id] then
    WA.Style.Embed(x, frame.viewHost)
    embedded[id] = x
    if frame.hideHooked ~= true then
      frame.hideHooked = true
      frame:HookScript("OnHide", function() HideView() end)
    end
  end
  if UI.view and UI.view ~= id then HideView() end
  UI.view = id
  frame:Show()
  PageShown(false)
  frame.viewHost:Show()
  for k, b in pairs(frame.nav) do b:SetSelected(false) end
  for k, b in pairs(type(frame.viewNav) == "table" and frame.viewNav or {}) do b:SetSelected(k == id) end
  if id == "vendor" then WA.Vendor.Open(arg)
  elseif id == "options" then x:Show() WA.Options.Refresh()
  else WA.Chronicle.Open() end
  return true
end

function UI.ViewShown(id)
  return frame ~= nil and frame:IsShown() and UI.view == id
end

-- a second click closes the window
function UI.ToggleView(id, arg)
  if UI.ViewShown(id) and not (id == "vendor" and arg and WA.Vendor.Tab() ~= arg) then
    HideView()
    frame:Hide()
    return
  end
  UI.ShowView(id, arg)
end

function UI.Show(tab)
  frame = frame or Build()
  HideView()
  if tab == "farm" then UI.cache.farm = nil end -- the loot log moves on while the window is closed
  if tab and tab ~= UI.tab then
    UI.tab = tab
    frame.scroll.ScrollTo(0)
  end
  frame:Show()
  UI.Draw()
end

function UI.Toggle()
  frame = frame or Build()
  if frame:IsShown() then frame:Hide() return end
  UI.cache = {}
  UI.Show()
end
WA.ToggleMain = UI.Toggle

-- A fight was just recorded: show it (the newest one is selected again).
function WA.OnFight()
  UI.cache.combat, UI.cache.plan, UI.cache.gear = nil, nil, nil
  UI.selFight = nil
  if frame and frame:IsShown() and (UI.tab == "combat") then UI.Draw() end
end

---------------------------------------------------------------------------
-- pages
---------------------------------------------------------------------------
UI.pages = {}
local function Section(id, title, blocks, open, count)
  return { section = { id = id, title = title, blocks = blocks, open = open, count = count } }
end
local function Warnings(list)
  local tips = {}
  for _, w in ipairs(list or {}) do tips[#tips + 1] = { level = "warn", text = w } end
  return #tips > 0 and { tips = tips } or nil
end
local function Add(out, b) if b then out[#out + 1] = b end end

local function NotSupported(tab, title)
  UI.head[tab] = { title, L"The damage model does not know this class yet" }
  return { { empty = { L"For now: rogue, hunter, shaman, druid, warlock, mage, warrior, priest and paladin", L"The damage model (and with it the Plan and Gear pages) knows the rogue, hunter, shaman, druid, warlock, mage, warrior, priest and paladin for now; " ..
    L"the other classes come in turn. Professions and Vendor crafting work on every character." } } }
end

local SOURCE_HU = WA.LR { ah = "AH", craft = L"crafting", trainer = "trainer", owned = L"owned", quest = "quest" }

-- Where your level stands in a dungeon's range (Model.DungeonStanding): how hard it will be.
local STANDING = WA.LR { below = L"below the range", lower = L"lower half", upper = L"upper half", above = L"above the range" }
local STANDING_N = { below = 1, lower = 2, upper = 3, above = 4 }
local STANDING_HEX = { below = HEX.warn, lower = HEX.gold, upper = HEX.good }
function UI.StandingText(key, lo, hi)
  if not key then return L"no level range listed" end
  return ("%s (%d–%d)"):format(STANDING[key], lo, hi)
end
local function StandingCell(key, lo, hi)
  if not key then return Cell(Muted("–"), 0) end
  local text = UI.StandingText(key, lo, hi)
  return Cell(STANDING_HEX[key] and Color(STANDING_HEX[key], text) or Muted(text), STANDING_N[key])
end

-- The filters of the Plan and Gear pages (Game.Filter), all dropdowns, and a reset. zones: the
-- dungeons that have something for you now; slots: the slot groups; sources: the Plan has more
-- than dungeon drops (the Gear page lists only those).
local FILTER_SOURCE = WA.LR { all = L"All sources", dungeon = L"Dungeon drops", quest = L"Quest rewards",
  craft = L"Crafted (professions)", ah = L"Auction house", owned = L"What I own (upgrades)",
  vendor = L"Vendors", rep = L"Reputation vendors", world = L"World drops", rare = L"Rare NPC drops" }
local FIT_NAME = WA.LR { entry = L"Entry level", middle = L"Middle of the range", top = L"Top of the range" }
function UI.SourceName(s) return FILTER_SOURCE[s] end
function UI.SlotName(slot) return WA.Model.SLOT_HU[slot] or slot end
function UI.FilterBlocks(zones, slots, withSources)
  local F = G.Filter()
  local list = {}
  -- the role: a tank's items are valued with its own weights, a damage dealer's with the damage model
  list[#list + 1] = { label = L"Role", get = function() return WA.charDB and WA.charDB.role or "auto" end,
    set = function(v) G.SetRole(v) end,
    items = function()
      return { { "auto", L"Automatic (by talents)" }, { "dps", L"Damage (DPS)" }, { "tank", "Tank" }, { "healer", L"Healer" } }
    end }
  if withSources then
    list[#list + 1] = { label = L"Source", get = function() return G.Filter().source end, set = function(v) G.SetFilter("source", v) end,
      items = function()
        local out = {}
        for _, s in ipairs(G.SOURCES) do out[#out + 1] = { s, FILTER_SOURCE[s] } end
        return out
      end }
  end
  list[#list + 1] = { label = L"Dungeon", get = function() return G.Filter().zone or 0 end, set = function(v) G.SetFilter("zone", v) end,
    items = function()
      local out = { { 0, L"All dungeons" } }
      for _, z in ipairs(zones or {}) do out[#out + 1] = { z.id, z.name } end
      if F.zone then
        local known = false
        for _, z in ipairs(zones or {}) do if z.id == F.zone then known = true end end
        if not known then
          for _, z in ipairs(G.FilterZones()) do if z.id == F.zone then out[#out + 1] = { z.id, z.name } end end
        end
      end
      return out
    end }
  list[#list + 1] = { label = L"Slot", get = function() return G.Filter().slot or "all" end, set = function(v) G.SetFilter("slot", v) end,
    items = function()
      local out = { { "all", L"All slots" } }
      for _, s in ipairs(slots or {}) do out[#out + 1] = { s, UI.SlotName(s) } end
      return out
    end }
  list[#list + 1] = { label = L"Dungeons count from", get = function() return G.Filter().fit end, set = function(v) G.SetFilter("fit", v) end,
    items = function()
      return { { "entry", FIT_NAME.entry }, { "middle", FIT_NAME.middle }, { "top", FIT_NAME.top } }
    end }
  return {
    { dropdowns = list },
    { buttons = { { label = L"Reset filters", width = 140, onClick = function() G.ResetFilter() end } } },
    { p = L"Difficulty: where your level stands in the dungeon's range (a lower half is a stretch, an upper half is comfortable). Dungeon drops carry a difficulty; quests, vendors, world drops and rare NPCs are listed by the item's own level. The group size and the bosses' strength are not known.", muted = true },
  }
end

local function OptionRows(list, withCost)
  local rows = {}
  for _, o in ipairs(list) do
    local cells = {
      Cell(o.itemId and Item(o.title, o.quality) or o.title, o.title), Cell(Gain(o.gain), o.gain),
      withCost and Cell(Money(o.cost), o.cost) or "",
      (o.where or "") .. (o.req and Color(HEX.warn, (" (" .. o.req .. L"+)")) or "")
        .. (o.standing and (" · " .. (STANDING_HEX[o.standing] and Color(STANDING_HEX[o.standing], STANDING[o.standing]) or Muted(STANDING[o.standing]))) or ""),
      SOURCE_HU[o.source] or FILTER_SOURCE[o.source] or o.source, Cell(Pct(o.gainPct), o.gainPct),
    }
    rows[#rows + 1] = { cells = cells, itemId = o.itemId,
      tip = (o.detail or "") .. (o.warning and ("\n" .. o.warning) or "") .. (o.estimated and (L"\n(estimated value)") or "")
        .. (o.standing and ("\n" .. L"Dungeon level range: " .. UI.StandingText(o.standing, o.rangeLo, o.rangeHi)) or "") }
  end
  return rows
end
-- the unit of the gain columns: DPS, or EP for a tank (set by the Plan and Gear pages)
local function Unit() return UI.unit or "DPS" end
local function OptionCols(withCost)
  return { { L"What", 0, flex = true }, { Unit(), 56, "RIGHT" }, { L"Price", 92, "RIGHT", extra = not withCost },
    { L"Where", 220 }, { L"Source", 70, extra = true }, { "%", 52, "RIGHT", extra = true } }
end

function UI.pages.plan()
  if not G.Supported() then return NotSupported("plan", L"Plan") end
  local ctx = G.Context()
  UI.unit = ctx.tank and "EP" or "DPS"
  local p = WA.Plan.Build(G.PlanInput(ctx))
  UI.head.plan = { L"Plan", L"What to buy, learn and farm with what you have now" }
  local out = {}
  out[#out + 1] = { cards = {
    ctx.tank and { label = L"Gear value now (tank)", value = F1(p.baseline), sub = L"EP, " .. ctx.tank.profile.name }
      or { label = L"Estimated DPS now", value = F1(p.baseline), sub = L"without buffs " .. F1(p.unbuffed) .. (p.measuredDps and (L" · measured " .. F1(p.measuredDps)) or "") },
    { label = L"After the plan", value = Color(HEX.good, F1(p.projected)), sub = (p.projected and p.baseline) and (Gain(p.projected - p.baseline) .. " " .. Unit()) or "" },
    { label = L"To spend", value = Money(p.spent), sub = L"what the plan costs" },
    { label = L"Left", value = Money(p.left), sub = L"of your gold: " .. Money(p.gold) },
  } }
  Add(out, Warnings(p.warnings))
  out[#out + 1] = Section("plan.filter", L"Filters", UI.FilterBlocks(p.zones, p.slots, true), false)

  -- WA-006: the suggested rotation in one line; the numbers are on the Harc page
  local rot = (not ctx.tank) and WA.Rotation and WA.Rotation.Build(ctx)
  if rot then
    out[#out + 1] = Section("plan.rot", L"Suggested rotation · " .. rot.spec, { { p = rot.summary }, UI.RotChain(rot),
      { p = L"Order, numbers per ability and their sources: Combat page » Suggested rotation.", muted = true } }, true)
  end
  out[#out + 1] = Section("plan.buy", L"Buy now", { { table = { id = "plan.buy", cols = OptionCols(true), rows = OptionRows(p.buy, true),
    empty = L"With this gold there is no worthwhile upgrade right now." } } }, true, #p.buy)
  if #p.free > 0 then
    out[#out + 1] = Section("plan.free", L"Free: you have it or can craft it",
      { { table = { id = "plan.free", cols = OptionCols(false), rows = OptionRows(p.free, false) } } }, true, #p.free)
  end
  if #p.skills > 0 then
    local TIER = { dps = Color(HEX.good, "DPS"), core = Color(HEX.gold, L"core"), situational = L"situational", skip = Muted(L"skippable") }
    local TIER_N = { dps = 0, core = 1, situational = 2, skip = 3 }
    local rows = {}
    for _, s in ipairs(p.skills) do
      rows[#rows + 1] = { cells = { Cell(s.name, s.name), Cell(TIER[s.tier] or s.tier, TIER_N[s.tier]), Cell(Money(s.cost), s.cost),
        Cell(s.gain > 0 and Gain(s.gain) or "", s.gain), s.why }, tip = s.why }
    end
    out[#out + 1] = Section("plan.skills", L"Learn at the trainer", { { table = { id = "plan.skills",
      cols = { { L"Ability", 0, flex = true }, { L"Important", 80 }, { L"Price", 92, "RIGHT" }, { "DPS", 56, "RIGHT" }, { L"Why", 330, extra = true } },
      rows = rows } } }, true, #p.skills)
  end
  if p.learn and #p.learn > 0 then
    local rows = {}
    for _, r in ipairs(p.learn) do
      local later = r.level > p.level
      rows[#rows + 1] = { cells = { Cell(later and Muted(r.level) or r.level, r.level),
        Cell(r.name .. ((r.rank or ""):match("^Rank") and Muted(" " .. r.rank) or ""), r.name),
        r.how == "quest" and L"quest" or L"item", UI.LearnCost(r), r.where }, tip = UI.LearnTip(r) }
    end
    out[#out + 1] = Section("plan.learn", L"Learn from quests and items", {
      { p = L"Your class's spells that a quest or an item teaches, not the trainer (Wowhead Forever): only the quests your side and race can take. Cost: what you still have to buy for it (vendor, or the auction house from your scans); hover a row for what the quest asks for.", muted = true },
      { table = { id = "plan.learn", cols = { { L"Level", 50 }, { L"Ability", 170 }, { L"How", 60 }, { L"Cost", 80, "RIGHT" },
        { L"Where", 0, flex = true } }, rows = rows } } }, true, #rows)
  end
  if #p.combat > 0 then
    local tips = {}
    for _, a in ipairs(p.combat) do tips[#tips + 1] = { level = "tip", title = a.title, text = a.text } end
    out[#out + 1] = Section("plan.combat", L"Advice from your fights", { { tips = tips } }, true, #tips)
  end
  if p.ammo and #p.ammo > 0 then
    local rows = {}
    for _, a in ipairs(p.ammo) do
      local src = a.priceSource == "vendor" and (L"seen at a vendor") or (a.priceSource == L"estimate" and (L"estimated from the sell price") or a.priceSource)
      rows[#rows + 1] = { cells = { Cell(Item(a.name, "COMMON") .. (a.current and Muted(L" (you have this now)") or ""), a.name),
        Cell(F1(a.dps), a.dps), Cell(a.current and "–" or Gain(a.gain), a.gain),
        Cell(a.price and Money(a.price * 200) or Muted("?"), a.price or math.huge),
        Cell(a.perHour and Money(a.perHour) or Muted("?"), a.perHour or math.huge), Cell(a.reqLevel, a.reqLevel) }, itemId = a.itemId,
        tip = L"Ammo: sold by vendors (General Goods, Bowyer, Gunsmith). Every Auto Shot and shot adds its damage." ..
          (a.price and (L"\nPrice: " .. Plain(Money(a.price)) .. L"/ea (" .. (src or "?") .. ")") or (L"\nPrice: open the window of a vendor that sells ammo.")) ..
          (a.perHour and (L"\nPer hour: " .. math.floor(p.shotsPerHour + 0.5) .. L" shots in continuous combat.") or "") }
    end
    out[#out + 1] = Section("plan.ammo", L"Ammo", { { p = (L"About %d shots an hour in continuous combat (%s a minute); the price is for 200.")
      :format(math.floor((p.shotsPerHour or 0) + 0.5), F1((p.shotsPerHour or 0) / 60)), muted = true },
      { table = { id = "plan.ammo", cols = { { L"Ammo", 0, flex = true },
      { L"DPS", 60, "RIGHT" }, { L"For you", 60, "RIGHT" }, { L"200 pcs", 80, "RIGHT" }, { L"Per hour", 80, "RIGHT" }, { L"Level", 50, "RIGHT", extra = true } },
      rows = rows } } }, true, #p.ammo)
  end
  if #p.farm > 0 then
    local rows = {}
    for _, d in ipairs(p.farm) do
      local names = {}
      for i = 1, math.min(3, #d.upgrades) do names[i] = Item(d.upgrades[i].name, d.upgrades[i].quality) end
      rows[#rows + 1] = { d.name, d.levels, StandingCell(d.standing, d.rangeLo, d.rangeHi), Cell(Gain(d.gain), d.gain),
        Cell(d.perRun and Gain(d.perRun) or "–", d.perRun or 0), table.concat(names, ", ") }
    end
    out[#out + 1] = Section("plan.farm", L"Where to go farming", { { table = { id = "plan.farm", cols = { { "Dungeon", 0, flex = true },
      { L"Level", 60 }, { L"Difficulty", 150 }, { L"Total " .. Unit(), 80, "RIGHT" }, { L"Per run", 84, "RIGHT" }, { L"Best items", 0, flex = true, extra = true } },
      rows = rows } } }, false, #p.farm)
  end
  if #p.wishlist > 0 then
    out[#out + 1] = Section("plan.wish", L"If you had more gold",
      { { table = { id = "plan.wish", cols = OptionCols(true), rows = OptionRows(p.wishlist, true) } } }, false, #p.wishlist)
  end
  if #p.quests > 0 then
    out[#out + 1] = Section("plan.quest", L"Quests, vendors and drops",
      { { table = { id = "plan.quest", cols = OptionCols(false), rows = OptionRows(p.quests, false) } } }, false, #p.quests)
  end
  if #p.professions > 0 then
    local rows = {}
    for _, r in ipairs(p.professions) do
      rows[#rows + 1] = { r.name, Cell(r.skill .. " / " .. r.cap, r.skill), r.next or "–", Cell(Money(r.cost), r.cost), r.note or "" }
    end
    out[#out + 1] = Section("plan.prof", L"Professions", { { table = { id = "plan.prof", cols = { { L"Profession", 120 }, { "Skill", 70 },
      { L"Next step", 0, flex = true }, { L"Cost", 92, "RIGHT" }, { L"Note", 0, flex = true, extra = true } }, rows = rows } } }, false, #p.professions)
  end
  if #p.consumables > 0 then
    local rows = {}
    for _, c in ipairs(p.consumables) do
      rows[#rows + 1] = { cells = { c.name, Cell(Gain(c.gain), c.gain), Cell(Money(c.perHour), c.perHour or math.huge), c.summary,
        Cell(Money(c.price), c.price or math.huge) }, itemId = c.itemId, tip = c.summary }
    end
    out[#out + 1] = Section("plan.cons", L"Consumables", { { table = { id = "plan.cons", cols = { { L"What", 0, flex = true },
      { "DPS", 56, "RIGHT" }, { L"Per hour", 92, "RIGHT" }, { L"Effect", 260, extra = true }, { L"Each", 92, "RIGHT", extra = true } },
      rows = rows } } }, false, #p.consumables)
  end
  if #p.roadmap > 0 then
    local rows = {}
    for _, r in ipairs(p.roadmap) do
      local gear = {}
      for _, g in ipairs(r.gear) do gear[#gear + 1] = Item(g.title, g.quality) .. " " .. Gain(g.gain) end
      rows[#rows + 1] = { Cell(r.level, r.level), table.concat(r.skills, ", "), Cell(Money(r.skillCost), r.skillCost), table.concat(gear, ", ") }
    end
    out[#out + 1] = Section("plan.road", L"The next levels", { { table = { id = "plan.road", cols = { { L"Level", 50 },
      { L"New abilities", 0, flex = true }, { L"Cost", 92, "RIGHT" }, { L"Gear", 0, flex = true, extra = true } }, rows = rows } } }, false, #p.roadmap)
  end
  UI.status = (L"%d AH offers · %d fights in the model"):format(#(G.Offers()), ctx.combat and ctx.combat.fights or 0)
  return out
end

local GRADE_COLOR = { S = "ff8000", A = "a335ee", B = "0070dd", C = "1eff00", D = "9d9d9d" }
local function Grade(sc)
  if not sc then return "–" end
  return ("|cff%s%d (%s)|r"):format(GRADE_COLOR[sc.grade] or "ffffff", sc.total, sc.grade)
end
local function TargetName(x)
  return (x.target and x.target ~= "?" and x.target ~= "") and x.target or Muted(L"unknown target")
end
local SOURCE_NAME = WA.LR { log = L"combat log", live = L"in game", meter = "damage meter" }
local function Clock(ds) -- deciseconds -> m:ss.d
  local s = (ds or 0) / 10
  return ("%d:%04.1f"):format(math.floor(s / 60), s % 60)
end

local function AbilityRows(list, damage)
  local rows = {}
  for _, a in ipairs(list) do
    local n = tonumber(a.n) or 0
    local landed = (a.hit or 0) + (a.crit or 0) + (a.glance or 0)
    local function R(x) return n > 0 and (x or 0) / n * 100 or nil end
    local avoided = n > 0 and R((a.miss or 0) + (a.dodge or 0) + (a.parry or 0)) or nil
    rows[#rows + 1] = { a.name, Cell(Pct(damage > 0 and a.dmg / damage * 100 or 0), a.dmg), Cell(a.dmg, a.dmg), Cell(n, n),
      Cell(landed > 0 and Pct(a.crit / landed * 100) or "–", landed > 0 and a.crit / landed or -1),
      Cell(avoided and Pct(avoided) or "–", avoided or -1),
      Cell(landed > 0 and math.floor(a.dmg / landed + 0.5) or "–", landed > 0 and a.dmg / landed or 0), Cell(a.max or 0, a.max or 0),
      Cell(n > 0 and Pct(R(a.miss)) or "–", R(a.miss) or -1), Cell(n > 0 and Pct(R(a.dodge)) or "–", R(a.dodge) or -1),
      Cell(n > 0 and Pct(R(a.parry)) or "–", R(a.parry) or -1), Cell(n > 0 and Pct(R(a.glance)) or "–", R(a.glance) or -1) }
  end
  return rows
end
local ABILITY_COLS = WA.LR { { L"Ability", 0, flex = true }, { L"Share", 60, "RIGHT" }, { L"Damage", 70, "RIGHT" },
  { L"Qty", 44, "RIGHT" }, { "Crit", 56, "RIGHT" }, { L"Avoided", 70, "RIGHT" },
  { L"Average", 54, "RIGHT", extra = true }, { "Max", 54, "RIGHT", extra = true }, { "Miss", 52, "RIGHT", extra = true },
  { "Dodge", 54, "RIGHT", extra = true }, { "Parry", 52, "RIGHT", extra = true }, { "Glancing", 64, "RIGHT", extra = true } }

-- Hunters: the raid-log style summary of every fight (damage sources, Auto Shot activity,
-- casts per minute and damage per cast, sting and aspect uptime).
local KIND_HU = WA.LR { ranged = L"ranged", melee = L"melee", pet = "pet", dot = "DoT", other = L"other" }
local function HunterSummary(r, ctx)
  local s = WA.Hunter.Summary(r, ctx)
  local function Bar(pct) return ("%s %s"):format(Pct(pct), Muted(("|"):rep(math.floor(pct / 4 + 0.5)))) end
  local blocks = {
    { cards = {
      { label = L"Average DPS", value = F1(s.dps), sub = (L"%d fights, %d min"):format(r.fights, math.floor(s.seconds / 60 + 0.5)) },
      { label = "Auto Shot", value = s.autoUptime and Pct(s.autoUptime * 100) or "–", sub = L"of the possible shots",
        tip = L"How many shots you fired compared with how many your weapon (with the quiver) could have fired in that time." },
      { label = "Serpent Sting", value = Pct(s.stingUptime), sub = L"uptime in combat time" },
      { label = "Aspect of the Hawk", value = s.hawk and Pct(s.hawk) or "–", sub = "uptime" },
    } },
  }
  local srcRows = {}
  for _, k in ipairs({ "ranged", "pet", "melee", "dot", "other" }) do
    if (s.sources[k] or 0) > 0 then
      srcRows[#srcRows + 1] = { KIND_HU[k], Cell(Bar(s.shares[k]), s.shares[k]), Cell(s.sources[k], s.sources[k]),
        Cell(F1(s.sources[k] / s.seconds), s.sources[k] / s.seconds) }
    end
  end
  blocks[#blocks + 1] = { h = L"Where the damage comes from" }
  blocks[#blocks + 1] = { table = { id = "combat.hsrc", cols = { { L"Source", 110 }, { L"Share", 0, flex = true }, { L"Damage", 80, "RIGHT" },
    { "DPS", 64, "RIGHT" } }, rows = srcRows } }
  local rows = {}
  for _, a in ipairs(s.rows) do
    rows[#rows + 1] = { a.name, KIND_HU[a.kind] or a.kind, Cell(Pct(a.share), a.share), Cell(a.n, a.n), Cell(F1(a.cpm), a.cpm),
      Cell(math.floor(a.perCast + 0.5), a.perCast), Cell(math.floor(a.avg + 0.5), a.avg) }
  end
  blocks[#blocks + 1] = { h = L"Abilities: uses per minute and damage per use" }
  blocks[#blocks + 1] = { table = { id = "combat.hcpm", cols = { { L"Ability", 0, flex = true }, { L"Kind", 80 }, { L"Share", 60, "RIGHT" },
    { L"Qty", 50, "RIGHT" }, { L"Per minute", 76, "RIGHT" }, { L"Per use", 104, "RIGHT" }, { L"Average hit", 90, "RIGHT", extra = true } }, rows = rows } }
  if s.autoMiss then
    blocks[#blocks + 1] = { p = ("Auto Shot: %s miss/dodge, %s crit."):format(Pct(s.autoMiss), Pct(s.autoCrit)), muted = true }
  end
  return Section("combat.hunter", L"Hunter summary (all fights)", blocks, true, r.fights)
end

-- Shamans: the same summary (melee, imbue, spells, totems, DoT; swing activity, shocks).
local KIND_SH = WA.LR { melee = L"melee", imbue = "imbue", spell = L"spell", totem = "totem", dot = "DoT", other = L"other" }
local function ShamanSummary(r, ctx)
  local s = WA.Shaman.Summary(r, ctx)
  local function Bar(pct) return ("%s %s"):format(Pct(pct), Muted(("|"):rep(math.floor(pct / 4 + 0.5)))) end
  local blocks = {
    { cards = {
      { label = L"Average DPS", value = F1(s.dps), sub = (L"%d fights, %d min"):format(r.fights, math.floor(s.seconds / 60 + 0.5)) },
      { label = L"Melee", value = s.swingUptime and Pct(s.swingUptime * 100) or "–", sub = L"of the possible swings",
        tip = L"How many swings you made compared with how many your weapon could have made in that time (Windfury's extra swings included)." },
      { label = "Shock", value = F1(s.shocksPerMin), sub = L"per minute" },
      { label = "Lightning Shield", value = s.shield and Pct(s.shield) or "–", sub = "uptime" },
    } },
  }
  local srcRows = {}
  for _, k in ipairs({ "melee", "imbue", "spell", "totem", "dot", "other" }) do
    if (s.sources[k] or 0) > 0 then
      srcRows[#srcRows + 1] = { KIND_SH[k], Cell(Bar(s.shares[k]), s.shares[k]), Cell(s.sources[k], s.sources[k]),
        Cell(F1(s.sources[k] / s.seconds), s.sources[k] / s.seconds) }
    end
  end
  blocks[#blocks + 1] = { h = L"Where the damage comes from" }
  blocks[#blocks + 1] = { table = { id = "combat.ssrc", cols = { { L"Source", 110 }, { L"Share", 0, flex = true }, { L"Damage", 80, "RIGHT" },
    { "DPS", 64, "RIGHT" } }, rows = srcRows } }
  local rows = {}
  for _, a in ipairs(s.rows) do
    rows[#rows + 1] = { a.name, KIND_SH[a.kind] or a.kind, Cell(Pct(a.share), a.share), Cell(a.n, a.n), Cell(F1(a.cpm), a.cpm),
      Cell(math.floor(a.perCast + 0.5), a.perCast), Cell(math.floor(a.avg + 0.5), a.avg) }
  end
  blocks[#blocks + 1] = { h = L"Abilities: uses per minute and damage per use" }
  blocks[#blocks + 1] = { table = { id = "combat.scpm", cols = { { L"Ability", 0, flex = true }, { L"Kind", 80 }, { L"Share", 60, "RIGHT" },
    { L"Qty", 50, "RIGHT" }, { L"Per minute", 76, "RIGHT" }, { L"Per use", 104, "RIGHT" }, { L"Average hit", 90, "RIGHT", extra = true } }, rows = rows } }
  if s.meleeMiss then
    blocks[#blocks + 1] = { p = (L"Melee: %s miss/dodge/parry, %s crit."):format(Pct(s.meleeMiss), Pct(s.meleeCrit)), muted = true }
  end
  return Section("combat.shaman", L"Shaman summary (all fights)", blocks, true, r.fights)
end

-- Druids: the same summary (paw, Cat Form abilities, bleeds, bear, spells; bleed uptime from the
-- ticks, finisher combo points, energy at the cap).
local KIND_DR = WA.LR { melee = L"claws / melee", cat = "Cat Form", bleed = L"bleed", bear = L"bear", spell = L"spell", other = L"other" }
local function DruidSummary(r, ctx)
  local s = WA.Druid.Summary(r, ctx)
  local function Bar(pct) return ("%s %s"):format(Pct(pct), Muted(("|"):rep(math.floor(pct / 4 + 0.5)))) end
  local blocks = {
    { cards = {
      { label = L"Average DPS", value = F1(s.dps), sub = (L"%d fights, %d min"):format(r.fights, math.floor(s.seconds / 60 + 0.5)) },
      { label = "Rake", value = s.rake and Pct(s.rake) or "–", sub = L"bleeding in combat time",
        tip = L"From Rake's ticks: 3 s of bleeding per tick (Wowhead Forever spell=1822), divided by the total combat time." },
      { label = "Rip", value = s.rip and Pct(s.rip) or "–", sub = s.ripCp and (L"average " .. F1(s.ripCp) .. L" combo points") or (L"bleeding in combat time"),
        tip = L"From Rip's ticks: 2 s of bleeding per tick (Wowhead Forever spell=1079), divided by the total combat time." },
      { label = L"Energy full", value = s.energyCapped and Pct(s.energyCapped) or "–", sub = s.biteCp and (L"Bite average " .. F1(s.biteCp) .. L" points") or (L"in Cat Form"),
        tip = L"From the combat log's energy values: the share of time you sat at full energy." },
    } },
  }
  local srcRows = {}
  for _, k in ipairs({ "melee", "cat", "bleed", "bear", "spell", "other" }) do
    if (s.sources[k] or 0) > 0 then
      srcRows[#srcRows + 1] = { KIND_DR[k], Cell(Bar(s.shares[k]), s.shares[k]), Cell(s.sources[k], s.sources[k]),
        Cell(F1(s.sources[k] / s.seconds), s.sources[k] / s.seconds) }
    end
  end
  blocks[#blocks + 1] = { h = L"Where the damage comes from" }
  blocks[#blocks + 1] = { table = { id = "combat.dsrc", cols = { { L"Source", 120 }, { L"Share", 0, flex = true }, { L"Damage", 80, "RIGHT" },
    { "DPS", 64, "RIGHT" } }, rows = srcRows } }
  local rows = {}
  for _, a in ipairs(s.rows) do
    rows[#rows + 1] = { a.name, KIND_DR[a.kind] or a.kind, Cell(Pct(a.share), a.share), Cell(a.n, a.n), Cell(F1(a.cpm), a.cpm),
      Cell(math.floor(a.perCast + 0.5), a.perCast), Cell(math.floor(a.avg + 0.5), a.avg) }
  end
  blocks[#blocks + 1] = { h = L"Abilities: uses per minute and damage per use" }
  blocks[#blocks + 1] = { table = { id = "combat.dcpm", cols = { { L"Ability", 0, flex = true }, { L"Kind", 100 }, { L"Share", 60, "RIGHT" },
    { L"Qty", 50, "RIGHT" }, { L"Per minute", 76, "RIGHT" }, { L"Per use", 104, "RIGHT" }, { L"Average hit", 90, "RIGHT", extra = true } }, rows = rows } }
  if s.meleeMiss then
    blocks[#blocks + 1] = { p = (L"Melee: %s miss/dodge/parry, %s crit."):format(Pct(s.meleeMiss), Pct(s.meleeCrit)), muted = true }
  end
  return Section("combat.druid", L"Druid summary (all fights)", blocks, true, r.fights)
end

-- Warlocks: the same summary (spells, DoTs, drains, demon, wand; DoT uptime from the ticks, Life Tap).
local KIND_WL = WA.LR { nuke = L"direct spells", dot = "DoT", drain = "drain, Wrack", pet = L"demon", wand = L"wand", melee = L"melee", other = L"other" }
local function WarlockSummary(r, ctx, fights)
  local s = WA.Warlock.Summary(r, ctx, fights)
  local function Bar(pct) return ("%s %s"):format(Pct(pct), Muted(("|"):rep(math.floor(pct / 4 + 0.5)))) end
  local dot1, dot2 = s.dots[1], s.dots[2]
  local blocks = {
    { cards = {
      { label = L"Average DPS", value = F1(s.dps), sub = (L"%d fights, %d min"):format(r.fights, math.floor(s.seconds / 60 + 0.5)) },
      { label = dot1 and dot1.name or "DoT", value = dot1 and Pct(dot1.uptime) or "–", sub = L"ticking in combat time",
        tip = L"From the ticks: 3 s per tick (Corruption, Immolate, Siphon Life) or 2 s (Bane of Agony), divided by the total combat time." ..
          (s.wrack and (L" Under Wrack the DoTs tick faster, so this value leans high.") or "") },
      { label = dot2 and dot2.name or (L"Demon"), value = dot2 and Pct(dot2.uptime) or Pct(s.shares.pet), sub = dot2 and (L"ticking in combat time") or (L"of your damage") },
      { label = "Life Tap", value = s.taps.n > 0 and tostring(s.taps.n) or "–",
        sub = s.taps.n > 0 and (L"%d mana, %d lost"):format(math.floor(s.taps.gain + 0.5), math.floor(s.taps.over + 0.5)) or (L"no data in the fights"),
        tip = L"From the combat log: the mana event itself says how much went over the maximum." },
    } },
  }
  local srcRows = {}
  for _, k in ipairs({ "nuke", "dot", "drain", "pet", "wand", "melee", "other" }) do
    if (s.sources[k] or 0) > 0 then
      srcRows[#srcRows + 1] = { KIND_WL[k], Cell(Bar(s.shares[k]), s.shares[k]), Cell(s.sources[k], s.sources[k]),
        Cell(F1(s.sources[k] / s.seconds), s.sources[k] / s.seconds) }
    end
  end
  blocks[#blocks + 1] = { h = L"Where the damage comes from" }
  blocks[#blocks + 1] = { table = { id = "combat.wsrc", cols = { { L"Source", 120 }, { L"Share", 0, flex = true }, { L"Damage", 80, "RIGHT" },
    { "DPS", 64, "RIGHT" } }, rows = srcRows } }
  local rows = {}
  for _, a in ipairs(s.rows) do
    rows[#rows + 1] = { a.name, KIND_WL[a.kind] or a.kind, Cell(Pct(a.share), a.share), Cell(a.n, a.n), Cell(F1(a.cpm), a.cpm),
      Cell(math.floor(a.perCast + 0.5), a.perCast), Cell(math.floor(a.avg + 0.5), a.avg) }
  end
  blocks[#blocks + 1] = { h = L"Abilities: uses per minute and damage per use" }
  blocks[#blocks + 1] = { table = { id = "combat.wcpm", cols = { { L"Ability", 0, flex = true }, { L"Kind", 100 }, { L"Share", 60, "RIGHT" },
    { L"Qty", 50, "RIGHT" }, { L"Per minute", 76, "RIGHT" }, { L"Per use", 104, "RIGHT" }, { L"Average hit", 90, "RIGHT", extra = true } }, rows = rows } }
  return Section("combat.warlock", L"Warlock summary (all fights)", blocks, true, r.fights)
end

-- Mages: the same summary (main nuke, other spells, AoE, wand; mana potions and gems).
local KIND_MG = WA.LR { nuke = L"direct spells", dot = "DoT", aoe = "AoE", wand = L"wand", melee = L"melee", other = L"other" }
local function MageSummary(r, ctx, fights)
  local s = WA.Mage.Summary(r, ctx, fights)
  local function Bar(pct) return ("%s %s"):format(Pct(pct), Muted(("|"):rep(math.floor(pct / 4 + 0.5)))) end
  local blocks = {
    { cards = {
      { label = L"Average DPS", value = F1(s.dps), sub = (L"%d fights, %d min"):format(r.fights, math.floor(s.seconds / 60 + 0.5)) },
      { label = s.main and s.main.name or (s.nuke or (L"Main spell")), value = s.main and (F1(s.main.cpm) .. L"/min") or "–",
        sub = s.main and ("crit %s, miss %s"):format(Pct(s.main.crit), Pct(s.main.miss)) or (L"no data") },
      { label = L"Wand share", value = Pct(s.shares.wand), sub = ("AoE %d%%"):format(math.floor(s.shares.aoe + 0.5)) },
      { label = L"Mana potion, mana gem", value = s.mana.n > 0 and tostring(s.mana.n) or "–",
        sub = s.mana.n > 0 and (L"%d mana, %d lost"):format(math.floor(s.mana.gain + 0.5), math.floor(s.mana.over + 0.5)) or (L"no data in the fights"),
        tip = L"From the combat log: the mana event itself says how much went over the maximum." },
    } },
  }
  local srcRows = {}
  for _, k in ipairs({ "nuke", "dot", "aoe", "wand", "melee", "other" }) do
    if (s.sources[k] or 0) > 0 then
      srcRows[#srcRows + 1] = { KIND_MG[k], Cell(Bar(s.shares[k]), s.shares[k]), Cell(s.sources[k], s.sources[k]),
        Cell(F1(s.sources[k] / s.seconds), s.sources[k] / s.seconds) }
    end
  end
  blocks[#blocks + 1] = { h = L"Where the damage comes from" }
  blocks[#blocks + 1] = { table = { id = "combat.msrc", cols = { { L"Source", 120 }, { L"Share", 0, flex = true }, { L"Damage", 80, "RIGHT" },
    { "DPS", 64, "RIGHT" } }, rows = srcRows } }
  local rows = {}
  for _, a in ipairs(s.rows) do
    rows[#rows + 1] = { a.name, KIND_MG[a.kind] or a.kind, Cell(Pct(a.share), a.share), Cell(a.n, a.n), Cell(F1(a.cpm), a.cpm),
      Cell(math.floor(a.perCast + 0.5), a.perCast), Cell(math.floor(a.avg + 0.5), a.avg) }
  end
  blocks[#blocks + 1] = { h = L"Abilities: uses per minute and damage per use" }
  blocks[#blocks + 1] = { table = { id = "combat.mcpm", cols = { { L"Ability", 0, flex = true }, { L"Kind", 100 }, { L"Share", 60, "RIGHT" },
    { L"Qty", 50, "RIGHT" }, { L"Per minute", 76, "RIGHT" }, { L"Per use", 104, "RIGHT" }, { L"Average hit", 90, "RIGHT", extra = true } }, rows = rows } }
  return Section("combat.mage", L"Mage summary (all fights)", blocks, true, r.fights)
end

-- Priests: Smite, Mind Blast, Mind Flay, Shadow Word: Pain, wand; mana potions.
local KIND_PR = WA.LR { nuke = L"direct spells", flay = "Mind Flay", dot = "DoT", aoe = "AoE", wand = L"wand", melee = L"melee", other = L"other" }
local function PriestSummary(r, ctx, fights)
  local s = WA.Priest.Summary(r, ctx, fights)
  local function Bar(pct) return ("%s %s"):format(Pct(pct), Muted(("|"):rep(math.floor(pct / 4 + 0.5)))) end
  local blocks = {
    { cards = {
      { label = L"Average DPS", value = F1(s.dps), sub = (L"%d fights, %d min"):format(r.fights, math.floor(s.seconds / 60 + 0.5)) },
      { label = "Mind Blast", value = s.mb and (F1(s.mb.cpm) .. L"/min") or "–",
        sub = s.mb and (L"at most %s/min (8 s cooldown)"):format(F1(s.mb.max)) or (L"not in the fights") },
      { label = "Shadow Word: Pain", value = s.swp and Pct(s.swp) or "–", sub = L"share of combat time it was ticking (from the ticks)" },
      { label = L"Mana potion", value = s.mana.n > 0 and tostring(s.mana.n) or "–",
        sub = s.mana.n > 0 and (L"%d mana, %d lost"):format(math.floor(s.mana.gain + 0.5), math.floor(s.mana.over + 0.5)) or (L"no data in the fights"),
        tip = L"From the combat log: the mana event itself says how much went over the maximum." },
    } },
  }
  local srcRows = {}
  for _, k in ipairs({ "nuke", "flay", "dot", "aoe", "wand", "melee", "other" }) do
    if (s.sources[k] or 0) > 0 then
      srcRows[#srcRows + 1] = { KIND_PR[k], Cell(Bar(s.shares[k]), s.shares[k]), Cell(s.sources[k], s.sources[k]),
        Cell(F1(s.sources[k] / s.seconds), s.sources[k] / s.seconds) }
    end
  end
  blocks[#blocks + 1] = { h = L"Where the damage comes from" }
  blocks[#blocks + 1] = { table = { id = "combat.psrc", cols = { { L"Source", 120 }, { L"Share", 0, flex = true }, { L"Damage", 80, "RIGHT" },
    { "DPS", 64, "RIGHT" } }, rows = srcRows } }
  local rows = {}
  for _, a in ipairs(s.rows) do
    rows[#rows + 1] = { a.name, KIND_PR[a.kind] or a.kind, Cell(Pct(a.share), a.share), Cell(a.n, a.n), Cell(F1(a.cpm), a.cpm),
      Cell(math.floor(a.perCast + 0.5), a.perCast), Cell(math.floor(a.avg + 0.5), a.avg) }
  end
  blocks[#blocks + 1] = { h = L"Abilities: uses per minute and damage per use" }
  blocks[#blocks + 1] = { table = { id = "combat.pcpm", cols = { { L"Ability", 0, flex = true }, { L"Kind", 100 }, { L"Share", 60, "RIGHT" },
    { L"Qty", 50, "RIGHT" }, { L"Per minute", 76, "RIGHT" }, { L"Per use", 104, "RIGHT" }, { L"Average hit", 90, "RIGHT", extra = true } }, rows = rows } }
  return Section("combat.priest", L"Priest summary (all fights)", blocks, true, r.fights)
end

-- Paladins: white swings, Holy Strike, seals, Judgement, Consecration.
local KIND_PA = WA.LR { melee = L"white hits", hs = "Holy Strike", seal = "seal", judgement = "Judgement", other = L"other" }
local function PaladinSummary(r, ctx, fights)
  local s = WA.Paladin.Summary(r, ctx, fights)
  local function Bar(pct) return ("%s %s"):format(Pct(pct), Muted(("|"):rep(math.floor(pct / 4 + 0.5)))) end
  local m = s.melee
  local blocks = {
    { cards = {
      { label = L"Average DPS", value = F1(s.dps), sub = (L"%d fights, %d min"):format(r.fights, math.floor(s.seconds / 60 + 0.5)) },
      { label = L"White hits", value = m and Pct(s.shares.melee) or "–",
        sub = m and ("miss %s, dodge %s, crit %s"):format(Pct(m.miss), Pct(m.dodge), Pct(m.crit)) or (L"no data") },
      { label = "Seal", value = Pct(s.shares.seal), sub = (s.seals.seconds >= 60 and #s.seals.list > 0)
        and (L"%s up, Judgement %d%%"):format(WA.Paladin.SealList({ list = { s.seals.list[1] } }), math.floor(s.shares.judgement + 0.5))
        or ("Judgement %d%%"):format(math.floor(s.shares.judgement + 0.5)) },
      { label = "Holy Strike", value = F1(s.hsCpm) .. L"/min", sub = L"at most 6/min (10 s cooldown)" },
    } },
  }
  local srcRows = {}
  for _, k in ipairs({ "melee", "hs", "seal", "judgement", "other" }) do
    if (s.sources[k] or 0) > 0 then
      srcRows[#srcRows + 1] = { KIND_PA[k], Cell(Bar(s.shares[k]), s.shares[k]), Cell(s.sources[k], s.sources[k]),
        Cell(F1(s.sources[k] / s.seconds), s.sources[k] / s.seconds) }
    end
  end
  blocks[#blocks + 1] = { h = L"Where the damage comes from" }
  blocks[#blocks + 1] = { table = { id = "combat.pasrc", cols = { { L"Source", 120 }, { L"Share", 0, flex = true }, { L"Damage", 80, "RIGHT" },
    { "DPS", 64, "RIGHT" } }, rows = srcRows } }
  local rows = {}
  for _, a in ipairs(s.rows) do
    rows[#rows + 1] = { a.name, KIND_PA[a.kind] or a.kind, Cell(Pct(a.share), a.share), Cell(a.n, a.n), Cell(F1(a.cpm), a.cpm),
      Cell(math.floor(a.perCast + 0.5), a.perCast), Cell(math.floor(a.avg + 0.5), a.avg) }
  end
  blocks[#blocks + 1] = { h = L"Abilities: uses per minute and damage per use" }
  blocks[#blocks + 1] = { table = { id = "combat.pacpm", cols = { { L"Ability", 0, flex = true }, { L"Kind", 100 }, { L"Share", 60, "RIGHT" },
    { L"Qty", 50, "RIGHT" }, { L"Per minute", 76, "RIGHT" }, { L"Per use", 104, "RIGHT" }, { L"Average hit", 90, "RIGHT", extra = true } }, rows = rows } }
  return Section("combat.paladin", L"Paladin summary (all fights)", blocks, true, r.fights)
end

-- Warriors: white swings, Heroic Strike, weapon specials, Rend; rage over the maximum.
local KIND_WR = WA.LR { melee = L"white hits", hs = "Heroic Strike", special = L"weapon special", dot = "DoT (Rend)", other = L"other" }
local function WarriorSummary(r, ctx, fights)
  local s = WA.Warrior.Summary(r, ctx, fights)
  local function Bar(pct) return ("%s %s"):format(Pct(pct), Muted(("|"):rep(math.floor(pct / 4 + 0.5)))) end
  local lost = 0
  for _, x in pairs(s.rage.bySpell) do lost = lost + x.over end
  local blocks = {
    { cards = {
      { label = L"Average DPS", value = F1(s.dps), sub = (L"%d fights, %d min"):format(r.fights, math.floor(s.seconds / 60 + 0.5)) },
      { label = L"White hits", value = s.melee and Pct(100 - s.melee.miss - s.melee.dodge) or "–",
        sub = s.melee and ("miss %s, dodge/parry %s, crit %s"):format(Pct(s.melee.miss), Pct(s.melee.dodge), Pct(s.melee.crit)) or (L"no data") },
      { label = "Heroic Strike", value = Pct(s.hsShare), sub = L"of your hits" },
      { label = L"Rage lost", value = s.rage.seen > 0 and tostring(math.floor(lost + 0.5)) or "–",
        sub = s.rage.seen > 0 and (L"%d rage from the logged sources"):format(math.floor(s.rage.gain + lost + 0.5)) or (L"no data in the fights"),
        tip = L"From the combat log: the rage event (Bloodrage, Charge, Shield Specialization, Unbridled Wrath...) itself says how much went over 100. Rage from white hits is not an event, so it does not show." },
    } },
  }
  local srcRows = {}
  for _, k in ipairs({ "melee", "hs", "special", "dot", "other" }) do
    if (s.sources[k] or 0) > 0 then
      srcRows[#srcRows + 1] = { KIND_WR[k], Cell(Bar(s.shares[k]), s.shares[k]), Cell(s.sources[k], s.sources[k]),
        Cell(F1(s.sources[k] / s.seconds), s.sources[k] / s.seconds) }
    end
  end
  blocks[#blocks + 1] = { h = L"Where the damage comes from" }
  blocks[#blocks + 1] = { table = { id = "combat.wrsrc", cols = { { L"Source", 120 }, { L"Share", 0, flex = true }, { L"Damage", 80, "RIGHT" },
    { "DPS", 64, "RIGHT" } }, rows = srcRows } }
  local rows = {}
  for _, a in ipairs(s.rows) do
    rows[#rows + 1] = { a.name, KIND_WR[a.kind] or a.kind, Cell(Pct(a.share), a.share), Cell(a.n, a.n), Cell(F1(a.cpm), a.cpm),
      Cell(math.floor(a.perCast + 0.5), a.perCast), Cell(math.floor(a.avg + 0.5), a.avg) }
  end
  blocks[#blocks + 1] = { h = L"Abilities: uses per minute and damage per use" }
  blocks[#blocks + 1] = { table = { id = "combat.wrcpm", cols = { { L"Ability", 0, flex = true }, { L"Kind", 110 }, { L"Share", 60, "RIGHT" },
    { L"Qty", 50, "RIGHT" }, { L"Per minute", 76, "RIGHT" }, { L"Per use", 104, "RIGHT" }, { L"Average hit", 90, "RIGHT", extra = true } }, rows = rows } }
  return Section("combat.warrior", L"Warrior summary (all fights)", blocks, true, r.fights)
end

-- The suggested rotation (WA-006): the order, per ability suggested vs measured with the DPS
-- between them and where every number comes from, the cooldowns, the notes.
local function RotDiff(d)
  if not d then return Cell(Muted("–"), -math.huge) end
  if d >= 0.05 then return Cell(Color(HEX.good, ("+%.1f"):format(d)), d) end
  if d <= -0.05 then return Cell(Muted(("−%.1f"):format(-d)), d) end
  return Cell("0.0", 0)
end
-- A spell's icon in a line of text (Rotation.lua R.SPELL; "" when it has none), one per spell of
-- a line such as "Presence of Mind, Arcane Power".
local function SpellIcons(x)
  local out = {}
  for _, sp in ipairs(x.spells or {}) do
    if sp.icon then out[#out + 1] = ("|TInterface\\Icons\\%s:14:14:0:0:64:64:5:59:5:59|t"):format(sp.icon) end
  end
  return #out > 0 and (table.concat(out) .. " ") or ""
end

-- The order as a row of spell icons: the name under each, its place in the order on the corner,
-- the condition in the tooltip under the game's own; after the last the circling arrows (the
-- first one you can use comes first again).
local function RotChain(rot)
  local items = {}
  for i, x in ipairs(rot.priority) do
    for _, sp in ipairs(x.spells or { { name = x.name } }) do
      items[#items + 1] = { icon = sp.icon and ("Interface\\Icons\\" .. sp.icon) or nil, label = sp.name, spell = sp.id,
        badge = tostring(i), tip = ("%d. %s"):format(i, x.when or "") }
    end
  end
  return { chain = { items = items, arrows = true, loop = true } }
end
UI.RotChain = RotChain

-- The pro tips of a rotation (Rotation.lua: each spec's own, and the biggest gain from your fights)
local function RotTips(rot)
  local list = {}
  for _, t in ipairs(rot.tips or {}) do list[#list + 1] = { level = t.level or "tip", title = t.title, text = t.text } end
  return list
end

-- a healer's section: the order, then every heal with its numbers (no DPS)
local function HealSection(rot)
  local blocks = { { p = rot.summary }, RotChain(rot) }
  local tips = RotTips(rot)
  if #tips > 0 then
    blocks[#blocks + 1] = { h = L"Pro tips and tricks" }
    blocks[#blocks + 1] = { tips = tips }
  end
  local prio = {}
  for i, x in ipairs(rot.priority) do prio[#prio + 1] = { Cell(i .. ".", i), Cell(SpellIcons(x) .. x.name, x.name), x.when } end
  blocks[#blocks + 1] = { h = "Which heal when" }
  blocks[#blocks + 1] = { table = { id = "combat.rot.prio", cols = { { "#", 30, "RIGHT" }, { L"Ability", 130 }, { L"When", 0, flex = true } }, rows = prio } }
  local rows = {}
  for _, x in ipairs(rot.rows) do
    rows[#rows + 1] = { cells = { Cell(SpellIcons(x) .. x.name, x.name), Cell(x.amount, x.amount), Cell(F1(x.hps), x.hps), Cell(F1(x.hpm), x.hpm),
      Cell(x.cost, x.cost), x.note, x.from }, tip = x.name .. "\n" .. x.from }
  end
  blocks[#blocks + 1] = { h = "Your heals at your level" }
  blocks[#blocks + 1] = { table = { id = "combat.heal", cols = { { L"Ability", 130 }, { "Heals", 60, "RIGHT" }, { "Per second", 76, "RIGHT" },
    { "Per mana", 68, "RIGHT" }, { "Mana", 48, "RIGHT" }, { "", 90 }, { L"Source", 0, flex = true } }, rows = rows } }
  for _, n in ipairs(rot.notes) do blocks[#blocks + 1] = { p = n, muted = true } end
  return Section("combat.rot", L"Suggested rotation · " .. rot.spec, blocks, true, #rot.rows)
end

local function RotationSection(rot, report)
  if rot.heal then return HealSection(rot) end
  local blocks = {}
  local head = (L"Expected %s DPS with this order"):format(Color(HEX.gold, F1(rot.dps)))
  if rot.now then
    head = head .. (L"; the model at your measured rates gives %s DPS (%s), your fights' measured DPS is %s. The DPS column shows the difference per ability; it adds up to this."):format(
      F1(rot.now), (rot.dps - rot.now >= 0 and "+" or "−") .. F1(math.abs(rot.dps - rot.now)), F1(report and report.dps))
  else
    head = head .. L". You have no recorded fights yet, so the measured column is empty."
  end
  blocks[#blocks + 1] = { p = head }
  blocks[#blocks + 1] = RotChain(rot)
  local tips = RotTips(rot)
  if #tips > 0 then
    blocks[#blocks + 1] = { h = L"Pro tips and tricks" }
    blocks[#blocks + 1] = { tips = tips }
  end
  local prio = {}
  for i, x in ipairs(rot.priority) do prio[#prio + 1] = { Cell(i .. ".", i), Cell(SpellIcons(x) .. x.name, x.name), x.when } end
  blocks[#blocks + 1] = { h = L"Order (the first one you can use right now)" }
  blocks[#blocks + 1] = { table = { id = "combat.rot.prio", cols = { { "#", 30, "RIGHT" }, { L"Ability", 130 }, { L"When", 0, flex = true } }, rows = prio } }
  local rows = {}
  for _, x in ipairs(rot.rows) do
    rows[#rows + 1] = { cells = { Cell(SpellIcons(x) .. x.name, x.name), x.plan, x.measured or Muted("–"), RotDiff(x.diff), x.from }, tip = x.name .. "\n" .. x.from }
  end
  blocks[#blocks + 1] = { h = L"Per ability: suggested and measured" }
  blocks[#blocks + 1] = { table = { id = "combat.rot", cols = { { L"Ability", 110 }, { L"Suggested", 200 }, { L"Measured", 150 },
    { "DPS", 56, "RIGHT" }, { L"Source", 0, flex = true } }, rows = rows } }
  if #rot.cooldowns > 0 then
    local cds = {}
    for _, x in ipairs(rot.cooldowns) do
      cds[#cds + 1] = { cells = { Cell(SpellIcons(x) .. x.name, x.name), x.plan, x.measured or Muted("–"), x.from }, tip = x.name .. "\n" .. x.from }
    end
    blocks[#blocks + 1] = { h = L"Cooldowns (the value of one use; not in the DPS above)" }
    blocks[#blocks + 1] = { table = { id = "combat.rot.cd", cols = { { L"Ability", 110 }, { L"Suggested", 200 }, { L"Measured", 110 },
      { L"Source", 0, flex = true } }, rows = cds } }
  end
  for _, n in ipairs(rot.notes) do blocks[#blocks + 1] = { p = n, muted = true } end
  return Section("combat.rot", L"Suggested rotation · " .. rot.spec, blocks, true, #rot.rows)
end

local function RoleButtons()
  local cur = WA.charDB and WA.charDB.role or nil
  local function Pick(role)
    return function()
      WA.charDB.role = role
      UI.cache = {}
      UI.Draw()
    end
  end
  return { buttons = {
    { label = L"Role: automatic", width = 150, active = cur == nil, onClick = Pick(nil) },
    { label = "DPS", width = 70, active = cur == "dps", onClick = Pick("dps") },
    { label = "Tank", width = 70, active = cur == "tank", onClick = Pick("tank") },
    { label = L"Healer", width = 90, active = cur == "healer", onClick = Pick("healer") },
  } }
end

-- WA-017: a healer's own part of the Combat page, measured from the combat log's heal events
local function HealerSection()
  local C = WA.Combat
  local maxMana = UnitPowerMax and UnitPowerMax("player", 0) or nil
  local r = C.HealReport(G.HealFights(), maxMana)
  if not r then
    return Section("combat.healer", L"Healing", { RoleButtons(), { p = L"No healing in the recorded fights yet: heal in a group, then run the uploader on your combat log.", muted = true } }, true)
  end
  local blocks = {
    RoleButtons(),
    { p = (L"%d fights, %d s of combat. Measured from the combat log's heal events: effective healing (overheal left out), overheal, absorbs and the mana your casts cost. " ..
      L"There is no reference to grade healing against, so this page gives numbers and plain notes, not a score."):format(r.fights, math.floor(r.dur + 0.5)), muted = true },
    { cards = {
      { label = "HPS", value = F1(r.hps), sub = L"effective healing per second of combat" },
      { label = L"Overheal", value = r.overPct and Pct(r.overPct) or "–", sub = Pct(r.overPct and 100 - r.overPct) .. L" of the healing was needed" },
      { label = L"Mana per second", value = F1(r.mps), sub = r.hpm and ((L"%s healing per mana"):format(F1(r.hpm))) or "–" },
      { label = L"Mana lasts", value = r.lastsSeconds and ((L"%d s"):format(math.floor(r.lastsSeconds + 0.5))) or "–",
        sub = L"estimate: your pool at this pace, no regeneration" },
    } },
  }
  local rows = {}
  for _, s in ipairs(r.rows) do
    rows[#rows + 1] = { cells = { s.name, Cell(s.n, s.n), Cell(Pct(s.n > 0 and s.crit / s.n * 100 or 0), s.crit), Cell(s.amount, s.amount),
      Cell(Pct(s.share), s.share), Cell(Pct(s.overPct), s.overPct) } }
  end
  blocks[#blocks + 1] = { h = L"Heals by ability" }
  blocks[#blocks + 1] = { table = { id = "combat.healab", cols = { { L"Ability", 0, flex = true }, { "Heals", 60, "RIGHT" }, { "Crit", 60, "RIGHT" },
    { L"Healing", 80, "RIGHT" }, { L"Share", 60, "RIGHT" }, { L"Overheal", 76, "RIGHT" } }, rows = rows } }
  if r.absorbed > 0 then
    blocks[#blocks + 1] = { p = (L"Absorbs: %d damage prevented by your shields (counted apart from healing)."):format(r.absorbed), muted = true }
  end
  if #r.tips > 0 then blocks[#blocks + 1] = { tips = r.tips } end
  return Section("combat.healer", L"Healing · all fights", blocks, true, #r.rows)
end

-- WA-022 / WA-023: a tank's own part of the Combat page, measured from the combat log's events on you
local function TankSection(all)
  local r = WA.Combat.TankReport(all)
  if not r then
    return Section("combat.tank", L"Tanking", { RoleButtons(), { p = L"No damage taken is recorded in these fights yet: run the uploader on your combat log (it records what enemies did to you).", muted = true } }, true)
  end
  local blocks = {
    RoleButtons(),
    { p = (L"%d fights, %d s of combat. Measured from the combat log's events on you: hits from hostile and neutral mobs, the attacks you avoided, and your deaths. " ..
      L"Threat is not shown: its multipliers are not verified for Forever. No score: there is nothing to grade tanking against."):format(r.fights, math.floor(r.dur + 0.5)), muted = true },
    { cards = {
      { label = L"Damage taken per second", value = F1(r.dps), sub = (L"%d hits, %d damage"):format(r.hits, r.dmg) },
      { label = L"Avoided", value = Pct(r.avoidPct), sub = (L"%d of %d attacks (miss, dodge, parry, block, absorb)"):format(r.avoided, r.attacks) },
      { label = L"Taken off by mitigation", value = Pct(r.mitigatedPct), sub = L"blocked, absorbed and resisted, of the damage coming in" },
      { label = L"Critical and crushing", value = Pct(r.critPct), sub = (L"crushing blows: %s of the hits"):format(Pct(r.crushPct)) },
    } },
  }
  local rows = {}
  for _, x in ipairs(r.kinds) do rows[#rows + 1] = { cells = { x.kind, Cell(x.n, x.n), Cell(Pct(x.pct), x.pct) } } end
  if #rows > 0 then
    blocks[#blocks + 1] = { h = L"Attacks you avoided" }
    blocks[#blocks + 1] = { table = { id = "combat.avoid", cols = { { L"Kind", 0, flex = true }, { "Count", 70, "RIGHT" }, { L"Of all attacks", 100, "RIGHT" } }, rows = rows } }
  end
  if #r.tips > 0 then blocks[#blocks + 1] = { tips = r.tips } end
  return Section("combat.tank", L"Tanking · all fights", blocks, true, r.hits + r.avoided)
end

function UI.pages.combat()
  local role = G.Role and G.Role() or "dps"
  local healer = role == "healer"
  local tank = role == "tank"
  local all = G.Fights()
  table.sort(all, function(a, b) return a.start > b.start end)
  local counts = { log = 0, live = 0, meter = 0 }
  for _, f in ipairs(all) do counts[f.source or "log"] = (counts[f.source or "log"] or 0) + 1 end
  UI.status = (L"%d fights: %d recorded in game, %d from the combat log"):format(#all, counts.live + counts.meter, counts.log)
  UI.head.combat = { L"Combat", L"Every fight is recorded on its own; pick one from the list for its details" }
  if #all == 0 then
    if healer then return { HealerSection() } end
    if tank then return { TankSection(all) } end
    return { { empty = { L"No recorded fights yet", L"The addon records every fight on its own: hit a mob, and once the fight is over it will be here." } } }
  end
  local hunter = G.Class() == "HUNTER"
  local shaman = G.Class() == "SHAMAN"
  local druid = G.Class() == "DRUID"
  local warlock = G.Class() == "WARLOCK"
  local mage = G.Class() == "MAGE"
  local warrior = G.Class() == "WARRIOR"
  local priest = G.Class() == "PRIEST"
  local paladin = G.Class() == "PALADIN"
  local ctx = G.Supported() and G.Context("damage") or nil
  local baseline = ctx and ctx.baseline or nil
  local function Score(x)
    if hunter then return WA.Hunter.Score(x, ctx) end
    if shaman then return WA.Shaman.Score(x, ctx) end
    if druid then return WA.Druid.Score(x, ctx) end
    if warlock then return WA.Warlock.Score(x, ctx) end
    if mage then return WA.Mage.Score(x, ctx) end
    if warrior then return WA.Warrior.Score(x, ctx) end
    if priest then return WA.Priest.Score(x, ctx) end
    if paladin then return WA.Paladin.Score(x, ctx) end
    return WA.Combat.Score(x, WA.Combat.Comparable(x, ctx) and baseline or nil)
  end
  local out = {}
  if healer then out[#out + 1] = HealerSection()
  elseif tank then out[#out + 1] = TankSection(all)
  elseif WA.charDB and WA.charDB.role then out[#out + 1] = RoleButtons() end  -- a role chosen by hand can be undone here

  local f = all[1]
  for _, x in ipairs(all) do if x.start == UI.selFight then f = x end end
  local sc = Score(f)
  local prov = WA.Combat.Provenance(f, ctx)
  local P = {}
  for _, r in ipairs(prov) do P[r.key] = r end
  UI.head.combat[2] = (L"%s%s · %s · source: %s"):format(TargetName(f), (f.targetLevel or 0) > 0 and (" (" .. f.targetLevel .. ")") or "",
    date(L"%m/%d %H:%M", f.start), SOURCE_NAME[f.source or "log"] or "?")
  out[#out + 1] = { cards = {
    { label = L"Score", value = Grade(sc), sub = sc and (L"0–100, S is the best") or (L"not enough data"),
      tip = hunter and (L"DPS against the expected, Auto Shot uptime, the pet's share, range, Serpent Sting, shots per minute.")
        or shaman and (L"DPS against the expected, swing uptime, shocks per minute, totem in long fights, Stormstrike on cooldown.")
        or druid and (L"DPS against the expected; in Cat Form swing uptime, wasted energy, finisher combo points, Rake; without Cat Form spells per minute.")
        or warlock and (L"DPS against the expected, continuous casting (wand included), DoT in longer fights, wasted Life Tap.")
        or mage and (L"DPS against the expected, continuous casting (wand included), wasted mana potion or mana gem.")
        or warrior and (L"DPS against the expected, continuous swinging, rage lost over 100 (from the combat log's rage events).")
        or priest and (L"DPS against the expected, continuous casting (wand included), Shadow Word: Pain in longer fights, wasted mana potion.")
        or paladin and (L"DPS against the expected, continuous swinging, Holy Strike against its cooldown, wasted mana potion.")
        or (L"DPS against what your gear should give, wasted energy, Eviscerate combo points, Slice and Dice uptime, abilities per minute.") },
    { label = "DPS", value = P.dps.text, sub = P.dps.status .. (P.model and P.model.value and (L" · expected " .. P.model.text .. L" (simulated)") or ""),
      tip = P.dps.from .. (P.model and (L"\nExpected: " .. P.model.from) or "") },
    hunter and (function()
      local _, sh = WA.Hunter.Sources(f.ab, f.dmg)
      return { label = L"Pet share", value = Pct(sh.pet), sub = (L"ranged %d%%, melee %d%%"):format(math.floor(sh.ranged + 0.5), math.floor(sh.melee + 0.5)) }
    end)() or shaman and (function()
      local _, sh = WA.Shaman.Sources(f.ab, f.dmg)
      return { label = L"Melee share", value = Pct(sh.melee + sh.imbue), sub = (L"spells %d%%, totem %d%%"):format(math.floor(sh.spell + 0.5), math.floor(sh.totem + 0.5)) }
    end)() or druid and (function()
      local _, sh = WA.Druid.Sources(f.ab, f.dmg)
      return { label = L"Cat Form share", value = Pct(sh.melee + sh.cat + sh.bleed), sub = (L"bleed %d%%, spells %d%%"):format(math.floor(sh.bleed + 0.5), math.floor(sh.spell + 0.5)) }
    end)() or warlock and (function()
      local _, sh = WA.Warlock.Sources(f.ab, f.dmg)
      return { label = L"DoT share", value = Pct(sh.dot + sh.drain), sub = (L"demon %d%%, wand %d%%"):format(math.floor(sh.pet + 0.5), math.floor(sh.wand + 0.5)) }
    end)() or mage and (function()
      local _, sh = WA.Mage.Sources(f.ab, f.dmg)
      return { label = L"Direct spells", value = Pct(sh.nuke), sub = (L"AoE %d%%, wand %d%%"):format(math.floor(sh.aoe + 0.5), math.floor(sh.wand + 0.5)) }
    end)() or warrior and (function()
      local _, sh = WA.Warrior.Sources(f.ab, f.dmg)
      return { label = L"White hit share", value = Pct(sh.melee), sub = ("Heroic Strike %d%%, special %d%%"):format(math.floor(sh.hs + 0.5), math.floor(sh.special + 0.5)) }
    end)() or priest and (function()
      local _, sh = WA.Priest.Sources(f.ab, f.dmg)
      return { label = L"Spell share", value = Pct(sh.nuke + sh.flay + sh.dot), sub = (L"DoT %d%%, wand %d%%"):format(math.floor(sh.dot + 0.5), math.floor(sh.wand + 0.5)) }
    end)() or paladin and (function()
      local _, sh = WA.Paladin.Sources(f.ab, f.dmg)
      return { label = L"White hit share", value = Pct(sh.melee), sub = ("seal %d%%, Holy Strike %d%%"):format(math.floor(sh.seal + 0.5), math.floor(sh.hs + 0.5)) }
    end)() or { label = L"Damage", value = tostring(f.dmg or 0), sub = (f.ab and #f.ab or 0) .. L" abilities" },
    { label = L"Length", value = F1(f.dur) .. L" s", sub = f.casts and (#f.casts .. L" uses") or "" },
  } }
  if f.source == "live" and not f.detailed then
    out[#out + 1] = { tips = { { level = "info", text = L"No hit table in this fight: the addon only counts the target's hits while you play solo." } } }
  end

  local list = {}
  for i = 1, math.min(60, #all) do
    local x = all[i]
    local s2 = Score(x)
    list[#list + 1] = { cells = { Cell(date(L"%m/%d %H:%M", x.start), x.start), TargetName(x) .. ((x.targetLevel or 0) > 0 and (" (" .. x.targetLevel .. ")") or ""),
      Cell((x.dur or 0) > 0 and F1(x.dmg / x.dur) or "–", (x.dur or 0) > 0 and x.dmg / x.dur or -1), Cell(Grade(s2), s2 and s2.total or -1),
      Cell(F1(x.dur) .. L" s", x.dur), SOURCE_NAME[x.source or "log"] or "?" },
      selected = x == f, onClick = function() UI.selFight = x.start UI.cache.combat = nil UI.Draw() end }
  end
  out[#out + 1] = Section("combat.list", L"Fights", { { table = { id = "combat.list", cols = { { L"When", 90 }, { L"Target", 0, flex = true },
    { "DPS", 64, "RIGHT" }, { L"Points", 74, "RIGHT" }, { L"Length", 70, "RIGHT", extra = true }, { L"Source", 96, extra = true } }, rows = list, limit = 6 } } }, true, #all)

  -- where every number above comes from, and what kind of number it is
  local STATUS_COLOR = { [L"measured"] = HEX.good, [L"estimated"] = HEX.gold, [L"simulated"] = "8fb8ff", [L"not assessable"] = HEX.warn }
  local provRows = {}
  for _, r in ipairs(prov) do
    provRows[#provRows + 1] = { cells = { r.label, Color(STATUS_COLOR[r.status] or "ffffff", r.status), Cell(r.text, r.value or -1), r.from },
      tip = r.label .. ": " .. r.from }
  end
  out[#out + 1] = Section("combat.prov", L"Where the numbers come from", { { p = L"measured: summed from the source · estimated: from indirect data · simulated: computed by a model · " ..
    L"not assessable: no data for it (shown as –, not 0).", muted = true },
    { table = { id = "combat.prov", cols = { { L"What", 190 }, { L"Status", 104 }, { L"Value", 80, "RIGHT" }, { L"From", 0, flex = true } },
      rows = provRows } } }, true, #prov)

  if sc then
    local rows = {}
    for _, p in ipairs(sc.parts) do
      local pct = p.max > 0 and p.points / p.max or 0
      local col = pct >= 0.8 and HEX.good or (pct >= 0.5 and HEX.gold or HEX.warn)
      rows[#rows + 1] = { p.label, Cell(Color(col, ("%d / %d"):format(math.floor(p.points + 0.5), p.max)), pct), p.text }
    end
    out[#out + 1] = Section("combat.score", L"Why the score is what it is", { { p = L"The score compares your measured data with typical play; " ..
      L"a low part is not a proven mistake on its own (see the advice for what can be proven).", muted = true }, { table = { id = "combat.score",
      cols = { { L"What counts", 210 }, { L"Points", 70, "RIGHT" }, { L"Details", 0, flex = true } }, rows = rows } } }, true)
  end

  local ab = {}
  for _, a in ipairs(f.ab or {}) do ab[#ab + 1] = a end
  WA.Model.Stable(ab, function(a, b) return (a.dmg or 0) > (b.dmg or 0) end)
  out[#out + 1] = Section("combat.fab", L"Abilities in this fight", { { table = { id = "combat.fab", cols = ABILITY_COLS,
    rows = AbilityRows(ab, f.dmg or 0) } } }, true, #ab)

  if f.casts and #f.casts > 0 then
    local rows = {}
    for i, c in ipairs(f.casts) do
      rows[#rows + 1] = { Cell(Clock(c[1]), c[1]), c[2], Cell((c[3] or -1) >= 0 and c[3] or "–", c[3] or -1),
        Cell((c[4] or 0) > 0 and c[4] or "", c[4] or 0), Cell(i, i) }
    end
    out[#out + 1] = Section("combat.casts", L"What you used when", { { table = { id = "combat.casts", cols = { { L"Time", 70 },
      { L"Ability", 0, flex = true }, { L"Energy", 70, "RIGHT" }, { "Combo", 60, "RIGHT" }, { "#", 40, "RIGHT", extra = true } }, rows = rows, limit = 12 } } },
      false, #f.casts)
  end

  -- all fights together (the web app's combat page)
  local r = WA.Combat.Report(all, nil, hunter and WA.Hunter.Advise or shaman and WA.Shaman.Advise or druid and WA.Druid.Advise or warlock and WA.Warlock.Advise or mage and WA.Mage.Advise or warrior and WA.Warrior.Advise or priest and WA.Priest.Advise or paladin and WA.Paladin.Advise or nil)
  if not r then return out end
  if hunter then out[#out + 1] = HunterSummary(r, ctx) end
  if shaman then out[#out + 1] = ShamanSummary(r, ctx) end
  if druid then out[#out + 1] = DruidSummary(r, ctx) end
  if warlock then out[#out + 1] = WarlockSummary(r, ctx, all) end
  if mage then out[#out + 1] = MageSummary(r, ctx, all) end
  if warrior then out[#out + 1] = WarriorSummary(r, ctx, all) end
  if priest then out[#out + 1] = PriestSummary(r, ctx, all) end
  if paladin then out[#out + 1] = PaladinSummary(r, ctx, all) end
  if #r.advice > 0 then
    local tips = {}
    for _, a in ipairs(r.advice) do tips[#tips + 1] = { level = a.level, title = a.title, text = a.text } end
    out[#out + 1] = Section("combat.advice", L"Advice from all your fights", { { tips = tips } }, true, #tips)
  end
  local blocks = {
    { p = (L"%d fights, %d min, average %s DPS%s"):format(r.fights, math.floor(r.seconds / 60 + 0.5), F1(r.dps),
      r.energyCappedPct and (L" · at the energy cap " .. Pct(r.energyCappedPct)) or "") },
    { p = (L"Auto-attack: %s miss, %s dodge, %s glancing, %s crit · abilities: %s miss, %s crit")
      :format(Pct(r.white.miss), Pct(r.white.dodge), Pct(r.white.glance), Pct(r.white.crit), Pct(r.yellow.miss), Pct(r.yellow.crit)), muted = true },
    { table = { id = "combat.ab", cols = ABILITY_COLS, rows = AbilityRows(r.abilities, r.damage) } },
  }
  if #r.finishers > 0 or #r.auras > 0 then
    local rows2 = {}
    for _, x in ipairs(r.finishers) do rows2[#rows2 + 1] = { x.name, "finisher", Cell(x.casts .. L" ×, average " .. F1(x.avgCp) .. " CP", x.casts) } end
    for _, x in ipairs(r.auras) do rows2[#rows2 + 1] = { x.name, "buff", Cell(Pct(x.uptimePct) .. " uptime", x.uptimePct) } end
    blocks[#blocks + 1] = { h = L"Finishers and buffs" }
    blocks[#blocks + 1] = { table = { id = "combat.fin", cols = { { L"Name", 0, flex = true }, { L"Kind", 90 }, { L"Value", 220 } }, rows = rows2 } }
  end
  if #r.byLevel > 0 then
    local rows3 = {}
    for _, x in ipairs(r.byLevel) do
      rows3[#rows3 + 1] = { Cell((x.diff > 0 and "+" or "") .. x.diff, x.diff), Cell(x.fights, x.fights), Cell(F1(x.dps), x.dps), Cell(Pct(x.missPct), x.missPct) }
    end
    blocks[#blocks + 1] = { h = L"By target level" }
    blocks[#blocks + 1] = { table = { id = "combat.lvl", cols = { { L"Level difference", 0, flex = true }, { L"Combat", 70, "RIGHT" },
      { "DPS", 80, "RIGHT" }, { L"White miss", 90, "RIGHT" } }, rows = rows3 } }
  end
  out[#out + 1] = Section("combat.all", L"Summary, all fights", blocks, false, r.fights)
  -- the model behind the numbers: the engine's status for every spec of your class, the addon's
  -- own model, and the reference functions that apply to you (spec §6)
  do
    local C = WA.Combat
    local class = G.Class()
    local cm = C.CLASS_MODELS[class or ""]
    if cm then
      local spec = G.Spec and G.Spec() or {}
      local mainTab, pts = spec.tab, spec.tab and (spec.points[spec.tab] or 0) or 0
      local rows5 = {}
      for i, t in ipairs(cm.tabs) do
        local mine = mainTab == i
        rows5[#rows5 + 1] = { (mine and "> " or "") .. cm.name .. " " .. t[1], t[2],
          cm.waystone and (L"yes (leveling model)") or (L"no"),
          C.SIM_STATUS_TEXT[t[2]] .. (mine and (L" · the model counts with this one (" .. pts .. L" points)") or "") }
      end
      local refs = {}
      local function Ref(label, value, from) refs[#refs + 1] = { label, value, from } end
      if class == "ROGUE" then
        local link = GetInventoryItemLink and GetInventoryItemLink("player", 16)
        local sub = link and select(7, GetItemInfoInstant(link)) or nil
        local per, norm = C.REF.SinisterStrikeAp(100, sub)
        if per then
          Ref("Sinister Strike +100 AP", ("+%s"):format(F1(per)), (L"100 × %s / 14 (your main hand's normalized speed; " .. C.REF.ssSource .. ")"):format(F1(norm)))
        end
      end
      if class == "HUNTER" then
        local base, pos, neg = G.Read("ap", UnitAttackPower, "player")
        local rb, rpos, rneg = G.Read("rap", UnitRangedAttackPower, "player")
        local melee = (base or 0) + (pos or 0) + (neg or 0)
        local ranged = (rb or 0) + (rpos or 0) + (rneg or 0)
        Ref(L"Pet's inherited AP", ("+%d"):format(math.floor(C.REF.HunterPetAp(melee, ranged) + 0.5)),
          (L"0.10 × max(%d melee, %d ranged AP); fixed when summoned, does not change until resummoned (%s)"):format(melee, ranged, C.REF.petSource))
      end
      if class == "WARLOCK" and GetSpellBonusDamage then
        -- the game's per-school numbers already include the general bonus: S = max(shadow, fire)
        local shadow, fire = G.Read("sp6", GetSpellBonusDamage, 6) or 0, G.Read("sp3", GetSpellBonusDamage, 3) or 0
        local ap, sp, s = C.REF.WarlockDemon(0, shadow, fire)
        Ref(L"Demon's inherited AP / spell damage", ("+%d / +%d"):format(math.floor(ap + 0.5), math.floor(sp + 0.5)),
          (L"S = max(%d shadow, %d fire) = %d (the game's per-school value already includes the general bonus); 0.17 × S and 0.10 × S (%s)"):format(shadow, fire, s, C.REF.demonSource))
      end
      -- WA-030: which spec the model counts for and why; chosen by hand for a mixed build
      local specButtons = { { label = L"Spec: automatic", width = 140, active = not spec.manual, onClick = function()
        WA.charDB.spec = nil UI.Refresh() end } }
      for i, name in ipairs(WA.Model.SPEC_NAMES[class] or {}) do
        specButtons[#specButtons + 1] = { label = name, width = 110, active = spec.manual and spec.tab == i, onClick = function()
          WA.charDB.spec = i UI.Refresh() end }
      end
      local blocks5 = {
        { p = ("%s %s."):format(Color(HEX.gold, spec.name and (L"The model counts for the %s spec:"):format(spec.name) or "Spec:"), spec.from or "–") },
        { buttons = specButtons },
      }
      if cm.note then blocks5[#blocks5 + 1] = { p = cm.note, muted = true } end
      if #refs > 0 then
        blocks5[#blocks5 + 1] = { h = L"Reference functions (the model's inputs)" }
        blocks5[#blocks5 + 1] = { table = { id = "combat.refs", cols = { { L"What", 190 }, { L"Value", 90, "RIGHT" }, { L"From", 0, flex = true } }, rows = refs } }
      end
      out[#out + 1] = Section("combat.models", L"Model for your class" .. (spec.name and (" · " .. spec.name) or ""), blocks5, false, #refs)
    end
  end
  -- WA-006: the suggested rotation for your spec, beside your fights (a calculation, not a verdict)
  if ctx then
    local rot, why = WA.Rotation.Build(ctx)
    if rot then
      out[#out + 1] = RotationSection(rot, r)
    elseif why then
      out[#out + 1] = Section("combat.rot", L"Suggested rotation", { { p = L"No suggested rotation for this yet: " .. why .. ".", muted = true } }, false)
    end
  end
  if r.cooldowns and #r.cooldowns > 0 then
    local rows4 = {}
    for _, u in ipairs(r.cooldowns) do
      local from = (L"%d fights, %d s of combat; of that, %d s on cooldown%s. Cooldown: %s")
        :format(u.fights, math.floor(u.seconds + 0.5), math.floor(u.active + 0.5),
          u.carried > 0 and (" (" .. math.floor(u.carried + 0.5) .. L" s carried over from the previous fight)") or "", u.source)
      rows4[#rows4 + 1] = { u.name, Cell(u.cd >= 60 and (math.floor(u.cd / 60) .. L" min") or (u.cd .. L" s"), u.cd), Cell(u.casts, u.casts),
        u.pct and Cell(Pct(u.pct), u.pct) or Cell("–", -1), from }
    end
    out[#out + 1] = Section("combat.cd", L"Cooldown usage", {
      { p = L"measured, from the combat log's casts: the share of combat time the ability was on cooldown (" .. WA.Combat.CD_METHOD .. "; " ..
        L"instant abilities, so no cast time or GCD wait). Only cooldowns verified for Forever, and only fights after the first " ..
        L"use. A low value is not a mistake: the fight may be shorter than the cooldown, or the ability could not be used.", muted = true },
      { table = { id = "combat.cd", cols = { { L"Ability", 120 }, { "Cooldown", 70, "RIGHT" }, { "Cast", 50, "RIGHT" },
        { L"Usage", 90, "RIGHT" }, { L"From", 0, flex = true } }, rows = rows4 } } }, true, #rows4)
  end
  return out
end

---------------------------------------------------------------------------
-- Pet (hunters): your pet, what to teach it, the best beasts for your level, the bestiary
---------------------------------------------------------------------------
local HAPPY = WA.LR { "|cffff5555unhappy|r", "|cffffd100content|r", "|cff55ff55happy|r" }
local function FamilyHu(name)
  local f = WA.Pets.FAMILY[name]
  return f and f.hu or (name or "?")
end
local function Teaches(b)
  local list = {}
  for name, rank in pairs(b.teaches) do list[#list + 1] = name .. " " .. rank end
  table.sort(list)
  return table.concat(list, ", ")
end
local function BeastRow(e, level)
  local b = e.beast or e
  local factor = e.factor or WA.Pets.DpsFactor(b)
  local name = b.name .. (b.rare and Color(HEX.gold, " *") or "")
  local taught = Teaches(b)
  return { cells = { Cell(name, b.name), Cell(FamilyHu(b.family), b.family),
    Cell(b.speed < 200 and Color(HEX.good, WA.Pets.SpeedLabel(b)) or WA.Pets.SpeedLabel(b), b.speed),
    Cell(("%.2f×"):format(factor), factor),
    Cell(WA.Pets.Where(b) .. ((level and b.elite) and Color(HEX.warn, L" – with a group") or ""), b.min),
    taught },
    tip = (L"%s – %s\nAttack speed: %s\nTeaches: %s"):format(b.name, Plain(FamilyHu(b.family)), WA.Pets.SpeedLabel(b),
      taught ~= "" and taught or (L"nothing")) }
end
local BEAST_COLS = WA.LR { { L"Beast", 0, flex = true }, { L"Family", 150 }, { L"Attack", 96, "RIGHT" }, { L"Damage", 60, "RIGHT" },
  { L"Where", 230 }, { L"Teaches", 0, flex = true, extra = true } }

-- Pet share of your damage in the recorded fights (the newest 50).
local function PetShare()
  local fights = G.Fights()
  table.sort(fights, function(a, b) return a.start > b.start end)
  local pet, total, n = 0, 0, 0
  for i = 1, math.min(50, #fights) do
    local f = fights[i]
    for _, a in ipairs(f.ab or {}) do
      local base = (a.name or ""):gsub(" %(dot%)$", "")
      if base:sub(1, 5) == "Pet: " or WA.Hunter.PET[base] then pet = pet + (a.dmg or 0) end
    end
    total, n = total + (f.dmg or 0), n + 1
  end
  return total > 0 and pet / total * 100 or nil, n
end

function UI.pages.pet()
  UI.head.pet = { "Pet", L"What to teach your pet, where to tame a better one, and what each family is good for" }
  if G.Class() ~= "HUNTER" then
    return { { empty = { L"Hunters only", L"The Pet page is about the hunter's pet." } } }
  end
  local PT = WA.Pets
  local level = UnitLevel("player") or 1
  local pet = G.Pet()
  local out = {}
  local share, nFights = PetShare()
  local tr = pet and PT.HasData() and PT.Training({ level = level, pet = pet, taught = G.Taught() }) or nil
  out[#out + 1] = { cards = {
    { label = "Pet", value = pet and (pet.name or "?") or Muted(L"no"),
      sub = pet and (L"%s, level %s"):format(Plain(FamilyHu(pet.family)), tostring(pet.level or "?")) or "Call Pet / Tame Beast" },
    { label = "Training point", value = tr and tostring(tr.left) or "–", sub = pet and pet.tp and (L"total " .. pet.tp) or "" },
    { label = L"Mood", value = pet and pet.happiness and HAPPY[pet.happiness] or "–",
      sub = pet and pet.loyalty and tostring(pet.loyalty) or (L"feed it to keep it happy") },
    { label = L"Pet share of your damage", value = share and Pct(share) or "–", sub = nFights > 0 and (nFights .. L" fights") or (L"no recorded fights"),
      tip = L"While leveling a good pet does 25–40% of your damage." },
  } }
  local warn = {}
  if not PT.HasData() then warn[#warn + 1] = L"PetData.lua is missing (the list of beasts): node scripts/build-pets.mjs --install" end
  if not G.Taught() then warn[#warn + 1] = L"Open the Beast Training window once: that is how the addon sees which ranks you can already teach." end
  if pet and not UnitExists("pet") then warn[#warn + 1] = L"Your pet is not out now: showing the state it was last seen in." end
  Add(out, Warnings(warn))

  if tr then
    local STATUS = { teach = Color(HEX.good, L"teach"), tame = Color(HEX.gold, L"tame"), done = Muted(L"learned"),
      later = Muted(L"later"), skip = Muted(L"do not teach") }
    local ORDER = { teach = 1, tame = 2, done = 3, later = 4, skip = 5 }
    local rows = {}
    for _, r in ipairs(tr.rows) do
      local how
      if r.status == "teach" then
        how = L"in the Beast Training window" .. (r.fits == false and Color(HEX.warn, L" (not enough training points)") or "")
      elseif r.status == "tame" then
        local t = {}
        for _, b in ipairs(r.teachers or {}) do t[#t + 1] = b.name .. Muted(" – " .. PT.Where(b)) end
        if #t > 0 then how = L"Tame: " .. table.concat(t, "; ")
        elseif r.laterTeacher then how = Muted((L"From level %d: "):format(r.laterTeacher.min)) .. r.laterTeacher.name .. Muted(" – " .. PT.Where(r.laterTeacher))
        else how = Muted(L"no tameable beast teaches it") end
      elseif r.status == "later" then
        how = r.petLevel and L("pet level %s+"):format(r.petLevel) or ""
      elseif r.status == "skip" then
        how = r.hu
      else
        how = r.next and Muted((L"next rank: pet level %d"):format(r.next.level)) or Muted(L"the highest rank")
      end
      local rank = r.status == "done" and tostring(r.have) or ((r.have > 0 and (r.have .. " » ") or "") .. tostring(r.rank or "?"))
      rows[#rows + 1] = { cells = { r.ability, Cell(STATUS[r.status] or r.status, ORDER[r.status] or 9), rank,
        Cell((r.tp and r.status ~= "done") and r.tp or "", r.tp or 0), how },
        tip = r.ability .. ": " .. (r.hu or "") .. (r.desc and ("\n" .. r.desc) or "") }
    end
    out[#out + 1] = Section("pet.train", L"What to teach your pet", { { p = (L"%s, level %d, %d free training points. The pet can only learn a rank " ..
      L"you have already learned from a tamed beast (Beast Training); a new rank gives back the old one's points."):format(Plain(FamilyHu(tr.family)), pet.level or 0, tr.left),
      muted = true },
      { table = { id = "pet.train", cols = { { L"Ability", 130 }, { L"To do", 80 }, { L"Rank", 60 }, { "TP", 40, "RIGHT" }, { L"How", 0, flex = true } },
        rows = rows } } }, true, #rows)
  elseif pet then
    Add(out, { tips = { { level = "info", text = (L"The pet's family (%s) is not in the data."):format(tostring(pet.family)) } } })
  end

  if PT.HasData() then
    local best = PT.Best(level, 8)
    local rows = {}
    for _, e in ipairs(best.dps) do rows[#rows + 1] = BeastRow(e, level) end
    out[#out + 1] = Section("pet.best", L"Best damage pet for your level", { { p = L"Damage = the family's multiplier × the attack speed " ..
      L"(a normal 2.0 s pet is 1.00×). By the Classic rule a pet does the same damage per hit, so a faster beast does more DPS. " ..
      L"Beasts close to your level first; * rare.", muted = true },
      { table = { id = "pet.best", cols = BEAST_COLS, rows = rows } } }, true, #rows)
    local tank = {}
    for _, e in ipairs(best.tank) do
      local row = BeastRow(e, level)
      row.cells[4] = Cell(("%.2f×"):format(e.factor), e.factor)
      tank[#tank + 1] = row
    end
    out[#out + 1] = Section("pet.tank", L"Best tank pet (for elites, many mobs)", { { p = L"Toughness = the family's armor × health multiplier.", muted = true },
      { table = { id = "pet.tank", cols = { BEAST_COLS[1], BEAST_COLS[2], BEAST_COLS[3], { L"Toughness", 60, "RIGHT" }, BEAST_COLS[5], BEAST_COLS[6] },
        rows = tank } } }, false, #tank)

    local fams = {}
    for name, info in pairs(PT.Families()) do
      local f = PT.FAMILY[name] or {}
      local ab = {}
      for a, rank in pairs(info.abilities) do ab[#ab + 1] = a .. " " .. rank end
      table.sort(ab)
      fams[#fams + 1] = { cells = { Cell(FamilyHu(name), name), Cell(f.dmg and ("%.2f"):format(f.dmg) or "?", f.dmg or 1),
        Cell(f.armor and ("%.2f"):format(f.armor) or "?", f.armor or 1), Cell(f.hp and ("%.2f"):format(f.hp) or "?", f.hp or 1),
        Cell(info.fastest < 200 and Color(HEX.good, (L"%.1f s"):format(info.fastest / 100)) or (L"2.0 s"), info.fastest),
        f.diet and table.concat(f.diet, ", ") or Muted("?"), f.role or "", table.concat(ab, ", ") },
        tip = (f.role or "") .. L"\nSpecial: " .. (f.sig or "?") .. "\n" .. info.count .. L" tameable beasts, level " .. info.minLevel .. L"+" }
    end
    WA.Model.Stable(fams, function(a, b)
      if a.cells[2][2] ~= b.cells[2][2] then return a.cells[2][2] > b.cells[2][2] end
      return a.cells[5][2] < b.cells[5][2]
    end)
    out[#out + 1] = Section("pet.fam", L"Families (strongest damage first)", { { table = { id = "pet.fam", limit = 20, cols = { { L"Family", 170 }, { L"Damage", 56, "RIGHT" },
      { L"Armor", 56, "RIGHT" }, { L"Health", 50, "RIGHT" }, { L"Fastest", 80, "RIGHT" }, { L"Eats", 120, extra = true },
      { L"Good for", 0, flex = true }, { L"Abilities", 220, extra = true } }, rows = fams } } }, true, #fams)

    local all = {}
    for _, b in ipairs(PT.Beasts()) do
      if b.min > 0 then all[#all + 1] = BeastRow({ beast = b }, nil) end
    end
    out[#out + 1] = Section("pet.all", L"Bestiary: every tameable beast", { { p = L"Search by name, family, zone or ability " ..
      L"(for example \"Claw 6\", \"Wetlands\", \"Cat\").", muted = true },
      { table = { id = "pet.all", cols = BEAST_COLS, rows = all, limit = 15 } } }, false, #all)

    local abRows = {}
    for name in pairs(PT.ABILITY) do
      for _, r in ipairs(PT.Ranks(name)) do
        abRows[#abRows + 1] = { cells = { name, Cell(r.rank, r.rank), Cell(r.level, r.level), Cell(r.tp, r.tp), r.desc or "" }, tip = PT.ABILITY[name].hu }
      end
    end
    out[#out + 1] = Section("pet.ranks", L"Abilities by rank", { { table = { id = "pet.ranks", cols = { { L"Ability", 130 }, { L"Rank", 44, "RIGHT" },
      { L"Pet level", 64, "RIGHT" }, { "TP", 40, "RIGHT" }, { L"What it does (Wowhead)", 0, flex = true } }, rows = abRows, limit = 12 } } }, false, #abRows)
  end
  UI.status = pet and (L"%s · level %d"):format(pet.name or "pet", pet.level or 0) or (L"no pet")
  return out
end

local function Weapon(w)
  if type(w) ~= "table" or not w.min then return "–" end
  return ("%d–%d / %.1f"):format(w.min, w.max or w.min, w.speed or 0)
end

-- Enchants for what you wear, for your role (Enchant.lua); every class, with or without a damage model.
-- the role buttons the enchants and the boosts share (WA.charDB.role)
local function EnchantBlocks(ctx)
  local r = G.EnchantReport(ctx)
  local out = {}
  out[#out + 1] = RoleButtons()
  local how
  if r.useModel then how = L"the value is the damage model's DPS with your current item"
  elseif r.profile then how = (L"the value is the %s weight (EP, %s %s)"):format(r.profile.name, WA.Enchant.SIM, r.profile.source)
  else how = L"no damage model or weight table for this class yet: enchants cannot be ranked without scoring" end
  out[#out + 1] = { p = ("%s: %s. %s."):format(Color(HEX.gold, WA.Enchant.ROLE_HU[r.role]), r.reason, how) .. (r.borrowed and (" " .. Color(HEX.warn, r.borrowed .. ".")) or "") }
  if r.missing then
    out[#out + 1] = { tips = { { level = "warn", text = L"Enchants.lua is missing: node scripts/build-enchants.mjs --install" } } }
    return out, 0
  end
  local rows, n = {}, 0
  for _, s in ipairs(r.slots) do
    for i, b in ipairs(s.best) do
      if i == 1 then n = n + 1 end
      local now = i == 1 and ((s.current or "–") .. " · " .. (s.enchant and Color(HEX.good, L"enchanted") or Color(HEX.warn, L"no enchant"))) or ""
      local value = r.useModel and Gain(b.value) or Color(HEX.good, F1(b.value))
      rows[#rows + 1] = { cells = { Cell(i == 1 and (WA.Model.SLOT_HU[(s.slot:gsub("_[12]$", ""))] or s.slot) or "", s.slot .. i),
        Cell(b.name:gsub("^Enchant ", ""), b.name), Cell(value, b.value), b.effect,
        Cell(b.cost and (Money(b.cost) .. (b.partial and "+?" or "")) or "?", b.cost or math.huge),
        Cell(b.skill .. (b.trainer and "" or Muted(L" recipe")), b.skill), now },
        tip = b.detail .. (b.partial and (L"\n(a reagent's price is unknown)") or ""), first = i == 1 }
    end
  end
  local detail = State().detail["gear.enchant"]
  local shown = {}
  for _, row in ipairs(rows) do if detail or row.first then shown[#shown + 1] = row end end
  out[#out + 1] = { table = { id = "gear.enchant", cols = { { L"Slot", 92 }, { "Enchant", 0, flex = true }, { r.unit, 56, "RIGHT" },
    { L"What it gives", 170 }, { L"Reagents", 92, "RIGHT" }, { "Skill", 70, "RIGHT", extra = true }, { L"Now", 230, extra = true } },
    rows = shown, empty = L"No scorable enchant for this role on any item you wear." } }
  if #r.procs > 0 then
    out[#out + 1] = { p = Muted(L"Proc enchants, unscored (their rate is not given): " .. table.concat(r.procs, ", "):gsub("Enchant ", "")) }
  end
  if r.profile then
    local bits = {}
    for k, v in pairs(r.profile.w) do if v ~= 0 then bits[#bits + 1] = ("%s %s"):format(k, v) end end
    table.sort(bits)
    out[#out + 1] = { p = Muted((L"Weights (%s, %s): %s. Units: crit/hit/haste/dodge/block in rating (14/10/10/12/5 = 1%%), defense = rating, mhDps = weapon DPS."):format(
      r.profile.name, r.profile.source, table.concat(bits, ", "))), muted = true }
  end
  return out, n
end

-- Stones, oils, poisons, kits and scopes (Boost.lua): a row of icons with what to put on each
-- item now, the table with the value, the price and what is on it, and the pro tips.
local function MoneyShort(c)
  if not c then return nil end
  c = math.floor(c + 0.5)
  if c >= 10000 then return ("%dg"):format(math.floor(c / 10000)) end
  if c >= 100 then return ("%ds"):format(math.floor(c / 100)) end
  return ("%dc"):format(c)
end
local function BoostIcon(b, size)
  return ("|TInterface\\Icons\\%s:%d:%d:0:0:64:64:5:59:5:59|t"):format(b.icon or "INV_Misc_QuestionMark", size or 14, size or 14)
end
local function ProfName(id)
  local R = WowAssistantRecipes
  return id and id > 0 and R and R.professions and R.professions[id] or nil
end

local function BoostBlocks(ctx)
  local Bo = WA.Boost
  local r = G.BoostReport(ctx)
  local out = { RoleButtons() }
  local how
  if r.useModel then how = L"the value is the damage model's DPS with your current item"
  elseif r.profile then how = (L"the value is the %s weight (EP, %s %s)"):format(r.profile.name, WA.Enchant.SIM, r.profile.source)
  else how = L"no damage model or weight table for this class yet: the list shows what fits, unvalued" end
  out[#out + 1] = { p = ("%s: %s. %s."):format(Color(HEX.gold, WA.Enchant.ROLE_HU[r.role]), r.reason, how) .. (r.borrowed and (" " .. Color(HEX.warn, r.borrowed .. ".")) or "") }
  if r.missing then
    out[#out + 1] = { tips = { { level = "warn", text = L"Boosts.lua is missing: node scripts/build-boosts.mjs --install" } } }
    return out, 0
  end
  local function SlotName(slot) return WA.Model.SLOT_HU[(slot:gsub("_[12]$", ""))] or slot end
  local function Why(x)
    if x.b.proc then return L"chance on hit: not valued (its rate is not in the model)" end
    if x.b.vs then return (L"only against %s"):format(x.b.vs) end
    if next(x.b.stats) == nil and (x.b.dmg or 0) == 0 then return L"no number to value" end
    return r.useModel and L"not in the DPS" or L"not in the weights"
  end
  local function Tip(x, row)
    local t = { x.b.text }
    if x.how then t[#t + 1] = x.how end
    if x.unsure then t[#t + 1] = (L"Needs an item of level %d or more: the item's level is not known yet."):format(x.b.minIlvl) end
    local maker = ProfName(x.b.skill)
    if maker then t[#t + 1] = (L"Made with %s."):format(maker) end
    if x.source == "vendor" then t[#t + 1] = L"Sold by a vendor." end
    if row.replaces and x.b.kind ~= "temp" and x.b.kind ~= "imbue" then t[#t + 1] = L"Replaces the enchant on the item." end
    return table.concat(t, "\n")
  end
  local function Now(row)
    local n = row.now
    if n and n.b then
      local left = n.ms and n.ms > 0 and (L", %d min left"):format(math.floor(n.ms / 60000 + 0.5)) or ""
      return Color(HEX.good, n.b.name .. left)
    end
    if n and n.id then return Color(HEX.good, L"a temporary enchant") end
    if row.replaces then return Color(HEX.warn, L"replaces its enchant") end
    return Muted(L"nothing on it")
  end

  -- the icons: what to put on each item now
  local detail = State().detail["gear.boost"]
  local items, n = {}, 0
  for _, row in ipairs(r.rows) do
    local top = row.best[1] or row.listed[1]
    local b = top.b
    local on = row.now and row.now.b and row.now.b.id == b.id
    if not row.minor then
      if row.best[1] and not on then n = n + 1 end
      local value = top.value and (r.useModel and ("+%.1f DPS"):format(top.value) or ("%.1f EP"):format(top.value)) or Why(top)
      items[#items + 1] = { icon = "Interface\\Icons\\" .. b.icon, top = SlotName(row.slot), label = b.name, itemId = b.id,
        badge = MoneyShort(top.cost), state = on and "done" or nil,
        tip = Bo.GROUP_HU[row.group] .. " · " .. value .. "\n" .. Tip(top, row) .. (on and ("\n" .. L"It is on the item now.") or "") }
    end
  end
  if #items == 0 then
    out[#out + 1] = { p = Muted(L"Nothing to put on the items you wear at your level.") }
    return out, 0
  end
  out[#out + 1] = { chain = { items = items } }

  -- the table: the best ones and what else fits (the minor ones on the details)
  local rows = {}
  local function Rows(row)
    local first = true
    local function AddRow(x, valued)
      local b = x.b
      local value = valued and (r.useModel and Gain(x.value) or Color(HEX.good, F1(x.value))) or Muted("–")
      local effect = valued and Bo.Describe(b) or Muted(Why(x))
      rows[#rows + 1] = { cells = {
        Cell(first and SlotName(row.slot) or "", row.slot .. row.group),
        Cell(first and Muted(Bo.GROUP_HU[row.group]) or "", row.group),
        Cell(BoostIcon(b) .. " " .. Item(b.name, b.quality), b.name),
        Cell(value, valued and x.value or -1), effect,
        Cell(x.cost and (Money(x.cost) .. (x.source == "vendor" and Muted(L" vendor") or "")) or Muted("–"), x.cost or math.huge),
        Cell(first and Now(row) or "", row.slot) },
        itemId = b.id, tip = Tip(x, row), first = first }
      first = false
    end
    for _, x in ipairs(row.best) do AddRow(x, true) end
    for i, x in ipairs(row.listed) do
      if #row.best == 0 and i == 1 then AddRow(x, false) elseif detail then AddRow(x, false) end
    end
  end
  for _, row in ipairs(r.rows) do
    if detail or not row.minor then Rows(row) end
  end
  local shown = {}
  for _, row in ipairs(rows) do if detail or row.first then shown[#shown + 1] = row end end
  out[#out + 1] = { table = { id = "gear.boost", cols = { { L"Slot", 92 }, { L"Kind", 110, extra = true }, { L"Item", 0, flex = true },
    { r.unit, 56, "RIGHT" }, { L"What it gives", 170 }, { L"Price", 92, "RIGHT" }, { L"Now", 190, extra = true } },
    rows = shown, empty = L"Nothing fits the items you wear." } }
  local tips = Bo.Tips(r, UnitLevel("player"))
  if #tips > 0 then out[#out + 1] = { tips = tips } end
  out[#out + 1] = { p = Muted((L"Sources: %s (which weapon takes which, what each gives), the items' Wowhead Forever pages (the level, the text). Price: your AH scans, or the vendor. Shift-click an item to search it on the AH. Details: every rank and what else fits."):format(WowAssistantBoosts.sim or "WoWSims Forever")), muted = true }
  return out, n
end

function UI.pages.gear()
  if not G.Supported() then
    local out = NotSupported("gear", L"Gear")
    local blocks, n = EnchantBlocks(nil)
    out[#out + 1] = Section("gear.enchant", L"Enchants for your role", blocks, true, n)
    local bblocks, bn = BoostBlocks(nil)
    out[#out + 1] = Section("gear.boost", L"Stones, oils and kits", bblocks, true, bn)
    return out
  end
  local ctx = G.Context()
  UI.unit = ctx.tank and "EP" or "DPS"
  local filter = G.Filter()
  local g = WA.Model.GearReport(ctx, 3, nil, { fit = filter.fit, zone = filter.zone, slot = filter.slot, source = "dungeon", -- quest rewards come from the Plan's candidates below, not twice
    side = UnitFactionGroup("player") == "Alliance" and 1 or 2 })
  local sh = g.sheet
  UI.head.gear = { L"Gear", L"The next upgrade for every slot: what it gives and where to get it" }
  local out = {}
  local dpsCard = { label = L"Estimated DPS", value = F1(g.baseline), sub = L"without buffs " .. F1(g.unbuffed) .. (g.measuredDps and (L" · measured " .. F1(g.measuredDps)) or "") }
  if ctx.tank then
    -- a tank: the value in EP, and what keeps it alive, summed over what is worn
    local tot = { sta = 0, armor = 0, def = 0, dodge = 0 }
    for _, it in pairs(ctx.equipped) do for k in pairs(tot) do tot[k] = tot[k] + ((it.stats and it.stats[k]) or 0) end end
    out[#out + 1] = { cards = {
      { label = L"Gear value (tank)", value = F1(g.baseline), sub = L"EP, " .. ctx.tank.profile.name },
      { label = L"Stamina", value = tostring(math.floor(tot.sta + 0.5)), sub = L"on your gear" },
      { label = L"Armor", value = tostring(math.floor(tot.armor + 0.5)), sub = L"on your gear" },
      { label = L"Defense and dodge", value = ("%d / %s%%"):format(math.floor(tot.def + 0.5), F1(tot.dodge)), sub = L"defense rating, dodge from items" },
    } }
  elseif ctx.class == "HUNTER" then
    out[#out + 1] = { cards = {
      dpsCard,
      { label = "Ranged AP", value = tostring(math.floor((sh.rap or 0) + 0.5)), sub = L"ranged " .. Weapon(sh.ranged) },
      { label = "Crit", value = Pct(sh.crit), sub = L"ammo " .. ((sh.ammo or 0) > 0 and (F1(sh.ammo) .. " DPS") or (L"no")) },
      { label = "Hit", value = Pct(sh.hit), sub = (sh.haste or 1) > 1.001 and ((L"quiver +%d%% speed"):format(math.floor((sh.haste - 1) * 100 + 0.5))) or (L"no quiver") },
    } }
  elseif ctx.class == "SHAMAN" then
    out[#out + 1] = { cards = {
      dpsCard,
      { label = "Attack power", value = tostring(math.floor((sh.ap or 0) + 0.5)), sub = L"weapon " .. Weapon(sh.mh) },
      { label = "Crit", value = Pct(sh.crit), sub = "spell crit " .. Pct(sh.spellCrit or 0) },
      { label = "Spell power", value = tostring(math.floor((sh.sp or 0) + 0.5)), sub = "hit " .. Pct(sh.hit) },
    } }
  elseif ctx.class == "WARLOCK" then
    out[#out + 1] = { cards = {
      dpsCard,
      { label = "Spell power", value = tostring(math.floor((sh.sp or 0) + 0.5)), sub = "shadow" },
      { label = "Spell crit", value = Pct(sh.spellCrit or 0), sub = "spell hit " .. Pct(sh.spellHit or 0) },
      { label = L"Wand", value = F1(WA.Warlock.WandDps(sh.wand)) .. " DPS", sub = Weapon(sh.wand) },
    } }
  elseif ctx.class == "WARRIOR" then
    out[#out + 1] = { cards = {
      dpsCard,
      { label = "Attack power", value = tostring(math.floor((sh.ap or 0) + 0.5)), sub = L"main hand " .. Weapon(sh.mh) },
      { label = "Crit", value = Pct(sh.crit), sub = sh.oh and (L"off hand " .. Weapon(sh.oh)) or (L"no second weapon") },
      { label = L"Rage / s", value = F1(WA.Warrior.WhiteRage(sh, ctx.params)), sub = L"from white hits (Forever rule)" },
    } }
  elseif ctx.class == "PALADIN" then
    out[#out + 1] = { cards = {
      dpsCard,
      { label = "Attack power", value = tostring(math.floor((sh.ap or 0) + 0.5)), sub = L"weapon " .. Weapon(sh.mh) },
      { label = "Crit", value = Pct(sh.crit), sub = "hit " .. Pct(sh.hit) },
      { label = "Spell power", value = tostring(math.floor((sh.sp or 0) + 0.5)), sub = "holy: Holy Strike, seal" },
    } }
  elseif ctx.class == "PRIEST" then
    out[#out + 1] = { cards = {
      dpsCard,
      { label = "Spell power", value = tostring(math.floor((sh.sp or 0) + 0.5)),
        sub = ("holy %d, shadow %d"):format(math.floor((sh.spHoly or 0) + 0.5), math.floor((sh.spShadow or 0) + 0.5)) },
      { label = "Spell crit", value = Pct(sh.spellCrit or 0), sub = "spell hit " .. Pct(sh.spellHit or 0) },
      { label = L"Wand", value = F1(WA.Priest.WandDps(sh.wand)) .. " DPS", sub = Weapon(sh.wand) },
    } }
  elseif ctx.class == "MAGE" then
    out[#out + 1] = { cards = {
      dpsCard,
      { label = "Spell power", value = tostring(math.floor((sh.sp or 0) + 0.5)), sub = ctx.params.school == "fire" and "fire (Fireball)" or "frost (Frostbolt)" },
      { label = "Spell crit", value = Pct(sh.spellCrit or 0), sub = "spell hit " .. Pct(sh.spellHit or 0) },
      { label = L"Wand", value = F1(WA.Mage.WandDps(sh.wand)) .. " DPS", sub = Weapon(sh.wand) },
    } }
  elseif ctx.class == "DRUID" then
    out[#out + 1] = { cards = {
      dpsCard,
      { label = ctx.params.cat and "Attack power (Cat)" or "Attack power", value = tostring(math.floor((sh.ap or 0) + 0.5)),
        sub = ctx.params.cat and (L"paw " .. F1(WA.Druid.PawAvg(sh.mh)) .. " DPS") or (L"weapon " .. Weapon(sh.mh)) },
      { label = "Crit", value = Pct(sh.crit), sub = "spell crit " .. Pct(sh.spellCrit or 0) },
      { label = "Spell power", value = tostring(math.floor((sh.sp or 0) + 0.5)), sub = "hit " .. Pct(sh.hit) },
    } }
  else
    out[#out + 1] = { cards = {
      dpsCard,
      { label = "Attack power", value = tostring(sh.ap or 0), sub = L"main hand " .. Weapon(sh.mh) },
      { label = "Crit", value = Pct(sh.crit), sub = L"off hand " .. Weapon(sh.oh) },
      { label = "Hit", value = Pct(sh.hit), sub = "" },
    } }
  end
  table.insert(out[#out].cards, UI.ItemLevelCard())
  if not WowAssistantData then
    out[#out + 1] = { tips = { { level = "warn", text = L"GameData.lua is missing (dungeon loot): node scripts/build-addon-recipes.mjs --install" } } }
  end

  -- the best upgrade for each slot first; the next ones with "Több oszlop"
  local rows = {}
  for _, s in ipairs(g.bySlot) do
    for i, u in ipairs(s.best) do
      -- a weapon type not learned yet is marked; the tooltip says which weapon master teaches it
      local name = Item(u.name, u.quality) .. (u.untrained and (" |cffff9933" .. L"(learn the weapon type)" .. "|r") or "")
      rows[#rows + 1] = { cells = { Cell(WA.Model.SLOT_HU[s.slot] or s.slot, s.slot .. i), Cell(name, u.name),
        Cell(u.itemLevel or "–", u.itemLevel or 0),
        Cell(Gain(u.gain), u.gain), u.dungeon .. (u.boss and (" · " .. u.boss) or "") .. (u.quest and (" · " .. L"quest") or ""), StandingCell(u.standing, u.rangeLo, u.rangeHi),
        i == 1 and (s.current or "–") or "",
        Cell(Pct(u.gainPct), u.gainPct), Cell(u.dropPct and Pct(u.dropPct) or "–", u.dropPct or 0) },
        itemId = u.itemId, tip = u.detail .. (u.warning and ("\n" .. u.warning) or ""), first = i == 1 }
    end
  end
  -- the other sources (quest rewards, crafted, auction house, what you own) come from the Plan's candidates
  local src = filter.source
  local NOTE
  if src ~= "dungeon" then
    -- the Plan is built again only when the filter or the level changed, or after a few seconds
    local key = table.concat({ ctx.level, filter.fit, filter.source, filter.zone or 0, filter.slot or "" }, "|")
    local cache = UI.gearPlan
    if not (cache and cache.key == key and GetTime() - cache.at < 5) then
      cache = { key = key, at = GetTime(), plan = WA.Plan.Build(G.PlanInput(ctx)) }
      UI.gearPlan = cache
    end
    local plan = cache.plan
    local extra = {}
    for _, o in ipairs(plan.candidates or {}) do
      if src == "all" or o.source == src then
        extra[#extra + 1] = { cells = { Cell(WA.Model.SLOT_HU[o.group] or o.group, o.group .. o.title), Cell(Item(o.title, o.quality), o.title),
          Cell(o.ilvl or "–", o.ilvl or 0), Cell(Gain(o.gain), o.gain),
          (FILTER_SOURCE[o.source] or o.source) .. " · " .. (o.where or "") .. ((o.cost or 0) > 0 and (" · " .. Money(o.cost)) or ""),
          StandingCell(o.standing, o.rangeLo, o.rangeHi), "", Cell(Pct(o.gainPct), o.gainPct), Cell("–", 0) },
          itemId = o.itemId, tip = o.detail or "", first = true }
      end
    end
    if src ~= "all" then rows = {} end
    for _, r in ipairs(extra) do rows[#rows + 1] = r end
    if #extra == 0 and (src == "quest" or src == "vendor" or src == "rep" or src == "world" or src == "rare") then
      NOTE = L"Nothing from this source is an upgrade for your level and class now (or the item data file ExtraLoot.lua is missing: node scripts/build-extra-loot.mjs)."
    elseif src == "craft" and #extra == 0 then
      NOTE = L"No crafted item is an upgrade for you now (it needs your professions' recipes and level)."
    elseif src == "ah" and #extra == 0 then
      NOTE = L"No auction house offer is an upgrade: scan the auction house first (AH » vendor)."
    elseif src == "owned" and #extra == 0 then
      NOTE = L"Nothing in your bags or bank is an upgrade."
    end
  end
  local firsts = {}
  for _, r in ipairs(rows) do if r.first then firsts[#firsts + 1] = r end end
  table.sort(firsts, function(a, b) return (a.cells[4][2] or 0) > (b.cells[4][2] or 0) end)
  local detail = State().detail["gear.best"]
  out[#out + 1] = Section("gear.filter", L"Filters", UI.FilterBlocks(g.zones, g.slots, "gear"), false)
  if NOTE then out[#out + 1] = { p = NOTE, muted = true } end
  out[#out + 1] = Section("gear.best", L"Best upgrades", { { table = { id = "gear.best", cols = { { L"Slot", 92 },
    { L"Item", 0, flex = true }, { L"iLvl", 40, "RIGHT" }, { Unit(), 56, "RIGHT" }, { L"Source", 230 }, { L"Difficulty", 150 }, { L"Now", 150, extra = true },
    { "%", 52, "RIGHT", extra = true }, { L"Drop", 52, "RIGHT", extra = true } }, rows = detail and rows or firsts, limit = 10 } } }, true, #firsts)

  local worn, wornN = UI.WornRows()
  out[#out + 1] = Section("gear.worn", L"What you wear", { { table = { id = "gear.worn", cols = { { L"Slot", 110 },
    { L"Item", 0, flex = true }, { L"Item level", 70, "RIGHT" } }, rows = worn, limit = 17 } },
    { p = UI.ItemLevelNote(), muted = true } }, true, wornN)

  local eblocks, en = EnchantBlocks(ctx)
  out[#out + 1] = Section("gear.enchant", L"Enchants for your role", eblocks, true, en)
  local bblocks, bn = BoostBlocks(ctx)
  out[#out + 1] = Section("gear.boost", L"Stones, oils and kits", bblocks, true, bn)

  local checks, on = {}, 0
  for _, b in ipairs(g.buffs) do
    if b.selected then on = on + 1 end
    checks[#checks + 1] = {
      label = b.name .. " " .. Muted(b.summary or ""), checked = b.selected, disabled = not b.effect,
      onClick = function(v)
        WA.charDB.buffs = WA.charDB.buffs or {}
        WA.charDB.buffs[b.id] = v or nil
        UI.cache = {}
        UI.Draw()
      end,
    }
  end
  out[#out + 1] = Section("gear.buffs", L"Buffs and consumables in the calculation", { { checks = checks, perRow = 2 } }, false, on)

  local drows = {}
  for _, d in ipairs(g.dungeons) do
    local names = {}
    for i = 1, math.min(4, #d.upgrades) do names[i] = Item(d.upgrades[i].name, d.upgrades[i].quality) end
    drows[#drows + 1] = { d.name, d.levels, StandingCell(d.standing, d.rangeLo, d.rangeHi), Cell(Gain(d.gain), d.gain),
      Cell(d.perRun and Gain(d.perRun) or "–", d.perRun or 0), Cell(#d.upgrades, #d.upgrades), table.concat(names, ", ") }
  end
  out[#out + 1] = Section("gear.dungeons", L"Dungeons", { { table = { id = "gear.dungeons", cols = { { "Dungeon", 0, flex = true },
    { L"Level", 60 }, { L"Difficulty", 150 }, { L"Total " .. Unit(), 80, "RIGHT" }, { L"Per run", 84, "RIGHT" }, { L"Item", 50, "RIGHT", extra = true },
    { L"Best", 0, flex = true, extra = true } }, rows = drows } } }, false, #drows)

  if #g.later > 0 then
    local lrows = {}
    for _, u in ipairs(g.later) do
      local lvl = u.fromLevel or u.reqLevel
      -- why later: the item's own level, or the dungeon is too hard for now
      local why = u.tooHard and (u.dungeonLevelFromDrops and (L"%s: by its drops, a dungeon for level %d or so"):format(u.dungeon, u.dungeonLevel)
        or (L"%s is listed from level %d (its range: %s)"):format(u.dungeon, u.dungeonLevel, UI.StandingText(u.standing, u.rangeLo, u.rangeHi))) or nil
      lrows[#lrows + 1] = { cells = { Cell(lvl, lvl), Cell(Item(u.name, u.quality), u.name), Cell(u.itemLevel or "–", u.itemLevel or 0),
        WA.Model.SLOT_HU[u.slot] or u.slot, Cell(Gain(u.gain), u.gain), u.dungeon .. (u.boss and (" · " .. u.boss) or "") }, itemId = u.itemId,
        tip = u.detail .. (why and ("\n" .. why) or "") .. (u.warning and ("\n" .. u.warning) or "") }
    end
    out[#out + 1] = Section("gear.later", L"A few levels later", { { table = { id = "gear.later", cols = { { L"Level", 50 },
      { L"Item", 0, flex = true }, { L"iLvl", 40, "RIGHT" }, { L"Slot", 100 }, { Unit(), 56, "RIGHT" }, { L"Source", 240, extra = true } },
      rows = lrows } } }, false, #lrows)
  end
  local notes = {}
  for _, n in ipairs(g.params.notes or {}) do notes[#notes + 1] = { p = n, muted = true } end
  if #notes > 0 then out[#out + 1] = Section("gear.model", L"How the model counts", notes, false) end
  UI.status = (L"%d fights calibrate the model"):format(ctx.combat and ctx.combat.fights or 0)
  return out
end

-- The game's average item level as a card: equipped, and with the best of your bags.
function UI.ItemLevelCard()
  local eq, all = WA.ItemLevel.Average()
  return { label = L"Item level", value = eq and F1(eq) or "?",
    sub = eq and all and all > eq + 0.05 and (L"%.1f with your bags"):format(all) or (eq and L"equipped" or L"the game does not tell"),
    tip = UI.ItemLevelNote() }
end
function UI.ItemLevelNote()
  return L"Item level: the game's own average (GetAverageItemLevel), as the character window shows it. Your equipped items' levels over 17 slots, 16 with a two-handed weapon or with both hands empty; the shirt and the tabard do not count, an empty slot counts 0. \"With your bags\": the same with the best item you carry for each slot."
end
-- What you wear, slot by slot, with each item's level; an empty slot counts 0 in the average
-- (the off hand is left out under a two-handed weapon). n: the slots with an item.
function UI.WornRows()
  local rows, n = {}, 0
  local mh = GetInventoryItemLink("player", 16)
  local twoHand = mh and select(4, GetItemInfoInstant(mh)) == "INVTYPE_2HWEAPON"
  for i, s in ipairs(G.SLOTS) do
    local link = GetInventoryItemLink("player", s[2])
    local slot = Cell(WA.Model.SLOT_HU[s[1]] or s[1], i)
    if link then
      n = n + 1
      local name, _, q = GetItemInfo(link)
      local lvl = WA.ItemLevel.Of(link)
      name = name or link:match("%[(.-)%]") or "?"
      rows[#rows + 1] = { cells = { slot, Cell(Item(name, q), name), Cell(lvl or "?", lvl or 0) }, invSlot = s[2] }
    elseif not (s[1] == "OFF_HAND" and twoHand) then
      rows[#rows + 1] = { cells = { slot, Muted(L"empty"), Cell(Muted("0"), 0) } }
    end
  end
  return rows, n
end

function UI.pages.prof()
  local out = {}
  UI.head.prof = { L"Professions", (L"The cheapest path to %d, with a shopping list"):format(UI.target) }
  out[#out + 1] = { buttons = {
    { label = L"Goal: 225", width = 96, active = UI.target == 225, onClick = function() UI.target = 225 UI.cache.prof = nil UI.Draw() end },
    { label = L"Goal: 300", width = 96, active = UI.target == 300, onClick = function() UI.target = 300 UI.cache.prof = nil UI.Draw() end },
  } }
  local function Done()
    for _, b in ipairs(UI.ProfLearnSections()) do out[#out + 1] = b end
    return out
  end
  if not WowAssistantRecipes then
    out[#out + 1] = { tips = { { level = "warn", text = L"Recipe data is missing (Recipes.lua): node scripts/build-addon-recipes.mjs --install" } } }
    return Done()
  end
  local routes = G.Routes(UI.target)
  if #routes == 0 then
    out[#out + 1] = { empty = { L"You have no crafting profession", L"Or the client has not given its level yet: open the profession window once." } }
    return Done()
  end
  local market = WowAssistantDB and WowAssistantDB.market
  local cards = {}
  for i, r in ipairs(routes) do
    if i <= 4 then
      cards[#cards + 1] = { label = r.profession, value = ("%d » %d"):format(r.skill, r.target),
        sub = Money(r.totalMats + r.totalTraining) .. L" total" }
    end
  end
  out[#out + 1] = { cards = cards }
  for i, r in ipairs(routes) do
    local blocks = {}
    blocks[#blocks + 1] = { p = (L"Materials %s (you already have: %s) · training %s · the vendor gives back %s"):format(Money(r.totalMats), Money(r.ownedValue),
      Money(r.totalTraining), Money(r.totalVendorBack)) }
    if r.unreachableFrom then
      blocks[#blocks + 1] = { tips = { { level = "warn", text = (L"No known recipe above %d (max now %d)."):format(r.unreachableFrom, r.cap) } } }
    end
    for _, n in ipairs(r.notes or {}) do blocks[#blocks + 1] = { p = n, muted = true } end
    local rows = {}
    for _, s in ipairs(r.steps) do
      local reag = {}
      for _, rg in ipairs(s.reagents) do reag[#reag + 1] = rg.qty .. "× " .. rg.name end
      rows[#rows + 1] = { cells = { Cell(s.from .. " » " .. s.to, s.from), s.recipe .. (s.known and "" or Color(HEX.warn, L" (to learn)")), Cell(s.crafts, s.crafts),
        Cell(Money(s.matsCost), s.matsCost), Cell(s.trainingCost > 0 and Money(s.trainingCost) or "", s.trainingCost),
        Cell(s.vendorBack > 0 and Money(s.vendorBack) or "", s.vendorBack) }, tip = table.concat(reag, ", ") }
    end
    blocks[#blocks + 1] = { table = { id = "prof.steps." .. r.professionId, cols = { { "Skill", 80 }, { L"Recipe", 0, flex = true },
      { L"Qty", 44, "RIGHT" }, { L"Materials", 92, "RIGHT" }, { L"Training", 92, "RIGHT", extra = true }, { L"Vendor back", 100, "RIGHT", extra = true } },
      rows = rows, limit = 12 } }
    out[#out + 1] = Section("prof.route." .. r.professionId, ("%s: %d » %d"):format(r.profession, r.skill, r.target), blocks, i == 1, #r.steps)
    local shop = {}
    for _, x in ipairs(r.shopping) do
      shop[#shop + 1] = { cells = { Cell(x.name, x.name), Cell(x.qty, x.qty), Cell(Money(x.total), x.total),
        Cell(x.owned > 0 and x.owned or "", x.owned), Cell(Money(x.unit), x.unit or 0),
        x.source == "vendor" and (L"vendor") or (x.source == "AH" and "AH" or Color(HEX.warn, L"no price")) }, itemId = x.itemId }
    end
    out[#out + 1] = Section("prof.shop." .. r.professionId, L"Shopping list – " .. r.profession, { { table = { id = "prof.shop." .. r.professionId,
      cols = { { L"Materials", 0, flex = true }, { L"Need", 56, "RIGHT" }, { L"Total", 92, "RIGHT" }, { L"Have", 64, "RIGHT", extra = true },
      { L"Unit price", 92, "RIGHT", extra = true }, { L"Source", 96, extra = true } }, rows = shop, limit = 12 } } }, false, #shop)
  end
  for _, b in ipairs(UI.ProfAHSections()) do out[#out + 1] = b end
  UI.status = (L"Prices: %s"):format(market and market.at and (L"AH scan " .. date(L"%m/%d %H:%M", market.at)) or (L"no AH scan (/wa ah)"))
  return Done()
end

-- How each rank of a profession and the spells a quest or an item teaches in it are learned
-- (Game.lua G.ProfLearn): your rank marked, where the quest starts or who sells the item for the
-- rest. The spells and recipes: only your professions' that you do not know; soon: only up to your
-- skill cap.
-- What a quest or a book asks for, one line each (Game.lua QuestNeeds): how many, how many you
-- have, the price each (a vendor's, or the auction house's from your scans), the mobs it drops from.
function UI.NeedLines(needs)
  local out = {}
  for _, n in ipairs(needs or {}) do
    local count = (n.qty or 1) > 1 and (n.qty .. "× ") or ""
    local s
    if n.kind == "item" then
      s = count .. n.name
      if (n.have or 0) > 0 then s = s .. Muted((L" (you have %d)"):format(n.have)) end
      if n.price then
        s = s .. " · " .. (n.source == "vendor" and L"vendor" or L"AH") .. " " .. Money(n.price) .. ((n.qty or 1) > 1 and L" each" or "")
      elseif n.pay then
        s = s .. " · " .. L"vendor" .. " " .. n.pay
      elseif (n.have or 0) < (n.qty or 1) then
        s = s .. " · " .. Muted(L"no price yet (scan the auction house)")
      end
      if (n.mobs or "") ~= "" then s = s .. " · " .. L"drops from " .. n.mobs .. (((n.zone or "") ~= "") and (" (" .. n.zone .. ")") or "") end
    elseif n.kind == "currency" then
      -- what a vendor asks: a currency, with how much you have when the client says
      s = (n.qty or 1) .. "× " .. n.name .. (n.have and Muted((L" (you have %d)"):format(n.have)) or "")
    else
      -- a mob or an object: Wowhead's objective as it stands ("Big Will", "Injured Deathguard healed")
      s = count .. n.name
    end
    out[#out + 1] = s
  end
  return out
end
function UI.LearnTip(r)
  local lines = UI.NeedLines(r.needs)
  if #lines == 0 then return r.tip end
  return (r.tip or "") .. "\n\n" .. L"Needs:" .. "\n" .. table.concat(lines, "\n")
end
-- What is left to buy for a row: the missing items at their price; "+?" when one has no price.
-- A vendor that asks a currency: what it asks ("30× Merchant's Favor").
function UI.LearnCost(r)
  if r.cost and r.cost > 0 then return Cell(Money(r.cost) .. (r.unpriced and Muted(" +?") or ""), r.cost) end
  if (r.pay or "") ~= "" then return Cell(r.pay, 0) end
  if r.unpriced then return Cell("?", 0) end
  local items = false
  for _, n in ipairs(r.needs or {}) do if n.kind == "item" then items = true end end
  if r.cost == 0 and items then return Cell(Color(HEX.good, L"you have it"), 0) end
  return Cell(Muted("–"), 0)
end

-- part: "ranks" (the profession's own ranks) or "spells" (specializations and recipes learned
-- separately, from a quest or an item).
function UI.ProfLearnRows(list, part)
  local STATE = { have = L"learned", next = L"next", later = L"later" }
  local HOW = { trainer = L"trainer", quest = L"quest", item = L"item" }
  local rows = {}
  for _, pr in ipairs(list) do
    for _, r in ipairs(part == "ranks" and pr.ranks or {}) do
      local cap = (r.cap or 0) > 0 and (" (" .. r.cap .. ")") or ""
      local state = STATE[r.state] or "?"
      local now = r.state == "next" or r.state == "?"
      rows[#rows + 1] = { cells = { pr.name, now and (r.rank .. Muted(cap)) or Muted(r.rank .. cap), now and state or Muted(state),
        HOW[r.how] or r.how, r.state == "have" and Cell(Muted("–"), 0) or UI.LearnCost(r), now and r.where or Muted(r.where) },
        tip = r.state == "have" and r.tip or UI.LearnTip(r) }
    end
    for _, s in ipairs(part == "spells" and pr.spells or {}) do
      -- your professions' only, the ones you do not know
      if not s.known and pr.mine then
        local ready = (s.skill or 0) <= (pr.skill or 0)
        rows[#rows + 1] = { cells = { pr.name, s.name .. ((s.skill or 0) > 0 and Muted(" (" .. s.skill .. ")") or ""),
          ready and L"now" or Muted((L"at %d"):format(s.skill)), HOW[s.how] or s.how, UI.LearnCost(s), s.where }, tip = UI.LearnTip(s) }
      end
    end
  end
  return rows
end
function UI.ProfLearnTable(id, rows, what)
  return { table = { id = id, cols = { { L"Profession", 100 }, { what, 170 }, { L"State", 70 }, { L"How", 60 },
    { L"Cost", 80, "RIGHT" }, { L"Where", 0, flex = true } }, rows = rows } }
end
-- The Professions page: the ranks of every profession (yours first), and apart from them what is
-- learned separately in yours (specializations, recipes from a quest or an item).
function UI.ProfLearnSections()
  local list = G.ProfLearn(true)
  if #list == 0 then return {} end
  local ranks, spells = UI.ProfLearnRows(list, "ranks"), UI.ProfLearnRows(list, "spells")
  local out = { Section("prof.learn", L"Profession ranks: where to learn them", {
    { p = L"Apprentice to Artisan for every profession (Wowhead Forever): yours first. Your professions, skill and rank come from your character. Cost: what you still have to buy; hover a row for what the quest asks for.", muted = true },
    UI.ProfLearnTable("prof.learn", ranks, L"Rank") }, false, #ranks) }
  if #spells > 0 then
    out[#out + 1] = Section("prof.extra", L"Specializations and recipes learned separately", {
      { p = L"In your professions, what a quest or an item teaches (Wowhead Forever): where it starts or who sells it. Only the quests your side and race can take.", muted = true },
      UI.ProfLearnTable("prof.extra", spells, L"Spell or recipe") }, false, #spells)
  end
  return out
end

-- What your crafts bring on the auction house: one section per profession, from the last full
-- scan (VendorCraft.lua VC.AHValues: the cheapest price less the 5% cut, against the materials).
function UI.ProfAHSections()
  local out = {}
  if not (WA.VC and WA.VC.AHValues) then return out end
  local list, at = WA.VC.AHValues()
  if #list == 0 then return out end
  local names = {}
  for _, p in ipairs(G.Professions()) do names[p.id] = p.name end
  local groups, order = {}, {}
  for _, v in ipairs(list) do
    local id = v.r.prof
    if not groups[id] then groups[id] = {} order[#order + 1] = id end
    table.insert(groups[id], v)
  end
  local where = at and (L"Cheapest price of the full AH scan of %s, less the 5%% auction house cut; materials for one craft at the cheapest listings or a merchant. Known recipes first."):format(date(L"%m/%d %H:%M", at))
    or L"No full AH scan yet: open the auction house (Waystone scans by itself, see Options) or press \"Scan the AH\" there."
  for _, id in ipairs(order) do
    local rows = {}
    for _, v in ipairs(groups[id]) do
      local name = v.product .. (v.r.min > 1 and (" ×" .. v.r.min) or "")
      if not v.known then name = name .. Muted(L" (not known)") end
      local sale = v.sale and (Money(v.sale) .. (v.where == "vendor" and Muted(L" vendor") or "")) or Muted(L"not listed")
      rows[#rows + 1] = { cells = {
        Cell(name, v.product), Cell(v.price and Money(v.price) or Muted("–"), v.price or 0),
        Cell(v.listed > 0 and v.listed or "", v.listed), Cell(sale, v.sale or 0),
        Cell(v.cost and Money(v.cost) or Muted(L"no price"), v.cost or 0),
        Cell(v.profit and (v.profit >= 0 and Color(HEX.good, "+" .. Money(v.profit)) or Money(v.profit)) or Muted("–"), v.profit or -1e12),
      }, itemId = v.r.product, tip = v.r.name }
    end
    out[#out + 1] = Section("prof.ah." .. id, (L"On the AH – %s"):format(names[id] or tostring(id)), {
      { p = where, muted = true },
      { table = { id = "prof.ah." .. id, cols = { { L"Item", 0, flex = true }, { L"AH each", 92, "RIGHT" }, { L"Listed", 56, "RIGHT", extra = true },
        { L"One craft sells", 110, "RIGHT" }, { L"Materials", 92, "RIGHT" }, { L"Profit", 92, "RIGHT" } }, rows = rows, limit = 12 } },
    }, false, #rows)
  end
  return out
end

---------------------------------------------------------------------------
-- Talentek (WA-034): the trees, a plan, and each talent's worth with the gear you have
---------------------------------------------------------------------------
local function Same(a, b)
  for k, v in pairs(a) do if (b[k] or 0) ~= v then return false end end
  for k, v in pairs(b) do if (a[k] or 0) ~= v then return false end end
  return true
end
local function CopyRanks(t) local o = {} for k, v in pairs(t) do if v > 0 then o[k] = v end end return o end

-- The plan being drawn, per character (kept over a /reload): while it is the same as your
-- talents, it follows them when you learn a new one.
local draftLocal
local function Draft(class, cur)
  local c = WA.charDB
  local st = c and c.talentDraft or draftLocal
  if not st or st.class ~= class then
    st = { class = class, ranks = CopyRanks(cur), seen = CopyRanks(cur) }
  elseif st.seen and Same(st.ranks, st.seen) and not Same(st.ranks, cur) then
    st.ranks, st.saved = CopyRanks(cur), nil
  end
  st.seen = CopyRanks(cur)
  if c then c.talentDraft = st else draftLocal = st end
  return st
end

local function TalentRedraw(msg)
  UI.talentMsg = msg
  UI.cache.talent = nil
  UI.Draw()
end

local function S2(n) return WA.Talent.Signed(n) end

-- A redraw for the leveling path: the plan did not change, so its DPS is not computed again.
local function GuideRedraw(msg)
  UI.talentKeep = true
  TalentRedraw(msg)
end
local function RanksKey(ranks)
  local k = {}
  for name, r in pairs(ranks) do if r > 0 then k[#k + 1] = name .. "=" .. r end end
  table.sort(k)
  return table.concat(k, ";")
end

-- The recommended leveling path: a Forever site's leveling guide per spec, a slider for the
-- level (10-60), the path as a chain of icons, the trees at that level.
local function GuideSection(class, pt, cur, st)
  local T = WA.Talent
  local guides = T.Guides(class)
  if #guides == 0 then return nil end
  if not (st.guide and guides[st.guide]) then st.guide = T.GuideFor(class, cur) end
  local g = guides[st.guide]
  local first, last = T.GUIDE_FIRST, T.GUIDE_LAST
  local myLevel = tonumber(UnitLevel and UnitLevel("player")) or 0
  local level = math.max(first, math.min(last, st.guideLevel or myLevel))
  local ranks, pick, nextPick = T.GuideAt(g, level)
  local data = T.Data(class) or {}
  local treeName = {}
  for _, tr in ipairs(data.trees or {}) do treeName[tr.id] = tr.name end
  local function Info(name)
    local x, d = pt.byName[name], T.Find(class, name)
    local icon = x and x.icon or (d and d.icon and ("Interface\\Icons\\" .. d.icon)) or "Interface\\Icons\\INV_Misc_QuestionMark"
    return icon, (x and x.max) or (d and d.max) or 1, d
  end
  local function Icon(name, size)
    return ("|T%s:%d:%d:0:0:64:64:5:59:5:59|t"):format((Info(name)), size, size)
  end
  local picks = T.GuidePicks(g)
  local function LevelsOf(name)
    local out = {}
    for _, p in ipairs(picks) do if p.name == name then out[#out + 1] = p.level end end
    return out
  end
  local function Go(lv) st.guideLevel = math.max(first, math.min(last, lv)) GuideRedraw() end

  local blocks = {}
  local specs = {}
  for i, x in ipairs(guides) do
    specs[#specs + 1] = { label = x.spec, width = 130, active = i == st.guide, onClick = function() st.guide = i GuideRedraw() end }
  end
  Add(blocks, { buttons = specs })
  local marks = {}
  for lv = first, last, 10 do marks[#marks + 1] = { lv, tostring(lv) } end
  Add(blocks, { slider = { min = first, max = last, value = level, label = L"Level", text = (L"Level %d"):format(level),
    marks = marks, you = (myLevel >= first and myLevel <= last) and myLevel or nil, onChange = Go,
    button = (myLevel >= first and myLevel ~= level) and { label = L"My level", onClick = function() Go(myLevel) end } or nil } })

  -- this level's point, the next one, the points per tree
  local per = {}
  for _, tr in ipairs(data.trees or {}) do per[#per + 1] = 0 end
  local tabOf = {}
  for _, tr in ipairs(data.trees or {}) do tabOf[tr.id] = tr.tab end
  for _, p in ipairs(picks) do
    if p.level <= level and tabOf[p.tree] then per[tabOf[p.tree]] = (per[tabOf[p.tree]] or 0) + 1 end
  end
  local line = {}
  if pick then
    local _, max = Info(pick.name)
    line[#line + 1] = (L"Level %d: %s %s %d/%d"):format(level, Icon(pick.name, 16), Color(HEX.gold, pick.name), pick.rank, max)
      .. (pick.tree ~= g.tree and Muted(" (" .. (treeName[pick.tree] or "?") .. ")") or "")
  end
  if nextPick then
    local _, max = Info(nextPick.name)
    line[#line + 1] = Muted((L"next, at level %d: "):format(nextPick.level)) .. Icon(nextPick.name, 14) .. " " .. nextPick.name .. (" %d/%d"):format(nextPick.rank, max)
  end
  line[#line + 1] = Muted((L"%d points: %s"):format(level - first + 1, table.concat(per, "/")))
  Add(blocks, { p = table.concat(line, "   ·   ") })

  -- your talents against the path at your level
  if myLevel >= first and T.PlanSpent(pt, cur) > 0 then
    local at = math.min(last, myLevel)
    local diff = T.GuideDiff(g, at, cur)
    if #diff == 0 then
      Add(blocks, { tips = { { level = "good", title = (L"At your level (%d)"):format(at), text = L"your talents follow this path." } } })
    else
      local parts = {}
      for i, d in ipairs(diff) do
        if i > 6 then parts[#parts + 1] = (L"and %d more"):format(#diff - 6) break end
        parts[#parts + 1] = ("%s %d » %d"):format(d.name, d.yours, d.guide)
      end
      Add(blocks, { tips = { { level = "info", title = (L"At your level (%d) the path differs (yours » the path):"):format(at), text = table.concat(parts, ", ") } } })
    end
  end

  -- the whole path, one step per talent (following levels of the same talent together)
  local items = {}
  for _, gr in ipairs(T.GuideGroups(g)) do
    local icon, max, d = Info(gr.name)
    local state = (level >= gr.from and level <= gr.to) and "active" or (gr.to < level and "done" or "todo")
    local range = gr.from == gr.to and tostring(gr.from) or (gr.from .. "–" .. gr.to)
    items[#items + 1] = { icon = icon, top = (L"Lv %s"):format(range), label = gr.name, badge = ("%d/%d"):format(gr.rank, max), state = state,
      tip = function(tt)
        tt:AddLine(gr.name, 1, 0.82, 0)
        tt:AddLine(WA.Fix((L"Levels %s: rank %d » %d of %d"):format(range, gr.rank0, gr.rank, max)), 1, 1, 1)
        if gr.tree ~= g.tree then tt:AddLine(WA.Fix((L"From the %s tree"):format(treeName[gr.tree] or "?")), 0.4, 0.8, 1) end
        if d and d.desc and d.desc[gr.rank] then tt:AddLine(WA.Fix(d.desc[gr.rank]), 1, 0.82, 0.5, true) end
        tt:AddLine(WA.Fix(L"Click: show the trees at this level"), 0.62, 0.57, 0.48)
      end,
      onClick = function() Go(gr.to) end }
  end
  Add(blocks, { chain = { items = items, arrows = true } })

  -- the trees at that level: gold glow the point of the level, green the next
  local function Tip(x, tt)
    local r = ranks[x.name] or 0
    tt:AddLine(x.name, 1, 0.82, 0)
    tt:AddLine(WA.Fix((L"This path at level %d: %d/%d"):format(level, r, x.max)), 1, 1, 1)
    local d = x.data
    if d and d.desc then tt:AddLine(WA.Fix(d.desc[math.max(1, math.min(r, x.max))] or ""), 1, 0.82, 0.5, true) end
    local lv = LevelsOf(x.name)
    tt:AddLine(" ")
    if #lv > 0 then
      tt:AddLine(WA.Fix(L"The path takes it at level " .. table.concat(lv, ", ")), 0.4, 0.8, 1, true)
      tt:AddLine(WA.Fix(L"Click: go to the level of its next point"), 0.62, 0.57, 0.48)
    else
      tt:AddLine(WA.Fix(L"This path does not take it."), 0.62, 0.57, 0.48)
    end
  end
  local function Click(x)
    local lv = LevelsOf(x.name)
    if #lv == 0 then return end
    for _, v in ipairs(lv) do if v > level then return Go(v) end end
    Go(lv[1])
  end
  Add(blocks, { talents = { tabs = pt.tabs, ranks = ranks, cur = ranks, open = function(name) return nextPick ~= nil and nextPick.name == name end,
    best = pick and pick.name, tip = Tip, onClick = Click } })

  local whole = T.GuideAt(g, last)
  Add(blocks, { buttons = {
    { label = (L"Level %d into the plan"):format(level), width = 180, onClick = function()
      st.ranks, st.saved = CopyRanks(ranks), nil
      TalentRedraw({ level = "good", title = L"Loaded into the plan:", text = (L"%s path, level %d (%d points)"):format(g.spec, level, level - first + 1) })
    end },
    { label = L"The whole path into the plan", width = 210, onClick = function()
      st.ranks, st.saved = CopyRanks(whole), nil
      TalentRedraw({ level = "good", title = L"Loaded into the plan:", text = (L"%s path, level %d (%d points)"):format(g.spec, last, last - first + 1) })
    end },
  } })
  Add(blocks, { p = L"The slider or ‹ › moves the level: the trees show the path then, the gold glow is that level's point, green the next. Click a step or a talent to go to its level. One point a level from 10 to 60; the path is only advice: you learn the talents yourself in the game.", muted = true })
  Add(blocks, { p = (L"Source: the %s leveling guide (%s), as Kami Labs lists it (%s, updated %s). Each point was checked against Wowhead Forever's talent data with the game's rules (ranks, the points a row needs, prerequisites).")
    :format(g.from, g.fromUrl, g.url, g.modified), muted = true })
  return Section("talent.guide", (L"Recommended leveling path: %s"):format(g.spec), blocks, myLevel < last)
end

function UI.pages.talent()
  local T = WA.Talent
  local class = G.Class()
  UI.head.talent = { L"Talents", L"Forever's talent trees, your points and a plan, every talent's value with your current gear" }
  local tree = T.ReadTree()
  local pt = T.PlanTrees(class, tree)
  if #pt.tabs == 0 then
    return { { empty = { L"No talent tree", L"The game gave no talent tree, and the talent data (TalentData.lua) is missing too: node scripts/build-talents.mjs --install" } } }
  end
  local total = T.PlanPoints(tree)
  local cur = T.PlanCurrent(pt)
  local st = Draft(class, cur)
  local ranks = st.ranks
  local spent, spentNow = T.PlanSpent(pt, ranks), T.PlanSpent(pt, cur)
  local free = math.max(0, total - spent)

  -- the plan's worth (the model with your gear): the whole plan, each change, each talent
  -- (a redraw for the leveling path keeps the last one while the plan is the same)
  local value, err
  local key = RanksKey(ranks) .. "|" .. free
  if UI.talentKeep and UI.talentMemo and UI.talentMemo.key == key then
    value, err = UI.talentMemo.value, UI.talentMemo.err
  elseif G.Supported() and WA.Model and WA.Model.Context then
    local ok, v = pcall(function() return T.PlanValue(class, G.ModelInput(), WA.Model.Context, ranks, free) end)
    if ok then value = v else err = tostring(v) end
  end
  UI.talentMemo, UI.talentKeep = { key = key, value = value, err = err }, nil
  local rows = {}
  for _, row in ipairs(value and value.values and value.values.rows or {}) do rows[row.name] = row end
  local best = value and value.values and value.values.best
  if free <= 0 then best = nil end

  local out = {}
  if UI.talentMsg then Add(out, { tips = { { level = UI.talentMsg.level, title = UI.talentMsg.title, text = UI.talentMsg.text } } }) end
  local plans = T.PlanList()
  Add(out, { cards = {
    { label = L"Points in the plan", value = ("%d / %d"):format(spent, total), sub = (L"%d free · %d spent now"):format(free, spentNow),
      tip = tree.unspent and (L"Your points: spent and free (from the game).") or (L"Your points: level − 9 (the first point comes at level 10).") },
    { label = L"The plan's DPS", value = value and T.F2(value.plan) or "–",
      sub = value and (L"%s (%s%%) compared with now"):format(S2(value.diff), S2(value.diffPct)) or (G.Supported() and (L"cannot be computed") or (L"no model for this class")),
      tip = value and (L"The model's DPS with your current gear: now %s, with the plan %s."):format(T.F2(value.now), T.F2(value.plan)) or err },
    { label = L"Best next point", value = best and best.name or "–",
      sub = best and ("%s DPS (%s%%)"):format(S2(best.next), S2(best.nextPct)) or (free <= 0 and (L"no free point in the plan") or (L"no open talent adds DPS now")),
      tip = best and best.nextSource and (L"Source: " .. best.nextSource) or nil },
    { label = L"Saved plans", value = tostring(#plans), sub = st.saved and plans[st.saved] and (L"loaded: " .. plans[st.saved].name) or (L"the current plan is not saved") },
  } })

  -- what to do with the plan; with two talent sets (dual spec) the current talents of either
  local load = {}
  if (tree.groups or 1) >= 2 then
    for g = 1, tree.groups do
      load[#load + 1] = { label = (g == tree.active and L"Set %d (active)" or L"Set %d"):format(g), width = 120, onClick = function()
        local tg = g == tree.active and tree or T.ReadTree(g)
        if not (tg.tabs and #tg.tabs > 0) then
          return TalentRedraw({ level = "warn", title = (L"Talent set %d:"):format(g), text = L"the game gives no talents for it (never used yet?)." })
        end
        local ranksOf = g == tree.active and cur or T.PlanCurrent(T.PlanTrees(class, tg))
        st.ranks, st.saved = CopyRanks(ranksOf), nil
        TalentRedraw({ level = "info", title = (L"Talent set %d:"):format(g), text = L"its current talents are loaded into the plan." })
      end }
    end
  else
    load[1] = { label = L"Current talents", width = 130, onClick = function() st.ranks, st.saved = CopyRanks(cur), nil TalentRedraw() end }
  end
  local actions = {
    { label = L"Empty plan", width = 100, onClick = function() st.ranks, st.saved = {}, nil TalentRedraw() end },
    { label = L"Save", width = 90, onClick = function()
      local name = st.saved and plans[st.saved] and plans[st.saved].name or L("Plan %d"):format(#plans + 1)
      st.saved = T.PlanSave(name, st.ranks)
      TalentRedraw({ level = "good", title = L"Saved:", text = name })
    end },
    { label = L"Save as new", width = 120, onClick = function()
      local name = L("Plan %d"):format(#plans + 1)
      st.saved = T.PlanSave(name, st.ranks)
      TalentRedraw({ level = "good", title = L"Saved:", text = name })
    end },
    { label = L"Delete", width = 80, onClick = function()
      if not (st.saved and plans[st.saved]) then return TalentRedraw({ level = "warn", title = L"No plan is loaded,", text = L"nothing to delete." }) end
      local name = plans[st.saved].name
      T.PlanDelete(st.saved)
      st.saved = nil
      TalentRedraw({ level = "info", title = L"Deleted:", text = name })
    end },
  }
  if #load == 1 then
    table.insert(actions, 1, load[1])
    Add(out, { buttons = actions })
  else
    Add(out, { buttons = load })
    Add(out, { buttons = actions })
  end
  if #plans > 0 then
    local line = {}
    for i, p in ipairs(plans) do
      line[#line + 1] = { label = p.name, width = 90, active = st.saved == i, onClick = function()
        st.ranks, st.saved = CopyRanks(p.ranks), i
        TalentRedraw()
      end }
      if #line == 7 or i == #plans then Add(out, { buttons = line }) line = {} end
    end
  end

  -- the trees
  local function Open(name) return T.PlanOpen(pt, ranks, name, total) end
  local function Why(name)
    local _, why = T.PlanAdd(pt, ranks, name, total)
    return why
  end
  local function Tip(x, tt)
    local r, now = ranks[x.name] or 0, cur[x.name] or 0
    local usedGame = pt.client and x.index and tt.SetTalent and pcall(tt.SetTalent, tt, x.tab, x.index)
    if not usedGame then
      tt:AddLine(x.name, 1, 0.82, 0)
      tt:AddLine((L"Rank: %d/%d"):format(r, x.max), 1, 1, 1)
      local d = x.data
      if d and d.desc then
        tt:AddLine(WA.Fix(d.desc[math.max(1, math.min(r, x.max))] or ""), 1, 0.82, 0.5, true)
        if r > 0 and r < x.max and d.desc[r + 1] then
          tt:AddLine(" ")
          tt:AddLine(WA.Fix(L"Next rank:"), 1, 1, 1)
          tt:AddLine(WA.Fix(d.desc[r + 1]), 1, 0.82, 0.5, true)
        end
      end
    end
    tt:AddLine(" ")
    if r ~= now then tt:AddLine(WA.Fix((L"Plan: %d/%d (now %d/%d)"):format(r, x.max, now, x.max)), 0.4, 0.8, 1) end
    if r < x.max and not Open(x.name) then
      local why = Why(x.name)
      if why then tt:AddLine(WA.Fix(L"Cannot add: " .. why), 1, 0.35, 0.35, true) end
    end
    tt:AddLine(WA.Fix(L"Waystone, with your current gear:"), 1, 0.82, 0)
    local row = rows[x.name]
    if not value then
      tt:AddLine(WA.Fix(G.Supported() and (L"The model cannot compute now: " .. tostring(err)) or (L"No DPS model for this class yet.")), 0.62, 0.57, 0.48, true)
    elseif row and row.counted then
      if row.now then tt:AddLine(WA.Fix((L"The %d ranks in the plan: %s DPS (%s%%)"):format(r, S2(row.now), S2(row.nowPct))), 1, 1, 1) end
      if row.next then tt:AddLine(WA.Fix((L"The next point: %s DPS (%s%%)"):format(S2(row.next), S2(row.nextPct))), 1, 1, 1) end
      for _, wt in ipairs(row.weights or {}) do
        tt:AddLine(WA.Fix((L"Because of it %s: %s » %s DPS / %d"):format(wt.label, T.F2(wt.without), T.F2(wt.with), wt.per)), 0.8, 0.8, 0.8)
      end
      if row.note then tt:AddLine(WA.Fix(row.note), 1, 0.6, 0.2, true) end
      local src = row.nextSource or row.source
      if src then tt:AddLine(WA.Fix(L"Source: " .. src), 0.62, 0.57, 0.48, true) end
    elseif row and row.reason then
      tt:AddLine(WA.Fix(L"No value: " .. row.reason), 0.62, 0.57, 0.48, true)
    else
      local e = (T.EFFECTS[class] or {})[x.name]
      if e and e.reason then tt:AddLine(WA.Fix(L"No value: " .. e.reason), 0.62, 0.57, 0.48, true)
      else tt:AddLine(WA.Fix(L"Its value is computed once the plan lets you put a point in it."), 0.62, 0.57, 0.48, true) end
    end
    if best and best.name == x.name then tt:AddLine(WA.Fix(L"This is the most valuable next point now."), 0.37, 0.88, 0.37) end
    tt:AddLine(WA.Fix(L"Left-click: +1 point in the plan · right-click: −1 point"), 0.62, 0.57, 0.48)
  end
  local function Click(x, button)
    local fn = button == "RightButton" and T.PlanRemove or T.PlanAdd
    local new, why = fn(pt, st.ranks, x.name, total)
    if not new then return TalentRedraw({ level = "warn", title = button == "RightButton" and (L"Cannot remove:") or (L"Cannot add:"), text = why }) end
    st.ranks = new
    TalentRedraw()
  end
  Add(out, { talents = { tabs = pt.tabs, ranks = ranks, cur = cur, open = Open, best = best and best.name, tip = Tip, onClick = Click } })
  Add(out, { p = L"Left-click: a point into the plan, right-click: a point out. The plan is only a plan: you learn the talent yourself in the game's talent window. Blue rank: the plan differs from now here; gold frame: the most valuable next point.", muted = true })

  -- the recommended leveling path
  Add(out, GuideSection(class, pt, cur, st))

  -- the plan against now, change by change
  local diffRows = {}
  for _, c in ipairs(value and value.changes or {}) do
    diffRows[#diffRows + 1] = { cells = {
      c.name, Cell(("%d » %d"):format(c.from, c.to), c.to - c.from),
      c.value and Cell(S2(c.value), c.value) or Muted("–"),
      c.counted and (c.source or "") or Muted(c.reason or ""),
    }, tip = c.source or c.reason }
  end
  local diffBlocks = {}
  if value then
    Add(diffBlocks, { p = (L"The model's DPS: now %s, with the plan %s, the difference %s (%s%%). Per row: that one change against now; together they can differ from their sum.")
      :format(T.F2(value.now), T.F2(value.plan), S2(value.diff), S2(value.diffPct)) })
  elseif err then
    Add(diffBlocks, { p = Color(HEX.bad, L"The plan's value cannot be computed now: " .. err) })
  end
  Add(diffBlocks, { table = { id = "talent.diff", cols = { { "Talent", 0, flex = true }, { L"Rank", 70, "RIGHT" }, { "DPS", 70, "RIGHT" }, { L"Source", 260 } },
    rows = diffRows, empty = L"The plan is the same as your current talents.", limit = 12 } })
  Add(out, Section("talent.diff", L"The plan against now", diffBlocks, true, #diffRows))

  -- sharing
  Add(out, Section("talent.share", L"Share as text", {
    { p = L"Copy the text (click into it, Ctrl+C), or paste another plan and press Load.", muted = true },
    { edit = { text = T.PlanExport(class, pt, ranks), button = L"Load", onEnter = function(text)
      local new, why = T.PlanImport(class, pt, text, total)
      if not new then return TalentRedraw({ level = "warn", title = L"Cannot load:", text = why }) end
      st.ranks, st.saved = new, nil
      TalentRedraw({ level = "good", title = L"Loaded:", text = (L"%d points"):format(T.PlanSpent(pt, new)) })
    end } },
  }, false))
  UI.talentMsg = nil
  UI.status = WowAssistantTalents and (L"Talent data: Wowhead Forever, %s"):format(WowAssistantTalents.fetched or "?") or (L"no talent data")
  return out
end


---------------------------------------------------------------------------
-- Farming (2.38.0): what the session bar and the loot log (Loot.lua) collected. Per zone the
-- coin and the merchant price of the loot over every saved session; the mobs and objects that
-- dropped it and what they dropped (the loot log, from 2.38.0 on); the last loot windows; this
-- session's income and spending; the earlier sessions' rates and the advice. The session bar's
-- dropdown keeps only the numbers you play by.
---------------------------------------------------------------------------
local function Dur(sec)
  sec = math.floor(sec or 0)
  local h, m = math.floor(sec / 3600), math.floor(sec % 3600 / 60)
  if h > 0 then return ("%dh %02dm"):format(h, m) end
  return ("%dm"):format(m)
end
local function Short(n)
  n = n or 0
  if n >= 1e6 then return ("%.1fM"):format(n / 1e6) end
  if n >= 1e4 then return ("%.1fk"):format(n / 1e3) end
  return tostring(math.floor(n + 0.5))
end

local function SourceRows(LT, list)
  local rows = {}
  for _, m in ipairs(list) do
    local total = m.coin + m.value
    local best = m.best and (LT.Link(m.best) .. Muted("  " .. Money(m.bestValue))) or ""
    local parts = {}
    for id, qty in pairs(m.items) do parts[#parts + 1] = { id = id, qty = qty } end
    table.sort(parts, function(x, y) return x.qty > y.qty end)
    local tip = {}
    for i = 1, math.min(12, #parts) do tip[#tip + 1] = parts[i].qty .. "× " .. LT.Link(parts[i].id) end
    rows[#rows + 1] = { cells = {
      Cell(m.name, m.name), Cell(m.zone or "", m.zone or ""),
      Cell(m.n, m.n), Cell(Money(m.coin), m.coin), Cell(Money(m.value), m.value), Cell(Money(total), total),
      Cell(m.n > 0 and Money(total / m.n) or "", m.n > 0 and total / m.n or 0), best },
      tip = table.concat(tip, "\n") }
  end
  return rows
end
local SOURCE_COLS = WA.LR { { L"Source", 0, flex = true }, { L"Zone", 130, extra = true }, { L"Looted", 56, "RIGHT" },
  { L"Coin", 84, "RIGHT" }, { L"Items", 84, "RIGHT" }, { L"Total", 84, "RIGHT" }, { L"Each", 76, "RIGHT", extra = true },
  { L"Best drop", 190, extra = true } }

function UI.pages.farm()
  local out = {}
  UI.head.farm = { L"Farming", L"What you looted, where and from what: coin, items and their merchant price" }
  local D = WA.Session and WA.Session.Data and WA.Session.Data()
  local LT = WA.Loot
  local store = LT and LT.Store()
  if not D or not store then
    out[#out + 1] = { empty = { L"Still loading", L"The session data is not ready yet: try again in a few seconds." } }
    return out
  end
  local s = D.session
  local a = s.active or 0
  local function PerHour(v) return D.Rate(v, a, 60) end
  local sess = LT.Sess()

  out[#out + 1] = { cards = {
    { label = L"Farmed / hour", value = Money(PerHour(D.farm) or 0), sub = (L"active %s"):format(Dur(a)),
      tip = L"Coin looted, quest money and the merchant price of the grey and white loot, per active hour. Green and better drops are counted apart, so one lucky drop does not skew it." },
    { label = L"Coin looted", value = Money(s.income.loot or 0), sub = (L"%d kills"):format(s.kills or 0),
      tip = L"The money that came while a loot window was open." },
    { label = L"Loot value", value = Money((s.lootItems or 0) + (s.lootLuck or 0)),
      sub = (L"green and better: %s"):format(Money(s.lootLuck or 0)),
      tip = L"The merchant price of the items you looted (the client's sell price)." },
    { label = L"Net this session", value = Money(D.net), sub = (L"%s / hour"):format(Money(PerHour(D.net) or 0)),
      tip = L"All income less all spending: the session bar's number." },
  } }
  out[#out + 1] = { p = (L"The loot log started on %s; the zone table counts every saved session."):format(date(L"%m/%d %H:%M", store.since or time())), muted = true }

  -- this session's sources, then every source
  local mobs = LT.Mobs(sess.mobs)
  out[#out + 1] = Section("farm.sess", L"This session's loot by source", { { table = { id = "farm.sess", cols = SOURCE_COLS,
    rows = SourceRows(LT, mobs), limit = 12, empty = L"Nothing looted in this session yet." } } }, true, #mobs)

  -- items: where each dropped and from what
  local items = LT.Items(store.items, store.mobs)
  local ah = WA.char and WA.char.ah and WA.char.ah.prices
  local irows = {}
  for _, it in ipairs(items) do
    local ahp = ah and ah[it.id]
    irows[#irows + 1] = { cells = { Cell(LT.Link(it.id), Plain(LT.Link(it.id))), Cell(it.n, it.n), Cell(Money(it.value), it.value),
      Cell(ahp and Money(ahp) or Muted("–"), ahp or 0), Cell(it.zone or "", it.zone or ""), Cell(it.from or "", it.from or "") }, itemId = it.id }
  end
  out[#out + 1] = Section("farm.items", L"Items that dropped", { { table = { id = "farm.items",
    cols = { { L"Item", 0, flex = true }, { L"Qty", 50, "RIGHT" }, { L"Merchant", 84, "RIGHT" }, { L"AH / ea", 84, "RIGHT", extra = true },
      { L"Where most", 140 }, { L"From", 150, extra = true } },
    rows = irows, limit = 15, empty = L"No item logged yet." } },
    { p = L"Merchant: the client's sell price for all of them. AH / ea: the cheapest auction in the last full scan (/wa ah).", muted = true } }, true, #irows)

  -- group rolls: who took each item and how
  local rrows = {}
  for _, e in ipairs(store.rolls or {}) do
    local when = date("%m/%d", e.t) == date("%m/%d") and date("%H:%M", e.t) or date(L"%m/%d %H:%M", e.t)
    local how = LT.HowText(e)
    local picks = LT.PicksText(e)
    rrows[#rrows + 1] = { cells = {
      Cell(LT.ItemIcon(e.id, 14) .. (e.link or LT.Link(e.id)), Plain(e.link or LT.Link(e.id))),
      Cell(e.passed and Muted(L"nobody") or (LT.Colored(e.winner, e.class) or "?"), e.winner or ""),
      Cell(LT.RollIcon(e.passed and "pass" or e.how, 14) .. (how and (e.passed and Muted(how) or how) or Muted("?")), (e.passed and 9 or ({ need = 1, greed = 2 })[e.how] or 5) * 1000 - (e.roll or 0)),
      Cell(when, e.t) }, itemId = e.id,
      tip = picks and (L"The picks:" .. "\n" .. picks) or nil }
  end
  out[#out + 1] = Section("farm.rolls", L"Group rolls: who took what", { { table = { id = "farm.rolls",
    cols = { { L"Item", 0, flex = true }, { L"Taken by", 130 }, { L"How", 120 }, { L"Time", 74 } },
    rows = rrows, limit = 10, empty = L"No roll seen yet: in a group, every rolled item lands here with who took it and how." } },
    { p = L"From the client's roll lines and Loot History: Need or Greed and the winning roll, or that everyone passed. Hover a row for everyone's pick.", muted = true } }, true, #rrows)

  local all = LT.Mobs(store.mobs)
  out[#out + 1] = Section("farm.mobs", L"Every source since the log started", { { table = { id = "farm.mobs", cols = SOURCE_COLS,
    rows = SourceRows(LT, all), limit = 15, empty = L"Nothing logged yet." } } }, false, #all)

  -- zones over every saved session (the session bar's own data)
  local zrows = {}
  for _, z in ipairs(D.zones) do
    local rate = z.active >= 60 and z.farm * 3600 / z.active or nil
    local xph = z.active >= 60 and z.xp * 3600 / z.active or nil
    zrows[#zrows + 1] = { cells = {
      Cell(z.name == D.here and Color(HEX.good, z.name) or z.name, z.name), Cell(Dur(z.active), z.active), Cell(z.kills or 0, z.kills or 0),
      Cell(Money(z.inc or 0), z.inc or 0), Cell(Money(z.items or 0), z.items or 0),
      Cell((z.luckN or 0) > 0 and (Money(z.luck or 0) .. Muted((" (%d)"):format(z.luckN))) or "", z.luck or 0),
      Cell(rate and Money(rate) or Muted(L"little data"), rate or 0), Cell(xph and Short(xph) or "", xph or 0) } }
  end
  out[#out + 1] = Section("farm.zones", L"Zones (every saved session)", { { table = { id = "farm.zones",
    cols = { { L"Zone", 0, flex = true }, { L"Active", 70, "RIGHT" }, { L"Kills", 56, "RIGHT" }, { L"Coin + quests", 96, "RIGHT" },
      { L"Grey / white", 90, "RIGHT" }, { L"Green+", 100, "RIGHT", extra = true }, { L"Farm / hour", 90, "RIGHT" }, { L"XP / hour", 76, "RIGHT", extra = true } },
    rows = zrows, limit = 12, empty = L"No zone yet." } },
    { p = L"Farm / hour: coin, quest money and grey / white loot per active hour. Green and better drops are apart.", muted = true } }, true, #zrows)

  -- the loot log
  local lrows = {}
  local today = date("%m/%d")
  for _, e in ipairs(store.log) do
    local parts = {}
    for _, it in ipairs(e.items) do parts[#parts + 1] = LT.Link(it[1]) .. (it[2] > 1 and (" ×" .. it[2]) or "") end
    local when = date("%m/%d", e.t) == today and date("%H:%M", e.t) or date(L"%m/%d %H:%M", e.t)
    lrows[#lrows + 1] = { cells = { Cell(when, e.t), Cell(LT.SourceName(e.key, e) or "", LT.SourceName(e.key, e) or ""), Cell(e.zone or "", e.zone or ""),
      Cell(e.coin > 0 and Money(e.coin) or "", e.coin), table.concat(parts, ", ") }, tip = table.concat(parts, "\n") }
  end
  out[#out + 1] = Section("farm.log", L"Loot log", { { table = { id = "farm.log",
    cols = { { L"Time", 74 }, { L"Source", 150 }, { L"Zone", 120, extra = true }, { L"Coin", 80, "RIGHT" }, { L"Items", 0, flex = true } },
    rows = lrows, limit = 15, empty = L"No loot window logged yet." } } }, false, #lrows)

  -- this session's money: where it came from and went
  local crows = {}
  for _, c in ipairs(D.cats) do
    if c.inc > 0 or c.exp > 0 then
      crows[#crows + 1] = { cells = { c.name, Cell(c.inc > 0 and Money(c.inc) or "", c.inc), Cell(c.exp > 0 and Money(c.exp) or "", c.exp) } }
    end
  end
  out[#out + 1] = Section("farm.money", L"Income and spending (this session)", { { table = { id = "farm.money",
    cols = { { L"Where", 0, flex = true }, { L"Income", 96, "RIGHT" }, { L"Spending", 96, "RIGHT" } },
    rows = crows, limit = 12, empty = L"No money moved in this session yet." } } }, false, #crows)

  -- the earlier sessions
  local h = D.hist
  if h and h.n > 0 then
    local rows = {}
    if not D.maxed and h.avgXph then
      local cx = D.Rate(s.xp, a, D.minRate)
      rows[#rows + 1] = { cells = { L"XP / hour", cx and Short(cx) or "–", Short(h.avgXph), Short(h.bestXph or 0) } }
    end
    if h.avgGph then
      local cg = D.Rate(D.net, a, D.minRate)
      rows[#rows + 1] = { cells = { L"Net gold / hour", cg and Money(cg) or "–", Money(h.avgGph), Money(h.bestGph or 0) } }
    end
    out[#out + 1] = Section("farm.hist", (L"Earlier sessions (%d)"):format(h.n), { { table = { id = "farm.hist",
      cols = { { L"What", 0, flex = true }, { L"Now", 96, "RIGHT" }, { L"Average", 96, "RIGHT" }, { L"Best", 96, "RIGHT" } }, rows = rows } } }, false)
  end

  -- advice from these numbers (the session bar's own)
  local tips = {}
  for i, t in ipairs(D.advice or {}) do if i <= 4 then tips[#tips + 1] = { level = "info", text = t } end end
  for _, t in ipairs(D.levelAdvice or {}) do tips[#tips + 1] = { level = "info", text = t } end
  if #tips > 0 then out[#out + 1] = Section("farm.advice", L"Advice", { { tips = tips } }, false, #tips) end

  UI.status = (L"%d loot windows logged · %d items · %d sources"):format(#store.log, #items, #all)
  return out
end

---------------------------------------------------------------------------
-- events: keep the open page current
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
local pending = false
local function Soon()
  if pending then return end
  pending = true
  C_Timer.After(1, function()
    pending = false
    if frame and frame:IsShown() then UI.Refresh() end
  end)
end
-- a new loot: the Farming page, when it is the one open
if WA.Loot then
  WA.Loot.onChange = function()
    UI.cache.farm = nil
    if frame and frame:IsShown() and UI.tab == "farm" then Soon() end
  end
end
-- Item data: once the wave is over (a full scan loads thousands of items, a redraw each second
-- would stutter the game meanwhile).
local function ItemsArrived() if frame and frame:IsShown() then UI.Refresh() end end
-- talent changes: Forever's trait events, the Classic ones, a switch between the two talent sets
local TALENT_EVENTS = { TRAIT_CONFIG_UPDATED = true, TRAIT_NODE_CHANGED = true, TRAIT_TREE_CURRENCY_INFO_UPDATED = true,
  ACTIVE_TALENT_GROUP_CHANGED = true, PLAYER_TALENT_UPDATE = true, CHARACTER_POINTS_CHANGED = true, PLAYER_LEVEL_UP = true }
ev:SetScript("OnEvent", function(_, event)
  if TALENT_EVENTS[event] and WA.Talent and WA.Talent.Invalidate then WA.Talent.Invalidate() end
  if event == "PLAYER_EQUIPMENT_CHANGED" or TALENT_EVENTS[event] then
    Soon()
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    -- names and gear stats arrive late; recompute only when the window is open
    if frame and frame:IsShown() then WA.AfterWave(ItemsArrived, 1) end
  elseif event == "BAG_UPDATE_DELAYED" or event == "PLAYER_MONEY" then
    if frame and frame:IsShown() then Soon() end
  end
end)
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "PLAYER_LEVEL_UP", "CHARACTER_POINTS_CHANGED", "GET_ITEM_INFO_RECEIVED",
  "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "TRAIT_CONFIG_UPDATED", "TRAIT_NODE_CHANGED", "TRAIT_TREE_CURRENCY_INFO_UPDATED",
  "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE" }) do
  pcall(ev.RegisterEvent, ev, e)
end

WA.Command("plan", function() UI.Show("plan") end, L"/wa – main window · /wa plan | combat | gear | prof | pet | loot – one of its pages")
WA.Command("combat", function() UI.Show("combat") end)
WA.Command("filter", function(rest)
  local key, arg = (rest or ""):match("^%s*(%a+)%s*(.-)%s*$")
  local low = (arg or ""):lower()
  local function Fail(what) WA.Print((L"No %s is called like \"%s\"."):format(what, arg)) end
  if key == "fit" and FIT_NAME[low] then G.SetFilter("fit", low)
  elseif key == "source" and FILTER_SOURCE[low] then G.SetFilter("source", low)
  elseif key == "zone" and arg ~= "" then
    if low == "all" then G.SetFilter("zone", nil)
    else
      local hit
      for _, z in ipairs(G.FilterZones()) do
        if z.name:lower() == low then hit = z.id break end
      end
      for _, z in ipairs(G.FilterZones()) do
        if not hit and z.name:lower():find(low, 1, true) then hit = z.id end
      end
      if not hit then return Fail(L"dungeon") end
      G.SetFilter("zone", hit)
    end
  elseif key == "slot" and arg ~= "" then
    if low == "all" then G.SetFilter("slot", nil)
    else
      local hit
      for _, s in ipairs(WA.Model.FILTER_SLOTS) do
        if s:lower() == low or UI.SlotName(s):lower() == low then hit = s break end
      end
      if not hit then return Fail(L"slot") end
      G.SetFilter("slot", hit)
    end
  elseif key == "reset" then
    G.ResetFilter()
  end
  local F = G.Filter()
  local zone = L"all"
  for _, z in ipairs(G.FilterZones()) do if z.id == F.zone then zone = z.name end end
  WA.Print((L"Plan and Gear filters: dungeons from the %s; source: %s; dungeon: %s; slot: %s."):format(
    FIT_NAME[F.fit]:lower(), FILTER_SOURCE[F.source]:lower(), zone, F.slot and UI.SlotName(F.slot) or L"all"))
end, L"/wa filter [fit entry | middle | top] [source all | dungeon | quest | vendor | rep | world | rare | craft | ah | owned] [zone <name> | all] [slot <name> | all] [reset] – what the Plan and Gear pages list")
WA.Command("role", function(rest)
  local arg = (rest or ""):lower():match("^%s*(%a*)")
  if arg == "auto" or arg == "dps" or arg == "tank" or arg == "healer" then G.SetRole(arg) end
  local role, why = WA.Enchant.Role(G.Class(), (G.MainTalentTab()), nil, WA.charDB and WA.charDB.role or nil)
  WA.Print((L"Role: %s (%s). A tank's Plan and Gear pages value items with the tank's stat weights."):format(WA.Enchant.ROLE_HU[role], why))
end, L"/wa role [auto | dps | tank | healer] – the role the Plan, Gear and enchants count for")
WA.Command("harc", function() UI.Show("combat") end) -- old name
WA.Command("gear", function() UI.Show("gear") end)
WA.Command("prof", function() UI.Show("prof") end)
WA.Command("pet", function() UI.Show("pet") end)
WA.Command("talents", function() UI.Show("talent") end, "/wa talents – the talent calculator: your trees, a plan and every talent's value")
WA.Command("talentek", function() UI.Show("talent") end) -- old name

-- Item levels (2.40.0).
-- An item's level is the client's: C_Item.GetDetailedItemLevelInfo (the level the game shows),
-- else GetItemInfo. The average is the game's own, GetAverageItemLevel, the number the character
-- window shows: the equipped items' levels over 17 slots (16 with a two-handed weapon or with both
-- hands empty), shirt and tabard not counted, an empty slot counting 0 (warcraft.wiki.gg, API
-- GetAverageItemLevel; both calls are listed for Forever 1.60.1 there).
-- Item tooltips get an "Item Level" line when the client does not write one, and the slots of the
-- character window show the level of what is in them. /wa ilvl on | off, Options → General.

local _, WA = ...
local GetItemInfo = WA.GetItemInfo
local L = WA.L
local IL = {}
WA.ItemLevel = IL

-- the level of an item (id or link); nil when the client does not know it yet
function IL.Of(item)
  if not item then return nil end
  local get = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
  if get then
    local ok, lvl = pcall(get, item)
    lvl = ok and tonumber(lvl) or nil
    if lvl and lvl > 0 then return math.floor(lvl) end
  end
  local ok, _, _, _, lvl = pcall(GetItemInfo, item)
  lvl = ok and tonumber(lvl) or nil
  return lvl and lvl > 0 and math.floor(lvl) or nil
end

-- the game's average item level: equipped, and with the best of your bags; nil when the client
-- has no such call
function IL.Average()
  if not GetAverageItemLevel then return nil end
  local ok, all, equipped = pcall(GetAverageItemLevel)
  equipped = ok and tonumber(equipped) or nil
  if not equipped then return nil end
  return equipped, tonumber(all)
end

function IL.On() return not (WA.db and WA.db.ilvl == false) end
-- the number written on the item's picture (the character window's slots), on its own switch
function IL.IconsOn() return IL.On() and not (WA.db and WA.db.ilvlIcons == false) end

---------------------------------------------------------------------------
-- the tooltip line
---------------------------------------------------------------------------
-- the client's own line ("Item Level %d", ITEM_LEVEL) up to its number
local function Prefix() return ((ITEM_LEVEL or "Item Level %d"):match("^(.-)%%d")) or "Item Level " end
local function Secret(v) return issecretvalue and issecretvalue(v) end

-- whether the tooltip already has the client's item level line
local function HasLine(tooltip)
  local name = tooltip.GetName and tooltip:GetName()
  if not name or not tooltip.NumLines then return false end
  local p = Prefix()
  for i = 1, tooltip:NumLines() do
    local fs = _G[name .. "TextLeft" .. i]
    local t = fs and fs.GetText and fs:GetText()
    if type(t) == "string" and not Secret(t) and t:find(p, 1, true) == 1 then return true end
  end
  return false
end

local function Equippable(item)
  local f = (C_Item and C_Item.IsEquippableItem) or IsEquippableItem
  if not f then return true end
  local ok, v = pcall(f, item)
  return ok and v and true or false
end

-- adds "Item Level 23" to an item's tooltip: gear only, and only when the game did not write it
function IL.TooltipLine(tooltip, item)
  if not IL.On() or not tooltip or not tooltip.AddLine or not item or Secret(item) then return false end
  if not Equippable(item) or HasLine(tooltip) then return false end
  local lvl = IL.Of(item)
  if not lvl then return false end
  tooltip:AddLine((ITEM_LEVEL or "Item Level %d"):format(lvl), 1, 0.82, 0)
  if tooltip.Show then tooltip:Show() end
  return true
end

local TIPS = { GameTooltip = true, ItemRefTooltip = true, ShoppingTooltip1 = true, ShoppingTooltip2 = true }
local function OnItem(tooltip, data)
  local name = tooltip and tooltip.GetName and tooltip:GetName()
  if not name or not TIPS[name] then return end
  local link
  if tooltip.GetItem then
    local ok, _, l = pcall(tooltip.GetItem, tooltip)
    if ok then link = l end
  end
  pcall(IL.TooltipLine, tooltip, link or (type(data) == "table" and tonumber(data.id)) or nil)
end
-- registered before VendorCraft.lua, so the line comes above Waystone's auction house lines
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItem)
elseif GameTooltip and GameTooltip.HookScript then
  for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tip then pcall(tip.HookScript, tip, "OnTooltipSetItem", function(self) OnItem(self) end) end
  end
end

---------------------------------------------------------------------------
-- the character window: the level on each slot
---------------------------------------------------------------------------
-- the character window's slot buttons (Character<name>Slot), in the order of the average's 17 slots
IL.SLOT_FRAMES = { "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
  "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }
local labels = {}

local function Label(button)
  local fs = labels[button]
  if fs then return fs end
  local ok, made = pcall(button.CreateFontString, button, nil, "OVERLAY", "NumberFontNormal")
  if not ok or not made then made = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") end
  made:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
  labels[button] = made
  return made
end

local function SlotId(button, name)
  local id = button.GetID and button:GetID() or 0
  if (id or 0) > 0 then return id end
  local get = (C_PaperDollInfo and C_PaperDollInfo.GetInventorySlotInfo) or GetInventorySlotInfo
  if get then
    local ok, v = pcall(get, name .. "Slot")
    if ok then return v end
  end
end

function IL.UpdateSlots()
  for _, name in ipairs(IL.SLOT_FRAMES) do
    local b = _G["Character" .. name .. "Slot"]
    if b and b.CreateFontString then
      local fs = Label(b)
      local id = SlotId(b, name)
      local link = IL.IconsOn() and id and GetInventoryItemLink("player", id) or nil
      local lvl = link and IL.Of(link) or nil
      fs:SetText(lvl and tostring(lvl) or "")
      local q = lvl and GetInventoryItemQuality and GetInventoryItemQuality("player", id)
      local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
      if c then fs:SetTextColor(c.r, c.g, c.b) else fs:SetTextColor(1, 1, 1) end
    end
  end
end

local hooked = false
local function Hook()
  if hooked or not CharacterFrame or not CharacterFrame.HookScript then return end
  hooked = true
  CharacterFrame:HookScript("OnShow", function() pcall(IL.UpdateSlots) end)
end

local function Shown() return CharacterFrame and CharacterFrame.IsShown and CharacterFrame:IsShown() end
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, arg)
  if event == "ADDON_LOADED" or event == "PLAYER_LOGIN" then Hook() return end
  -- a link's level can arrive after the window opened
  if Shown() then pcall(IL.UpdateSlots) end
end)
for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED" }) do
  pcall(ev.RegisterEvent, ev, e)
end

---------------------------------------------------------------------------
-- /wa ilvl [on | off]
---------------------------------------------------------------------------
function IL.AverageText()
  local eq, all = IL.Average()
  if not eq then return L"Item level: the game does not tell." end
  local s = (L"Item level: %.1f equipped"):format(eq)
  if all and all > eq + 0.05 then s = s .. (L" (%.1f with the best in your bags)"):format(all) end
  return s .. "."
end

WA.Command("ilvl", function(rest)
  rest = (rest or ""):lower():match("^%s*(.-)%s*$")
  local icons = rest:match("^icons?%s+(%a+)$")
  if icons == "on" or icons == "be" or icons == "off" or icons == "ki" then
    WA.db.ilvlIcons = (icons == "on" or icons == "be")
    pcall(IL.UpdateSlots)
    WA.Print(WA.db.ilvlIcons and L"Item level on the item pictures: on." or L"Item level on the item pictures: off.")
    return
  end
  if rest == "on" or rest == "be" or rest == "off" or rest == "ki" then
    WA.db.ilvl = (rest == "on" or rest == "be")
    pcall(IL.UpdateSlots)
    WA.Print(WA.db.ilvl and L"Item levels on items: on." or L"Item levels on items: off.")
    return
  end
  WA.Print(IL.AverageText() .. " " .. (IL.On() and L"Item levels on items: on." or L"Item levels on items: off."))
end, L"/wa ilvl [on | off | icons on|off] – item levels on tooltips and the item pictures, and your average")

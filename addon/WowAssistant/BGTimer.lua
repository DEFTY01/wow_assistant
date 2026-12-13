-- Waystone: how long you still have to accept a battleground invitation. A small panel counts the
-- seconds down; for the last ten a big number takes over at a place of its own. Both places can
-- be moved (/wa bg move). The time is the game's own: GetBattlefieldPortExpiration, in seconds
-- (seen in WoW Forever: 80, 79, 78 for a slot whose status is "confirm"). Nothing here accepts
-- or leaves the invitation.

local _, WA = ...
local BG = {}
WA.BGTimer = BG
local L, Print = WA.L, WA.Print

local BIG_AT = 10       -- from this many seconds on the big number counts
local STEP = 0.1        -- seconds between two reads while an invitation is up
local SLOTS = 3         -- queue slots, when the client does not say how many it has
local DEFAULT = { small = { "TOP", "TOP", 0, -250 }, big = { "CENTER", "CENTER", 0, 60 } }

local small, big
local moving = false
local lastBeep -- the second that last had its sound

-- The sound of each of the last ten seconds: the game's own battleground countdown tick
-- (SOUNDKIT UI_BATTLEGROUND_COUNTDOWN_TIMER, 25477 in WoW Forever), the one heard when a battleground
-- is about to start.
local TICK_ID = 25477

local function DB()
  WowAssistantDB = WowAssistantDB or {}
  WowAssistantDB.bg = WowAssistantDB.bg or {}
  return WowAssistantDB.bg
end

function BG.On() return not DB().off end

function BG.Sound() return DB().sound == "off" and "off" or "on" end

-- The countdown tick, once.
function BG.Beep()
  local id = SOUNDKIT and SOUNDKIT.UI_BATTLEGROUND_COUNTDOWN_TIMER or TICK_ID
  if not PlaySound then return false end
  pcall(PlaySound, id)
  return true
end

function BG.SetSound(name)
  DB().sound = name == "off" and "off" or nil
  if name ~= "off" then BG.Beep() end
end

local function Plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

-- What the game said about the queue slots, one line at each change, the last LOG_MAX kept in the
-- saved variables: when the countdown does not come up, this shows why.
local LOG_MAX = 30
local logged = {}

local function Note(i, status, raw)
  local shown = issecretvalue and issecretvalue(raw) and "secret" or tostring(raw)
  -- the seconds change all the time: only whether there is a time counts as a change
  local key = tostring(status) .. ((type(raw) == "number" and shown ~= "secret" and raw > 0) and "+" or shown)
  if logged[i] == key then return end
  local first = logged[i] == nil
  logged[i] = key
  if first and (status == "none" or status == nil) then return end
  local log = DB().log or {}
  DB().log = log
  log[#log + 1] = ("%s slot %d: %s, expiration %s"):format(date and date("%m-%d %H:%M:%S") or "?", i, tostring(status), shown)
  while #log > LOG_MAX do table.remove(log, 1) end
end

-- The invitation that runs out first: seconds left and the battleground's name; nil without one.
-- The second value of a nil answer is true when an invite is up but the game gives no time for it (yet).
function BG.Invite()
  if not (GetBattlefieldStatus and GetBattlefieldPortExpiration) then return nil end
  local n = GetMaxBattlefieldID and Plain(GetMaxBattlefieldID()) or SLOTS
  -- (a client that answers 0 while nothing is queued yet must not hide the first slots)
  if type(n) ~= "number" or n < SLOTS then n = SLOTS end
  local left, name, waiting
  for i = 1, n do
    local status, map = GetBattlefieldStatus(i)
    status = Plain(status)
    local raw
    if status == "confirm" then raw = GetBattlefieldPortExpiration(i) end
    Note(i, status, raw)
    if status == "confirm" then
      local s = Plain(raw)
      if type(s) == "number" and s > 0 then
        if not left or s < left then left, name = s, Plain(map) end
      else
        waiting = true
      end
    end
  end
  if left then return left, name end
  return nil, waiting
end

local function Place(f, key)
  local p = DB()[key] or DEFAULT[key]
  f:ClearAllPoints()
  f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
end

local function Movable(f, key)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    DB()[key] = { p, rp, x, y }
  end)
  f:SetScript("OnMouseUp", function(_, button) if moving and button == "RightButton" then BG.Move(false) end end)
  Place(f, key)
end

local function Build()
  if small then return end
  local S = WA.Style
  small = CreateFrame("Frame", "WowAssistantBGTimer", UIParent, "BackdropTemplate")
  small:SetSize(200, 62)
  S.Panel(small, S.C.panel, S.C.edge, 0.8)
  small:EnableMouse(true)
  Movable(small, "small")
  small.title = small:CreateFontString(nil, "OVERLAY", "WowAssistantFontNormalSmall")
  small.title:SetPoint("TOP", 0, -7)
  small.title:SetWidth(188)
  small.title:SetWordWrap(false)
  small.time = small:CreateFontString(nil, "OVERLAY", "WowAssistantFontBig")
  small.time:SetPoint("TOP", 0, -22)
  small.hint = small:CreateFontString(nil, "OVERLAY", "WowAssistantFontDisableSmall")
  small.hint:SetPoint("BOTTOM", 0, 5)
  small:Hide()

  big = CreateFrame("Frame", "WowAssistantBGTimerBig", UIParent, "BackdropTemplate")
  big:SetSize(150, 100)
  Movable(big, "big")
  big.time = big:CreateFontString(nil, "OVERLAY", "WowAssistantFontBig")
  big.time:SetPoint("CENTER")
  local font = big.time.GetFont and big.time:GetFont()
  if font and big.time.SetFont then big.time:SetFont(font, 72, "THICKOUTLINE") end
  big.time:SetTextColor(1, 0.3, 0.2)
  big.back = big:CreateTexture(nil, "BACKGROUND")
  big.back:SetAllPoints()
  S.Tint(big.back, "accent", 0.18)
  big:Hide()
end

local function Clock(s) return ("%d:%02d"):format(math.floor(s / 60), s % 60) end

local function Draw(left, name)
  Build()
  local s = math.ceil(left)
  -- the big number stays out of the mouse's way unless it is being placed
  big:EnableMouse(moving)
  big.back:SetShown(moving)
  small.title:SetText(WA.Fix(name or L"Battleground invite"))
  small.time:SetText(Clock(s))
  small.hint:SetText(moving and WA.Fix(L"drag to move, right click: done") or WA.Fix(L"to accept the invite"))
  big.time:SetText(tostring(moving and BIG_AT or s))
  small:SetShown(moving or s > BIG_AT)
  big:SetShown(moving or s <= BIG_AT)
  -- every second of the last ten has a sound of its own, once
  if not moving and s <= BIG_AT and s ~= lastBeep then
    lastBeep = s
    if BG.Sound() ~= "off" then BG.Beep() end
  end
end

local function Hide()
  if small then small:Hide() big:Hide() end
end

local driver = CreateFrame("Frame")
driver:Hide()
local wait = 0

function BG.Update()
  local left, name
  if BG.On() then left, name = BG.Invite() end
  local waiting = not left and name == true
  if left then
    moving = false -- a real invitation wins over placing the panels
    driver:Show()
    Draw(left, name)
  else
    -- an invite without a time yet: keep reading, no further event may come
    if waiting then driver:Show() else driver:Hide() end
    lastBeep = nil
    if moving then Draw(80, L"Battleground invite") else Hide() end
  end
end

driver:SetScript("OnUpdate", function(_, elapsed)
  wait = wait + (elapsed or 0)
  if wait < STEP then return end
  wait = 0
  BG.Update()
end)

-- Shows both panels with sample numbers so they can be dragged to their places.
function BG.Move(on)
  if on == nil then on = not moving end
  moving = on and true or false
  BG.Update()
  return moving
end

function BG.Moving() return moving end

function BG.Reset()
  DB().small, DB().big = nil, nil
  if small then Place(small, "small") Place(big, "big") end
end

function BG.Set(on)
  DB().off = (not on) or nil
  BG.Update()
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function() BG.Update() end)
for _, e in ipairs({ "UPDATE_BATTLEFIELD_STATUS", "PLAYER_ENTERING_WORLD" }) do
  pcall(ev.RegisterEvent, ev, e)
end
-- and without any event: a look every half second, so a missed or early event cannot lose an invite
if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(0.5, function() BG.Update() end) end

WA.Command("bg", function(rest)
  local arg = (rest or ""):lower():match("^%s*(%a*)")
  if arg == "on" or arg == "off" then
    BG.Set(arg == "on")
  elseif arg == "move" then
    if BG.Move() then Print(L"Drag the two countdowns to their places; right click one, or /wa bg move again, when done.") end
    return
  elseif arg == "sound" then
    local name = (rest or ""):lower():match("sound%s+(%a+)")
    if name then BG.SetSound(name) end
    Print((L"Countdown sound for the last 10 seconds: %s (on, off)."):format(BG.Sound()))
    return
  elseif arg == "reset" then
    BG.Reset()
    Print(L"The battleground countdowns are back at their first places.")
    return
  end
  Print((L"Battleground invite countdown: %s."):format(BG.On() and L"on" or L"off"))
end, L"/wa bg [on | off | move | reset | sound on | off] – the time left to accept a battleground invite; move: place its two panels; sound: the battleground countdown tick for each of the last 10 seconds")

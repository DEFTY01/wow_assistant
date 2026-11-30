-- Waystone shows its numbers without naming the outside sources they were taken from. The sources
-- stay with the data and in the code comments; this takes their names off what is drawn.

local _, WA = ...

-- a note that is only about where something came from
local ONLY_SOURCE = { "^Order: ", "^Sorrend: ", "^Source: ", "^Sources: ", "^Forrás" }

local PHRASES = {
  { "A WoWSimsnek közelharci listái is vannak", "Közelharci listák is vannak" }, { ", as in WoWSims", "" }, { " as in WoWSims", "" }, { " in WoWSims", "" }, { ", ahogy a WoWSimsben", "" },
  { " a WoWSimsben", "" }, { "A WoWSimsben", "" }, { "WoWSimsnek", "" }, { "a WoWSims ", "a " }, { "A WoWSims ", "A " },
  { "the WoWSims Forever ", "the " }, { "the WoWSims ", "the " }, { "The WoWSims ", "The " }, { "WoWSims Forever ", "" },
  { "WoWSims' ", "" }, { "WoWSims ", "" }, { "WoWSims", "" }, { "Wowhead Forever's ", "" }, { "Wowhead's ", "" },
  { "Wowhead Forever ", "" }, { "Wowhead Forever", "" }, { "Wowhead ", "" }, { "Wowhead", "" },
}

local function Plain(s) return (s:gsub("[%(%)%.%[%]%*%+%-%?%^%$%%]", "%%%0")) end

local function Mentions(s)
  return s:find("WoWSims", 1, true) or s:find("Wowhead", 1, true) or s:find("EV-%d")
end

function WA.Clean(s)
  if type(s) ~= "string" or not Mentions(s) then return s end
  for _, p in ipairs(ONLY_SOURCE) do
    if s:find(p) then return "" end
  end
  local lead = s:find("^Wowhead Forever %a+=%d") ~= nil
  s = s:gsub("Wowhead Forever %a+=%d+%s*", "")
  s = s:gsub("WoWSims Forever d5144855%s*", "WoWSims ")
  -- file paths of the simulator ("sim/rogue/eviscerate.go:12")
  s = s:gsub("[%w_%-]+/[%w_%-/%.]+%.%a+:?%d*", "")
  -- brackets that only name a source
  s = s:gsub("(%s*)%(([^()]*)%)", function(space, inside)
    if not Mentions(inside) then return nil end
    -- keep what the bracket says before the source it ends with
    local rest = inside:gsub("%s*[:;,]%s*WoWSims%s*$", ""):gsub("%s*[:;,]%s*Wowhead[%w ']*$", "")
    if not Mentions(rest) then return space .. "(" .. rest .. ")" end
    if rest:find("^%s*Wow") or rest:find("^%s*%a+ WoW") then return "" end
  end)
  for _, p in ipairs(PHRASES) do s = s:gsub(Plain(p[1]), (p[2]:gsub("%%", "%%%%"))) end
  s = s:gsub("%(%s*%)", ""):gsub("%(%s*;%s*", "("):gsub("%s*;%s*%)", ")")
  s = s:gsub("[ \t]+([%.,;:])", "%1"):gsub(";%s*;", ";"):gsub(":%s*;", ":"):gsub("  +", " ")
  s = s:gsub("^%s*[:;,]%s*", ""):gsub("[;,:]%s*$", "")
  if lead then
    -- "(from level 6): ..." -> "From level 6: ..."
    s = s:gsub("^%((.-)%)(:?)%s*", "%1%2 ", 1):gsub("^%a", string.upper)
  end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- a copy of a page's blocks with every text cleaned; a text block left empty is dropped
function WA.CleanBlocks(v, seen)
  if type(v) == "string" then return WA.Clean(v) end
  if type(v) ~= "table" or getmetatable(v) then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local out = {}
  seen[v] = out
  local n = #v
  local j = 0
  for i = 1, n do
    local c = WA.CleanBlocks(v[i], seen)
    local empty = type(c) == "table" and c.p == "" and type(v[i]) == "table" and v[i].p ~= ""
    if not empty then
      j = j + 1
      out[j] = c
    end
  end
  for k, x in pairs(v) do
    if not (type(k) == "number" and k >= 1 and k <= n) then out[k] = WA.CleanBlocks(x, seen) end
  end
  return out
end

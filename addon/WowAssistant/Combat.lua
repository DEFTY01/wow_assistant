-- WoW Assistant: combat statistics and advice, ported from the web app (combatReport in src/combat.ts).
--
-- Fights come from two places:
--   * WowAssistantFights (Fights.lua, written into the addon folder by scripts/uploader.mjs from
--     the game's combat log): the same fights the web app shows, read at login or /reload;
--   * Meter.lua: fights seen live in this session through the client's damage meter, as far as
--     the client lets an addon read it.
-- Fight: { start, dur, dmg, target, targetLevel, level, capped, samples, source,
--          ab = { { name, n, dmg, hit, crit, glance, miss, dodge, parry, block, other, max }, ... },
--          casts = { { t, spell, cost, cp }, ... }, auras = { { name, seconds }, ... },
--          pet, basis = { dmg, dur, pet }, gear, sessionID }   (the last ones from 2.8.0 on)

local _, WA = ...
local L = WA.L
WA = WA or {}
local C = {}
WA.Combat = C

local FIELDS = { "n", "dmg", "hit", "crit", "glance", "miss", "dodge", "parry", "block", "other", "max" }
local FINISHERS = { Eviscerate = true, ["Slice and Dice"] = true, Rupture = true, ["Kidney Shot"] = true, ["Expose Armor"] = true,
  Rip = true, ["Ferocious Bite"] = true }
-- the direct-damage finishers whose low-point casts the log can prove (fight.evis, by e.spell)
local PROVABLE = { Eviscerate = true, ["Ferocious Bite"] = true }
local OFFHAND_MISS = "Melee (off hand miss)"
local function White(name) return name == "Melee" end
local function Dot(name) return name:sub(-6) == " (dot)" end
local function Empty() local t = {} for _, k in ipairs(FIELDS) do t[k] = 0 end return t end
-- w: the fight's weight (WA-004, the model's calibration by level); 1 for the combat page
local function Add(into, a, w)
  w = w or 1
  for _, k in ipairs(FIELDS) do
    if k == "max" then into.max = math.max(into.max, tonumber(a.max) or 0)
    else into[k] = into[k] + (tonumber(a[k]) or 0) * w end
  end
  -- WA-004: the hits of each spell id (rank); a fight without them is counted as unranked
  if type(a.ids) == "table" then
    into.ids = into.ids or {}
    for id, v in pairs(a.ids) do
      id = tonumber(id)
      if id and type(v) == "table" then
        local x = into.ids[id]
        if not x then x = { 0, 0, 0, 0, 0 } into.ids[id] = x end
        for i = 1, 5 do x[i] = x[i] + (tonumber(v[i]) or 0) * w end
      end
    end
  else
    into.unranked = (into.unranked or 0) + ((tonumber(a.hit) or 0) + (tonumber(a.crit) or 0) + (tonumber(a.glance) or 0)) * w
  end
end
local function Pct(part, whole) return whole > 0 and part / whole * 100 or 0 end
local function F1(n) return ("%.1f"):format(n) end

-- Newest first, at most `limit` (200 in the web app). `advise` replaces the rogue advice
-- (WA.Hunter.Advise for hunters).
function C.Report(fights, limit, advise)
  limit = limit or 200
  local list = {}
  for _, f in ipairs(fights or {}) do if (f.start or 0) > 0 and (f.dur or 0) > 0 then list[#list + 1] = f end end
  table.sort(list, function(a, b) return a.start > b.start end)
  while #list > limit do table.remove(list) end
  if #list == 0 then return nil end

  local abilities, order = {}, {}
  local white, yellow = Empty(), Empty()
  local cp, cpOrder, auraSecs, auraOrder, byLevel, lvOrder = {}, {}, {}, {}, {}, {}
  local seconds, damage, capped, samples, offhandMiss = 0, 0, 0, 0, 0
  local ev = {}
  local dotRef = {}
  -- every cast by name (WA-006: how often a cooldown or Shank was used), weighted like the rest
  local castCount = {}
  for name in pairs(PROVABLE) do ev[name] = { seen = 0, proven = {}, justified = 0, unchecked = 0 } end
  for _, f in ipairs(list) do
    -- fight.weight (WA-004): a fight far from your level counts less in the model's calibration
    local w = tonumber(f.weight) or 1
    seconds = seconds + f.dur * w
    damage = damage + f.dmg * w
    capped = capped + (f.capped or 0) * w
    samples = samples + (f.samples or 0) * w
    local fn, fmiss = 0, 0
    for _, a in ipairs(f.ab or {}) do
      local name = a.name
      if name == OFFHAND_MISS then
        offhandMiss = offhandMiss + (tonumber(a.n) or 0) * w
      else
        local into = abilities[name]
        if not into then into = Empty() abilities[name] = into order[#order + 1] = name end
        Add(into, a, w)
        if White(name) then Add(white, a, w) elseif not Dot(name) then Add(yellow, a, w) end
        if White(name) then fn = fn + (a.n or 0) fmiss = fmiss + (a.miss or 0) end
      end
    end
    for _, c in ipairs(f.casts or {}) do
      local name = c[2]
      if name then castCount[name] = (castCount[name] or 0) + w end
      if FINISHERS[name] then
        local e = cp[name]
        if not e then e = { casts = 0, cp = 0 } cp[name] = e cpOrder[#cpOrder + 1] = name end
        e.casts = e.casts + w
        e.cp = e.cp + (tonumber(c[4]) or 0) * w
      end
    end
    -- WA-028: DoTs put up again while they ran (fight.dotRefresh = { { tenths, name, seconds since the last (re)apply } })
    for _, d in ipairs(type(f.dotRefresh) == "table" and f.dotRefresh or {}) do
      local full = C.DOT_SECS[d[2]]
      if full then
        local x = dotRef[d[2]]
        if not x then x = { name = d[2], full = full, n = 0, early = {} } dotRef[d[2]] = x end
        x.n = x.n + 1
        local left = full - (tonumber(d[3]) or full)
        if left >= C.DOT_EARLY then x.early[#x.early + 1] = { start = f.start, t = (tonumber(d[1]) or 0) / 10, left = left } end
      end
    end
    -- fight.evis holds every Eviscerate and (from 2.11.0) Ferocious Bite; no e.spell = Eviscerate
    local recorded = {}
    for _, e in ipairs(type(f.evis) == "table" and f.evis or {}) do
      local x = ev[e.spell or "Eviscerate"]
      if x then
        recorded[e.spell or "Eviscerate"] = true
        x.seen = x.seen + 1
        local proof = C.EvisMistake(e)
        local low = (tonumber(e.cp) or 0) >= 1 and (tonumber(e.cp) or 0) <= 2 and e.landed ~= false
        if proof == true then x.proven[#x.proven + 1] = { start = f.start, e = e }
        elseif proof == false then x.justified = x.justified + 1
        elseif low then x.unchecked = x.unchecked + 1 end
      end
    end
    -- a fight without the data (an older log, or the live meter): its low-point casts are unchecked.
    -- A fight with evis records but none for a spell recorded no cast of it (or predates the spell's
    -- capture): its casts of that spell are unchecked too.
    for _, c in ipairs(f.casts or {}) do
      local n = tonumber(c[4]) or 0
      local x = ev[c[2]]
      local hasData = type(f.evis) == "table" and (recorded[c[2]] or (c[2] == "Eviscerate"))
      if x and not hasData and n >= 1 and n <= 2 then x.unchecked = x.unchecked + 1 end
    end
    for _, a in ipairs(f.auras or {}) do
      if auraSecs[a[1]] == nil then auraOrder[#auraOrder + 1] = a[1] end
      auraSecs[a[1]] = (auraSecs[a[1]] or 0) + a[2] * w
    end
    if f.targetLevel and f.level and f.targetLevel > 0 then
      local diff = f.targetLevel - f.level
      local e = byLevel[diff]
      if not e then e = { fights = 0, dmg = 0, dur = 0, n = 0, miss = 0 } byLevel[diff] = e lvOrder[#lvOrder + 1] = diff end
      e.fights, e.dmg, e.dur, e.n, e.miss = e.fights + 1, e.dmg + f.dmg, e.dur + f.dur, e.n + fn, e.miss + fmiss
    end
  end

  local rows = {}
  for _, name in ipairs(order) do
    local a = abilities[name]
    local row = { name = name, share = Pct(a.dmg, damage), avg = (a.hit + a.crit + a.glance) > 0 and a.dmg / (a.hit + a.crit + a.glance) or 0 }
    for _, k in ipairs(FIELDS) do row[k] = a[k] end
    row.ids, row.unranked = a.ids, a.unranked
    rows[#rows + 1] = row
  end
  WA.Model.Stable(rows, function(a, b) return a.dmg > b.dmg end)
  local function Landed(a) return a.hit + a.crit + a.glance end

  local r = {
    fights = #list, seconds = seconds, damage = damage, dps = damage / seconds, abilities = rows,
    white = { landed = Landed(white), n = white.n, miss = Pct(white.miss, white.n), dodge = Pct(white.dodge, white.n),
      parry = Pct(white.parry, white.n), glance = Pct(white.glance, white.n), crit = Pct(white.crit, white.n) },
    yellow = { n = yellow.n, miss = Pct(yellow.miss, yellow.n), dodge = Pct(yellow.dodge, yellow.n),
      parry = Pct(yellow.parry, yellow.n), crit = Pct(yellow.crit, Landed(yellow)) },
    energyCappedPct = samples > 0 and Pct(capped, samples) or nil,
    offhandMissSharePct = (white.n - Landed(white)) > 0 and Pct(offhandMiss, white.n - Landed(white)) or nil,
    finishers = {}, auras = {}, byLevel = {}, recent = {}, casts = castCount,
    evis = ev.Eviscerate, finisherEvidence = ev, dotRefresh = dotRef,
    cooldowns = C.CooldownUsage(list),
  }
  for _, name in ipairs(cpOrder) do
    r.finishers[#r.finishers + 1] = { name = name, casts = cp[name].casts, avgCp = cp[name].cp / cp[name].casts }
  end
  for _, name in ipairs(auraOrder) do
    r.auras[#r.auras + 1] = { name = name, uptimePct = math.min(100, Pct(auraSecs[name], seconds)) }
  end
  WA.Model.Stable(r.auras, function(a, b) return a.uptimePct > b.uptimePct end)
  while #r.auras > 12 do table.remove(r.auras) end
  for _, diff in ipairs(lvOrder) do
    local e = byLevel[diff]
    r.byLevel[#r.byLevel + 1] = { diff = diff, fights = e.fights, dps = e.dmg / e.dur, missPct = Pct(e.miss, e.n) }
  end
  WA.Model.Stable(r.byLevel, function(a, b) return a.diff < b.diff end)
  for i = 1, math.min(15, #list) do
    local f = list[i]
    r.recent[i] = { start = f.start, dur = f.dur, dps = f.dmg / f.dur, target = f.target or "?", targetLevel = f.targetLevel, source = f.source }
  end
  -- the advice is for the combat page (whole fights); the model's weighted report (WA-004) has none
  local weighted = false
  for _, f in ipairs(list) do if f.weight and f.weight ~= 1 then weighted = true end end
  r.weighted = weighted or nil
  r.advice = weighted and {} or (advise or C.Advise)(r, list)
  return r
end

---------------------------------------------------------------------------
-- WA-005: the aura timeline. fight.auraLog (the uploader, from 2.33.0): { { t, name, on, kind } },
-- t in tenths of a second from the pull (the casts' clock), on 1 / 0, kind "b" a buff on you, "d"
-- your debuff on an enemy (on while at least one enemy has it). fight.auraLogCut: from when the
-- timeline is missing (it keeps at most 200 changes a fight). An older fight has no timeline: every
-- helper says nil (unknown), never "not up".
---------------------------------------------------------------------------
-- The intervals an aura was up, in seconds, clipped to the fight: { { from, to } }; nil without a timeline.
function C.AuraIntervals(f, name)
  if type(f.auraLog) ~= "table" then return nil end
  local dur = tonumber(f.dur) or 0
  local stop = f.auraLogCut and math.min(dur, f.auraLogCut / 10) or dur
  local out, since = {}, nil
  for _, e in ipairs(f.auraLog) do
    if e[2] == name then
      local t = math.min(stop, (tonumber(e[1]) or 0) / 10)
      if e[3] == 1 and not since then since = t
      elseif e[3] ~= 1 and since then
        if t > since then out[#out + 1] = { since, t } end
        since = nil
      end
    end
  end
  if since and stop > since then out[#out + 1] = { since, stop } end
  return out
end

-- Seconds an aura was up in a fight (nil without a timeline).
function C.AuraUptime(f, name)
  local iv = C.AuraIntervals(f, name)
  if not iv then return nil end
  local n = 0
  for _, x in ipairs(iv) do n = n + x[2] - x[1] end
  return n
end

-- Was the aura up at second t of the fight? true / false; nil without a timeline or past its cut.
function C.AuraAt(f, name, t)
  local iv = C.AuraIntervals(f, name)
  if not iv then return nil end
  if f.auraLogCut and t >= f.auraLogCut / 10 then return nil end
  for _, x in ipairs(iv) do if t >= x[1] and t <= x[2] then return true end end
  return false
end

-- From each time the aura fell off to when it was put up again (inside the fight):
-- { { off, on, gap } } in seconds; an aura not put up again before the end has on = nil and the
-- gap to the end. nil without a timeline.
function C.AuraGaps(f, name)
  local iv = C.AuraIntervals(f, name)
  if not iv then return nil end
  -- past the cut nothing is known: an interval ending there did not fall off
  local dur = tonumber(f.dur) or 0
  local stop = f.auraLogCut and math.min(dur, f.auraLogCut / 10) or dur
  local out = {}
  for i, x in ipairs(iv) do
    if x[2] < stop then
      local nxt = iv[i + 1]
      out[#out + 1] = { off = x[2], on = nxt and nxt[1] or nil, gap = (nxt and nxt[1] or stop) - x[2] }
    end
  end
  return out
end

-- Cooldown usage: how much of the fight time an ability with a real cooldown spent recharging,
-- by the WoWAnalyzer method (CastEfficiency, the normal one-charge branch):
--   usage = (finished recharges + the recharge still running at the fight's end + countable cast
--   time and GCD waits after a reset) / the observed fight time.
-- Only abilities whose Forever cooldown is checked (Wowhead Forever, 2026-11-26) and only the
-- fights after the first one where it was cast (before that it may not have been learned).
-- All of these are instant and nothing resets them, so the cast time and the GCD wait are 0. A
-- cooldown still running from the previous fight counts from the pull. Reactive abilities
-- (Riposte after a parry, Kick on a spellcast) are left out: their availability is an event, so
-- recharge time does not say what could have been used.
-- Only log fights count: the live meter's fights record casts too, but their duration comes from
-- the meter session and their cast times from the combat clock, which need not line up.
C.COOLDOWNS = WA.LR {
  { name = "Shank", cd = 10, source = L"Wowhead Forever spell=1329283 (10 s; needs an off-hand weapon)" },
  { name = "Blade Flurry", cd = 120, source = L"Wowhead Forever spell=13877 (2 min)" },
  { name = "Kidney Shot", cd = 20, source = L"Wowhead Forever spell=408 (20 s)" },
  { name = "Arcane Shot", cd = 6, source = L"Wowhead Forever spell=3044 (6 s)" },
  { name = "Shock", cd = 6, spells = { ["Earth Shock"] = true, ["Flame Shock"] = true, ["Frost Shock"] = true },
    source = L"Wowhead Forever spell=8042 (6 s, the three shocks' shared cooldown: WoWSims Forever d5144855 sim/shaman/shocks.go)" },
  { name = "Stormstrike", cd = 8, source = L"Wowhead Forever spell=17364 (8 s)" },
}
C.CD_METHOD = L"WoWAnalyzer CastEfficiency (19e94d2d), normal cooldown branch"

-- usage for one ability over fights (any order); each fight { start, dur, casts = {{t*10, name}, ...} }
function C.CooldownUse(fights, spec)
  local list = {}
  for _, f in ipairs(fights) do
    if type(f.casts) == "table" and #f.casts > 0 and (tonumber(f.dur) or 0) > 0 and f.source ~= "live" and f.source ~= "meter" then
      list[#list + 1] = f
    end
  end
  table.sort(list, function(a, b) return (a.start or 0) < (b.start or 0) end)
  local function Is(name) return spec.spells and spec.spells[name] or name == spec.name end
  local first
  for i, f in ipairs(list) do
    for _, c in ipairs(f.casts) do if Is(c[2]) then first = i break end end
    if first then break end
  end
  if not first then return nil end
  local cd = spec.cd
  local seconds, active, casts, fights, carried = 0, 0, 0, 0, 0
  local readyAt -- absolute time the ability is ready again
  for i = first, #list do
    local f = list[i]
    local start, dur = f.start or 0, f.dur
    fights, seconds = fights + 1, seconds + dur
    local busyUntil = 0 -- seconds into this fight up to which the cooldown was running
    if readyAt and readyAt > start then
      busyUntil = math.min(dur, readyAt - start)
      active, carried = active + busyUntil, carried + busyUntil
    end
    for _, c in ipairs(f.casts) do
      if Is(c[2]) then
        local t = (tonumber(c[1]) or 0) / 10
        casts = casts + 1
        local from = math.max(t, busyUntil) -- log timestamps can overlap the previous recharge by a tick
        local to = math.min(dur, t + cd)
        if to > from then active = active + (to - from) busyUntil = to end
        readyAt = start + t + cd
      end
    end
  end
  return { name = spec.name, cd = cd, casts = casts, fights = fights, seconds = seconds, active = active, carried = carried,
    pct = seconds > 0 and active / seconds * 100 or nil, source = spec.source }
end

function C.CooldownUsage(fights)
  local out = {}
  for _, spec in ipairs(C.COOLDOWNS) do
    local u = C.CooldownUse(fights, spec)
    if u then out[#out + 1] = u end
  end
  return out
end

-- The nine classes and what models them (spec §6). The WoWSims Forever engine at d5144855
-- registers these modules (sim/register_all.go): "Alpha" community models, and "GearPlanner"
-- healer specs, which plan gear only - no HPS or rotation score can be proven from them. The
-- engine builds a level 60 character only (sim/core/constants.go CharacterLevel = 60). "waystone"
-- marks the classes the addon's own levelling model covers (Model.lua, Hunter.lua, Shaman.lua, Druid.lua,
-- Warlock.lua, Mage.lua, Warrior.lua, Priest.lua, Paladin.lua).
-- tabs: the talent tabs in the game's order, each with the engine's spec for it.
C.SIM_SOURCE = "WoWSims Forever d5144855 sim/register_all.go"
C.CLASS_MODELS = WA.LR {
  DRUID = { name = "Druid", waystone = true, tabs = { { "Balance", "Alpha" }, { "Feral (Cat, Bear)", "Alpha" }, { "Restoration", "GearPlanner" } } },
  HUNTER = { name = "Hunter", waystone = true, tabs = { { "Beast Mastery", "Alpha" }, { "Marksmanship", "Alpha" }, { "Survival", "Alpha" } },
    shared = L"one shared Hunter module" },
  MAGE = { name = "Mage", waystone = true, tabs = { { "Arcane", "Alpha" }, { "Fire", "Alpha" }, { "Frost", "Alpha" } }, shared = L"one shared Mage module" },
  PALADIN = { name = "Paladin", waystone = true, tabs = { { "Holy", "GearPlanner" }, { "Protection", "Alpha" }, { "Retribution", "Alpha" } },
    note = L"Retribution: the DPS model; Holy: healer, Protection: tank weights for enchants" },
  PRIEST = { name = "Priest", waystone = true, tabs = { { "Discipline", "GearPlanner" }, { "Holy", "GearPlanner" }, { "Shadow", "Alpha" } },
    note = L"Discipline and Holy: the healer model; Shadow: the DPS model" },
  ROGUE = { name = "Rogue", waystone = true, tabs = { { "Assassination", "Alpha" }, { "Combat", "Alpha" }, { "Subtlety", "Alpha" } },
    shared = L"one shared Rogue module" },
  SHAMAN = { name = "Shaman", waystone = true, tabs = { { "Elemental", "Alpha" }, { "Enhancement", "Alpha" }, { "Restoration", "GearPlanner" } } },
  WARLOCK = { name = "Warlock", waystone = true, tabs = { { "Affliction", "Alpha" }, { "Demonology", "Alpha" }, { "Destruction", "Alpha" } },
    shared = L"one shared Warlock module" },
  WARRIOR = { name = "Warrior", waystone = true, tabs = { { "Arms", "Alpha" }, { "Fury", "Alpha" }, { "Protection", "Alpha" } },
    note = L"Arms and Fury: the DPS model; Protection: the tank model" },
}
C.SIM_STATUS_TEXT = WA.LR {
  Alpha = L"Alpha: community model, a DPS reference can be computed (at level 60)",
  GearPlanner = L"GearPlanner: gear planning only; no HPS or rotation score can be proven from it",
}

-- the engine's status for a class and talent tab (nil tab: the class as a whole)
function C.SimModel(class, tab)
  local c = C.CLASS_MODELS[class or ""]
  if not c then return nil end
  local t = tab and c.tabs[tab]
  return { class = c.name, spec = t and t[1] or nil, status = t and t[2] or nil, waystone = c.waystone == true, shared = c.shared, note = c.note }
end

-- Three reference functions of the engine (spec §6), to check the inputs. The addon's own model
-- uses the first; the others show what the engine's pet gets from you.
C.REF = WA.LR {
  -- Sinister Strike: + AP / 14 x normalized speed (sim/rogue/sinister_strike.go, sim/core/attack.go,
  -- DefaultAttackPowerPerDPS = 14 in sim/core/constants.go); before damage modifiers
  ssSource = L"WoWSims Forever d5144855 sim/core/attack.go (CalculateNormalizedWeaponDamage, normalized speed), sim/core/constants.go (DefaultAttackPowerPerDPS = 14)",
  -- hunter pet: 10% of the higher of melee and ranged AP, kept from the summon (sim/hunter/pets.go)
  petSource = "WoWSims Forever d5144855 sim/hunter/pets.go (makeStatInheritance, keepSummonStats)",
  -- warlock demon: S = spell damage + max(shadow, fire); AP 0.17 S, spell damage 0.10 S (sim/warlock/pets.go)
  demonSource = "WoWSims Forever d5144855 sim/warlock/pets.go (petStatInheritance)",
}
function C.REF.SinisterStrikeAp(ap, sub)
  local norm = WA.Model.NormalizedSpeed(sub)
  return norm and ap * norm / 14 or nil, norm
end
function C.REF.HunterPetAp(meleeAp, rangedAp)
  return 0.1 * math.max(meleeAp or 0, rangedAp or 0)
end
function C.REF.WarlockDemon(spellDamage, shadow, fire)
  local s = (spellDamage or 0) + math.max(shadow or 0, fire or 0)
  return 0.17 * s, 0.10 * s, s
end

-- WA-028: a DoT put up again restarts its whole duration (WoWSims Forever d5144855 sim/core/dot.go Dot.Apply:
-- deactivate, snapshot, recompute the duration, activate), and Serpent Sting's ticks read the attack power at
-- each tick (sim/hunter/serpent_sting.go), so an early recast adds nothing but the seconds that were not left.
-- The log's SPELL_AURA_REFRESH gives the moment and, from the debuff's own apply/refresh, the time it had run.
-- Proven waste: at least DOT_EARLY seconds were still left (a third of Serpent Sting's 15 s).
C.DOT_SECS = { ["Serpent Sting"] = 15 }
C.DOT_EARLY = 5

-- Findings: what the advice may say about you.
--
-- A finding states a measured fact. It may call something a mistake of yours ("hiba", red) only
-- when both hold: the rule behind it is verified for Forever (RULES[key].verified), and the
-- state the decision depended on is known from the events (nothing in `missing`). Otherwise the
-- fact stays a "megfigyelés", and a would-be mistake is "nem megállapítható", with what is
-- missing spelled out.
--
-- Verified (2026-11-26) against the WoWSims Forever engine at commit d5144855 (the mechanics) and
-- Wowhead's Forever spell data (costs, cooldowns, levels, effects). `source` says where.
local SIM = "WoWSims Forever d5144855 "
local WH = "Wowhead Forever spell="
C.RULES = WA.LR {
  energyCap = { text = L"at full energy the regenerated energy is lost", verified = true,
    source = SIM .. L"sim/core/energy.go:111 (new energy = min(current + gained, maximum))" },
  evisCp = { text = L"Eviscerate's damage grows with each combo point (fixed damage + 4% AP per point), its cost is a fixed 35 energy", verified = true,
    source = SIM .. "sim/rogue/eviscerate.go; " .. WH .. "2098" },
  sndHaste = { text = L"Slice and Dice speeds up melee attacks by 20% and lasts 3 s longer per combo point (from level 10)", verified = true,
    source = SIM .. "sim/rogue/slice_and_dice.go; " .. WH .. "5171" },
  parryFront = { text = L"parry and block can only happen when you stand in front of the target", verified = true,
    source = SIM .. L"sim/core/spell_outcome.go (InFrontOfTarget condition)" },
  poison20 = { text = L"Instant Poison can be put on a weapon from level 20", verified = true,
    source = WH .. "8679" },
  glanceSkill = { text = L"the chance of a glancing blow is 10% even on a same-level target, and grows by 2% for every weapon skill point short of the target's level × 5", verified = true,
    source = SIM .. "sim/core/target.go:577" },
  hitGear = { text = L"every 1% hit lowers the miss chance by 1%", verified = true,
    source = SIM .. "sim/core/spell_outcome.go:660" },
  hunterPet = { text = L"from level 10 (Tame Beast) a hunter can have a pet, which attacks on its own", verified = true,
    source = WH .. "1515; " .. SIM .. "sim/hunter/pets.go" },
  hunterRange = { text = L"the hunter's shots cannot be used within 8 yards (8–35 yd)", verified = true,
    source = WH .. "3044" },
  dotEarly = { text = L"a DoT put up again restarts its whole duration, and Serpent Sting's ticks use the attack power at each tick: the time still left is thrown away and the cast costs a global cooldown and mana", verified = true,
    source = SIM .. "sim/core/dot.go Dot.Apply; sim/hunter/serpent_sting.go; " .. WH .. "1978" },
  serpentSting = { text = L"Serpent Sting deals its damage over 15 s (from level 4)", verified = true,
    source = WH .. "1978; " .. SIM .. "sim/hunter/serpent_sting.go" },
  arcaneShot = { text = L"Arcane Shot is an instant shot with a 6 s cooldown (from level 6)", verified = true,
    source = WH .. "3044; " .. SIM .. "sim/hunter/arcane_shot.go" },
  hawk = { text = L"Aspect of the Hawk gives ranged attack power (from level 10)", verified = true,
    source = WH .. "13165" },
  -- a playstyle, not a game rule: it cannot be verified, only measured
  shamanMelee = { text = L"most of an enhancement shaman's damage is the weapon", verified = false,
    source = L"a playstyle, not a game rule: cannot be verified" },
  earthShock = { text = L"Earth Shock is instant damage; the three shocks share a 6 s cooldown (from level 4)", verified = true,
    source = SIM .. "sim/shaman/shocks.go; " .. WH .. "8042" },
  searingTotem = { text = L"Searing Totem attacks an enemy within 20 yards for 30 s (from level 10)", verified = true,
    source = WH .. "3599" },
  windfury = { text = L"Windfury Weapon (from level 30) gives 2 extra attacks with extra attack power on 20% of hits", verified = true,
    source = WH .. "8232; " .. SIM .. "sim/shaman/weapon_imbues.go" },
  biteCp = { text = L"Ferocious Bite's damage grows with each combo point (fixed damage + AP per point), it costs 35 energy", verified = true,
    source = SIM .. "sim/druid/ferocious_bite.go; " .. WH .. "22568" },
  rakeBleed = { text = L"Rake gives a combo point and bleeds for 9 s (a tick every 3 s)", verified = true,
    source = SIM .. "sim/druid/rake.go; " .. WH .. "1822" },
  -- a playstyle, not a game rule
  druidCat = { text = L"most of a feral druid's damage comes in Cat Form", verified = false,
    source = L"a playstyle, not a game rule: cannot be verified" },
  lifeTapCap = { text = L"Life Tap turns health into mana, and mana given over the maximum is lost", verified = true,
    source = SIM .. L"sim/warlock/lifetap.go; sim/core/mana.go AddMana (new mana = min(current + gained, maximum))" },
  dotTicks = { text = L"Corruption deals damage for 12 s, Bane of Agony for 24 s, ticking every 3 and every 2 s", verified = true,
    source = WH .. "172; " .. WH .. "980; " .. SIM .. "sim/warlock/corruption.go, agony.go" },
  demonInherit = { text = L"the demon inherits from your spell damage (AP 0.17 × S, spell damage 0.10 × S)", verified = true,
    source = SIM .. "sim/warlock/pets.go (petStatInheritance)" },
  manaItemCap = { text = L"mana potions and mana gems give mana, and mana given over the maximum is lost", verified = true,
    source = SIM .. L"sim/core/mana.go AddMana (new mana = min(current + gained, maximum)); the combat log's mana event writes out the part over the maximum" },
  rageCap = { text = L"rage stops at 100, rage gained above it is lost", verified = true,
    source = SIM .. L"sim/core/rage.go AddRage (new rage = min(current + gained, maximum)); the combat log's rage event writes out the part over the maximum" },
  hsDump = { text = L"Heroic Strike adds damage to the next swing for 15 rage", verified = true,
    source = WH .. "78; " .. SIM .. "sim/warrior/heroic_strike_cleave.go" },
  sealDamage = { text = L"Seal of Righteousness and Seal of Fury add holy damage to every hit, Seal of Command on a chance; Seal of the Crusader, Wisdom, Light and Justice add no holy damage per hit", verified = true,
    source = WH .. "20154; " .. WH .. "20419; " .. WH .. "20915; " .. WH .. "20424; " .. WH .. "20162; " .. WH .. "20166; " .. WH .. "20165; " .. WH .. "20164" },
  wandFlat = { text = L"wand damage does not grow with spell power", verified = true,
    source = SIM .. "sim/core/wand.go" },
  lightningShield = { text = L"Lightning Shield damages whoever hits you (from level 8)", verified = true,
    source = WH .. "324" },
}
C.FINDING = WA.LR { fault = L"mistake", observation = L"observation", unproven = L"cannot be established", data = L"measured data" }
local GREY = "|cff9d9d9d"

-- o = { title, fact, advice (what to try, conditionally), rule (a RULES key), missing (what the
-- events do not show), fault (true when the finding would blame you), info (plain data) }
function C.Finding(o)
  local rule = o.rule and C.RULES[o.rule]
  local status, level
  if o.info then status, level = C.FINDING.data, "info"
  elseif o.fault and rule and rule.verified and not o.missing then status, level = C.FINDING.fault, "fix"
  elseif o.fault then status, level = C.FINDING.unproven, "tip"
  else status, level = C.FINDING.observation, "tip" end
  local why
  if status == C.FINDING.fault then
    why = L"Mistake, because: " .. rule.text .. L" (rule verified for Forever), and the combat data shows the situation of the decision."
  elseif status == C.FINDING.unproven then
    local bits = {}
    if o.missing then bits[#bits + 1] = L"the combat data does not show " .. o.missing end
    if rule and not rule.verified then bits[#bits + 1] = L"the rule (" .. rule.text .. L") is not verified for Forever" end
    if rule and rule.verified then bits[#bits + 1] = L"the rule itself is verified (" .. rule.text .. ")" end
    why = L"Cannot be established as a mistake: " .. table.concat(bits, "; ") .. "."
  elseif rule then
    why = L"Rule: " .. rule.text .. (rule.verified and (L" (verified for Forever).") or (L" (not verified for Forever)."))
  end
  local text = o.fact .. (o.advice and (" " .. o.advice) or "") .. (why and ("\n" .. GREY .. why .. "|r") or "")
  return { level = level, title = o.title, text = text, status = status, fact = o.fact, rule = o.rule, missing = o.missing,
    source = rule and rule.source or nil }
end

-- A low-point Eviscerate is a proven mistake only when the log shows all of it (fight.evis, from
-- the uploader): it spent 1-2 combo points, it hit and the target survived, no roll of it could
-- have killed, and the target lived at least EVIS_ROOM more seconds - two Sinister Strikes' worth
-- of energy, time to build more points.
-- "No roll could have killed": in WoWSims Forever (d5144855 sim/rogue/eviscerate.go) only the
-- rank's base points are rolled; the per-point damage and 4% AP per point add on top, so the
-- highest roll is at most EVIS_SPREAD x the lowest (the base range's max/min; Forever's rank
-- ranges are not published, Classic's are at most about 1.8, so 2 is the safe bound). With a crit
-- (x2) on top: the target must have had more than 4x the hit's non-crit damage (blocked part added
-- back). Returns true (proven), false (low points, but a kill or an excuse the log shows), or nil
-- (not a low-point cast, or the state is not known).
C.EVIS_ROOM = 8
C.EVIS_SPREAD = 2
function C.EvisKillable(e)
  local dmg = (tonumber(e.dmg) or 0) + (tonumber(e.blocked) or 0)
  local normal = e.crit and dmg / 2 or dmg
  return normal * C.EVIS_SPREAD * 2
end
function C.EvisMistake(e)
  local cp = tonumber(e.cp)
  if not cp or cp < 1 or cp > 2 then return nil end
  if e.landed == false then return nil end
  if e.killed then return false end
  local hp, dmg, lived = tonumber(e.hpBefore), tonumber(e.dmg), tonumber(e.lived)
  if not hp or not dmg or not lived then return nil end
  if hp <= C.EvisKillable(e) or lived < C.EVIS_ROOM then return false end
  return true
end

local Clock = WA.Model.Clock

function C.Advise(r, fights)
  local out = {}
  local function Push(o) out[#out + 1] = C.Finding(o) end
  if r.seconds < 300 or r.white.n < 150 then
    Push({ info = true, title = L"Not enough data yet", fact = (L"So far %d fights, %d seconds and %d auto-attacks are recorded. "):format(r.fights, math.floor(r.seconds + 0.5), r.white.n) ..
      L"The ratios start to be reliable after about 10 minutes of combat." })
  end
  if r.energyCappedPct and r.energyCappedPct > 8 then
    Push({ title = L"Your energy is often full", fault = true, rule = "energyCap",
      fact = (L"You sat at full energy for %s%% of combat time (half-second samples, or the combat log's energy values)."):format(F1(r.energyCappedPct)),
      advice = L"If you could have attacked meanwhile: attack at once when the fight starts, and do not hold energy above 80.",
      missing = L"whether you had a usable ability at that moment (range, stun, a fleeing or unreachable target)" })
  end
  local evis
  for _, f in ipairs(r.finishers) do if f.name == "Eviscerate" then evis = f end end
  local ev = r.evis or { seen = 0, proven = {}, justified = 0, unchecked = 0 }
  ev.unchecked = ev.unchecked or 0
  if #ev.proven > 0 then
    local lines = {}
    for i = 1, math.min(3, #ev.proven) do
      local p, e = ev.proven[i], ev.proven[i].e
      lines[i] = (L"%s, %s: %d points, its health before %d / %s, the damage %d%s, it lived %s%s s more"):format(
        Clock(p.start, e.t), e.target or "?", e.cp, e.hpBefore, e.maxHp and tostring(e.maxHp) or "?", e.dmg, e.crit and (L" (crit)") or "",
        e.livedKnown and "" or (L"at least "), F1(e.lived))
    end
    Push({ title = L"Low-combo-point Eviscerate", fault = true, rule = "evisCp",
      fact = (L"%d Eviscerates went out with 1–2 combo points while the target did not die from them, had more than four times the hit's normal damage left in health (even the biggest roll with a crit would not have killed it), and lived at least %d s more (combat log):\n- %s%s%s")
        :format(#ev.proven, C.EVIS_ROOM, table.concat(lines, "\n- "), #ev.proven > 3 and (L"\n- … plus " .. (#ev.proven - 3)) or "",
          ev.unchecked > 0 and (L"\nAnother " .. ev.unchecked .. L" low-point ones: the target's health does not show.") or ""),
      advice = L"In that case build 1–2 more points: the cost is the same 35 energy, and the damage grows with every point." })
  elseif evis and evis.casts >= 5 and evis.avgCp < 4 and ev.unchecked == 0 and ev.justified > 0 then
    Push({ title = L"Low-point Eviscerate, but justified", rule = "evisCp",
      fact = (L"Your Eviscerates went out with %s combo points on average. All %d of the 1–2 point ones could be checked in the combat log, and none was a mistake: they killed, went on a low-health target, or the target died soon.")
        :format(F1(evis.avgCp), ev.justified) })
  elseif evis and evis.casts >= 5 and evis.avgCp < 4 then
    Push({ title = L"Low-combo-point Eviscerate", fault = true, rule = "evisCp",
      fact = (L"Your Eviscerates went out with %s combo points on average (%d uses)."):format(F1(evis.avgCp), evis.casts) ..
        (ev.justified > 0 and (L" Of the 1–2 point ones, %d were justified by the combat log, %d cannot be checked."):format(ev.justified, ev.unchecked) or ""),
      advice = L"With 4–5 points you get more damage per energy, unless the mob dies with 1–2 points too.",
      missing = L"the target's health at the moment of the cast (whether it would have died with fewer points)" .. (ev.unchecked > 0 and (", " .. ev.unchecked .. L" low-point Eviscerates") or "") })
  end
  local avgFight = r.seconds / r.fights
  local snd
  for _, a in ipairs(r.auras) do if a.name == "Slice and Dice" then snd = a end end
  if avgFight >= 12 and (not snd or snd.uptimePct < 50) then
    local whiteShare = 0
    for _, a in ipairs(r.abilities) do if White(a.name) then whiteShare = whiteShare + a.share end end
    Push({ title = L"Slice and Dice is rarely up", fault = true, rule = "sndHaste",
      fact = (L"Slice and Dice was active for %s%% of combat time, while %s%% of your damage is auto-attack; your average fight is %d s.")
        :format(snd and F1(snd.uptimePct) or "0", F1(whiteShare), math.floor(avgFight + 0.5)),
      advice = L"In longer fights put the first 1–2 combo points into Slice and Dice, then Eviscerate.",
      missing = L"the fight's expected length at the moment of the decision, and whether you had learned Slice and Dice" })
  end
  local parried, swings = 0, 0
  for _, a in ipairs(r.abilities) do
    parried = parried + a.parry
    if not Dot(a.name) then swings = swings + a.n end
  end
  local parry = Pct(parried, swings)
  if parry > 2 then
    Push({ title = L"Some of your hits are parried", fault = true, rule = "parryFront",
      fact = (L"%s%% of your hits were parried."):format(F1(parry)),
      advice = L"In a group (dungeon) you can avoid this from behind the target; solo the mob turns to face you.",
      missing = L"where you stood relative to the target (the position is not on a proven scale), and whom the mob was facing" })
  end
  if r.white.n >= 150 then
    Push({ info = true, title = L"Measured hit table",
      fact = (L"Auto-attack: %s%% miss, %s%% dodge, %s%% glancing, %s%% crit. Abilities: %s%% miss, %s%% crit.")
        :format(F1(r.white.miss), F1(r.white.dodge), F1(r.white.glance), F1(r.white.crit), F1(r.yellow.miss), F1(r.yellow.crit)) ..
        (r.white.miss > 15 and (L" +hit items can be worth a lot here.") or "") })
  end
  if r.white.glance > 20 then
    Push({ title = L"Many glancing blows", rule = "glanceSkill",
      fact = (L"%s%% of your auto-attacks are glancing."):format(F1(r.white.glance)),
      advice = L"If you recently switched weapon type, raising the weapon skill helps." })
  end
  local hasPoison = false
  for _, a in ipairs(r.abilities) do if a.name:lower():find("poison", 1, true) then hasPoison = true end end
  local level = fights[1] and fights[1].level or 0
  if not hasPoison and level >= 20 and r.seconds >= 120 then
    Push({ title = L"No poison damage", fault = true, rule = "poison20",
      fact = L"There is no poison damage at all in the recorded fights.",
      advice = L"If you already have poison, put it on both weapons; it is worth the most on the fast off-hand weapon.",
      missing = L"whether you had learned poisons and had them on you (the spellbook and the bags do not show it)" })
  end
  local ss, melee
  for _, a in ipairs(r.abilities) do
    if a.name == "Sinister Strike" and not ss then ss = a end
    if a.name == "Melee" and not melee then melee = a end
  end
  if ss and melee then
    Push({ info = true, title = L"Damage breakdown", fact = (L"Sinister Strike %s%% (average %d), auto-attack %s%% (average %d).")
      :format(F1(ss.share), math.floor(ss.avg + 0.5), F1(melee.share), math.floor(melee.avg + 0.5)) })
  end
  return out
end

-- Score of one fight, 0-100, from what a rogue controls. `baseline` is the damage model's
-- expected DPS for your gear (nil when the model has none: then that part is left out and the
-- rest is scaled up). Parts: { key, label, points, max, text }.
local GRADES = { { 90, "S" }, { 80, "A" }, { 65, "B" }, { 50, "C" }, { 0, "D" } }
function C.Score(f, baseline)
  local parts = {}
  local function Part(key, label, got, max, text) parts[#parts + 1] = { key = key, label = label, points = got, max = max, text = text } end
  local dur = f.dur or 0
  local dps = dur > 0 and (f.dmg or 0) / dur or 0
  if baseline and baseline > 0 then
    local ratio = dps / baseline
    Part("dps", L"DPS against the expected", math.min(ratio / 1.1, 1) * 40, 40, (L"%d DPS against the %d your gear should give: %d%%"):format(
      math.floor(dps + 0.5), math.floor(baseline + 0.5), math.floor(ratio * 100 + 0.5)))
  end
  if (f.samples or 0) > 0 then
    local pct = (f.capped or 0) / f.samples * 100
    Part("energy", L"No wasted energy", (1 - math.min(pct / 20, 1)) * 20, 20, (L"your energy was full %s%% of the time"):format(F1(pct)))
  end
  local fin, cps, evis, evisCp = 0, 0, 0, 0
  local casts = f.casts or {}
  for _, c in ipairs(casts) do
    if FINISHERS[c[2]] then
      fin, cps = fin + 1, cps + (tonumber(c[4]) or 0)
      if c[2] == "Eviscerate" then evis, evisCp = evis + 1, evisCp + (tonumber(c[4]) or 0) end
    end
  end
  if evis > 0 then
    local avg = evisCp / evis
    Part("finisher", L"Eviscerate with enough combo points", math.max(0, math.min((avg - 2) / 3, 1)) * 20, 20,
      (L"%d Eviscerates, average %s combo points"):format(evis, F1(avg)))
  elseif fin > 0 then
    Part("finisher", L"Finishers", 15, 20, (L"%d finishers, average %s combo points"):format(fin, F1(cps / fin)))
  end
  if dur >= 15 then
    local snd = 0
    for _, a in ipairs(f.auras or {}) do if a[1] == "Slice and Dice" then snd = a[2] end end
    local pct = math.min(100, snd / dur * 100)
    Part("snd", L"Slice and Dice up", math.min(pct / 60, 1) * 10, 10, (L"%d%% of the fight"):format(math.floor(pct + 0.5)))
  end
  if dur >= 6 and #casts > 0 then
    local perMin = #casts / dur * 60
    Part("active", L"Continuous attacking", math.min(perMin / 12, 1) * 10, 10, (L"%s abilities per minute"):format(F1(perMin)))
  end
  local got, max = 0, 0
  for _, p in ipairs(parts) do got, max = got + p.points, max + p.max end
  if max == 0 then return nil end
  local total = math.floor(got / max * 100 + 0.5)
  local grade = "D"
  for _, g in ipairs(GRADES) do if total >= g[1] then grade = g[2] break end end
  return { total = total, grade = grade, parts = parts, dps = dps }
end


---------------------------------------------------------------------------
-- where each number of a fight comes from
---------------------------------------------------------------------------
-- Every number the Harc page shows for one fight carries a status:
--   "mért"              summed from a source (the combat log, the client's damage meter);
--   "becsült"           worked out from something less direct (the clock, the target's hits);
--   "szimulált"         computed from given inputs by a model (Waystone's own damage model);
--   "nem értékelhető"   cannot be worked out from what there is: shown as "–", never as 0.
C.STATUS = WA.LR { measured = L"measured", estimated = L"estimated", simulated = L"simulated", none = L"not assessable" }
local RANK = WA.LRK { [L"measured"] = 1, [L"estimated"] = 2, [L"simulated"] = 3, [L"not assessable"] = 4 }
local function Worst(...)
  local w = L"measured"
  for _, s in ipairs({ ... }) do if RANK[s] > RANK[w] then w = s end end
  return w
end

local function PetDamage(f)
  if f.pet then return f.pet end
  local sum = 0
  for _, a in ipairs(f.ab or {}) do if (a.name or ""):sub(1, 5) == "Pet: " then sum = sum + (a.dmg or 0) end end
  return sum
end

-- Whether the model of your current character can be held against this fight: the same level,
-- and (where the fight recorded it) the same gear. Returns ok, reason.
function C.Comparable(f, ctx)
  if not ctx or not ctx.baseline or ctx.baseline <= 0 then return false, L"no model for this class" end
  if not f.level or f.level == 0 then return false, L"the fight's level is unknown" end
  if f.level ~= ctx.level then return false, (L"the fight was at level %d, the model counts with your current level %d"):format(f.level, ctx.level) end
  if f.gear and WA.Meter and WA.Meter.GearAtPull then
    local now = WA.Meter.GearAtPull()
    if now and now ~= f.gear then return false, L"your gear has changed since" end
  end
  return true, f.gear and (L"same level and gear") or (L"same level; this fight did not record the gear")
end

-- Rows { key, label, status, value, text, from } for one fight. ctx: the class model (or nil).
function C.Provenance(f, ctx)
  local rows = {}
  local function Row(key, label, status, value, text, from) rows[#rows + 1] = { key = key, label = label, status = status, value = value, text = text, from = from } end
  local b = f.basis or {}
  local log = (f.source or "log") == "log"
  local dur = tonumber(f.dur)
  local total = tonumber(f.dmg)
  local pet = PetDamage(f)

  -- damage
  local dmgStatus, dmgFrom
  if b.dmg == "effective" then
    dmgStatus, dmgFrom = L"measured", L"the combat log's own damage events, effective damage (without overkill)" ..
      ((f.overkill or 0) > 0 and (", " .. f.overkill .. L" overkill subtracted") or "")
  elseif b.dmg == "meter-own" then
    dmgStatus, dmgFrom = L"measured", L"the game's damage meter's own row (isLocalPlayer), read after the fight"
  elseif b.dmg == "target-hits" then
    dmgStatus, dmgFrom = L"estimated", L"the sum of hits on the target (UNIT_COMBAT), playing solo; the damage meter was not readable"
  elseif log then
    dmgStatus, dmgFrom = L"measured", L"the combat log's own damage events (older upload: overkill may be included)"
  else
    dmgStatus, dmgFrom = L"estimated", L"older recording: unknown whether it came from the damage meter or the target's hits"
  end
  if not total then dmgStatus = L"not assessable" end
  local own = total and (total - pet) or nil
  Row("own", L"Own damage (without pet)", dmgStatus, own, own and tostring(math.floor(own + 0.5)) or "–", dmgFrom)

  -- the pet
  local petStatus, petFrom = L"measured", nil
  local partial = false
  if b.pet == "owner-flags" or (log and not b.pet) then
    petFrom = L"your pet or totem by the combat log's flags (affiliation: mine, pet/guardian); never matched by name"
  elseif b.pet == "meter-guid" then
    petFrom = L"the damage meter's pet row, by the GUID of the pet out at the end of the fight; if you resummoned meanwhile, the earlier pet's part may be missing"
    partial = true
  elseif b.pet == "meter-merged" then
    petFrom = L"the damage meter gave the pet's abilities in your row; counted once"
  elseif b.pet == "guess" then
    petStatus, petFrom, partial = L"estimated", L"physical hits on the target while you were not hitting: not proven to be your pet", true
  else
    petFrom = L"there was no pet damage"
  end
  if pet > 0 or (b.pet and b.pet ~= "none") then
    Row("pet", L"Pet damage", petStatus, pet, tostring(math.floor(pet + 0.5)), petFrom)
  end

  -- duration
  local durStatus, durFrom
  if b.dur == "own-events" or (log and not b.dur) then
    durStatus, durFrom = L"measured", L"between the first and the last own (or pet) damage event; an 8 s pause starts a new fight"
  elseif b.dur == "meter-session" then
    durStatus, durFrom = L"measured", L"the length of the damage meter's session (durationSeconds)"
  elseif b.dur == "regen-clock" then
    durStatus, durFrom = L"estimated", L"between entering and leaving combat, by the clock (the meter gave no length)"
  else
    durStatus, durFrom = L"estimated", L"older recording: the meter's length or the time since entering combat"
  end
  if not dur or dur <= 0 then durStatus = L"not assessable" end
  Row("dur", L"Duration", durStatus, dur and dur > 0 and dur or nil, dur and dur > 0 and (F1(dur) .. L" s") or "–", durFrom)

  -- DPS
  local okDps = total and dur and dur > 0
  local dps = okDps and total / dur or nil
  local dpsStatus = okDps and Worst(dmgStatus, durStatus, pet > 0 and petStatus or (L"measured")) or (L"not assessable")
  Row("dps", L"DPS (own + pet)", dpsStatus, dps, dps and (F1(dps) .. (partial and pet > 0 and (L" (partial)") or "")) or "–",
    okDps and (L"(%d own + %d pet) / %s s%s"):format(math.floor(own + 0.5), math.floor(pet + 0.5), F1(dur),
      partial and pet > 0 and (L"; the pet part is not fully proven") or "") or (L"no positive duration or damage"))
  if pet > 0 then
    local ownDps = okDps and own / dur or nil
    Row("ownDps", L"Own DPS (without pet)", okDps and Worst(dmgStatus, durStatus) or (L"not assessable"), ownDps, ownDps and F1(ownDps) or "–",
      okDps and (L"%d / %s s"):format(math.floor(own + 0.5), F1(dur)) or (L"no positive duration"))
  end

  -- the model, and the ratio only for a matching situation
  local okCmp, why = C.Comparable(f, ctx)
  if ctx and ctx.baseline and ctx.baseline > 0 then
    local fights = ctx.combat and ctx.combat.fights or 0
    Row("model", L"Expected DPS (Waystone model)", okCmp and (L"simulated") or (L"not assessable"), okCmp and ctx.baseline or nil,
      okCmp and F1(ctx.baseline) or "–",
      (L"Waystone's leveling model from your current stats and gear%s; not a WoWSims simulation%s")
        :format(fights > 0 and (", " .. fights .. L" calibrated with recorded fights") or (L", with textbook values"),
          okCmp and "" or (" · " .. why)))
    if okCmp and dps then
      Row("ratio", L"Measured / expected", L"simulated", dps / ctx.baseline * 100, ("%d%%"):format(math.floor(dps / ctx.baseline * 100 + 0.5)),
        L"100 × measured DPS / expected DPS; " .. why .. L". The gap alone is not a rotation mistake: moving, several targets or the end of the fight are in it too.")
    end
  end
  local sm = ctx and ctx.sim or C.SimModel(WA.Game and WA.Game.Class and WA.Game.Class(), WA.Game and WA.Game.MainTalentTab and WA.Game.MainTalentTab())
  local simWhat = sm and (sm.class .. (sm.spec and (" " .. sm.spec) or "") .. (sm.status and (": " .. C.SIM_STATUS_TEXT[sm.status]) or "")) or nil
  Row("sim", L"Reference simulation (WoWSims Forever)", L"not assessable", nil, "–",
    (((f.level or 0) > 0 and f.level < 60) and (L"the Forever engine only builds level 60 characters: there is no same-level reference for this level")
      or (sm and sm.status == "GearPlanner") and (L"for this spec the engine only plans gear: there is no HPS or rotation reference")
      or (L"not wired into the addon: the engine has its own command-line tool, but it needs a separate run, a full setup of your character and an import")) ..
    (simWhat and (" · " .. simWhat .. " (" .. C.SIM_SOURCE .. ")") or ""))

  -- where it all came from
  local srcText = log and (L"combat log (WoWCombatLog, processed by the uploader)")
    or ((b.dmg == "meter-own") and (L"in game: the game's damage meter") or (L"in game: the target's hits"))
  Row("source", L"Data source", L"measured", nil, log and (L"combat log") or (L"in game"), srcText ..
    (f.sessionID and (", session #" .. f.sessionID) or ""))
  return rows
end

---------------------------------------------------------------------------
-- WA-017: the healer's Combat page. Everything here is measured from the combat log's heal
-- events (WA-016): effective healing, overheal, absorbs and the mana our casts cost. There is no
-- reference to score against (the engine only plans gear for healers), so no grade is given and
-- nothing is called a mistake.
---------------------------------------------------------------------------
local function Pairs(t)
  -- the uploader writes a list ({name=...} / {name, value}); a live table is keyed by name
  local out = {}
  for k, v in pairs(t or {}) do
    if type(k) == "number" then
      if type(v) == "table" and v.name then out[#out + 1] = { v.name, v }
      elseif type(v) == "table" then out[#out + 1] = { v[1], v[2] } end
    else out[#out + 1] = { k, v } end
  end
  return out
end

-- One fight's healing: hps (effective), overheal %, per-spell rows, absorbs, mana per second.
function C.HealFight(f)
  local dur = tonumber(f.dur) or 0
  local rows, eff, over, casts, crits = {}, 0, 0, 0, 0
  for _, p in ipairs(Pairs(f.heals)) do
    local h = p[2]
    local a, o, n, c = tonumber(h.amount) or 0, tonumber(h.over) or 0, tonumber(h.n) or 0, tonumber(h.crit) or 0
    eff, over, casts, crits = eff + a, over + o, casts + n, crits + c
    rows[#rows + 1] = { name = p[1], n = n, crit = c, amount = a, over = o,
      overPct = (a + o) > 0 and o / (a + o) * 100 or 0 }
  end
  local absorbed, abRows = 0, {}
  for _, p in ipairs(Pairs(f.absorbs)) do
    local v = type(p[2]) == "table" and (p[2].amount or p[2][1]) or p[2]
    v = tonumber(v) or 0
    absorbed = absorbed + v
    abRows[#abRows + 1] = { name = p[1], amount = v }
  end
  table.sort(rows, function(a, b) return a.amount > b.amount end)
  table.sort(abRows, function(a, b) return a.amount > b.amount end)
  for _, r in ipairs(rows) do r.share = eff > 0 and r.amount / eff * 100 or 0 end
  local mana = tonumber(f.mana) or 0
  return { dur = dur, effective = eff, over = over, absorbed = absorbed, rows = rows, absorbRows = abRows, casts = casts, crits = crits,
    hps = dur > 0 and eff / dur or nil, hpsAbsorb = dur > 0 and (eff + absorbed) / dur or nil,
    overPct = (eff + over) > 0 and over / (eff + over) * 100 or nil,
    mana = mana, mps = dur > 0 and mana / dur or nil, targets = tonumber(f.healTargets) or 0,
    hpm = mana > 0 and eff / mana or nil }
end

-- All fights together (time-weighted sums) plus the advice that can be stated from the numbers.
-- maxMana: the pool now, for "how long it lasts at this pace" (an estimate, regeneration left out).
function C.HealReport(fights, maxMana)
  local list = {}
  for _, f in ipairs(fights or {}) do if (tonumber(f.dur) or 0) > 0 then list[#list + 1] = f end end
  if #list == 0 then return nil end
  local sum = { dur = 0, effective = 0, over = 0, absorbed = 0, mana = 0, casts = 0 }
  local bySpell, order = {}, {}
  for _, f in ipairs(list) do
    local x = C.HealFight(f)
    for _, k in ipairs({ "dur", "effective", "over", "absorbed", "mana", "casts" }) do sum[k] = sum[k] + x[k] end
    for _, r in ipairs(x.rows) do
      local s = bySpell[r.name]
      if not s then s = { name = r.name, n = 0, crit = 0, amount = 0, over = 0 } bySpell[r.name] = s order[#order + 1] = s end
      s.n, s.crit, s.amount, s.over = s.n + r.n, s.crit + r.crit, s.amount + r.amount, s.over + r.over
    end
  end
  table.sort(order, function(a, b) return a.amount > b.amount end)
  for _, s in ipairs(order) do
    s.overPct = (s.amount + s.over) > 0 and s.over / (s.amount + s.over) * 100 or 0
    s.share = sum.effective > 0 and s.amount / sum.effective * 100 or 0
  end
  local r = { fights = #list, dur = sum.dur, effective = sum.effective, over = sum.over, absorbed = sum.absorbed, mana = sum.mana,
    rows = order, hps = sum.effective / sum.dur, overPct = (sum.effective + sum.over) > 0 and sum.over / (sum.effective + sum.over) * 100 or nil,
    mps = sum.mana / sum.dur, hpm = sum.mana > 0 and sum.effective / sum.mana or nil }
  if maxMana and maxMana > 0 and r.mps > 0 then r.lastsSeconds = maxMana / r.mps end
  local tips = {}
  if r.overPct and r.overPct >= 40 and sum.effective + sum.over >= 2000 then
    tips[#tips + 1] = { level = "info", text = (L"%d%% of your healing was overheal. Some is normal (the group is not damaged all the time); a high value means heals landed on full health."):format(math.floor(r.overPct + 0.5)) }
  end
  for _, s in ipairs(order) do
    if s.n >= 10 and s.overPct >= 60 then
      tips[#tips + 1] = { level = "info", text = (L"%s: %d%% overheal over %d casts. A cheaper or smaller heal would waste less mana on the same targets."):format(s.name, math.floor(s.overPct + 0.5), s.n) }
    end
  end
  if r.lastsSeconds and r.lastsSeconds < 120 and sum.dur >= 60 then
    tips[#tips + 1] = { level = "info", text = (L"At this pace your mana pool lasts about %d s without regeneration or potions."):format(math.floor(r.lastsSeconds + 0.5)) }
  end
  r.tips = tips
  return r
end

---------------------------------------------------------------------------
-- WA-022 / WA-023: the tank's Combat page, measured from the combat log's events on you (fight.taken):
-- hostile or neutral mobs' hits (amount, what blocking, absorbs and resists took off, crits, crushing blows),
-- the attacks you avoided (miss, dodge, parry, block, absorb) and your own deaths. Only what the log shows:
-- no threat figure, since the threat multipliers are not verified for Forever, and no score.
---------------------------------------------------------------------------
function C.TankReport(fights)
  local k = { fights = 0, dur = 0, hits = 0, dmg = 0, blocked = 0, absorbed = 0, resisted = 0, crit = 0, crush = 0, avoided = 0,
    overkill = 0, miss = {}, deaths = 0 }
  for _, f in ipairs(fights or {}) do
    local t = type(f.taken) == "table" and f.taken or nil
    if t and (tonumber(f.dur) or 0) > 0 then
      k.fights = k.fights + 1
      k.dur = k.dur + f.dur
      for _, key in ipairs({ "hits", "dmg", "blocked", "absorbed", "resisted", "crit", "crush", "avoided", "overkill" }) do
        k[key] = k[key] + (tonumber(t[key]) or 0)
      end
      for kind, n in pairs(type(t.miss) == "table" and t.miss or {}) do k.miss[kind] = (k.miss[kind] or 0) + (tonumber(n) or 0) end
      if f.died then k.deaths = k.deaths + 1 end
    end
  end
  if k.fights == 0 then return nil end
  local attacks = k.hits + k.avoided
  local potential = k.dmg + k.blocked + k.absorbed + k.resisted
  k.attacks = attacks
  k.dps = k.dmg / k.dur
  k.avoidPct = attacks > 0 and k.avoided / attacks * 100 or 0
  k.mitigatedPct = potential > 0 and (k.blocked + k.absorbed + k.resisted) / potential * 100 or 0
  k.critPct = k.hits > 0 and k.crit / k.hits * 100 or 0
  k.crushPct = k.hits > 0 and k.crush / k.hits * 100 or 0
  k.kinds = {}
  for kind, n in pairs(k.miss) do k.kinds[#k.kinds + 1] = { kind = kind, n = n, pct = attacks > 0 and n / attacks * 100 or 0 } end
  table.sort(k.kinds, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.kind < b.kind end)
  k.tips = {}
  if k.crush > 0 then
    k.tips[#k.tips + 1] = { level = "info", text = (L"%d of the hits that landed on you were crushing blows (%d%%)."):format(k.crush, math.floor(k.crushPct + 0.5)) }
  end
  if k.deaths > 0 then
    k.tips[#k.tips + 1] = { level = "info", text = (L"You died in %d of these fights."):format(k.deaths) }
  end
  return k
end

-- WoW Assistant: the suggested rotation (WA-006): the rogue's Combat (WA-007b), Assassination
-- (WA-007a) and Subtlety (WA-007c); the warrior's Arms (WA-008a) and Fury (WA-008b); the mage's
-- Arcane (WA-009a), Fire (WA-009b) and Frost (WA-009c); the hunter's Beast Mastery (WA-011a),
-- Marksmanship (WA-011b) and Survival (WA-011c); the warlock's Affliction (WA-010a), Demonology
-- (WA-010b) and Destruction (WA-010c); the shaman's Elemental (WA-012a) and Enhancement (WA-012b);
-- the paladin's Protection (WA-015b) and Retribution (WA-015a); the Shadow priest (WA-014a); the druid's
-- Balance (WA-013a) and Feral cat (WA-013b).
--
-- A rotation is a calculation, not a verdict: it says what order the class model expects the most
-- damage from, with the numbers behind it, and sets your recorded fights beside it. A gap between
-- the two is never called a mistake here; a mistake ("hiba") needs a Forever-verified rule and the
-- events that prove it (Combat.lua, WA-028).
--
-- R.Build(ctx) -> nil, why | {
--   spec, dps (the suggestion's expected DPS), now (the same model at your measured rates; nil
--   without fights), fightSecs (your average fight, nil without fights),
--   priority = { { name, when, from } },           -- the order to press things in
--   rows = { { name, plan, measured, diff, from } },  -- per ability: suggested vs measured, DPS gap
--   cooldowns = { { name, plan, measured, value, from } },
--   notes = { ... }, summary = "one line for the Haditerv" }
-- ctx: the class model's context (M.Context) with ctx.input (G.Context keeps the input there).
-- A spec gets a definition in R.SPECS[class][tab]; the spec (WA-030) picks it, the level decides
-- which abilities and ranks it has.

local _, WA = ...
local L = WA.L
WA = WA or {}
local R = {}
WA.Rotation = R

local function F1(n) return ("%.1f"):format(n) end
local function Round(n) return math.floor(n + 0.5) end
local function Copy(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end

local SIM = "WoWSims Forever d5144855 "
local WH = "Wowhead Forever spell="
R.SIM_APL = SIM .. "ui/specs/rogue/dps/apls/default.apl.json"

-- the ticket of every spec's rotation, in the client's tab order (healer and tank specs: the
-- solo damage ticket or the healer / tank framework)
R.TICKETS = {
  ROGUE = { "WA-007a", "WA-007b", "WA-007c" }, WARRIOR = { "WA-008a", "WA-008b", "WA-024" },
  MAGE = { "WA-009a", "WA-009b", "WA-009c" }, WARLOCK = { "WA-010a", "WA-010b", "WA-010c" },
  HUNTER = { "WA-011a", "WA-011b", "WA-011c" }, SHAMAN = { "WA-012a", "WA-012b", "WA-021" },
  DRUID = { "WA-013a", "WA-013b", "WA-020" }, PRIEST = { "WA-014b", "WA-014b", "WA-014a" },
  PALADIN = { "WA-015b", "WA-015b", "WA-015a" },
}

-- The highest rank a level has: list = { { level, ... } } in level order.
local function Rank(list, level)
  local best
  for _, r in ipairs(list) do if (level or 0) >= r[1] then best = r end end
  return best
end
R.Rank = Rank

-- A talent of the character: its rank, the numbers of that rank's Wowhead Forever text and the
-- text itself; nil when the character does not have it.
local function Talent(ctx, name)
  local tal = ctx.input and ctx.input.talents or {}
  local rank = tal.ranks and tal.ranks[name] or 0
  if rank <= 0 then return nil end
  local T = WA.Talent
  local d = T and T.Find(ctx.class, name)
  local r = d and math.min(rank, d.max) or rank
  return { rank = rank, vals = d and d.vals and d.vals[r] or {}, text = d and T.RankText(d, r) or name }
end
R.Talent = Talent

---------------------------------------------------------------------------
-- Rogue, Combat (WA-007b)
---------------------------------------------------------------------------
-- Wowhead Forever spell data (nether.wowhead.com/forever/tooltip/spell/<id>, read 2026-11-27).
-- Sinister Strike: { level, id, flat damage on top of the weapon }; 45 energy, 1 combo point.
R.SINISTER = { { 1, 1752, 3 }, { 6, 1757, 6 }, { 14, 1758, 10 }, { 22, 1759, 15 }, { 30, 1760, 22 }, { 38, 8621, 33 },
  { 46, 11293, 52 }, { 54, 11294, 68 } }
-- Eviscerate, the trainer's ranks: { level, id, min, max, per point }; damage per hit =
-- min..max + per point × points + 4% of attack power per point (WoWSims sim/rogue/eviscerate.go);
-- 35 energy. Rank 9 (31016, level 60) is a book (Manual of Eviscerate IX), not the trainer's.
-- Hotfix of December 2026: +11% damage; the numbers are the current Wowhead Forever tooltips.
R.EVISCERATE = { { 1, 2098, 1, 5, 6 }, { 8, 6760, 3.43, 12.57, 12 }, { 16, 6761, 6.46, 21.54, 21 }, { 24, 6762, 11, 33, 34 },
  { 32, 8623, 16.5, 49.5, 50 }, { 40, 8624, 24.5, 73.5, 79 }, { 48, 11299, 37.5, 112.5, 122 }, { 56, 11300, 53.5, 160.5, 168 } }
R.EVIS_AP = 0.04
-- Slice and Dice: { level, id, melee attack speed % }; 25 energy, 6 + 3 × points seconds
-- (9 s at 1 point to 21 s at 5), × (1 + Improved Slice and Dice %) (sim/rogue/slice_and_dice.go).
R.SLICE = { { 10, 5171, 20 }, { 42, 6774, 30 } }
R.SND_COST, R.SND_BASE, R.SND_POINT = 25, 6, 3
-- Shank (Forever): { level, id, energy it gives }; 5 energy, 10 s cooldown, off-hand strike for 50%
-- weapon damage, cannot miss (crit only), no combo point; Flash of Steel: + energy, − cooldown
-- (sim/rogue/shank.go).
R.SHANK = { { 24, 1329283, 15 }, { 44, 1329549, 25 } }
R.SHANK_COST, R.SHANK_CD = 5, 10
R.BOOT_REFUND = 10
-- Blade Flurry (13877, talent): 25 energy, 2 min cooldown, +20% melee attack speed for 15 s (and a
-- second target). Adrenaline Rush (13750, talent): 5 min cooldown, energy regeneration +100% for 15 s.
R.FLURRY = { id = 13877, cost = 25, cd = 120 }
R.RUSH = { id = 13750, cd = 300 }
-- energy: 1 every 0.1 s (sim/core/energy.go:49), at most 100 at the pull
R.ENERGY, R.ENERGY_MAX = 10, 100

local function CombatRogue(ctx)
  local M = WA.Model
  local p, sh, level = ctx.params, ctx.sheet, ctx.level or 0
  if not (p and sh and p.cycle) then return nil, L"the model gave no numbers" end
  if not sh.mh then return nil, L"no weapon in your main hand" end
  local tal = ctx.input and ctx.input.talents or {}
  local c = p.cycle
  local combat = ctx.combat
  local notes = {}

  -- outcomes, as the model counts them (Model.lua M.Dps)
  local crit = math.min(sh.crit, 100) / 100
  local landed = math.max(0, 1 - math.max(0, p.yellowMissBase - sh.hit) / 100 - (p.dodge + p.parry) / 100)
  local cpPerSS = math.max(0.05, landed * (1 + crit * c.sealFate))
  local perPoint = c.refund / 5
  -- a finisher at k points: Sinister Strikes to build them, energy for the whole round
  local function Finisher(k, cost)
    local ss = math.max(0, k - c.ruthless) / cpPerSS
    return ss, ss * c.ssCost + cost - k * perPoint
  end

  -- the model's damage, piece by piece (M.Dps adds them up: white + Sinister Strike + Eviscerate + other)
  local function Dps(swing, ss, evis, evisDmg, other)
    local q = Copy(p)
    q.cycle, q.swingRate, q.ssPerSec, q.evisPerSec = nil, swing, ss, evis
    q.evisDamage, q.otherDps = evisDmg or p.evisDamage, other or 0
    return M.Dps(sh, q)
  end
  local ssCast = Dps(0, 1, 0)
  local function EvisCast(d) return Dps(0, 0, 1, d) end
  local function White(swing) return Dps(swing, 0, 0) end

  -- Eviscerate at 5 points with your rank
  local er = Rank(R.EVISCERATE, level)
  local evisBonus = 1 + ((tal.coup or 0) + (tal.aggression or 0)) / 100
  local function EvisFormula(k) return ((er[3] + er[4]) / 2 + er[5] * k + R.EVIS_AP * k * sh.ap) * evisBonus end
  local evisFin
  for _, f in ipairs(combat and combat.finishers or {}) do if f.name == "Eviscerate" then evisFin = f end end
  local evis5, evisFrom
  if evisFin and evisFin.avgCp > 0 and p.evisDamage > 0 then
    evis5 = p.evisDamage * EvisFormula(5) / EvisFormula(evisFin.avgCp)
    evisFrom = (L"the measured %d per hit (average %s points) converted to 5 points with the rank's formula"):format(Round(p.evisDamage), F1(evisFin.avgCp))
  else
    evis5 = EvisFormula(5)
    evisFrom = L"from the rank's formula"
  end
  local evisCast5 = EvisCast(evis5)
  local ssRank = Rank(R.SINISTER, level)

  -- Shank: with a weapon in the off hand, from level 24
  local shank
  local sr = sh.oh and Rank(R.SHANK, level)
  if sr then
    local gain, cd = sr[3], R.SHANK_CD
    local fos = Talent(ctx, "Flash of Steel")
    if fos then gain, cd = gain + (fos.vals[1] or 0), cd - (fos.vals[2] or 0) end
    local w = sh.oh
    local avg = (w.min + w.max) / 2 + (sh.ap / 14) * w.speed
    local hit = avg * 0.5 * (1 + (tal.dualWield or 0) / 100) * 0.5
    shank = { id = sr[2], gain = gain, cd = cd, rate = 1 / cd, net = (gain - R.SHANK_COST) / cd, cast = hit * (1 + crit),
      fos = fos, from = (L"%s%d: costs %d energy, gives %d energy, %s s cooldown%s; 50%% of the off-hand weapon's damage (off hand: × 0.5%s), cannot be avoided, crit only"):format(
        WH, sr[2], R.SHANK_COST, gain, F1(cd), fos and L(" (Flash of Steel rank %s)"):format(fos.rank) or "",
        (tal.dualWield or 0) > 0 and (", Dual Wield Specialization +" .. tal.dualWield .. "%") or "") }
  end

  -- Slice and Dice: from level 10
  local sl = Rank(R.SLICE, level)
  local haste = sl and sl[3] / 100 or 0
  local imp = Talent(ctx, "Improved Slice and Dice")
  local impPct = imp and (imp.vals[1] or 0) or 0

  -- measured: your fights (the model's level-weighted report, WA-004)
  local secs = combat and combat.seconds or 0
  local measured = secs > 0
  local T = measured and secs / math.max(1, combat.fights) or nil
  local function Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
    return nil
  end
  local function Uptime(name)
    for _, a in ipairs(combat and combat.auras or {}) do if a.name == name then return a.uptimePct / 100 end end
    return 0
  end
  local sndFin
  for _, f in ipairs(combat and combat.finishers or {}) do if f.name == "Slice and Dice" then sndFin = f end end
  local uNow = measured and Uptime("Slice and Dice") or 0
  -- the model's swing rate is from your fights, Slice and Dice in it: without it, then with the plan's
  local baseSwing = p.swingRate / (1 + haste * uNow)
  local shankAb = Ab("Shank")
  local mixW = measured and secs / (secs + 120) or 0
  local other = math.max(0, p.otherDps - mixW * (shankAb and shankAb.dmg or 0) / math.max(1, secs))

  -- the plan for Slice and Dice at k points (0: without it)
  local ss5, en5 = Finisher(5, c.evisCost)
  local function Plan(k)
    local E = R.ENERGY + (shank and shank.net or 0)
    local pl = { k = k, u = 0, sndRate = 0, dur = 0 }
    local spend, ssSnd = 0, 0
    if k > 0 then
      local ssk, enk = Finisher(k, R.SND_COST)
      local dur = (R.SND_BASE + R.SND_POINT * k) * (1 + impPct / 100)
      -- the opening: k points from none at the pull, with full energy
      local open = k / cpPerSS
      local tOpen = math.max(open, (open * c.ssCost + R.SND_COST - R.ENERGY_MAX) / E)
      local u = T and math.max(0, (T - tOpen) / T) or 1
      pl.u, pl.dur, pl.tOpen, pl.sndRate = u, dur, tOpen, u / dur
      spend, ssSnd = enk / dur * u, ssk / dur * u
    end
    pl.evisRate = math.max(0, E - spend) / en5
    pl.ssRate = ssSnd + pl.evisRate * ss5
    pl.swing = baseSwing * (1 + haste * pl.u)
    pl.shankRate = shank and shank.rate or 0
    pl.dps = Dps(pl.swing, pl.ssRate, pl.evisRate, evis5, other) + pl.shankRate * (shank and shank.cast or 0)
    return pl
  end
  local best = Plan(0)
  local noSnd = best
  local options = { [0] = best.dps }
  if sl then
    for k = 1, 5 do
      local pl = Plan(k)
      options[k] = pl.dps
      if pl.dps > best.dps + 0.01 then best = pl end
    end
  end

  -- your fights at the same model
  local now, nowR
  if measured then
    local ss, ev = Ab("Sinister Strike"), Ab("Eviscerate")
    nowR = { ss = (ss and ss.n or 0) / secs, evis = (ev and ev.n or 0) / secs, swing = p.swingRate,
      shank = (shankAb and shankAb.n or 0) / secs, snd = (sndFin and sndFin.casts or 0) / secs }
    now = Dps(nowR.swing, nowR.ss, nowR.evis, p.evisDamage, other) + nowR.shank * (shank and shank.cast or 0)
  end

  -- per ability: suggested, measured, the DPS between them (the parts add up to the whole gap)
  local rows = {}
  local function PerMin(x) return F1(x * 60) .. L"/min" end
  local whiteGap = measured and (White(best.swing) - White(nowR.swing)) or nil
  if sl then
    rows[#rows + 1] = { name = "Slice and Dice",
      plan = best.k > 0 and (L"at %d points, as soon as it runs out: %s s, up %d%%"):format(best.k, F1(best.dur), Round(best.u * 100)) or (L"not worth it"),
      measured = measured and (L"up %d%%%s"):format(Round(uNow * 100), sndFin and (L", average " .. F1(sndFin.avgCp) .. L" points") or "") or nil,
      diff = whiteGap,
      from = (L"%s%d: +%d%% melee attack speed, %d energy, %d + %d s per point%s. With the suggestion your white hits give %s DPS, without Slice and Dice %s"):format(
        WH, sl[2], sl[3], R.SND_COST, R.SND_BASE, R.SND_POINT,
        imp and (", × " .. F1(1 + impPct / 100) .. L(" (Improved Slice and Dice rank %s)"):format(imp.rank)) or "",
        F1(White(best.swing)), F1(White(baseSwing))) .. (best.tOpen and (L"; your average fight is " .. Round(T or 0) .. L" s, the opening (" .. best.k .. L" points) about " .. F1(best.tOpen) .. L" s") or "") }
  end
  rows[#rows + 1] = { name = "Eviscerate",
    plan = (L"%s, at 5 points (%d per hit)"):format(PerMin(best.evisRate), Round(evis5)),
    measured = measured and (PerMin(nowR.evis) .. (evisFin and (L", average " .. F1(evisFin.avgCp) .. L" points") or "")) or nil,
    diff = measured and (best.evisRate * evisCast5 - nowR.evis * EvisCast(p.evisDamage)) or nil,
    from = (L"%s%d (from level %d): %s–%s + %d per point + 4%% AP per point; %s; × %s (Coup de Grace, Aggression). Energy: %d − %s refunded (Relentless Strikes)"):format(
      WH, er[2], er[1], F1(er[3]), F1(er[4]), er[5], evisFrom, F1(evisBonus), c.evisCost, F1(5 * perPoint)) }
  rows[#rows + 1] = { name = "Sinister Strike",
    plan = (L"%s, for combo points"):format(PerMin(best.ssRate)),
    measured = measured and PerMin(nowR.ss) or nil,
    diff = measured and ((best.ssRate - nowR.ss) * ssCast) or nil,
    from = (L"%s%d (from level %d, +%d); in the model +%d (%s). %d energy; one strike gives %s combo points (%d%% land%s). %s damage per cast"):format(
      WH, ssRank[2], ssRank[1], ssRank[3], Round(p.ssBonus), measured and (L"calibrated from your fights") or (L"default value"),
      c.ssCost, F1(cpPerSS), Round(landed * 100), c.sealFate > 0 and (", Seal Fate " .. Round(c.sealFate * 100) .. L"% after a crit") or "",
      F1(ssCast)) }
  if shank then
    rows[#rows + 1] = { name = "Shank",
      plan = (L"%s, on cooldown, under 80 energy"):format(PerMin(shank.rate)),
      measured = measured and PerMin(nowR.shank) or nil,
      diff = measured and ((shank.rate - nowR.shank) * shank.cast) or nil,
      from = shank.from .. (L". %s damage per cast, and %s energy a second for the rest"):format(F1(shank.cast), F1(shank.net)) }
  end

  -- cooldowns: what one use is worth (not in the DPS above: they depend on how often you get to use them)
  local cooldowns = {}
  local perEnergy = (ss5 * ssCast + evisCast5) / en5
  local fights = measured and math.max(1, combat.fights) or nil
  local casts = combat and combat.casts or {}
  if Talent(ctx, "Blade Flurry") then
    local gain = 15 * 0.20 * White(best.swing) - R.FLURRY.cost * perEnergy
    cooldowns[#cooldowns + 1] = { name = "Blade Flurry", value = gain,
      plan = (L"at the start of the fight, if ready: +%d damage on one target"):format(Round(gain)),
      measured = fights and (F1((casts["Blade Flurry"] or 0) / fights) .. L" per fight") or nil,
      from = (L"%s%d: +20%% attack speed for your white hits for 15 s (%s DPS), minus %d energy (%s damage per energy); 2 min cooldown. On several targets the second one is hit too: worth more then"):format(
        WH, R.FLURRY.id, F1(White(best.swing)), R.FLURRY.cost, F1(perEnergy)) }
  end
  if Talent(ctx, "Adrenaline Rush") then
    local gain = 15 * R.ENERGY * perEnergy
    cooldowns[#cooldowns + 1] = { name = "Adrenaline Rush", value = gain,
      plan = (L"if ready and you are under 50 energy: +%d damage"):format(Round(gain)),
      measured = fights and (F1((casts["Adrenaline Rush"] or 0) / fights) .. L" per fight") or nil,
      from = (L"%s%d: +%d energy over 15 s, %s damage per energy (Sinister Strike and 5-point Eviscerate); 5 min cooldown"):format(
        WH, R.RUSH.id, 15 * R.ENERGY, F1(perEnergy)) }
  end

  -- the order to press things in (the WoWSims Forever default list for this build)
  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if Talent(ctx, "Blade Flurry") then P("Blade Flurry", L"at the start of the fight, if ready") end
  if Talent(ctx, "Adrenaline Rush") then P("Adrenaline Rush", L"if ready, Slice and Dice is up, and you are under 50 energy") end
  if shank then P("Shank", (L"if ready and you are under 80 energy (so the +%d energy is not lost at the 100 cap)"):format(shank.gain)) end
  if sl and best.k > 0 then P("Slice and Dice", (L"as soon as it runs out, at %d points"):format(best.k)) end
  P("Eviscerate", L"at 5 combo points")
  P("Sinister Strike", L"otherwise: builds combo points")

  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (target switching, running and short fights are in it), the suggested one is the model's best order on one target, from behind."
  notes[#notes + 1] = (L"Energy: %d a second%s; the calculation counts the energy of a missed or avoided Sinister Strike as lost. The cooldowns are not in the DPS above."):format(
    R.ENERGY, shank and (L", with Shank " .. F1(R.ENERGY + shank.net)) or "")
  if sl then
    local list = {}
    for k = 1, 5 do list[#list + 1] = (L"at %d points %s"):format(k, F1(options[k])) end
    notes[#notes + 1] = (L"Slice and Dice: without it %s DPS, %s. %s"):format(F1(noSnd.dps), table.concat(list, ", "),
      best.k > 0 and (L"The best is %d points."):format(best.k)
      or (L"Not worth it now: the +%d%% attack speed gives less damage than its energy would with Sinister Strike and Eviscerate%s."):format(
        sl[3], T and (L" (your average fight: " .. Round(T) .. L" s)") or ""))
  end
  if not sh.oh and level >= 24 then notes[#notes + 1] = L"Shank needs a weapon in the off hand." end
  notes[#notes + 1] = L"Order: the WoWSims Forever default rogue list (" .. R.SIM_APL .. ")."

  local parts = {}
  if sl and best.k > 0 then parts[#parts + 1] = (L"Slice and Dice at %d points"):format(best.k) end
  parts[#parts + 1] = L"Eviscerate at 5 points"
  if shank then parts[#parts + 1] = L"Shank on cooldown" end
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(best.dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  -- pro tips: what to watch and what pays (the numbers above, the WoWSims list)
  local tips = {}
  if sl and best.k > 0 then
    tips[#tips + 1] = { title = best.k == 1 and L"Slice and Dice at 1 point" or (L"Slice and Dice at %d points"):format(best.k),
      text = (L"The best for your level in the model: %s DPS with it, %s without. Renew it as soon as it runs out."):format(F1(options[best.k]), F1(noSnd.dps)) }
  end
  if shank then
    tips[#tips + 1] = { title = L"Shank under 80 energy",
      text = (L"Shank brings %d energy: the WoWSims list uses it only under 80 energy, so none of it is lost at the 100 cap."):format(shank.gain) }
  elseif not sh.oh and level >= 24 then
    tips[#tips + 1] = { level = "warn", title = L"An off-hand weapon", text = L"Shank needs a weapon in the off hand." }
  end
  if Talent(ctx, "Adrenaline Rush") then
    tips[#tips + 1] = { title = L"Adrenaline Rush under 50 energy",
      text = (L"+%d energy over 15 s (%s%d): the WoWSims list uses it with Slice and Dice up and under 50 energy."):format(15 * R.ENERGY, WH, R.RUSH.id) }
  end

  return { spec = "Combat", dps = best.dps, now = now, fightSecs = T, priority = priority, tips = tips, rows = rows,
    cooldowns = cooldowns, notes = notes, summary = summary, plan = best, options = options, white = White(baseSwing), ssCast = ssCast, evisCast = evisCast5, cpPerSS = cpPerSS, energy5 = en5, other = other, perEnergy = perEnergy, evis5 = evis5,
    shank = shank, haste = haste }
end

---------------------------------------------------------------------------
-- Rogue, Assassination (WA-007a) and Subtlety (WA-007c)
---------------------------------------------------------------------------
-- Wowhead Forever spell data (nether.wowhead.com/forever/tooltip/spell/<id>, read 2026-11-29); the
-- formulas from WoWSims Forever d5144855 sim/rogue (the file named on each line).
-- Backstab: { level, id, flat }; 60 energy, from behind, a dagger in the main hand, 1 combo point;
-- (flat + the normalized weapon damage) × 150% (backstab.go). Rank 9 (25300) is a book.
R.BACKSTAB = { { 4, 53, 10 }, { 12, 2589, 20 }, { 20, 2590, 32 }, { 28, 2591, 46 }, { 36, 8721, 60 },
  { 44, 11279, 90 }, { 52, 11280, 110 }, { 60, 11281, 140 } }
R.BACKSTAB_COST, R.BACKSTAB_PCT = 60, 1.5
-- Mutilate (talent, a dagger in both hands): { level, id, flat per hand }; 60 energy, 2 combo points;
-- each hand (flat + its normalized weapon damage, the off hand's weapon part × 0.5) × 90%, × 1.2 on a
-- target with Deadly or Wound Poison (mutilate.go; the off hand's half: sim/core/attack.go).
-- hotfix of December 2026: 100% weapon damage (was 90%), +50% on a poisoned target (was 20%)
R.MUTILATE = { { 40, 399956, 44 }, { 50, 1241582, 63 }, { 60, 1241584, 88 } }
R.MUTILATE_COST, R.MUTILATE_PCT, R.MUTILATE_POISON = 60, 1.0, 0.5
-- Hemorrhage (talent): 35 energy, 1 combo point, 100% normalized weapon damage (145% with a dagger);
-- the target takes more Rupture and Garrote damage for 15 s (hemorrhage.go).
-- (hotfix of December 2026: 145% / 210% weapon damage, bleeds +40%)
R.HEMO = { id = 16511, cost = 35, pct = 1.45, dagger = 2.1, bleed = 0.40 }
-- Ghostly Strike (talent): 40 energy, 20 s cooldown, 1 combo point, 125% normalized weapon damage
-- (180% with a dagger in the main hand) (ghostly_strike.go).
R.GHOSTLY = { id = 14278, cost = 40, cd = 20, pct = 1.25, dagger = 1.8 }
-- Rupture: { level, id, per tick, per point per tick }; 25 energy; 3 + points ticks of 2 s, each
-- + 1% of attack power per point, at most 3% (rupture.go).
-- hotfix of December 2026: +18% (the current Wowhead Forever tooltips)
R.RUPTURE = { { 20, 1943, 6.00, 1.39 }, { 28, 8639, 8.00, 2.10 }, { 36, 8640, 13.00, 2.80 }, { 44, 11273, 19.00, 3.49 },
  { 52, 11274, 26.00, 4.89 }, { 60, 11275, 41.00, 5.58 } }
R.RUPTURE_COST = 25
-- Death Mark (talent; ranks 2–4 from the trainer): { level, id, cap, cap per point }; 25 energy, 10 s
-- cooldown; it stores 12% per point of your physical damage for 6 s (Rupture and Garrote at twice
-- the rate) and deals it then, at most (cap + per point × points + 4% AP × points) × (1 + crit);
-- Coup de Grace raises the storage and the cap (death_mark.go).
R.DEATHMARK = { { 40, 1316709, 63, 102 }, { 48, 1325756, 98, 158 }, { 56, 1325757, 138, 217 }, { 60, 1325758, 156, 245 } }
R.DM_COST, R.DM_CD, R.DM_STORE, R.DM_AP, R.DM_WINDOW = 25, 10, 0.12, 0.04, 6
R.DM_CAP = 1.5 -- hotfix of December 2026: the stored damage's cap +50%
-- Cold Blood (talent): the next Sinister Strike, Backstab, Ambush, Eviscerate or Mutilate crits; 3 min.
R.COLDBLOOD = { id = 14177, cd = 180 }
-- the abilities these rotations count themselves (the class model has them among the other sources)
R.ROGUE_COUNTED = { "Backstab", "Mutilate", "Hemorrhage", "Ghostly Strike", "Rupture", "Death Mark", "Shank" }

local function Dagger(w) return w and w.sub == 15 or false end

local function RogueRotation(ctx, tab)
  local M = WA.Model
  local p, sh, level = ctx.params, ctx.sheet, ctx.level or 0
  if not (p and sh and p.cycle) then return nil, L"the model gave no numbers" end
  if not sh.mh then return nil, L"no weapon in your main hand" end
  local tal = ctx.input and ctx.input.talents or {}
  local c, combat = p.cycle, ctx.combat
  local notes = {}

  -- outcomes, as the model counts them (Model.lua M.Dps)
  local crit = math.min(sh.crit, 100) / 100
  local landed = math.max(0, 1 - math.max(0, p.yellowMissBase - sh.hit) / 100 - (p.dodge + p.parry) / 100)
  local leth = 1 + (p.lethality or 0) / 100
  local pp, ruth = c.refund / 5, c.ruthless
  local function CritOf(extra) return math.min(1, crit + (extra or 0) / 100) end
  local function Weapon(w) return M.InstantWeaponDamage(w, sh.ap) end
  local function Dps(swing, ss, evis, evisDmg)
    local q = Copy(p)
    q.cycle, q.swingRate, q.ssPerSec, q.evisPerSec = nil, swing, ss, evis
    q.evisDamage, q.otherDps = evisDmg or p.evisDamage, 0
    return M.Dps(sh, q)
  end
  local function White(swing) return Dps(swing, 0, 0) end
  local function EvisCast(d) return Dps(0, 0, 1, d) end
  local function PerMin(x) return F1(x * 60) .. L"/min" end

  -- your fights (the model's level-weighted report, WA-004)
  local secs = combat and combat.seconds or 0
  local measured = secs > 0
  local T = measured and secs / math.max(1, combat.fights) or nil
  local casts = combat and combat.casts or {}
  local function Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
    return nil
  end
  local function Uptime(name)
    for _, a in ipairs(combat and combat.auras or {}) do if a.name == name then return a.uptimePct / 100 end end
    return 0
  end
  local poisoned = false
  for _, a in ipairs(combat and combat.abilities or {}) do
    if a.name:find("^Deadly Poison") or a.name:find("^Wound Poison") then poisoned = true end
  end

  -- the builders this character has: { name, id, cost, cp (combo points a cast), cast (damage), from }
  local opp = Talent(ctx, "Opportunity")
  local oppM = 1 + (opp and opp.vals[1] or 0) / 100
  local oppText = opp and (" × " .. F1(oppM) .. L(" (Opportunity rank %s)"):format(opp.rank)) or ""
  local pw = Talent(ctx, "Puncturing Wounds")
  local builders = {}
  local ssRank = Rank(R.SINISTER, level)
  local ss = { name = "Sinister Strike", id = ssRank[2], cost = c.ssCost, cp = landed * (1 + crit * c.sealFate), cast = Dps(0, 1, 0) }
  ss.from = (L"%s%d (from level %d, +%d); in the model +%d (%s). %d energy; one strike gives %s combo points (%d%% land%s). %s damage per cast"):format(
    WH, ssRank[2], ssRank[1], ssRank[3], Round(p.ssBonus), measured and (L"calibrated from your fights") or (L"default value"),
    ss.cost, F1(ss.cp), Round(landed * 100), c.sealFate > 0 and (", Seal Fate " .. Round(c.sealFate * 100) .. L"% after a crit") or "",
    F1(ss.cast))
  builders[#builders + 1] = ss
  local bs
  local bsr = Dagger(sh.mh) and Rank(R.BACKSTAB, level)
  if bsr then
    local bc = CritOf(pw and pw.vals[1])
    local extra = pw and (pw.vals[3] or 0) / 100 or 0
    bs = { name = "Backstab", id = bsr[2], cost = R.BACKSTAB_COST, cp = landed * (1 + extra + bc * c.sealFate),
      cast = landed * (bsr[3] + Weapon(sh.mh)) * R.BACKSTAB_PCT * oppM * (1 + bc * leth) }
    bs.from = (L"%s%d (from level %d): (%d + the normalized weapon damage) × 150%%%s; %d energy, from behind, a dagger in the main hand; %d%% crit%s. %s combo points, %s damage per cast"):format(
      WH, bsr[2], bsr[1], bsr[3], oppText, R.BACKSTAB_COST, Round(bc * 100),
      pw and (L" (Puncturing Wounds rank %s: +%d%% crit, %d%% chance of one more point)"):format(pw.rank, pw.vals[1] or 0, pw.vals[3] or 0) or "",
      F1(bs.cp), F1(bs.cast))
    builders[#builders + 1] = bs
  end
  local mut
  local mr = Talent(ctx, "Mutilate") and Dagger(sh.mh) and Dagger(sh.oh) and Rank(R.MUTILATE, level)
  if mr then
    local mc = CritOf(pw and pw.vals[2])
    local ohW = 0.5 * Weapon(sh.oh) * (1 + (tal.dualWield or 0) / 100)
    local pm = poisoned and (1 + R.MUTILATE_POISON) or 1
    mut = { name = "Mutilate", id = mr[2], cost = R.MUTILATE_COST, cp = landed * (2 + 2 * mc * c.sealFate),
      cast = landed * ((mr[3] + Weapon(sh.mh)) + (mr[3] + ohW)) * R.MUTILATE_PCT * pm * oppM * (1 + mc * leth) }
    mut.from = (L"%s%d (from level %d): both hands (%d + the normalized weapon damage; the off hand's weapon part × 0.5) × 90%%%s%s; %d energy, a dagger in both hands; %d%% crit. %s combo points, %s damage per cast"):format(
      WH, mr[2], mr[1], mr[3],
      poisoned and L" × 1.2 (Deadly or Wound Poison in your fights)" or L" (× 1.2 on a poisoned target: no Deadly or Wound Poison in your fights)",
      oppText, R.MUTILATE_COST, Round(mc * 100), F1(mut.cp), F1(mut.cast))
    builders[#builders + 1] = mut
  end
  local hemo
  if Talent(ctx, "Hemorrhage") then
    local pct = Dagger(sh.mh) and R.HEMO.dagger or R.HEMO.pct
    hemo = { name = "Hemorrhage", id = R.HEMO.id, cost = R.HEMO.cost, cp = landed * (1 + crit * c.sealFate),
      cast = landed * Weapon(sh.mh) * pct * (1 + crit * leth) }
    hemo.from = (L"%s%d: %d%% of the normalized weapon damage (%s); %d energy; Rupture and Garrote +15%% on the target. %s combo points, %s damage per cast"):format(
      WH, R.HEMO.id, Round(pct * 100), Dagger(sh.mh) and L"a dagger" or L"not a dagger", R.HEMO.cost, F1(hemo.cp), F1(hemo.cast))
    builders[#builders + 1] = hemo
  end
  local ghostly
  if Talent(ctx, "Ghostly Strike") then
    local pct = Dagger(sh.mh) and R.GHOSTLY.dagger or R.GHOSTLY.pct
    ghostly = { name = "Ghostly Strike", id = R.GHOSTLY.id, cost = R.GHOSTLY.cost, cp = landed * (1 + crit * c.sealFate),
      cast = landed * Weapon(sh.mh) * pct * (1 + crit * leth) }
    ghostly.from = (L"%s%d: %d%% of the normalized weapon damage (%s); %d energy, %d s cooldown, 1 combo point. %s damage per cast; the Garrote or Ambush it allows is not in it"):format(
      WH, R.GHOSTLY.id, Round(pct * 100), Dagger(sh.mh) and L"a dagger" or L"not a dagger", R.GHOSTLY.cost, R.GHOSTLY.cd, F1(ghostly.cast))
  end

  -- Shank: with a weapon in the off hand, from level 24 (as for Combat); Boot Knife: combo points
  local shank
  local sr = sh.oh and Rank(R.SHANK, level)
  if sr then
    local gain, cd = sr[3], R.SHANK_CD
    local fos = Talent(ctx, "Flash of Steel")
    if fos then gain, cd = gain + (fos.vals[1] or 0), cd - (fos.vals[2] or 0) end
    local boot = Talent(ctx, "Boot Knife")
    local w = sh.oh
    local hit = ((w.min + w.max) / 2 + (sh.ap / 14) * w.speed) * 0.5 * (1 + (tal.dualWield or 0) / 100) * 0.5
    -- hotfix of December 2026: when Boot Knife triggers, the next finishing move costs 10 less
    local refund = boot and (boot.vals[1] or 0) / 100 * R.BOOT_REFUND or 0
    shank = { id = sr[2], gain = gain, cd = cd, rate = 1 / cd, net = (gain + refund - R.SHANK_COST) / cd, cast = hit * (1 + crit),
      cp = boot and (boot.vals[1] or 0) / 100 * (boot.vals[2] or 2) or 0 }
    shank.from = (L"%s%d: costs %d energy, gives %d energy, %s s cooldown%s; 50%% of the off-hand weapon's damage (off hand: × 0.5%s), cannot be avoided, crit only"):format(
      WH, sr[2], R.SHANK_COST, gain, F1(cd), fos and L(" (Flash of Steel rank %s)"):format(fos.rank) or "",
      (tal.dualWield or 0) > 0 and (", Dual Wield Specialization +" .. tal.dualWield .. "%") or "")
      .. (boot and (L"; Boot Knife rank %s: %s combo points a Shank"):format(boot.rank, F1(shank.cp)) or "")
  end

  -- finishers
  local er = Rank(R.EVISCERATE, level)
  local evisBonus = 1 + ((tal.coup or 0) + (tal.aggression or 0)) / 100
  local function EvisFormula(k) return ((er[3] + er[4]) / 2 + er[5] * k + R.EVIS_AP * k * sh.ap) * evisBonus end
  local evisFin
  for _, f in ipairs(combat and combat.finishers or {}) do if f.name == "Eviscerate" then evisFin = f end end
  local function EvisAt(k)
    if evisFin and evisFin.avgCp > 0 and p.evisDamage > 0 then return p.evisDamage * EvisFormula(k) / EvisFormula(evisFin.avgCp) end
    return EvisFormula(k)
  end
  local dmTal = Talent(ctx, "Death Mark")
  local dmr = dmTal and Rank(R.DEATHMARK, level)
  local evisOk = not dmTal                -- the WoWSims list casts no Eviscerate with the Death Mark talent
  local sl = Rank(R.SLICE, level)
  local haste = sl and sl[3] / 100 or 0
  local imp = Talent(ctx, "Improved Slice and Dice")
  local impPct = imp and (imp.vals[1] or 0) or 0
  local rr = Rank(R.RUPTURE, level)
  local splat = Talent(ctx, "Blood Splatter")
  local serr = Talent(ctx, "Serrated Blades")
  local splatS = splat and (splat.vals[1] or 0) or 0
  -- Rupture in the WoWSims list: with Blood Splatter or Hemorrhage, and not with Flawless Execution
  local ruptOk = (rr and (splat or hemo) and not Talent(ctx, "Flawless Execution")) and true or false
  local function RuptCast(k, B)
    local ticks = 3 + k + splatS / 2
    local per = rr[3] + rr[4] * k + sh.ap * math.min(0.03, 0.01 * k)
    return landed * ticks * per * (1 + (serr and serr.vals[2] or 0) / 100) * ((hemo and B == hemo) and (1 + R.HEMO.bleed) or 1)
  end
  local cdg = dmTal and Talent(ctx, "Coup de Grace")
  local coupDM = 1 + (cdg and (cdg.vals[2] or 0) or 0) / 100
  local function DmCap(k) return (dmr[3] + dmr[4] * k + R.DM_AP * k * sh.ap) * (1 + math.min(sh.crit, 100) / 100) * coupDM * R.DM_CAP end
  -- a finisher cast at "th or more" points (the WoWSims list): its points and the builds before it
  local function Fin(th, B)
    if th >= 5 then return 5, math.max(0, 5 - ruth) / B.cp end
    local n = math.ceil(math.max(0, th - ruth) / B.cp - 1e-9)
    return math.min(5, n * B.cp + ruth), n
  end

  local uNow = measured and Uptime("Slice and Dice") or 0
  local baseSwing = p.swingRate / (1 + haste * uNow)
  local mixW = measured and secs / (secs + 120) or 0
  local counted = 0
  for _, name in ipairs(R.ROGUE_COUNTED) do local a = Ab(name) if a then counted = counted + a.dmg end end
  local other = math.max(0, p.otherDps - mixW * counted / math.max(1, secs))

  -- one plan: builder B, Slice and Dice at kS points (0: none), Rupture and Ghostly Strike on or off;
  -- Death Mark on cooldown when you have it. The energy a second pays for everything.
  local function Plan(B, kS, useR, useG)
    local E = R.ENERGY + (shank and shank.net or 0)
    local pl = { B = B, k = kS, u = 0, dur = 0, sndRate = 0, r = 0, d = 0, e = 0, g = useG and 1 / R.GHOSTLY.cd or 0 }
    local fin = {}
    if kS > 0 then
      local dur = (R.SND_BASE + R.SND_POINT * kS) * (1 + impPct / 100)
      local open = kS / B.cp
      local tOpen = math.max(open, (open * B.cost + R.SND_COST - R.ENERGY_MAX) / E)
      local u = T and math.max(0, (T - tOpen) / T) or 1
      pl.u, pl.dur, pl.tOpen, pl.sndRate = u, dur, tOpen, u / dur
      fin[#fin + 1] = { key = "sndRate", k = kS, n = math.max(0, kS - ruth) / B.cp, cost = R.SND_COST }
    end
    if rr then
      pl.kR = Fin(3, B)
      pl.ruptCast, pl.rdur = RuptCast(pl.kR, B), 6 + 2 * pl.kR + splatS
    end
    if useR then
      local _, n = Fin(3, B)
      pl.r = 1 / pl.rdur
      fin[#fin + 1] = { key = "r", k = pl.kR, n = n, cost = R.RUPTURE_COST }
    end
    if dmr then
      local kD, n = Fin(4, B)
      pl.kD, pl.d = kD, 1 / R.DM_CD
      fin[#fin + 1] = { key = "d", k = kD, n = n, cost = R.DM_COST }
    end
    -- combo points that cost no build: Ghostly Strike's and Boot Knife's
    local xcp = (pl.g * (ghostly and ghostly.cp or 0) + (shank and shank.rate * shank.cp or 0)) / B.cp
    local spendF, buildF = 0, 0
    for _, f in ipairs(fin) do
      spendF = spendF + pl[f.key] * (f.n * B.cost + f.cost - f.k * pp)
      buildF = buildF + pl[f.key] * f.n
    end
    local left = E - pl.g * R.GHOSTLY.cost - spendF + xcp * B.cost
    if left < 0 and spendF > 0 then
      -- not enough energy for every finisher on time: all of them a bit later
      local scale = math.max(0, 1 + left / spendF)
      for _, f in ipairs(fin) do pl[f.key] = pl[f.key] * scale end
      pl.u, buildF, left = pl.u * scale, buildF * scale, 0
    end
    left = math.max(0, left)
    local builds = buildF - xcp
    if evisOk then
      local kE, n = Fin(B == mut and 3 or 5, B)
      pl.kE = kE
      pl.e = left / math.max(1, n * B.cost + c.evisCost - kE * pp)
      builds = builds + pl.e * n
    else
      builds = builds + left / B.cost
    end
    pl.b = math.max(0, builds)
    pl.swing = baseSwing * (1 + haste * pl.u)
    pl.evisCast = pl.kE and EvisCast(EvisAt(pl.kE)) or 0
    local parts = White(pl.swing) + pl.b * B.cast + pl.g * (ghostly and ghostly.cast or 0) + pl.e * pl.evisCast
      + (shank and shank.rate * shank.cast or 0)
    local rd = pl.r * (pl.ruptCast or 0)
    if dmr then
      pl.dmCap = DmCap(pl.kD)
      pl.dmStored = R.DM_STORE * pl.kD * coupDM * R.DM_WINDOW * (parts + 2 * rd)
      pl.dmPay = math.min(pl.dmCap, pl.dmStored)
    else
      pl.dmPay = 0
    end
    pl.dps = other + parts + rd + pl.d * pl.dmPay
    return pl
  end

  -- the builders the WoWSims list would use: Mutilate when you have it; otherwise Hemorrhage (or
  -- Sinister Strike), or Backstab (the list's "Use Backstab" switch): the model takes the better
  local cands = mut and { mut } or { hemo or ss, bs }
  local best, byBuilder = nil, {}
  for _, B in ipairs(cands) do
    local bb
    for kS = 0, sl and 5 or 0 do
      for _, useR in ipairs(ruptOk and { true, false } or { false }) do
        for _, useG in ipairs(ghostly and { true, false } or { false }) do
          local pl = Plan(B, kS, useR, useG)
          if not bb or pl.dps > bb.dps + 0.01 then bb = pl end
        end
      end
    end
    byBuilder[#byBuilder + 1] = bb
    if not best or bb.dps > best.dps + 0.01 then best = bb end
  end
  local B = best.B
  local useR, useG = best.r > 0, best.g > 0
  local options = {}
  for kS = 0, sl and 5 or 0 do options[kS] = Plan(B, kS, useR, useG).dps end
  local noSnd = Plan(B, 0, useR, useG)

  -- your fights at the same model
  local now, nowR
  if measured then
    local function N(name) local a = Ab(name) return (a and a.n or 0) / secs end
    nowR = { swing = p.swingRate, evis = N("Eviscerate"), shank = N("Shank"), g = N("Ghostly Strike"),
      r = (casts["Rupture"] or 0) / secs, d = (casts["Death Mark"] or 0) / secs, b = {} }
    for _, x in ipairs(builders) do
      local rate = N(x.name)
      if x == mut then rate = (casts["Mutilate"] or 0) > 0 and casts["Mutilate"] / secs or rate / 2 end
      nowR.b[x.name] = rate
    end
    now = other + White(nowR.swing) + nowR.evis * EvisCast(p.evisDamage) + nowR.g * (ghostly and ghostly.cast or 0)
      + nowR.r * (best.ruptCast or 0) + nowR.d * best.dmPay + nowR.shank * (shank and shank.cast or 0)
    for _, x in ipairs(builders) do now = now + nowR.b[x.name] * x.cast end
  end

  -- per ability: suggested, measured, the DPS between them (the parts add up to the whole gap)
  local rows = {}
  local sndFin
  for _, f in ipairs(combat and combat.finishers or {}) do if f.name == "Slice and Dice" then sndFin = f end end
  if sl then
    rows[#rows + 1] = { name = "Slice and Dice",
      plan = best.k > 0 and (L"at %d points, as soon as it runs out: %s s, up %d%%"):format(best.k, F1(best.dur), Round(best.u * 100)) or (L"not worth it"),
      measured = measured and (L"up %d%%%s"):format(Round(uNow * 100), sndFin and (L", average " .. F1(sndFin.avgCp) .. L" points") or "") or nil,
      diff = measured and (White(best.swing) - White(nowR.swing)) or nil,
      from = (L"%s%d: +%d%% melee attack speed, %d energy, %d + %d s per point%s. With the suggestion your white hits give %s DPS, without Slice and Dice %s"):format(
        WH, sl[2], sl[3], R.SND_COST, R.SND_BASE, R.SND_POINT,
        imp and (", × " .. F1(1 + impPct / 100) .. L(" (Improved Slice and Dice rank %s)"):format(imp.rank)) or "",
        F1(White(best.swing)), F1(White(baseSwing))) }
  end
  if evisOk or (measured and nowR.evis > 0) then
    rows[#rows + 1] = { name = "Eviscerate",
      plan = evisOk and (L"%s, at %s points (%d per hit)"):format(PerMin(best.e), F1(best.kE), Round(EvisAt(best.kE))) or L"not in the list with Death Mark",
      measured = measured and (PerMin(nowR.evis) .. (evisFin and (L", average " .. F1(evisFin.avgCp) .. L" points") or "")) or nil,
      diff = measured and (best.e * best.evisCast - nowR.evis * EvisCast(p.evisDamage)) or nil,
      from = (L"%s%d (from level %d): %s–%s + %d per point + 4%% AP per point; × %s (Coup de Grace, Aggression). Energy: %d − %s refunded (Relentless Strikes)"):format(
        WH, er[2], er[1], F1(er[3]), F1(er[4]), er[5], F1(evisBonus), c.evisCost, F1(5 * pp)) }
  end
  for _, x in ipairs(builders) do
    local planRate = (x == B) and best.b or 0
    if x == B or (measured and nowR.b[x.name] > 0) then
      rows[#rows + 1] = { name = x.name,
        plan = x == B and (L"%s, for combo points"):format(PerMin(planRate)) or L"not suggested",
        measured = measured and PerMin(nowR.b[x.name]) or nil,
        diff = measured and ((planRate - nowR.b[x.name]) * x.cast) or nil, from = x.from }
    end
  end
  if ghostly then
    rows[#rows + 1] = { name = "Ghostly Strike",
      plan = useG and (L"%s, on cooldown, under 5 points"):format(PerMin(best.g)) or L"not worth it",
      measured = measured and PerMin(nowR.g) or nil,
      diff = measured and ((best.g - nowR.g) * ghostly.cast) or nil, from = ghostly.from }
  end
  if rr and (ruptOk or (measured and nowR.r > 0)) then
    rows[#rows + 1] = { name = "Rupture",
      plan = useR and (L"%s, at %s points, when it is not on the target (%s s, %d damage)"):format(PerMin(best.r), F1(best.kR), F1(best.rdur), Round(best.ruptCast))
        or (ruptOk and L"not worth it" or L"not in the WoWSims list for your talents"),
      measured = measured and PerMin(nowR.r) or nil,
      diff = measured and ((best.r - nowR.r) * best.ruptCast) or nil,
      from = (L"%s%d (from level %d): %s + %s per point a tick, + 1%% AP per point (at most 3%%), 3 + points ticks of 2 s%s%s%s; %d energy"):format(
        WH, rr[2], rr[1], F1(rr[3]), F1(rr[4]),
        splat and (L"; Blood Splatter +%d s"):format(splatS) or "",
        serr and (L"; Serrated Blades +%d%%"):format(serr.vals[2] or 0) or "",
        (hemo and B == hemo) and (L"; Hemorrhage +%d%%"):format(Round(R.HEMO.bleed * 100)) or "", R.RUPTURE_COST) }
  end
  if dmr then
    rows[#rows + 1] = { name = "Death Mark",
      plan = (L"%s, at %s points, when ready: %d damage%s"):format(PerMin(best.d), F1(best.kD), Round(best.dmPay), best.dmPay >= best.dmCap - 1e-6 and L" (at the cap)" or ""),
      measured = measured and PerMin(nowR.d) or nil,
      diff = measured and ((best.d - nowR.d) * best.dmPay) or nil,
      from = (L"%s%d (from level %d): stores 12%% per point (× %s Coup de Grace) of your physical damage for 6 s, Rupture at twice the rate: %d; at most (%d + %d per point + 4%% AP per point) × (1 + %s%% crit) = %d; %d energy, %d s cooldown"):format(
        WH, dmr[2], dmr[1], F1(coupDM), Round(best.dmStored), dmr[3], dmr[4], F1(math.min(sh.crit, 100)), Round(best.dmCap), R.DM_COST, R.DM_CD) }
  end
  if shank then
    rows[#rows + 1] = { name = "Shank",
      plan = (L"%s, on cooldown, under 80 energy"):format(PerMin(shank.rate)),
      measured = measured and PerMin(nowR.shank) or nil,
      diff = measured and ((shank.rate - nowR.shank) * shank.cast) or nil,
      from = shank.from .. (L". %s damage per cast, and %s energy a second for the rest"):format(F1(shank.cast), F1(shank.net)) }
  end

  -- cooldowns: what one use is worth (not in the DPS above)
  local cooldowns = {}
  local fights = measured and math.max(1, combat.fights) or nil
  if Talent(ctx, "Cold Blood") and evisOk then
    local gain = EvisAt(best.kE) * landed * (1 - crit)
    cooldowns[#cooldowns + 1] = { name = "Cold Blood", value = gain,
      plan = (L"right before an Eviscerate at %s points: +%d damage"):format(F1(best.kE), Round(gain)),
      measured = fights and (F1((casts["Cold Blood"] or 0) / fights) .. L" per fight") or nil,
      from = (L"%s%d: the next Eviscerate surely crits (now %d%%): %d more damage; 3 min cooldown"):format(
        WH, R.COLDBLOOD.id, Round(crit * 100), Round(gain)) }
  end

  -- the order to press things in (the WoWSims Forever default rogue list)
  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if shank then
    P("Shank", shank.cp > 0 and L"if ready, under 80 energy and at most 3 points"
      or (L"if ready and you are under 80 energy (so the +%d energy is not lost at the 100 cap)"):format(shank.gain))
  end
  if dmr then P("Death Mark", L"at 4 or more points, when ready") end
  if useR then P("Rupture", L"at 3 or more points, when it is not on the target") end
  if sl and best.k > 0 then P("Slice and Dice", (L"as soon as it runs out, at %d points"):format(best.k)) end
  if Talent(ctx, "Cold Blood") and evisOk then
    P("Cold Blood", B == mut and L"at 4 or more points, right before Eviscerate" or L"at 5 points, right before Eviscerate")
  end
  if evisOk then P("Eviscerate", B == mut and L"at 3 or more points" or L"at 5 combo points") end
  if useG then P("Ghostly Strike", L"if ready, under 5 points") end
  P(B.name, L"otherwise: builds combo points")

  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (target switching, running and short fights are in it), the suggested one is the model's best order on one target, from behind."
  notes[#notes + 1] = (L"Energy: %d a second%s; the calculation counts the energy of a missed or avoided strike as lost. The cooldowns are not in the DPS above."):format(
    R.ENERGY, shank and (L", with Shank " .. F1(R.ENERGY + shank.net)) or "")
  if #byBuilder > 1 then
    local list = {}
    for _, x in ipairs(byBuilder) do list[#list + 1] = x.B.name .. " " .. F1(x.dps) end
    notes[#notes + 1] = (L"Builder: %s DPS; the best is %s."):format(table.concat(list, ", "), B.name)
  end
  if sl then
    local list = {}
    for k = 1, 5 do list[#list + 1] = (L"at %d points %s"):format(k, F1(options[k])) end
    notes[#notes + 1] = (L"Slice and Dice: without it %s DPS, %s. %s"):format(F1(noSnd.dps), table.concat(list, ", "),
      best.k > 0 and (L"The best is %d points."):format(best.k)
      or (L"Not worth it now: the +%d%% attack speed gives less damage than its energy would with %s%s."):format(
        sl[3], B.name, T and (L" (your average fight: " .. Round(T) .. L" s)") or ""))
  end
  if ruptOk then
    notes[#notes + 1] = (L"Rupture: with it %s DPS, without it %s; every tick counts, as if the target lived through it."):format(
      F1(Plan(B, best.k, true, useG).dps), F1(Plan(B, best.k, false, useG).dps))
  end
  if dmTal and not dmr then notes[#notes + 1] = L"Death Mark needs level 40." end
  if dmTal then notes[#notes + 1] = L"With the Death Mark talent the WoWSims list casts no Eviscerate: Death Mark, Rupture and Slice and Dice take the points." end
  if Talent(ctx, "Mutilate") and not mut then notes[#notes + 1] = L"Mutilate needs a dagger in both hands." end
  if bs or mut then notes[#notes + 1] = L"Backstab only from behind the target." end
  if not sh.oh and level >= 24 then notes[#notes + 1] = L"Shank needs a weapon in the off hand." end
  notes[#notes + 1] = L"Not in the DPS above: Vanish with Garrote or Ambush, Expose Armor and Preparation from the WoWSims list; your poisons are in it as measured (other sources)."
  notes[#notes + 1] = L"Order: the WoWSims Forever default rogue list (" .. R.SIM_APL .. ")."

  local parts = { B.name }
  if sl and best.k > 0 then parts[#parts + 1] = (L"Slice and Dice at %d points"):format(best.k) end
  if useR then parts[#parts + 1] = "Rupture" end
  if dmr then parts[#parts + 1] = "Death Mark" end
  if evisOk then parts[#parts + 1] = B == mut and L"Eviscerate at 3+ points" or L"Eviscerate at 5 points" end
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(best.dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  -- pro tips
  local tips = {}
  if Talent(ctx, "Mutilate") and not mut then
    tips[#tips + 1] = { level = "warn", title = L"Two daggers for Mutilate", text = L"Mutilate needs a dagger in both hands." }
  end
  if B == mut and not poisoned then
    tips[#tips + 1] = { level = "warn", title = L"Poison for Mutilate",
      text = (L"Mutilate does %d%% more on a poisoned target: put Deadly or Wound Poison on your weapons (your fights show neither)."):format(Round(R.MUTILATE_POISON * 100)) }
  end
  if B.name == "Backstab" then
    tips[#tips + 1] = { level = "warn", title = L"Stay behind the target", text = L"Backstab only from behind the target." .. (" (%s%d)"):format(WH, R.BACKSTAB[1][2]) }
  end
  if sl and best.k > 0 then
    tips[#tips + 1] = { title = best.k == 1 and L"Slice and Dice at 1 point" or (L"Slice and Dice at %d points"):format(best.k),
      text = (L"The best for your level in the model: %s DPS with it, %s without. Renew it as soon as it runs out."):format(F1(options[best.k]), F1(noSnd.dps)) }
  end
  if ruptOk then
    local with, without = Plan(B, best.k, true, useG).dps, Plan(B, best.k, false, useG).dps
    if with > without + 0.05 then
      tips[#tips + 1] = { title = L"Rupture pays",
        text = (L"+%s DPS with Rupture on the target in the model. It counts every tick, so it pays on a target that lives through it."):format(F1(with - without)) }
    end
  end
  if dmTal then
    tips[#tips + 1] = { level = "warn", title = L"Death Mark: no Eviscerate",
      text = L"With the Death Mark talent the WoWSims list casts no Eviscerate: Death Mark, Rupture and Slice and Dice take the points." }
  end

  return { spec = tab == 1 and "Assassination" or "Subtlety", dps = best.dps, now = now, fightSecs = T,
    priority = priority, tips = tips, rows = rows, cooldowns = cooldowns, notes = notes, summary = summary,
    plan = best, options = options, builder = B.name, builders = byBuilder, white = White(baseSwing),
    other = other, shank = shank, haste = haste, poisoned = poisoned }
end

---------------------------------------------------------------------------
-- Warrior, Arms (WA-008a) and Fury (WA-008b): a rage budget
---------------------------------------------------------------------------
-- Wowhead Forever spell data (nether.wowhead.com/forever/tooltip/spell/<id>, read 2026-11-29); the
-- rules from WoWSims Forever d5144855 sim/warrior (the file named on each line) and sim/core/rage.go.
-- Mortal Strike (talent): { level, id, flat }; 30 rage, 6 s cooldown, normalized weapon damage + flat
-- (talents_arms.go). Bloodthirst (talent): 30 rage, 6 s cooldown, 45% of attack power + flat
-- (talents_fury.go).
R.MORTAL = { { 40, 12294, 85 }, { 48, 21551, 110 }, { 54, 21552, 135 }, { 60, 21553, 160 } }
R.BLOODTHIRST = { { 40, 23881, 30 }, { 48, 23892, 37 }, { 54, 23893, 43 }, { 60, 23894, 48 } }
R.STRIKE_COST, R.STRIKE_CD, R.BT_AP = 30, 6, 0.45
-- Slam: { level, id, flat }; 15 rage, 1.5 s cast, 15 s cooldown, weapon damage (not normalized) + flat (slam.go).
R.SLAM = { { 20, 1240193, 16 }, { 30, 1464, 32 }, { 38, 8820, 43 }, { 46, 11604, 68 }, { 54, 11605, 87 } }
R.SLAM_COST, R.SLAM_CD, R.SLAM_CAST = 15, 15, 1.5
-- Rend: { level, id, damage, seconds }; 10 rage, a tick every 3 s + 2% of attack power a tick
-- (rend.go); Battle or Defensive Stance.
R.REND = { { 4, 772, 15, 9 }, { 10, 6546, 28, 12 }, { 20, 6547, 45, 15 }, { 30, 6548, 66, 18 }, { 40, 11572, 98, 21 },
  { 50, 11573, 126, 21 }, { 60, 11574, 147, 21 } }
R.REND_COST, R.REND_TICK, R.REND_AP = 10, 3, 0.02
-- Overpower: { level, id, flat }; 5 rage, 5 s cooldown, normalized weapon damage + flat, only after the
-- target dodges, cannot be dodged (overpower.go); Battle Stance.
R.OVERPOWER = { { 12, 7384, 5 }, { 28, 7887, 15 }, { 44, 11584, 25 }, { 60, 11585, 35 } }
R.OP_COST, R.OP_CD = 5, 5
-- Execute: { level, id, damage, per extra rage }; 15 rage, a target at 20% health or less, and every
-- rage point above the cost goes into it (execute.go).
R.EXECUTE = { { 24, 5308, 125, 3 }, { 32, 20658, 200, 6 }, { 40, 20660, 325, 9 }, { 48, 20661, 450, 12 },
  { 56, 20662, 600, 15 } }
R.EXEC_COST, R.EXEC_PHASE = 15, 0.2
-- Heroic Strike's ids by the level of Warrior.lua's ranks (WR.HS; the sim's ladder): 15 rage, on the next swing.
R.HEROIC = { [1] = 78, [8] = 284, [16] = 285, [24] = 1608, [32] = 11564, [40] = 11565, [48] = 11566, [56] = 11567, [60] = 25286 }
R.HS_COST = 15
R.WHIRLWIND = { id = 1680, level = 36, cost = 25, cd = 10 }
R.SPEARING = { id = 1310222, cost = 15, cd = 20, pct = 0.75 }
R.BLOODRAGE = { id = 2687, level = 10, rage = 20, cd = 60 }
R.BERSERKER = { id = 18499, level = 30, cd = 30 }
R.RECKLESS = { id = 1329555, cd = 15 }
R.DEATHWISH = { id = 12328, cost = 10, cd = 180 }
R.GCD = 1.5
R.WARRIOR_APL = { arms = SIM .. "ui/specs/warrior/dps/apls/arms.apl.json", fury = SIM .. "ui/specs/warrior/dps/apls/fury.apl.json",
  fury2h = SIM .. "ui/specs/warrior/dps/apls/fury_2h.apl.json" }

local function WarriorRotation(ctx, tab)
  local WR, M = WA.Warrior, WA.Model
  local p, sh, level = ctx.params, ctx.sheet, ctx.level or 0
  if not (WR and p and sh and p.meleeUptime) then return nil, L"the model gave no numbers" end
  if not sh.mh then return nil, L"no weapon in your main hand" end
  local arms = tab == 1
  local mh, oh = sh.mh, sh.oh
  local combat = ctx.combat
  local notes = {}

  -- outcomes, as Warrior.lua counts them (WR.Dps)
  local crit = math.max(0, math.min(sh.crit, 100)) / 100
  local miss = math.max(0, 5 - sh.hit) / 100
  local dodge = math.max(0, p.dodge - (p.expOver or 0) - (sh.exp or 0)) / 100
  local land = math.max(0, 1 - miss - dodge)
  local ohLand = math.max(0, 1 - math.min(1, miss + 0.19 - (p.ohHit or 0) / 100) - dodge)
  local haste = WR.Haste(sh.crit, p)
  local extra = WR.Extra(mh, p)
  local mult = (mh.twoHand and 1 + (p.twoHandSpec or 0) / 100 or 1) * (sh.shield and 1 + (p.bastion or 0) / 100 or 1)
  local normMh = mh.norm or mh.speed
  local function NormAvg(w, norm) return (w.min + w.max) / 2 + (sh.ap / 14) * norm end
  local function WeaponAvg(w) return (w.min + w.max) / 2 + (sh.ap / 14) * w.speed end

  -- the model's damage, piece by piece (WR.Dps): the swings (white and Heroic Strike), one yellow hit
  local function Q(t)
    local q = Copy(p)
    q.meleeUptime, q.hsPerSec, q.specialPerSec, q.specialBonus, q.otherDps = 0, 0, 0, 0, 0
    for k, v in pairs(t) do q[k] = v end
    return q
  end
  local function Swings(U, hs) return WR.Dps(sh, Q({ meleeUptime = U, hsPerSec = hs })) end
  local function Hit(base, critAdd, noDodge)
    local s = sh
    if critAdd and critAdd > 0 then s = Copy(sh) s.crit = sh.crit + critAdd end
    local q = Q({ specialPerSec = 1, specialBonus = base - NormAvg(mh, normMh) })
    if noDodge then q.dodge, q.expOver = 0, 0 end
    return WR.Dps(s, q)
  end

  local function T(name) return Talent(ctx, name) end
  local tMS, tBT, tSlam, tOP, tRend, tHS = T("Mortal Strike"), T("Bloodthirst"), T("Improved Slam"), T("Improved Overpower"), T("Improved Rend"), T("Improved Heroic Strike")
  local tAM, tUW, tRS, tExec, tIBZ, tIBR = T("Anger Management"), T("Unbridled Wrath"), T("Reckless Swings"), T("Improved Execute"), T("Improved Berserker Rage"), T("Improved Bloodrage")
  local tDW, tWW, tSpear, tThrill, tDws = T("Death Wish"), T("Improved Whirlwind"), T("Spearing Strike"), T("Bloodthrill"), T("Dual Wield Specialization")

  -- what the level and the talents give (whichever spec: measured casts are valued too)
  local ms = tMS and Rank(R.MORTAL, level)
  local bt = tBT and Rank(R.BLOODTHIRST, level)
  local slamR, rendR, opR, exR = Rank(R.SLAM, level), Rank(R.REND, level), Rank(R.OVERPOWER, level), Rank(R.EXECUTE, level)
  local ww = level >= R.WHIRLWIND.level
  local hsRank = WR.HsRank(level, ctx.input and ctx.input.knownIds) or WR.HS[1]
  local hsCost = R.HS_COST - (tHS and tHS.vals[1] or 0)
  local exCost = R.EXEC_COST - (tExec and tExec.vals[1] or 0)
  local slamCd = R.SLAM_CD - (tSlam and tSlam.vals[1] or 0)
  local slamCast = R.SLAM_CAST - (tSlam and tSlam.vals[2] or 0)
  local wwCd = R.WHIRLWIND.cd - (tWW and tWW.vals[1] or 0)
  local wwPct = 1 + (tWW and tWW.vals[2] or 0) / 100
  local opCrit = tOP and tOP.vals[1] or 0
  local rendPct = 1 + (tRend and tRend.vals[1] or 0) / 100
  local thrill = tThrill and (tThrill.vals[1] or 0) / 100 or 0
  local fe = exR and R.EXEC_PHASE or 0

  -- damage per cast
  local cast = {}
  if ms then cast.ms = Hit(NormAvg(mh, normMh) + ms[3]) end
  if bt then cast.bt = Hit(R.BT_AP * sh.ap + bt[3]) end
  if opR then cast.op = Hit(NormAvg(mh, normMh) + opR[3], opCrit, true) end
  if tSpear then cast.spear = Hit(R.SPEARING.pct * NormAvg(mh, normMh)) end
  local ohNorm = oh and (M.NormalizedSpeed(oh.sub, false) or oh.speed)
  if ww then cast.ww = Hit((NormAvg(mh, normMh) + (oh and NormAvg(oh, ohNorm) * p.ohMult or 0)) * wwPct) end
  -- Slam without Improved Slam holds the swing for its cast: those swings are part of its price
  local fullSwing = Swings(1, 0)
  local slamDelay = (slamR and not tSlam) and slamCast * fullSwing or 0
  if slamR then cast.slam = Hit(WeaponAvg(mh) + slamR[3]) - slamDelay end
  if rendR then cast.rend = (rendR[3] + rendR[4] / R.REND_TICK * R.REND_AP * sh.ap) * rendPct * land * mult end
  local exHit, exPer
  if exR then exHit = Hit(exR[3]) exPer = Hit(exR[3] + exR[4]) - exHit end

  -- rage in (rage.go): a landed white main-hand swing 3.46 × weapon speed (4.5 × with a two-hander),
  -- a crit twice that; an off-hand swing half, × Dual Wield Specialization's rage part
  local factor = mh.twoHand and WR.RAGE_HIT_2H or WR.RAGE_HIT
  local mhRage = factor * mh.speed * (land + math.min(crit, land))
  local ohRageMult = 1 + (tDws and tDws.vals[2] or 0) / 100
  local ohRage = oh and WR.RAGE_HIT / 2 * oh.speed * ohRageMult * (ohLand + math.min(crit, ohLand)) or 0
  local uwPer = tUW and (tUW.vals[1] or 0) / 100 * (tUW.vals[2] or 0) or 0
  local amRate = tAM and (tAM.vals[1] or 0) / math.max(1, tAM.vals[2] or 3) or 0
  local brRate = level >= R.BLOODRAGE.level and R.BLOODRAGE.rage * (1 + (tIBR and tIBR.vals[1] or 0) / 100) / R.BLOODRAGE.cd or 0
  local bzRate = (not arms and tIBZ and level >= R.BERSERKER.level) and (tIBZ.vals[1] or 0) / R.BERSERKER.cd or 0
  local function Income(U, spec)
    local sw = U / mh.speed * haste
    local so = oh and U / oh.speed * haste or 0
    local xa = (sw + spec) * land * extra
    local landed = sw * land + so * ohLand + xa * land
    local r = { sw = sw, so = so, xa = xa, white = (sw + xa) * mhRage + so * ohRage, uw = landed * uwPer, am = amRate,
      br = brRate, bz = bzRate,
      rs = tRS and math.min(tRS.vals[1] or 4, (tRS.vals[3] or 8) * landed) * (tRS.vals[2] or 5) / R.RECKLESS.cd or 0 }
    r.total = r.white + r.uw + r.am + r.br + r.bz + r.rs
    return r
  end

  -- measured: your fights (the model's level-weighted report, WA-004)
  local secs = combat and combat.seconds or 0
  local measured = secs > 0
  local T0 = measured and secs / math.max(1, combat.fights) or nil
  local function Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
    return nil
  end
  local castN = combat and combat.casts or {}
  local function Rate(name) local a = Ab(name) return measured and a and a.n / secs or 0 end
  local nowR
  if measured then
    local hsAb, exAb = Ab("Heroic Strike"), Ab("Execute")
    local rend = (castN.Rend or 0) / secs
    if rend == 0 then rend = Rate("Rend") end
    if rend == 0 and rendR then local d = Ab("Rend (dot)") rend = d and d.n / (rendR[4] / R.REND_TICK) / secs or 0 end
    nowR = { hs = hsAb and hsAb.n / secs or 0, ms = Rate("Mortal Strike"), bt = Rate("Bloodthirst"), slam = Rate("Slam"),
      op = Rate("Overpower"), spear = Rate("Spearing Strike"), ww = Rate("Whirlwind"), rend = rend,
      exDps = exAb and exAb.dmg / secs or 0 }
  end
  -- the swing time without Slam's hold (the measured swinging has your Slams' holds in it)
  local U0 = p.meleeUptime
  if nowR and slamR and not tSlam then U0 = math.min(1, U0 / math.max(0.5, 1 - nowR.slam * slamCast)) end
  -- the rest the gear model measures as "everything else", without what this rotation counts itself;
  -- Cleave (several targets) stays measured
  local mixW = measured and secs / (secs + 120) or 0
  local own = {}
  if bt then own[#own + 1] = "Bloodthirst" end
  if exR then own[#own + 1] = "Execute" end
  if tSpear then own[#own + 1] = "Spearing Strike" end
  if rendR then own[#own + 1] = "Rend (dot)" end
  local sub = 0
  for _, n in ipairs(own) do local a = Ab(n) if a then sub = sub + a.dmg end end
  local cleave = Ab("Cleave")
  local other = math.max(0, p.otherDps - mixW * sub / math.max(1, secs)) + mixW * (cleave and cleave.dmg or 0) / math.max(1, secs)

  -- the plan of one phase: the WoWSims list played out every 0.1 s for 5 minutes (after 30 s to settle)
  -- on the average rage income. The main-hand swings bring their rage when they land in time, so a
  -- Heroic Strike (queued at the list's rage, no global cooldown) takes the rage of the swing it
  -- replaces; the rest comes in evenly. Rage over 100 is lost. Two passes, the second with the first's
  -- rates (Slam's hold, the specials for Weaponmaster and the Overpower windows).
  local DT, WARM, SPAN, RMAX = 0.1, 30, 300, WR.RAGE_MAX or 100
  local hsAt = arms and 90 or (mh.twoHand and 70 or 40)
  local hsOn = not (arms and tSlam)
  local function Plan(exec)
    local pl = { exec = exec }
    local slamRate = (arms and slamR and (tSlam or not exec)) and 1 / slamCd or 0
    local spec, prevOp = 0, 0
    local cnt, inc, U, lambdaAvg
    for _ = 1, 2 do
      U = U0 * (1 - ((slamR and not tSlam) and slamRate * slamCast or 0))
      inc = Income(U, spec)
      local cont = inc.total - inc.sw * mhRage
      local lambdaBase = (inc.sw + inc.xa + spec - prevOp) * dodge
      local lambdaThrill = (inc.sw + inc.xa) * land * thrill
      local swingGap = mh.speed / (haste * math.max(0.01, U0))
      local rage, gcd, nextSwing, lastSwing, hsQ, rendEnd, opAcc, opWin, rendOn = 0, 0, swingGap, -1, false, -1, 0, false, 0
      local cd = {}
      cnt = { hs = 0, ex = 0, exExtra = 0, spent = 0, lost = 0 }
      local t = 0
      local function Ready(k) return (cd[k] or -1) <= t + 1e-9 end
      local function Cast(k, cost, cool, slot)
        rage = rage - cost
        cd[k] = t + cool
        gcd = t + slot
        if t >= WARM then cnt[k] = (cnt[k] or 0) + 1 cnt.spent = cnt.spent + cost end
      end
      local steps = math.floor((WARM + SPAN) / DT + 0.5)
      for i = 1, steps do
        t = (i - 1) * DT
        local on = t >= WARM
        rage = rage + cont * DT
        if t + 1e-9 >= nextSwing then
          if hsQ and rage >= hsCost then
            rage = rage - hsCost
            if on then cnt.hs = cnt.hs + 1 end
          else
            rage = rage + mhRage
          end
          hsQ, lastSwing, nextSwing = false, nextSwing, nextSwing + swingGap
        end
        if rage > RMAX then
          if on then cnt.lost = cnt.lost + rage - RMAX end
          rage = RMAX
        end
        if arms and opR then
          local rendNow = rendEnd > t
          if on and rendNow then rendOn = rendOn + DT end
          opAcc = opAcc + (lambdaBase + (rendNow and lambdaThrill or 0)) * DT
          if opAcc >= 1 then
            opAcc = opAcc - 1
            if Ready("op") then opWin = true end
          end
        end
        if t + 1e-9 >= gcd then
          if arms then
            if opR and opWin and Ready("op") and rage >= R.OP_COST then
              Cast("op", R.OP_COST, R.OP_CD, R.GCD)
              opWin = false
            elseif ms and Ready("ms") and rage >= R.STRIKE_COST then Cast("ms", R.STRIKE_COST, R.STRIKE_CD, R.GCD)
            elseif slamR and tSlam and Ready("slam") and rage >= R.SLAM_COST then Cast("slam", R.SLAM_COST, slamCd, slamCast)
            elseif rendR and not exec and rendEnd - t <= R.GCD and rage >= R.REND_COST then
              Cast("rend", R.REND_COST, 0, R.GCD)
              rendEnd = t + rendR[4]
            elseif slamR and not tSlam and not exec and Ready("slam") and rage >= R.SLAM_COST and t - lastSwing <= 0.3 + 1e-9 then
              Cast("slam", R.SLAM_COST, slamCd, slamCast)
              nextSwing = nextSwing + slamCast
            elseif tSpear and Ready("spear") and rage >= R.SPEARING.cost then Cast("spear", R.SPEARING.cost, R.SPEARING.cd, R.GCD)
            elseif exec and exR and rage >= exCost then
              local extra = rage - exCost
              Cast("ex", exCost, 0, R.GCD)
              rage = 0
              if on then cnt.exExtra, cnt.spent = cnt.exExtra + extra, cnt.spent + extra end
            end
          else
            if exec and exR and rage >= exCost then
              local extra = rage - exCost
              Cast("ex", exCost, 0, R.GCD)
              rage = 0
              if on then cnt.exExtra, cnt.spent = cnt.exExtra + extra, cnt.spent + extra end
            elseif ww and Ready("ww") and rage >= R.WHIRLWIND.cost then Cast("ww", R.WHIRLWIND.cost, wwCd, R.GCD)
            elseif bt and Ready("bt") and rage >= R.STRIKE_COST then Cast("bt", R.STRIKE_COST, R.STRIKE_CD, R.GCD)
            end
          end
        end
        if hsOn and not exec and not hsQ and rage >= hsAt then hsQ = true end
      end
      local function Per(k) return (cnt[k] or 0) / SPAN end
      slamRate = Per("slam")
      prevOp = Per("op")
      spec = Per("op") + Per("ms") + Per("slam") + Per("spear") + Per("ww") + Per("bt") + Per("ex")
      lambdaAvg = lambdaBase + lambdaThrill * rendOn / SPAN
    end
    local rt = {}
    for _, k in ipairs({ "op", "ms", "slam", "rend", "spear", "ww", "bt" }) do
      if cnt[k] then rt[k] = cnt[k] / SPAN end
    end
    local caps = {}
    if arms then
      if opR then caps.op = lambdaAvg / (1 + lambdaAvg * R.OP_CD) end
      if ms then caps.ms = 1 / R.STRIKE_CD end
      if slamR and (tSlam or not exec) then caps.slam = 1 / slamCd end
      if rendR and not exec then caps.rend = 1 / rendR[4] end
      if tSpear then caps.spear = 1 / R.SPEARING.cd end
    elseif not exec then
      if ww then caps.ww = 1 / wwCd end
      if bt then caps.bt = 1 / R.STRIKE_CD end
    end
    pl.rates, pl.caps, pl.U, pl.inc = rt, caps, U, inc
    pl.hs, pl.ex, pl.exExtra = cnt.hs / SPAN, cnt.ex / SPAN, cnt.exExtra / SPAN
    pl.spent, pl.left = cnt.spent / SPAN, cnt.lost / SPAN
    local d = Swings(U0, pl.hs) + other
    for k, v in pairs(rt) do d = d + v * (cast[k] or 0) end
    pl.exDps = exR and (pl.ex * exHit + pl.exExtra * exPer) or 0
    pl.dps = d + pl.exDps
    return pl
  end
  local main = Plan(false)
  local exe = fe > 0 and Plan(true) or nil
  local dps = main.dps * (1 - fe) + (exe and exe.dps * fe or 0)
  local function PR(key) return (main.rates[key] or 0) * (1 - fe) + (exe and (exe.rates[key] or 0) * fe or 0) end
  local planHs = main.hs * (1 - fe)
  local planSwing = Swings(U0, main.hs) * (1 - fe) + Swings(U0, 0) * fe
  local planExDps = exe and exe.exDps * fe or 0

  -- your fights at the same model
  local now
  if nowR then
    now = Swings(U0, nowR.hs) + nowR.exDps + other
    for k, v in pairs(cast) do now = now + (nowR[k] or 0) * v end
  end

  -- per ability: suggested, measured, the DPS between them (the parts add up to the whole gap)
  local rows = {}
  local function PerMin(x) return F1(x * 60) .. L"/min" end
  local function Short(key, txt)
    local cap = (main.caps[key] or 0) * (1 - fe) + (exe and (exe.caps[key] or 0) * fe or 0)
    if cap > 0 and PR(key) < cap * 0.99 then txt = txt .. (L" (%d%% of what its cooldown allows)"):format(Round(PR(key) / cap * 100)) end
    return txt
  end
  local function Row(key, name, when, from)
    local pr, nr = PR(key), nowR and nowR[key] or nil
    if pr <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = pr > 0 and Short(key, (when):format(PerMin(pr))) or L"not suggested",
      measured = nr and PerMin(nr) or nil, diff = nr and (pr - nr) * (cast[key] or 0) or nil,
      from = from .. (L". %s damage per cast"):format(F1(cast[key] or 0)) }
  end
  local impale = (p.impale or 0) > 0 and (L", crit +%d%% (Impale)"):format(p.impale) or ""
  local outcome = (L"%d%% land, %d%% crit%s"):format(Round(land * 100), Round(crit * 100), impale)
  if opR then
    Row("op", "Overpower", L"%s, when the window is open (Battle Stance)",
      (L"%s%d (from level %d): normalized weapon damage + %d; %d rage, %d s cooldown, cannot be dodged%s; %s"):format(
        WH, opR[2], opR[1], opR[3], R.OP_COST, R.OP_CD,
        tOP and (L"; Improved Overpower rank %s: +%d%% crit"):format(tOP.rank, opCrit) or "", outcome))
  end
  if ms then
    Row("ms", "Mortal Strike", L"%s, on cooldown", (L"%s%d (from level %d): normalized weapon damage + %d; %d rage, %d s cooldown; %s"):format(
      WH, ms[2], ms[1], ms[3], R.STRIKE_COST, R.STRIKE_CD, outcome))
  end
  if slamR then
    Row("slam", "Slam", tSlam and L"%s, right after Mortal Strike, on cooldown" or L"%s, right after a main-hand swing, outside the execute phase",
      (L"%s%d (from level %d): weapon damage + %d; %d rage, %s s cast, %s s cooldown%s; %s"):format(
        WH, slamR[2], slamR[1], slamR[3], R.SLAM_COST, F1(slamCast), F1(slamCd),
        tSlam and (L"; Improved Slam rank %s: the swing is not held"):format(tSlam.rank)
          or (L"; the swing waits for the cast: %s damage of swinging lost each time"):format(F1(slamDelay)), outcome))
  end
  if rendR then
    Row("rend", "Rend", L"%s, when it runs out, outside the execute phase",
      (L"%s%d (from level %d): %d over %d s + 2%% of attack power a tick (%d ticks)%s; %d rage; Battle Stance; the bleed cannot crit, %d%% of the casts land"):format(
        WH, rendR[2], rendR[1], rendR[3], rendR[4], rendR[4] / R.REND_TICK,
        tRend and (L"; Improved Rend +%d%%"):format(tRend.vals[1] or 0) or "", R.REND_COST, Round(land * 100)))
  end
  if tSpear then
    Row("spear", "Spearing Strike", L"%s, on cooldown (Battle Stance)",
      (L"%s%d (talent): 75%% of the normalized weapon damage, +75%% against Giants and Dragonkin (not counted); %d rage, %d s cooldown; %s"):format(
        WH, R.SPEARING.id, R.SPEARING.cost, R.SPEARING.cd, outcome))
  end
  if ww then
    Row("ww", "Whirlwind", L"%s, on cooldown (Berserker Stance)",
      (L"%s%d (from level %d): normalized weapon damage of both hands (the off hand × %s)%s; %d rage, %s s cooldown; %s"):format(
        WH, R.WHIRLWIND.id, R.WHIRLWIND.level, F1(p.ohMult), tWW and (L"; Improved Whirlwind rank %s: −%s s cooldown, +%d%%"):format(
          tWW.rank, F1(tWW.vals[1] or 0), tWW.vals[2] or 0) or "", R.WHIRLWIND.cost, F1(wwCd), outcome))
  end
  if bt then
    Row("bt", "Bloodthirst", L"%s, on cooldown", (L"%s%d (from level %d): 45%% of attack power + %d; %d rage, %d s cooldown; %s"):format(
      WH, bt[2], bt[1], bt[3], R.STRIKE_COST, R.STRIKE_CD, outcome))
  end
  local hsUse = hsOn
  local hsEach = (Swings(U0, 0.01) - Swings(U0, 0)) * 100
  local hsWhen = (L"%%s, at %d rage or more, outside the execute phase"):format(hsAt)
  rows[#rows + 1] = { name = "Heroic Strike",
    plan = hsUse and (hsWhen):format(PerMin(planHs)) or L"not in the WoWSims list with Improved Slam",
    measured = nowR and PerMin(nowR.hs) or nil,
    diff = nowR and (planSwing - Swings(U0, nowR.hs)) or nil,
    from = (L"%s%d: +%d damage on the next swing (in the model %d, %s); %d rage%s. The swing it replaces gives no white rage (%s), so one costs %s rage in all; %s more damage than the white swing"):format(
      WH, R.HEROIC[hsRank[1]] or 78, hsRank[2], Round(p.hsBonus), measured and L"calibrated from your fights" or L"the rank's value",
      hsCost, tHS and (L" (Improved Heroic Strike rank %s)"):format(tHS.rank) or "", F1(mhRage), F1(hsCost + mhRage), F1(hsEach)) }
  if exR then
    rows[#rows + 1] = { name = "Execute",
      plan = (L"%s in the execute phase, each %d + %s extra rage"):format(PerMin(exe.ex * fe), exR[3], F1(exe.ex > 0 and exe.exExtra / exe.ex or 0)),
      measured = nowR and (F1(nowR.exDps) .. L" DPS") or nil,
      diff = nowR and (planExDps - nowR.exDps) or nil,
      from = (L"%s%d (from level %d): %d + %d per extra rage point; %d rage%s; a target at 20%% health or less, counted as the last %d%% of the fight (if its health goes down evenly); all the rage the list leaves goes into it, one each global cooldown (%s s)"):format(
        WH, exR[2], exR[1], exR[3], exR[4], exCost, tExec and (L" (Improved Execute rank %s)"):format(tExec.rank) or "",
        Round(fe * 100), F1(R.GCD)) }
  end

  -- cooldowns: what one use is worth (not in the DPS above)
  local cooldowns = {}
  local fights = measured and math.max(1, combat.fights) or nil
  local perRage = (main.left > 0.01 or not hsUse) and 0 or hsEach / (hsCost + mhRage)
  if tDW then
    local pct = (tDW.vals[1] or 20) / 100
    local dur = tDW.vals[3] or 30
    local gain = dur * pct * (dps - other) - R.DEATHWISH.cost * perRage
    cooldowns[#cooldowns + 1] = { name = "Death Wish", value = gain,
      plan = (L"at the start of the fight, if ready: +%d damage"):format(Round(gain)),
      measured = fights and (F1((castN["Death Wish"] or 0) / fights) .. L" per fight") or nil,
      from = (L"%s%d: +%d%% physical damage for %d s (on %s DPS of this rotation), minus %d rage (%s damage per rage); 3 min cooldown"):format(
        WH, R.DEATHWISH.id, Round(pct * 100), dur, F1(dps - other), R.DEATHWISH.cost, F1(perRage)) }
  end

  -- the order to press things in (the WoWSims Forever list for this spec)
  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if tDW then P("Death Wish", L"at the start of the fight, if ready") end
  if arms then
    if opR then P("Overpower", L"when the target dodged (or Bloodthrill opened it), in Battle Stance") end
    if ms then P("Mortal Strike", L"on cooldown") end
    if slamR then P("Slam", tSlam and L"right after Mortal Strike, on cooldown" or L"right after a main-hand swing, outside the execute phase") end
    if rendR then P("Rend", L"when it runs out, outside the execute phase") end
    if tSpear then P("Spearing Strike", L"on cooldown, in Battle Stance") end
    if exR then P("Execute", L"target at 20% health or less: with the rest of your rage") end
    if hsOn then P("Heroic Strike", (L"at %d rage or more, outside the execute phase"):format(hsAt)) end
  else
    if exR then P("Execute", L"target at 20% health or less: before everything below") end
    if ww then P("Whirlwind", L"on cooldown, in Berserker Stance") end
    if bt then P("Bloodthirst", L"on cooldown") end
    P("Heroic Strike", (L"at %d rage or more, outside the execute phase"):format(hsAt))
  end
  if tRS then P("Reckless Swings", arms and L"right before a swing, under 50 rage" or L"when ready") end
  if brRate > 0 then P("Bloodrage", L"under 90 rage") end
  if bzRate > 0 then P("Berserker Rage", L"when ready (Improved Berserker Rage: +10 rage)") end

  -- the notes: the rage budget, the execute phase, what is not in it
  local inc = main.inc
  notes[#notes + 1] = (L"How: the WoWSims list is played out every %s s for %d minutes on your average rage income (the swings bring their rage when they land, the rest comes in evenly), before and in the execute phase."):format(F1(DT), SPAN / 60)
  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (target switching, running and short fights are in it), the suggested one is the model's best order on one target, from behind."
  local src = { (L"white hits %s"):format(F1(inc.white)) }
  if inc.uw > 0 then src[#src + 1] = (L"Unbridled Wrath %s"):format(F1(inc.uw)) end
  if inc.am > 0 then src[#src + 1] = (L"Anger Management %s"):format(F1(inc.am)) end
  if inc.br > 0 then src[#src + 1] = (L"Bloodrage %s"):format(F1(inc.br)) end
  if inc.rs > 0 then src[#src + 1] = (L"Reckless Swings %s"):format(F1(inc.rs)) end
  if inc.bz > 0 then src[#src + 1] = (L"Berserker Rage %s"):format(F1(inc.bz)) end
  notes[#notes + 1] = (L"Rage a second before the execute phase: %s in (%s); the list's abilities take %s, Heroic Strike %s (its cost and the white rage of the swing it replaces), %s goes over 100 and is lost. A landed main-hand swing gives %s rage%s (rage.go)."):format(
    F1(inc.total), table.concat(src, ", "), F1(main.spent), F1(main.hs * (hsCost + mhRage)), F1(main.left), F1(mhRage),
    oh and (L", an off-hand one %s"):format(F1(ohRage)) or "")
  if exe then
    notes[#notes + 1] = (L"Execute phase: %s DPS there, %s before it; the whole fight %s (the last %d%%)."):format(
      F1(exe.dps), F1(main.dps), F1(dps), Round(fe * 100))
  else
    notes[#notes + 1] = L"Execute needs level 24: there is no execute phase in the calculation."
  end
  if arms and tSlam and main.left > 0.01 then
    local hsOpt = math.min(main.inc.sw, main.left / (hsCost + mhRage))
    notes[#notes + 1] = (L"With Improved Slam the WoWSims list casts no Heroic Strike: %s rage a second is left over; Heroic Strike with it would add %s DPS."):format(
      F1(main.left), F1((Swings(U0, hsOpt) - Swings(U0, 0)) * (1 - fe)))
  end
  if arms and opR then
    notes[#notes + 1] = (L"Overpower: the window opens after a dodge (%s%% of your main-hand attacks)%s; a window that opens while Overpower is on cooldown is counted as lost (the window's length is not in the Wowhead tooltip)."):format(
      F1(dodge * 100), tThrill and (L" or on %d%% of your main-hand swings with Rend on the target (Bloodthrill rank %s)"):format(Round(thrill * 100), tThrill.rank) or "")
  end
  if tAM then
    notes[#notes + 1] = (L"Anger Management: %s rage every %s s by its Wowhead Forever text; WoWSims gives it as one gain every 5 s (the game files' regen aura)."):format(
      tostring(tAM.vals[1] or 1), tostring(tAM.vals[2] or 3))
  end
  notes[#notes + 1] = L"A missed or avoided ability: WoWSims refunds 80% of its rage where the game files flag it (spelldata/attributes.go); the calculation counts the whole cost. The cooldowns are not in the DPS above."
  if arms and not ms then notes[#notes + 1] = L"Mortal Strike needs the talent and level 40." end
  if not arms and not bt then notes[#notes + 1] = L"Bloodthirst needs the talent and level 40." end
  if not arms and not ww then notes[#notes + 1] = L"Whirlwind needs level 36 and Berserker Stance." end
  if not arms and tSpear then notes[#notes + 1] = L"Spearing Strike: the Fury list uses it only against Giants and Dragonkin (from Battle Stance): not in the DPS above." end
  notes[#notes + 1] = arms
    and L"Not in the DPS above from the WoWSims list: Sunder Armor, Battle Shout, Hamstring with Windfury Totem, Whirlwind between stances, Recklessness, and Sweeping Strikes and Cleave on several targets (Cleave stays measured)."
    or L"Not in the DPS above from the WoWSims list: Overpower and Rend between stances, Sunder Armor, Battle Shout, Hamstring with Windfury Totem, Recklessness, and Sweeping Strikes and Cleave on several targets (Cleave stays measured)."
  local apl = arms and R.WARRIOR_APL.arms or (mh.twoHand and R.WARRIOR_APL.fury2h or R.WARRIOR_APL.fury)
  notes[#notes + 1] = (L"Order: the WoWSims Forever %s list (%s)."):format(arms and "Arms" or "Fury", apl)

  local parts = {}
  if arms then
    if ms then parts[#parts + 1] = L"Mortal Strike on cooldown" end
    if slamR then parts[#parts + 1] = L"Slam" end
    if rendR then parts[#parts + 1] = L"Rend kept up" end
    if opR then parts[#parts + 1] = L"Overpower when it opens" end
  else
    if ww then parts[#parts + 1] = L"Whirlwind" end
    if bt then parts[#parts + 1] = L"Bloodthirst on cooldown" end
  end
  if hsUse then parts[#parts + 1] = L"Heroic Strike with the rest" end
  if exR then parts[#parts + 1] = L"Execute under 20%" end
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  -- pro tips
  local tips = {}
  if hsUse then
    tips[#tips + 1] = { title = L"Heroic Strike's real cost",
      text = (L"Heroic Strike takes the place of your next white swing: %d rage of its own plus the %s rage that swing would have brought (rage.go). The list uses it at %d rage or more."):format(hsCost, F1(mhRage), hsAt) }
  end
  if hsUse and main.left > 0.05 then
    tips[#tips + 1] = { level = "warn", title = L"Rage over 100 is lost",
      text = (L"%s rage a second goes over 100 in the calculation: spend it before it caps."):format(F1(main.left)) }
  end
  if arms and opR then
    tips[#tips + 1] = { title = L"Overpower after a dodge",
      text = (L"When the target dodges (%s%% of your main-hand attacks here), Overpower opens: in Battle Stance it comes before Mortal Strike in the Arms list."):format(F1(dodge * 100)) }
  end
  if exe then
    tips[#tips + 1] = { title = L"The execute phase",
      text = (L"Under 20%% health Execute takes the rest of your rage: %s DPS there in the calculation, %s before it."):format(F1(exe.dps), F1(main.dps)) }
  end

  return { spec = arms and "Arms" or "Fury", dps = dps, now = now, fightSecs = T0, priority = priority, tips = tips, rows = rows,
    cooldowns = cooldowns, notes = notes, summary = summary, main = main, exec = exe, executePhase = fe, cast = cast,
    mhRage = mhRage, ohRage = ohRage, hsCost = hsCost, other = other, nowRates = nowR, U0 = U0 }
end

---------------------------------------------------------------------------
-- Mage (WA-009a Arcane, WA-009b Fire, WA-009c Frost)
---------------------------------------------------------------------------
-- The spell rows: WoWSims Forever d5144855 sim/core/spelldata/spells_auto_gen.go (the game files),
-- the numbers Wowhead Forever's spell pages show too (www.wowhead.com/forever/spell=<id>: the
-- tooltip's base points, gain per level and last level, the effects and their SP mod; read
-- 2026-11-29). A rank's damage at your level is its base points plus the gain per level from the
-- rank's level up to its last level (sim/core/spelldata/effect.go AverageAt); Wowhead's tooltip shows
-- it at that last level. The trainer's ranks count (the WoWSims lists cast them: 10181, 10151,
-- 10212); a book's rank (Frostbolt XI, Fireball XII, Arcane Missiles VIII) counts once your
-- spellbook has it.
-- Frostbolt: { level, id, base points, gain per level, last level, cast s, spell power share }
R.FROSTBOLT = { { 4, 116, 19, 0.2, 8, 1.5, 0.407 }, { 8, 205, 29, 0.3, 12, 1.8, 0.489 }, { 14, 837, 46, 0.5, 18, 2.2, 0.597 },
  { 20, 7322, 70, 0.8, 24, 2.6, 0.706 }, { 26, 8406, 104, 1.3, 30, 3, 0.814 }, { 32, 8407, 134, 1.7, 36, 3, 0.814 },
  { 38, 8408, 181, 2, 42, 3, 0.814 }, { 44, 10179, 244, 2.3, 48, 3, 0.814 }, { 50, 10180, 308, 2.6, 54, 3, 0.814 },
  { 56, 10181, 386, 2.9, 60, 3, 0.814 } }
R.FROSTBOLT_BOOK = { 60, 25304, 475, 3.2, 64, 3, 0.814 }
-- Ice Lance (talent): { level, id, base points, gain per level, last level, spell power share };
-- instant, 8 s cooldown on category 19, which Fire Blast shares; +300% against a Frozen target. No
-- rank states a spell power share: WoWSims measured 0.115 in game for the level-56 rank
-- (tools/database/overrides EV-0171).
R.ICE_LANCE = { { 20, 1312002, 28, 0.35, 26 }, { 28, 400640, 36, 0.4, 32 }, { 34, 1240044, 45, 0.5, 40 },
  { 42, 1240045, 79, 0.7, 48 }, { 48, 1240046, 98, 0.7, 56 }, { 56, 1240047, 145, 0.9, 64, 0.115 } }
R.IL_CD, R.IL_FROZEN = 8, 3
-- Cone of Cold: { level, id, base points, gain per level, last level }; SP mod 0.129, instant, 10 s cooldown
R.CONE = { { 26, 120, 97, 0.8, 31 }, { 34, 8492, 144, 1, 39 }, { 42, 10159, 204, 1.2, 47 }, { 50, 10160, 267, 1.3, 55 },
  { 58, 10161, 340, 1.5, 63 } }
R.CONE_SP, R.CONE_CD = 0.129, 10
-- Ice Barrier (talent): { level, id }; instant, 30 s cooldown. Every cast gives Frigid Power
-- (1326891): +15% damage of Frostbolt, Ice Lance, Cone of Cold, Blizzard, Frost Nova and Frostfire
-- Bolt for 1 min; +5% more while the shield holds (13033 effect 2).
R.BARRIER = { { 40, 11426 }, { 46, 13031 }, { 52, 13032 }, { 58, 13033 } }
R.BARRIER_CD, R.FRIGID = 30, { id = 1326891, pct = 15, dur = 60, shield = 5 }
R.COLD_SNAP = { id = 12472, cd = 600 }
R.FOF = { id = 400647, aura = 400669, dur = 15 }
R.WINTERS = { id = 11180, debuff = 12579 }
R.POM = { id = 12043, cd = 180 }
R.ARCANE_POWER = { id = 12042, cd = 180, dur = 15, pct = 30 }
R.MAGE_GCD = 1.5
-- Fireball: { level, id, base points, gain per level, last level, cast s, spell power share, burn per
-- 2 s, burn s }; the burn takes no spell power
R.FIREBALL = { { 1, 133, 18, 0.2, 5, 1.5, 0.429, 1, 4 }, { 6, 143, 32, 0.3, 10, 2, 0.571, 1, 6 },
  { 12, 145, 51, 0.6, 16, 2.5, 0.714, 2, 6 }, { 18, 3140, 77, 0.9, 22, 3, 0.857, 3, 8 }, { 24, 8400, 120, 1.4, 28, 3.5, 1, 4, 8 },
  { 30, 8401, 153, 1.8, 34, 3.5, 1, 6, 8 }, { 36, 8402, 187, 2.3, 40, 3.5, 1, 6, 8 }, { 42, 10148, 235, 2.2, 46, 3.5, 1, 8, 8 },
  { 48, 10149, 300, 2.4, 52, 3.5, 1, 10, 8 }, { 54, 10150, 374, 2.7, 58, 3.5, 1, 12, 8 }, { 60, 10151, 451, 3, 64, 3.5, 1, 14, 8 } }
R.FIREBALL_BOOK = { 60, 25306, 483, 3, 64, 3.5, 1, 15, 8 }
-- Fire Blast: { level, id, base points, gain per level, last level }; SP mod 0.429, instant, 8 s
-- cooldown on category 19
R.FIRE_BLAST = { { 6, 2136, 28, 0.6, 11 }, { 14, 2137, 58, 1, 19 }, { 22, 2138, 100, 1.4, 27 }, { 30, 8412, 163, 1.8, 35 },
  { 38, 8413, 236, 2.2, 43 }, { 46, 10197, 331, 2.6, 51 }, { 54, 10199, 438, 3, 59 } }
R.BLAST_SP, R.BLAST_CD = 0.429, 8
-- Scorch: { level, id, base points, gain per level, last level }; SP mod 0.429, 1.5 s cast
R.SCORCH = { { 22, 2948, 39, 0.8, 26 }, { 28, 8444, 55, 1, 32 }, { 34, 8445, 69, 1, 38 }, { 40, 8446, 93, 1.2, 44 },
  { 46, 10205, 116, 1.4, 50 }, { 52, 10206, 150, 1.5, 56 }, { 58, 10207, 178, 1.7, 62 } }
R.SCORCH_SP, R.SCORCH_CAST = 0.429, 1.5
-- Pyroblast (talent): { level, id, base points, gain per level, last level, burn per 3 s }; SP mod 1,
-- 6 s cast; the burn: 4 ticks in 12 s, SP mod 0.15 each
R.PYROBLAST = { { 20, 11366, 110, 1.5, 24, 11 }, { 24, 12505, 134, 1.7, 30, 14 }, { 30, 12522, 191, 2.1, 36, 19 },
  { 36, 12523, 245, 2.4, 42, 25 }, { 42, 12524, 311, 2.7, 48, 31 }, { 48, 12525, 394, 3, 54, 38 }, { 54, 12526, 481, 3.4, 60, 46 },
  { 60, 18809, 583, 4.6, 66, 53 } }
R.PYRO_CAST, R.PYRO_TICKS, R.PYRO_TICK_SP, R.PYRO_DOT = 6, 4, 0.15, 12
-- Arcane Blast (talent): { level, id, base points, gain per level, last level }; SP mod 0.429, 1.5 s
-- cast. Every cast first adds an Arcane Charge (400573): +12% of your Intellect as spell damage each,
-- up to 4, for 18 s from the first (nothing renews them; sim/mage/arcane_charge.go, arcane_blast.go)
R.ARCANE_BLAST = { { 20, 400574, 32, 0.5, 28 }, { 30, 1239696, 78, 0.8, 38 }, { 40, 1239697, 101, 1, 48 },
  { 50, 1239699, 168, 1.3, 58 }, { 60, 1239700, 236, 1.6, 68 } }
R.AB_SP, R.AB_CAST = 0.429, 1.5
R.CHARGES = { id = 400573, pct = 12, max = 4, dur = 18 }
-- Arcane Missiles: { level, channel id, missile id, missile base points, gain per level, last level,
-- missiles, the missile's own level }; a missile a second (SP mod 0.286 each)
R.MISSILES = { { 8, 5143, 7268, 24, 0.2, 12, 3, 8 }, { 16, 5144, 7269, 34, 0.3, 20, 4, 16 }, { 24, 5145, 7270, 47, 0.4, 28, 5, 24 },
  { 32, 8416, 8419, 66, 0.6, 36, 5, 32 }, { 40, 8417, 8418, 95, 0.7, 44, 5, 40 }, { 48, 10211, 10273, 130, 0.8, 52, 5, 48 },
  { 56, 10212, 10274, 171, 0.9, 60, 5, 56 } }
R.MISSILES_BOOK = { 56, 25345, 25346, 209, 1, 64, 5, 60 }
R.AM_SP = 0.286
-- Arcane Wrath (talent): { level, id, base points, gain per level, last level }; SP mod 1, 3.5 s cast,
-- 6 s cooldown; 5% of your maximum mana counts as its spell damage (sim/mage/arcane_wrath.go)
R.ARCANE_WRATH = { { 25, 1326079, 120, 1.4, 35 }, { 36, 1326080, 187, 2.3, 47 }, { 48, 1326081, 300, 2.4, 59 },
  { 60, 1326082, 451, 3, 71 } }
R.AW_CAST, R.AW_CD, R.AW_MANA = 3.5, 6, 5
-- the talents' buffs and debuffs
R.FIRE_VULN = { id = 22959, recast = 5 }  -- Improved Scorch's debuff; the list renews it with 5 s left
R.HEATING = { id = 400625, talent = 400624 }
R.BARRAGE = { id = 400589, tick = 0.5 }
-- Combustion: the crit buff (28682) starts at one stack and gains one a landed Fire hit, up to 10;
-- 3 crits end it, and its 3 min cooldown starts then (sim/mage/combustion.go)
R.COMBUSTION = { id = 11129, buff = 28682, stacks = 10, cd = 180 }
local APLS = SIM .. "ui/specs/mage/dps/apls/"
R.MAGE_APL = { frost = APLS .. "frost.apl.json", fire = APLS .. "deepFire.apl.json", arcane = APLS .. "arcane.apl.json" }

-- A rank's damage at a level ({ level, id, base points, gain per level, last level, ... })
local function Amt(r, level, base)
  return r[3] + r[4] * math.max(0, math.min(level, r[5]) - (base or r[1]))
end
-- the same, said: "397.6 at your level (386 + 2.9 a level from 56 to 60)"
local function Num(x) return math.abs(x - Round(x)) < 0.05 and tostring(Round(x)) or F1(x) end
local function AmtText(r, level, base)
  return (L"%s at your level (%s + %s a level from %d to %d)"):format(Num(Amt(r, level, base)), Num(r[3]), Num(r[4]), base or r[1], r[5])
end

-- What every mage spec reads: spell power and crit by school (the client's, with the buffs the gear
-- model adds), the chance to land (Mage.lua MG.Dps), and the fights.
local function MageBase(ctx)
  local MG = WA.Mage
  local p, sh = ctx.params, ctx.sheet
  if not (MG and p and sh and p.spellMiss) then return nil end
  local input = ctx.input or {}
  local schoolSp = p.school == "fire" and (input.spFire or input.sp or 0) or (input.spFrost or input.sp or 0)
  local schoolCrit = (p.school == "fire" and input.spellCritFire or input.spellCritFrost) or input.spellCrit or 0
  local buffSp, buffCrit = sh.sp - schoolSp, sh.spellCrit - schoolCrit
  local b = { MG = MG, p = p, sh = sh, input = input, level = ctx.level or 0 }
  b.sp = { frost = (input.spFrost or input.sp or 0) + buffSp, fire = (input.spFire or input.sp or 0) + buffSp,
    arcane = (input.spArcane or input.sp or 0) + buffSp }
  b.crit = { frost = (input.spellCritFrost or input.spellCrit or 0) + buffCrit, fire = (input.spellCritFire or input.spellCrit or 0) + buffCrit,
    arcane = (input.spellCritArcane or input.spellCrit or 0) + buffCrit }
  b.miss = math.max(1, p.spellMiss - (sh.spellHit or 0)) / 100
  b.land = 1 - b.miss
  b.dmgMult = p.dmgMult or 1
  -- the expected damage of one cast: landed × (base + share × spell power) × crit × the multipliers
  function b.Damage(school, base, coef, critPct, critMult, extra)
    local c = math.max(0, math.min(critPct, 100)) / 100
    return b.land * (base + coef * b.sp[school]) * (1 + c * (critMult - 1)) * b.dmgMult * (extra or 1)
  end
  local combat = ctx.combat
  local secs = combat and combat.seconds or 0
  b.combat, b.secs, b.measured = combat, secs, secs > 0
  b.T0 = b.measured and secs / math.max(1, combat.fights) or nil
  b.castN = combat and combat.casts or {}
  function b.Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
    return nil
  end
  -- a single-target spell: its damage events a second; an area spell: its casts where the log has them
  function b.Rate(name, area)
    if not b.measured then return 0 end
    local c = b.castN[name]
    if area and c and c > 0 then return c / secs end
    local a = b.Ab(name)
    return a and a.n / secs or 0
  end
  -- the measured damage a second outside what a spec counts (own): casts and the wand, which take
  -- the time the suggestion gives its own list, and the rest (procs, in both columns)
  function b.Split(own, offExtra)
    local off, proc = 0, 0
    if not b.measured then return 0, 0 end
    for _, a in ipairs(combat.abilities or {}) do
      if not own[a.name] then
        if MG.Kind(a.name) == "other" and not (offExtra and offExtra[a.name]) then proc = proc + (a.dmg or 0)
        else off = off + (a.dmg or 0) end
      end
    end
    return off / secs, proc / secs
  end
  -- casts a second of a spell whose damage comes in several hits (Arcane Missiles): the log's casts,
  -- else its hits / hits per cast
  function b.Casts(name, per)
    if not b.measured then return 0 end
    local c = b.castN[name]
    if c and c > 0 then return c / secs end
    local a = b.Ab(name)
    return a and a.n / math.max(1, per or 1) / secs or 0
  end
  -- the uptime of a buff of yours in the fights (the meter samples them); nil when no fight has buffs
  function b.Uptime(name)
    local auras = combat and combat.auras
    if not (b.measured and auras and #auras > 0) then return nil end
    for _, a in ipairs(auras) do if a.name == name then return math.min(1, (a.uptimePct or 0) / 100) end end
    return 0
  end
  function b.PerMin(x) return F1(x * 60) .. L"/min" end
  -- a talent's crit for one school (Critical Mass, Arcane Impact): the client's crit of that school
  -- has it when it is that much above the frost crit (Mage.lua's rule); else it is added here
  function b.TalentCrit(school, add)
    if not add or add <= 0 then return 0 end
    local own = school == "fire" and input.spellCritFire or input.spellCritArcane
    if own and input.spellCritFrost and own - input.spellCritFrost >= add - 0.05 then return 0 end
    return add
  end
  -- the trainer's rank for your level, or the book's when your spellbook has it
  function b.Rank(list, book)
    if book and b.level >= book[1] and input.knownIds and input.knownIds[book[2]] then return book, true end
    return Rank(list, b.level), false
  end
  -- a book's rank, said: whether it counts
  function b.BookNote(notes, spell, rankNo, book, has, tome, trainerNo)
    if b.level < book[1] then return end
    notes[#notes + 1] = has and (L"%s rank %d (%s%d) is from a book (%s): it counts because your spellbook has it."):format(spell, rankNo, WH, book[2], tome)
      or (L"%s rank %d (%s%d) is from a book (%s): it counts once your spellbook has it (the WoWSims list casts the trainer's rank %d)."):format(spell, rankNo, WH, book[2], tome, trainerNo)
  end
  -- a row of the table: suggested a minute, measured a minute, the DPS between them (each = the
  -- damage of one cast, its burns and Ignite included)
  function b.Row(rows, pr, nowR, each, key, name, when, from)
    local p0, nr = pr[key] or 0, nowR and nowR[key] or nil
    if p0 <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = p0 > 0 and (when):format(b.PerMin(p0)) or L"not suggested",
      measured = nr and b.PerMin(nr) or nil, diff = nr and (p0 - nr) * (each[key] or 0) or nil,
      from = from .. (L". %s damage per cast"):format(F1(each[key] or 0)) }
  end
  -- the casts off the list, measured
  function b.Other(rows, off, list)
    if b.measured and off > 0.05 then
      rows[#rows + 1] = { name = L"Other casts", plan = L"none on one target", measured = F1(off) .. L" DPS", diff = -off,
        from = (L"spells off the WoWSims %s list and the wand, measured (several targets, running, mana): the suggestion gives their time to its own list"):format(list) }
    end
  end
  local fights = b.measured and math.max(1, combat.fights) or nil
  function b.Used(name) return fights and (F1((b.castN[name] or 0) / fights) .. L" per fight") or nil end
  -- Presence of Mind: the next spell with a cast time is instant, which saves its cast less the
  -- global cooldown; Arcane Power: +30% for 15 s. What one use is worth at this rotation's DPS.
  function b.PoM(list, spell, cast, rotDps, when)
    local saved = math.max(0, cast - R.MAGE_GCD)
    local gain = saved * rotDps
    list[#list + 1] = { name = "Presence of Mind", value = gain, plan = when .. (L": +%d damage"):format(Round(gain)), measured = b.Used("Presence of Mind"),
      from = (L"%s%d: your next spell with a cast time is instant; 3 min cooldown, from when it is used. Worth the %s s it saves on %s (its %s s cast less the 1.5 s global cooldown) at %s DPS of this rotation"):format(
        WH, R.POM.id, F1(saved), spell, F1(cast), F1(rotDps)) }
  end
  function b.AP(list, rotDps, when)
    local gain = R.ARCANE_POWER.dur * R.ARCANE_POWER.pct / 100 * rotDps
    list[#list + 1] = { name = "Arcane Power", value = gain, plan = when .. (L": +%d damage"):format(Round(gain)), measured = b.Used("Arcane Power"),
      from = (L"%s%d: +%d%% spell damage for %d s (on %s DPS of this rotation), +30%% mana cost; 3 min cooldown"):format(
        WH, R.ARCANE_POWER.id, R.ARCANE_POWER.pct, R.ARCANE_POWER.dur, F1(rotDps)) }
  end
  return b
end

---------------------------------------------------------------------------
-- Mage, Frost (WA-009c)
---------------------------------------------------------------------------
local function FrostMage(ctx)
  local b = MageBase(ctx)
  if not b then return nil, L"the model gave no numbers" end
  local level, land = b.level, b.land
  local fb, fbBook = b.Rank(R.FROSTBOLT, R.FROSTBOLT_BOOK)
  if not fb then return nil, L"Frostbolt needs level 4" end
  local notes = {}
  local function T(name) return Talent(ctx, name) end
  local tImpFb, tShards, tShatter, tFoF, tWC = T("Improved Frostbolt"), T("Ice Shards"), T("Shatter"), T("Fingers of Frost"), T("Winter's Chill")
  local tICoC, tIL, tIB, tCS, tIncin = T("Improved Cone of Cold"), T("Ice Lance"), T("Ice Barrier"), T("Cold Snap"), T("Incineration")
  local tPoM, tAP, tFrostbite = T("Presence of Mind"), T("Arcane Power"), T("Frostbite")

  -- what the level and the talents give
  local fbCast = math.max(R.MAGE_GCD, fb[6] - (tImpFb and tImpFb.vals[1] or 0))
  local fbCoef = fb[7]
  local il = tIL and tFoF and Rank(R.ICE_LANCE, level)
  local cone = Rank(R.CONE, level)
  local coneOn = cone and tWC and true or false
  local ib = tIB and Rank(R.BARRIER, level)
  local critMult = 1.5 + 0.5 * (tShards and tShards.vals[1] or 0) / 100
  local shatter = (tFoF and tShatter) and (tShatter.vals[1] or 0) or 0
  local fofChance = tFoF and (tFoF.vals[1] or 0) / 100 or 0
  local fofCharges = tFoF and (tFoF.vals[2] or 1) or 0
  local wcChance = tWC and (tWC.vals[1] or 0) / 100 or 0
  local wcTaken = tWC and (tWC.vals[2] or 0) / 100 or 0
  local wcCoef = tWC and (tWC.vals[3] or 0) / 100 or 0
  local wcMax = tWC and (tWC.vals[4] or 5) or 5
  local iCoC = tICoC and (tICoC.vals[1] or 0) / 100 or 0
  local incin = tIncin and (tIncin.vals[1] or 0) or 0
  local crit = b.crit.frost
  local frigid = ib and R.FRIGID.pct / 100 or 0

  -- damage per cast, without Frigid Power (Mage.lua's outcomes: landed, crit × the frost crit bonus)
  local function D(base, coef, c, extra) return b.Damage("frost", base, coef, c, critMult, extra) end
  local fbBase = Amt(fb, level)
  local cast = { fb = D(fbBase, fbCoef, crit), fbF = D(fbBase, fbCoef, crit + shatter) }
  if il then cast.il = D(Amt(il, level), il[6] or 0, crit + incin + shatter, 1 + R.IL_FROZEN) end
  local function Cone(k, frozen)
    return D(Amt(cone, level), R.CONE_SP + wcCoef * k, crit + (frozen and shatter or 0), (1 + iCoC) * (1 + wcTaken * k))
  end

  -- the WoWSims Frost list played out for 5 minutes (after 30 s to settle), with the procs at their
  -- expected rate: each landed Chill (Frostbolt, Cone of Cold) adds Fingers of Frost's chance, and at
  -- a whole one the charges come; each landed Frostbolt (and a frozen Ice Lance) adds Winter's Chill's
  local WARM, SPAN = 30, 300
  local function Plan(useCS)
    local n = { fb = 0, fbF = 0, il = 0, coc = 0, cocK = 0, cocF = 0, ib = 0, cs = 0, proc = 0 }
    local t, fof, fofAcc, wc, wcAcc = 0, 0, 0, 0, 0
    local ilReady, coneReady, ibReady, csReady, fpEnd = 0, 0, 0, 0, -1
    local function Add(k, v) if t >= WARM then n[k] = n[k] + (v or 1) end end
    local function Chill()
      fofAcc = fofAcc + fofChance * land
      if fofAcc >= 1 then fofAcc = fofAcc - 1 fof = fofCharges Add("proc") end
    end
    local function Stack(x)
      wcAcc = wcAcc + x
      while wcAcc >= 1 do wcAcc = wcAcc - 1 if wc < wcMax then wc = wc + 1 end end
    end
    while t < WARM + SPAN do
      if useCS and t >= csReady and coneReady - t >= 7 then
        coneReady, csReady = t, t + R.COLD_SNAP.cd
        Add("cs")
      end
      if coneOn and wc >= wcMax and t >= coneReady then
        local frozen = fof > 0
        Add("coc") Add("cocK", wc)
        if frozen then Add("cocF") fof = fof - 1 end
        wc = 0
        Chill()
        coneReady = t + R.CONE_CD
        t = t + R.MAGE_GCD
      elseif ib and t >= ibReady and fpEnd - t <= 3 then
        Add("ib")
        fpEnd, ibReady = t + R.FRIGID.dur, t + R.BARRIER_CD
        t = t + R.MAGE_GCD
      else
        -- Frostbolt; with the last charge an Ice Lance right after it (in the same spell batch) still
        -- finds the target Frozen: one charge for both (sim/mage/talents_frost.go, EV-0030)
        local frozen = fof > 0
        local done = t + fbCast
        Add("fb")
        if frozen then Add("fbF") end
        local lance = il and frozen and fof == 1 and done >= ilReady
        if frozen then fof = fof - 1 end
        Stack(wcChance * land)
        if lance then
          Add("il")
          ilReady = done + R.IL_CD
          Stack(wcChance * land)
        end
        Chill()
        t = done + (lance and R.MAGE_GCD or 0)
      end
    end
    local r = {}
    for k, v in pairs(n) do r[k] = v / SPAN end
    return r
  end
  local pr = Plan(tCS and coneOn)
  local fbEach = pr.fb > 0 and (cast.fb * (pr.fb - pr.fbF) + cast.fbF * pr.fbF) / pr.fb or cast.fb
  local cocK = pr.coc > 0 and pr.cocK / pr.coc or wcMax
  local cocEach = coneOn and (pr.coc > 0 and (Cone(cocK, true) * pr.cocF + Cone(cocK, false) * (pr.coc - pr.cocF)) / pr.coc or Cone(cocK, false)) or 0
  local each = { fb = fbEach, il = cast.il or 0, coc = cocEach }
  local fpPlan = ib and 1 or 0
  local function Frost(r) return (r.fb or 0) * each.fb + (r.il or 0) * each.il + (r.coc or 0) * each.coc end
  local rotDps = Frost(pr) * (1 + frigid * fpPlan)

  -- your fights at the same model
  local own = { Frostbolt = true, ["Ice Lance"] = true, ["Cone of Cold"] = true }
  local off, proc = b.Split(own, { Ignite = true })
  local dps = rotDps + proc
  local nowR, now, fpNow
  if b.measured then
    nowR = { fb = b.Rate("Frostbolt"), il = b.Rate("Ice Lance"), coc = b.Rate("Cone of Cold", true) }
    fpNow = ib and b.Uptime("Frigid Power") or nil
    local fpN = fpNow or fpPlan
    now = Frost(nowR) * (1 + frigid * fpN) + proc + off
  end

  -- per ability: suggested, measured, the DPS between them (the parts add up to the whole gap)
  local rows = {}
  local mult = 1 + frigid * fpPlan
  local function Row(key, name, when, from)
    local p0, nr = pr[key] or 0, nowR and nowR[key] or nil
    if p0 <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = p0 > 0 and (when):format(b.PerMin(p0)) or L"not suggested",
      measured = nr and b.PerMin(nr) or nil, diff = nr and (p0 - nr) * each[key] * mult or nil,
      from = from .. (L". %s damage per cast"):format(F1(each[key] * mult)) }
  end
  local outcome = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(math.min(crit, 100)), F1(critMult))
  local frozenShare = pr.fb > 0 and pr.fbF / pr.fb or 0
  Row("fb", "Frostbolt", L"%s, whenever nothing above is due",
    (L"%s%d (from level %d%s): %s, %s of spell power (Wowhead's SP mod); %s s cast%s; %s%s"):format(
      WH, fb[2], fb[1], fbBook and L", a book" or "", AmtText(fb, level), F1(fbCoef * 100) .. "%", F1(fbCast),
      tImpFb and (L" (Improved Frostbolt rank %s: −%s s)"):format(tImpFb.rank, F1(tImpFb.vals[1] or 0)) or "", outcome,
      tFoF and (L"; %d%% of them on a Frozen target (Fingers of Frost), crit +%d%% there (Shatter)"):format(Round(frozenShare * 100), shatter) or ""))
  if il then
    Row("il", "Ice Lance", L"%s, right after the Frostbolt that uses the last Fingers of Frost charge",
      (L"%s%d (from level %d): %s, +300%% on a Frozen target%s; instant, 8 s cooldown (shared with Fire Blast); crit +%d%% (Shatter)%s"):format(
        WH, il[2], il[1], AmtText(il, level),
        il[6] and (L", %s of spell power (WoWSims measured it in game, EV-0171)"):format(F1(il[6] * 100) .. "%") or L", no spell power share (no rank states one; WoWSims measured 11.5% only for the level-56 rank)",
        shatter, incin > 0 and (L", +%d%% (Incineration)"):format(incin) or ""))
  end
  if coneOn then
    Row("coc", "Cone of Cold", L"%s, at 5 stacks of Winter's Chill",
      (L"%s%d (from level %d): %s, %s of spell power; Winter's Chill (%s%d) %d stacks: +%d%% damage taken and +%d%% of spell power each%s; instant, %d s cooldown; one target"):format(
        WH, cone[2], cone[1], AmtText(cone, level), F1(R.CONE_SP * 100) .. "%", WH, R.WINTERS.debuff, Round(cocK),
        Round(wcTaken * 100), Round(wcCoef * 100), iCoC > 0 and (L"; Improved Cone of Cold +%d%%"):format(Round(iCoC * 100)) or "", R.CONE_CD))
  end
  if ib then
    local frostNow = nowR and Frost(nowR) or 0
    rows[#rows + 1] = { name = "Frigid Power",
      plan = (L"kept up by Ice Barrier (%s): +%d%% Frost damage"):format(b.PerMin(pr.ib), R.FRIGID.pct),
      measured = fpNow and (L"%d%% of the time"):format(Round(fpNow * 100)) or nil,
      diff = nowR and frostNow * frigid * (fpPlan - (fpNow or fpPlan)) or nil,
      from = (L"%s%d: +%d%% to Frostbolt, Ice Lance and Cone of Cold for %d s from every Ice Barrier (%s%d, from level %d: instant, %d s cooldown); the list recasts it when 3 s are left. The +%d%% while the shield holds is not counted (it breaks when you take damage). Measured: the buff's time in your fights"):format(
        WH, R.FRIGID.id, R.FRIGID.pct, R.FRIGID.dur, WH, ib[2], ib[1], R.BARRIER_CD, R.FRIGID.shield) }
  end
  b.Other(rows, off, "Frost")

  -- cooldowns: what one use is worth (not in the DPS above)
  local cooldowns = {}
  local cdWhen = L"when Fingers of Frost is up, if ready"
  if tPoM then b.PoM(cooldowns, "Frostbolt", fbCast, rotDps, cdWhen) end
  if tAP then b.AP(cooldowns, rotDps, cdWhen) end

  -- the order to press things in (the WoWSims Forever Frost list)
  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  P("Evocation", L"at 5% mana or less, after a mana gem (mana is not in the calculation)")
  if tPoM or tAP then P(tPoM and tAP and "Presence of Mind, Arcane Power" or (tPoM and "Presence of Mind" or "Arcane Power"), cdWhen) end
  if tCS and coneOn then P("Cold Snap", L"right after Cone of Cold (it finishes its cooldown)") end
  if coneOn then P("Cone of Cold", L"at 5 stacks of Winter's Chill on the target") end
  if il then P("Ice Lance", L"right after the Frostbolt that uses the last Fingers of Frost charge") end
  if ib then P("Ice Barrier", L"before the pull, then when Frigid Power has 3 s or less left") end
  P("Frostbolt", L"otherwise")

  -- the notes
  notes[#notes + 1] = (L"How: the WoWSims Frost list is played out for %d minutes on one target, with the procs at their expected rate (the share of a proc builds up with every landed spell, and the proc comes at a whole one)."):format(SPAN / 60)
  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (several targets, running, mana and short fights are in it), the suggested one is the model's best order on one target."
  if tFoF then
    notes[#notes + 1] = (L"Fingers of Frost (%s%d, rank %s): a landed Frostbolt or Cone of Cold gives %d charge(s) with a %d%% chance%s; every damage spell uses one. A boss cannot be rooted, so this is the only way the target is Frozen (WoWSims). In the calculation %s procs a minute."):format(
      WH, R.FOF.id, tFoF.rank, fofCharges, Round(fofChance * 100),
      tFrostbite and L" (Frostbite's chance is part of this one, not added to it)" or "", F1(pr.proc * 60))
  else
    notes[#notes + 1] = L"Without Fingers of Frost the target is never Frozen on a boss (it cannot be rooted): Shatter and Ice Lance add nothing, as in WoWSims."
  end
  if tWC and not cone then notes[#notes + 1] = L"Winter's Chill raises Cone of Cold, which needs level 26." end
  if tCS and coneOn then
    local gap = pr.coc > 0 and 1 / pr.coc or 0
    if gap >= R.CONE_CD then
      notes[#notes + 1] = (L"Cold Snap: on one target Cone of Cold waits for 5 stacks of Winter's Chill (every %s s here), longer than its %d s cooldown, so finishing the cooldown adds nothing; it pays off on several targets."):format(F1(gap), R.CONE_CD)
    end
  end
  b.BookNote(notes, "Frostbolt", 11, R.FROSTBOLT_BOOK, fbBook, "Tome of Frostbolt XI", 10)
  notes[#notes + 1] = L"The calculation does not count mana: Evocation, the mana gem and the wand are not in it, and neither is Frost Channeling."
  notes[#notes + 1] = L"Not in the DPS above from the WoWSims list: the area part (3 or more targets: Blizzard, Cone of Cold and Ice Lance with Fingers of Frost), trinkets and the other cooldowns it uses when Fingers of Frost is up."
  notes[#notes + 1] = (L"Order: the WoWSims Forever Frost list (%s)."):format(R.MAGE_APL.frost)

  local parts = { "Frostbolt" }
  if il then parts[#parts + 1] = L"Ice Lance after the last Fingers of Frost charge" end
  if coneOn then parts[#parts + 1] = L"Cone of Cold at 5 Winter's Chill" end
  if ib then parts[#parts + 1] = L"Ice Barrier kept up" end
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  -- pro tips
  local tips = {}
  if il then
    tips[#tips + 1] = { title = L"Ice Lance only on a Frozen target",
      text = (L"Ice Lance does +300%% on a Frozen target, and Shatter adds %d%% crit there: cast it right after the Frostbolt that uses the last Fingers of Frost charge (%s%d)."):format(shatter, WH, R.ICE_LANCE[1][2]) }
  end
  if tFoF then
    tips[#tips + 1] = { level = "warn", title = L"A boss cannot be rooted",
      text = L"Roots do not make a boss Frozen: only Fingers of Frost does, as in WoWSims." }
  end
  if ib then
    tips[#tips + 1] = { title = L"Keep Ice Barrier up",
      text = (L"Ice Barrier gives Frigid Power: +%d%% to Frostbolt, Ice Lance and Cone of Cold for %d s (%s%d). Cast it before the pull, and again when it has 3 s or less left."):format(R.FRIGID.pct, R.FRIGID.dur, WH, R.FRIGID.id) }
  end

  return { spec = "Frost", dps = dps, now = now, fightSecs = b.T0, priority = priority, tips = tips, rows = rows, cooldowns = cooldowns,
    notes = notes, summary = summary, plan = pr, cast = cast, each = each, rotDps = rotDps, other = proc, off = off,
    nowRates = nowR, frigid = { plan = fpPlan, now = fpNow, pct = frigid }, fbCast = fbCast, critMult = critMult, land = land }
end

-- Arcane Missiles' missile as a rank row: { the missile's level, its id, base points, gain per level, last level }
local function MissileRow(r) return { r[8], r[3], r[4], r[5], r[6] } end
local function Cap(c) return math.max(0, math.min(c or 0, 100)) / 100 end

-- The chance that something one of these casts left on the target is still on it: casts =
-- { { time, chance it left it }, ... } in time order, each lasting dur from its time
local function Live(list, now, dur)
  local miss = 1
  for i = #list, 1, -1 do
    local e = list[i]
    if now - e[1] >= dur then break end
    miss = miss * (1 - e[2])
  end
  return 1 - miss
end

-- The landed Fire hits Combustion lasts (sim/mage/combustion.go): the crit starts at one stack, a
-- landed hit rolls at the stacks it finds and then adds one (up to max), a crit spends one of the
-- charges; c0 = the hits' own crit chance (0..1)
local function CombustionHits(c0, per, charges, max)
  local memo = {}
  local function E(k, j)
    if j <= 0 then return 0 end
    local key = k * 100 + j
    if memo[key] then return memo[key] end
    local p = math.min(1, c0 + per * k)
    local k2 = math.min(max, k + 1)
    local v
    if p >= 1 then v = 1 + E(k2, j - 1)
    elseif k2 == k then v = (1 + p * E(k, j - 1)) / math.max(p, 1e-6)
    else v = 1 + p * E(k2, j - 1) + (1 - p) * E(k2, j) end
    memo[key] = v
    return v
  end
  return E(1, charges)
end

---------------------------------------------------------------------------
-- Mage, Fire (WA-009b)
---------------------------------------------------------------------------
-- The WoWSims Forever deep Fire list played out: Pyroblast at 3 stacks of Heating Up, Fire Blast on
-- cooldown, Scorch while Fire Vulnerability is short of 5 stacks or has under 5 s left, an Arcane
-- Blast when its charge is gone, Arcane Missiles on Missile Barrage, Fireball when Fire Blast will
-- not be ready before it lands, Scorch otherwise. The talents' rules: sim/mage/talents_fire.go,
-- scorch.go, fireball.go, pyroblast.go, combustion.go, talents_arcane.go.
local function FireMage(ctx)
  local b = MageBase(ctx)
  if not b then return nil, L"the model gave no numbers" end
  local level, land, input = b.level, b.land, b.input
  local fbR, fbBook = b.Rank(R.FIREBALL, R.FIREBALL_BOOK)
  if not fbR then return nil, L"the model gave no numbers" end
  local notes = {}
  local function T(name) return Talent(ctx, name) end
  local tIncin, tAccel, tIgnite, tPyro, tImpFB = T("Incineration"), T("Accelerant"), T("Ignite"), T("Pyroblast"), T("Improved Fire Blast")
  local tIS, tHeat, tCM, tFP, tComb = T("Improved Scorch"), T("Heating Up"), T("Critical Mass"), T("Fire Power"), T("Combustion")
  local tAB, tMB, tAI, tAMind, tPoM, tAP = T("Arcane Blast"), T("Missile Barrage"), T("Arcane Impact"), T("Arcane Mind"), T("Presence of Mind"), T("Arcane Power")

  -- what the level and the talents give
  local blast = Rank(R.FIRE_BLAST, level)
  local scorch = Rank(R.SCORCH, level)
  local pyro = tPyro and tHeat and Rank(R.PYROBLAST, level)
  local ab = tAB and Rank(R.ARCANE_BLAST, level)
  local am, amBook
  if tMB then am, amBook = b.Rank(R.MISSILES, R.MISSILES_BOOK) end
  local mv = am and MissileRow(am)
  local fbCast = math.max(R.MAGE_GCD, fbR[6] - (tAccel and tAccel.vals[1] or 0))
  local blastCd = R.BLAST_CD - (tImpFB and tImpFB.vals[1] or 0)
  local incin = tIncin and (tIncin.vals[1] or 0) or 0
  local cmAdd = b.TalentCrit("fire", tCM and tCM.vals[1] or 0)
  local aiAdd = b.TalentCrit("arcane", tAI and tAI.vals[1] or 0)
  local cFire, cArc = b.crit.fire + cmAdd, b.crit.arcane + aiAdd
  local arcCritMult = 1.5 + 0.5 * (tAMind and tAMind.vals[2] or 0) / 100
  local ignite = tIgnite and (tIgnite.vals[1] or 0) / 100 or 0
  local igniteDur = tIgnite and (tIgnite.vals[2] or 4) or 4
  local isChance = tIS and (tIS.vals[1] or 0) / 100 or 0
  local fvPer = tIS and (tIS.vals[2] or 0) / 100 or 0
  local fvDur, fvMax = tIS and (tIS.vals[3] or 30) or 30, tIS and (tIS.vals[4] or 5) or 5
  local heatPct, heatMax = tHeat and (tHeat.vals[2] or 0) / 100 or 0, tHeat and (tHeat.vals[3] or 3) or 3
  local fpPer = tFP and (tFP.vals[1] or 0) / 100 or 0
  local mbAB, mbFb = tMB and (tMB.vals[1] or 0) / 100 or 0, tMB and (tMB.vals[2] or 0) / 100 or 0
  local chargeSp = R.CHARGES.pct / 100 * (input.int or 0)
  local pyroCast = math.max(R.MAGE_GCD, R.PYRO_CAST * (1 - heatPct * heatMax))
  local amTime = am and math.max(R.MAGE_GCD, am[7] * R.BARRAGE.tick) or 0
  local fbTick, fbDur = fbR[8], fbR[9]
  local pyroEvery = R.PYRO_DOT / R.PYRO_TICKS

  -- the WoWSims deep Fire list played out for 5 minutes (after 30 s to settle), with the procs at
  -- their expected rate: each landed spell adds its chance, and at a whole one the proc comes
  local WARM, SPAN = 30, 300
  local keys = { "pyro", "blast", "scorch", "ab", "am", "fb" }
  local n, dmg = {}, {}
  for _, k in ipairs(keys) do n[k], dmg[k] = 0, 0 end
  local part = { ignite = 0, fbBurn = 0, pyroBurn = 0 }
  local t, blastReady = 0, 0
  local heat, heatAcc = 0, 0
  local fv, fvAcc, fvEnd = 0, 0, -1
  local ch, chEnd = 0, -1
  local mbAcc, mbUp = 0, false
  local igList, fbList, pyList = {}, {}, {}
  local acc = { fv = 0, fp = 0, ch = 0, n = 0, hit = 0, crit = 0, fire = 0 }
  local function Expire(now)
    if now > fvEnd then fv = 0 end
    if now >= chEnd then ch = 0 end
  end
  local function Count(k, now, d)
    if now >= WARM then n[k] = n[k] + 1 dmg[k] = dmg[k] + d end
  end
  local function Heat(x)
    if not pyro then return end
    heatAcc = heatAcc + x
    while heatAcc >= 1 do heatAcc = heatAcc - 1 heat = math.min(heatMax, heat + 1) end
  end
  local function Barrage(x)
    if not am or mbUp then return end
    mbAcc = mbAcc + x
    if mbAcc >= 1 then mbAcc = mbAcc - 1 mbUp = true end
  end
  -- a Fire spell's hit at now: Fire Vulnerability's stacks, Fire Power's count of your Fire effects
  -- (Fire Vulnerability, Ignite, the Fireball and Pyroblast burns, up to 4), Arcane Instability
  local function Fire(k, now, base, coef, critPct)
    local count = (fv > 0 and 1 or 0) + (ignite > 0 and Live(igList, now, igniteDur) or 0) + Live(fbList, now, fbDur) + Live(pyList, now, R.PYRO_DOT)
    count = math.min(4, count)
    local M = (1 + fvPer * fv) * (1 + fpPer * count) * b.dmgMult
    local sp = b.sp.fire + chargeSp * ch
    local H = (base + coef * sp) * M
    local c = Cap(critPct)
    local d = land * H * (1 + c * 0.5)
    local ig = land * c * H * 1.5 * ignite
    if now >= WARM then
      n[k] = n[k] + 1 dmg[k] = dmg[k] + d + ig
      part.ignite = part.ignite + ig
      acc.fv, acc.fp, acc.ch, acc.n = acc.fv + fv, acc.fp + count, acc.ch + ch, acc.n + 1
      acc.hit, acc.crit = acc.hit + H, acc.crit + c
    end
    if ignite > 0 then igList[#igList + 1] = { now, land * c } end
    return M, c, sp
  end
  local function Scorch(now)
    local done = now + R.SCORCH_CAST
    Expire(done)
    local _, c = Fire("scorch", done, Amt(scorch, level), R.SCORCH_SP, cFire + incin)
    Heat(land * c)
    if tIS then
      fvAcc = fvAcc + land * isChance
      if fvAcc >= 1 then fvAcc = fvAcc - 1 fv = math.min(fvMax, fv + 1) fvEnd = done + fvDur end
    end
    return done
  end
  local function ArcCrit(c) return 1 + Cap(c) * (arcCritMult - 1) end
  while t < WARM + SPAN do
    Expire(t)
    if pyro and heat >= heatMax then
      local done = t + pyroCast
      Expire(done)
      local M, c, sp = Fire("pyro", done, Amt(pyro, level), 1, cFire)
      pyList[#pyList + 1] = { done, land, M, c, sp, done >= WARM }
      heat = 0
      t = done
    elseif blast and t >= blastReady then
      local _, c = Fire("blast", t, Amt(blast, level), R.BLAST_SP, cFire + incin)
      Heat(land * (1 + c))
      blastReady = t + blastCd
      t = t + R.MAGE_GCD
    elseif scorch and tIS and (fv < fvMax or fvEnd - t < R.FIRE_VULN.recast) then
      t = Scorch(t)
    elseif ab and t + R.AB_CAST > chEnd then
      local done = t + R.AB_CAST
      Expire(done)
      if done >= chEnd then ch, chEnd = 0, done + R.CHARGES.dur end
      ch = math.min(R.CHARGES.max, ch + 1)
      Count("ab", done, land * (Amt(ab, level) + R.AB_SP * (b.sp.arcane + chargeSp * ch)) * ArcCrit(cArc + incin) * b.dmgMult)
      Barrage(land * mbAB)
      t = done
    elseif am and mbUp then
      Count("am", t, am[7] * land * (Amt(mv, level) + R.AM_SP * (b.sp.arcane + chargeSp * ch)) * ArcCrit(cArc) * b.dmgMult)
      mbUp = false
      t = t + amTime
    elseif not scorch or not blast or blastReady - t >= fbCast then
      local done = t + fbCast
      Expire(done)
      local M, c = Fire("fb", done, Amt(fbR, level), fbR[7], cFire)
      fbList[#fbList + 1] = { done, land, M, c, 0, done >= WARM }
      Heat(land * c)
      Barrage(land * mbFb)
      t = done
    else
      t = Scorch(t)
    end
  end
  -- the burns: one of each on the target, so a new Fireball (Pyroblast) ends the old one's burn
  for i, e in ipairs(fbList) do
    if e[6] then
      local nxt = fbList[i + 1]
      local ticks = math.floor(math.min(fbDur, nxt and nxt[1] - e[1] or fbDur) / 2 + 1e-9)
      local d = land * ticks * fbTick * e[3] * (1 + e[4] * 0.5)
      dmg.fb, part.fbBurn = dmg.fb + d, part.fbBurn + d
    end
  end
  for i, e in ipairs(pyList) do
    if e[6] then
      local nxt = pyList[i + 1]
      local ticks = math.min(R.PYRO_TICKS, math.floor(math.min(R.PYRO_DOT, nxt and nxt[1] - e[1] or R.PYRO_DOT) / pyroEvery + 1e-9))
      local d = land * ticks * (pyro[6] + R.PYRO_TICK_SP * e[5]) * e[3] * (1 + e[4] * 0.5)
      dmg.pyro, part.pyroBurn = dmg.pyro + d, part.pyroBurn + d
    end
  end

  -- per cast (a spell the play-through never cast: one cast without the debuffs)
  local single = {
    pyro = pyro and land * (Amt(pyro, level) + b.sp.fire) * (1 + Cap(cFire) * 0.5) * b.dmgMult or 0,
    blast = blast and land * (Amt(blast, level) + R.BLAST_SP * b.sp.fire) * (1 + Cap(cFire + incin) * 0.5) * b.dmgMult or 0,
    scorch = scorch and land * (Amt(scorch, level) + R.SCORCH_SP * b.sp.fire) * (1 + Cap(cFire + incin) * 0.5) * b.dmgMult or 0,
    ab = ab and land * (Amt(ab, level) + R.AB_SP * (b.sp.arcane + chargeSp)) * ArcCrit(cArc + incin) * b.dmgMult or 0,
    am = am and am[7] * land * (Amt(mv, level) + R.AM_SP * b.sp.arcane) * ArcCrit(cArc) * b.dmgMult or 0,
    fb = land * (Amt(fbR, level) + fbR[7] * b.sp.fire) * (1 + Cap(cFire) * 0.5) * b.dmgMult,
  }
  local pr, each, total = {}, {}, 0
  for _, k in ipairs(keys) do
    pr[k] = n[k] / SPAN
    each[k] = n[k] > 0 and dmg[k] / n[k] or single[k]
    total = total + dmg[k]
  end
  local rotDps = total / SPAN
  local avg = { fv = acc.n > 0 and acc.fv / acc.n or 0, fp = acc.n > 0 and acc.fp / acc.n or 0, ch = acc.n > 0 and acc.ch / acc.n or 0 }
  local igniteShare = total > 0 and part.ignite / total or 0

  -- your fights at the same model
  local own = { Fireball = true, ["Fireball (dot)"] = true }
  if blast then own["Fire Blast"] = true end
  if scorch then own.Scorch = true end
  if pyro then own.Pyroblast, own["Pyroblast (dot)"] = true, true end
  if ab then own["Arcane Blast"] = true end
  if am then own["Arcane Missiles"] = true end
  if ignite > 0 then own.Ignite = true end
  local off, proc = b.Split(own)
  local dps = rotDps + proc
  local nowR, now
  if b.measured then
    nowR = { fb = b.Rate("Fireball"), blast = blast and b.Rate("Fire Blast") or nil, scorch = scorch and b.Rate("Scorch") or nil,
      pyro = pyro and b.Rate("Pyroblast") or nil, ab = ab and b.Rate("Arcane Blast") or nil, am = am and b.Casts("Arcane Missiles", am[7]) or nil }
    now = proc + off
    for k, r in pairs(nowR) do now = now + r * each[k] end
  end

  -- per ability: suggested, measured, the DPS between them
  local rows = {}
  local function Pct(x) return F1(x * 100) .. "%" end
  local outFire = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(math.min(cFire, 100)), F1(1.5))
  local outArc = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(math.min(cArc, 100)), F1(arcCritMult))
  local incinText = incin > 0 and (L", +%d%% (Incineration)"):format(incin) or ""
  local igniteText = ignite > 0 and (L"; Ignite %d%% of a crit"):format(Round(ignite * 100)) or ""
  if pyro then
    b.Row(rows, pr, nowR, each, "pyro", "Pyroblast", L"%s, at 3 stacks of Heating Up",
      (L"%s%d (from level %d): %s, 100%% of spell power; a %s s cast at %d stacks of Heating Up (%d s without); burns %d + %s of spell power every %d s for %d s (a new Pyroblast ends the old burn); %s%s"):format(
        WH, pyro[2], pyro[1], AmtText(pyro, level), F1(pyroCast), heatMax, R.PYRO_CAST, pyro[6], Pct(R.PYRO_TICK_SP), pyroEvery, R.PYRO_DOT, outFire, igniteText))
  end
  if blast then
    b.Row(rows, pr, nowR, each, "blast", "Fire Blast", L"%s, whenever it is ready",
      (L"%s%d (from level %d): %s, %s of spell power; instant, %s s cooldown%s; %s%s%s"):format(
        WH, blast[2], blast[1], AmtText(blast, level), Pct(R.BLAST_SP), F1(blastCd),
        tImpFB and (L" (Improved Fire Blast rank %s: −%s s)"):format(tImpFB.rank, F1(tImpFB.vals[1] or 0)) or "", outFire, incinText, igniteText))
  end
  if scorch then
    b.Row(rows, pr, nowR, each, "scorch", "Scorch",
      tIS and L"%s, while Fire Vulnerability is short of 5 stacks or has under 5 s left, and when Fire Blast would be ready during a Fireball" or L"%s, when Fire Blast would be ready during a Fireball",
      (L"%s%d (from level %d): %s, %s of spell power; %s s cast; %s%s%s%s"):format(
        WH, scorch[2], scorch[1], AmtText(scorch, level), Pct(R.SCORCH_SP), F1(R.SCORCH_CAST), outFire, incinText, igniteText,
        tIS and (L"; a landed one gives a stack of Fire Vulnerability (%s%d) with a %d%% chance: +%d%% Fire damage a stack, up to %d, for %d s (Improved Scorch rank %s)"):format(
          WH, R.FIRE_VULN.id, Round(isChance * 100), Round(fvPer * 100), fvMax, fvDur, tIS.rank) or ""))
  end
  if ab then
    b.Row(rows, pr, nowR, each, "ab", "Arcane Blast", L"%s, when the Arcane Charges are gone or will be before it lands",
      (L"%s%d (from level %d): %s, %s of spell power; %s s cast; it first adds an Arcane Charge (%s%d): +%s spell damage (%d%% of your %d Intellect) for every school for %d s; %s%s"):format(
        WH, ab[2], ab[1], AmtText(ab, level), Pct(R.AB_SP), F1(R.AB_CAST), WH, R.CHARGES.id, F1(chargeSp), R.CHARGES.pct, Round(input.int or 0), R.CHARGES.dur, outArc, incinText))
  end
  if am then
    b.Row(rows, pr, nowR, each, "am", "Arcane Missiles", L"%s, when Missile Barrage is up",
      (L"%s%d (from level %d%s): %d missiles, each %s, %s of spell power; with Missile Barrage (%s%d) one every 0.5 s (%s s); %s"):format(
        WH, am[2], am[1], amBook and L", a book" or "", am[7], AmtText(mv, level), Pct(R.AM_SP), WH, R.BARRAGE.id, F1(amTime), outArc))
  end
  b.Row(rows, pr, nowR, each, "fb", "Fireball", blast and L"%s, when Fire Blast will not be ready before it lands" or L"%s, whenever nothing above is due",
    (L"%s%d (from level %d%s): %s, %s of spell power (WoWSims spell data); %s s cast%s; burns %d every 2 s for %d s, no spell power (a new Fireball ends the old burn); %s%s"):format(
      WH, fbR[2], fbR[1], fbBook and L", a book" or "", AmtText(fbR, level), Pct(fbR[7]), F1(fbCast),
      tAccel and (L" (Accelerant rank %s: −%s s)"):format(tAccel.rank, F1(tAccel.vals[1] or 0)) or "", fbTick, fbDur, outFire, igniteText))
  b.Other(rows, off, "deep Fire")

  -- cooldowns: what one use is worth (not in the DPS above)
  local cooldowns = {}
  local cdWhen = tIS and L"at 5 stacks of Fire Vulnerability, if ready" or L"whenever it is ready"
  local combust
  if tComb then
    local per, charges = (tComb.vals[1] or 0) / 100, tComb.vals[2] or 3
    local c0 = acc.n > 0 and acc.crit / acc.n or Cap(cFire)
    local hits = CombustionHits(c0, per, charges, R.COMBUSTION.stacks)
    local extra = math.max(0, charges - c0 * hits)
    local hm = acc.n > 0 and acc.hit / acc.n or 0
    local gain = extra * hm * (0.5 + 1.5 * ignite)
    combust = { hits = hits, extra = extra, value = gain }
    cooldowns[#cooldowns + 1] = { name = "Combustion", value = gain, plan = cdWhen .. (L": +%d damage"):format(Round(gain)), measured = b.Used("Combustion"),
      from = (L"%s%d: +%d%% Fire crit at once and +%d%% more for every landed Fire hit (up to %d stacks) until %d crits; 3 min cooldown from then. Here it lasts %s hits and adds %s crits; a crit adds half a hit (%s on average here)%s"):format(
        WH, R.COMBUSTION.id, Round(per * 100), Round(per * 100), R.COMBUSTION.stacks, charges, F1(hits), F1(extra), F1(hm),
        ignite > 0 and (L" and %d%% of a hit through Ignite"):format(Round(ignite * 150)) or "") }
  end
  if tPoM then b.PoM(cooldowns, "Fireball", fbCast, rotDps, cdWhen) end
  if tAP then b.AP(cooldowns, rotDps, cdWhen) end

  -- the order to press things in (the WoWSims Forever deep Fire list)
  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  P("Evocation", L"when your mana is below a Pyroblast's cost (mana is not in the calculation)")
  local cds = {}
  if tComb then cds[#cds + 1] = "Combustion" end
  if tPoM then cds[#cds + 1] = "Presence of Mind" end
  if tAP then cds[#cds + 1] = "Arcane Power" end
  if #cds > 0 then P(table.concat(cds, ", "), cdWhen) end
  if pyro then P("Pyroblast", L"at 3 stacks of Heating Up") end
  if blast then P("Fire Blast", L"whenever it is ready") end
  if scorch and tIS then P("Scorch", L"while Fire Vulnerability is short of 5 stacks or has under 5 s left") end
  if ab then P("Arcane Blast", L"when the Arcane Charges are gone or will be before it lands") end
  if am then P("Arcane Missiles", L"when Missile Barrage is up") end
  if scorch and blast then
    P("Fireball", L"when Fire Blast will not be ready before it lands")
    P("Scorch", L"otherwise")
  else
    P("Fireball", L"otherwise")
  end

  -- the notes
  notes[#notes + 1] = (L"How: the WoWSims deep Fire list is played out for %d minutes on one target, with the procs at their expected rate (the share of a proc builds up with every landed spell, and the proc comes at a whole one)."):format(SPAN / 60)
  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (several targets, running, mana and short fights are in it), the suggested one is the model's best order on one target."
  if pyro then
    notes[#notes + 1] = (L"Heating Up (%s%d): a Fire Blast that lands gives a stack and its crit one more; a crit of Fireball or Scorch gives one; at %d the Pyroblast is a %s s cast. In the calculation %s Pyroblasts a minute."):format(
      WH, R.HEATING.talent, heatMax, F1(pyroCast), F1(pr.pyro * 60))
  elseif tPyro then
    notes[#notes + 1] = L"Pyroblast without Heating Up is a 6 s cast: the WoWSims list casts it only at 3 stacks of Heating Up, so it is not in the calculation."
  end
  if tIS then
    notes[#notes + 1] = (L"Fire Vulnerability: on average %s stacks on the target when a Fire spell hits (+%s%% Fire damage)."):format(F1(avg.fv), F1(avg.fv * fvPer * 100))
  elseif scorch then
    notes[#notes + 1] = L"Without Improved Scorch, Scorch is only the short spell for when Fire Blast would be ready during a Fireball (the WoWSims list counts on Improved Scorch)."
  end
  if tFP then
    notes[#notes + 1] = (L"Fire Power (rank %s): on average %s of your Fire effects on the target (Fire Vulnerability, Ignite, the Fireball and Pyroblast burns; up to 4): +%s%% Fire damage."):format(
      tFP.rank, F1(avg.fp), F1(avg.fp * fpPer * 100))
  end
  if ignite > 0 then
    notes[#notes + 1] = (L"Ignite (rank %s): %d%% of every Fire crit's damage over %d s, rolling into one burn that no modifier raises again; %d%% of the damage above (it is in the Fire spells' damage per cast)."):format(
      tIgnite.rank, Round(ignite * 100), igniteDur, Round(igniteShare * 100))
  end
  if tCM then
    notes[#notes + 1] = cmAdd > 0 and (L"Critical Mass: +%s%% fire crit added (the game's fire crit is not that much higher than its frost crit, so the character sheet does not include it)."):format(F1(cmAdd))
      or L"Critical Mass: the game's fire crit is that much higher than its frost crit, so the character sheet already includes it."
  end
  if tAI and (ab or am) then
    notes[#notes + 1] = aiAdd > 0 and (L"Arcane Impact: +%s%% arcane crit added (the game's arcane crit is not that much higher than its frost crit, so the character sheet does not include it)."):format(F1(aiAdd))
      or L"Arcane Impact: the game's arcane crit is that much higher than its frost crit, so the character sheet already includes it."
  end
  if ab then
    notes[#notes + 1] = input.int and (L"Arcane Charges: +%s spell damage each (%d%% of your %d Intellect) for every school; on average %s on when a Fire spell hits."):format(
      F1(chargeSp), R.CHARGES.pct, Round(input.int), F1(avg.ch))
      or L"Arcane Charges: the client gave no Intellect, so their spell damage is not counted."
  end
  b.BookNote(notes, "Fireball", 12, R.FIREBALL_BOOK, fbBook, "Tome of Fireball XII", 11)
  if am then b.BookNote(notes, "Arcane Missiles", 8, R.MISSILES_BOOK, amBook, "Tome of Arcane Missiles VIII", 7) end
  notes[#notes + 1] = L"The calculation does not count mana: Evocation, the mana gem, the wand and Master of Elements are not in it."
  notes[#notes + 1] = L"Not in the DPS above from the WoWSims list: the Pyroblast cast before the pull, the area part, trinkets and the racial cooldowns."
  notes[#notes + 1] = L"WoWSims also has a Frostfire Bolt list (ffb, for Frostfire talents); it is not modelled here."
  notes[#notes + 1] = (L"Order: the WoWSims Forever deep Fire list (%s)."):format(R.MAGE_APL.fire)

  local parts = {}
  if pyro then parts[#parts + 1] = L"Pyroblast at 3 Heating Up" end
  if blast then parts[#parts + 1] = L"Fire Blast on cooldown" end
  if scorch and tIS then parts[#parts + 1] = L"Scorch for 5 Fire Vulnerability" end
  parts[#parts + 1] = "Fireball"
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  -- pro tips
  local tips = {}
  if pyro then
    tips[#tips + 1] = { title = L"Pyroblast only at 3 Heating Up",
      text = (L"At %d stacks of Heating Up Pyroblast is a %s s cast, without them 6 s: the WoWSims list waits for the stacks. A landed Fire Blast gives a stack, its crit one more."):format(heatMax, F1(pyroCast)) }
  end
  if scorch and tIS then
    tips[#tips + 1] = { title = L"5 stacks of Fire Vulnerability",
      text = (L"Scorch keeps Fire Vulnerability at 5 stacks; renew it with 5 s or less left. On average +%s%% Fire damage in the calculation."):format(F1(avg.fv * fvPer * 100)) }
  end
  if ignite > 0 then
    tips[#tips + 1] = { title = L"Ignite",
      text = (L"Every Fire crit leaves %d%% of its damage as a burn: %d%% of your damage in the calculation, so every point of crit also feeds Ignite."):format(Round(ignite * 100), Round(igniteShare * 100)) }
  end

  return { spec = "Fire", dps = dps, now = now, fightSecs = b.T0, priority = priority, tips = tips, rows = rows, cooldowns = cooldowns,
    notes = notes, summary = summary, plan = pr, each = each, rotDps = rotDps, other = proc, off = off, nowRates = nowR,
    fbCast = fbCast, pyroCast = pyroCast, blastCd = blastCd, land = land, avg = avg, part = part, igniteShare = igniteShare,
    combustion = combust, crit = { fire = cFire, arcane = cArc } }
end

---------------------------------------------------------------------------
-- Mage, Arcane (WA-009a)
---------------------------------------------------------------------------
-- The WoWSims Forever Arcane list played out: Arcane Missiles on Missile Barrage, Arcane Wrath on
-- cooldown (Presence of Mind before it), Fire Blast on cooldown, Arcane Blast otherwise. The rules:
-- sim/mage/arcane_blast.go, arcane_charge.go, arcane_wrath.go, arcane_missiles.go, talents_arcane.go.
local function ArcaneMage(ctx)
  local b = MageBase(ctx)
  if not b then return nil, L"the model gave no numbers" end
  local level, land, input = b.level, b.land, b.input
  local function T(name) return Talent(ctx, name) end
  local tAB = T("Arcane Blast")
  local ab = tAB and Rank(R.ARCANE_BLAST, level)
  if not ab then return nil, L"the WoWSims Arcane list is built on the Arcane Blast talent" end
  local tAW, tMB, tAI, tAMind, tPoM, tAP = T("Arcane Wrath"), T("Missile Barrage"), T("Arcane Impact"), T("Arcane Mind"), T("Presence of Mind"), T("Arcane Power")
  local tAccel, tIncin, tIgnite, tImpFB, tCM = T("Accelerant"), T("Incineration"), T("Ignite"), T("Improved Fire Blast"), T("Critical Mass")
  local notes = {}

  -- what the level and the talents give
  local aw = tAW and Rank(R.ARCANE_WRATH, level)
  local am, amBook
  if tMB then am, amBook = b.Rank(R.MISSILES, R.MISSILES_BOOK) end
  local mv = am and MissileRow(am)
  local blast = Rank(R.FIRE_BLAST, level)
  local awCast = math.max(R.MAGE_GCD, R.AW_CAST - (tAccel and tAccel.vals[1] or 0))
  local blastCd = R.BLAST_CD - (tImpFB and tImpFB.vals[1] or 0)
  local incin = tIncin and (tIncin.vals[1] or 0) or 0
  local aiAdd = b.TalentCrit("arcane", tAI and tAI.vals[1] or 0)
  local cmAdd = b.TalentCrit("fire", tCM and tCM.vals[1] or 0)
  local cArc, cFire = b.crit.arcane + aiAdd, b.crit.fire + cmAdd
  local arcCritMult = 1.5 + 0.5 * (tAMind and tAMind.vals[2] or 0) / 100
  local ignite = tIgnite and (tIgnite.vals[1] or 0) / 100 or 0
  local mbAB, mbAW = tMB and (tMB.vals[1] or 0) / 100 or 0, tMB and (tMB.vals[2] or 0) / 100 or 0
  local chargeSp = R.CHARGES.pct / 100 * (input.int or 0)
  local maxMana = (input.maxMana or 0) > 0 and input.maxMana or nil
  local manaSp = R.AW_MANA / 100 * (maxMana or 0)
  local amTime = am and math.max(R.MAGE_GCD, am[7] * R.BARRAGE.tick) or 0
  local function ArcCrit(c) return 1 + Cap(c) * (arcCritMult - 1) end

  -- the list played out for 5 minutes (after 30 s to settle); Missile Barrage at its expected rate
  local WARM, SPAN = 30, 300
  local keys = { "am", "aw", "blast", "ab" }
  local n, dmg = {}, {}
  for _, k in ipairs(keys) do n[k], dmg[k] = 0, 0 end
  local t, awReady, blastReady = 0, 0, 0
  local ch, chEnd = 0, -1
  local mbAcc, mbUp = 0, false
  local chSum, chN = 0, 0
  local function Count(k, now, d)
    if now >= WARM then n[k] = n[k] + 1 dmg[k] = dmg[k] + d chSum, chN = chSum + ch, chN + 1 end
  end
  local function Expire(now) if now >= chEnd then ch = 0 end end
  local function Barrage(x)
    if not am or mbUp then return end
    mbAcc = mbAcc + x
    if mbAcc >= 1 then mbAcc = mbAcc - 1 mbUp = true end
  end
  while t < WARM + SPAN do
    Expire(t)
    if am and mbUp then
      Count("am", t, am[7] * land * (Amt(mv, level) + R.AM_SP * (b.sp.arcane + chargeSp * ch)) * ArcCrit(cArc) * b.dmgMult)
      mbUp = false
      t = t + amTime
    elseif aw and t >= awReady then
      local done = t + awCast
      Expire(done)
      Count("aw", done, land * (Amt(aw, level) + (b.sp.arcane + chargeSp * ch + manaSp)) * ArcCrit(cArc) * b.dmgMult)
      Barrage(land * mbAW)
      awReady = done + R.AW_CD
      t = done
    elseif blast and t >= blastReady then
      local H = (Amt(blast, level) + R.BLAST_SP * (b.sp.fire + chargeSp * ch)) * b.dmgMult
      local c = Cap(cFire + incin)
      Count("blast", t, land * H * (1 + c * 0.5) + land * c * H * 1.5 * ignite)
      blastReady = t + blastCd
      t = t + R.MAGE_GCD
    else
      local done = t + R.AB_CAST
      Expire(done)
      if done >= chEnd then ch, chEnd = 0, done + R.CHARGES.dur end
      ch = math.min(R.CHARGES.max, ch + 1)
      Count("ab", done, land * (Amt(ab, level) + R.AB_SP * (b.sp.arcane + chargeSp * ch)) * ArcCrit(cArc + incin) * b.dmgMult)
      Barrage(land * mbAB)
      t = done
    end
  end
  local single = {
    am = am and am[7] * land * (Amt(mv, level) + R.AM_SP * b.sp.arcane) * ArcCrit(cArc) * b.dmgMult or 0,
    aw = aw and land * (Amt(aw, level) + b.sp.arcane + manaSp) * ArcCrit(cArc) * b.dmgMult or 0,
    blast = blast and land * (Amt(blast, level) + R.BLAST_SP * b.sp.fire) * (1 + Cap(cFire + incin) * (0.5 + 1.5 * ignite)) * b.dmgMult or 0,
    ab = land * (Amt(ab, level) + R.AB_SP * (b.sp.arcane + chargeSp)) * ArcCrit(cArc + incin) * b.dmgMult,
  }
  local pr, each, total = {}, {}, 0
  for _, k in ipairs(keys) do
    pr[k] = n[k] / SPAN
    each[k] = n[k] > 0 and dmg[k] / n[k] or single[k]
    total = total + dmg[k]
  end
  local rotDps = total / SPAN
  local chAvg = chN > 0 and chSum / chN or 0

  -- your fights at the same model
  local own = { ["Arcane Blast"] = true }
  if aw then own["Arcane Wrath"] = true end
  if am then own["Arcane Missiles"] = true end
  if blast then own["Fire Blast"] = true end
  if ignite > 0 then own.Ignite = true end
  local off, proc = b.Split(own)
  local dps = rotDps + proc
  local nowR, now
  if b.measured then
    nowR = { ab = b.Rate("Arcane Blast"), aw = aw and b.Rate("Arcane Wrath") or nil, blast = blast and b.Rate("Fire Blast") or nil,
      am = am and b.Casts("Arcane Missiles", am[7]) or nil }
    now = proc + off
    for k, r in pairs(nowR) do now = now + r * each[k] end
  end

  -- per ability
  local rows = {}
  local function Pct(x) return F1(x * 100) .. "%" end
  local outArc = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(math.min(cArc, 100)), F1(arcCritMult))
  local outFire = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(math.min(cFire + incin, 100)), F1(1.5))
  if am then
    b.Row(rows, pr, nowR, each, "am", "Arcane Missiles", L"%s, when Missile Barrage is up",
      (L"%s%d (from level %d%s): %d missiles, each %s, %s of spell power; with Missile Barrage (%s%d) one every 0.5 s (%s s); %s"):format(
        WH, am[2], am[1], amBook and L", a book" or "", am[7], AmtText(mv, level), Pct(R.AM_SP), WH, R.BARRAGE.id, F1(amTime), outArc))
  end
  if aw then
    b.Row(rows, pr, nowR, each, "aw", "Arcane Wrath", L"%s, whenever it is ready",
      (L"%s%d (from level %d): %s, 100%% of spell power and of 5%% of your maximum mana (+%d); a %s s cast%s, %d s cooldown; %s"):format(
        WH, aw[2], aw[1], AmtText(aw, level), Round(manaSp), F1(awCast),
        tAccel and (L" (Accelerant rank %s: −%s s)"):format(tAccel.rank, F1(tAccel.vals[1] or 0)) or "", R.AW_CD, outArc))
  end
  if blast then
    b.Row(rows, pr, nowR, each, "blast", "Fire Blast", L"%s, whenever it is ready",
      (L"%s%d (from level %d): %s, %s of spell power; instant, %s s cooldown%s; %s%s"):format(
        WH, blast[2], blast[1], AmtText(blast, level), Pct(R.BLAST_SP), F1(blastCd),
        tImpFB and (L" (Improved Fire Blast rank %s: −%s s)"):format(tImpFB.rank, F1(tImpFB.vals[1] or 0)) or "", outFire,
        ignite > 0 and (L"; Ignite %d%% of a crit"):format(Round(ignite * 100)) or ""))
  end
  b.Row(rows, pr, nowR, each, "ab", "Arcane Blast", L"%s, whenever nothing above is due",
    (L"%s%d (from level %d): %s, %s of spell power; %s s cast; it first adds an Arcane Charge (%s%d): +%s spell damage (%d%% of your %d Intellect) for every school for %d s; %s%s"):format(
      WH, ab[2], ab[1], AmtText(ab, level), Pct(R.AB_SP), F1(R.AB_CAST), WH, R.CHARGES.id, F1(chargeSp), R.CHARGES.pct, Round(input.int or 0), R.CHARGES.dur, outArc,
      incin > 0 and (L", +%d%% (Incineration)"):format(incin) or ""))
  b.Other(rows, off, "Arcane")

  -- cooldowns
  local cooldowns = {}
  if tPoM and aw then b.PoM(cooldowns, "Arcane Wrath", awCast, rotDps, L"right before Arcane Wrath, if both are ready") end
  if tAP then b.AP(cooldowns, rotDps, am and L"when Missile Barrage is up or Arcane Wrath is ready, if ready" or L"whenever it is ready") end

  -- the order to press things in (the WoWSims Forever Arcane list)
  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  P("Evocation", L"at 10% mana or less (mana is not in the calculation)")
  if tAP then P("Arcane Power", am and L"when Missile Barrage is up or Arcane Wrath is ready, if ready" or L"whenever it is ready") end
  if am then P("Arcane Missiles", L"when Missile Barrage is up") end
  if aw then
    if tPoM then P("Presence of Mind", L"right before Arcane Wrath, if both are ready") end
    P("Arcane Wrath", L"whenever it is ready")
  end
  if blast then P("Fire Blast", L"whenever it is ready") end
  P("Arcane Blast", L"otherwise")

  -- the notes
  notes[#notes + 1] = (L"How: the WoWSims Arcane list is played out for %d minutes on one target, with Missile Barrage at its expected rate (the share of a proc builds up with every landed spell, and the proc comes at a whole one)."):format(SPAN / 60)
  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (several targets, running, mana and short fights are in it), the suggested one is the model's best order on one target."
  notes[#notes + 1] = input.int and (L"Arcane Charges: +%s spell damage each (%d%% of your %d Intellect) for every school; they build up to 4 and go %d s after the first (nothing renews them); on average %s on in the calculation."):format(
      F1(chargeSp), R.CHARGES.pct, Round(input.int), R.CHARGES.dur, F1(chAvg))
    or L"Arcane Charges: the client gave no Intellect, so their spell damage is not counted."
  if aw then
    notes[#notes + 1] = maxMana and (L"Arcane Wrath: 5%% of your %d maximum mana (+%d) counts as its spell damage."):format(Round(maxMana), Round(manaSp))
      or L"Arcane Wrath: the client gave no maximum mana, so the 5% of it that counts as its spell damage is not counted."
  end
  if am then
    notes[#notes + 1] = (L"Missile Barrage (rank %s): %d%% from a landed Arcane Blast, %d%% from Arcane Wrath; in the calculation %s Arcane Missiles a minute."):format(
      tMB.rank, Round(mbAB * 100), Round(mbAW * 100), F1(pr.am * 60))
  else
    notes[#notes + 1] = L"Without Missile Barrage the WoWSims Arcane list casts no Arcane Missiles."
  end
  if tAMind then notes[#notes + 1] = (L"Arcane Mind (rank %s): an Arcane crit does %s×."):format(tAMind.rank, F1(arcCritMult)) end
  if tAI then
    notes[#notes + 1] = aiAdd > 0 and (L"Arcane Impact: +%s%% arcane crit added (the game's arcane crit is not that much higher than its frost crit, so the character sheet does not include it)."):format(F1(aiAdd))
      or L"Arcane Impact: the game's arcane crit is that much higher than its frost crit, so the character sheet already includes it."
  end
  if am then b.BookNote(notes, "Arcane Missiles", 8, R.MISSILES_BOOK, amBook, "Tome of Arcane Missiles VIII", 7) end
  notes[#notes + 1] = L"The calculation does not count mana, and on this list it matters most: every Arcane Charge makes Arcane Blast cost 100% more, and WoWSims casts Evocation at 10% mana. Long fights can run dry."
  notes[#notes + 1] = L"Not in the DPS above from the WoWSims list: the Arcane Wrath cast before the pull, the area part, trinkets and the other cooldowns it uses when Missile Barrage is up or Arcane Wrath is ready."
  notes[#notes + 1] = L"WoWSims also has an Arcane and Fire list (arcaneFireFill, for other talents); it is not modelled here."
  notes[#notes + 1] = (L"Order: the WoWSims Forever Arcane list (%s)."):format(R.MAGE_APL.arcane)

  local parts = { "Arcane Blast" }
  if aw then parts[#parts + 1] = L"Arcane Wrath on cooldown" end
  if am then parts[#parts + 1] = L"Arcane Missiles on Missile Barrage" end
  if blast then parts[#parts + 1] = L"Fire Blast on cooldown" end
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  -- pro tips
  local tips = {}
  tips[#tips + 1] = { level = "warn", title = L"Watch your mana",
    text = L"The calculation does not count mana, and on this list it matters most: every Arcane Charge makes Arcane Blast cost 100% more, and WoWSims casts Evocation at 10% mana. Long fights can run dry." }
  if am then
    tips[#tips + 1] = { title = L"Arcane Missiles only on Missile Barrage",
      text = (L"Missile Barrage (rank %s) comes from %d%% of your landed Arcane Blasts and %d%% of your Arcane Wraths: without it the WoWSims list casts no Arcane Missiles."):format(tMB.rank, Round(mbAB * 100), Round(mbAW * 100)) }
  end
  if aw and maxMana then
    tips[#tips + 1] = { title = L"Arcane Wrath grows with your mana",
      text = (L"5%% of your maximum mana counts as its spell damage: +%d now."):format(Round(manaSp)) }
  end

  return { spec = "Arcane", dps = dps, now = now, fightSecs = b.T0, priority = priority, tips = tips, rows = rows, cooldowns = cooldowns,
    notes = notes, summary = summary, plan = pr, each = each, rotDps = rotDps, other = proc, off = off, nowRates = nowR,
    awCast = awCast, land = land, charges = chAvg, manaSp = manaSp, crit = { arcane = cArc, fire = cFire }, critMult = arcCritMult }
end

---------------------------------------------------------------------------
-- Hunter: Beast Mastery (WA-011a), Marksmanship (WA-011b), Survival (WA-011c)
---------------------------------------------------------------------------
-- WoWSims Forever's spell rows (sim/core/spelldata/spells_auto_gen.go: level, base points, cast,
-- cooldown) and its hunter code (sim/hunter/*.go). No hunter shot's rank grows with the level:
-- the base points are flat.
-- Arcane Shot { level, id, base }: base + 15% of ranged attack power (arcane_shot.go); instant,
-- 6 s cooldown shared with Summon Hawk (category 1173)
-- hotfix of 4 December 2026: about 30% less (the current tooltips; the attack power part is not published)
R.ARCANE_SHOT = { { 6, 3044, 18 }, { 12, 14281, 25 }, { 20, 14282, 35 }, { 28, 14283, 60 }, { 36, 14284, 84 },
  { 44, 14285, 122 }, { 52, 14286, 154 }, { 60, 14287, 196 } }
R.ARCANE_AP = 0.15
-- Aimed Shot { level, id, base }: the ranged weapon's normalized damage + base + 9 (aimed_shot.go,
-- hunter.go normalizedShotBonus); a 2 s cast that ranged haste shortens, 6 s cooldown shared with
-- Multi-Shot (category 2)
R.AIMED = { { 20, 19434, 40 }, { 28, 20900, 70 }, { 36, 20901, 115 }, { 44, 20902, 185 }, { 52, 20903, 260 }, { 60, 20904, 350 } }
R.AIMED_CAST = 2
R.SHOT_BONUS = 9
R.SHOT_CD = 6
-- a ranged weapon's normalized speed (core/attack.go): normalized damage = weapon + ammo + 2.8 × RAP / 14
R.NORMALIZED_RANGED = 2.8
-- Multi-Shot: one rank, normalized damage + 9 on up to 3 targets, a 0.5 s cast (multi_shot.go)
R.MULTI = { id = 2643, level = 18, cast = 0.5 }
-- Serpent Sting { level, id, a tick }: + 5% of ranged attack power a tick, 5 ticks over 15 s
-- (serpent_sting.go); rank 9 is a book's
R.SERPENT = { { 4, 1978, 3 }, { 10, 13549, 7 }, { 18, 13550, 14 }, { 26, 13551, 26 }, { 34, 13552, 40 }, { 42, 13553, 58 },
  { 50, 13554, 75 }, { 58, 13555, 100 } }
R.SERPENT_BOOK = { 60, 25295, 135 }
R.SERPENT_AP, R.SERPENT_TICKS, R.SERPENT_DUR = 0.05, 5, 15
-- Sniper Shot (talent) { level, id, base }: normalized damage + base, no +9 (sniper_shot.go); a 4 s
-- cast that ranged haste shortens, 15 s cooldown
R.SNIPER = { { 40, 1310687, 320 }, { 48, 1310785, 450 }, { 58, 1310786, 590 } }
R.SNIPER_CAST, R.SNIPER_CD = 4, 15
-- Summon Hawk (talent) { level, id, base }: the dive does base + 5% of ranged attack power, it
-- cannot miss (OutcomeRangedCritOnly), and leaves 2 hawks for 18 s (summon_hawk.go)
-- hotfix of 4 December 2026: about 25% less, 4% of ranged attack power (the current tooltips)
R.HAWK = { { 25, 1293241, 24 }, { 36, 1293525, 35 }, { 48, 1293526, 64 }, { 60, 1293527, 81 } }
R.HAWK_AP = 0.04
R.HAWK_PETS = { n = 2, dur = 18, id = 1293248 }
-- Hunter's Mark { level, id, ranged attack power against the marked target }: 2 min
R.MARK = { { 6, 1130, 15 }, { 22, 14323, 35 }, { 40, 14324, 60 }, { 58, 14325, 90 } } -- hotfix of 4 December 2026
R.RAPID_FIRE = { id = 3045, level = 26, haste = 40, dur = 15, cd = 300 }
R.AUTO_SHOT = 75
local HAPL = SIM .. "ui/specs/hunter/dps/apls/"
R.HUNTER_APL = { turret = HAPL .. "turret.apl.siml", hawk = HAPL .. "turret_hawk.apl.siml", multi = HAPL .. "turret_multi.apl.siml",
  weave = HAPL .. "default.apl.siml" }

local function HunterRotation(ctx, tab)
  local p, sh = ctx.params, ctx.sheet
  if not (p and sh and p.critMult) then return nil, L"the model gave no numbers" end
  local w = sh.ranged
  if not w then return nil, L"you have no ranged weapon: the WoWSims hunter lists are built on shooting" end
  local input = ctx.input or {}
  local tal = input.talents or {}
  local level = ctx.level or input.level or 0
  local known = input.known or {}
  local function T(name) return Talent(ctx, name) end
  local tSniper, tHawk, tImpArc = T("Sniper Shot"), T("Summon Hawk"), T("Improved Arcane Shot")
  local notes, tips = {}, {}
  local specName = ({ "Beast Mastery", "Marksmanship", "Survival" })[tab]

  -- what the level and the talents give; the list: Beast Mastery's turret_hawk (Summon Hawk and
  -- Arcane Shot, no Sniper Shot), the others' turret (Arcane Shot, Sniper Shot as the filler)
  local arc = known["Arcane Shot"] ~= false and Rank(R.ARCANE_SHOT, level) or nil
  local aimed = Rank(R.AIMED, level)
  local sting, stingBook = Rank(R.SERPENT, level), false
  if level >= R.SERPENT_BOOK[1] and input.knownIds and input.knownIds[R.SERPENT_BOOK[2]] then sting, stingBook = R.SERPENT_BOOK, true end
  local hawk = tab == 1 and tHawk and Rank(R.HAWK, level) or nil
  local sniper = tab ~= 1 and tSniper and Rank(R.SNIPER, level) or nil
  local mark = Rank(R.MARK, level)
  local rapid = level >= R.RAPID_FIRE.level
  local listKey = tab == 1 and "hawk" or "turret"

  -- the numbers of one shot
  local markRap = mark and mark[3] or 0
  local rap = (sh.rap or 0) + markRap
  local ammo = (w.ammo ~= false) and (sh.ammo or 0) or 0
  local wAvg = (w.min + w.max) / 2 + ammo * w.speed
  local norm = wAvg + R.NORMALIZED_RANGED * rap / 14
  local autoAvg = wAvg + w.speed * rap / 14
  local haste = sh.haste or 1
  local land = math.max(0, 1 - math.max(0, (p.rangedMissBase or 5) - (sh.hit or 0)) / 100 - (p.rangedDodge or 5) / 100)
  local critPct = math.max(0, math.min(sh.crit or 0, 100))
  local critF = 1 + critPct / 100 * ((p.critMult or 2) - 1)
  local all, rw, bar = p.allMult or 1, p.rangedMult or 1, p.barrageMult or 1
  local impStings = 1 + (tal.impStings or 0) / 100
  local arcCd = R.SHOT_CD - (tImpArc and tImpArc.vals[1] or 0)
  local aimedCast, sniperCast = R.AIMED_CAST / haste, R.SNIPER_CAST / haste
  local each = {
    auto = land * critF * autoAvg * all * rw,
    sting = sting and land * R.SERPENT_TICKS * (sting[3] + R.SERPENT_AP * rap) * all * impStings or 0,
    hawk = hawk and critF * (hawk[3] + R.HAWK_AP * rap) * all or 0,
    arcane = arc and land * critF * (arc[3] + R.ARCANE_AP * rap) * all or 0,
    aimed = aimed and land * critF * (norm + aimed[3] + R.SHOT_BONUS) * all * rw * bar or 0,
    sniper = sniper and land * critF * (norm + sniper[3]) * all * rw or 0,
  }

  -- the list played out for 5 minutes (after 30 s to settle); Auto Shot keeps shooting through the
  -- casts (core/attack.go: a ranged auto's wind-up runs through casts); a cast's cooldown starts
  -- when it ends (core/cast.go)
  local WARM, SPAN = 30, 300
  local keys = { "sting", "hawk", "arcane", "aimed", "sniper" }
  local n = {}
  for _, k in ipairs(keys) do n[k] = 0 end
  local t, stingEnd, arcReady, hawkReady, aimedReady, sniperReady, seq = 0, -1, 0, 0, 0, 0, 0
  local function Count(k, at) if at >= WARM and at < WARM + SPAN then n[k] = n[k] + 1 end end
  local function Shared(k)
    if k == "arcane" then arcReady, hawkReady = t + arcCd, math.max(hawkReady, t + R.SHOT_CD)
    else hawkReady, arcReady = t + R.SHOT_CD, math.max(arcReady, t + R.SHOT_CD) end
  end
  while t < WARM + SPAN do
    local slot
    if hawk and arc then slot = seq < 2 and "hawk" or "arcane"
    elseif hawk then slot = "hawk" elseif arc then slot = "arcane" end
    local slotReady = slot == "hawk" and hawkReady or arcReady
    if sting and t >= stingEnd then
      Count("sting", t)
      stingEnd = t + R.SERPENT_DUR
      t = t + R.GCD
    elseif slot and t >= slotReady then
      Count(slot, t)
      Shared(slot)
      if hawk and arc then seq = (seq + 1) % 3 end
      t = t + R.GCD
    elseif aimed and t >= aimedReady then
      local done = t + aimedCast
      Count("aimed", done)
      aimedReady = done + R.SHOT_CD
      t = t + math.max(R.GCD, aimedCast)
    elseif sniper and t >= sniperReady then
      local done = t + sniperCast
      Count("sniper", done)
      sniperReady = done + R.SNIPER_CD
      t = t + math.max(R.GCD, sniperCast)
    else
      local nxt = math.huge
      if sting then nxt = math.min(nxt, stingEnd) end
      if slot then nxt = math.min(nxt, slotReady) end
      if aimed then nxt = math.min(nxt, aimedReady) end
      if sniper then nxt = math.min(nxt, sniperReady) end
      if nxt == math.huge or nxt <= t then break end
      t = nxt
    end
  end
  local pr = { auto = haste / w.speed }
  for _, k in ipairs(keys) do pr[k] = n[k] / SPAN end
  local rotDps = 0
  for k, r in pairs(pr) do rotDps = rotDps + r * (each[k] or 0) end

  -- your fights: what the list counts, what it gives its time to (other casts, melee), and the
  -- rest, in both columns (the pet, the hawks' swings, procs)
  local combat = ctx.combat
  local secs = combat and combat.seconds or 0
  local measured = secs > 0
  local castN = combat and combat.casts or {}
  local function Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
    return nil
  end
  local function Rate(name)
    if not measured then return 0 end
    local c = castN[name]
    if c and c > 0 then return c / secs end
    local a = Ab(name)
    return a and a.n / secs or 0
  end
  local function StingRate()
    if not measured then return 0 end
    local c = castN["Serpent Sting"]
    if c and c > 0 then return c / secs end
    local a = Ab("Serpent Sting (dot)") or Ab("Serpent Sting")
    return a and a.n / R.SERPENT_TICKS / secs or 0
  end
  local own = { ["Auto Shot"] = true, ["Serpent Sting"] = true, ["Serpent Sting (dot)"] = true, ["Arcane Shot"] = true,
    ["Aimed Shot"] = true, ["Sniper Shot"] = true, ["Summon Hawk"] = true }
  local off, proc = 0, 0
  if measured then
    local H = WA.Hunter
    for _, a in ipairs(combat.abilities or {}) do
      if not own[a.name] then
        local nm = a.name or ""
        if (H and H.IsPet and H.IsPet(nm)) or nm:find("^Hawk") then proc = proc + (a.dmg or 0) else off = off + (a.dmg or 0) end
      end
    end
    off, proc = off / secs, proc / secs
  end
  local dps = rotDps + proc
  local nowR, now
  if measured then
    nowR = { auto = Rate("Auto Shot"), sting = sting and StingRate() or nil, hawk = hawk and Rate("Summon Hawk") or nil,
      arcane = arc and Rate("Arcane Shot") or nil, aimed = aimed and Rate("Aimed Shot") or nil, sniper = sniper and Rate("Sniper Shot") or nil }
    now = proc + off
    for k, r in pairs(nowR) do now = now + r * (each[k] or 0) end
  end
  local fights = measured and math.max(1, combat.fights or 1) or nil
  local function PerMin(x) return F1(x * 60) .. L"/min" end
  local function Used(name) return fights and (F1((castN[name] or 0) / fights) .. L" per fight") or nil end

  -- per ability
  local rows = {}
  local function Row(key, name, when, from)
    local p0, nr = pr[key] or 0, nowR and nowR[key] or nil
    if p0 <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = p0 > 0 and (when):format(PerMin(p0)) or L"not suggested",
      measured = nr and PerMin(nr) or nil, diff = nr and (p0 - nr) * (each[key] or 0) or nil,
      from = from .. (L". %s damage per cast"):format(F1(each[key] or 0)) }
  end
  local out = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(critPct), F1(p.critMult or 2))
  local rapText = (L"%d ranged attack power%s"):format(Round(rap), markRap > 0 and (L" (with Hunter's Mark's +%d)"):format(markRap) or "")
  Row("auto", "Auto Shot", L"%s, all the time",
    (L"%s%d: the weapon (%s–%s, %s s) + ammo %s a second × its speed + %s × speed / 14; every %s s with your %s%% ranged haste; it shoots through your casts; %s"):format(
      WH, R.AUTO_SHOT, Num(w.min), Num(w.max), F1(w.speed), F1(ammo), rapText, F1(w.speed / haste), Round((haste - 1) * 100), out))
  if sting then
    Row("sting", "Serpent Sting", L"%s, whenever it is not on the target",
      (L"%s%d (from level %d%s): %d ticks of %d + 5%% of ranged attack power over %d s%s; it lands like a shot (%d%%) and does not crit"):format(
        WH, sting[2], sting[1], stingBook and L", a book" or "", R.SERPENT_TICKS, sting[3], R.SERPENT_DUR,
        impStings > 1 and (L", +%d%% (Improved Stings)"):format(Round((impStings - 1) * 100)) or "", Round(land * 100)))
  end
  if hawk then
    Row("hawk", "Summon Hawk", hawk and arc and L"%s, twice, then Arcane Shot" or L"%s, whenever it is ready",
      (L"%s%d (from level %d): the dive does %d + 5%% of ranged attack power, it cannot miss; it shares Arcane Shot's 6 s cooldown and leaves %d hawks for %d s (their swings are not in this column); %s"):format(
        WH, hawk[2], hawk[1], hawk[3], R.HAWK_PETS.n, R.HAWK_PETS.dur, out))
  end
  if arc then
    Row("arcane", "Arcane Shot", hawk and L"%s, after two Summon Hawks" or L"%s, whenever it is ready",
      (L"%s%d (from level %d): %d + 15%% of ranged attack power; instant, %s s cooldown%s; %s"):format(
        WH, arc[2], arc[1], arc[3], F1(arcCd), tImpArc and (L" (Improved Arcane Shot rank %s: −%s s)"):format(tImpArc.rank, F1(tImpArc.vals[1] or 0)) or "", out))
  end
  if aimed then
    Row("aimed", "Aimed Shot", L"%s, whenever it is ready",
      (L"%s%d (from level %d): the weapon's normalized damage (%s, speed 2.8) + %d + 9; a %s s cast, 6 s cooldown shared with Multi-Shot%s; %s"):format(
        WH, aimed[2], aimed[1], F1(norm), aimed[3], F1(aimedCast), bar > 1 and (L", +%d%% (Barrage)"):format(Round((bar - 1) * 100)) or "", out))
  end
  if sniper then
    Row("sniper", "Sniper Shot", L"%s, when nothing above is ready",
      (L"%s%d (from level %d): the weapon's normalized damage (%s) + %d; a %s s cast, %d s cooldown; %s"):format(
        WH, sniper[2], sniper[1], F1(norm), sniper[3], F1(sniperCast), R.SNIPER_CD, out))
  end
  if measured and off > 0.05 then
    rows[#rows + 1] = { name = L"Other casts", plan = L"none on one target", measured = F1(off) .. L" DPS", diff = -off,
      from = L"shots off the WoWSims list, melee and traps, measured (several targets, running, mana): the suggestion gives their time to its own list" }
  end

  -- cooldowns
  local cooldowns = {}
  if rapid then
    local gain = R.RAPID_FIRE.dur * R.RAPID_FIRE.haste / 100 * pr.auto * each.auto
    cooldowns[#cooldowns + 1] = { name = "Rapid Fire", value = gain, plan = L"after the first 5 s, whenever it is ready" .. (L": +%d damage"):format(Round(gain)),
      measured = Used("Rapid Fire"),
      from = (L"%s%d: +%d%% ranged haste for %d s, 5 min cooldown. Worth the Auto Shots it adds (%s DPS of Auto Shot); the shorter casts are not counted"):format(
        WH, R.RAPID_FIRE.id, R.RAPID_FIRE.haste, R.RAPID_FIRE.dur, F1(pr.auto * each.auto)) }
  end

  -- the order to press things in (the WoWSims Forever turret lists)
  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  P("Auto Shot", L"on all the time: it shoots through your casts")
  if rapid then P("Rapid Fire", L"after the first 5 s, whenever it is ready") end
  if mark then P("Hunter's Mark", L"when it is not on the target") end
  if sting then P("Serpent Sting", L"when it is not on the target") end
  if hawk and arc then
    P("Summon Hawk", L"twice in a row, then Arcane Shot (they share a 6 s cooldown)")
    P("Arcane Shot", L"after two Summon Hawks")
  elseif hawk then P("Summon Hawk", L"whenever it is ready")
  elseif arc then P("Arcane Shot", L"whenever it is ready") end
  if aimed then P("Aimed Shot", L"whenever it is ready") end
  if sniper then P("Sniper Shot", L"when nothing above is ready") end

  -- the notes
  notes[#notes + 1] = (L"How: the WoWSims %s list is played out for %d minutes on one target: Auto Shot all the time, the shots by the global cooldown, their casts and their cooldowns."):format(
    listKey == "hawk" and "turret_hawk" or "turret", SPAN / 60)
  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (several targets, running, mana and short fights are in it), the suggested one is the model's best order on one target."
  notes[#notes + 1] = (L"Hit and crit from the hunter model: %d%% of shots land (%s%% base miss, %s%% dodge, your %s%% hit), %s%% ranged crit, a crit does %s×."):format(
    Round(land * 100), F1(p.rangedMissBase or 5), F1(p.rangedDodge or 5), F1(sh.hit or 0), F1(critPct), F1(p.critMult or 2))
  if all > 1.001 then notes[#notes + 1] = (L"All your damage +%d%% (Lone Wolf without a pet, Focused Fire with one)."):format(Round((all - 1) * 100)) end
  if rw > 1.001 then notes[#notes + 1] = (L"Ranged Weapon Specialization: Auto Shot, Aimed Shot and Sniper Shot +%d%%."):format(Round((rw - 1) * 100)) end
  if tab == 1 and not tHawk then notes[#notes + 1] = L"Without the Summon Hawk talent the turret_hawk list is Arcane Shot and Aimed Shot." end
  if tab ~= 1 and not tSniper and level >= R.SNIPER[1][1] then notes[#notes + 1] = L"Without the Sniper Shot talent the turret list has no filler: the time between the shots is Auto Shot alone." end
  if hawk then notes[#notes + 1] = (L"Summon Hawk leaves %d hawks for %d s (%s%d): WoWSims fits their swings to combat logs, so they are not in the suggested DPS; with fights they are in both columns."):format(R.HAWK_PETS.n, R.HAWK_PETS.dur, WH, R.HAWK_PETS.id) end
  notes[#notes + 1] = L"The pet is not in the suggested DPS: with fights its damage is in both columns."
  if level >= R.MULTI.level then notes[#notes + 1] = (L"Multi-Shot (%s%d) shares Aimed Shot's cooldown: the turret lists use it only on several targets (turret_multi)."):format(WH, R.MULTI.id) end
  if level >= R.SERPENT_BOOK[1] then
    notes[#notes + 1] = stingBook and (L"Serpent Sting rank 9 (%s%d) is from a book: it counts because your spellbook has it."):format(WH, R.SERPENT_BOOK[2])
      or (L"Serpent Sting rank 9 (%s%d) is from a book: it counts once your spellbook has it."):format(WH, R.SERPENT_BOOK[2])
  end
  notes[#notes + 1] = L"The calculation does not count mana: long fights can run dry, and Aspect of the Viper is not in it."
  notes[#notes + 1] = L"WoWSims also has melee lists for Survival (default: weaving Raptor Strike and Mongoose Bite, melee); they are not modelled here."
  notes[#notes + 1] = (L"Order: the WoWSims Forever %s list (%s)."):format(listKey == "hawk" and "turret_hawk" or "turret", R.HUNTER_APL[listKey])

  local parts = { "Auto Shot" }
  if sting then parts[#parts + 1] = L"Serpent Sting up" end
  if hawk and arc then parts[#parts + 1] = L"Summon Hawk, Summon Hawk, Arcane Shot"
  elseif arc then parts[#parts + 1] = L"Arcane Shot on cooldown" end
  if aimed then parts[#parts + 1] = L"Aimed Shot on cooldown" end
  if sniper then parts[#parts + 1] = L"Sniper Shot between them" end
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  -- pro tips
  if w.ammo ~= false and (sh.ammo or 0) <= 0 then
    tips[#tips + 1] = { level = "warn", title = L"No ammo", text = L"Auto Shot does not fire without arrows or bullets in the ammo slot: buy them at a vendor." }
  end
  tips[#tips + 1] = { title = L"Auto Shot never stops",
    text = (L"%s%% of the suggested damage is Auto Shot: it shoots through Aimed Shot's cast in WoWSims, so do not move while it fires. Faster ranged attacks (a quiver, Rapid Fire) mean more of it."):format(
      Round(pr.auto * each.auto / math.max(0.01, rotDps) * 100)) }
  if sting then
    tips[#tips + 1] = { title = L"Keep Serpent Sting up",
      text = (L"%d damage a sting over %d s: renew it when it runs out, before the other shots."):format(Round(each.sting), R.SERPENT_DUR) }
  end
  if hawk and arc then
    tips[#tips + 1] = { title = L"Hawk, hawk, Arcane Shot",
      text = (L"Summon Hawk and Arcane Shot share a 6 s cooldown: the turret_hawk list casts Summon Hawk twice, then Arcane Shot. A dive does %d, an Arcane Shot %d, and every dive leaves %d hawks for %d s."):format(
        Round(each.hawk), Round(each.arcane), R.HAWK_PETS.n, R.HAWK_PETS.dur) }
  end
  if aimed then
    tips[#tips + 1] = { title = L"Aimed Shot on cooldown",
      text = (L"%d damage a shot, a %s s cast: cast it as soon as its 6 s cooldown ends. Multi-Shot shares that cooldown, so on one target Aimed Shot wins."):format(Round(each.aimed), F1(aimedCast)) }
  end
  if sniper then
    tips[#tips + 1] = { title = L"Sniper Shot fills the gaps",
      text = (L"%d damage, a %s s cast, %d s cooldown: the turret list casts it only when nothing above is ready."):format(Round(each.sniper), F1(sniperCast), R.SNIPER_CD) }
  end
  if mark then
    tips[#tips + 1] = { title = L"Hunter's Mark first",
      text = (L"+%d ranged attack power against the marked target (%s%d) for 2 minutes: every shot and Serpent Sting grows with it."):format(markRap, WH, mark[2]) }
  end

  return { spec = specName, dps = dps, now = now, fightSecs = fights and secs / fights or nil, priority = priority, tips = tips, rows = rows,
    cooldowns = cooldowns, notes = notes, summary = summary, plan = pr, each = each, rotDps = rotDps, other = proc, off = off, nowRates = nowR,
    land = land, rap = rap, norm = norm, list = listKey, arcCd = arcCd }
end

---------------------------------------------------------------------------
-- Warlock: Affliction (WA-010a), Demonology (WA-010b), Destruction (WA-010c)
---------------------------------------------------------------------------
-- WoWSims Forever's spell rows (sim/core/spelldata/spells_auto_gen.go) and its warlock code
-- (sim/warlock/*.go). A rank's damage is its base points (the middle of the roll) + its gain per
-- level up to its last level; its share of spell power is the row's SP coefficient. Every warlock
-- DoT's tick can crit (the rows' Periodic Can Crit; corruption.go "rolling only the crit"); the
-- application rolls the hit.
-- Shadow Bolt { level, id, base, gain a level, last level, cast, share of spell power }; rank 10 is a book's
R.SHADOW_BOLT = { { 1, 686, 13, 0.2, 5, 1.7, 0.486 }, { 6, 695, 23, 0.3, 11, 2.2, 0.629 }, { 12, 705, 40, 0.6, 17, 2.8, 0.8 },
  { 20, 1088, 58, 0.8, 25, 3, 0.857 }, { 28, 1106, 78, 1.2, 33, 3, 0.857 }, { 36, 7641, 101, 1.2, 41, 3, 0.857 },
  { 44, 11659, 141, 1.4, 49, 3, 0.857 }, { 52, 11660, 191, 1.6, 57, 3, 0.857 }, { 60, 11661, 251, 1.8, 65, 3, 0.857 } }
R.SHADOW_BOLT_BOOK = { 60, 25307, 268, 1.9, 65, 3, 0.857 }
-- Corruption { level, id, a tick, duration }: a tick every 3 s, 20% of spell power a tick, a 2 s cast; rank 7 is a book's
R.CORRUPTION = { { 4, 172, 10, 12 }, { 14, 6222, 13, 15 }, { 24, 6223, 22, 18 }, { 34, 7648, 28, 18 }, { 44, 11671, 40, 18 },
  { 54, 11672, 57, 18 } }
R.CORRUPTION_BOOK = { 60, 25311, 73, 18 }
R.CORR_TICK, R.CORR_SP, R.CORR_CAST = 3, 0.2, 2
-- Bane of Agony { level, id, a tick }: 24 s, a tick every 2 s, 13.3% of spell power a tick, instant;
-- its base ramps half, full, one and a half by thirds of its duration (agony.go): once on average
R.AGONY = { { 8, 980, 6 }, { 18, 1014, 10 }, { 28, 6217, 14 }, { 38, 11711, 21 }, { 48, 11712, 33 }, { 58, 11713, 46 } }
R.AGONY_DUR, R.AGONY_TICK, R.AGONY_SP = 24, 2, 0.133
-- Bane of Doom: one tick of 1742 + 400% of spell power after 60 s, 60 s cooldown, instant (doom.go)
R.DOOM = { id = 603, level = 60, base = 1742, sp = 4, dur = 60, cd = 60 }
-- Immolate { level, id, hit, hit gain a level, last level, a tick }: the hit 20% of spell power, the
-- ticks 13% each, 5 over 15 s, a 2 s cast (immolate.go); rank 8 is a book's
R.IMMOLATE = { { 1, 348, 8, 0.7, 5, 3 }, { 10, 707, 17, 0.8, 15, 6 }, { 20, 1094, 32, 1.2, 25, 12 }, { 30, 2941, 56, 1.5, 35, 19 },
  { 40, 11665, 72, 1.6, 45, 25 }, { 50, 11667, 106, 1.9, 55, 38 }, { 60, 11668, 146, 2.3, 65, 52 } }
R.IMMOLATE_BOOK = { 60, 25309, 158, 2.3, 65, 55 }
R.IMMO_HIT_SP, R.IMMO_TICK_SP, R.IMMO_TICK, R.IMMO_DUR, R.IMMO_CAST = 0.2, 0.13, 3, 15, 2
-- Siphon Life (talent) { level, id, a tick }: 30 s, a tick every 3 s, 5% of spell power a tick, instant
R.SIPHON = { { 30, 18265, 11 }, { 38, 18879, 19 }, { 48, 18880, 29 }, { 58, 18881, 41 } }
R.SIPHON_DUR, R.SIPHON_TICK, R.SIPHON_SP = 30, 3, 0.05
-- Incinerate (talent) { level, id, base, gain a level, last level }: a 2.5 s cast, 71.4% of spell
-- power, +25% while an Immolate burns on the target (incinerate.go)
R.INCINERATE = { { 40, 412758, 97, 1.1, 49 }, { 50, 1293812, 145, 1.3, 59 }, { 60, 1293813, 217, 1.4, 69 } }
R.INCIN_CAST, R.INCIN_SP, R.INCIN_IMMO = 2.5, 0.714, 0.25
-- Conflagrate (talent): instant, 42.9% of spell power, 10 s cooldown; it needs your Immolate and
-- consumes it unless Shadow and Flame keeps it (conflagrate.go)
R.CONFLAG = { { 25, 1293817, 95, 0.9, 30 }, { 32, 1293818, 122, 0.9, 38 }, { 40, 17962, 146, 1, 46 }, { 48, 18930, 194, 1.1, 54 },
  { 54, 18931, 239, 1.2, 60 }, { 60, 18932, 282, 1.3, 66 } }
R.CONFLAG_SP, R.CONFLAG_CD = 0.429, 10
-- Shadowburn (talent): instant, 42.9% of spell power, 15 s cooldown, a Soul Shard a cast (shadowburn.go)
R.SHADOWBURN = { { 20, 17877, 66, 0.9, 24 }, { 24, 18867, 80, 1, 30 }, { 32, 18868, 118, 1.3, 38 }, { 40, 18869, 148, 1.3, 46 },
  { 48, 18870, 203, 1.6, 54 }, { 56, 18871, 266, 1.8, 62 } }
R.BURN_SP, R.BURN_CD = 0.429, 15
-- Wrack (talent): a 6 s channel, a tick a second of 25.2 + 1.75 a level from 40 to 60, 20.02% of
-- spell power a tick; while it channels, your Corruption, Siphon Life and Bane of Agony on the target
-- tick 100% faster, every tick full, the expiry unchanged (wrack.go). The APL stops it after 2 ticks
-- once one of them runs out.
R.WRACK = { 40, 1316697, 25.2, 1.75, 60, sp = 0.2002, ticks = 6, speedup = 1 }
-- Amplify Curse (talent): the next Bane of Agony +50% for its whole duration; 3 min cooldown (agony.go)
R.AMPLIFY = { id = 18288, cd = 180 }
R.WARLOCK_GCD = 1.5
local WLB = SIM .. "ui/specs/warlock/dps/builds/"
R.WARLOCK_APL = { aff = WLB .. "aff_wrack.build.json", demo = WLB .. "demo_shadow_brand.build.json", destro = WLB .. "destro.build.json",
  ruin = WLB .. "sm_ruin.build.json" }

local function WarlockRotation(ctx, tab)
  local p, sh = ctx.params, ctx.sheet
  if not (p and sh and p.spellMiss) then return nil, L"the model gave no numbers" end
  local input = ctx.input or {}
  local tal = input.talents or {}
  local level = ctx.level or input.level or 0
  local knownIds = input.knownIds
  local specName = ({ "Affliction", "Demonology", "Destruction" })[tab]
  local listKey = ({ "aff", "demo", "destro" })[tab]
  local function T(name) return Talent(ctx, name) end
  local function Book(list, book)
    if level >= book[1] and knownIds and knownIds[book[2]] then return book, true end
    return Rank(list, level), false
  end
  local notes, tips = {}, {}
  local sb, sbBook = Book(R.SHADOW_BOLT, R.SHADOW_BOLT_BOOK)
  if not sb then return nil, L"the model gave no numbers" end
  local corr, corrBook = Book(R.CORRUPTION, R.CORRUPTION_BOOK)
  local immo, immoBook = Book(R.IMMOLATE, R.IMMOLATE_BOOK)
  local agony = Rank(R.AGONY, level)
  local tBane, tImpCorr, tNight, tSiphon, tSoul = T("Bane"), T("Improved Corruption"), T("Nightfall"), T("Siphon Life"), T("Soul Siphon")
  local tPand, tWrack, tISB, tAmp = T("Pandemic"), T("Wrack"), T("Improved Shadow Bolt"), T("Amplify Curse")
  local tInc, tConf, tBurn, tFB, tSaF = T("Incinerate"), T("Conflagrate"), T("Shadowburn"), T("Fire and Brimstone"), T("Shadow and Flame")

  -- what each spec's WoWSims list casts on one target
  local siphon = tab == 1 and tSiphon and Rank(R.SIPHON, level) or nil
  local wrack = tab == 1 and tWrack and level >= R.WRACK[1] and R.WRACK or nil
  local doom = tab ~= 1 and level >= R.DOOM.level
  local useImmo = tab ~= 1 and immo or nil
  local incin = tab == 3 and tInc and Rank(R.INCINERATE, level) or nil
  local conf = tab == 3 and tConf and useImmo and Rank(R.CONFLAG, level) or nil
  local burn = tab == 3 and tBurn and Rank(R.SHADOWBURN, level) or nil
  local amp = tab == 1 and tAmp and agony and not doom

  -- spell power, crit and the chance to land (Warlock.lua's sheet and its spell miss)
  local spS = sh.sp or 0
  local buffSp = spS - (input.sp or 0)
  local spF = input.spFire and (input.spFire + buffSp) or spS
  local buffCrit = (sh.spellCrit or 0) - (input.spellCrit or 0)
  local mal = tal.malevolence or 0
  local malOnSheet = input.spellCritFire ~= nil and (input.spellCrit or 0) - input.spellCritFire >= mal - 0.05
  local critS = (sh.spellCrit or 0) + (malOnSheet and 0 or mal)
  local critF = (input.spellCritFire or input.spellCrit or 0) + buffCrit
  local land = 1 - math.max(1, p.spellMiss - (sh.spellHit or 0)) / 100
  local pand = tPand and (tPand.vals[1] or 0) or 0
  local ruin = tal.ruin or 0
  local cmP, cmD = 1.5 + 0.5 * pand / 100, 1.5 + 0.5 * ruin / 100
  local function CF(c, cm) return 1 + math.max(0, math.min(c, 100)) / 100 * (cm - 1) end
  local sm, ag = (tal.shadowMastery or 0) / 100, (tal.agonizing or 0) / 100
  local fb = tFB and (tFB.vals[1] or 0) or 0
  local GCD = R.WARLOCK_GCD

  -- casts: the Bane talent takes its time off Shadow Bolt, Immolate and Incinerate, Improved Corruption off Corruption
  local baneCut = tBane and (tBane.vals[1] or 0) or 0
  local sbCast = math.max(GCD, sb[6] - baneCut)
  local corrCast = math.max(GCD, R.CORR_CAST - (tImpCorr and (tImpCorr.vals[1] or 0) or 0))
  local immoCast = math.max(GCD, R.IMMO_CAST - baneCut)
  local incCast = math.max(GCD, R.INCIN_CAST - baneCut)
  local nfChance = tNight and (tNight.vals[1] or 0) / 100 or 0
  local keep = tSaF and (tSaF.vals[5] or 0) / 100 or 0

  -- damage: a tick, a hit (before Improved Shadow Bolt and Shadow and Flame, which come from the plan)
  local corrTick = corr and (corr[3] + R.CORR_SP * spS) * CF(critS, cmP) * (1 + sm + (tal.impCorruption or 0) / 100) or 0
  local agonyTick = agony and (agony[3] + R.AGONY_SP * spS) * CF(critS, cmP) * (1 + sm + (tal.impAgony or 0) / 100) or 0
  local doomHit = doom and (R.DOOM.base + R.DOOM.sp * spS) * CF(critS, cmP) * (1 + sm) or 0
  local siphonTick = siphon and (siphon[3] + R.SIPHON_SP * spS) * CF(critS, cmP) * (1 + sm) or 0
  local immoHit = useImmo and (Amt(useImmo, level) + R.IMMO_HIT_SP * spF) * CF(critF, cmD) * (1 + ag + (tal.aftermath or 0) / 100) or 0
  local immoTick = useImmo and (useImmo[6] + R.IMMO_TICK_SP * spF) * CF(critF, cmD) * (1 + ag) or 0
  local sbHit = land * (Amt(sb, level) + sb[7] * spS) * CF(critS, cmD) * (1 + sm + ag)
  local incHit = incin and land * (Amt(incin, level) + R.INCIN_SP * spF) * CF(critF, cmD) * (1 + ag) or 0
  local confHit = conf and land * (Amt(conf, level) + R.CONFLAG_SP * spF) * CF(critF + fb, cmD) * (1 + ag) or 0
  local burnHit = burn and land * (Amt(burn, level) + R.BURN_SP * spS) * CF(critS, cmD) * (1 + sm + ag) or 0
  local dotsUp = 1 + (agony and 1 or 0) + (siphon and 1 or 0)
  local soul = tSoul and math.min((tSoul.vals[1] or 0) * dotsUp, tSoul.vals[2] or 0) / 100 or 0
  local wrackTick = wrack and (Amt(wrack, level) + wrack.sp * spS) * CF(critS, cmP) * (1 + sm) * (1 + soul) or 0

  -- the WoWSims list played out for 5 minutes on one target (after 30 s to settle). A DoT's cast
  -- counts its misses (it is cast again: its time / the chance to land); ticks build up while it is
  -- up, twice as fast under Wrack; Nightfall's chance builds up with every Corruption and Wrack tick
  -- and the Shadow Trance comes at a whole one; Conflagrate consumes Immolate at 1 − Shadow and Flame's chance.
  local WARM, SPAN = 30, 300
  local n = { sb = 0, sbNF = 0, corr = 0, agony = 0, doom = 0, siphon = 0, immo = 0, wrack = 0, inc = 0, incImmo = 0, conf = 0, burn = 0,
    tCorr = 0, tAgony = 0, tSiphon = 0, tImmo = 0, tWrack = 0, xCorr = 0, xAgony = 0, xSiphon = 0, proc = 0 }
  local t = 0
  local ex = { bane = -1, corr = -1, siphon = -1, immo = -1 }
  local doomReady, confReady, burnReady = 0, 0, 0
  local nfAcc, trance, keepAcc = 0, false, 0
  local function Add(k, v) if t >= WARM then n[k] = n[k] + (v or 1) end end
  local function Up(e, dt) return math.max(0, math.min(dt, e - t)) end
  local function Pass(dt, channel)
    local x = channel and R.WRACK.speedup * land or 0
    local uc, ua, us, ui = corr and Up(ex.corr, dt) or 0, (not doom and agony) and Up(ex.bane, dt) or 0, siphon and Up(ex.siphon, dt) or 0,
      useImmo and Up(ex.immo, dt) or 0
    Add("tCorr", uc / R.CORR_TICK) Add("tAgony", ua / R.AGONY_TICK) Add("tSiphon", us / R.SIPHON_TICK) Add("tImmo", ui / R.IMMO_TICK)
    if channel then
      Add("xCorr", x * uc / R.CORR_TICK) Add("xAgony", x * ua / R.AGONY_TICK) Add("xSiphon", x * us / R.SIPHON_TICK)
      Add("tWrack", dt)
    end
    nfAcc = nfAcc + nfChance * ((1 + x) * uc / R.CORR_TICK + (channel and land * dt or 0))
    t = t + dt
    if nfAcc >= 1 then nfAcc = nfAcc - 1 trance = true Add("proc") end
  end
  while t < WARM + SPAN do
    local ct
    if doom and t >= doomReady and ex.bane <= t then
      Add("doom") doomReady = t + R.DOOM.cd ct = GCD / land ex.bane = t + ct + R.DOOM.dur Pass(ct)
    elseif agony and not doom and ex.bane <= t then
      Add("agony") ct = GCD / land ex.bane = t + ct + R.AGONY_DUR Pass(ct)
    elseif tab == 3 and useImmo and ex.immo <= t then
      Add("immo") ct = immoCast / land ex.immo = t + ct + R.IMMO_DUR Pass(ct)
    elseif corr and ex.corr <= t then
      Add("corr") ct = corrCast / land ex.corr = t + ct + corr[4] Pass(ct)
    elseif siphon and ex.siphon <= t then
      Add("siphon") ct = GCD / land ex.siphon = t + ct + R.SIPHON_DUR Pass(ct)
    elseif tab == 2 and useImmo and ex.immo <= t then
      Add("immo") ct = immoCast / land ex.immo = t + ct + R.IMMO_DUR Pass(ct)
    elseif conf and t >= confReady and ex.immo > t then
      Add("conf") confReady = t + R.CONFLAG_CD
      keepAcc = keepAcc + (1 - keep) * land
      if keepAcc >= 1 then keepAcc = keepAcc - 1 ex.immo = t end
      Pass(GCD)
    elseif burn and t >= burnReady then
      Add("burn") burnReady = t + R.BURN_CD Pass(GCD)
    elseif tab == 3 and useImmo and incin and ex.immo - t < incCast then
      -- the destro list renews Immolate when less than Incinerate's cast is left
      Add("immo") ct = immoCast / land ex.immo = t + ct + R.IMMO_DUR Pass(ct)
    elseif trance then
      trance = false Add("sbNF") Pass(GCD)
    elseif wrack then
      local due = math.huge
      for _, e in ipairs({ ex.corr, (not doom and agony) and ex.bane or math.huge, siphon and ex.siphon or math.huge }) do due = math.min(due, e) end
      local len = math.max(2, math.min(wrack.ticks, math.ceil(due - t)))
      Add("wrack") Pass(len, true)
    elseif incin then
      ct = incCast
      Add("inc") if ex.immo > t + ct then Add("incImmo") end
      Pass(ct)
    else
      Add("sb") Pass(sbCast)
    end
  end
  local pr = {}
  for k, v in pairs(n) do pr[k] = v / SPAN end

  -- Improved Shadow Bolt: a Shadow Bolt crit leaves +x% Shadow damage taken for 12 s; Shadow and
  -- Flame: a Conflagrate hit +x% Shadow damage for 20 s, a Shadowburn hit +x% Fire damage. Their
  -- time up: the chance that one of the casts in that window left it (1 − (1 − p)^casts)
  local function Uptime(rate, chance, dur) return rate > 0 and 1 - (1 - math.min(1, chance)) ^ (rate * dur) or 0 end
  local isb = tISB and (tISB.vals[1] or 0) / 100 or 0
  local isbUp = isb > 0 and Uptime(pr.sb + pr.sbNF, land * math.min(critS, 100) / 100, tISB.vals[2] or 12) or 0
  local safS = tSaF and conf and (tSaF.vals[1] or 0) / 100 or 0
  local safF = tSaF and burn and (tSaF.vals[3] or 0) / 100 or 0
  local safSUp = safS > 0 and Uptime(pr.conf, land, tSaF.vals[2] or 20) or 0
  local safFUp = safF > 0 and Uptime(pr.burn, land, tSaF.vals[4] or 20) or 0
  local sM = (1 + isb * isbUp) * (1 + safS * safSUp)
  local fM = 1 + safF * safFUp

  -- damage per cast (each) and the rotation's DPS; Wrack's row has the ticks it adds to the DoTs, as
  -- WoWSims records them on it
  local function Per(total, casts) return casts > 0 and total / casts or 0 end
  local corrTicks = corr and corr[4] / R.CORR_TICK or 0
  local each = {
    sb = sbHit * sM,
    corr = Per(pr.tCorr, pr.corr) * corrTick * sM,
    agony = R.AGONY_DUR / R.AGONY_TICK * agonyTick * sM,
    doom = doomHit * sM,
    siphon = R.SIPHON_DUR / R.SIPHON_TICK * siphonTick * sM,
    immo = (immoHit + Per(pr.tImmo, pr.immo) * immoTick) * fM,
    wrack = Per(pr.tWrack * land * wrackTick + pr.xCorr * corrTick + pr.xAgony * agonyTick + pr.xSiphon * siphonTick, pr.wrack) * sM,
    inc = Per(pr.inc * incHit + pr.incImmo * incHit * R.INCIN_IMMO, pr.inc) * fM,
    conf = confHit * fM,
    burn = burnHit * sM,
  }
  if pr.corr <= 0 then each.corr = corrTicks * corrTick * sM end
  if pr.immo <= 0 then each.immo = (immoHit + R.IMMO_DUR / R.IMMO_TICK * immoTick) * fM end
  if pr.wrack <= 0 and wrack then each.wrack = land * wrack.ticks * wrackTick * sM end
  local plan = { sb = pr.sb + pr.sbNF, corr = pr.corr, agony = pr.agony, doom = pr.doom, siphon = pr.siphon, immo = pr.immo,
    wrack = pr.wrack, inc = pr.inc, conf = pr.conf, burn = pr.burn }
  local rotDps = 0
  for k, r in pairs(plan) do rotDps = rotDps + r * (each[k] or 0) end

  -- your fights at the same model: casts from the log, else the hits (a DoT's ticks / its ticks a cast)
  local combat = ctx.combat
  local secs = combat and combat.seconds or 0
  local measured = secs > 0
  local castN = combat and combat.casts or {}
  local function Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
    return nil
  end
  local function Rate(name, per)
    if not measured then return 0 end
    local c = castN[name]
    if c and c > 0 then return c / secs end
    local a = Ab(name) or Ab(name .. " (dot)")
    return a and a.n / math.max(1, per or 1) / secs or 0
  end
  local own = { ["Shadow Bolt"] = true, ["Corruption (dot)"] = true, ["Bane of Agony (dot)"] = true, ["Bane of Doom (dot)"] = true,
    ["Siphon Life (dot)"] = true, Immolate = true, ["Immolate (dot)"] = true, Wrack = true, ["Wrack (dot)"] = true, Incinerate = true,
    Conflagrate = true, Shadowburn = true }
  local off, proc = 0, 0
  if measured then
    local Wl = WA.Warlock
    for _, a in ipairs(combat.abilities or {}) do
      if not own[a.name] then
        if Wl and Wl.Kind(a.name) == "pet" then proc = proc + (a.dmg or 0) else off = off + (a.dmg or 0) end
      end
    end
    off, proc = off / secs, proc / secs
  end
  local dps = rotDps + proc
  local nowR, now
  if measured then
    nowR = { sb = Rate("Shadow Bolt"), corr = corr and Rate("Corruption", corrTicks) or nil, agony = agony and Rate("Bane of Agony", R.AGONY_DUR / R.AGONY_TICK) or nil,
      doom = doom and Rate("Bane of Doom") or nil, siphon = siphon and Rate("Siphon Life", R.SIPHON_DUR / R.SIPHON_TICK) or nil,
      immo = useImmo and Rate("Immolate") or nil, wrack = wrack and Rate("Wrack", wrack.ticks) or nil, inc = incin and Rate("Incinerate") or nil,
      conf = conf and Rate("Conflagrate") or nil, burn = burn and Rate("Shadowburn") or nil }
    now = proc + off
    for k, r in pairs(nowR) do now = now + r * (each[k] or 0) end
  end
  local fights = measured and math.max(1, combat.fights or 1) or nil
  local function PerMin(x) return F1(x * 60) .. L"/min" end
  local function Used(name) return fights and (F1((castN[name] or 0) / fights) .. L" per fight") or nil end

  -- per ability
  local rows = {}
  local function Row(key, name, when, from)
    local p0, nr = plan[key] or 0, nowR and nowR[key] or nil
    if p0 <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = p0 > 0 and (when):format(PerMin(p0)) or L"not suggested",
      measured = nr and PerMin(nr) or nil, diff = nr and (p0 - nr) * (each[key] or 0) or nil,
      from = from .. (L". %s damage per cast"):format(F1(each[key] or 0)) }
  end
  local outS = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(math.min(critS, 100)), F1(cmD))
  local outF = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(math.min(critF, 100)), F1(cmD))
  local dotOut = (L"%d%% land, its ticks crit %d%% (a crit does %s×)"):format(Round(land * 100), Round(math.min(critS, 100)), F1(cmP))
  local function BookTag(has) return has and L", a book" or "" end
  if doom then
    Row("doom", "Bane of Doom", L"%s, whenever it is ready",
      (L"%s%d (from level %d): one tick of %d + 400%% of spell power after %d s, %d s cooldown, instant; only one Bane on a target; %s"):format(
        WH, R.DOOM.id, R.DOOM.level, R.DOOM.base, R.DOOM.dur, R.DOOM.cd, dotOut))
  end
  if agony and not doom then
    Row("agony", "Bane of Agony", L"%s, whenever it is not on the target",
      (L"%s%d (from level %d): %d ticks over %d s of %d (half, full, one and a half by thirds) + 13.3%% of spell power, instant; %s"):format(
        WH, agony[2], agony[1], R.AGONY_DUR / R.AGONY_TICK, R.AGONY_DUR, agony[3], dotOut))
  end
  if useImmo then
    Row("immo", "Immolate", conf and L"%s, when it is not on the target or before it runs out" or L"%s, whenever it is not on the target",
      (L"%s%d (from level %d%s): a hit of %s + 20%% of spell power, then %d ticks of %d + 13%% of spell power over %d s; a %s s cast; %s%s"):format(
        WH, useImmo[2], useImmo[1], BookTag(immoBook), AmtText(useImmo, level), R.IMMO_DUR / R.IMMO_TICK, useImmo[6], R.IMMO_DUR, F1(immoCast), outF,
        conf and (L"; Conflagrate consumes it %d%% of the time (Shadow and Flame)"):format(Round((1 - keep) * 100)) or ""))
  end
  if corr then
    Row("corr", "Corruption", L"%s, whenever it is not on the target",
      (L"%s%d (from level %d%s): %d ticks of %d + 20%% of spell power over %d s; %s%s; %s"):format(
        WH, corr[2], corr[1], BookTag(corrBook), corrTicks, corr[3], corr[4], corrCast <= GCD and L"instant" or (L"a %s s cast"):format(F1(corrCast)),
        tImpCorr and (L" (Improved Corruption rank %s)"):format(tImpCorr.rank) or "", dotOut))
  end
  if siphon then
    Row("siphon", "Siphon Life", L"%s, whenever it is not on the target",
      (L"%s%d (from level %d): %d ticks of %d + 5%% of spell power over %d s, instant; %s"):format(
        WH, siphon[2], siphon[1], R.SIPHON_DUR / R.SIPHON_TICK, siphon[3], R.SIPHON_DUR, dotOut))
  end
  if conf then
    Row("conf", "Conflagrate", L"%s, whenever it is ready and Immolate is on the target",
      (L"%s%d (from level %d): %s + 42.9%% of spell power, instant, %d s cooldown%s; %s"):format(
        WH, conf[2], conf[1], AmtText(conf, level), R.CONFLAG_CD, fb > 0 and (L", crit +%d%% (Fire and Brimstone)"):format(fb) or "", outF))
  end
  if burn then
    Row("burn", "Shadowburn", L"%s, whenever it is ready",
      (L"%s%d (from level %d): %s + 42.9%% of spell power, instant, %d s cooldown, a Soul Shard a cast; %s"):format(
        WH, burn[2], burn[1], AmtText(burn, level), R.BURN_CD, outS))
  end
  if wrack then
    Row("wrack", "Wrack", L"%s, when the DoTs are up",
      (L"%s%d (from level %d): a 6 s channel, a tick a second of %s + 20%% of spell power%s; while it channels your DoTs on the target tick twice as fast (those ticks are counted here, as WoWSims records them); %s"):format(
        WH, wrack[2], wrack[1], AmtText(wrack, level), soul > 0 and (L", +%d%% (Soul Siphon, %d DoTs)"):format(Round(soul * 100), dotsUp) or "", dotOut))
  end
  if incin then
    Row("inc", "Incinerate", L"%s, otherwise",
      (L"%s%d (from level %d): %s + 71.4%% of spell power, +25%% while Immolate burns on the target (%d%% of them here); a %s s cast; %s"):format(
        WH, incin[2], incin[1], AmtText(incin, level), Round(Per(pr.incImmo, pr.inc) * 100), F1(incCast), outF))
  end
  Row("sb", "Shadow Bolt", (wrack or incin) and L"%s, on a Shadow Trance" or L"%s, otherwise",
    (L"%s%d (from level %d%s): %s + %s of spell power; a %s s cast%s; %s"):format(
      WH, sb[2], sb[1], BookTag(sbBook), AmtText(sb, level), F1(sb[7] * 100) .. "%", F1(sbCast),
      tBane and (L" (Bane rank %s: −%s s)"):format(tBane.rank, F1(baneCut)) or "", outS))
  if measured and off > 0.05 then
    rows[#rows + 1] = { name = L"Other casts", plan = L"none on one target", measured = F1(off) .. L" DPS", diff = -off,
      from = (L"spells off the WoWSims %s list and the wand, measured (several targets, running, mana): the suggestion gives their time to its own list"):format(listKey) }
  end

  -- cooldowns: what one use is worth (not in the DPS above)
  local cooldowns = {}
  if amp then
    local gain = (tAmp.vals[1] or 0) / 100 * each.agony
    cooldowns[#cooldowns + 1] = { name = "Amplify Curse", value = gain, plan = L"right before Bane of Agony, whenever it is ready" .. (L": +%d damage"):format(Round(gain)),
      measured = Used("Amplify Curse"),
      from = (L"%s%d: the next Bane of Agony +%d%% for its whole duration (%d damage a Bane here); 3 min cooldown"):format(
        WH, R.AMPLIFY.id, tAmp.vals[1] or 0, Round(each.agony)) }
  end

  -- the order to press things in (the WoWSims Forever lists)
  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if doom then P("Bane of Doom", L"whenever it is ready (more than 60 s of the fight left)") end
  if amp then P("Amplify Curse", L"right before Bane of Agony, whenever it is ready") end
  if agony and not doom then P("Bane of Agony", L"when it is not on the target") end
  if tab == 3 and useImmo then P("Immolate", L"when it is not on the target") end
  if corr then P("Corruption", L"when it is not on the target") end
  if siphon then P("Siphon Life", L"when it is not on the target") end
  if tab == 2 and useImmo then P("Immolate", L"when it is not on the target") end
  if conf then P("Conflagrate", L"whenever it is ready and Immolate is on the target") end
  if burn then P("Shadowburn", L"whenever it is ready (a Soul Shard a cast)") end
  if tab == 3 and incin and useImmo then P("Immolate", L"when less than Incinerate's cast is left on it") end
  if tNight and (wrack or incin) then P("Shadow Bolt", L"on a Shadow Trance (Nightfall: instant)") end
  P("Life Tap", L"below 30% mana (mana is not in the calculation)")
  if wrack then P("Wrack", L"when the DoTs are up; stop it after 2 ticks once one runs out")
  elseif incin then P("Incinerate", L"otherwise")
  else P("Shadow Bolt", tNight and L"otherwise; at once on a Shadow Trance (Nightfall: instant)" or L"otherwise") end

  -- the notes
  notes[#notes + 1] = (L"How: the WoWSims %s list is played out for %d minutes on one target: the DoTs whenever they are not up, the global cooldown, the casts and the cooldowns; a missed DoT is cast again."):format(
    ({ aff = "aff_wrack", demo = "demo_shadow_brand", destro = "destro" })[listKey], SPAN / 60)
  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (several targets, running, mana and short fights are in it), the suggested one is the model's best order on one target."
  notes[#notes + 1] = (L"Hit and crit from the warlock model: %d%% of spells land (%s%% miss with your %s%% hit); %s%% shadow crit%s, %s%% fire crit; a Destruction crit does %s× (Ruin), a DoT's %s× (Pandemic)."):format(
    Round(land * 100), F1(p.spellMiss), F1(sh.spellHit or 0), F1(critS), (mal > 0 and not malOnSheet) and (L" (with Malevolence's +%d%%)"):format(mal) or "",
    F1(critF), F1(cmD), F1(cmP))
  if tNight then
    notes[#notes + 1] = (L"Nightfall (rank %s): every Corruption and Wrack tick has a %s%% chance to give a Shadow Trance, an instant Shadow Bolt; in the calculation %s a minute."):format(
      tNight.rank, F1(nfChance * 100), F1(pr.proc * 60))
  end
  if isbUp > 0 then notes[#notes + 1] = (L"Improved Shadow Bolt: +%d%% Shadow damage taken %d%% of the time (a Shadow Bolt crit in the last %d s)."):format(Round(isb * 100), Round(isbUp * 100), tISB.vals[2] or 12) end
  if safSUp > 0 or safFUp > 0 then
    notes[#notes + 1] = (L"Shadow and Flame: +%d%% Shadow damage %d%% of the time (Conflagrate), +%d%% Fire damage %d%% of the time (Shadowburn)."):format(
      Round(safS * 100), Round(safSUp * 100), Round(safF * 100), Round(safFUp * 100))
  end
  if tab == 1 and not wrack then
    notes[#notes + 1] = level < R.WRACK[1] and L"Wrack needs level 40: until then Shadow Bolt fills the time between the DoTs (the WoWSims sm_ruin list)."
      or L"Without the Wrack talent Shadow Bolt fills the time between the DoTs (the WoWSims sm_ruin list)."
  end
  if tab == 1 and level >= R.DOOM.level then notes[#notes + 1] = L"The aff_wrack list casts Bane of Doom only on several targets: on one it keeps Bane of Agony up." end
  if tab == 3 and not incin then notes[#notes + 1] = L"Without the Incinerate talent Shadow Bolt is the filler." end
  if tab == 2 then notes[#notes + 1] = L"The demo_shadow_brand list casts Searing Pain to keep Demonic Brand on the target for the demon; that is the demon's damage, so it is not modelled here." end
  if burn then notes[#notes + 1] = L"Shadowburn takes a Soul Shard a cast: without shards it waits; the calculation casts it on its cooldown, as the WoWSims list does with its shards." end
  notes[#notes + 1] = L"The demon is not in the suggested DPS: with fights its damage is in both columns."
  local function BookNote(name, book, has)
    if level < book[1] then return end
    notes[#notes + 1] = has and (L"%s's top rank (%s%d) is from a book: it counts because your spellbook has it."):format(name, WH, book[2])
      or (L"%s's top rank (%s%d) is from a book: it counts once your spellbook has it."):format(name, WH, book[2])
  end
  BookNote("Shadow Bolt", R.SHADOW_BOLT_BOOK, sbBook)
  if corr then BookNote("Corruption", R.CORRUPTION_BOOK, corrBook) end
  if useImmo then BookNote("Immolate", R.IMMOLATE_BOOK, immoBook) end
  notes[#notes + 1] = L"The calculation does not count mana: Life Tap refills it, its time is not in the plan."
  notes[#notes + 1] = L"Not in the DPS above from the WoWSims list: your assigned curse (Curse of the Elements, Recklessness), trinkets and potions, Death Coil and Searing Pain at the end of the fight, and the area part (Hellfire, Bane of Havoc)."
  notes[#notes + 1] = (L"Order: the WoWSims Forever %s list (%s)."):format(({ aff = "aff_wrack", demo = "demo_shadow_brand", destro = "destro" })[listKey], R.WARLOCK_APL[listKey])

  local parts = {}
  if doom then parts[#parts + 1] = "Bane of Doom" elseif agony then parts[#parts + 1] = "Bane of Agony" end
  if corr then parts[#parts + 1] = "Corruption" end
  if siphon then parts[#parts + 1] = "Siphon Life" end
  if useImmo then parts[#parts + 1] = "Immolate" end
  if conf then parts[#parts + 1] = L"Conflagrate on cooldown" end
  if burn then parts[#parts + 1] = L"Shadowburn on cooldown" end
  parts[#parts + 1] = wrack and L"Wrack between them" or (incin and L"Incinerate between them" or L"Shadow Bolt between them")
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  -- pro tips
  local dotShare = rotDps > 0 and (plan.corr * each.corr + plan.agony * each.agony + plan.doom * each.doom + plan.siphon * each.siphon
    + plan.immo * each.immo) / rotDps or 0
  tips[#tips + 1] = { title = L"DoTs first",
    text = (L"%s%% of the suggested damage is your DoTs and their hits: renew each one as soon as it runs out, before any filler."):format(Round(dotShare * 100)) }
  if wrack then
    tips[#tips + 1] = { title = L"Wrack with every DoT up",
      text = (L"While Wrack channels your Corruption, Siphon Life and Bane of Agony tick twice as fast: a Wrack does %d with them here. Start it only when they are all on the target; stop it after 2 ticks if one runs out."):format(Round(each.wrack)) }
  end
  if tNight then
    tips[#tips + 1] = { title = L"Shadow Trance: an instant Shadow Bolt",
      text = (L"Nightfall gives a Shadow Trance about %s times a minute: cast the instant Shadow Bolt (%d damage) before the next filler."):format(F1(pr.proc * 60), Round(each.sb)) }
  end
  if doom then
    tips[#tips + 1] = { title = L"Bane of Doom over Bane of Agony",
      text = (L"Only one Bane fits on a target: Bane of Doom does %d after 60 s and is ready again by then, so the %s list keeps it up instead of Bane of Agony."):format(Round(each.doom), listKey) }
  end
  if conf then
    tips[#tips + 1] = { title = L"Conflagrate on cooldown",
      text = (L"%d damage every %d s; it needs your Immolate%s."):format(Round(each.conf), R.CONFLAG_CD,
        keep >= 1 and L", and Shadow and Flame keeps the Immolate burning" or L" and consumes it: cast Immolate again right after") }
  end
  if burn then
    tips[#tips + 1] = { level = "warn", title = L"Shadowburn needs Soul Shards",
      text = (L"Every Shadowburn (%d damage) takes a Soul Shard: carry them into the fight (Drain Soul on a dying target makes one)."):format(Round(each.burn)) }
  end
  if incin and useImmo then
    tips[#tips + 1] = { title = L"Incinerate after Immolate",
      text = (L"Incinerate does +25%% while Immolate burns on the target: %d with it. Renew Immolate when less than Incinerate's cast is left on it."):format(Round(incHit * (1 + R.INCIN_IMMO) * fM)) }
  end
  if not wrack and not incin then
    tips[#tips + 1] = { title = L"Shadow Bolt between the DoTs",
      text = (L"Shadow Bolt (%d damage, a %s s cast) fills every gap; with the Bane talent its cast is shorter."):format(Round(each.sb), F1(sbCast)) }
  end
  tips[#tips + 1] = { title = L"Life Tap instead of drinking",
    text = L"Life Tap turns health into mana in a global cooldown: the WoWSims lists cast it below 30% mana, and with nothing else to do." }

  return { spec = specName, dps = dps, now = now, fightSecs = fights and secs / fights or nil, priority = priority, tips = tips, rows = rows,
    cooldowns = cooldowns, notes = notes, summary = summary, plan = plan, raw = pr, each = each, rotDps = rotDps, other = proc, off = off,
    nowRates = nowR, land = land, critS = critS, critF = critF, sbCast = sbCast, corrCast = corrCast, list = listKey }
end

---------------------------------------------------------------------------
-- Shaman: Elemental (WA-012a), Enhancement (WA-012b)
---------------------------------------------------------------------------
-- WoWSims Forever's spell rows (sim/core/spelldata/spells_auto_gen.go) and its shaman code
-- (sim/shaman/*.go). A rank's damage is its base points + its gain per level up to its last level.
-- Lightning Bolt { level, id, base, gain, last level, cast, share of spell power }
R.LIGHTNING = { { 1, 403, 16, 0.1, 6, 1.5, 0.429 }, { 8, 529, 30, 0.1, 13, 2, 0.571 }, { 14, 548, 52, 0.3, 19, 2.5, 0.714 },
  { 20, 915, 73, 0.5, 25, 2.5, 0.714 }, { 26, 943, 109, 0.7, 31, 2.5, 0.714 }, { 32, 6041, 148, 1, 37, 2.5, 0.714 },
  { 38, 10391, 194, 1, 43, 2.5, 0.714 }, { 44, 10392, 240, 1.5, 49, 2.5, 0.714 }, { 50, 15207, 295, 1.6, 55, 2.5, 0.714 },
  { 56, 15208, 353, 2.1, 61, 2.5, 0.714 } }
-- Chain Lightning { level, id, base, gain, last level }: 2.5 s cast, 71.4% of spell power, 6 s cooldown
R.CHAIN = { { 32, 421, 215, 1.4, 37 }, { 40, 930, 348, 2.2, 45 }, { 48, 2860, 428, 2.7, 53 }, { 56, 10605, 510, 3.3, 61 } }
R.CHAIN_CAST, R.CHAIN_SP, R.CHAIN_CD = 2.5, 0.714, 6
-- Earth Shock { level, id, base, gain, last level }: instant, 38.6% of spell power
R.EARTH_SHOCK = { { 4, 8042, 20, 0.5, 9 }, { 8, 8044, 36, 0.7, 13 }, { 14, 8045, 67, 0.9, 19 }, { 24, 8046, 130, 1.1, 29 },
  { 36, 10412, 242, 1.3, 41 }, { 48, 10413, 383, 1.6, 53 }, { 60, 10414, 531, 3.4, 65 } }
R.EARTH_SP = 0.386
-- the three shocks share one 6 s cooldown (category 19, shocks.go)
R.SHOCK_CD = 6
-- Flame Shock { level, id, base, gain, last level, a tick }: 21.4% of spell power on the hit, 10% a
-- tick, a tick every 3 s for 12 s; its ticks crit
R.FLAME_SHOCK = { { 10, 8050, 25, 0.8, 15, 7 }, { 18, 8052, 51, 1, 23, 12 }, { 28, 8053, 95, 1.2, 33, 24 },
  { 40, 10447, 164, 1.4, 45, 42 }, { 52, 10448, 245, 1.7, 57, 64 }, { 60, 29228, 292, 3.8, 67, 80 } }
R.FLAME_SP, R.FLAME_TICK_SP, R.FLAME_TICK, R.FLAME_DUR = 0.214, 0.1, 3, 12
-- Fire Nova { level, cast id, base, gain, last level }: the fire totem explodes; 14.3% of spell power,
-- 10 s cooldown; it needs a fire totem standing (fire_totems.go)
R.FIRE_NOVA = { { 12, 408341, 33, 0.4, 17 }, { 22, 408342, 55, 0.6, 27 }, { 32, 408343, 130, 0.9, 37 }, { 42, 408344, 179, 1.1, 47 },
  { 52, 408345, 239, 1.3, 57 } }
R.NOVA_SP, R.NOVA_CD = 0.143, 10
-- Searing Totem { level, id, a hit, duration }: an attack every 2.425 s (2.2 s cast + 0.225), 1.7% of
-- spell power a hit (EV-0011)
R.SEARING = { { 10, 3599, 10, 30 }, { 20, 6363, 15, 35 }, { 30, 6364, 22, 40 }, { 40, 6365, 30, 45 }, { 50, 10437, 39, 50 },
  { 60, 10438, 47, 55 } }
R.SEARING_SP, R.SEARING_PERIOD = 0.017, 2.425
-- Magma Totem { level, id, a pulse }: a pulse every 2 s for 20 s, 3.3% of spell power
R.MAGMA = { { 26, 8190, 20 }, { 36, 10585, 35 }, { 46, 10586, 52 }, { 56, 10587, 73 } }
R.MAGMA_SP, R.MAGMA_PERIOD, R.MAGMA_DUR = 0.033, 2, 20
R.TOTEM_GCD, R.SHAMAN_GCD = 1, 1.5
-- Stormstrike (talent): the weapon's normalized damage, 8 s cooldown, then +20% on your next
-- Lightning Bolt, Chain Lightning or Earth Shock (stormstrike.go)
R.STORMSTRIKE = { id = 17364, level = 40, cd = 8, pct = 0.2 }
-- Lightning Mastery (talent): 15 s, Lightning Bolt's cast −0.5 s, Chain Lightning no cooldown; 2 min
-- (hotfix of December 2026)
R.LMASTERY = { id = 16166, dur = 15, cut = 0.5, cd = 120 }
-- Maelstrom Weapon (talent): each stack takes 20% off Lightning Bolt's cast; 5 stacks make it instant
R.MAELSTROM = { id = 408505, max = 5 }
local SHB = SIM .. "ui/specs/shaman/"
R.SHAMAN_APL = { ele = SHB .. "elemental/builds/default.build.json", enh = SHB .. "enhancement/builds/default.build.json" }

local function ShamanRotation(ctx, tab)
  local M = WA.Model
  local p, sh = ctx.params, ctx.sheet
  if not (p and sh and p.spellCritMult) then return nil, L"the model gave no numbers" end
  local input = ctx.input or {}
  local level = ctx.level or input.level or 0
  local enh = tab == 2
  local specName = enh and "Enhancement" or "Elemental"
  local w = sh.mh
  if enh and not w then return nil, L"you have no weapon: the WoWSims Enhancement list is built on melee" end
  local function T(name) return Talent(ctx, name) end
  local function V(t, i) return t and (t.vals[i] or 0) or 0 end
  local notes, tips = {}, {}
  local tConc, tCoF, tCoT, tOver = T("Concussion"), T("Call of Flame"), T("Call of Thunder"), T("Lightning Overload")
  local tFocus, tAlac, tRev, tTrial = T("Elemental Focus"), T("Elemental Alacrity"), T("Reverberation"), T("Trial by Fire")
  local tLM, tSS, tMW, tFl = T("Lightning Mastery"), T("Stormstrike"), T("Maelstrom Weapon"), T("Flurry")

  local lb = Rank(R.LIGHTNING, level)
  if not lb then return nil, L"the model gave no numbers" end
  local es, fs = Rank(R.EARTH_SHOCK, level), Rank(R.FLAME_SHOCK, level)
  -- rank 6 (29228) is a book (Tablet of Flame Shock VI): only when the spellbook has it
  if fs and fs[2] == 29228 and not (ctx.input.knownIds and ctx.input.knownIds[29228]) then fs = Rank(R.FLAME_SHOCK, 59) end
  local cl = not enh and Rank(R.CHAIN, level) or nil
  local nova = enh and Rank(R.FIRE_NOVA, level) or nil
  local magma = enh and Rank(R.MAGMA, level) or nil
  local searing = not magma and Rank(R.SEARING, level) or nil
  local storm = enh and tSS and level >= R.STORMSTRIKE.level or false
  if not enh then es = nil end -- the elemental list casts Earth Shock only with a buff that is not modelled

  local sp = sh.sp or 0
  local scrit = math.max(0, math.min(sh.spellCrit or 0, 100))
  local cm = p.spellCritMult or 1.5
  local land = 1 - math.max(1, p.spellMiss - (sh.spellHit or 0)) / 100
  local function CF(c) return 1 + math.max(0, math.min(c, 100)) / 100 * (cm - 1) end
  local conc, cof = V(tConc, 1) / 100, V(tCoF, 1) / 100
  local bcrit = scrit + V(tCoT, 1)
  local over = V(tOver, 1) / 100
  local shockCd = R.SHOCK_CD - V(tRev, 1)
  local lbCast = math.max(R.SHAMAN_GCD, lb[6] - V(tAlac, 1))
  local clCast = math.max(R.SHAMAN_GCD, R.CHAIN_CAST - V(tAlac, 1))
  local novaCd = R.NOVA_CD - V(tTrial, 2)
  local flameDur = R.FLAME_DUR + (tCoF and V(tCoF, 2) or 0)
  local flameTicks = math.floor(flameDur / R.FLAME_TICK)
  local focus = tFocus and V(tFocus, 1) / 100 or 0

  local lbHit = land * (Amt(lb, level) + lb[7] * sp) * CF(bcrit) * (1 + conc) * (1 + 0.5 * over)
  -- hotfix of December 2026: Maelstrom Weapon, +3/6/9/12/15% Lightning Bolt damage a stack; the
  -- Enhancement list casts it at 5 stacks only
  if enh and tMW then lbHit = lbHit * (1 + 0.03 * (tMW.rank or 0) * R.MAELSTROM.max) end
  local clHit = cl and land * (Amt(cl, level) + R.CHAIN_SP * sp) * CF(bcrit) * (1 + conc) * (1 + 0.5 * over / 3) or 0
  local esHit = es and land * (Amt(es, level) + R.EARTH_SP * sp) * CF(scrit) * (1 + conc) or 0
  local fsHit = fs and land * (Amt(fs, level) + R.FLAME_SP * sp) * CF(scrit) * (1 + cof) or 0
  local fsTick = fs and land * (fs[6] + R.FLAME_TICK_SP * sp) * CF(scrit) * (1 + cof) or 0
  local novaHit = nova and land * (Amt(nova, level) + R.NOVA_SP * sp) * CF(scrit) * (1 + cof) * (1 + V(tTrial, 1) / 100) or 0
  local magmaDur = R.MAGMA_DUR + (magma and V(tTrial, 3) or 0)
  local totemDur = magma and magmaDur or (searing and searing[4]) or 0
  local totemPeriod = magma and R.MAGMA_PERIOD or R.SEARING_PERIOD
  local totemRank = magma or searing
  local totemHit = totemRank and land * (totemRank[3] + (magma and R.MAGMA_SP or R.SEARING_SP) * sp) * CF(scrit) * (1 + cof) or 0

  -- the weapon: autos, Flurry and Stormstrike (enhancement)
  local auto, swingRate, ssHit, speed, mcrit = 0, 0, 0, 0, 0
  if enh then
    speed = w.speed
    mcrit = math.max(0, math.min(sh.crit or 0, 100)) / 100
    local miss = math.max(0, 5 - (sh.hit or 0)) / 100
    local dodge = math.max(0, (p.dodge or 5) - (p.expOver or 0) - (sh.exp or 0)) / 100
    local flurry = tFl and V(tFl, 1) / 100 or 0
    local haste = 1 + flurry * (1 - (1 - mcrit) ^ 3)
    local avg = (w.min + w.max) / 2 + (sh.ap or 0) / 14 * w.speed
    local mhSub = input.equipped and input.equipped.MAIN_HAND and input.equipped.MAIN_HAND.sub
    local norm = M.NormalizedSpeed(w.sub or mhSub, w.twoHand) or w.speed
    swingRate = haste / speed
    auto = avg * math.max(0, 1 - miss - dodge - mcrit + 2 * mcrit)
    ssHit = ((w.min + w.max) / 2 + (sh.ap or 0) / 14 * norm) * math.max(0, 1 - miss - dodge) * (1 + mcrit)
  end
  local ppm = tMW and V(tMW, 1) or 0
  local meleeLand = enh and math.max(0, 1 - math.max(0, 5 - (sh.hit or 0)) / 100 - math.max(0, (p.dodge or 5) - (sh.exp or 0)) / 100) or 0

  -- the list played out for 5 minutes on one target (after 30 s to settle). Elemental Focus's and
  -- Maelstrom Weapon's chances build up and give the proc at a whole one.
  local WARM, SPAN = 30, 300
  local n = { lb = 0, cl = 0, es = 0, fs = 0, tick = 0, nova = 0, totem = 0, storm = 0, ssBuffed = 0, procCl = 0, mw = 0, tHit = 0 }
  local sums = { lb = 0, cl = 0, es = 0 }
  local t = 0
  local totemEnd, fsEnd, shockReady, clReady, novaReady, ssReady = -1, -1, 0, 0, 0, 0
  local cc, ccAcc, mw, mwAcc, ssUp = false, 0, 0, 0, false
  local function Add(k, v) if t >= WARM then n[k] = n[k] + (v or 1) end end
  local function Focus() ccAcc = ccAcc + focus if ccAcc >= 1 then ccAcc = ccAcc - 1 cc = true end end
  local function Nature(kind)
    local mult = 1
    if ssUp then mult, ssUp = 1 + R.STORMSTRIKE.pct, false end
    if t >= WARM then sums[kind] = sums[kind] + mult end
  end
  local function Pass(dt)
    Add("tick", math.max(0, math.min(dt, fsEnd - t)) / R.FLAME_TICK)
    Add("tHit", math.max(0, math.min(dt, totemEnd - t)) / totemPeriod)
    if enh and ppm > 0 then
      mwAcc = mwAcc + dt * swingRate * meleeLand * ppm * speed / 60
      while mwAcc >= 1 do mwAcc = mwAcc - 1 if mw < R.MAELSTROM.max then mw = mw + 1 Add("mw") end end
    end
    t = t + dt
  end
  while t < WARM + SPAN do
    if totemRank and totemEnd <= t then
      Add("totem") totemEnd = t + R.TOTEM_GCD + totemDur Pass(R.TOTEM_GCD)
    elseif cl and cc and t >= clReady then
      Add("cl") Add("procCl") cc = false Nature("cl") Pass(clCast) clReady = t + R.CHAIN_CD
    elseif fs and fsEnd <= t and t >= shockReady then
      Add("fs") shockReady = t + shockCd fsEnd = t + flameDur Focus() Pass(R.SHAMAN_GCD)
    elseif storm and t >= ssReady then
      Add("storm") ssReady = t + R.STORMSTRIKE.cd ssUp = true
      if ppm > 0 then mwAcc = mwAcc + meleeLand * ppm * speed / 60 end
      Pass(R.SHAMAN_GCD)
    elseif es and t >= shockReady then
      Add("es") shockReady = t + shockCd Nature("es") Focus() Pass(R.SHAMAN_GCD)
    elseif enh and mw >= R.MAELSTROM.max then
      Add("lb") mw = 0 Nature("lb") Pass(R.SHAMAN_GCD)
    elseif nova and t >= novaReady and totemEnd > t then
      Add("nova") novaReady = t + novaCd Focus() Pass(R.SHAMAN_GCD)
    elseif not enh then
      Add("lb") cc = false Nature("lb") Focus() Pass(lbCast)
    else
      Pass(math.max(0.1, math.min(0.5, WARM + SPAN - t)))
    end
  end
  local pr = {}
  for k, v in pairs(n) do pr[k] = v / SPAN end
  local function Buffed(kind, count) return count > 0 and sums[kind] / count or 1 end

  local each = {
    lb = lbHit * Buffed("lb", n.lb), cl = clHit * Buffed("cl", n.cl), es = esHit * Buffed("es", n.es),
    fs = fsHit + (n.fs > 0 and n.tick / n.fs or flameTicks) * fsTick,
    nova = novaHit, totem = n.totem > 0 and n.tHit / n.totem * totemHit or 0, storm = ssHit, auto = auto,
  }
  local plan = { lb = pr.lb, cl = pr.cl, es = pr.es, fs = pr.fs, nova = pr.nova, totem = pr.totem, storm = pr.storm, auto = enh and swingRate or 0 }
  local rotDps = 0
  for k, r in pairs(plan) do rotDps = rotDps + r * (each[k] or 0) end

  -- your fights at the same model; the imbue's hits (Windfury, Flametongue) are in both columns
  local combat = ctx.combat
  local secs = combat and combat.seconds or 0
  local measured = secs > 0
  local castN = combat and combat.casts or {}
  local function Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
    return nil
  end
  local function Rate(name)
    if not measured then return 0 end
    local c = castN[name]
    if c and c > 0 then return c / secs end
    local a = Ab(name)
    return a and a.n / secs or 0
  end
  local totemName = magma and "Magma Totem" or "Searing Totem"
  local own = { ["Lightning Bolt"] = true, ["Chain Lightning"] = true, ["Earth Shock"] = true, ["Flame Shock"] = true,
    ["Flame Shock (dot)"] = true, ["Fire Nova"] = true, ["Searing Totem"] = true, ["Searing Bolt"] = true, ["Magma Totem"] = true,
    Stormstrike = true, Melee = true }
  local off, proc = 0, 0
  if measured then
    local Sm = WA.Shaman
    for _, a in ipairs(combat.abilities or {}) do
      if not own[a.name] then
        if Sm and Sm.IMBUE and Sm.IMBUE[a.name] then proc = proc + (a.dmg or 0) else off = off + (a.dmg or 0) end
      elseif a.name == "Melee" and not enh then off = off + (a.dmg or 0) end
    end
    off, proc = off / secs, proc / secs
  end
  local dps = rotDps + proc
  local nowR, now
  if measured then
    local totemDmg = 0
    for _, nm in ipairs({ "Searing Totem", "Searing Bolt", "Magma Totem" }) do local a = Ab(nm) if a then totemDmg = totemDmg + (a.dmg or 0) end end
    nowR = { lb = Rate("Lightning Bolt"), cl = cl and Rate("Chain Lightning") or nil, es = es and Rate("Earth Shock") or nil,
      fs = fs and Rate("Flame Shock") or nil, nova = nova and Rate("Fire Nova") or nil, storm = storm and Rate("Stormstrike") or nil,
      totem = totemRank and each.totem > 0 and totemDmg / secs / each.totem or nil, auto = enh and Rate("Melee") or nil }
    now = proc + off
    for k, r in pairs(nowR) do now = now + r * (each[k] or 0) end
  end
  local fights = measured and math.max(1, combat.fights or 1) or nil
  local function PerMin(x) return F1(x * 60) .. L"/min" end
  local function Used(name) return fights and (F1((castN[name] or 0) / fights) .. L" per fight") or nil end

  local rows = {}
  local function Row(key, name, when, from)
    local p0, nr = plan[key] or 0, nowR and nowR[key] or nil
    if p0 <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = p0 > 0 and (when):format(PerMin(p0)) or L"not suggested",
      measured = nr and PerMin(nr) or nil, diff = nr and (p0 - nr) * (each[key] or 0) or nil,
      from = from .. (L". %s damage per cast"):format(F1(each[key] or 0)) }
  end
  local outS = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(scrit), F1(cm))
  local outB = (L"%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(math.min(bcrit, 100)), F1(cm))
  if enh then
    Row("auto", "Auto Attack", L"%s, all the time",
      (L"%s%d: your weapon %s–%s, %s s, + %d attack power / 14 × speed%s; the imbue's hits are not here"):format(
        WH, 6603, Num(w.min), Num(w.max), F1(w.speed), Round(sh.ap or 0), tFl and (L", swung faster by Flurry (rank %s)"):format(tFl.rank) or ""))
  end
  if storm then
    Row("storm", "Stormstrike", L"%s, whenever it is ready",
      (L"%s%d: the weapon's normalized damage, instant, %d s cooldown; your next Lightning Bolt or Earth Shock then does +20%%"):format(WH, R.STORMSTRIKE.id, R.STORMSTRIKE.cd))
  end
  if fs then
    Row("fs", "Flame Shock", L"%s, whenever it is not on the target",
      (L"%s%d (from level %d): a hit of %s + 21.4%% of spell power, then a tick of %d + 10%% every 3 s for %d s; a %s s cooldown shared with the other shocks; %s"):format(
        WH, fs[2], fs[1], AmtText(fs, level), fs[6], flameDur, F1(shockCd), outS))
  end
  if es then
    Row("es", "Earth Shock", L"%s, whenever the shock is free",
      (L"%s%d (from level %d): %s + 38.6%% of spell power, instant, %s s cooldown shared with the other shocks; %s"):format(
        WH, es[2], es[1], AmtText(es, level), F1(shockCd), outS))
  end
  if cl then
    Row("cl", "Chain Lightning", L"%s, on Clearcasting",
      (L"%s%d (from level %d): %s + 71.4%% of spell power, %s s cast, 6 s cooldown; %s"):format(WH, cl[2], cl[1], AmtText(cl, level), F1(clCast), outB))
  end
  Row("lb", "Lightning Bolt", enh and L"%s, at 5 Maelstrom Weapon" or L"%s, otherwise",
    (L"%s%d (from level %d): %s + %s of spell power; a %s s cast%s; %s%s"):format(
      WH, lb[2], lb[1], AmtText(lb, level), F1(lb[7] * 100) .. "%", F1(lbCast), enh and L" (instant at 5 stacks)" or "", outB,
      over > 0 and (L"; Lightning Overload +%d%%"):format(Round(over * 50)) or ""))
  if nova then
    Row("nova", "Fire Nova", L"%s, whenever it is ready and a fire totem stands",
      (L"%s%d (from level %d): %s + 14.3%% of spell power, instant, %s s cooldown; %s"):format(WH, nova[2], nova[1], AmtText(nova, level), F1(novaCd), outS))
  end
  if totemRank then
    Row("totem", totemName, L"%s, whenever no fire totem stands",
      (L"%s%d (from level %d): %d a hit every %s s for %d s + %s of spell power; %s"):format(
        WH, totemRank[2], totemRank[1], totemRank[3], F1(totemPeriod), totemDur, magma and "3.3%" or "1.7%", outS))
  end
  if measured and off > 0.05 then
    rows[#rows + 1] = { name = L"Other casts", plan = L"none on one target", measured = F1(off) .. L" DPS", diff = -off,
      from = (L"damage off the WoWSims %s list, measured (several targets, running, mana): the suggestion gives their time to its own list"):format(enh and "enhancement" or "elemental") }
  end

  local cooldowns = {}
  if tLM and not enh then
    local gain = R.LMASTERY.dur / lbCast * (lbCast / math.max(R.SHAMAN_GCD, lbCast - R.LMASTERY.cut) - 1) * lbHit
    cooldowns[#cooldowns + 1] = { name = "Lightning Mastery", value = gain, plan = L"whenever it is ready, with Flame Shock up" .. (L": +%d damage"):format(Round(gain)),
      measured = Used("Lightning Mastery"),
      from = (L"%s%d: 15 s of Lightning Bolt casts %s s shorter and Chain Lightning without a cooldown; 2 min cooldown (the shorter bolts counted)"):format(WH, R.LMASTERY.id, F1(R.LMASTERY.cut)) }
  end

  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if totemRank then P(totemName, L"whenever no fire totem stands") end
  if cooldowns[1] then P("Lightning Mastery", L"whenever it is ready, with Flame Shock up") end
  if cl then P("Chain Lightning", L"on a Clearcasting state") end
  if fs then P("Flame Shock", L"when it is not on the target") end
  if storm then P("Stormstrike", L"whenever it is ready") end
  if es then P("Earth Shock", L"whenever the shock is free") end
  if enh and ppm > 0 then P("Lightning Bolt", L"at 5 stacks of Maelstrom Weapon (instant)") end
  if nova then P("Fire Nova", L"whenever it is ready") end
  if not enh then P("Lightning Bolt", L"otherwise") end

  notes[#notes + 1] = (L"How: the WoWSims %s list is played out for %d minutes on one target, with the procs at their expected rate."):format(enh and "enhancement" or "elemental", SPAN / 60)
  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (several targets, running, mana and short fights are in it), the suggested one is the model's best order on one target."
  notes[#notes + 1] = (L"Spells: %d%% land, %d%% crit (%d%% for Lightning with Call of Thunder), a crit does %s× (Elemental Fury)."):format(Round(land * 100), Round(scrit), Round(math.min(bcrit, 100)), F1(cm))
  if enh then notes[#notes + 1] = L"The weapon imbue's own hits (Windfury, Flametongue) are not in the suggested DPS: with fights they are in both columns." end
  if enh and not magma and searing then notes[#notes + 1] = L"The WoWSims list keeps Magma Totem up from level 26; before that Searing Totem is the fire totem here." end
  if not enh and tFocus and not cl then notes[#notes + 1] = L"Chain Lightning needs level 32: until then a Clearcasting state just goes to the next spell." end
  if not enh then notes[#notes + 1] = L"The elemental list casts Earth Shock only with the Revelation buff, which is not modelled here." end
  notes[#notes + 1] = L"The calculation does not count mana: Water Shield, mana totems and potions are not in it, and neither are the other totems of the list (Windfury, Strength of Earth, Mana Spring)."
  notes[#notes + 1] = (L"Order: the WoWSims Forever %s list (%s)."):format(enh and "enhancement" or "elemental", R.SHAMAN_APL[enh and "enh" or "ele"])

  local parts = {}
  if totemRank then parts[#parts + 1] = totemName end
  if fs then parts[#parts + 1] = L"Flame Shock up" end
  if storm then parts[#parts + 1] = L"Stormstrike on cooldown" end
  if es then parts[#parts + 1] = L"Earth Shock between" end
  if enh then
    if ppm > 0 then parts[#parts + 1] = L"Lightning Bolt at 5 Maelstrom Weapon" end
  else
    if cl then parts[#parts + 1] = L"Chain Lightning on Clearcasting" end
    parts[#parts + 1] = L"Lightning Bolt between them"
  end
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  tips[#tips + 1] = { title = L"Keep a fire totem down",
    text = (L"%s does %d over its %d s here: drop it again as soon as it runs out."):format(totemName, Round(each.totem), totemDur) }
  if fs then
    tips[#tips + 1] = { title = L"Flame Shock first",
      text = (L"%d damage with its ticks over %d s: renew it when it runs out, before the other shocks."):format(Round(each.fs), flameDur) }
  end
  if storm then
    tips[#tips + 1] = { title = L"Stormstrike, then a shock or bolt",
      text = L"Stormstrike raises your next Lightning Bolt or Earth Shock by 20%: cast it on cooldown." }
  end
  if enh and ppm > 0 then
    tips[#tips + 1] = { title = L"Maelstrom Weapon: spend 5 stacks",
      text = (L"At 5 stacks Lightning Bolt is instant (%d damage): about %s times a minute here."):format(Round(each.lb), F1(pr.lb * 60)) }
  end
  if cl then
    tips[#tips + 1] = { title = L"Clearcasting goes to Chain Lightning",
      text = (L"A Clearcasting state makes the next spell free: the elemental list spends it on Chain Lightning (%d damage)."):format(Round(each.cl)) }
  end
  if not enh then
    tips[#tips + 1] = { title = L"Lightning Bolt fills the rest",
      text = (L"%d damage, a %s s cast: cast it whenever nothing above is due."):format(Round(each.lb), F1(lbCast)) }
  end
  tips[#tips + 1] = { title = L"Water Shield for mana",
    text = L"The lists keep Water Shield on before the pull and during the fight: it gives mana back when you are hit or crit." }

  return { spec = specName, dps = dps, now = now, fightSecs = fights and secs / fights or nil, priority = priority, tips = tips, rows = rows,
    cooldowns = cooldowns, notes = notes, summary = summary, plan = plan, raw = pr, each = each, rotDps = rotDps, other = proc, off = off,
    nowRates = nowR, land = land, lbCast = lbCast, shockCd = shockCd, list = enh and "enh" or "ele" }
end

---------------------------------------------------------------------------
-- Paladin: Protection (WA-015b), Retribution (WA-015a)
---------------------------------------------------------------------------
-- WoWSims Forever's spell rows (sim/core/spelldata/spells_auto_gen.go) and its paladin code
-- (sim/paladin/*.go). A value that grows with the level: base + gain a level, up to the last level.
-- Seal of Righteousness { level, seal id, per-hit value, gain, last level }: a swing does value / 100
-- × the weapon's speed × the hand (two-hander 1.2, one-hander 0.85 − 0.2 a second under 2.0) + 12%
-- (two-hander) or 10% of spell power; crit only (seal_of_righteousness.go, EV-0059)
R.SEAL_RIGHT = { { 1, 21084, 108, 18, 7 }, { 10, 20287, 216, 17, 16 }, { 18, 20288, 352, 23, 24 }, { 26, 20289, 541, 31, 32 },
  { 34, 20290, 785, 37, 40 }, { 42, 20291, 1082, 41, 48 }, { 50, 20292, 1407, 47, 56 }, { 58, 20293, 1786, 47, 64 } }
-- Judgement of Righteousness { level, id, base, gain, last level }: 42.9% of spell power
R.JUDGE_RIGHT = { { 1, 20187, 15, 1.8, 7 }, { 10, 20280, 26, 1.9, 16 }, { 18, 20281, 41, 2.4, 24 }, { 26, 20282, 60, 2.8, 32 },
  { 34, 20283, 82, 3.1, 40 }, { 42, 20284, 107, 3.8, 48 }, { 50, 20285, 137, 4.1, 56 }, { 58, 20286, 170, 4.1, 64 } }
-- Seal of Command (talent) { level, seal id }: 7 procs a minute (the WoWSims number), 70% of weapon
-- damage (your spell power in it at 29%) as Holy damage (seal_of_command.go, EV-0061)
R.SEAL_COMMAND = { { 20, 20375 }, { 30, 20915 }, { 40, 20918 }, { 50, 20919 }, { 60, 20920 } }
R.SOC_PPM, R.SOC_PCT, R.SOC_SP = 7, 0.7, 0.29
-- Judgement of Command { level, id, base, gain, last level }: half of it on a target that is not stunned
R.JUDGE_COMMAND = { { 20, 20467, 97, 5.6, 28 }, { 30, 20963, 153, 6.1, 38 }, { 40, 20964, 214, 5.6, 48 },
  { 50, 20965, 274, 6.1, 58 }, { 60, 20966, 356, 6.1, 68 } }
-- Seal of Fury { level, seal id, a swing }: + 10% of spell power; Judgement of Fury { level, id, base, gain, last level }
R.SEAL_FURY = { { 10, 1311649, 6 }, { 18, 1311656, 9 }, { 26, 20163, 14 }, { 34, 20419, 19 }, { 42, 20421, 25 }, { 50, 20422, 32 }, { 58, 20423, 35 } }
R.JUDGE_FURY = { { 10, 1311650, 23, 1.71, 16 }, { 18, 1311655, 36.9, 2.16, 24 }, { 26, 20183, 54, 2.52, 31 }, { 34, 20411, 74, 2.79, 40 },
  { 42, 20412, 96, 3.42, 48 }, { 50, 20413, 123, 3.69, 56 }, { 58, 20414, 153, 3.69, 64 } }
R.JUDGE_SP, R.FURY_SP = 0.429, 0.1
R.JUDGEMENT = { id = 20271, level = 4, cd = 10 }
R.SEAL_DUR = 30
-- Holy Strike { level, id, flat, gain, last level, weapon percent }: percent × (normalized weapon
-- damage + flat + 42.9% of spell power); 10 s cooldown (holy_strike.go)
R.HOLY_STRIKE = { { 6, 679, 12, 0.1, 11, 0.25 }, { 12, 678, 17, 0.1, 17, 0.29 }, { 20, 1866, 19, 0.2, 25, 0.32 }, { 28, 680, 24, 0.3, 33, 0.36 },
  { 36, 2495, 31, 1, 41, 0.39 }, { 44, 5569, 53, 1.5, 49, 0.43 }, { 52, 10332, 68, 2.8, 57, 0.46 }, { 60, 10333, 93, 3.2, 65, 0.5 } }
R.HS_SP, R.HS_CD = 0.429, 10
-- Consecration { level, id, a tick, the bonus tick on the first 4 enemies }: 8 ticks over 8 s, the
-- bonus + 4.2% of spell power; every tick rolls hit and crit; 8 s cooldown (consecration.go)
R.CONSECRATION = { { 20, 26573, 2, 4 }, { 30, 20116, 3, 7 }, { 40, 20922, 6, 11 }, { 50, 20923, 8, 20 }, { 60, 20924, 12, 27 } }
R.CONS_SP, R.CONS_TICKS, R.CONS_CD = 0.042, 8, 8
-- Holy Shock (talent) { level, id, damage }: 42.9% of spell power, 10 s cooldown
R.HOLY_SHOCK = { { 30, 1311606, 134 }, { 40, 20473, 182 }, { 48, 20929, 258 }, { 56, 20930, 348 } }
R.SHOCK_SP, R.HSHOCK_CD = 0.429, 10
R.PALADIN_GCD = 1.5
local PHB = SIM .. "ui/specs/paladin/"
R.PALADIN_APL = { ret = PHB .. "retribution/apls/default.apl.siml", prot = PHB .. "protection/apls/default.apl.siml" }

local function PaladinRotation(ctx, tab)
  local p, sh = ctx.params, ctx.sheet
  if not (p and sh) then return nil, L"the model gave no numbers" end
  local w = sh.mh
  if not w then return nil, L"you have no weapon: the WoWSims paladin lists are built on melee" end
  local input = ctx.input or {}
  local level = ctx.level or input.level or 0
  local prot = tab == 2
  local specName = prot and "Protection" or "Retribution"
  local function T(name) return Talent(ctx, name) end
  local function V(t, i) return t and (t.vals[i] or 0) or 0 end
  local tIJ, tSoC, tArb, t2H = T("Improved Judgement"), T("Seal of Command"), T("Sacred Arbiter"), T("Two-Handed Weapon Specialization")
  local tShieldsworn, tHShock, tSwift, tSeals = T("Shieldsworn"), T("Holy Shock"), T("Swift Judgement"), T("Improved Seals")
  local notes, tips = {}, {}

  local sealKind = prot and (level >= R.SEAL_FURY[1][1] and "fury" or "right") or (tSoC and level >= 20 and "command" or "right")
  local seal = Rank(sealKind == "fury" and R.SEAL_FURY or (sealKind == "command" and R.SEAL_COMMAND or R.SEAL_RIGHT), level)
  local judge = level >= R.JUDGEMENT.level and Rank(sealKind == "fury" and R.JUDGE_FURY or (sealKind == "command" and R.JUDGE_COMMAND or R.JUDGE_RIGHT), level) or nil
  local hs = Rank(R.HOLY_STRIKE, level)
  local cons = Rank(R.CONSECRATION, level)
  local shock = prot and tHShock and Rank(R.HOLY_SHOCK, level) or nil
  local swift = prot and tSwift and judge and true or false
  if not seal then return nil, L"the model gave no numbers" end
  local sealName = sealKind == "fury" and "Seal of Fury" or (sealKind == "command" and "Seal of Command" or "Seal of Righteousness")
  local hsCd = R.HS_CD - V(tShieldsworn, 1)
  local judgeCd = R.JUDGEMENT.cd - V(tIJ, 1)

  local sp = sh.sp or 0
  local ap = sh.ap or 0
  local mcrit = math.max(0, math.min(sh.crit or 0, 100)) / 100
  local miss = math.max(0, 5 - (sh.hit or 0)) / 100
  local dodge = math.max(0, (p.dodge or 5) - (p.expOver or 0) - (sh.exp or 0)) / 100
  local yellow = math.max(0, 1 - miss - dodge) * (1 + mcrit)
  local rangedF = (1 - miss) * (1 + mcrit)
  local scrit = math.max(0, math.min(input.spellCrit or 0, 100)) / 100
  local spellLand = 1 - math.max(1, (p.spellMiss or 4) - (input.spellHit or 0)) / 100
  local spellF = spellLand * (1 + 0.5 * scrit)
  local two = w.twoHand
  local hand2 = two and V(t2H, 1) / 100 or 0
  local all = 1 + hand2
  local sealMult = 1 + V(tSeals, 1) / 100
  local speed = w.speed
  local wavg = (w.min + w.max) / 2
  local weapon = wavg + ap / 14 * speed
  local norm = wavg + ap / 14 * (w.norm or speed)

  local auto = weapon * math.max(0, 1 - miss - dodge - mcrit + 2 * mcrit) * all
  local sealHit, sealChance = 0, 1
  if sealKind == "command" then
    sealChance = math.min(1, R.SOC_PPM * speed / 60)
    sealHit = (weapon + R.SOC_SP * sp) * R.SOC_PCT * sealMult * yellow * all
  elseif sealKind == "fury" then
    sealHit = (seal[3] + R.FURY_SP * sp) * sealMult * (1 + mcrit) * all
  else
    local value = seal[3] + seal[4] * math.max(0, math.min(level, seal[5]) - seal[1])
    local hand = two and 1.2 or 0.85 - 0.2 * math.max(0, 2 - speed)
    sealHit = (value / 100 * speed * hand + (two and 0.12 or 0.1) * sp) * sealMult * (1 + mcrit) * all
  end
  local judgeHit = 0
  if judge then
    local base = Amt(judge, level)
    if sealKind == "command" then judgeHit = (base / 2 + R.JUDGE_SP * sp) * yellow * all
    else judgeHit = (base + R.JUDGE_SP * sp) * rangedF * all end
  end
  local hsHit = hs and hs[6] * (norm + Amt(hs, level) + R.HS_SP * sp) * yellow * all * (1 + V(tArb, 1) / 100) or 0
  local consTick = cons and (cons[3] + cons[4] + R.CONS_SP * sp) * spellF * all or 0
  local shockHit = shock and (shock[3] + R.SHOCK_SP * sp) * spellF * all or 0

  -- the list played out for 5 minutes on one target (after 30 s to settle): autos all the time (a
  -- seal's hit with every swing that procs it), Judgement off the global cooldown, the rest by it
  local WARM, SPAN, GCD = 30, 300, R.PALADIN_GCD
  local n = { judge = 0, seal = 0, hs = 0, cons = 0, shock = 0 }
  local t = 0
  local sealEnd, judgeReady, hsReady, consReady, shockReady = -1, 0, 0, 0, 0
  local function Add(k) if t >= WARM then n[k] = n[k] + 1 end end
  while t < WARM + SPAN do
    if judge and t >= judgeReady and sealEnd > t then Add("judge") judgeReady = t + judgeCd end
    if not prot and hs and t >= hsReady then
      Add("hs") hsReady = t + hsCd t = t + GCD
    elseif sealEnd <= t then
      Add("seal") sealEnd = t + R.SEAL_DUR t = t + GCD
    elseif cons and t >= consReady then
      Add("cons") consReady = t + R.CONS_CD t = t + GCD
    elseif shock and t >= shockReady then
      Add("shock") shockReady = t + R.HSHOCK_CD t = t + GCD
    elseif prot and hs and t >= hsReady then
      Add("hs") hsReady = t + hsCd t = t + GCD
    else
      local nextAt = math.huge
      for _, x in ipairs({ judge and judgeReady or math.huge, hs and hsReady or math.huge, cons and consReady or math.huge,
        shock and shockReady or math.huge, sealEnd }) do if x > t then nextAt = math.min(nextAt, x) end end
      t = math.max(t + 0.1, math.min(nextAt, WARM + SPAN))
    end
  end
  local pr = {}
  for k, v in pairs(n) do pr[k] = v / SPAN end

  local swings = 1 / speed
  local procRate = swings * (1 - miss - dodge) * sealChance
  local each = { auto = auto, proc = sealHit, judge = judgeHit, hs = hsHit, cons = R.CONS_TICKS * consTick, shock = shockHit }
  local plan = { auto = swings, proc = procRate, judge = pr.judge, hs = pr.hs, cons = pr.cons, shock = pr.shock }
  local rotDps = 0
  for k, r in pairs(plan) do rotDps = rotDps + r * (each[k] or 0) end

  local combat = ctx.combat
  local secs = combat and combat.seconds or 0
  local measured = secs > 0
  local castN = combat and combat.casts or {}
  local function Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
    return nil
  end
  local function Rate(name, per)
    if not measured then return 0 end
    local c = castN[name]
    if c and c > 0 then return c / secs end
    local a = Ab(name)
    return a and a.n / math.max(1, per or 1) / secs or 0
  end
  local judgeName = sealKind == "fury" and "Judgement of Fury" or (sealKind == "command" and "Judgement of Command" or "Judgement of Righteousness")
  local own = { Melee = true, [sealName] = true, [judgeName] = true, ["Holy Strike"] = true, Consecration = true, ["Holy Shock"] = true }
  local off = 0
  if measured then
    for _, a in ipairs(combat.abilities or {}) do if not own[a.name] then off = off + (a.dmg or 0) end end
    off = off / secs
  end
  local dps = rotDps
  local nowR, now
  if measured then
    nowR = { auto = Rate("Melee"), proc = Rate(sealName), judge = judge and Rate(judgeName) or nil, hs = hs and Rate("Holy Strike") or nil,
      cons = cons and Rate("Consecration", R.CONS_TICKS) or nil, shock = shock and Rate("Holy Shock") or nil }
    now = off
    for k, r in pairs(nowR) do now = now + r * (each[k] or 0) end
  end
  local fights = measured and math.max(1, combat.fights or 1) or nil
  local function PerMin(x) return F1(x * 60) .. L"/min" end
  local function Used(name) return fights and (F1((castN[name] or 0) / fights) .. L" per fight") or nil end

  local rows = {}
  local function Row(key, name, when, from)
    local p0, nr = plan[key] or 0, nowR and nowR[key] or nil
    if p0 <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = p0 > 0 and (when):format(PerMin(p0)) or L"not suggested",
      measured = nr and PerMin(nr) or nil, diff = nr and (p0 - nr) * (each[key] or 0) or nil,
      from = from .. (L". %s damage per cast"):format(F1(each[key] or 0)) }
  end
  local meleeOut = (L"%d%% miss, %d%% dodge, %d%% crit"):format(Round(miss * 100), Round(dodge * 100), Round(mcrit * 100))
  local spellOut = (L"%d%% land, %d%% spell crit (a crit does 1.5×)"):format(Round(spellLand * 100), Round(scrit * 100))
  Row("auto", "Auto Attack", L"%s, all the time",
    (L"%s%d: your weapon %s–%s, %s s, + %d attack power / 14 × speed; %s"):format(WH, 6603, Num(w.min), Num(w.max), F1(speed), Round(ap), meleeOut))
  local sealFrom
  if sealKind == "command" then
    sealFrom = (L"%s%d (from level %d): 7 procs a minute, 70%% of weapon damage + 29%% of spell power as Holy damage; %s"):format(WH, seal[2], seal[1], meleeOut)
  elseif sealKind == "fury" then
    sealFrom = (L"%s%d (from level %d): every swing that lands does %d + 10%% of spell power as Holy damage, %d%% crit"):format(WH, seal[2], seal[1], seal[3], Round(mcrit * 100))
  else
    sealFrom = (L"%s%d (from level %d): every swing that lands does Holy damage by the weapon's speed + %d%% of spell power, %d%% crit"):format(
      WH, seal[2], seal[1], two and 12 or 10, Round(mcrit * 100))
  end
  Row("proc", sealName, L"%s from your swings", sealFrom)
  if judge then
    Row("judge", "Judgement", L"%s, whenever it is ready",
      (L"%s%d: %s; %s + 42.9%% of spell power%s, off the global cooldown, %d s cooldown%s"):format(WH, R.JUDGEMENT.id, judgeName,
        AmtText(judge, level), sealKind == "command" and L" (half on a target that is not stunned)" or "", judgeCd,
        tIJ and (L" (Improved Judgement rank %s)"):format(tIJ.rank) or ""))
  end
  if hs then
    Row("hs", "Holy Strike", L"%s, whenever it is ready",
      (L"%s%d (from level %d): %d%% of (normalized weapon damage + %s + 42.9%% of spell power), instant, %d s cooldown; %s%s"):format(
        WH, hs[2], hs[1], Round(hs[6] * 100), AmtText(hs, level), hsCd, meleeOut,
        tArb and (L"; Sacred Arbiter +%d%%"):format(V(tArb, 1)) or ""))
  end
  if cons then
    Row("cons", "Consecration", L"%s, whenever it is ready",
      (L"%s%d (from level %d): 8 ticks over 8 s of %d + %d (with 4.2%% of spell power) on the first 4 enemies, 8 s cooldown; %s"):format(
        WH, cons[2], cons[1], cons[3], cons[4], spellOut))
  end
  if shock then
    Row("shock", "Holy Shock", L"%s, whenever it is ready",
      (L"%s%d (from level %d): %d + 42.9%% of spell power, instant, 10 s cooldown; %s"):format(WH, shock[2], shock[1], shock[3], spellOut))
  end
  if measured and off > 0.05 then
    rows[#rows + 1] = { name = L"Other casts", plan = L"none on one target", measured = F1(off) .. L" DPS", diff = -off,
      from = (L"damage off the WoWSims %s list, measured (several targets, running, mana): the suggestion gives their time to its own list"):format(specName) }
  end

  local cooldowns = {}
  if swift then
    cooldowns[#cooldowns + 1] = { name = "Swift Judgement", value = judgeHit, plan = L"right after Judgement, whenever it is ready" .. (L": +%d damage"):format(Round(judgeHit)),
      measured = Used("Swift Judgement"),
      from = (L"%s%d: unleashes your seal's judgement once more without spending the seal; 60 s cooldown"):format(WH, 1310994) }
  end

  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if judge then P("Judgement", L"whenever it is ready (off the global cooldown)") end
  if swift then P("Swift Judgement", L"right after Judgement, whenever it is ready") end
  if not prot and hs then P("Holy Strike", L"whenever it is ready") end
  P(sealName, L"when it runs out (30 s)")
  if cons then P("Consecration", L"whenever it is ready (and you have mana)") end
  if shock then P("Holy Shock", L"whenever it is ready") end
  if prot and hs then P("Holy Strike", L"whenever it is ready") end

  notes[#notes + 1] = (L"How: the WoWSims %s list is played out for %d minutes on one target: autos all the time, Judgement and the strikes on their cooldowns."):format(specName, SPAN / 60)
  notes[#notes + 1] = L"A calculation, not a mistake: the measured column is the average of your fights (several targets, running, mana and short fights are in it), the suggested one is the model's best order on one target."
  if hand2 > 0 then notes[#notes + 1] = (L"Two-Handed Weapon Specialization: +%d%% to all of it."):format(Round(hand2 * 100)) end
  notes[#notes + 1] = L"Not in the DPS above: Hammer of Wrath (only near the end), Exorcism (undead and demons), Vengeance, the judgement the list puts on the target first (Seal of the Crusader) and Unsealed Wrath's twisting of seals."
  if prot then notes[#notes + 1] = L"Holy Shield and Reckoning work on blocked and received hits: their damage is only in the measured column." end
  notes[#notes + 1] = L"The calculation does not count mana: a long fight can run out of it."
  notes[#notes + 1] = (L"Order: the WoWSims Forever %s list (%s)."):format(specName, R.PALADIN_APL[prot and "prot" or "ret"])

  local parts = { sealName }
  if judge then parts[#parts + 1] = L"Judgement on cooldown" end
  if hs then parts[#parts + 1] = L"Holy Strike on cooldown" end
  if cons then parts[#parts + 1] = "Consecration" end
  local summary = (L"%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (L" (the model at your measured rates: " .. F1(now) .. ")") or "")

  tips[#tips + 1] = { title = L"Never drop the seal",
    text = (L"%s does %d damage a proc here: recast it as soon as its 30 s run out. Judgement does not consume it."):format(sealName, Round(sealHit)) }
  if judge then
    tips[#tips + 1] = { title = L"Judgement is free of the global cooldown",
      text = (L"%d damage every %d s: press it the moment it is ready, even between two other spells."):format(Round(judgeHit), judgeCd) }
  end
  if hs then
    tips[#tips + 1] = { title = L"Holy Strike on cooldown",
      text = (L"%d damage every %d s."):format(Round(hsHit), hsCd) }
  end
  if cons and not prot then
    tips[#tips + 1] = { title = L"Consecration needs the mana",
      text = L"The retribution list casts it only above 10% mana: with less, keep the mana for your seal and Judgement." }
  end
  tips[#tips + 1] = { title = L"The weapon matters",
    text = (L"Your autos, Holy Strike and your seal all grow with the weapon: it does %s–%s every %s s."):format(Num(w.min), Num(w.max), F1(speed)) }

  return { spec = specName, dps = dps, now = now, fightSecs = fights and secs / fights or nil, priority = priority, tips = tips, rows = rows,
    cooldowns = cooldowns, notes = notes, summary = summary, plan = plan, raw = pr, each = each, rotDps = rotDps, other = 0, off = off,
    nowRates = nowR, judgeCd = judgeCd, hsCd = hsCd, seal = sealName, list = prot and "prot" or "ret" }
end

---------------------------------------------------------------------------
-- Priest: Shadow (WA-014a)
---------------------------------------------------------------------------
-- WoWSims Forever's spell rows and its priest code (sim/priest/*.go). Every shadow DoT's tick can
-- crit (the rows' Periodic Can Crit).
-- Shadow Word: Pain { level, id, a tick }: a tick every 3 s for 18 s, 20% of spell power a tick
-- Smite and Holy Fire { level, id } (WA-004, the rank you have now): the ranks and ids of the spell data
-- (WoWSims Forever d5144855 spells_auto_gen.go), the levels the same as the priest model's tables
R.SMITE = { { 1, 585 }, { 6, 591 }, { 14, 598 }, { 22, 984 }, { 30, 1004 }, { 38, 6060 }, { 46, 10933 }, { 54, 10934 } }
R.HOLY_FIRE = { { 20, 14914 }, { 24, 15262 }, { 30, 15263 }, { 36, 15264 }, { 42, 15265 }, { 48, 15266 }, { 54, 15267 }, { 60, 15261 } }
R.SWPAIN = { { 4, 589, 5 }, { 10, 594, 10 }, { 18, 970, 18 }, { 26, 992, 30 }, { 34, 2767, 48 }, { 42, 10892, 71 }, { 50, 10893, 97 }, { 58, 10894, 127 } }
R.SWP_SP, R.SWP_TICK, R.SWP_DUR = 0.2, 3, 18
-- Mind Blast { level, id, base, gain a level, last level }: 1.5 s cast, 8 s cooldown, 42.9%
R.MIND_BLAST = { { 10, 8092, 39, 0.6, 15 }, { 16, 8102, 68, 0.9, 21 }, { 22, 8103, 101, 1.1, 27 }, { 28, 8104, 151, 1.4, 33 },
  { 34, 8105, 196, 1.6, 39 }, { 40, 8106, 258, 1.9, 45 }, { 46, 10945, 324, 2.1, 51 }, { 52, 10946, 405, 2.4, 57 }, { 58, 10947, 485, 2.6, 63 } }
R.MB_SP, R.MB_CAST, R.MB_CD = 0.429, 1.5, 8
-- Mind Flay (talent) { level, id, a tick }: a 3 s channel, 3 ticks, 16.7% a tick; Improved Mind Flay
-- makes each tick deal more than the one before (mind_flay.go)
R.MIND_FLAY = { { 20, 15407, 21 }, { 28, 17311, 34 }, { 36, 17312, 51 }, { 44, 17313, 75 }, { 52, 17314, 98 }, { 60, 18807, 130 } }
R.MF_SP, R.MF_TICKS, R.MF_DUR = 0.167, 3, 3
-- Devouring Plague { level, id, a tick }: 24 s, a tick every 3 s, 10% a tick, 24 s cooldown; only
-- when your spellbook has it
R.PLAGUE = { { 20, 2944, 16 }, { 28, 19276, 29 }, { 36, 19277, 43 }, { 44, 19278, 61 }, { 52, 19279, 82 }, { 60, 19280, 106 } }
R.DP_SP, R.DP_TICK, R.DP_DUR, R.DP_CD = 0.1, 3, 24, 24
-- Starshards { level, id, a tick }: a 6 s channel, 6 ticks, 16.7% a tick, 30 s cooldown; only when
-- your spellbook has it
R.STARSHARDS = { { 10, 10797, 27 }, { 18, 19296, 50 }, { 26, 19299, 88 }, { 34, 19302, 127 }, { 42, 19303, 178 }, { 50, 19304, 240 }, { 58, 19305, 300 } }
R.SS_SP, R.SS_TICKS, R.SS_DUR, R.SS_CD = 0.167, 6, 6, 30
-- Shadow Word: Death { level, id, base, gain, last level }: instant, 42.9%, 18 s cooldown; it also
-- costs you 150% of ... health (shadow_word_death.go)
R.SWDEATH = { { 32, 1309595, 295, 1.5, 37 }, { 40, 1309633, 370, 1.9, 45 }, { 48, 1309635, 403, 2.2, 53 }, { 56, 1309636, 448, 2.5, 61 } }
R.SWD_SP, R.SWD_CD = 0.429, 18
R.PRIEST_GCD = 1.5
R.PRIEST_APL = SIM .. "ui/specs/priest/dps/defaults.siml"

local function ShadowPriest(ctx)
  local p, sh = ctx.params, ctx.sheet
  if not (p and sh and p.spellMiss) then return nil, "the model gave no numbers" end
  local input = ctx.input or {}
  local level = ctx.level or input.level or 0
  local ids = input.knownIds
  local function T(name) return Talent(ctx, name) end
  local function V(t, i) return t and (t.vals[i] or 0) or 0 end
  local tFocus, tIMB, tISWP, tMF, tIMF, tWeave, tDark, tForm = T("Shadow Focus"), T("Improved Mind Blast"), T("Improved Shadow Word: Pain"),
    T("Mind Flay"), T("Improved Mind Flay"), T("Shadow Weaving"), T("Darkness"), T("Shadowform")
  local notes, tips = {}, {}
  -- a racial or quest spell counts only when the spellbook has a rank of it
  local function Known(list)
    local r = Rank(list, level)
    if not (r and ids) then return nil end
    for _, x in ipairs(list) do if ids[x[2]] then return r end end
    return nil
  end
  local swp = Rank(R.SWPAIN, level)
  local mb = Rank(R.MIND_BLAST, level)
  local flay = tMF and Rank(R.MIND_FLAY, level) or nil
  local plague = Known(R.PLAGUE)
  local shards = Known(R.STARSHARDS)
  local swd = Rank(R.SWDEATH, level)
  if swd and ids then
    local has = false
    for _, x in ipairs(R.SWDEATH) do if ids[x[2]] then has = true end end
    if not has then swd = nil end
  end
  if not swp then return nil, "Shadow Word: Pain needs level 4" end

  local sp = sh.spShadow or sh.sp or 0
  local crit = math.max(0, math.min(sh.critShadow or sh.spellCrit or 0, 100)) / 100
  local land = 1 - math.max(1, p.spellMiss - (sh.spellHit or 0) - V(tFocus, 1)) / 100
  local cm = tForm and 1.5 + 0.5 * V(tForm, 3) / 100 or 1.5
  local form = 1 + (tForm and V(tForm, 1) or 0) / 100
  local weave = tWeave and (V(tWeave, 2) * V(tWeave, 4)) / 100 or 0
  local mult = form * (1 + V(tDark, 1) / 100) * (1 + weave)
  local function CF() return 1 + crit * (cm - 1) end
  local GCD = R.PRIEST_GCD
  local swpDur = R.SWP_DUR + V(tISWP, 1)
  local mbCd = R.MB_CD - V(tIMB, 1)

  local swpTick = (swp[3] + R.SWP_SP * sp) * CF() * mult
  local mbHit = mb and land * (Amt(mb, level) + R.MB_SP * sp) * CF() * mult or 0
  local ramp = 1 + V(tIMF, 1) / 100
  local flayCast = 0
  if flay then
    local tick = (flay[3] + R.MF_SP * sp) * CF() * mult
    for n = 0, R.MF_TICKS - 1 do flayCast = flayCast + tick * ramp ^ n end
    flayCast = flayCast * land
  end
  local plagueTick = plague and (plague[3] + R.DP_SP * sp) * CF() * mult or 0
  local shardCast = shards and land * R.SS_TICKS * (shards[3] + R.SS_SP * sp) * CF() * mult or 0
  local swdHit = swd and land * (Amt(swd, level) + R.SWD_SP * sp) * CF() * mult or 0
  -- the list casts Starshards only when it does more per second of casting than Mind Flay
  if shards and flay and shardCast / R.SS_DUR <= flayCast / R.MF_DUR then shards = nil end

  -- the list played out for 5 minutes on one target (after 30 s to settle)
  local WARM, SPAN = 30, 300
  local n = { swp = 0, mb = 0, flay = 0, plague = 0, shards = 0, swd = 0, tSwp = 0, tDp = 0 }
  local t, swpEnd, dpEnd = 0, -1, -1
  local mbReady, dpReady, ssReady, swdReady = 0, 0, 0, 0
  local function Add(k, v) if t >= WARM then n[k] = n[k] + (v or 1) end end
  local function Pass(dt)
    Add("tSwp", math.max(0, math.min(dt, swpEnd - t)) / R.SWP_TICK)
    Add("tDp", math.max(0, math.min(dt, dpEnd - t)) / R.DP_TICK)
    t = t + dt
  end
  while t < WARM + SPAN do
    if swpEnd <= t then
      Add("swp") local ct = GCD / land swpEnd = t + ct + swpDur Pass(ct)
    elseif plague and dpEnd <= t and t >= dpReady then
      Add("plague") local ct = GCD / land dpReady = t + R.DP_CD dpEnd = t + ct + R.DP_DUR Pass(ct)
    elseif mb and t >= mbReady then
      Add("mb") mbReady = t + R.MB_CAST + mbCd Pass(R.MB_CAST)
    elseif swd and t >= swdReady then
      Add("swd") swdReady = t + R.SWD_CD Pass(GCD)
    elseif shards and t >= ssReady and (not mb or mbReady - t >= 4) then
      Add("shards") ssReady = t + R.SS_CD Pass(R.SS_DUR)
    elseif flay then
      Add("flay") Pass(R.MF_DUR)
    else
      local nextAt = swpEnd
      if mb then nextAt = math.min(nextAt, mbReady) end
      Pass(math.max(0.1, math.min(nextAt - t, 3)))
    end
  end
  local pr = {}
  for k, v in pairs(n) do pr[k] = v / SPAN end
  local function Per(total, casts) return casts > 0 and total / casts or 0 end
  local each = { swp = Per(pr.tSwp, pr.swp) * swpTick, mb = mbHit, flay = flayCast, plague = Per(pr.tDp, pr.plague) * plagueTick,
    shards = shardCast, swd = swdHit }
  local plan = { swp = pr.swp, mb = pr.mb, flay = pr.flay, plague = pr.plague, shards = pr.shards, swd = pr.swd }
  local rotDps = 0
  for k, r in pairs(plan) do rotDps = rotDps + r * (each[k] or 0) end

  local combat = ctx.combat
  local secs = combat and combat.seconds or 0
  local measured = secs > 0
  local castN = combat and combat.casts or {}
  local function Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
  end
  local function Rate(name, per)
    if not measured then return 0 end
    local c = castN[name]
    if c and c > 0 then return c / secs end
    local a = Ab(name) or Ab(name .. " (dot)")
    return a and a.n / math.max(1, per or 1) / secs or 0
  end
  local own = { ["Shadow Word: Pain"] = true, ["Shadow Word: Pain (dot)"] = true, ["Mind Blast"] = true, ["Mind Flay"] = true,
    ["Mind Flay (dot)"] = true, ["Devouring Plague"] = true, ["Devouring Plague (dot)"] = true, Starshards = true,
    ["Starshards (dot)"] = true, ["Shadow Word: Death"] = true }
  local off = 0
  if measured then
    for _, a in ipairs(combat.abilities or {}) do if not own[a.name] then off = off + (a.dmg or 0) end end
    off = off / secs
  end
  local dps = rotDps
  local nowR, now
  if measured then
    nowR = { swp = Rate("Shadow Word: Pain", swpDur / R.SWP_TICK), mb = mb and Rate("Mind Blast") or nil,
      flay = flay and Rate("Mind Flay", R.MF_TICKS) or nil, plague = plague and Rate("Devouring Plague", R.DP_DUR / R.DP_TICK) or nil,
      shards = shards and Rate("Starshards", R.SS_TICKS) or nil, swd = swd and Rate("Shadow Word: Death") or nil }
    now = off
    for k, r in pairs(nowR) do now = now + r * (each[k] or 0) end
  end
  local fights = measured and math.max(1, combat.fights or 1) or nil
  local function PerMin(x) return F1(x * 60) .. "/min" end

  local rows = {}
  local out = ("%d%% land, %d%% crit (a crit does %s×)"):format(Round(land * 100), Round(crit * 100), F1(cm))
  local function Row(key, name, when, from)
    local p0, nr = plan[key] or 0, nowR and nowR[key] or nil
    if p0 <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = p0 > 0 and (when):format(PerMin(p0)) or "not suggested",
      measured = nr and PerMin(nr) or nil, diff = nr and (p0 - nr) * (each[key] or 0) or nil,
      from = from .. (". %s damage per cast"):format(F1(each[key] or 0)) }
  end
  Row("swp", "Shadow Word: Pain", "%s, whenever it is not on the target",
    ("%s%d (from level %d): a tick of %d + 20%% of spell power every 3 s for %d s, instant; its ticks crit; %s"):format(WH, swp[2], swp[1], swp[3], swpDur, out))
  if plague then
    Row("plague", "Devouring Plague", "%s, whenever it is not on the target",
      ("%s%d (from level %d): a tick of %d + 10%% every 3 s for 24 s, 24 s cooldown; %s"):format(WH, plague[2], plague[1], plague[3], out))
  end
  if mb then
    Row("mb", "Mind Blast", "%s, whenever it is ready",
      ("%s%d (from level %d): %s + 42.9%% of spell power, 1.5 s cast, %s s cooldown; %s"):format(WH, mb[2], mb[1], AmtText(mb, level), F1(mbCd), out))
  end
  if swd then
    Row("swd", "Shadow Word: Death", "%s, whenever it is ready",
      ("%s%d (from level %d): %s + 42.9%% of spell power, instant, 18 s cooldown; it costs you health; %s"):format(WH, swd[2], swd[1], AmtText(swd, level), out))
  end
  if shards then
    Row("shards", "Starshards", "%s, when Mind Blast is 4 s or more away",
      ("%s%d (from level %d): 6 ticks of %d + 16.7%% over 6 s, 30 s cooldown; %s"):format(WH, shards[2], shards[1], shards[3], out))
  end
  if flay then
    Row("flay", "Mind Flay", "%s, otherwise",
      ("%s%d (from level %d): 3 ticks of %d + 16.7%% over a 3 s channel%s; %s"):format(WH, flay[2], flay[1], flay[3],
        ramp > 1 and (", each tick +%d%% on the one before (Improved Mind Flay)"):format(V(tIMF, 1)) or "", out))
  end
  if measured and off > 0.05 then
    rows[#rows + 1] = { name = "Other casts", plan = "none on one target", measured = F1(off) .. " DPS", diff = -off,
      from = "damage off the WoWSims shadow list (Smite, wand, area), measured" }
  end

  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if tForm then P("Shadowform", "before the fight") end
  P("Shadow Word: Pain", "when it is not on the target")
  if plague then P("Devouring Plague", "when it is not on the target and ready") end
  if mb then P("Mind Blast", "whenever it is ready") end
  if swd then P("Shadow Word: Death", "whenever it is ready (it costs health)") end
  if shards then P("Starshards", "when Mind Blast is 4 s or more away") end
  if flay then P("Mind Flay", "otherwise") end

  notes[#notes + 1] = ("How: the WoWSims shadow list is played out for %d minutes on one target; a missed DoT is cast again."):format(SPAN / 60)
  notes[#notes + 1] = "A calculation, not a mistake: the measured column is the average of your fights, the suggested one is the model's best order on one target."
  if weave > 0 then notes[#notes + 1] = ("Shadow Weaving counted at its full %d stacks (+%d%% Shadow damage)."):format(V(tWeave, 4), Round(weave * 100)) end
  if not flay and level >= 20 then notes[#notes + 1] = "Without the Mind Flay talent the list has no filler: the time between the spells is empty here (your wand and Smite are not counted)." end
  if not ids then notes[#notes + 1] = "Your spellbook was not read: racial and quest spells (Devouring Plague, Starshards) are left out." end
  notes[#notes + 1] = "The calculation does not count mana: Inner Focus and Dark Sacrifice of the list are about mana, so they are not in the DPS."
  notes[#notes + 1] = ("Order: the WoWSims Forever shadow list (%s)."):format(R.PRIEST_APL)

  local parts = { "Shadow Word: Pain" }
  if plague then parts[#parts + 1] = "Devouring Plague" end
  if mb then parts[#parts + 1] = "Mind Blast on cooldown" end
  if swd then parts[#parts + 1] = "Shadow Word: Death on cooldown" end
  if flay then parts[#parts + 1] = "Mind Flay between them" end
  local summary = ("%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(dps), now and (" (the model at your measured rates: " .. F1(now) .. ")") or "")

  tips[#tips + 1] = { title = "Keep Shadow Word: Pain up", text = ("%d damage over %d s: renew it as soon as it runs out."):format(Round(each.swp), swpDur) }
  if mb then tips[#tips + 1] = { title = "Mind Blast on cooldown", text = ("%d damage every %s s; do not let it wait behind a channel."):format(Round(each.mb), F1(mbCd)) } end
  if flay then tips[#tips + 1] = { title = "Mind Flay fills the rest", text = ("%d damage over 3 s%s."):format(Round(each.flay), ramp > 1 and "; let all three ticks land, the last one hits hardest" or "") } end
  if swd then tips[#tips + 1] = { level = "warn", title = "Shadow Word: Death costs health", text = "Do not cast it when your health is low." } end
  if tForm then tips[#tips + 1] = { title = "Stay in Shadowform", text = ("+%d%% Shadow damage and stronger crits; your Holy spells cannot be cast in it."):format(V(tForm, 1)) } end
  tips[#tips + 1] = { title = "Mana first, then damage", text = "Inner Focus and Dark Sacrifice are in the list for mana: use them before you run dry." }

  return { spec = "Shadow", dps = dps, now = now, fightSecs = fights and secs / fights or nil, priority = priority, tips = tips, rows = rows,
    cooldowns = {}, notes = notes, summary = summary, plan = plan, raw = pr, each = each, rotDps = rotDps, other = 0, off = off,
    nowRates = nowR, land = land, mbCd = mbCd, swpDur = swpDur, list = "shadow" }
end

---------------------------------------------------------------------------
-- Druid: Balance (WA-013a), Feral in Cat Form (WA-013b)
---------------------------------------------------------------------------
-- WoWSims Forever's spell rows and its druid code (sim/druid/*.go). A hit that grows with the
-- level: base + gain a level up to its last level.
-- Moonfire { level, id, hit, gain, last level, a tick, duration }: hit 15% of spell power, ticks
-- every 3 s with 13%
R.MOONFIRE = { { 4, 8921, 8, 0.5, 9, 4, 9 }, { 10, 8924, 13, 0.8, 15, 6, 12 }, { 16, 8925, 22, 1, 21, 9, 12 }, { 22, 8926, 32, 1.5, 27, 13, 12 },
  { 28, 8927, 47, 1.5, 33, 19, 12 }, { 34, 8928, 59, 1.6, 39, 23, 12 }, { 40, 8929, 73, 1.7, 45, 31, 12 }, { 46, 9833, 91, 2.7, 51, 39, 12 },
  { 52, 9834, 111, 2.1, 57, 49, 12 }, { 58, 9835, 135, 2.3, 63, 60, 12 } }
-- Insect Swarm (talent) { level, id, a tick }: 12 s, a tick every 2 s with 15.8%
R.INSECT = { { 20, 5570, 8 }, { 30, 24974, 15 }, { 40, 24975, 20 }, { 50, 24976, 25 }, { 60, 24977, 31 } }
-- Wrath { level, id, base, gain, last level, cast, share of spell power }
R.WRATH = { { 1, 5176, 15, 0.2, 5, 1.5, 0.429 }, { 6, 5177, 21, 0.3, 12, 1.7, 0.486 }, { 14, 5178, 30, 0.5, 20, 2, 0.571 },
  { 22, 5179, 37, 0.6, 28, 2, 0.571 }, { 30, 5180, 45, 0.7, 36, 2, 0.571 }, { 38, 6780, 54, 0.9, 44, 2, 0.571 },
  { 46, 8905, 68, 0.9, 52, 2, 0.571 }, { 54, 9912, 91, 1, 60, 2, 0.571 } }
-- Starfire { level, id, base, gain, last level }: 3.5 s cast, 100%; rank 7 is a book's
R.STARFIRE = { { 20, 2912, 113, 1.8, 25 }, { 26, 8949, 154, 2.1, 32 }, { 34, 8950, 201, 2.2, 40 }, { 42, 8951, 277, 2.5, 48 },
  { 50, 9875, 372, 3, 56 }, { 58, 9876, 471, 3.2, 64 } }
R.STARFIRE_BOOK = { 60, 25298, 533, 3.4, 66 }
R.STARFIRE_CAST = 3.5
R.DRUID_GCD = 1.5
-- Cat Form: Rake { level, id, hit, a tick }: + 6.5% of attack power each, 3 ticks over 9 s, 40 energy
R.RAKE = { { 24, 1822, 27, 20 }, { 34, 1823, 39, 26 }, { 44, 1824, 56, 32 }, { 54, 9904, 76, 42 } }
R.RAKE_AP, R.RAKE_COST = 0.065, 40
-- Rip { level, id, base a tick, a combo point a tick }: + 1.14% of attack power a combo point (up
-- to 4), 6 ticks over 12 s, 30 energy
R.RIP = { { 20, 1079, 4, 5.5 }, { 28, 9492, 5, 9 }, { 36, 9493, 8, 10.5 }, { 44, 9752, 10, 15.8 }, { 52, 9894, 14, 22.5 }, { 60, 9896, 19, 31.9 } }
R.RIP_AP, R.RIP_COST = 0.0114, 30
-- Ferocious Bite { level, id, base, a combo point, a point of extra energy }: + 3.7% of attack
-- power a combo point; 35 energy, the rest of the energy is turned into damage
R.BITE = { { 24, 1328618, 17, 30, 0.7 }, { 32, 22568, 27, 45, 1.2 }, { 40, 22827, 40, 74, 1.8 }, { 48, 22828, 62, 115, 2.5 },
  { 56, 22829, 87, 160, 3.1 }, { 60, 31018, 102, 181, 3.3 } }
R.BITE_AP, R.BITE_COST = 0.037, 35
-- Shred and Claw { level, id, flat }: (the paws' damage + flat) × 200% from behind, or × 140%
R.SHRED = { { 20, 5221, 22 }, { 30, 6800, 32 }, { 38, 8992, 44 }, { 46, 9829, 64 }, { 54, 9830, 80 } }
R.CLAW = { { 20, 1082, 27 }, { 28, 3029, 39 }, { 38, 5201, 57 }, { 48, 9849, 88 }, { 58, 9850, 115 } }
R.SHRED_PCT, R.CLAW_PCT, R.SHRED_COST, R.CLAW_COST = 2, 1.4, 60, 45
R.CAT_GCD, R.ENERGY_PER_SEC = 1, 10
-- Shifting Power: spell 1322605, 40 energy, 8 s cooldown, 1 s global cooldown; its mana cost is
-- the client's. Omen of Clarity: spell 16864, 2 procs a minute with the swing speed (the paws:
-- 1 s) a chance for each landed hit, 10 s between two (WoWSims Forever d5144855
-- sim/druid/omen_of_clarity.go: "2.0 procs per minute, measured").
R.SHIFT = { id = 1322605, energy = 40, cd = 8, gcd = 1, below = 53 }
R.OMEN = { id = 16864, ppm = 2, speed = 1, icd = 10 }
local DRB = SIM .. "ui/specs/druid/"
R.DRUID_APL = { balance = DRB .. "balance/defaults.siml", cat = DRB .. "feralcat/apls/adaptive.apl.siml" }

local function DruidCommon(ctx)
  local input = ctx.input or {}
  local level = ctx.level or input.level or 0
  local combat = ctx.combat
  local secs = combat and combat.seconds or 0
  local b = { input = input, level = level, combat = combat, secs = secs, measured = secs > 0, castN = combat and combat.casts or {} }
  function b.T(name) return Talent(ctx, name) end
  function b.V(t, i) return t and (t.vals[i] or 0) or 0 end
  function b.Ab(name)
    for _, a in ipairs(combat and combat.abilities or {}) do if a.name == name then return a end end
  end
  function b.Rate(name, per)
    if not b.measured then return 0 end
    local c = b.castN[name]
    if c and c > 0 then return c / secs end
    local a = b.Ab(name) or b.Ab(name .. " (dot)")
    return a and a.n / math.max(1, per or 1) / secs or 0
  end
  function b.Off(own)
    local off = 0
    for _, a in ipairs(b.measured and combat.abilities or {}) do if not own[a.name] then off = off + (a.dmg or 0) end end
    return b.measured and off / secs or 0
  end
  function b.PerMin(x) return F1(x * 60) .. "/min" end
  function b.Row(rows, plan, nowR, each, key, name, when, from)
    local p0, nr = plan[key] or 0, nowR and nowR[key] or nil
    if p0 <= 0 and not (nr and nr > 0) then return end
    rows[#rows + 1] = { name = name, plan = p0 > 0 and (when):format(b.PerMin(p0)) or "not suggested",
      measured = nr and b.PerMin(nr) or nil, diff = nr and (p0 - nr) * (each[key] or 0) or nil,
      from = from .. (". %s damage per use"):format(F1(each[key] or 0)) }
  end
  return b
end

local function BalanceDruid(ctx)
  local p, sh = ctx.params, ctx.sheet
  if not (p and sh) then return nil, "the model gave no numbers" end
  local b = DruidCommon(ctx)
  local input, level, T, V = b.input, b.level, b.T, b.V
  local notes, tips = {}, {}
  local tSW, tGen, tMaS, tSplendor, tIS, tVen, tGrace, tEcl, tKin = T("Starlight Wrath"), T("Genesis"), T("Moon and Stars"),
    T("Nature's Splendor"), T("Insect Swarm"), T("Vengeance"), T("Nature's Grace"), T("Eclipse"), T("Moonkin Form")
  local wr = Rank(R.WRATH, level)
  local mf = Rank(R.MOONFIRE, level)
  local sf, sfBook = Rank(R.STARFIRE, level), false
  if level >= R.STARFIRE_BOOK[1] and input.knownIds and input.knownIds[R.STARFIRE_BOOK[2]] then sf, sfBook = R.STARFIRE_BOOK, true end
  local is = tIS and Rank(R.INSECT, level) or nil
  if not wr then return nil, "the model gave no numbers" end

  local buffSp = (sh.sp or 0) - (input.sp or 0)
  local spN = sh.sp or 0
  local spA = input.spArcane and input.spArcane + buffSp or spN
  local critN = math.max(0, sh.spellCrit or 0)
  local critA = input.spellCritArcane and input.spellCritArcane + critN - (input.spellCrit or 0) or critN
  local land = 1 - math.max(1, (p.spellMiss or 4) - (sh.spellHit or 0)) / 100
  local cm = 1.5 + 0.5 * V(tVen, 1) / 100
  local kin = 1 + V(tKin, 1) / 100
  local dot = 1 + V(tGen, 1) / 100
  local function CF(c) return 1 + math.max(0, math.min(c, 100)) / 100 * (cm - 1) end
  local cut = V(tSW, 1)
  local mfDur = mf and mf[7] + V(tSplendor, 1) or 0
  local isDur = is and 12 + V(tSplendor, 3) or 0
  local mfBonus = 1 + V(tMaS, 1) / 100
  local mfCrit = critA + V(tMaS, 1)
  local eclCrit, eclPer, eclCut, eclMax = V(tEcl, 1), V(tEcl, 2), V(tEcl, 3), V(tEcl, 4)

  local wrCast = math.max(1, wr[6] - cut)
  local sfCast = sf and math.max(1, R.STARFIRE_CAST - cut) or 0
  local wrHit = land * (Amt(wr, level) + wr[7] * spN) * CF(critN + eclCrit) * kin
  local sfHit = sf and land * (Amt(sf, level) + spA) * CF(critA) * kin or 0
  local mfHit = mf and land * (Amt(mf, level) + 0.15 * spA) * CF(mfCrit) * kin * mfBonus or 0
  local mfTick = mf and (mf[6] + 0.13 * spA) * CF(mfCrit) * kin * mfBonus * dot or 0
  local isTick = is and (is[3] + 0.158 * spN) * CF(critN) * kin * dot or 0

  -- Nature's Grace: a non-periodic crit speeds casts for 3 s; its time up from the crit chance a cast
  local grace = 0
  if tGrace then
    local c = math.min(1, (critN + eclCrit / 2) / 100)
    grace = V(tGrace, 1) / 100 * (1 - (1 - c * land) ^ math.max(1, V(tGrace, 2) / 2))
  end
  local haste = 1 + grace

  local WARM, SPAN, GCD = 30, 300, R.DRUID_GCD
  local n = { wr = 0, sf = 0, sfFast = 0, mf = 0, is = 0, tMf = 0, tIs = 0 }
  local t, mfEnd, isEnd, charges = 0, -1, -1, 0
  local function Add(k, v) if t >= WARM then n[k] = n[k] + (v or 1) end end
  local function Pass(dt)
    Add("tMf", math.max(0, math.min(dt, mfEnd - t)) / 3)
    Add("tIs", math.max(0, math.min(dt, isEnd - t)) / 2)
    t = t + dt
  end
  while t < WARM + SPAN do
    if mf and mfEnd <= t then
      Add("mf") local ct = GCD / haste / land mfEnd = t + ct + mfDur Pass(ct)
    elseif is and isEnd <= t then
      Add("is") local ct = GCD / haste / land isEnd = t + ct + isDur Pass(ct)
    elseif sf and (charges >= 1 or not tEcl) and (tEcl or sfHit / sfCast > wrHit / wrCast) then
      local fast = charges >= 1
      Add("sf") if fast then Add("sfFast") charges = charges - 1 end
      Pass((sfCast - (fast and eclCut or 0)) / haste)
    else
      Add("wr")
      if tEcl then charges = math.min(eclMax, charges + eclPer * land) end
      Pass(wrCast / haste)
    end
  end
  local pr = {}
  for k, v in pairs(n) do pr[k] = v / SPAN end
  local function Per(total, casts) return casts > 0 and total / casts or 0 end
  local each = { wr = wrHit, sf = sfHit, mf = mfHit + Per(pr.tMf, pr.mf) * mfTick, is = Per(pr.tIs, pr.is) * isTick }
  local plan = { wr = pr.wr, sf = pr.sf, mf = pr.mf, is = pr.is }
  local rotDps = 0
  for k, r in pairs(plan) do rotDps = rotDps + r * (each[k] or 0) end

  local own = { Wrath = true, Starfire = true, Moonfire = true, ["Moonfire (dot)"] = true, ["Insect Swarm"] = true, ["Insect Swarm (dot)"] = true }
  local off = b.Off(own)
  local nowR, now
  if b.measured then
    nowR = { wr = b.Rate("Wrath"), sf = sf and b.Rate("Starfire") or nil, mf = mf and b.Rate("Moonfire") or nil,
      is = is and b.Rate("Insect Swarm", isDur / 2) or nil }
    now = off
    for k, r in pairs(nowR) do now = now + r * (each[k] or 0) end
  end

  local rows = {}
  local out = ("%d%% land, a crit does %s×"):format(Round(land * 100), F1(cm))
  if mf then
    b.Row(rows, plan, nowR, each, "mf", "Moonfire", "%s, whenever it is not on the target",
      ("%s%d (from level %d): a hit of %s + 15%% of spell power, then %d + 13%% every 3 s for %d s; %d%% crit; %s"):format(
        WH, mf[2], mf[1], AmtText(mf, level), mf[6], mfDur, Round(mfCrit), out))
  end
  if is then
    b.Row(rows, plan, nowR, each, "is", "Insect Swarm", "%s, whenever it is not on the target",
      ("%s%d (from level %d): %d + 15.8%% every 2 s for %d s; %s"):format(WH, is[2], is[1], is[3], isDur, out))
  end
  if sf then
    b.Row(rows, plan, nowR, each, "sf", "Starfire", tEcl and "%s, with Eclipse" or "%s, when it beats Wrath",
      ("%s%d (from level %d%s): %s + 100%% of spell power, a %s s cast%s; %d%% crit; %s"):format(
        WH, sf[2], sf[1], sfBook and ", a book" or "", AmtText(sf, level), F1(sfCast),
        tEcl and (" (%s s shorter with Eclipse)"):format(F1(eclCut)) or "", Round(critA), out))
  end
  b.Row(rows, plan, nowR, each, "wr", "Wrath", "%s, otherwise",
    ("%s%d (from level %d): %s + %s of spell power, a %s s cast; %d%% crit; %s"):format(
      WH, wr[2], wr[1], AmtText(wr, level), F1(wr[7] * 100) .. "%", F1(wrCast), Round(critN + eclCrit), out))
  if b.measured and off > 0.05 then
    rows[#rows + 1] = { name = "Other casts", plan = "none on one target", measured = F1(off) .. " DPS", diff = -off,
      from = "damage off the WoWSims balance list (Hurricane, melee, forms), measured" }
  end

  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if mf then P("Moonfire", "when it is not on the target") end
  if is then P("Insect Swarm", "when it is not on the target") end
  if sf then P("Starfire", tEcl and "while you have an Eclipse charge" or "when it does more per second than Wrath") end
  P("Wrath", "otherwise")

  notes[#notes + 1] = ("How: the WoWSims balance list is played out for %d minutes on one target; a missed DoT is cast again."):format(SPAN / 60)
  notes[#notes + 1] = "A calculation, not a mistake: the measured column is the average of your fights, the suggested one is the model's best order on one target."
  if grace > 0 then notes[#notes + 1] = ("Nature's Grace counted as +%s%% casting speed on average."):format(F1(grace * 100)) end
  if level >= R.STARFIRE_BOOK[1] and not sfBook then notes[#notes + 1] = ("Starfire rank 7 (%s%d) is from a book: it counts once your spellbook has it."):format(WH, R.STARFIRE_BOOK[2]) end
  notes[#notes + 1] = "The calculation does not count mana: Innervate and potions are not in it, and neither is Hurricane."
  notes[#notes + 1] = ("Order: the WoWSims Forever balance list (%s)."):format(R.DRUID_APL.balance)

  local parts = {}
  if mf then parts[#parts + 1] = "Moonfire" end
  if is then parts[#parts + 1] = "Insect Swarm" end
  parts[#parts + 1] = tEcl and sf and "Wrath, then Starfire with Eclipse" or "Wrath"
  local summary = ("%s; expected %s DPS%s."):format(table.concat(parts, ", "), F1(rotDps), now and (" (the model at your measured rates: " .. F1(now) .. ")") or "")

  if mf then tips[#tips + 1] = { title = "Keep Moonfire up", text = ("%d damage over %d s with its hit."):format(Round(each.mf), mfDur) } end
  if is then tips[#tips + 1] = { title = "Insect Swarm too", text = ("%d damage over %d s, and it lowers the target's hit chance."):format(Round(each.is), isDur) } end
  if tEcl and sf then tips[#tips + 1] = { title = "Wrath feeds Starfire", text = ("Each Wrath gives %d Eclipse charges; spend them on the faster Starfire (%d damage)."):format(eclPer, Round(each.sf)) } end
  tips[#tips + 1] = { title = "Wrath fills the rest", text = ("%d damage, a %s s cast."):format(Round(each.wr), F1(wrCast)) }
  if not tKin and level >= 40 then tips[#tips + 1] = { title = "Moonkin Form", text = "The talent raises your Arcane and Nature damage while in the form." } end
  tips[#tips + 1] = { title = "Watch your mana", text = "The list casts Innervate when mana runs low." }

  return { spec = "Balance", dps = rotDps, now = now, fightSecs = b.measured and b.secs / math.max(1, b.combat.fights or 1) or nil,
    priority = priority, tips = tips, rows = rows, cooldowns = {}, notes = notes, summary = summary, plan = plan, raw = pr, each = each,
    rotDps = rotDps, other = 0, off = off, nowRates = nowR, wrCast = wrCast, list = "balance" }
end

local function CatDruid(ctx)
  local p, sh = ctx.params, ctx.sheet
  local D = WA.Druid
  if not (p and sh and D and D.PawAvg) then return nil, "the model gave no numbers" end
  local b = DruidCommon(ctx)
  local level, T, V = b.level, b.T, b.V
  if level < 20 then return nil, "Cat Form starts at level 20: before that the Balance spells are your damage" end
  local w = sh.mh
  if not w then return nil, "you have no weapon: the paws hit for your weapon's damage per second" end
  local notes, tips = {}, {}
  local tFer, tShred, tSavage, tBF, tSP = T("Ferocity"), T("Shredding Attacks"), T("Savage Fury"), T("Blood Frenzy"), T("Shifting Power")
  local rake, rip, bite = Rank(R.RAKE, level), Rank(R.RIP, level), Rank(R.BITE, level)
  local shred, claw = Rank(R.SHRED, level), Rank(R.CLAW, level)
  if not claw then return nil, "the model gave no numbers" end
  local ap = sh.ap or 0
  local crit = math.max(0, math.min(sh.crit or 0, 100)) / 100
  local miss = math.max(0, 5 - (sh.hit or 0)) / 100
  local dodge = math.max(0, (p.dodge or 5) - (p.expOver or 0) - (sh.exp or 0)) / 100
  local land = math.max(0, 1 - miss - dodge)
  local yellow = land * (1 + crit)
  local savage = 1 + V(tSavage, 1) / 100
  local paw = D.PawAvg(w) + ap / 14
  local clawCost, rakeCost = R.CLAW_COST - V(tFer, 1), R.RAKE_COST - V(tFer, 1)
  local shredCost = R.SHRED_COST - V(tShred, 1)
  local clawHit = (paw + claw[3]) * R.CLAW_PCT * savage * yellow
  local shredHit = shred and (paw + shred[3]) * R.SHRED_PCT * savage * yellow or 0
  local useShred = shred and shredHit / shredCost > clawHit / clawCost or false
  local builder, bCost, bHit = useShred and "Shred" or "Claw", useShred and shredCost or clawCost, useShred and shredHit or clawHit
  local rakeHit = rake and (rake[3] + R.RAKE_AP * ap) * savage * yellow or 0
  local rakeTick = rake and (rake[4] + R.RAKE_AP * ap) * savage * (1 + crit) or 0
  local function RipTick(cp) return (rip[3] + rip[4] * cp + R.RIP_AP * math.min(cp, 4) * ap) * (1 + crit) end
  local function Bite(cp, extra) return (bite[3] + bite[4] * cp + R.BITE_AP * cp * ap + extra * bite[5]) * yellow end
  local auto = paw * math.max(0, 1 - miss - dodge - crit + 2 * crit)
  local extraCp = land * crit * V(tBF, 1) / 100

  -- the list bites at 4 points with Blood Frenzy, else at 5
  local biteCp = tBF and 4 or 5
  local WARM, SPAN, STEP = 30, 300, 0.1
  local n = { build = 0, rake = 0, rip = 0, bite = 0, tRake = 0, tRip = 0 }
  local sums = { rip = 0, bite = 0 }
  local t, energy, cp, gcd, rakeEnd, ripEnd, ripCp = 0, 100, 0, 0, -1, -1, 0
  local function Add(k, v) if t >= WARM then n[k] = n[k] + (v or 1) end end
  local function Gain() cp = math.min(5, cp + land + extraCp) end
  -- Shifting Power: as many casts as your mana pays in a fight of your length, spread over it
  local input = b.input
  local fight = b.measured and b.secs / math.max(1, b.combat.fights or 1) or nil
  local shifts, shiftEvery
  if tSP and fight and (input.shiftCost or 0) > 0 and (input.maxMana or 0) > 0 then
    shifts = math.min(math.floor(input.maxMana / input.shiftCost), math.floor(fight / R.SHIFT.cd) + 1)
    if shifts > 0 then shiftEvery = math.max(R.SHIFT.cd, fight / shifts) end
  end
  local omen = input.knownIds and input.knownIds[R.OMEN.id] and true or false
  local omenChance = R.OMEN.ppm * R.OMEN.speed / 60 * land
  local omenAcc, omenReady, free, nextShift = 0, 0, false, 0
  local frees, shifted = 0, 0
  local function Roll(share)
    if not omen or free or t < omenReady then return end
    omenAcc = omenAcc + omenChance * share
    if omenAcc >= 1 then
      omenAcc, free, omenReady = 0, true, t + R.OMEN.icd
    end
  end
  local function Can(cost) return free or energy >= cost end
  local function Pay(cost)
    if free then
      free = false
      if t >= WARM then frees = frees + 1 end
    else
      energy = energy - cost
    end
    Roll(1)
  end
  while t < WARM + SPAN do
    energy = math.min(100, energy + R.ENERGY_PER_SEC * STEP)
    Roll(STEP)
    if rakeEnd > t then Add("tRake", STEP / 3) end
    if ripEnd > t then Add("tRip", STEP / 2) if t >= WARM then sums.rip = sums.rip + STEP / 2 * RipTick(ripCp) end end
    if t >= gcd then
      local act
      if shiftEvery and t >= nextShift and energy < R.SHIFT.below and not free then
        energy = math.min(100, energy + R.SHIFT.energy)
        nextShift = t + shiftEvery
        gcd = t + R.SHIFT.gcd
        if t >= WARM then shifted = shifted + 1 end
      elseif rake and rakeEnd <= t then
        if Can(rakeCost) then Pay(rakeCost) rakeEnd = t + 9 Add("rake") Gain() act = true end
      elseif rip and cp >= 4 and ripEnd <= t then
        if Can(R.RIP_COST) then Pay(R.RIP_COST) ripCp = math.floor(cp) ripEnd = t + 12 cp = cp - cp * land Add("rip") act = true end
      elseif bite and cp >= biteCp and (not rip or ripEnd - t >= 3) then
        if Can(R.BITE_COST) then
          local extra = energy - (free and 0 or R.BITE_COST)
          if t >= WARM then sums.bite = sums.bite + Bite(math.floor(cp), extra) end
          Pay(R.BITE_COST) energy = 0 cp = cp - cp * land Add("bite") act = true
        end
      elseif Can(bCost) then
        Pay(bCost) Add("build") Gain() act = true
      end
      if act then gcd = t + R.CAT_GCD end
    end
    t = t + STEP
  end
  local pr = {}
  for k, v in pairs(n) do pr[k] = v / SPAN end
  local function Per(total, casts) return casts > 0 and total / casts or 0 end
  local each = { auto = auto, build = bHit, rake = rakeHit + Per(pr.tRake, pr.rake) * rakeTick,
    rip = n.rip > 0 and sums.rip / n.rip or 0, bite = n.bite > 0 and sums.bite / n.bite or 0 }
  local plan = { auto = 1, build = pr.build, rake = pr.rake, rip = pr.rip, bite = pr.bite }
  local rotDps = 0
  for k, r in pairs(plan) do rotDps = rotDps + r * (each[k] or 0) end

  local own = { Melee = true, Claw = true, Shred = true, Rake = true, ["Rake (dot)"] = true, Rip = true, ["Rip (dot)"] = true, ["Ferocious Bite"] = true }
  local off = b.Off(own)
  local nowR, now
  if b.measured then
    nowR = { auto = b.Rate("Melee"), build = b.Rate("Claw") + b.Rate("Shred"), rake = rake and b.Rate("Rake") or nil,
      rip = rip and b.Rate("Rip", 6) or nil, bite = bite and b.Rate("Ferocious Bite") or nil }
    now = off
    for k, r in pairs(nowR) do now = now + r * (each[k] or 0) end
  end

  local rows = {}
  local out = ("%d%% miss, %d%% dodge, %d%% crit"):format(Round(miss * 100), Round(dodge * 100), Round(crit * 100))
  b.Row(rows, plan, nowR, each, "auto", "Auto Attack", "%s, all the time",
    ("%s%d: your paws, once a second: the weapon's damage per second + %d attack power / 14; %s"):format(WH, 6603, Round(ap), out))
  if rake then
    b.Row(rows, plan, nowR, each, "rake", "Rake", "%s, whenever it is not on the target",
      ("%s%d (from level %d): %d + 6.5%% of attack power, then %d + 6.5%% every 3 s for 9 s, %d energy; %s"):format(WH, rake[2], rake[1], rake[3], rake[4], rakeCost, out))
  end
  if rip then
    b.Row(rows, plan, nowR, each, "rip", "Rip", "%s, at 4 or more combo points",
      ("%s%d (from level %d): 6 ticks over 12 s of %d + %s a combo point + 1.14%% of attack power a point (up to 4), 30 energy; %s"):format(
        WH, rip[2], rip[1], rip[3], F1(rip[4]), out))
  end
  if bite then
    b.Row(rows, plan, nowR, each, "bite", "Ferocious Bite", "%s, while Rip runs, at " .. biteCp .. " or more points",
      ("%s%d (from level %d): %d + %d a combo point + 3.7%% of attack power a point, + %s for each point of energy left, 35 energy; %s"):format(
        WH, bite[2], bite[1], bite[3], bite[4], F1(bite[5]), out))
  end
  local br = useShred and shred or claw
  b.Row(rows, plan, nowR, each, "build", builder, "%s, to build combo points",
    ("%s%d (from level %d): (the paws + %d) × %d%%, %d energy%s; %s"):format(WH, br[2], br[1], br[3],
      Round((useShred and R.SHRED_PCT or R.CLAW_PCT) * 100), bCost, useShred and ", from behind only" or "", out))
  if b.measured and off > 0.05 then
    rows[#rows + 1] = { name = "Other casts", plan = "none on one target", measured = F1(off) .. " DPS", diff = -off,
      from = "damage off the WoWSims cat list (spells, other forms), measured" }
  end

  local priority = {}
  local function P(name, when) priority[#priority + 1] = { name = name, when = when } end
  if rake then P("Rake", "when it is not on the target") end
  if rip then P("Rip", "at 4 or more combo points, when it is not on the target") end
  if bite then P("Ferocious Bite", "while Rip runs, at " .. biteCp .. " or more combo points") end
  if tSP then P("Shifting Power", "below " .. R.SHIFT.below .. " energy, if you have the mana") end
  P(builder, useShred and "to build combo points, from behind" or "to build combo points")

  notes[#notes + 1] = ("How: a simplified form of the WoWSims cat list is played out for %d minutes on one target, with %d energy a second."):format(SPAN / 60, R.ENERGY_PER_SEC)
  notes[#notes + 1] = "A calculation, not a mistake: the measured column is the average of your fights, the suggested one is the model's order on one target."
  if useShred then notes[#notes + 1] = "Shred needs you behind the target: when it faces you (solo), use Claw." end
  if shiftEvery then
    notes[#notes + 1] = ("Shifting Power: your %d mana pays %d of them (%d each) in a fight of your length, %d s; counted below %d energy (%s%d). Mana regeneration is not counted."):format(
      Round(input.maxMana), shifts, Round(input.shiftCost), Round(fight), R.SHIFT.below, WH, R.SHIFT.id)
  elseif tSP then
    notes[#notes + 1] = "Shifting Power is not counted yet: it needs recorded fights (their length says how often your mana pays for it)."
  end
  if omen then
    notes[#notes + 1] = ("Omen of Clarity: %s free abilities a minute (%s%d; %d procs a minute, %d s between two)."):format(F1(frees / SPAN * 60), WH, R.OMEN.id, R.OMEN.ppm, R.OMEN.icd)
  end
  notes[#notes + 1] = "Not counted: Ravage from Prowl, potions and Thistle Tea" .. (omen and "." or "; Omen of Clarity is not in your spellbook.")
  notes[#notes + 1] = ("Order: the WoWSims Forever cat list (%s)."):format(R.DRUID_APL.cat)

  local summary = ("%s; expected %s DPS%s."):format(("Rake, Rip at 4+, Ferocious Bite while Rip runs, " .. builder .. " between them"), F1(rotDps),
    now and (" (the model at your measured rates: " .. F1(now) .. ")") or "")
  if rake then tips[#tips + 1] = { title = "Rake first", text = ("%d damage with its bleed."):format(Round(each.rake)) } end
  if rip and each.rip > 0 then tips[#tips + 1] = { title = "Rip at 4 points or more", text = ("%d damage over 12 s here; its attack power share stops at 4 points."):format(Round(each.rip)) } end
  if bite and each.bite > 0 then tips[#tips + 1] = { title = "Bite when Rip is running", text = ("%d damage at %d or more points; spare energy adds to it."):format(Round(each.bite), biteCp) } end
  tips[#tips + 1] = { title = useShred and "Get behind it" or "Claw builds points", text = useShred and "Shred hits much harder than Claw but only from behind." or ("%d damage for %d energy."):format(Round(each.build), bCost) }
  tips[#tips + 1] = { title = "Your weapon matters", text = "The paws swing once a second for your weapon's damage per second: a slow, high DPS weapon is as good as a fast one." }

  return { spec = "Feral", dps = rotDps, now = now, fightSecs = b.measured and b.secs / math.max(1, b.combat.fights or 1) or nil,
    priority = priority, tips = tips, rows = rows, cooldowns = {}, notes = notes, summary = summary, plan = plan, raw = pr, each = each,
    rotDps = rotDps, other = 0, off = off, nowRates = nowR, builder = builder, list = "cat",
    omen = omen and frees / SPAN * 60 or nil, shifts = shiftEvery and shifted / SPAN * 60 or nil }
end

---------------------------------------------------------------------------
-- Healer specs. WoWSims Forever has no healing rotation lists, so no order is taken from anywhere:
-- every heal you have is calculated at your level, with your healing power, crit and talents.

-- { level, spell id, direct base, gain per level, last level, cast s, healing power share,
--   mana, tick base, tick healing power share, ticks, duration s } (WoWSims Forever d5144855
-- spell data, assets spells_auto_gen.go)
R.HEALS = {
  ["Lesser Heal"] = { { 1, 2050, 51, 0.3, 3, 1.5, 0.429, 30, 0, 0, 0, 0 },
    { 4, 2052, 94, 0.7, 9, 2, 0.571, 45, 0, 0, 0, 0 },
    { 10, 2053, 163, 1.2, 15, 2.5, 0.714, 75, 0, 0, 0, 0 } },
  ["Heal"] = { { 16, 2054, 270, 2, 21, 3, 0.857, 155, 0, 0, 0, 0 },
    { 22, 2055, 375, 2.9, 27, 3, 0.857, 205, 0, 0, 0, 0 },
    { 28, 6063, 523, 4, 33, 3, 0.857, 255, 0, 0, 0, 0 },
    { 34, 6064, 651, 4.5, 39, 3, 0.857, 305, 0, 0, 0, 0 } },
  ["Greater Heal"] = { { 40, 2060, 844, 5.1, 45, 3, 0.857, 370, 0, 0, 0, 0 },
    { 46, 10963, 1099, 5.8, 51, 3, 0.857, 455, 0, 0, 0, 0 },
    { 52, 10964, 1403, 6.6, 57, 3, 0.857, 545, 0, 0, 0, 0 },
    { 58, 10965, 1782, 7.5, 63, 3, 0.857, 655, 0, 0, 0, 0 },
    { 60, 25314, 1960, 8.1, 65, 3, 0.857, 710, 0, 0, 0, 0 } },
  ["Flash Heal"] = { { 20, 2061, 194, 1.9, 25, 1.5, 0.429, 125, 0, 0, 0, 0 },
    { 26, 9472, 249, 2.2, 31, 1.5, 0.429, 155, 0, 0, 0, 0 },
    { 32, 9473, 312, 2.5, 37, 1.5, 0.429, 185, 0, 0, 0, 0 },
    { 38, 9474, 383, 2.8, 43, 1.5, 0.429, 215, 0, 0, 0, 0 },
    { 44, 10915, 507, 3.3, 49, 1.5, 0.429, 265, 0, 0, 0, 0 },
    { 50, 10916, 644, 3.7, 55, 1.5, 0.429, 315, 0, 0, 0, 0 },
    { 56, 10917, 825, 4.2, 61, 1.5, 0.429, 380, 0, 0, 0, 0 } },
  ["Renew"] = { { 8, 139, 0, 0, 13, 0, 0, 30, 9, 0.2, 5, 15 },
    { 14, 6074, 0, 0, 19, 0, 0, 65, 15, 0.2, 5, 15 },
    { 20, 6075, 0, 0, 25, 0, 0, 105, 25, 0.2, 5, 15 },
    { 26, 6076, 0, 0, 31, 0, 0, 140, 32, 0.2, 5, 15 },
    { 32, 6077, 0, 0, 37, 0, 0, 170, 41, 0.2, 5, 15 },
    { 38, 6078, 0, 0, 43, 0, 0, 205, 54, 0.2, 5, 15 },
    { 44, 10927, 0, 0, 49, 0, 0, 250, 74, 0.2, 5, 15 },
    { 50, 10928, 0, 0, 55, 0, 0, 305, 102, 0.2, 5, 15 },
    { 56, 10929, 0, 0, 61, 0, 0, 365, 134, 0.2, 5, 15 },
    { 60, 25315, 0, 0, 65, 0, 0, 410, 166, 0.2, 5, 15 } },
  ["Prayer of Healing"] = { { 30, 596, 178, 0.8, 39, 3, 0.286, 410, 0, 0, 0, 0 },
    { 40, 996, 265, 1, 49, 3, 0.286, 560, 0, 0, 0, 0 },
    { 50, 10960, 401, 1.3, 59, 3, 0.286, 770, 0, 0, 0, 0 },
    { 60, 10961, 583, 1.5, 69, 3, 0.286, 1030, 0, 0, 0, 0 },
    { 60, 25316, 649, 1.6, 69, 3, 0.286, 1070, 0, 0, 0, 0 } },
  ["Holy Light"] = { { 1, 635, 43, 0.8, 5, 2.5, 0.714, 35, 0, 0, 0, 0 },
    { 6, 639, 83, 1.1, 11, 2.5, 0.714, 60, 0, 0, 0, 0 },
    { 14, 647, 155, 1.7, 19, 2.5, 0.714, 110, 0, 0, 0, 0 },
    { 22, 1026, 287, 2.4, 27, 2.5, 0.714, 190, 0, 0, 0, 0 },
    { 30, 1042, 452, 3.1, 35, 2.5, 0.714, 275, 0, 0, 0, 0 },
    { 38, 3472, 646, 3.8, 43, 2.5, 0.714, 365, 0, 0, 0, 0 },
    { 46, 10328, 899, 4.6, 51, 2.5, 0.714, 465, 0, 0, 0, 0 },
    { 54, 10329, 1217, 5.2, 59, 2.5, 0.714, 580, 0, 0, 0, 0 },
    { 60, 25292, 1580, 5.8, 65, 2.5, 0.714, 660, 0, 0, 0, 0 } },
  ["Flash of Light"] = { { 20, 19750, 46, 1, 25, 1.5, 0.429, 35, 0, 0, 0, 0 },
    { 26, 19939, 66, 1.3, 31, 1.5, 0.429, 50, 0, 0, 0, 0 },
    { 34, 19940, 101, 1.6, 39, 1.5, 0.429, 70, 0, 0, 0, 0 },
    { 42, 19941, 151, 1.9, 47, 1.5, 0.429, 90, 0, 0, 0, 0 },
    { 50, 19942, 223, 2.2, 55, 1.5, 0.429, 115, 0, 0, 0, 0 },
    { 58, 19943, 303, 2.6, 63, 1.5, 0.429, 140, 0, 0, 0, 0 } },
  ["Healing Touch"] = { { 1, 5185, 44, 0.8, 5, 1.5, 0.429, 25, 0, 0, 0, 0 },
    { 8, 5186, 100, 1.3, 13, 2, 0.571, 55, 0, 0, 0, 0 },
    { 14, 5187, 201, 1.9, 19, 2.5, 0.714, 110, 0, 0, 0, 0 },
    { 20, 5188, 362, 2.7, 25, 3, 0.857, 190, 0, 0, 0, 0 },
    { 26, 5189, 546, 3.5, 31, 3.5, 1, 280, 0, 0, 0, 0 },
    { 32, 6778, 707, 4, 37, 3.5, 1, 350, 0, 0, 0, 0 },
    { 38, 8903, 898, 4.5, 43, 3.5, 1, 425, 0, 0, 0, 0 },
    { 44, 9758, 1173, 5.2, 49, 3.5, 1, 520, 0, 0, 0, 0 },
    { 50, 9888, 1516, 5.9, 55, 3.5, 1, 630, 0, 0, 0, 0 },
    { 56, 9889, 1920, 6.6, 61, 3.5, 1, 755, 0, 0, 0, 0 },
    { 60, 25297, 2332, 7.3, 65, 3.5, 1, 840, 0, 0, 0, 0 } },
  ["Regrowth"] = { { 12, 8936, 87, 1.8, 17, 2, 0.286, 70, 13, 0.071, 7, 21 },
    { 18, 8938, 164, 2.5, 23, 2, 0.286, 125, 22, 0.071, 7, 21 },
    { 24, 8939, 235, 3.1, 29, 2, 0.286, 170, 32, 0.071, 7, 21 },
    { 30, 8940, 311, 3.6, 35, 2, 0.286, 210, 42, 0.071, 7, 21 },
    { 36, 8941, 394, 4.1, 41, 2, 0.286, 250, 52, 0.071, 7, 21 },
    { 42, 9750, 504, 4.7, 47, 2, 0.286, 305, 68, 0.071, 7, 21 },
    { 48, 9856, 645, 5.3, 53, 2, 0.286, 370, 88, 0.071, 7, 21 },
    { 54, 9857, 817, 6, 59, 2, 0.286, 445, 113, 0.071, 7, 21 },
    { 60, 9858, 1021, 6.8, 65, 2, 0.286, 525, 142, 0.071, 7, 21 } },
  ["Rejuvenation"] = { { 4, 774, 0, 0, 9, 0, 0, 25, 8, 0.2, 4, 12 },
    { 10, 1058, 0, 0, 15, 0, 0, 40, 12, 0.2, 4, 12 },
    { 16, 1430, 0, 0, 21, 0, 0, 75, 23, 0.2, 4, 12 },
    { 22, 2090, 0, 0, 27, 0, 0, 105, 32, 0.2, 4, 12 },
    { 28, 2091, 0, 0, 33, 0, 0, 135, 42, 0.2, 4, 12 },
    { 34, 3627, 0, 0, 39, 0, 0, 160, 51, 0.2, 4, 12 },
    { 40, 8910, 0, 0, 45, 0, 0, 195, 71, 0.2, 4, 12 },
    { 46, 9839, 0, 0, 51, 0, 0, 235, 94, 0.2, 4, 12 },
    { 52, 9840, 0, 0, 57, 0, 0, 280, 124, 0.2, 4, 12 },
    { 58, 9841, 0, 0, 63, 0, 0, 335, 161, 0.2, 4, 12 },
    { 60, 25299, 0, 0, 65, 0, 0, 360, 194, 0.2, 4, 12 } },
  ["Healing Wave"] = { { 1, 331, 39, 0.7, 5, 1.5, 0.429, 25, 0, 0, 0, 0 },
    { 6, 332, 71, 1, 11, 2, 0.571, 45, 0, 0, 0, 0 },
    { 12, 547, 131, 1.5, 17, 2.5, 0.714, 80, 0, 0, 0, 0 },
    { 18, 913, 256, 2.3, 23, 3, 0.857, 155, 0, 0, 0, 0 },
    { 24, 939, 342, 2.7, 29, 3, 0.857, 200, 0, 0, 0, 0 },
    { 32, 959, 484, 3.3, 37, 3, 0.857, 265, 0, 0, 0, 0 },
    { 40, 8005, 685, 3.9, 45, 3, 0.857, 340, 0, 0, 0, 0 },
    { 48, 10395, 972, 4.7, 53, 3, 0.857, 440, 0, 0, 0, 0 },
    { 56, 10396, 1344, 5.5, 61, 3, 0.857, 560, 0, 0, 0, 0 },
    { 60, 25357, 1615, 5.5, 65, 3, 0.857, 620, 0, 0, 0, 0 } },
  ["Lesser Healing Wave"] = { { 20, 8004, 153, 1.7, 25, 1.5, 0.429, 105, 0, 0, 0, 0 },
    { 28, 8008, 224, 2.1, 33, 1.5, 0.429, 145, 0, 0, 0, 0 },
    { 36, 8010, 304, 2.5, 41, 1.5, 0.429, 185, 0, 0, 0, 0 },
    { 44, 10466, 426, 3, 49, 1.5, 0.429, 235, 0, 0, 0, 0 },
    { 52, 10467, 608, 3.6, 57, 1.5, 0.429, 305, 0, 0, 0, 0 },
    { 60, 10468, 820, 4.2, 65, 1.5, 0.429, 380, 0, 0, 0, 0 } },
  ["Chain Heal"] = { { 40, 1064, 251, 2.5, 45, 2.5, 0.714, 260, 0, 0, 0, 0 },
    { 46, 10622, 335, 2.8, 51, 2.5, 0.714, 315, 0, 0, 0, 0 },
    { 54, 10623, 490, 3.3, 59, 2.5, 0.714, 405, 0, 0, 0, 0 } },
}
-- ranks only a book teaches: counted when the spellbook has them
R.HEAL_BOOK = { [25314] = true, [25315] = true, [25316] = true, [25292] = true, [25297] = true, [25299] = true, [25357] = true }
R.HEAL_GCD = 1.5

-- The talent heals, same shape (a 13th number: the tick's gain per level). Values: WoWSims Forever
-- spell data and the current Wowhead Forever tooltips, after the hotfixes of December 2026 (Holy Shock
-- heals 20% more). Penance is its three volleys over 2 s; Riptide is its heal over time only.
R.HEALS["Holy Shock"] = { { 30, 1311606, 137, 0, 30, 0, 0.429, 160, 0, 0, 0, 0 }, { 40, 20473, 187, 0, 40, 0, 0.429, 225, 0, 0, 0, 0 },
  { 48, 20929, 276, 0, 48, 0, 0.429, 275, 0, 0, 0, 0 }, { 56, 20930, 384, 0, 56, 0, 0.429, 325, 0, 0, 0, 0 } }
R.HEALS["Penance"] = { { 30, 402174, 378, 2.61, 39, 2, 0.57, 150, 0, 0, 0, 0 }, { 40, 1240720, 600, 2.94, 49, 2, 0.57, 220, 0, 0, 0, 0 },
  { 50, 1240721, 804, 3.81, 59, 2, 0.57, 270, 0, 0, 0, 0 }, { 60, 1316995, 1275, 0, 60, 2, 0.57, 385, 0, 0, 0, 0 } }
R.HEALS["Prayer of Mending"] = { { 40, 401859, 172, 0, 40, 0, 0.429, 210, 0, 0, 0, 0 }, { 50, 1240826, 298, 0, 50, 0, 0.429, 305, 0, 0, 0, 0 },
  { 60, 1240827, 413, 0, 60, 0, 0.429, 390, 0, 0, 0, 0 } }
R.HEALS["Wild Growth"] = { { 40, 408120, 0, 0, 48, 3, 0, 550, 40, 0.066, 7, 7, 1 }, { 50, 1238214, 0, 0, 58, 3, 0, 755, 60, 0.066, 7, 7, 1.3 },
  { 60, 1238215, 0, 0, 68, 3, 0, 1050, 97, 0.066, 7, 7, 1.6 } }
R.HEALS["Riptide"] = { { 40, 408521, 0, 0, 48, 0, 0, 150, 89, 0.1, 5, 15, 0 }, { 50, 1239242, 0, 0, 58, 0, 0, 180, 115, 0.1, 5, 15, 0 },
  { 60, 1239243, 0, 0, 68, 0, 0, 230, 161, 0.1, 5, 15, 3.7 } }
-- Power Word: Shield (WA-017): the absorb, same shape as the heals (direct base = the absorb, gain per level,
-- last level, instant, healing power share 0.1, mana). Rows: WoWSims Forever d5144855 spells_auto_gen.go
-- (BasePoints, PPL, MaxLevel, SPCoef); mana and the 4 s cooldown / 15 s Weakened Soul: Wowhead Forever tooltips
-- spell=17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 (read 2026-12-06).
R.HEALS["Power Word: Shield"] = { { 6, 17, 44, 0.8, 11, 0, 0.1, 45, 0, 0, 0, 0 }, { 12, 592, 86, 1.2, 17, 0, 0.1, 80, 0, 0, 0, 0 },
  { 18, 600, 154, 1.6, 23, 0, 0.1, 130, 0, 0, 0, 0 }, { 24, 3747, 226, 2, 29, 0, 0.1, 175, 0, 0, 0, 0 },
  { 30, 6065, 291, 2.3, 35, 0, 0.1, 210, 0, 0, 0, 0 }, { 36, 6066, 368, 2.6, 41, 0, 0.1, 250, 0, 0, 0, 0 },
  { 42, 10898, 470, 3, 47, 0, 0.1, 300, 0, 0, 0, 0 }, { 48, 10899, 591, 3.4, 53, 0, 0.1, 355, 0, 0, 0, 0 },
  { 54, 10900, 749, 3.9, 59, 0, 0.1, 425, 0, 0, 0, 0 }, { 60, 10901, 928, 4.3, 65, 0, 0.1, 500, 0, 0, 0, 0 } }
-- trained spells that are told in the tips, not counted (WA-017). Healing Stream Totem: level, id, healing every
-- 2 s for each group member within 30 yards (5 min), mana: the Forever tooltips spell=5394, 6375, 6377, 10462,
-- 10463. Lay on Hands: level, id, mana the target gets: spell=633, 2800, 10310 (levels: spells_auto_gen.go).
R.HST = { { 20, 5394, 5, 40 }, { 30, 6375, 6, 50 }, { 40, 6377, 7, 60 }, { 50, 10462, 9, 70 }, { 60, 10463, 11, 80 } }
R.LOH = { { 10, 633, 0 }, { 30, 2800, 250 }, { 50, 10310, 550 } }
-- talent heals: counted only with the talent; the ones with a cooldown are used when ready
local HEAL_TALENT = { PRIEST = { "Penance", "Prayer of Mending" }, PALADIN = { "Holy Shock" }, DRUID = { "Wild Growth" },
  SHAMAN = { "Riptide" } }
local HEAL_CD = { ["Holy Shock"] = 10, ["Penance"] = 12, ["Prayer of Mending"] = 10, ["Wild Growth"] = 6, ["Riptide"] = 12 }

-- the lines of each class; "ladder": the later spell replaces the earlier one
local HEAL_LINES = {
  PRIEST = { { "Lesser Heal", "Heal", "Greater Heal" }, { "Flash Heal" }, { "Renew" }, { "Prayer of Healing" } },
  PALADIN = { { "Holy Light" }, { "Flash of Light" } },
  DRUID = { { "Healing Touch" }, { "Regrowth" }, { "Rejuvenation" } },
  SHAMAN = { { "Healing Wave" }, { "Lesser Healing Wave" }, { "Chain Heal" } },
}
local HEAL_GROUP = { ["Prayer of Healing"] = { n = 5, mult = 5, said = "on 5 targets" },
  ["Wild Growth"] = { n = 5, mult = 5, said = "on 5 targets" },
  ["Prayer of Mending"] = { n = 5, mult = 5, said = "if all 5 jumps heal" },
  ["Chain Heal"] = { n = 3, mult = 1.75, said = "on 3 targets (each jump heals half)" } }
local HEAL_EXTRA = {
  PRIEST = {
    { "Divine Aegis", "your critical heals leave a shield" } },
  PALADIN = { { "Light's Vigil", "put it on the one taking hits" },
    { "Divine Favor", "use it before a big heal that must land hard" } },
  DRUID = { { "Swiftmend", "instant heal from a Rejuvenation or Regrowth that is running" }, 
    { "Bloom", "let Rejuvenation and Regrowth run out: the end heals too" } },
  SHAMAN = {
    { "Nature's Swiftness", "an instant Healing Wave in an emergency" }, { "Mana Tide Totem", "when the group runs out of mana" } },
}

local function HealerRotation(ctx)
  local input = ctx.input or {}
  local class = ctx.class
  local level = ctx.level or input.level or 0
  local power = input.healing or 0
  local crit = math.max(0, math.min(input.healCrit or input.spellCrit or 0, 100)) / 100
  local specName = ctx.spec and ctx.spec.name or input.spec and input.spec.name or "Healer"
  local function T(name) return Talent(ctx, name) end
  local function V(name) local t = T(name) return t and t.vals[1] or 0 end
  local critBonus = 0.5 * (1 + V("Holy Power") / 100)

  local spells = {}
  local function Add(name)
    local best
    for _, r in ipairs(R.HEALS[name]) do
      if level >= r[1] and (not R.HEAL_BOOK[r[2]] or (input.knownIds and input.knownIds[r[2]])) then best = r end
    end
    if not best then return nil end
    local r = best
    local mult, hotMult, cost, cast, c, ticks, dur = 1, 1, r[8], r[6], crit, r[11], r[12]
    local used = {}
    local function Use(t) used[#used + 1] = t end
    local function Pct(tname, apply)
      local v = V(tname)
      if v > 0 then apply(v) Use(tname) end
    end
    local function More(v) mult, hotMult = mult * (1 + v / 100), hotMult * (1 + v / 100) end
    local function Cheaper(v) cost = cost * (1 - v / 100) end
    if class == "PRIEST" then
      if name == "Power Word: Shield" then
        c = 0  -- an absorb cannot crit, and Spiritual Healing is for healing done
        Pct("Improved Power Word: Shield", More)
      else Pct("Spiritual Healing", More) end
      if name == "Renew" then Pct("Improved Renew", More) Pct("Twin Disciplines", More) Pct("Mental Agility", Cheaper) end
      if name == "Lesser Heal" or name == "Heal" or name == "Greater Heal" then Pct("Improved Healing", Cheaper) end
      if name == "Heal" or name == "Greater Heal" then Pct("Divine Fury", function(v) cast = cast - v end) end
    elseif class == "PALADIN" then
      Pct("Healing Light", More)
    elseif class == "DRUID" then
      Pct("Gift of Nature", More)
      if name == "Rejuvenation" then Pct("Improved Rejuvenation", More) end
      Pct("Genesis", function(v) if ticks > 0 then hotMult = hotMult * (1 + v / 100) end end)
      if name == "Regrowth" then Pct("Improved Regrowth", function(v) c = math.min(1, c + v / 100) end) end
      if name == "Healing Touch" then Pct("Naturalist", function(v) cast = cast - v end) Pct("Tranquil Spirit", function() Cheaper(T("Tranquil Spirit").vals[1]) end) end
      if (name == "Rejuvenation" or name == "Regrowth") and T("Nature's Splendor") then
        local more = name == "Rejuvenation" and 1 or 2
        dur, ticks = dur + more * dur / ticks, ticks + more
        Use("Nature's Splendor")
      end
    elseif class == "SHAMAN" then
      Pct("Purification", More)
      Pct("Tidal Focus", Cheaper)
      Pct("Tidal Mastery", function(v) c = math.min(1, c + v / 100) end)
      if name == "Healing Wave" then
        Pct("Healing Way", More)
        Pct("Improved Healing Wave", function(v) cast = cast - v end)
      end
    end
    local lv = math.max(0, math.min(level, r[5]) - r[1])
    local direct = 0
    if r[3] > 0 then direct = (r[3] + r[4] * lv + r[7] * power) * mult * (1 + c * critBonus) end
    local hot = 0
    if r[9] > 0 then hot = (r[9] + (r[13] or 0) * lv + r[10] * power) * ticks * hotMult end
    local group = HEAL_GROUP[name]
    local total = (direct + hot) * (group and group.mult or 1)
    local spent = cost
    if V("Illumination") > 0 and direct > 0 then
      spent = cost - r[8] * crit * 0.5 * math.min(100, V("Illumination")) / 100
      Use("Illumination")
    end
    local x = { name = name, rank = r, heal = total, cost = cost, cast = cast, dur = dur, hot = r[9] > 0 and direct == 0,
      over = r[9] > 0, group = group, hps = total / math.max(cast, R.HEAL_GCD), hpm = spent > 0 and total / spent or 0,
      quick = direct * (group and group.mult or 1) / math.max(cast, R.HEAL_GCD) }
    x.from = ("%s%d (from level %d): %s%s; %d healing power, %d%% crit%s"):format(WH, r[2], r[1],
      r[3] > 0 and ("%d + %d%% of healing power"):format(Round(r[3] + r[4] * lv), Round(r[7] * 100)) or "",
      r[9] > 0 and ("%s%d ticks of %d + %d%% of healing power"):format(r[3] > 0 and ", then " or "", ticks, r[9], Round(r[10] * 100)) or "",
      Round(power), Round(c * 100), #used > 0 and ("; with " .. table.concat(used, ", ")) or "")
    return x
  end

  for _, ladder in ipairs(HEAL_LINES[class]) do
    local got
    for _, name in ipairs(ladder) do got = Add(name) or got end
    if got then spells[#spells + 1] = got end
  end
  for _, name in ipairs(HEAL_TALENT[class]) do
    local got = T(name) and Add(name)
    if got then got.cd = HEAL_CD[name] spells[#spells + 1] = got end
  end
  if class == "PRIEST" then
    -- the shield: once per 15 s on each target (Weakened Soul), so it is used when ready, not again and again
    local got = Add("Power Word: Shield")
    if got then got.cd, got.absorb = 15, true spells[#spells + 1] = got end
  end
  if #spells == 0 then return nil, L"you have no healing spell at this level yet" end

  local rows, byHps, byHpm, hot, group = {}, nil, nil, nil, nil
  for _, x in ipairs(spells) do
    rows[#rows + 1] = { name = x.name, level = x.rank[1], amount = Round(x.heal), hps = x.hps, hpm = x.hpm, cost = Round(x.cost),
      note = x.absorb and "absorbs, once per 15 s on each target" or ((x.group and x.group.said) or (x.over and ("over " .. x.dur .. " s")) or "")
        .. (x.cd and not x.absorb and ((x.group or x.over) and ", " or "") .. x.cd .. " s cooldown" or ""), from = x.from }
    if x.cd then
      -- not what you can cast again and again: neither the fastest nor the cheapest
    elseif x.group then
      group = x
    else
      if not x.hot and (not byHps or x.quick > byHps.quick) then byHps = x end
      if not byHpm or x.hpm > byHpm.hpm then byHpm = x end
      if x.hot then hot = x end
    end
  end

  local priority, seen = {}, {}
  local function P(x, when)
    if x and not seen[x.name] then
      seen[x.name] = true
      priority[#priority + 1] = { name = x.name, when = when }
    end
  end
  for _, x in ipairs(spells) do
    if x.cd then
      P(x, x.absorb and "when ready, on the one about to take damage" or x.group and "when ready and several are hurt" or x.over and "when ready, on the one taking hits" or "when ready, for a quick heal")
    end
  end
  P(hot, "on the one taking steady damage, before they are low")
  P(byHps, "when someone needs health now: the most right away per second of casting")
  P(byHpm, "when there is time: the most healing for your mana")
  P(group, "when several are hurt at once")
  for _, x in ipairs(spells) do P(x, "when the others do not fit") end

  local tips = {}
  if byHps then tips[#tips + 1] = { title = "In a hurry: " .. byHps.name, text = ("%d healing right away per second of casting, %d in all each cast."):format(Round(byHps.quick), Round(byHps.heal)) } end
  if byHpm then tips[#tips + 1] = { title = "To save mana: " .. byHpm.name, text = ("%.1f healing for each point of mana."):format(byHpm.hpm) } end
  for _, e in ipairs(HEAL_EXTRA[class]) do
    if T(e[1]) then
      local text = "You have it: " .. e[2]
      if e[1] == "Swiftmend" then
        for _, x in ipairs(spells) do
          if x.name == "Rejuvenation" then
            text = text .. (" - as much as a whole Rejuvenation now: %d, 15 s cooldown"):format(Round(x.heal))
          end
        end
      end
      tips[#tips + 1] = { title = e[1], text = text .. " (not in the numbers)." }
    end
  end
  local function Rank(list)
    local best
    for _, r in ipairs(list) do if level >= r[1] then best = r end end
    return best
  end
  if class == "SHAMAN" then
    local h = Rank(R.HST)
    if h then tips[#tips + 1] = { title = "Healing Stream Totem", text = ("%s%d: heals each group member within 30 yards for %d every 2 s, 5 min, %d mana (not in the numbers)."):format(WH, h[2], h[3], h[4]) } end
  elseif class == "PALADIN" then
    local h = Rank(R.LOH)
    if h then tips[#tips + 1] = { title = "Lay on Hands", text = ("%s%d: heals a friendly target to full health%s, drains all your remaining mana, 20 min cooldown (not in the numbers)."):format(WH, h[2], h[3] > 0 and (" and gives them %d mana"):format(h[3]) or "") } end
  end
  tips[#tips + 1] = { title = "Do not overheal", text = "The numbers count every point as needed. A smaller heal that fits the missing health costs less mana." }

  local notes = {
    "How: each heal alone, the highest rank you can learn at your level (book ranks when your spellbook has them), with your healing power, crit and the talents named in each line.",
    "A calculation, not a fixed rotation: healing follows who is hurt. Your fights are not compared here.",
    "A heal over time counts all of its ticks against one global cooldown. Not counted: overhealing, mana regeneration, set bonuses, trinkets, the spells in the tips.",
  }
  local summary = ("In a hurry %s (%d per second), to save mana %s (%.1f per mana)."):format(
    byHps and byHps.name or "-", byHps and Round(byHps.quick) or 0, byHpm and byHpm.name or "-", byHpm and byHpm.hpm or 0)

  return { spec = specName, heal = true, power = power, fastest = byHps, cheapest = byHpm, priority = priority, tips = tips, rows = rows,
    cooldowns = {}, notes = notes, summary = summary }
end

-- The rotations' spells by name: { a spell id (the first rank), its icon } from Wowhead Forever
-- (nether.wowhead.com/forever/tooltip/spell/<id>, read 2026-11-29: the name and the icon). The
-- icon draws the chain on the Combat page, the id gives the game's own tooltip.
R.SPELL = {
  ["Sinister Strike"] = { 1752, "spell_shadow_ritualofsacrifice" },
  ["Eviscerate"] = { 2098, "ability_rogue_eviscerate" },
  ["Slice and Dice"] = { 5171, "ability_rogue_slicedice" },
  ["Shank"] = { 1329283, "ability_theblackarrow" },
  ["Blade Flurry"] = { 13877, "ability_warrior_punishingblow" },
  ["Adrenaline Rush"] = { 13750, "spell_shadow_shadowworddominate" },
  ["Backstab"] = { 53, "ability_backstab" },
  ["Mutilate"] = { 399956, "ability_rogue_deadlybrew" },
  ["Hemorrhage"] = { 16511, "spell_shadow_lifedrain" },
  ["Ghostly Strike"] = { 14278, "spell_shadow_curse" },
  ["Rupture"] = { 1943, "ability_rogue_rupture" },
  ["Death Mark"] = { 1316709, "ability_creature_cursed_02" },
  ["Cold Blood"] = { 14177, "spell_ice_lament" },
  ["Mortal Strike"] = { 12294, "ability_warrior_savageblow" },
  ["Bloodthirst"] = { 23881, "spell_nature_bloodlust" },
  ["Slam"] = { 1464, "ability_warrior_decisivestrike" },
  ["Rend"] = { 772, "ability_gouge" },
  ["Overpower"] = { 7384, "ability_meleedamage" },
  ["Execute"] = { 5308, "inv_sword_48" },
  ["Heroic Strike"] = { 78, "ability_rogue_ambush" },
  ["Whirlwind"] = { 1680, "ability_whirlwind" },
  ["Spearing Strike"] = { 1310222, "inv_spear_01" },
  ["Bloodrage"] = { 2687, "ability_racial_bloodrage" },
  ["Berserker Rage"] = { 18499, "spell_nature_ancestralguardian" },
  ["Reckless Swings"] = { 1329555, "ability_warrior_bloodfrenzy" },
  ["Death Wish"] = { 12328, "spell_shadow_deathpact" },
  ["Frostbolt"] = { 116, "spell_frost_frostbolt02" },
  ["Ice Lance"] = { 1312002, "spell_frost_frostblast" },
  ["Cone of Cold"] = { 120, "spell_frost_glacier" },
  ["Ice Barrier"] = { 11426, "spell_ice_lament" },
  ["Cold Snap"] = { 12472, "spell_frost_wizardmark" },
  ["Presence of Mind"] = { 12043, "spell_nature_enchantarmor" },
  ["Arcane Power"] = { 12042, "spell_nature_lightning" },
  ["Fireball"] = { 133, "spell_fire_flamebolt" },
  ["Fire Blast"] = { 2136, "spell_fire_fireball" },
  ["Scorch"] = { 2948, "spell_fire_soulburn" },
  ["Pyroblast"] = { 11366, "spell_fire_fireball02" },
  ["Arcane Blast"] = { 400574, "spell_arcane_blast" },
  ["Arcane Missiles"] = { 5143, "spell_nature_starfall" },
  ["Arcane Wrath"] = { 1326079, "ability_mage_netherwindpresence" },
  ["Combustion"] = { 11129, "spell_fire_sealoffire" },
  ["Evocation"] = { 12051, "spell_nature_purge" },
  ["Auto Shot"] = { 75, "ability_whirlwind" },
  ["Arcane Shot"] = { 3044, "ability_impalingbolt" },
  ["Aimed Shot"] = { 19434, "inv_spear_07" },
  ["Multi-Shot"] = { 2643, "ability_upgrademoonglaive" },
  ["Serpent Sting"] = { 1978, "ability_hunter_quickshot" },
  ["Sniper Shot"] = { 1310687, "hunter_pvp_snipershot" },
  ["Summon Hawk"] = { 1293241, "ability_hunter_animalhandler" },
  ["Hunter's Mark"] = { 1130, "ability_hunter_snipershot" },
  ["Rapid Fire"] = { 3045, "ability_hunter_runningshot" },
  ["Shadow Bolt"] = { 686, "spell_shadow_shadowbolt" },
  ["Corruption"] = { 172, "spell_shadow_abominationexplosion" },
  ["Bane of Agony"] = { 980, "spell_shadow_curseofsargeras" },
  ["Bane of Doom"] = { 603, "spell_shadow_auraofdarkness" },
  ["Siphon Life"] = { 18265, "spell_shadow_requiem" },
  ["Immolate"] = { 348, "spell_fire_immolation" },
  ["Wrack"] = { 1316697, "ability_deathknight_hemorrhagicfever" },
  ["Incinerate"] = { 412758, "spell_fire_burnout" },
  ["Conflagrate"] = { 1293817, "spell_fire_fireball" },
  ["Shadowburn"] = { 17877, "spell_shadow_scourgebuild" },
  ["Amplify Curse"] = { 18288, "spell_shadow_contagion" },
  ["Life Tap"] = { 1454, "spell_shadow_burningspirit" },
  ["Lightning Bolt"] = { 403, "spell_nature_lightning" },
  ["Chain Lightning"] = { 421, "spell_nature_chainlightning" },
  ["Earth Shock"] = { 8042, "spell_nature_earthshock" },
  ["Flame Shock"] = { 8050, "spell_fire_flameshock" },
  ["Fire Nova"] = { 408345, "spell_fire_sealoffire" },
  ["Searing Totem"] = { 3599, "spell_fire_searingtotem" },
  ["Magma Totem"] = { 8190, "spell_fire_selfdestruct" },
  ["Stormstrike"] = { 17364, "ability_shaman_stormstrike" },
  ["Lightning Mastery"] = { 16166, "spell_nature_unrelentingstorm" },
  ["Judgement"] = { 20271, "spell_holy_righteousfury" },
  ["Seal of Righteousness"] = { 21084, "ability_thunderbolt" },
  ["Seal of Command"] = { 20375, "ability_warrior_innerrage" },
  ["Seal of Fury"] = { 1311649, "spell_holy_retributionaura" },
  ["Holy Strike"] = { 679, "classicon_paladin" },
  ["Consecration"] = { 26573, "spell_holy_innerfire" },
  ["Holy Shock"] = { 20473, "spell_holy_searinglight" },
  ["Penance"] = { 402174, "spell_holy_penance" }, ["Prayer of Mending"] = { 401859, "spell_holy_prayerofmendingtga" },
  ["Wild Growth"] = { 408120, "ability_druid_flourish" }, ["Riptide"] = { 408521, "spell_nature_riptide" },
  ["Swift Judgement"] = { 1310994, "ability_paladin_judgementred" },
  ["Shadow Word: Pain"] = { 589, "spell_shadow_shadowwordpain" },
  ["Mind Blast"] = { 8092, "spell_shadow_unholyfrenzy" },
  ["Mind Flay"] = { 15407, "spell_shadow_siphonmana" },
  ["Devouring Plague"] = { 2944, "spell_shadow_devouringplague" },
  ["Shadow Word: Death"] = { 1309595, "spell_shadow_demonicfortitude" },
  ["Starshards"] = { 10797, "spell_arcane_starfire" },
  ["Shadowform"] = { 15473, "spell_shadow_shadowform" },
  ["Moonfire"] = { 8921, "spell_nature_starfall" },
  ["Insect Swarm"] = { 5570, "spell_nature_insectswarm" },
  ["Wrath"] = { 5176, "spell_nature_abolishmagic" },
  ["Starfire"] = { 2912, "spell_arcane_starfire" },
  ["Rake"] = { 1822, "ability_druid_disembowel" },
  ["Rip"] = { 1079, "ability_ghoulfrenzy" },
  ["Shred"] = { 5221, "spell_shadow_vampiricaura" },
  ["Claw"] = { 1082, "ability_druid_rake" },
  ["Ferocious Bite"] = { 22568, "ability_druid_ferociousbite" },
  ["Shifting Power"] = { 1322605, "spell_druid_displacement" },
  ["Lesser Heal"] = { 2050, "spell_holy_lesserheal" },
  ["Heal"] = { 2054, "spell_holy_heal" },
  ["Greater Heal"] = { 2060, "spell_holy_greaterheal" },
  ["Flash Heal"] = { 2061, "spell_holy_flashheal" },
  ["Power Word: Shield"] = { 17, "spell_holy_powerwordshield" },
  ["Renew"] = { 139, "spell_holy_renew" },
  ["Prayer of Healing"] = { 596, "spell_holy_prayerofhealing02" },
  ["Holy Light"] = { 635, "spell_holy_holybolt" },
  ["Flash of Light"] = { 19750, "spell_holy_flashheal" },
  ["Healing Touch"] = { 5185, "spell_nature_healingtouch" },
  ["Regrowth"] = { 8936, "spell_nature_resistnature" },
  ["Rejuvenation"] = { 774, "spell_nature_rejuvenation" },
  ["Healing Wave"] = { 331, "spell_nature_magicimmunity" },
  ["Lesser Healing Wave"] = { 8004, "spell_nature_healingwavelesser" },
  ["Chain Heal"] = { 1064, "spell_nature_healingwavegreater" },
}

-- A priority entry's spells: "Presence of Mind, Arcane Power" is two, each with its id and icon.
function R.Spells(name)
  local out = {}
  for part in tostring(name):gmatch("[^,]+") do
    part = part:gsub("^%s+", ""):gsub("%s+$", "")
    local s = R.SPELL[part]
    out[#out + 1] = { name = part, id = s and s[1], icon = s and s[2] }
  end
  return out
end

-- What every rotation shares: the spells of each line, and the biggest gain from your fights first
-- among the tips (the model's suggestion against your measured rate, the rows' DPS column).
function R.Finish(rot)
  for _, list in ipairs({ rot.priority or {}, rot.rows or {}, rot.cooldowns or {} }) do
    for _, x in ipairs(list) do
      x.spells = R.Spells(x.name)
      if not x.spell and #x.spells == 1 then x.spell, x.icon = x.spells[1].id, x.spells[1].icon end
    end
  end
  rot.tips = rot.tips or {}
  local top
  for _, x in ipairs(rot.rows or {}) do
    if x.diff and x.diff >= 0.5 and (not top or x.diff > top.diff) then top = x end
  end
  if top then
    table.insert(rot.tips, 1, { level = "good", title = (L"Your biggest gain: %s"):format(top.name),
      text = (L"+%s DPS in the model if you used it as suggested (%s); in your fights: %s."):format(F1(top.diff), top.plan or "?", top.measured or "-") })
  end
  return rot
end

R.SPECS = { ROGUE = { [1] = function(ctx) return RogueRotation(ctx, 1) end, [2] = CombatRogue,
  [3] = function(ctx) return RogueRotation(ctx, 3) end },
  WARRIOR = { [1] = function(ctx) return WarriorRotation(ctx, 1) end, [2] = function(ctx) return WarriorRotation(ctx, 2) end },
  MAGE = { [1] = ArcaneMage, [2] = FireMage, [3] = FrostMage },
  HUNTER = { [1] = function(ctx) return HunterRotation(ctx, 1) end, [2] = function(ctx) return HunterRotation(ctx, 2) end,
    [3] = function(ctx) return HunterRotation(ctx, 3) end },
  WARLOCK = { [1] = function(ctx) return WarlockRotation(ctx, 1) end, [2] = function(ctx) return WarlockRotation(ctx, 2) end,
    [3] = function(ctx) return WarlockRotation(ctx, 3) end },
  SHAMAN = { [1] = function(ctx) return ShamanRotation(ctx, 1) end, [2] = function(ctx) return ShamanRotation(ctx, 2) end,
    [3] = HealerRotation },
  PALADIN = { [1] = HealerRotation, [2] = function(ctx) return PaladinRotation(ctx, 2) end, [3] = function(ctx) return PaladinRotation(ctx, 3) end },
  PRIEST = { [1] = HealerRotation, [2] = HealerRotation, [3] = ShadowPriest },
  DRUID = { [1] = BalanceDruid, [2] = CatDruid, [3] = HealerRotation } }

-- The rotation for the context's class and spec; nil and why when there is none (yet).
function R.Build(ctx)
  if not ctx then return nil, L"no model" end
  local spec = ctx.spec or (ctx.input and ctx.input.spec) or {}
  local tab = spec.tab
  if not tab then return nil, L"you have no talent points yet: the spec decides which rotation runs" end
  local fn = R.SPECS[ctx.class or ""] and R.SPECS[ctx.class][tab]
  local ticket = R.TICKETS[ctx.class or ""] and R.TICKETS[ctx.class][tab]
  if not fn then
    return nil, (L"the %s rotation is not done yet (%s)"):format(spec.name or "?", ticket or "?")
  end
  local ok, out, why = pcall(fn, ctx)
  if not ok then return nil, L"calculation error: " .. tostring(out) end
  if out then R.Finish(out) end
  return out, why
end

-- WoW Assistant: the suggested rotation (WA-006): the rogue's Combat (WA-007b), Assassination
-- (WA-007a) and Subtlety (WA-007c); the warrior's Arms (WA-008a) and Fury (WA-008b).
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
R.EVISCERATE = { { 1, 2098, 1, 5, 5 }, { 8, 6760, 3, 11, 11 }, { 16, 6761, 6, 20, 19 }, { 24, 6762, 10, 30, 31 },
  { 32, 8623, 15, 45, 45 }, { 40, 8624, 22, 66, 71 }, { 48, 11299, 34, 102, 110 }, { 56, 11300, 48, 144, 151 } }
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
    from = (L"%s%d (from level %d): %d–%d + %d per point + 4%% AP per point; %s; × %s (Coup de Grace, Aggression). Energy: %d − %s refunded (Relentless Strikes)"):format(
      WH, er[2], er[1], er[3], er[4], er[5], evisFrom, F1(evisBonus), c.evisCost, F1(5 * perPoint)) }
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

  return { spec = "Combat", dps = best.dps, now = now, fightSecs = T, priority = priority, rows = rows,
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
R.MUTILATE = { { 40, 399956, 40 }, { 50, 1241582, 57 }, { 60, 1241584, 79 } }
R.MUTILATE_COST, R.MUTILATE_PCT, R.MUTILATE_POISON = 60, 0.9, 0.2
-- Hemorrhage (talent): 35 energy, 1 combo point, 100% normalized weapon damage (145% with a dagger);
-- the target takes 15% more Rupture and Garrote damage for 15 s (hemorrhage.go).
R.HEMO = { id = 16511, cost = 35, pct = 1.0, dagger = 1.45, bleed = 0.15 }
-- Ghostly Strike (talent): 40 energy, 20 s cooldown, 1 combo point, 125% normalized weapon damage
-- (180% with a dagger in the main hand) (ghostly_strike.go).
R.GHOSTLY = { id = 14278, cost = 40, cd = 20, pct = 1.25, dagger = 1.8 }
-- Rupture: { level, id, per tick, per point per tick }; 25 energy; 3 + points ticks of 2 s, each
-- + 1% of attack power per point, at most 3% (rupture.go).
R.RUPTURE = { { 20, 1943, 5.00, 1.18 }, { 28, 8639, 7.00, 1.78 }, { 36, 8640, 11.00, 2.37 }, { 44, 11273, 16.00, 2.96 },
  { 52, 11274, 22.00, 4.14 }, { 60, 11275, 35.00, 4.73 } }
R.RUPTURE_COST = 25
-- Death Mark (talent; ranks 2–4 from the trainer): { level, id, cap, cap per point }; 25 energy, 10 s
-- cooldown; it stores 12% per point of your physical damage for 6 s (Rupture and Garrote at twice
-- the rate) and deals it then, at most (cap + per point × points + 4% AP × points) × (1 + crit);
-- Coup de Grace raises the storage and the cap (death_mark.go).
R.DEATHMARK = { { 40, 1316709, 63, 102 }, { 48, 1325756, 98, 158 }, { 56, 1325757, 138, 217 }, { 60, 1325758, 156, 245 } }
R.DM_COST, R.DM_CD, R.DM_STORE, R.DM_AP, R.DM_WINDOW = 25, 10, 0.12, 0.04, 6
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
    shank = { id = sr[2], gain = gain, cd = cd, rate = 1 / cd, net = (gain - R.SHANK_COST) / cd, cast = hit * (1 + crit),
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
  local function DmCap(k) return (dmr[3] + dmr[4] * k + R.DM_AP * k * sh.ap) * (1 + math.min(sh.crit, 100) / 100) * coupDM end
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
      from = (L"%s%d (from level %d): %d–%d + %d per point + 4%% AP per point; × %s (Coup de Grace, Aggression). Energy: %d − %s refunded (Relentless Strikes)"):format(
        WH, er[2], er[1], er[3], er[4], er[5], F1(evisBonus), c.evisCost, F1(5 * pp)) }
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
        (hemo and B == hemo) and L"; Hemorrhage +15%" or "", R.RUPTURE_COST) }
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

  return { spec = tab == 1 and "Assassination" or "Subtlety", dps = best.dps, now = now, fightSecs = T,
    priority = priority, rows = rows, cooldowns = cooldowns, notes = notes, summary = summary,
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
  local hsRank = WR.HsRank(level) or WR.HS[1]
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

  return { spec = arms and "Arms" or "Fury", dps = dps, now = now, fightSecs = T0, priority = priority, rows = rows,
    cooldowns = cooldowns, notes = notes, summary = summary, main = main, exec = exe, executePhase = fe, cast = cast,
    mhRage = mhRage, ohRage = ohRage, hsCost = hsCost, other = other, nowRates = nowR, U0 = U0 }
end

R.SPECS = { ROGUE = { [1] = function(ctx) return RogueRotation(ctx, 1) end, [2] = CombatRogue,
  [3] = function(ctx) return RogueRotation(ctx, 3) end },
  WARRIOR = { [1] = function(ctx) return WarriorRotation(ctx, 1) end, [2] = function(ctx) return WarriorRotation(ctx, 2) end } }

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
  return out, why
end

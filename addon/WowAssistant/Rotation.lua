-- WoW Assistant: the suggested rotation (WA-006): the rogue's Combat (WA-007b), Assassination
-- (WA-007a) and Subtlety (WA-007c).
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

R.SPECS = { ROGUE = { [1] = function(ctx) return RogueRotation(ctx, 1) end, [2] = CombatRogue,
  [3] = function(ctx) return RogueRotation(ctx, 3) end } }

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

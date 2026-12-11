-- WoW Assistant: the rogue damage model and gear upgrades, ported from the web app (src/gear.ts).
--
-- Pure functions: everything comes in as plain tables, so the same code runs in game (Game.lua
-- builds the input from the client) and in a Lua VM against the web app's own numbers.
--
-- ItemStats: { agi, str, ap, crit, hit, exp, weapon = { min, max, speed } or nil }; crit, hit and exp
-- (expertise: the chance to be dodged or parried, less by this) in %
-- Model input:
--   level, agi, str (effective), ap, crit (%), hit (%)
--   equipped[SLOT] = { id, name, stats }      Blizzard slot names (MAIN_HAND, FINGER_1, ...)
--   slotOrder = { SLOT, ... }                 order the equipped items are listed in (display)
--   talents = Talent.lua's T.Effects (the numbers of the rank's Wowhead Forever text): malice / precision
--             (already on the character sheet), efficient, flawless (energy), coup, aggression (damage %),
--             lethality (crit bonus %), dualWield (off-hand %), expertise (dodge/parry −%), hackSlash (extra
--             attack % with an axe or sword), ruthlessness, sealFate (combo point %), relentless,
--             relentlessEnergy
--   combat = report from Combat.lua or nil    calibration from recorded fights
--   buffs = { [id] = true }                   selected party buffs and consumables
--   skills = { ["Daggers"] = { rank, max } }  weapon skills, nil when unknown

local _, WA = ...
local L = WA.L
WA = WA or {}
local M = {}
WA.Model = M

-- a fight's time of day: its start plus the tenths of a second since
function M.Clock(start, tenths)
  local s = (start or 0) + (tonumber(tenths) or 0) / 10
  return date and date(L"%m/%d %H:%M:%S", math.floor(s)) or tostring(math.floor(s))
end

local function Stable(list, less)
  for i, v in ipairs(list) do v.__i = i end
  table.sort(list, function(a, b)
    if less(a, b) then return true end
    if less(b, a) then return false end
    return a.__i < b.__i
  end)
  for _, v in ipairs(list) do v.__i = nil end
  return list
end
M.Stable = Stable

local function F1(n) return ("%.1f"):format(n) end
local function Round(n) return math.floor(n + 0.5) end
M.Round = Round

M.ZERO = { agi = 0, str = 0, ap = 0, crit = 0, hit = 0, rap = 0, int = 0, sp = 0, exp = 0, sta = 0, armor = 0, def = 0, dodge = 0 }

-- Forever's ratings per 1% (Wowhead Forever's item pages): "Improves your chance to hit by 1.0%"
-- is hit rating 10 (Krol'dok Warplate Pauldrons; 4 on Reliquary Mantle's 0.4%), "... a critical
-- strike by 1.0%" crit rating 14 (Dreadforge Retaliator; 7 on Skypierce Javelin's 0.5%), "Reduces
-- chance to be Dodged or Parried by 1.0%" expertise rating 10 (Spaulders of Containment; 15 on
-- Supreme Smasher's 1.5%). The client's GetItemStats gives the rating (Skypierce Javelin: 7).
M.HIT_RATING, M.CRIT_RATING, M.EXP_RATING = 10, 14, 10
M.LOOT_FIELDS = 27 -- GameData.lua's loot row: 27 fields, the last the expertise

-- The expertise of what you wear: it lowers the 5% dodge the melee models start from.
function M.EquippedExpertise(equipped)
  local e = 0
  for _, it in pairs(equipped or {}) do e = e + (type(it) == "table" and it.stats and it.stats.exp or 0) end
  return e
end
-- Expertise worn beyond the 5% dodge (p.dodge stops at 0): taking an item off gives back only what
-- is over that, so a model's Dps subtracts it with the change of gear.
function M.ExpOver(expertise) return math.max(0, (expertise or 0) - 5) end

-- Normalized weapon speed (WoWSims Forever d5144855 sim/core/attack.go newWeaponFromItem): instant
-- attacks such as Sinister Strike add AP / 14 x this, not x the weapon's own speed. A dagger 1.7
-- (in either hand), any other two-hander 3.3, a ranged weapon 2.8, every other one-hander 2.4.
-- sub: the item subclass (15 dagger; 1 2H axe, 5 2H mace, 6 polearm, 8 2H sword, 10 staff; 2 bow,
-- 3 gun, 16 thrown, 18 crossbow, 19 wand). nil when the subclass is not known.
local TWO_HAND_SUBS = { [1] = true, [5] = true, [6] = true, [8] = true, [10] = true }
local RANGED_SUBS = { [2] = true, [3] = true, [16] = true, [18] = true, [19] = true }
function M.NormalizedSpeed(sub, twoHand)
  sub = tonumber(sub)
  if sub == nil then return nil end
  if sub == 15 then return 1.7 end
  if twoHand or TWO_HAND_SUBS[sub] then return 3.3 end
  if RANGED_SUBS[sub] then return 2.8 end
  return 2.4
end
-- The weapon part of an instant attack (Sinister Strike): average weapon damage + AP / 14 x the
-- normalized speed; the weapon's own speed only while its subclass is unknown.
function M.InstantWeaponDamage(w, ap)
  return (w.min + w.max) / 2 + (ap / 14) * (w.norm or w.speed)
end

-- Wowhead loot stats -> ItemStats (lootStats in src/gear.ts; GameData.lua already has the numbers).
-- rap: ranged attack power only (hunters); weapon: melee or ranged numbers.
function M.LootStats(row)
  -- the tank numbers: the outdoor rows (ExtraLoot.lua) carry them as fields 31-34, the dungeon items
  -- are in TankStats.lua (stamina, armor, defense, dodge %)
  local t = row[31] ~= nil and { row[31], row[32], row[33], row[34] }
    or (WowAssistantData and WowAssistantData.tank and WowAssistantData.tank[row[1]]) or {}
  return {
    agi = row[15] or 0, str = row[16] or 0, ap = row[17] or 0, crit = row[18] or 0, hit = row[19] or 0, rap = row[23] or 0,
    int = row[24] or 0, sp = row[25] or 0, exp = row[27] or 0,
    sta = t[1] or 0, armor = t[2] or 0, def = t[3] or 0, dodge = t[4] or 0,
    weapon = row[22] and { min = row[20], max = row[21], speed = row[22] } or nil,
  }
end

-- The game's GetItemStats table (and the weapon numbers from the tooltip) -> ItemStats. Forever
-- gives hit, crit and expertise as ratings (M.HIT_RATING above): turned into %. They were taken
-- as % before 2.37.3, so a "+1% crit" item counted as 14% crit.
local function Pct(v) return math.floor(v * 100 + 0.5) / 100 end -- 2 decimals, as pct() in the build
function M.GameStats(st, dmg)
  local function v(...)
    local s = 0
    for i = 1, select("#", ...) do s = s + (tonumber(st and st[select(i, ...)]) or 0) end
    return s
  end
  return {
    agi = v("ITEM_MOD_AGILITY_SHORT"),
    str = v("ITEM_MOD_STRENGTH_SHORT"),
    ap = v("ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_MELEE_ATTACK_POWER_SHORT"),
    crit = Pct(v("ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_CRIT_MELEE_RATING_SHORT") / M.CRIT_RATING),
    hit = Pct(math.max(v("ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_HIT_MELEE_RATING_SHORT"), v("ITEM_MOD_HIT_RANGED_RATING_SHORT")) / M.HIT_RATING),
    exp = Pct(v("ITEM_MOD_EXPERTISE_RATING_SHORT") / M.EXP_RATING),
    rap = v("ITEM_MOD_RANGED_ATTACK_POWER_SHORT"),
    int = v("ITEM_MOD_INTELLECT_SHORT"),
    sp = v("ITEM_MOD_SPELL_POWER_SHORT", "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT"),
    -- the tank role: stamina, armor, defense (rating = points), dodge (rating / 12 = %)
    sta = v("ITEM_MOD_STAMINA_SHORT"), armor = v("RESISTANCE0_NAME"), def = v("ITEM_MOD_DEFENSE_SKILL_RATING_SHORT"),
    dodge = Pct(v("ITEM_MOD_DODGE_RATING_SHORT") / 12),
    weapon = (type(dmg) == "table" and #dmg == 3 and dmg[3] > 0) and { min = dmg[1], max = dmg[2], speed = dmg[3] } or nil,
  }
end

---------------------------------------------------------------------------
-- the model
---------------------------------------------------------------------------
-- The Sinister Strike / Eviscerate cycle from combo points and energy (Wowhead Forever talents):
-- Sinister Strikes per Eviscerate = (5 − Ruthlessness's chance) / (1 + a landed Sinister Strike's
-- crit chance × Seal Fate's chance); energy per cycle = that × the Sinister Strike cost + the
-- Eviscerate cost − Relentless Strikes' refund (5 points × its chance a point × its energy);
-- 10 energy a second. Returns Sinister Strikes and Eviscerates a second.
function M.RogueCycle(p, crit, landed)
  local c = p.cycle
  local perStrike = 1 + math.min(math.max(crit, 0), 100) / 100 * landed * c.sealFate
  local strikes = math.max(1, (5 - c.ruthless) / perStrike)
  local energy = strikes * c.ssCost + c.evisCost - c.refund
  local cycles = 10 / math.max(1, energy)
  return strikes * cycles, cycles
end

-- Hack and Slash: an axe (0) or a sword (7) gives its hand's landed attacks an extra attack.
local AXE_SWORD = { [0] = true, [7] = true }
local function ExtraAttack(w, p) return (w and AXE_SWORD[w.sub] and (p.hackSlash or 0) / 100) or 0 end

-- Simplified sustained single-target DPS for a Sinister Strike / Eviscerate rogue.
function M.Dps(sh, p)
  local crit = math.min(sh.crit, 100) / 100
  -- expertise on an item lowers the dodges (sh.exp: what a change of gear adds)
  local avoid = (math.max(0, p.dodge - (p.expOver or 0) - (sh.exp or 0)) + p.parry) / 100
  local glance = p.glance / 100
  local whiteMiss = math.max(0, p.whiteMissBase - sh.hit) / 100
  local yellowMiss = math.max(0, p.yellowMissBase - sh.hit) / 100
  local plain = math.max(0, 1 - whiteMiss - avoid - glance - crit)
  local whiteFactor = plain + glance * 0.7 + crit * 2
  local landed = math.max(0, 1 - yellowMiss - avoid)
  local yellowFactor = landed * (1 + crit)
  -- Lethality raises the Sinister Strike's crit bonus (100%) by its %
  local ssFactor = landed * (1 + crit * (1 + (p.lethality or 0) / 100))
  local whiteLanded = math.max(0, 1 - whiteMiss - avoid)
  local ohMult = 0.5 * (1 + (p.dualWield or 0) / 100)
  local function avg(w) return (w.min + w.max) / 2 + (sh.ap / 14) * w.speed end
  -- the cycle's rates move with crit only through Seal Fate (else the ratio is 1)
  local ssRate, evisRate = p.ssPerSec, p.evisPerSec
  if p.cycle and p.cycle.ref then
    local s1, e1 = M.RogueCycle(p, sh.crit, landed)
    ssRate, evisRate = ssRate * s1 / p.cycle.ref[1], evisRate * e1 / p.cycle.ref[2]
  end
  local total = p.otherDps
  if sh.mh then
    local swings = p.swingRate / sh.mh.speed
    total = total + swings * avg(sh.mh) * whiteFactor
    local extra = ExtraAttack(sh.mh, p)
    if extra > 0 then total = total + (swings * whiteLanded + ssRate * landed) * extra * avg(sh.mh) * whiteFactor end
  end
  if sh.oh then
    local swings = p.swingRate / sh.oh.speed
    total = total + swings * avg(sh.oh) * ohMult * whiteFactor
    local extra = ExtraAttack(sh.oh, p)
    if extra > 0 then total = total + swings * whiteLanded * extra * avg(sh.oh) * ohMult * whiteFactor end
  end
  if sh.mh then
    total = total + ssRate * (M.InstantWeaponDamage(sh.mh, sh.ap) + p.ssBonus) * (p.ssMult or 1) * ssFactor
    total = total + evisRate * p.evisDamage * yellowFactor
  end
  return total
end

local function Apply(sh, remove, add, p)
  local dAgi = (add.agi - remove.agi) * p.statMult
  local dStr = (add.str - remove.str) * p.statMult
  return {
    ap = sh.ap + (add.ap - remove.ap) + dStr + dAgi,
    crit = sh.crit + (add.crit - remove.crit) + dAgi / p.agiPerCrit,
    hit = sh.hit + (add.hit - remove.hit),
    exp = (sh.exp or 0) + (add.exp or 0) - (remove.exp or 0),
    mh = sh.mh, oh = sh.oh,
  }
end

---------------------------------------------------------------------------
-- slots, items a rogue can use
---------------------------------------------------------------------------
-- Wowhead inventory type -> Blizzard equipment slots. 17 two-hand, 15 ranged (bow), 25 thrown,
-- 26 ranged right (gun, crossbow, wand).
M.WOWHEAD_SLOTS = {
  [1] = { "HEAD" }, [2] = { "NECK" }, [3] = { "SHOULDER" }, [5] = { "CHEST" }, [20] = { "CHEST" }, [6] = { "WAIST" },
  [7] = { "LEGS" }, [8] = { "FEET" }, [9] = { "WRIST" }, [10] = { "HANDS" }, [11] = { "FINGER_1", "FINGER_2" },
  [12] = { "TRINKET_1", "TRINKET_2" }, [16] = { "BACK" }, [13] = { "MAIN_HAND", "OFF_HAND" }, [21] = { "MAIN_HAND" },
  [22] = { "OFF_HAND" }, [17] = { "MAIN_HAND" }, [15] = { "RANGED" }, [25] = { "RANGED" }, [26] = { "RANGED" },
  [14] = { "OFF_HAND" }, [23] = { "OFF_HAND" },
}
M.WOWHEAD_TWO_HAND = { [17] = true }
-- Blizzard inventory type (INVTYPE_ without the prefix) -> slots (INV_SLOTS in src/market.ts).
M.INV_SLOTS = {
  HEAD = { "HEAD" }, NECK = { "NECK" }, SHOULDER = { "SHOULDER" }, CHEST = { "CHEST" }, ROBE = { "CHEST" },
  WAIST = { "WAIST" }, LEGS = { "LEGS" }, FEET = { "FEET" }, WRIST = { "WRIST" }, HAND = { "HANDS" },
  FINGER = { "FINGER_1", "FINGER_2" }, TRINKET = { "TRINKET_1", "TRINKET_2" }, CLOAK = { "BACK" },
  WEAPON = { "MAIN_HAND", "OFF_HAND" }, WEAPONMAINHAND = { "MAIN_HAND" }, WEAPONOFFHAND = { "OFF_HAND" },
  ["2HWEAPON"] = { "MAIN_HAND" }, RANGED = { "RANGED" }, RANGEDRIGHT = { "RANGED" }, THROWN = { "RANGED" },
  SHIELD = { "OFF_HAND" }, HOLDABLE = { "OFF_HAND" },
}
M.INV_TWO_HAND = { ["2HWEAPON"] = true }

-- What each class can wear and wield. Armor subclasses: 0 misc, 1 cloth, 2 leather, 3 mail;
-- 6 shield; Wowhead's own negative ones: -2 ring, -3 neck, -4 trinket, -6 cloak. Weapon subclasses:
-- 0 axe, 1 two-hand axe, 2 bow, 3 gun, 4 mace, 5 two-hand mace, 6 polearm, 7 sword, 8 two-hand
-- sword, 10 staff, 13 fist, 15 dagger, 16 thrown, 18 crossbow. mailFrom: the level mail armor is
-- learned at.
local JEWELRY = { [-2] = true, [-3] = true, [-4] = true, [-6] = true }
M.CLASSES = {
  ROGUE = {
    armor = { [0] = true, [1] = true, [2] = true },
    weapon = { [4] = true, [7] = true, [13] = true, [15] = true },
    slots = { "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
  HUNTER = {
    armor = { [0] = true, [1] = true, [2] = true, [3] = true }, mailFrom = 40,
    weapon = { [0] = true, [1] = true, [2] = true, [3] = true, [6] = true, [7] = true, [8] = true, [10] = true,
      [13] = true, [15] = true, [16] = true, [18] = true },
    slots = { "RANGED", "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
  -- two-hand axes and maces need the Two-Handed Axes and Maces talent (Shaman.lua checks it)
  SHAMAN = {
    armor = { [0] = true, [1] = true, [2] = true, [3] = true, [6] = true }, mailFrom = 40,
    weapon = { [0] = true, [1] = true, [4] = true, [5] = true, [10] = true, [13] = true, [15] = true },
    slots = { "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
  -- cloth and leather; maces, two-hand maces, staves, fist weapons, daggers (Druid.lua: in Cat
  -- Form only the weapon's DPS counts)
  DRUID = {
    armor = { [0] = true, [1] = true, [2] = true },
    weapon = { [4] = true, [5] = true, [10] = true, [13] = true, [15] = true },
    slots = { "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
  -- cloth; daggers, one-hand swords, staves, and a wand in the ranged slot (Warlock.lua)
  WARLOCK = {
    armor = { [0] = true, [1] = true },
    weapon = { [7] = true, [10] = true, [15] = true, [19] = true },
    slots = { "RANGED", "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
  -- cloth, leather, mail, plate from 40, shields; every melee weapon but the wand, bows, guns,
  -- crossbows and thrown in the ranged slot (Warrior.lua; a second weapon from level 20)
  WARRIOR = {
    armor = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [6] = true }, plateFrom = 40,
    weapon = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true,
      [10] = true, [13] = true, [15] = true, [16] = true, [18] = true },
    slots = { "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
  -- cloth, leather, mail, plate from 40, shields; axes, maces, swords and polearms, one weapon
  -- (Paladin.lua)
  PALADIN = {
    armor = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [6] = true }, plateFrom = 40,
    weapon = { [0] = true, [1] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true },
    slots = { "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
  -- cloth; daggers, one-hand maces, staves, and a wand in the ranged slot (Priest.lua)
  PRIEST = {
    armor = { [0] = true, [1] = true },
    weapon = { [4] = true, [10] = true, [15] = true, [19] = true },
    slots = { "RANGED", "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
  -- cloth; daggers, one-hand swords, staves, and a wand in the ranged slot (Mage.lua)
  MAGE = {
    armor = { [0] = true, [1] = true },
    weapon = { [7] = true, [10] = true, [15] = true, [19] = true },
    slots = { "RANGED", "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" },
  },
}
-- Kept for code that still asks about the rogue's list.

-- Can this class (at this level) use an item of this item class and subclass?
function M.UsableSub(class, itemClass, sub, level)
  local rules = M.CLASSES[class or "ROGUE"] or M.CLASSES.ROGUE
  if itemClass == 4 then
    if JEWELRY[sub] then return true end
    if not rules.armor[sub] then return false end
    if sub == 3 and rules.mailFrom and (level or 0) < rules.mailFrom then return false end
    if sub == 4 and rules.plateFrom and (level or 0) < rules.plateFrom then return false end
    return true
  end
  if itemClass == 2 then return rules.weapon[sub] == true end
  return false
end

-- The armor type a class wears at its level: the heaviest it can (1 cloth, 2 leather, 3 mail,
-- 4 plate; mail and plate from the mailFrom / plateFrom levels above). In the armor slots a
-- lighter piece is only an upgrade when it is clearly stronger: ARMOR_MARGIN item levels above
-- the best piece of the right type for that slot, worn or on the same list. More armor comes
-- first, as GearQuest Forever ranks it (its rule and its margin of 8 item levels); the damage
-- models alone would trade a shaman's mail for cloth with a little more spell power.
M.ARMOR_SLOTS = { HEAD = true, SHOULDER = true, CHEST = true, WRIST = true, HANDS = true, WAIST = true, LEGS = true, FEET = true }
M.ARMOR_MARGIN = 8
M.ARMOR_NAMES = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate" }
function M.BestArmor(class, level)
  for sub = 4, 2, -1 do
    if M.UsableSub(class, 4, sub, level) then return sub end
  end
  return 1
end
-- The type it should be when this piece is lighter than that (nil: the right type, or not body armor).
function M.ArmorBelow(class, level, itemClass, sub, slot)
  if itemClass ~= 4 or not M.ARMOR_SLOTS[slot] or not M.ARMOR_NAMES[sub] then return nil end
  local best = M.BestArmor(class, level)
  if sub < best then return best end
  return nil
end

-- Leaves lighter armor out of upgrade lists (in place). Each entry: the slot (x.group or x.slot),
-- x.itemClass, x.sub, x.ilvl and x.atLevel (the level it is worn from). The worn piece counts
-- when it is the right type (ctx.equipped[slot].ilvl). A lighter piece that stays (nothing of the
-- right type to compare with, or ARMOR_MARGIN item levels above it) says so in x.warning.
function M.ArmorFilter(ctx, lists)
  local class, level = ctx.class, ctx.level or 1
  local function SlotOf(x) return x.group or x.slot end
  local function Right(x, at)
    return x.itemClass == 4 and M.ARMOR_NAMES[x.sub] and M.ARMOR_SLOTS[SlotOf(x)]
      and not M.ArmorBelow(class, at, 4, x.sub, SlotOf(x))
  end
  local ref = {}
  for slot, eq in pairs(ctx.equipped or {}) do
    local it = type(eq) == "table" and eq.item
    if it and M.ARMOR_SLOTS[slot] and it.classID == 4 and M.ARMOR_NAMES[eq.sub] and eq.ilvl
      and not M.ArmorBelow(class, level, 4, eq.sub, slot) then
      ref[slot] = math.max(ref[slot] or 0, eq.ilvl)
    end
  end
  for _, list in ipairs(lists) do
    for _, x in ipairs(list) do
      if x.ilvl and Right(x, math.max(level, x.atLevel or 0)) then
        ref[SlotOf(x)] = math.max(ref[SlotOf(x)] or 0, x.ilvl)
      end
    end
  end
  for _, list in ipairs(lists) do
    local keep = {}
    for _, x in ipairs(list) do
      local slot = SlotOf(x)
      local should = M.ArmorBelow(class, math.max(level, x.atLevel or 0), x.itemClass, x.sub, slot)
      local r = should and ref[slot]
      if not should then
        keep[#keep + 1] = x
      elseif not r or (x.ilvl or 0) >= r + M.ARMOR_MARGIN then
        local note = r and (L"%s, lighter than the %s you can wear, but %d item levels above the best %s for this slot")
            :format(L(M.ARMOR_NAMES[x.sub]), L(M.ARMOR_NAMES[should]), (x.ilvl or 0) - r, L(M.ARMOR_NAMES[should]))
          or (L"%s, lighter than the %s you can wear: nothing of that type for this slot here")
            :format(L(M.ARMOR_NAMES[x.sub]), L(M.ARMOR_NAMES[should]))
        x.warning = (x.warning and (x.warning .. "\n") or "") .. note
        keep[#keep + 1] = x
      end
    end
    for i = #list, 1, -1 do list[i] = nil end
    for i, x in ipairs(keep) do list[i] = x end
  end
end

local WEAPON_NAMES = { [0] = "Axe", [1] = "2H Axe", [2] = "Bow", [3] = "Gun", [4] = "Mace", [5] = "2H Mace", [6] = "Polearm", [7] = "Sword",
  [8] = "2H Sword", [10] = "Staff", [13] = "Fist", [15] = "Dagger", [16] = "Thrown", [18] = "Crossbow", [19] = "Wand" }
M.WEAPON_NAMES = WEAPON_NAMES
M.WEAPON_SKILLS = { [0] = "Axes", [1] = "Two-Handed Axes", [2] = "Bows", [3] = "Guns", [4] = "Maces", [5] = "Two-Handed Maces", [6] = "Polearms",
  [7] = "Swords", [8] = "Two-Handed Swords", [10] = "Staves", [13] = "Fist Weapons", [15] = "Daggers", [16] = "Thrown",
  [18] = "Crossbows" }
local WEAPON_SKILLS = M.WEAPON_SKILLS
-- The weapon skill spells by subclass, with their Wowhead Forever names (spell=196 "One-Handed
-- Axes"): Forever has no skill lines, the spells and the trainer window tell what is known.
M.WEAPON_SPELLS = { [0] = { 196, "One-Handed Axes" }, [1] = { 197, "Two-Handed Axes" }, [2] = { 264, "Bows" }, [3] = { 266, "Guns" },
  [4] = { 198, "One-Handed Maces" }, [5] = { 199, "Two-Handed Maces" }, [6] = { 200, "Polearms" }, [7] = { 201, "One-Handed Swords" },
  [8] = { 202, "Two-Handed Swords" }, [10] = { 227, "Staves" }, [13] = { 15590, "Fist Weapons" }, [15] = { 1180, "Daggers" },
  [16] = { 2567, "Thrown" }, [18] = { 5011, "Crossbows" } }
M.WEAPON_SKILL_NAMES = {}
for _, w in pairs(M.WEAPON_SPELLS) do M.WEAPON_SKILL_NAMES[w[2]] = true end

-- Trainer lists (2.38.1). The trainer window's list is saved per character. A list from another
-- class's trainer, or from a pet trainer, is not yours. Saves from before 2.38.1 could also hold
-- another character's list (characters of the same name once shared one entry), which put a
-- hunter's Aimed Shot on a rogue's Plan page. The verdict on one window's rows:
--   "mine"     your class trainer: most of its spells are on your class's list (Wowhead Forever's
--              abilities of your class); without that list, a spell on it is in your spellbook
--   "foreign"  most of them are not on your class's list (another class's trainer, a pet trainer);
--              without the list, more of its learned ("used") spells are missing from your
--              spellbook than are in it: whoever learned them was not you
--   "other"    no list, nothing on it in your spellbook, but something learnable (a weapon master)
--   "none"     no list and nothing to judge it by (only spells for later levels)
-- Weapon skills do not count: a weapon master teaches every class.
-- rows: { { name, state } }; known: { [spell name] = true }, your spellbook; mine (optional):
-- { [spell name] = true }, your class's spells.
function M.TrainerVerdict(rows, known, mine)
  local usedKnown, usedUnknown, knownName, open, inList, notInList = 0, 0, 0, 0, 0, 0
  for _, r in ipairs(rows) do
    if not M.WEAPON_SKILL_NAMES[r.name or ""] then
      if known[r.name] then knownName = knownName + 1 end
      if r.state == "used" then
        if known[r.name] then usedKnown = usedKnown + 1 else usedUnknown = usedUnknown + 1 end
      end
      if mine then
        if mine[r.name] then inList = inList + 1 else notInList = notInList + 1 end
      end
    end
    if r.state == "used" or r.state == "available" then open = open + 1 end
  end
  if inList + notInList > 0 then return (inList > 0 and inList >= notInList) and "mine" or "foreign" end
  if usedUnknown > usedKnown then return "foreign" end
  if knownName > 0 then return "mine" end
  if open > 0 then return "other" end
  return "none"
end

-- The saved trainer rows that are not yours (a set of the trainer table's keys): rows saved for
-- another class, and rows from before 2.38.1 (no class on them) whose list, judged as one window
-- (scans a few seconds apart), is not your class trainer's. Weapon skills stay: the weapon
-- master's list tells which you know. known: your spellbook's names; mine: your class's spells
-- (optional). With neither, the old rows cannot be judged and stay.
function M.ForeignTrainerKeys(trainer, known, class, mine)
  local drop, old = {}, {}
  for key, t in pairs(trainer or {}) do
    if t.class and t.class ~= class then drop[key] = true
    elseif not t.class and not t.tradeskill and not M.WEAPON_SKILL_NAMES[t.name or ""] then
      old[#old + 1] = { key = key, at = t.at or 0, row = t }
    end
  end
  if #old == 0 or (next(known or {}) == nil and not mine) then return drop end
  table.sort(old, function(a, b) return a.at < b.at end)
  local i = 1
  while i <= #old do
    local j, rows = i, { old[i].row }
    while j < #old and old[j + 1].at - old[j].at <= 2 do j = j + 1 rows[#rows + 1] = old[j].row end
    if M.TrainerVerdict(rows, known or {}, mine) ~= "mine" then
      for k = i, j do drop[old[k].key] = true end
    end
    i = j + 1
  end
  return drop
end

-- Who teaches them: the Weapon Masters of Wowhead Forever (search "weapon master", each NPC's
-- "Teaches" tab), with their city (the NPC's location) and side.
M.WEAPON_MASTERS = {
  { npc = 11867, name = "Woo Ping", city = "Stormwind City", side = "Alliance", teaches = { 6, 7, 8, 10, 15, 18 } },
  { npc = 11865, name = "Buliwyf Stonehand", city = "Ironforge", side = "Alliance", teaches = { 0, 1, 3, 4, 5, 13 } },
  { npc = 13084, name = "Bixi Wobblebonk", city = "Ironforge", side = "Alliance", teaches = { 15, 16, 18 } },
  { npc = 11866, name = "Ilyenia Moonfire", city = "Darnassus", side = "Alliance", teaches = { 2, 10, 13, 15, 16 } },
  { npc = 11868, name = "Sayoc", city = "Orgrimmar", side = "Horde", teaches = { 0, 1, 2, 13, 15, 16 } },
  { npc = 2704, name = "Hanashi", city = "Orgrimmar", side = "Horde", teaches = { 0, 1, 2, 10, 16 } },
  { npc = 11869, name = "Ansekhwa", city = "Thunder Bluff", side = "Horde", teaches = { 3, 4, 5, 10 } },
  { npc = 11870, name = "Archibald", city = "Undercity", side = "Horde", teaches = { 6, 7, 8, 15, 18 } },
}

-- Where a weapon skill is learned: the weapon masters of this side who teach it.
function M.WeaponMasters(sub, side)
  local out = {}
  for _, w in ipairs(M.WEAPON_MASTERS) do
    if not side or w.side == side then
      for _, s in ipairs(w.teaches) do
        if s == sub then out[#out + 1] = w break end
      end
    end
  end
  return out
end

-- "One-Handed Swords is not trained yet: learn it from a weapon master: Woo Ping (Stormwind City)".
-- weapons: { [subclass] = true known / false not known }, nil or a missing entry: not known
-- whether it is (no warning then).
function M.TrainingNote(weapons, itemClass, sub, side)
  if itemClass ~= 2 or type(weapons) ~= "table" or weapons[sub] ~= false then return nil end
  local spell = M.WEAPON_SPELLS[sub]
  if not spell then return nil end
  local where = {}
  for _, w in ipairs(M.WeaponMasters(sub, side)) do where[#where + 1] = ("%s (%s)"):format(w.name, w.city) end
  if #where == 0 then return (L"%s is not trained yet"):format(spell[2]) end
  return (L"%s is not trained yet: learn it from a weapon master: %s"):format(spell[2], table.concat(where, L" or "))
end
M.SLOT_HU = WA.LR {
  HEAD = L"head", NECK = L"neck", SHOULDER = L"shoulder", BACK = L"back", CHEST = L"chest", WRIST = L"wrist", HANDS = L"hands",
  WAIST = L"waist", LEGS = L"legs", FEET = L"feet", FINGER_1 = L"ring", FINGER_2 = L"ring", TRINKET_1 = "trinket",
  TRINKET_2 = "trinket", MAIN_HAND = L"main hand", OFF_HAND = L"off hand / shield", RANGED = L"ranged", FINGER = L"ring", TRINKET = "trinket",
}

-- GearItem { itemId, name, slot (INV type), itemClass, subclass, reqLevel, itemLevel, quality, stats }
-- level: the character's level (mail armor for hunters from 40); nil = no level limit.
function M.Usable(class, item, level)
  if not M.INV_SLOTS[item.slot] then return false end
  if not M.UsableSub(class, item.itemClass, item.subclass, level or 99) then return false end
  if item.itemClass == 2 then return item.stats.weapon ~= nil end
  return item.itemClass == 4
end

-- An item only some classes may use: Wowhead Forever's "Classes:" line, in GameData.lua's loot
-- rows as field 26 ("WARRIOR" or "PRIEST,MAGE,WARLOCK"; "" any class). Not a string: not known,
-- allowed (the armor and weapon type rules still apply).
function M.ClassAllowed(class, classes)
  if type(classes) ~= "string" or classes == "" or not class then return true end
  for c in classes:gmatch("[^,]+") do
    if c == class then return true end
  end
  return false
end

-- The level a dungeon is meant for: Wowhead Forever's level range ("Level: 42 - 52" on the zone
-- page). Forever's own dungeons have none there: then the median required level of its drops,
-- marked as such. Returns the level and whether it came from the drops.
local dungeonLevels = setmetatable({}, { __mode = "k" })
function M.DungeonLevel(D, zoneId)
  local d = D and D.dungeons and D.dungeons[zoneId]
  if not d then return nil end
  if (d[2] or 0) > 0 then return d[2], false end
  local cache = dungeonLevels[D]
  if not cache then
    local reqs = {}
    for _, r in ipairs(D.loot or {}) do
      if r[12] == "dungeon" and (r[6] or 0) > 0 then
        local list = reqs[r[2]]
        if not list then list = {} reqs[r[2]] = list end
        list[#list + 1] = r[6]
      end
    end
    cache = {}
    for zone, list in pairs(reqs) do
      table.sort(list)
      cache[zone] = list[math.floor(#list / 2) + 1]
    end
    dungeonLevels[D] = cache
  end
  local lvl = cache[zoneId]
  if lvl then return lvl, true end
  return (d[4] or 0) > 0 and d[4] or nil, false
end

-- The level a dungeon counts from. A range is "entry" (its lower end: you may walk in), "middle"
-- (the default: half way up the range, where the mobs stop being a stretch) or "top" (its upper
-- end). A dungeon with no range of its own keeps the level its drops tell. Returns the level and
-- whether it came from the drops.
function M.DungeonReady(D, zoneId, fit)
  local lvl, fromDrops = M.DungeonLevel(D, zoneId)
  local d = D and D.dungeons and D.dungeons[zoneId]
  if not (d and lvl) or fromDrops or (d[2] or 0) <= 0 or (d[3] or 0) < d[2] then return lvl, fromDrops end
  if fit == "entry" then return lvl, false end
  if fit == "top" then return d[3], false end
  return math.floor((d[2] + d[3]) / 2), false
end

-- Where a level stands in a dungeon's range: "below", "lower" half, "upper" half or "above", with
-- the range itself; nil when the dungeon lists no range.
function M.DungeonStanding(D, zoneId, level)
  local d = D and D.dungeons and D.dungeons[zoneId]
  if not d or (d[2] or 0) <= 0 or (d[3] or 0) < d[2] then return nil end
  local lo, hi = d[2], d[3]
  local key = level < lo and "below" or level > hi and "above" or level * 2 < lo + hi and "lower" or "upper"
  return key, lo, hi
end

---------------------------------------------------------------------------
-- buffs (src/buffs.ts)
---------------------------------------------------------------------------
local function Effect(t)
  return { agi = t[3], str = t[4], ap = t[5], crit = t[6], statPct = t[7] }
end

local function DescribeEffect(e)
  local bits = {}
  if e.agi and e.str and e.agi == e.str then bits[#bits + 1] = (L"+%d all stats"):format(e.agi)
  else
    if e.agi then bits[#bits + 1] = ("+%d agi"):format(e.agi) end
    if e.str then bits[#bits + 1] = ("+%d str"):format(e.str) end
  end
  if e.ap then bits[#bits + 1] = ("+%d AP"):format(e.ap) end
  if e.crit then bits[#bits + 1] = ("+%s%% crit"):format(e.crit) end
  if e.statPct then bits[#bits + 1] = (L"+%d%% stats"):format(Round(e.statPct * 100)) end
  return table.concat(bits, ", ")
end

function M.ResolveBuffs(level, selected, D)
  local out = {}
  for _, b in ipairs((D or WowAssistantData or {}).buffs or {}) do
    local tier
    for _, t in ipairs(b[5]) do if t[1] <= level then tier = t end end
    if not tier then
      out[#out + 1] = { id = b[1], name = b[2], source = b[3], group = b[4], effect = nil,
        summary = (L"from level %d"):format(b[5][1][1]), selected = false }
    else
      local e = Effect(tier)
      out[#out + 1] = { id = b[1], name = tier[2] or b[2], source = b[3], group = b[4], effect = e,
        summary = DescribeEffect(e), selected = selected and selected[b[1]] or false }
    end
  end
  return out
end

-- Every consumable usable at this level, weaker ranks included.
function M.ConsumablesFor(level, D)
  D = D or WowAssistantData or {}
  local out = {}
  for _, b in ipairs(D.buffs or {}) do
    if b[4] == "consumable" then
      for _, t in ipairs(b[5]) do
        if t[1] <= level then
          local name = t[2] or b[2]
          local item = D.consumables and D.consumables[name]
          if item then
            local e = Effect(t)
            out[#out + 1] = { name = name, itemId = item[1], minutes = item[2], effect = e, summary = DescribeEffect(e) }
          end
        end
      end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- context: what is needed to score a piece of gear against what is equipped now
---------------------------------------------------------------------------
-- The class's own model: HUNTER goes to Hunter.lua, SHAMAN to Shaman.lua, DRUID to Druid.lua,
-- WARLOCK to Warlock.lua, everything else is the rogue.
local function ClassContext(input)
  if input.class == "HUNTER" and WA.Hunter then return WA.Hunter.Context(input) end
  if input.class == "SHAMAN" and WA.Shaman then return WA.Shaman.Context(input) end
  if input.class == "DRUID" and WA.Druid then return WA.Druid.Context(input) end
  if input.class == "WARLOCK" and WA.Warlock then return WA.Warlock.Context(input) end
  if input.class == "MAGE" and WA.Mage then return WA.Mage.Context(input) end
  if input.class == "WARRIOR" and WA.Warrior then return WA.Warrior.Context(input) end
  if input.class == "PRIEST" and WA.Priest then return WA.Priest.Context(input) end
  if input.class == "PALADIN" and WA.Paladin then return WA.Paladin.Context(input) end
  return M.RogueContext(input)
end

-- input.spec (M.Spec) goes with the context, so every page can say which spec the model counts for.
-- The tank role: what an item is worth with the spec's stat weights (EP, Enchant.lua's profiles: a
-- point of each stat in the spec's own scale; crit, hit and dodge are % here and in rating there).
-- The weapon counts by its DPS in the main hand only.
local function WeaponDps(w) return (w and (w.speed or 0) > 0) and ((w.min or 0) + (w.max or 0)) / 2 / w.speed or 0 end
function M.TankValue(w, s, mainHand)
  s = s or M.ZERO
  local R = WA.Enchant.RATING
  local v = 0
  for _, k in ipairs({ "str", "agi", "ap", "sta", "armor", "def" }) do v = v + (w[k] or 0) * (s[k] or 0) end
  v = v + (w.crit or 0) * (s.crit or 0) * R.crit + (w.hit or 0) * (s.hit or 0) * R.hit + (w.dodge or 0) * (s.dodge or 0) * R.dodge
  if mainHand then v = v + (w.mhDps or 0) * WeaponDps(s.weapon) end
  return v
end

-- Turns a damage context into the tank's: the score, the baseline and the description now work in
-- EP with the profile's weights; the damage numbers (fights, buffs, rotation) are not the tank's.
function M.TankMode(ctx, profile, why)
  local w = profile.w
  local function eq(slot) return ctx.equipped[slot] and ctx.equipped[slot].stats or M.ZERO end
  local total = 0
  for slot, it in pairs(ctx.equipped) do total = total + M.TankValue(w, it.stats, slot == "MAIN_HAND") end
  ctx.tank = { profile = profile, why = why, unit = "EP" }
  -- (never 0: the pages show a gain as a % of it)
  total = math.max(total, 1)
  ctx.baseline, ctx.unbuffed, ctx.combat, ctx.advice = total, total, nil, {}
  ctx.buffGain = function() return 0 end
  -- Best slot for an item and the EP it adds there; nil when it is not an upgrade. A two-hand
  -- weapon replaces both hands; a weapon in the off hand is worth nothing to this role.
  function ctx.score(add, slots, twoHand)
    local best
    for _, slot in ipairs(slots) do
      if slot ~= "OFF_HAND" or not add.weapon then
        local gain = M.TankValue(w, add, slot == "MAIN_HAND") - M.TankValue(w, eq(slot), slot == "MAIN_HAND")
        if twoHand and slot == "MAIN_HAND" then gain = gain - M.TankValue(w, eq("OFF_HAND"), false) end
        if not best or gain > best.gain then best = { slot = slot, gain = gain } end
      end
    end
    if best and best.gain > 0.05 then return best end
    return nil
  end
  function ctx.describe(add, weaponSub)
    local bits = {}
    if add.weapon then
      local x = add.weapon
      bits[#bits + 1] = ("%s %s–%s / %s"):format(M.WEAPON_NAMES[weaponSub or -1] or "Weapon", x.min, x.max, F1(x.speed))
    end
    for _, e in ipairs({ { "sta", "+%s stamina" }, { "armor", "%s armor" }, { "def", "+%s defense" }, { "dodge", "+%s%% dodge" },
      { "str", "+%s str" }, { "agi", "+%s agi" }, { "ap", "+%s AP" }, { "crit", "+%s%% crit" }, { "hit", "+%s%% hit" } }) do
      if (add[e[1]] or 0) ~= 0 then bits[#bits + 1] = e[2]:format(add[e[1]]) end
    end
    return table.concat(bits, ", ")
  end
  return ctx
end

function M.Context(input)
  local ctx = ClassContext(input)
  if ctx then
    ctx.spec = input.spec
    -- Forever has no skill lines, so the class's own check stays silent: then the weapon skills
    -- the game reports (input.weapons) say whether a weapon type still has to be learned, and where
    local own = ctx.weaponWarning
    function ctx.weaponWarning(itemClass, sub)
      local w = own and own(itemClass, sub)
      if w then return w end
      return M.TrainingNote(input.weapons, itemClass, sub, input.faction)
    end
    function ctx.weaponUntrained(itemClass, sub)
      return itemClass == 2 and type(input.weapons) == "table" and input.weapons[sub] == false
    end
  end
  return ctx
end

---------------------------------------------------------------------------
-- WA-004: calibration by level. Every class pulls its defaults towards the recorded fights with
-- WA-004, calibration by rank: the logged hits of one ability, only those of the spell ids given
-- (every rank has its own id; a number, or a list of ids). Returns nil when the fights hold no ids
-- for the ability (logs from before 3.0.0): the caller then keeps using all its hits. Otherwise a
-- copy with the rank's hits only, { name, hit, crit, glance, dmg, n = landed, ranked = true }; 0
-- hits when the rank was not cast, and the calibration then leaves the textbook value alone.
function M.RankHits(a, ids)
  if not a or type(a.ids) ~= "table" then return nil end
  local want = {}
  if type(ids) == "table" then for _, id in ipairs(ids) do want[id] = true end elseif ids then want[ids] = true end
  local out = { name = a.name, hit = 0, crit = 0, glance = 0, dmg = 0, ranked = true }
  for id, v in pairs(a.ids) do
    if want[id] then
      out.hit, out.crit, out.glance, out.dmg = out.hit + v[2], out.crit + v[3], out.glance + v[4], out.dmg + v[5]
    end
  end
  out.n = out.hit + out.crit + out.glance
  return out
end

-- The spell id of the rank you cast at this level: the last entry of a rank list (Rotation.lua's
-- { level, id, ... }) learnable by then; a book rank (level, id) once the spellbook has it.
function M.RankId(list, level, book, known)
  local id
  for _, r in ipairs(list or {}) do if r[1] <= (level or 1) then id = r[2] end end
  if book and (level or 1) >= book[1] and known and known[book[2]] then id = book[2] end
  return id
end

-- One line for the model's notes when a spell's damage was calibrated from one rank's hits.
function M.RankNote(notes, spell, src, id)
  if not (src and src.ranked) then return end
  notes[#notes + 1] = (WA.L"Damage per cast of %s comes from %d hits of the rank you have now (spell id %d); hits of older ranks are left out."):format(spell, src.n or 0, id or 0)
end

-- mix(prior, measured, n, half), n a count (swings, casts) or seconds. A fight far from your level
-- shows another rotation and other spell ranks, so it counts less: its weight halves every
-- M.LEVEL_HALF levels. The counts and seconds are weighted (Combat.lua, fight.weight), the rates
-- and the damage per hit are not changed by it; only how far the model trusts them.
---------------------------------------------------------------------------
M.LEVEL_HALF = 5

-- A fight's weight at a level: 1 at your level, 0.5 five levels away, 0.25 ten away. A fight
-- without a level counts in full (nothing tells how far it is).
function M.LevelWeight(fightLevel, level)
  fightLevel, level = tonumber(fightLevel), tonumber(level)
  if not (fightLevel and level and fightLevel > 0 and level > 0) then return 1 end
  return 0.5 ^ (math.abs(fightLevel - level) / M.LEVEL_HALF)
end

-- The fights with their weight (copies; the saved fights are not changed), and where the
-- numbers come from: { level, fights, seconds, counted (weighted seconds), min, max, noLevel }.
function M.WeighFights(fights, level)
  local out = {}
  local info = { level = level, fights = 0, seconds = 0, counted = 0, noLevel = 0 }
  for _, f in ipairs(fights or {}) do
    local w = M.LevelWeight(f.level, level)
    out[#out + 1] = setmetatable({ weight = w }, { __index = f })
    local dur = tonumber(f.dur) or 0
    info.fights = info.fights + 1
    info.seconds = info.seconds + dur
    info.counted = info.counted + dur * w
    local lv = tonumber(f.level)
    if lv and lv > 0 then
      info.min = math.min(info.min or lv, lv)
      info.max = math.max(info.max or lv, lv)
    else
      info.noLevel = info.noLevel + 1
    end
  end
  return out, info
end

-- "Honnan a számok": one line for the notes.
function M.CalibrationNote(info)
  if not info or info.fights == 0 then return nil end
  local from
  if not info.min then from = L"from fights without a level"
  elseif info.min == info.max then from = (L"from level %d"):format(info.min)
  else from = (L"from levels %d–%d"):format(info.min, info.max) end
  local same = info.min and info.min == info.max and info.min == info.level
  local tail
  if same or info.seconds <= 0 then
    tail = L"all at your current level, at full weight"
  else
    tail = (L"those further from your current level (%d) count less (half weight every 5 levels): of %s s of combat, %s s counts (%d%%)")
      :format(info.level or 0, Round(info.seconds), Round(info.counted), Round(info.counted / info.seconds * 100))
  end
  return (L"Where the numbers come from: %d fights %s%s; %s."):format(info.fights, from,
    info.noLevel > 0 and info.min and (L" (%d without a level)"):format(info.noLevel) or "", tail)
end

---------------------------------------------------------------------------
-- WA-030: the spec. The talent tree with the most points; on a tie the one with the deeper
-- talent, then the first. The tree's deep talents (row 5 and below) are named as the proof
-- (e.g. Mortal Strike, Adrenaline Rush). A spec chosen by hand on the Harc page wins.
---------------------------------------------------------------------------
M.SPEC_NAMES = {
  ROGUE = { "Assassination", "Combat", "Subtlety" }, WARRIOR = { "Arms", "Fury", "Protection" },
  MAGE = { "Arcane", "Fire", "Frost" }, WARLOCK = { "Affliction", "Demonology", "Destruction" },
  HUNTER = { "Beast Mastery", "Marksmanship", "Survival" }, SHAMAN = { "Elemental", "Enhancement", "Restoration" },
  DRUID = { "Balance", "Feral", "Restoration" }, PRIEST = { "Discipline", "Holy", "Shadow" },
  PALADIN = { "Holy", "Protection", "Retribution" },
}

-- class; points = { [tab] = points } from the client (nil: counted from list); list = the
-- talents with their ranks ({ name, tab, rank }); override = the tab chosen by hand.
-- -> { tab, name, points, keys = { deep talents }, manual, from (why, as text) }; tab is nil
--    before the first talent point (the models then use their own default).
function M.Spec(class, points, list, override)
  local names = M.SPEC_NAMES[class or ""] or {}
  local T = WA.Talent
  local data = T and T.Data(class)
  local treeTab = {}
  for _, tr in ipairs(data and data.trees or {}) do treeTab[tr.id] = tr.tab end
  local count = points == nil
  local pts = {}
  for k, v in pairs(points or {}) do pts[k] = v end
  local deep, keys = {}, {}
  for _, r in ipairs(list or {}) do
    if (r.rank or 0) > 0 then
      local d = T and T.Find(class, r.name)
      local tab = r.tab or (d and treeTab[d.tree])
      if tab then
        if count then pts[tab] = (pts[tab] or 0) + r.rank end
        local tier = d and d.tier or 0
        if tier > (deep[tab] or 0) then deep[tab] = tier end
        if tier >= 5 then
          keys[tab] = keys[tab] or {}
          keys[tab][#keys[tab] + 1] = { name = r.name, tier = tier }
        end
      end
    end
  end
  local out = { class = class, points = pts, names = names }
  local best, tie
  for tab = 1, #names do
    local p = pts[tab] or 0
    if p > 0 then
      if not best or p > pts[best] then best, tie = tab, false
      elseif p == pts[best] then
        tie = true
        if (deep[tab] or 0) > (deep[best] or 0) then best = tab end
      end
    end
  end
  if override and names[override] then
    out.tab, out.manual = override, true
  else
    out.tab = best
  end
  if not out.tab then
    out.from = L"you have no talent points yet: the model counts with the class default"
    return out
  end
  out.name = names[out.tab]
  local k = keys[out.tab] or {}
  table.sort(k, function(a, b) if a.tier ~= b.tier then return a.tier > b.tier end return a.name < b.name end)
  out.keys = {}
  for i = 1, math.min(2, #k) do out.keys[i] = k[i].name end
  if out.manual then
    out.from = (L"chosen by hand on the Combat page (by your talents: %s)"):format(best and names[best] or (L"not yet"))
  else
    out.from = (L"most of your points (%d) are in the %s tree%s%s"):format(pts[out.tab], out.name,
      #out.keys > 0 and (L", and you have: " .. table.concat(out.keys, ", ")) or "",
      tie and (L" (a tie: the deeper talent decided)") or "")
  end
  return out
end

-- Fields every class's context has besides its numbers: what it can use, which slots an item
-- goes to, the slot order of the reports.
function M.Common(ctx, class)
  ctx.class = class
  ctx.slotGroups = M.CLASSES[class].slots
  -- usableAt: at a given level (the gear report looks a few levels ahead); a class may narrow it
  function ctx.usableAt(itemClass, sub, level) return M.UsableSub(class, itemClass, sub, level) end
  function ctx.usable(itemClass, sub) return ctx.usableAt(itemClass, sub, ctx.level) end
  -- Slots for a Wowhead row (r[7]) or a GearItem's inventory type, and whether it takes both hands.
  function ctx.lootSlots(wowheadSlot) return M.WOWHEAD_SLOTS[wowheadSlot], M.WOWHEAD_TWO_HAND[wowheadSlot] end
  function ctx.invSlots(invType) return M.INV_SLOTS[invType], M.INV_TWO_HAND[invType] end
  return ctx
end

function M.RogueContext(input)
  local level = input.level
  local equipped = input.equipped or {}
  local notes = {}
  local tal = input.talents or {}
  local agi = input.agi or 0
  local critNow = input.crit or 0
  local agiPerCrit = agi / math.max(0.1, critNow - (tal.malice or 0))
  if not (agiPerCrit > 3 and agiPerCrit < 60) then agiPerCrit = 2.2 + (26.8 * (level - 1)) / 59 end
  notes[#notes + 1] = (L"1%% crit ≈ %s agility (worked back from your own stats)."):format(F1(agiPerCrit))

  -- talents (Talent.lua, the numbers of the rank's Wowhead Forever text): energy costs, damage %
  -- (Coup de Grace and Aggression add up on Eviscerate), crit bonus, off-hand, dodge/parry, combo points
  local ssCost = 45 - (tal.efficient or 0)
  local evisCost = 35 - (tal.flawless or 0)
  local evisBonus = 1 + ((tal.coup or 0) + (tal.aggression or 0)) / 100
  local function eq(slot) return equipped[slot] and equipped[slot].stats or M.ZERO end
  local sheet = {
    ap = input.ap or 0, crit = critNow, hit = input.hit or 0,
    mh = eq("MAIN_HAND").weapon, oh = eq("OFF_HAND").weapon,
  }
  for slot, key in pairs({ MAIN_HAND = "mh", OFF_HAND = "oh" }) do
    local w = sheet[key]
    if w and equipped[slot] then w.norm, w.sub = M.NormalizedSpeed(equipped[slot].sub), tonumber(equipped[slot].sub) end
  end

  local params = {
    level = level, agiPerCrit = agiPerCrit,
    whiteMissBase = sheet.oh and 24 or 5, yellowMissBase = 5,
    dodge = math.max(0, 5 - (tal.expertise or 0) - M.EquippedExpertise(equipped)), parry = 0, glance = 0, swingRate = 1,
    expOver = M.ExpOver((tal.expertise or 0) + M.EquippedExpertise(equipped)),
    ssBonus = Round(level / 2), evisDamage = Round(12 * level * evisBonus),
    ssMult = 1 + (tal.aggression or 0) / 100, lethality = tal.lethality or 0,
    dualWield = tal.dualWield or 0, hackSlash = tal.hackSlash or 0,
    cycle = { ssCost = ssCost, evisCost = evisCost, ruthless = (tal.ruthlessness or 0) / 100,
      sealFate = (tal.sealFate or 0) / 100, refund = 5 * (tal.relentless or 0) / 100 * (tal.relentlessEnergy or 0) },
    otherDps = 0, statMult = 1, notes = notes,
  }
  local function Landed() return math.max(0, 1 - math.max(0, params.yellowMissBase - sheet.hit) / 100 - (params.dodge + params.parry) / 100) end
  params.ssPerSec, params.evisPerSec = M.RogueCycle(params, sheet.crit, Landed())

  -- Pull every default towards what the recorded fights show.
  local combat = input.combat
  local function mix(prior, measured, n, half)
    local w = n / (n + half)
    return prior * (1 - w) + measured * w
  end
  if combat and combat.seconds > 0 then
    local secs = combat.seconds
    local wn = combat.white.n
    params.whiteMissBase = mix(params.whiteMissBase, combat.white.miss + sheet.hit, wn, 100)
    params.dodge = mix(params.dodge, combat.white.dodge, wn, 100)
    params.parry = mix(params.parry, combat.white.parry, wn, 100)
    params.glance = mix(params.glance, combat.white.glance, wn, 100)
    params.yellowMissBase = mix(params.yellowMissBase, combat.yellow.miss + sheet.hit, combat.yellow.n, 100)
    local ss, evis
    for _, a in ipairs(combat.abilities) do
      if a.name == "Sinister Strike" and not ss then ss = a end
      if a.name == "Eviscerate" and not evis then evis = a end
    end
    if sheet.mh then
      -- Hack and Slash's extra attacks are white swings in the log too: expected with them
      local whiteLanded = math.max(0, 1 - (combat.white.miss + params.dodge + params.parry) / 100)
      local expected = (1 / sheet.mh.speed) * (1 + ExtraAttack(sheet.mh, params) * whiteLanded)
        + (sheet.oh and (1 / sheet.oh.speed) * (1 + ExtraAttack(sheet.oh, params) * whiteLanded) or 0)
        + (ss and (ss.hit + ss.crit) / secs or 0) * ExtraAttack(sheet.mh, params)
      params.swingRate = mix(1, wn / secs / expected, secs, 120)
    end
    params.ssPerSec = mix(params.ssPerSec, (ss and ss.n or 0) / secs, secs, 120)
    params.evisPerSec = mix(params.evisPerSec, (evis and evis.n or 0) / secs, secs, 120)
    -- WA-004: the rank's own hits (spell ids), when the fights have them
    local rot = WA.Rotation
    local ssId, evisId = M.RankId(rot and rot.SINISTER, level), M.RankId(rot and rot.EVISCERATE, level)
    local ssR, evisR = M.RankHits(ss, ssId) or ss, M.RankHits(evis, evisId) or evis
    M.RankNote(notes, "Sinister Strike", ssR, ssId)
    M.RankNote(notes, "Eviscerate", evisR, evisId)
    if ssR and sheet.mh and ssR.hit + ssR.crit > 0 then
      -- the logged damage already has Aggression and Lethality in it
      local normal = ssR.dmg / (ssR.hit + (2 + params.lethality / 100) * ssR.crit) / params.ssMult
      local weapon = M.InstantWeaponDamage(sheet.mh, sheet.ap)
      params.ssBonus = mix(params.ssBonus, math.max(0, normal - weapon), ssR.hit + ssR.crit, 20)
    end
    if evisR and evisR.hit + evisR.crit > 0 then
      params.evisDamage = mix(params.evisDamage, evisR.dmg / (evisR.hit + 2 * evisR.crit), evisR.hit + evisR.crit, 3)
    end
    local other = 0
    for _, a in ipairs(combat.abilities) do
      if a.name ~= "Melee" and a.name ~= "Sinister Strike" and a.name ~= "Eviscerate" then other = other + a.dmg end
    end
    params.otherDps = mix(0, other / secs, secs, 120)
    local weight = Round((wn / (wn + 100)) * 100)
    notes[#notes + 1] = (L"Calibrated from %d recorded fights (%d s, %d auto-attacks): the measured values now weigh about %d%%, and grow with the sample.")
      :format(combat.fights, Round(secs), Round(wn), weight)
    notes[#notes + 1] = (L"Auto-attack: %s%% base miss, %s%% dodge, %s%% parry, %s%% glancing. Sinister Strike %s/min (+%d bonus), Eviscerate %s/min (%d damage), other sources %s DPS.")
      :format(F1(params.whiteMissBase), F1(params.dodge), F1(params.parry), F1(params.glance), F1(params.ssPerSec * 60),
        Round(params.ssBonus), F1(params.evisPerSec * 60), Round(params.evisDamage), F1(params.otherDps))
  else
    notes[#notes + 1] = L"No recorded fights, so it uses textbook values: 24% dual-wield miss, 5% dodge, hitting from behind, " ..
      L"Eviscerate after 5 Sinister Strikes. Turn on the combat log (/wa log) to calibrate."
  end

  -- the rates above are at the character's own crit; Seal Fate moves them with crit from here
  params.cycle.ref = { M.RogueCycle(params, sheet.crit, Landed()) }
  local unbuffed = M.Dps(sheet, params)
  local buffs = M.ResolveBuffs(level, input.buffs, input.data)
  local bAgi, bStr, bAp, bCrit, pct = 0, 0, 0, 0, 0
  for _, b in ipairs(buffs) do
    if b.selected and b.effect then
      bAgi = bAgi + (b.effect.agi or 0)
      bStr = bStr + (b.effect.str or 0)
      bAp = bAp + (b.effect.ap or 0)
      bCrit = bCrit + (b.effect.crit or 0)
      pct = pct + (b.effect.statPct or 0)
    end
  end
  if pct > 0 then
    bAgi = bAgi + pct * (agi + bAgi)
    bStr = bStr + pct * ((input.str or 0) + bStr)
    params.statMult = 1 + pct
  end
  sheet.ap = sheet.ap + bAgi + bStr + bAp
  sheet.crit = sheet.crit + bCrit + bAgi / agiPerCrit
  local baseline = M.Dps(sheet, params)
  local skills = input.skills
  local equippedIds = {}
  for _, it in pairs(equipped) do if it.id then equippedIds[it.id] = true end end

  local ctx = M.Common({
    level = level, baseline = baseline, unbuffed = unbuffed, buffs = buffs, params = params, sheet = sheet,
    equipped = equipped, equippedIds = equippedIds, combat = combat, slotOrder = input.slotOrder,
  }, "ROGUE")

  -- Best slot for an item and the DPS it adds there; nil when it is not an upgrade.
  function ctx.score(add, slots, twoHand, sub)
    if add.weapon then add.weapon.norm, add.weapon.sub = M.NormalizedSpeed(sub, twoHand), tonumber(sub) end
    local best
    for _, slot in ipairs(slots) do
      local sh = Apply(sheet, eq(slot), add, params)
      if slot == "MAIN_HAND" then sh.mh = add.weapon end
      if slot == "OFF_HAND" then sh.oh = add.weapon end
      local gain = M.Dps(sh, params) - baseline
      if not best or gain > best.gain then best = { slot = slot, gain = gain } end
    end
    if best and best.gain > 0.05 then return best end
    return nil
  end

  function ctx.describe(add, weaponSub)
    local bits = {}
    if add.weapon then
      local w = add.weapon
      bits[#bits + 1] = ("%s %s–%s / %s"):format(WEAPON_NAMES[weaponSub or -1] or "Weapon", w.min, w.max, F1(w.speed))
    end
    if add.agi ~= 0 then bits[#bits + 1] = ("+%s agi"):format(add.agi) end
    if add.str ~= 0 then bits[#bits + 1] = ("+%s str"):format(add.str) end
    if add.ap ~= 0 then bits[#bits + 1] = ("+%s AP"):format(add.ap) end
    if add.crit ~= 0 then bits[#bits + 1] = ("+%s%% crit"):format(add.crit) end
    if add.hit ~= 0 then bits[#bits + 1] = ("+%s%% hit"):format(add.hit) end
    if (add.exp or 0) ~= 0 then bits[#bits + 1] = ("-%s%% dodge/parry"):format(add.exp) end
    return table.concat(bits, ", ")
  end

  function ctx.buffGain(e)
    local dAgi = (e.agi or 0) * params.statMult
    local dStr = (e.str or 0) * params.statMult
    local sh = { ap = sheet.ap + dAgi + dStr + (e.ap or 0), crit = sheet.crit + (e.crit or 0) + dAgi / agiPerCrit,
      hit = sheet.hit, mh = sheet.mh, oh = sheet.oh }
    return M.Dps(sh, params) - baseline
  end

  function ctx.weaponWarning(itemClass, sub)
    if itemClass ~= 2 or not skills or not next(skills) then return nil end
    local line = WEAPON_SKILLS[sub]
    local s = skills[line]
    if not s then return (L"%s is not trained"):format(tostring(line)) end
    if s.rank < s.max - 15 then return ("%s skill %d/%d"):format(line, s.rank, s.max) end
    return nil
  end

  return ctx
end

---------------------------------------------------------------------------
-- dungeon upgrades (gearReport)
---------------------------------------------------------------------------
local SLOT_ORDER = { "MAIN_HAND", "OFF_HAND", "HEAD", "NECK", "SHOULDER", "BACK", "CHEST", "WRIST", "HANDS", "WAIST", "LEGS", "FEET", "FINGER", "TRINKET" }
M.SLOT_ORDER = SLOT_ORDER
-- every slot group a filter can name: the ranged slot too (hunters, and the wands of casters)
M.FILTER_SLOTS = { "RANGED", unpack(SLOT_ORDER) }
local function Group(s) return (s:gsub("_[12]$", "")) end
M.Group = Group

-- opts: fit ("entry" | "middle" | "top": when a dungeon counts, M.DungeonReady), dungeon (false:
-- no dungeon drops), source ("all" | "dungeon" | "quest": quest rewards of the dungeons need opts.side), zone (only this dungeon), slot (only this slot group, e.g. "HEAD").
function M.GearReport(ctx, lookahead, D, opts)
  lookahead = lookahead or 3
  D = D or WowAssistantData or {}
  opts = opts or {}
  local fit = opts.fit or "middle"
  local level, baseline = ctx.level, ctx.baseline
  -- an item counts from the level it can be worn at and its dungeon is meant for: a level 36
  -- character gets nothing from Uldaman (42–52), those go under "later"
  local rows, from = {}, {}
  for _, r in ipairs(D.loot or {}) do
    local src = opts.source or "all"
    local wanted = (r[12] == "dungeon" and opts.dungeon ~= false and (src == "all" or src == "dungeon"))
      or (r[12] == "quest" and (src == "all" or src == "quest") and (r[13] == 0 or r[13] == (opts.side or 0)) and (r[14] or 0) <= level)
    if wanted and D.dungeons[r[2]] and M.ClassAllowed(ctx.class, r[26]) then
      local f = math.max(r[6] or 0, M.DungeonReady(D, r[2], fit) or 0)
      if f <= level + lookahead then
        rows[#rows + 1] = r
        from[r] = f
      end
    end
  end
  local upgrades = {}
  for _, r in ipairs(rows) do
    local id, cls, sub = r[1], r[8], r[9]
    local dLevel, fromDrops = M.DungeonReady(D, r[2], fit)
    local standing, lo, hi = M.DungeonStanding(D, r[2], level)
    -- mail is checked a few levels ahead: a hunter's mail shows under "later" from 37
    local ok = not ctx.equippedIds[id] and ctx.usableAt(cls, sub, level + lookahead)
    local slots, twoHand
    if ok then slots, twoHand = ctx.lootSlots(r[7]) end
    local add = slots and M.LootStats(r)
    if add and cls == 2 and not add.weapon then add = nil end
    local best = add and ctx.score(add, slots, twoHand, sub)
    if best then
      local eq = ctx.equipped[best.slot]
      upgrades[#upgrades + 1] = {
        itemId = id, name = r[3], quality = r[4], itemLevel = r[5], reqLevel = r[6], slot = best.slot,
        replaces = eq and eq.name or nil, boss = r[10], dropPct = r[11], dungeon = D.dungeons[r[2]][1], zoneId = r[2],
        gain = best.gain, gainPct = best.gain / baseline * 100, fromLevel = from[r],
        dungeonLevel = dLevel, dungeonLevelFromDrops = fromDrops or nil, tooHard = (dLevel or 0) > level or nil,
        standing = standing, rangeLo = lo, rangeHi = hi,
        usableNow = from[r] <= level and ctx.usableAt(cls, sub, level),
        detail = ctx.describe(add, sub), warning = ctx.weaponWarning(cls, sub),
        untrained = ctx.weaponUntrained and ctx.weaponUntrained(cls, sub) or nil,
        itemClass = cls, sub = sub, ilvl = r[5], atLevel = from[r], quest = r[12] == "quest" or nil,
      }
    end
  end
  -- the armor type first: lighter armor only when clearly stronger
  M.ArmorFilter(ctx, { upgrades })
  Stable(upgrades, function(a, b) return a.gain > b.gain end)

  -- the dungeons that have something for you now (for a filter to pick from), then the one asked for
  local zones, zoneSeen = {}, {}
  for _, u in ipairs(upgrades) do
    if u.usableNow and not zoneSeen[u.zoneId] then
      zoneSeen[u.zoneId] = true
      zones[#zones + 1] = { id = u.zoneId, name = u.dungeon }
    end
  end
  table.sort(zones, function(a, b) return a.name < b.name end)
  if opts.zone or opts.slot then
    local kept = {}
    for _, u in ipairs(upgrades) do
      if (not opts.zone or u.zoneId == opts.zone) and (not opts.slot or Group(u.slot) == opts.slot) then kept[#kept + 1] = u end
    end
    upgrades = kept
  end

  local usable = {}
  for _, u in ipairs(upgrades) do if u.usableNow then usable[#usable + 1] = u end end

  -- Per dungeon: the best usable upgrade for each slot, summed.
  local byDungeon, order = {}, {}
  for _, u in ipairs(usable) do
    local slots = byDungeon[u.zoneId]
    if not slots then
      slots = { list = {}, seen = {} }
      byDungeon[u.zoneId] = slots
      order[#order + 1] = u.zoneId
    end
    if not slots.seen[u.slot] then
      slots.seen[u.slot] = true
      slots.list[#slots.list + 1] = u
    end
  end
  local dungeons = {}
  for _, zoneId in ipairs(order) do
    local ups = Stable(byDungeon[zoneId].list, function(a, b) return a.gain > b.gain end)
    local gain, perRun, known = 0, 0, 0
    for _, u in ipairs(ups) do
      gain = gain + u.gain
      if u.dropPct then known = known + 1 perRun = perRun + u.gain * (u.dropPct / 100) end
    end
    local d = D.dungeons[zoneId]
    local dLevel = M.DungeonLevel(D, zoneId)
    dungeons[#dungeons + 1] = {
      zoneId = zoneId, name = d[1], levels = (d[2] and d[2] > 0) and (d[2] .. "–" .. d[3]) or (dLevel and ("~" .. dLevel)) or "?",
      standing = (M.DungeonStanding(D, zoneId, level)), rangeLo = d[2], rangeHi = d[3],
      gain = gain, perRun = known > 0 and perRun or nil, gainPct = gain / baseline * 100, upgrades = ups,
    }
  end
  Stable(dungeons, function(a, b) return (a.perRun or a.gain * 0.15) > (b.perRun or b.gain * 0.15) end)

  local bySlot = {}
  for _, slot in ipairs(ctx.slotGroups or SLOT_ORDER) do
    local best = {}
    for _, u in ipairs(usable) do
      if Group(u.slot) == slot and #best < 3 then best[#best + 1] = u end
    end
    if #best > 0 then
      local cur = {}
      for _, s in ipairs(ctx.slotOrder or {}) do
        if Group(s) == slot and ctx.equipped[s] then cur[#cur + 1] = ctx.equipped[s].name end
      end
      bySlot[#bySlot + 1] = { slot = slot, current = #cur > 0 and table.concat(cur, " + ") or nil, best = best }
    end
  end
  local later = {}
  for _, u in ipairs(upgrades) do
    if not u.usableNow and #later < 10 then later[#later + 1] = u end
  end
  return {
    baseline = baseline, measuredDps = ctx.combat and ctx.combat.dps or nil, unbuffed = ctx.unbuffed,
    buffs = ctx.buffs, params = ctx.params, sheet = ctx.sheet, dungeons = dungeons, bySlot = bySlot, later = later,
    zones = zones, slots = ctx.slotGroups or SLOT_ORDER,
  }
end

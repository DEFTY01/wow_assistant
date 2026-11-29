-- What you put on your gear yourself, besides the enchanter's enchants: a sharpening stone or a
-- weightstone, a wizard or mana oil, a poison or a warlock's stone, an armor kit, a scope, the
-- counterweight, a shield spike. The items and what they give come from Boosts.lua
-- (scripts/build-boosts.mjs: WoWSims Forever's database and the items' Wowhead Forever pages).
--
-- Which weapon takes which: the masks the sim checks (WoWSims Forever sim/core/consumes_imbues.go
-- TakesItem: the weapon subclass and the inventory type). A sharpening stone fits axes, swords,
-- polearms and daggers, a weightstone maces, staves and fist weapons, an oil any melee weapon. A
-- scope and the counterweight name their weapons in their text ("to a bow or gun", "to a two-handed
-- sword, mace, axe or polearm"); a kit its slots ("chest, legs, hands or feet") and the item level
-- of its target ("Only usable on items level 35 and above").
--
-- How one is valued, as the enchants are (Enchant.lua): a damage dealer with a damage model gets
-- the DPS it adds (ctx.score with the slot's item plus the boost), anyone else the WoWSims stat
-- weights of the spec (E.Profile, E.Weighted). A crit, hit or haste percent counts where it works:
-- a melee one for melee, a spell one for casters and healers, a ranged one on a hunter's bow.
-- Procs (poisons, Shadow Oil), effects against one creature type (Consecrated Sharpening Stone)
-- and effects without a number (the weapon chain) are listed, not valued.
local _, WA = ...
local L = WA.L
local B = {}
WA.Boost = B

-- the game's inventory type numbers (the sim's invTypeBit reads the same: INVTYPE_WEAPON 13 ...)
B.INVTYPE = { INVTYPE_WEAPON = 13, INVTYPE_SHIELD = 14, INVTYPE_RANGED = 15, INVTYPE_2HWEAPON = 17,
  INVTYPE_WEAPONMAINHAND = 21, INVTYPE_WEAPONOFFHAND = 22, INVTYPE_HOLDABLE = 23, INVTYPE_THROWN = 25, INVTYPE_RANGEDRIGHT = 26 }
-- the kits' slots, as their text names them
B.KIT_SLOTS = { CHEST = true, LEGS = true, HANDS = true, FEET = true }
-- bows, guns, thrown, crossbows, wands: no stone or oil
local RANGED_SUB = { [2] = true, [3] = true, [16] = true, [18] = true, [19] = true }
-- the order on the page
B.GROUPS = { "temp", "imbue", "weapon", "shield", "scope", "kit" }
B.GROUP_HU = WA.LR { temp = "Stone or oil", imbue = "Poison or imbue", weapon = "Weapon attachment", shield = "Shield spike",
  scope = "Scope", kit = "Armor kit" }

local function Bit(mask, n)
  if not n or n < 0 then return false end
  return math.floor(mask / 2 ^ n) % 2 == 1
end

local list
-- rows of Boosts.lua -> records (once)
function B.List()
  local src = _G.WowAssistantBoosts
  if list and list.src == src then return list end
  list = { src = src }
  for _, r in ipairs(src or {}) do
    local classes, subs = {}, {}
    for _, c in ipairs(r[10] or {}) do classes[c] = true end
    for _, s in ipairs(r[22] or {}) do subs[s] = true end
    list[#list + 1] = { id = r[1], kind = r[2], name = r[3], icon = r[4], quality = r[5], reqlevel = r[6], effect = r[7],
      wsub = r[8], winv = r[9], classes = classes, anyClass = next(classes) == nil, stats = r[11] or {}, dmg = r[12] or 0,
      minIlvl = r[13] or 0, skill = r[14] or 0, proc = r[15], vs = r[16], use = r[17], text = r[18] or "",
      enchantType = r[19] or 0, made = r[20] or 0, ilvl = r[21] or 0, subs = subs }
  end
  return list
end

-- Does this boost go on the item in this slot? item: { classID, sub, equipLoc }; ilvl: the item's level.
-- -> fits, unsure (a kit on an item whose level is not known)
function B.Takes(b, slot, item, ilvl)
  if not item then return false end
  local weaponSlot = slot == "MAIN_HAND" or slot == "OFF_HAND"
  local melee = item.classID == 2 and not RANGED_SUB[item.sub or -1]
  if b.kind == "temp" or b.kind == "imbue" then
    if not weaponSlot or not melee then return false end
    if b.wsub > 0 and not Bit(b.wsub, item.sub) then return false end
    if b.winv > 0 and not Bit(b.winv, B.INVTYPE[item.equipLoc or ""]) then return false end
    return true
  elseif b.kind == "scope" then
    return slot == "RANGED" and item.classID == 2 and b.subs[item.sub or -1] == true
  elseif b.kind == "weapon" then
    if not weaponSlot or not melee then return false end
    if b.enchantType == 1 then return item.equipLoc == "INVTYPE_2HWEAPON" and b.subs[item.sub or -1] == true end
    return true
  elseif b.kind == "shield" then
    return slot == "OFF_HAND" and item.classID == 4 and item.sub == 6
  elseif b.kind == "kit" then
    if not B.KIT_SLOTS[slot] then return false end
    if b.minIlvl > 0 and not ilvl then return true, true end
    return (ilvl or 0) >= b.minIlvl
  end
  return false
end

-- Can you use it: your class, your level; a class's own item with no level on it (a warlock's
-- Firestone) once you know the spell that makes it. known(spellId) -> bool or nil (no API).
function B.Usable(b, class, level, known)
  if not b.anyClass and not b.classes[class or ""] then return false end
  if b.reqlevel == 0 and not b.anyClass and b.made > 0 then
    local k = known and known(b.made)
    if k ~= nil then return k end
    return b.ilvl <= (level or 0)
  end
  return b.reqlevel <= (level or 0)
end

-- Where a percent works: "melee", "spell" or "ranged".
function B.Kind(class, role, tab, slot)
  if slot == "RANGED" then return "ranged" end
  if role == "healer" then return "spell" end
  if class == "MAGE" or class == "WARLOCK" or class == "PRIEST" then return "spell" end
  if (class == "SHAMAN" or class == "DRUID") and tab == 1 then return "spell" end
  return "melee"
end

-- The boost's stats for you: crit_melee, crit_spell ... become crit where they work, else dropped.
function B.Effective(stats, kind)
  local out = {}
  for k, v in pairs(stats) do
    local base, where = k:match("^(%a+)_(%a+)$")
    if where == "melee" or where == "spell" or where == "ranged" then
      if where == kind then out[base] = (out[base] or 0) + v end
    else
      out[k] = (out[k] or 0) + v
    end
  end
  return out
end

-- the school a class's damage model counts as its spell damage (Enchant.lua's)
local SCHOOL = { WARLOCK = "shadow", SHAMAN = "nature", DRUID = "nature" }

-- The value of a boost on an item: number (DPS or EP), how; nil when nothing values it.
local function Value(b, slot, it, input, ctx, profile, useModel, kind)
  local st = B.Effective(b.stats, kind)
  local dmg = b.dmg or 0
  local w = it.stats and it.stats.weapon
  if useModel then
    local M = WA.Model
    local add, any = {}, false
    for k, v in pairs(it.stats or M.ZERO) do add[k] = v end
    for k in pairs(M.ZERO) do
      if (st[k] or 0) ~= 0 then any = true end
      add[k] = (add[k] or 0) + (st[k] or 0)
    end
    local sname = SCHOOL[input.class] or (ctx.params and ctx.params.school)
    local school = sname and st["sp_" .. sname]
    if school then add.sp, any = (add.sp or 0) + school, true end
    if w and dmg ~= 0 then add.weapon, any = { min = w.min + dmg, max = w.max + dmg, speed = w.speed }, true
    elseif w then add.weapon = { min = w.min, max = w.max, speed = w.speed } end
    if not any then return nil end
    local s = ctx.score(add, { slot }, it.item.equipLoc == "INVTYPE_2HWEAPON", it.item.sub)
    return s and s.gain or 0, L"the damage model: your item + this"
  elseif profile then
    local all = {}
    for k, v in pairs(st) do all[k] = v end
    -- flat damage on a melee weapon is its DPS in the weights; the bow's is not in them
    if dmg ~= 0 and slot ~= "RANGED" then all.dmg = dmg end
    local v, how = WA.Enchant.Weighted(all, profile.w, w and w.speed)
    if v == 0 then return nil end
    return v, how
  end
  return nil
end

-- The family of a rank ("Instant Poison IV" -> "Instant Poison"), to list each family's best once.
local function Family(name)
  return (name:gsub(" [IVX]+$", ""))
end

-- input: { class, level, tab, form, override, equipped (slot -> { name, ilvl, stats, item, enchant }), slotOrder,
--   ctx, book, known (spellId -> bool), weaponEnchant = { MAIN_HAND = { id, ms }, OFF_HAND = ... } }
-- -> { role, reason, profile, borrowed, unit, useModel, missing, rows = { { slot, group, current, now, best = { ... },
--      listed = { ... }, replaces } }, have = { melee, sharp, blunt, imbue, replaces } }
function B.Report(input)
  local E = WA.Enchant
  local role, reason = E.Role(input.class, input.tab, input.form, input.override)
  local ctx = input.ctx
  local useModel = role == "dps" and ctx ~= nil
  local profile, borrowed = E.Profile(input.class, input.tab, role, useModel)
  local out = { role = role, reason = reason, profile = profile, borrowed = borrowed, unit = useModel and "DPS" or "EP",
    useModel = useModel, rows = {}, missing = _G.WowAssistantBoosts == nil, have = {} }
  local all = B.List()
  local byEffect = {}
  for _, b in ipairs(all) do if b.effect > 0 then byEffect[b.kind .. b.effect] = b end end
  for _, slot in ipairs(input.slotOrder or {}) do
    local it = input.equipped[slot]
    if it and it.item then
      local kind = B.Kind(input.class, role, input.tab, slot)
      local groups = {}
      for _, b in ipairs(all) do
        local fits, unsure = B.Takes(b, slot, it.item, it.ilvl)
        if fits and B.Usable(b, input.class, input.level, input.known) then
          local g = groups[b.kind]
          if not g then g = { best = {}, listed = {} } groups[b.kind] = g end
          local value, how
          if not b.proc and not b.vs then value, how = Value(b, slot, it, input, ctx, profile, useModel, kind) end
          local u = input.book and input.book.unit(b.id)
          local row = { b = b, value = value, how = how, cost = u and u.price, source = u and u.source, unsure = unsure }
          if value and value > 0.005 then g.best[#g.best + 1] = row
          else
            -- one per family: the best rank you can use
            local fam = Family(b.name)
            local prev
            for i, x in ipairs(g.listed) do if Family(x.b.name) == fam then prev = i end end
            if not prev then g.listed[#g.listed + 1] = row
            elseif g.listed[prev].b.reqlevel <= b.reqlevel then g.listed[prev] = row end
          end
        end
      end
      for _, group in ipairs(B.GROUPS) do
        local g = groups[group]
        if g then
          table.sort(g.best, function(a, b)
            if math.abs(a.value - b.value) > 1e-6 then return a.value > b.value end
            return (a.cost or math.huge) < (b.cost or math.huge)
          end)
          for i = #g.best, 4, -1 do g.best[i] = nil end
          table.sort(g.listed, function(a, b)
            if a.b.reqlevel ~= b.b.reqlevel then return a.b.reqlevel > b.b.reqlevel end
            return a.b.ilvl > b.b.ilvl
          end)
          -- what is on it now: the temporary enchant the game reports, or the item's enchant
          local now, replaces
          if group == "temp" or group == "imbue" then
            local we = input.weaponEnchant and input.weaponEnchant[slot]
            local on = we and (byEffect[group .. tostring(we.id)])
            if on then now = { b = on, ms = we.ms }
            elseif we and group == "temp" and not byEffect["imbue" .. tostring(we.id)] then now = { id = we.id, ms = we.ms } end
          elseif it.enchant then
            local on = byEffect[group .. tostring(it.enchant)]
            if on then now = { b = on } else replaces = it.enchant end
          end
          if #g.best > 0 or #g.listed > 0 then
            -- nothing valued and not the class's own (a weapon chain; spikes for a non-tank): on the details only
            local minor = #g.best == 0 and (group == "weapon" or (group == "shield" and role ~= "tank"))
            out.rows[#out.rows + 1] = { slot = slot, group = group, current = it.name, now = now, best = g.best, listed = g.listed,
              replaces = replaces, minor = minor }
            if replaces and #g.best > 0 then out.have.replaces = true end
            if group == "imbue" then out.have.imbue = true end
          end
        end
      end
      if (slot == "MAIN_HAND" or slot == "OFF_HAND") and it.item.classID == 2 and not RANGED_SUB[it.item.sub or -1] then
        out.have.melee = true
        local s = it.item.sub
        if Bit(33219, s) then out.have.sharp = true end
        if Bit(9264, s) then out.have.blunt = true end
      end
    end
  end
  -- the weapons first, then the armor; the groups in their order
  local SLOT_RANK = { MAIN_HAND = 1, OFF_HAND = 2, RANGED = 3, CHEST = 4, LEGS = 5, HANDS = 6, FEET = 7 }
  local GROUP_RANK = {}
  for i, g in ipairs(B.GROUPS) do GROUP_RANK[g] = i end
  for i, row in ipairs(out.rows) do row.n = i end
  table.sort(out.rows, function(a, b)
    local sa, sb = SLOT_RANK[a.slot] or 9, SLOT_RANK[b.slot] or 9
    if sa ~= sb then return sa < sb end
    if a.group ~= b.group then return GROUP_RANK[a.group] < GROUP_RANK[b.group] end
    return a.n < b.n
  end)
  return out
end

-- Pro tips for what you wear, each with where it comes from.
function B.Tips(r, level)
  local tips = {}
  local h = r.have or {}
  if h.melee then
    tips[#tips + 1] = { level = "info", title = L"Sharp or blunt",
      text = L"A sharpening stone fits axes, swords, polearms and daggers; a weightstone maces, staves and fist weapons. The list only offers the one your weapon takes (WoWSims Forever consumes_imbues.go, the stones' weapon masks)." }
  end
  if h.imbue then
    tips[#tips + 1] = { level = "good", title = L"Both at once",
      text = L"A stone or oil and a poison, firestone, spellstone or imbue scroll go on the same weapon together: the sim keeps a hand's imbue and its weapon imbue apart (WoWSims Forever consumes_imbues.go)." }
  end
  if h.replaces then
    tips[#tips + 1] = { level = "warn", title = L"One enchant per item",
      text = L"A kit, a scope, the counterweight and a shield spike take the item's enchant place (an item holds one enchant: WoWSims Forever proto ItemSpec). Rows marked \"replaces\" would remove an enchant: compare first." }
  end
  if h.melee and (level or 0) >= 50 then
    tips[#tips + 1] = { level = "info", title = L"Elemental Sharpening Stone",
      text = L"2% crit on any melee weapon, blunt ones too (its weapon mask). The table above values it against the flat damage stones on your weapon." }
  end
  return tips
end

-- What it gives, in words: "+8 weapon damage", "+36 spell damage, +36 healing, +1% crit (spells)".
local WHERE_HU = WA.LR { melee = "melee", spell = "spells", ranged = "ranged" }
function B.Describe(b)
  local plain, bits = {}, {}
  for k, v in pairs(b.stats or {}) do
    local base, where = k:match("^(%a+)_(%a+)$")
    if where == "melee" or where == "spell" or where == "ranged" then
      local label = base == "crit" and "% crit" or base == "hit" and "% hit" or base == "haste" and L"% haste" or base
      bits[#bits + 1] = ("+%s%s (%s)"):format(v, label, WHERE_HU[where])
    else
      plain[k] = v
    end
  end
  if (b.dmg or 0) ~= 0 then plain.dmg = b.dmg end
  local s = WA.Enchant.Describe(plain)
  table.sort(bits)
  if #bits > 0 then s = (s ~= "" and (s .. ", ") or "") .. table.concat(bits, ", ") end
  return s
end

// Waystone: the gear that does not come from a dungeon boss (quest rewards, vendors, reputation
// vendors, world drops and rare NPCs) for the Plan and Gear pages, read from the item data of the
// WoW Forever addon GearQuest Forever that is installed in the game folder. Only facts are taken
// (which item, from where, who, what level, which stats): no code and no text of that addon.
//
//   node scripts/build-extra-loot.mjs [path to the game's Interface/AddOns folder]
//
// Writes addon/WowAssistant/ExtraLoot.lua (generated, not kept in git, see .gitignore).
// A row has the 27 fields of GameData.lua's loot rows, then: zone name, an empty text (kept free), and
// "Faction – standing" for a reputation vendor. The source field is quest | vendor | rep | world | rare.

import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const addons = process.argv[2] ?? "F:/World of Warcraft/_forever_/Interface/AddOns";
const out = join(root, "addon", "WowAssistant", "ExtraLoot.lua");

// ---- a small reader for the Lua table literals of the generated data files
function parseValue(s, i) {
  while (/\s/.test(s[i])) i++;
  const c = s[i];
  if (c === '"') {
    let v = "";
    i++;
    while (s[i] !== '"') {
      if (s[i] === "\\") {
        i++;
        v += s[i] === "n" ? "\n" : s[i] === "t" ? "\t" : s[i];
      } else v += s[i];
      i++;
    }
    return [v, i + 1];
  }
  if (c === "{") {
    i++;
    const obj = {};
    const arr = [];
    for (;;) {
      while (/[\s,;]/.test(s[i])) i++;
      if (s[i] === "}") return [Object.keys(obj).length ? obj : arr, i + 1];
      const m = /^([A-Za-z_][A-Za-z0-9_]*)\s*=|^\[(\d+)\]\s*=/.exec(s.slice(i, i + 80));
      if (m) {
        i += m[0].length;
        let v;
        [v, i] = parseValue(s, i);
        obj[m[1] ?? m[2]] = v;
      } else {
        let v;
        [v, i] = parseValue(s, i);
        arr.push(v);
      }
    }
  }
  const m = /^(-?[0-9.]+(?:e[+-]?\d+)?|true|false|nil)/.exec(s.slice(i, i + 40));
  if (!m) throw new Error("cannot read near: " + s.slice(i, i + 40));
  const t = m[1];
  return [t === "true" ? true : t === "false" ? false : t === "nil" ? null : Number(t), i + t.length];
}

// the lines of a text of the form [id]={...}, [id]="..." or [id] = "..."
function readRows(text, into = {}) {
  for (const line of text.split(/\r?\n/)) {
    const m = /^\s*\[(\d+)\]\s*=\s*/.exec(line);
    if (!m) continue;
    try {
      into[m[1]] = parseValue(line, m[0].length)[0];
    } catch {
      /* a line that is not a plain row */
    }
  }
  return into;
}

const gq = join(addons, "GearQuestForever");
if (!existsSync(gq)) throw new Error("GearQuest Forever is not in " + addons);
const classDirs = readdirSync(addons).filter((d) => /^GearQuestForever_[A-Z]+$/.test(d));

const facts = {};
const tips = {};
for (const d of classDirs) {
  for (const f of readdirSync(join(addons, d))) {
    const text = readFileSync(join(addons, d, f), "utf8");
    if (/^Data\..*\.generated\.lua$/.test(f)) {
      // only the fact tables ("...Facts = {"), not the pick lists
      const block = /Facts = \{\r?\n([\s\S]*?)\r?\n\}\r?\n/g;
      let b;
      while ((b = block.exec(text))) readRows(b[1], facts);
    }
    if (f === "AuditTips.lua") readRows(text, tips);
  }
}
const stats = readRows(readFileSync(join(addons, "GearQuestForever_ItemStats", "Data.ItemStats.generated.lua"), "utf8"));
const side = (file) => {
  const p = join(gq, "_generated", file);
  const m = {};
  if (!existsSync(p)) return m;
  for (const line of readFileSync(p, "utf8").split(/\r?\n/)) {
    const x = /^\s*\[(\d+)\]\s*=\s*"(Alliance|Horde)"/.exec(line);
    if (x) m[x[1]] = x[2] === "Alliance" ? 1 : 2;
  }
  return m;
};
const questSide = side("Data.QuestFaction.generated.lua");
const vendorSide = side("Data.VendorSide.generated.lua");
const dropSide = side("Data.DropFaction.generated.lua");

// ---- the tooltip's slot and type lines -> the game's inventory slot, item class and subclass
const SLOTS = {
  Head: 1, Neck: 2, Shoulder: 3, Chest: 5, Waist: 6, Legs: 7, Feet: 8, Wrist: 9, Hands: 10, Finger: 11, Trinket: 12,
  "One-Hand": 13, Back: 16, "Two-Hand": 17, "Main Hand": 21, "Off Hand": 22, "Held In Off-hand": 23, Ranged: 15, Thrown: 25, Shield: 14,
};
const WEAPON = {
  Axe: 0, Sword: 7, Mace: 4, Dagger: 15, Staff: 10, Polearm: 6, "Fist Weapon": 13, Bow: 2, Gun: 3, Crossbow: 18, Wand: 19, Thrown: 16,
};
const ARMOR = { Cloth: 1, Leather: 2, Mail: 3, Plate: 4, Shield: 6 };
// two-hand axes, swords and maces have their own subclass
const TWO = { Axe: 1, Sword: 8, Mace: 5 };

function shape(tip) {
  const lines = tip.split("\n");
  let slotName;
  let kind;
  for (let i = 0; i < lines.length; i++) {
    if (SLOTS[lines[i]] != null && slotName == null) {
      slotName = lines[i];
      kind = lines[i + 1];
    }
  }
  if (!slotName) return null;
  let slot = SLOTS[slotName];
  if (slotName === "Chest" && lines.includes("Robe")) slot = 20;
  if (WEAPON[kind] != null && ["One-Hand", "Two-Hand", "Main Hand", "Off Hand", "Ranged", "Thrown"].includes(slotName)) {
    const sub = slotName === "Two-Hand" && TWO[kind] != null ? TWO[kind] : WEAPON[kind];
    return { slot, cls: 2, sub };
  }
  if (slotName === "Shield") return { slot: 14, cls: 4, sub: 6 };
  if (ARMOR[kind] != null) return { slot, cls: 4, sub: ARMOR[kind] };
  if (["Neck", "Finger", "Trinket", "Back", "Held In Off-hand"].includes(slotName)) return { slot, cls: 4, sub: 0 };
  return null;
}

const SOURCE = { quest_reward: "quest", vendor: "vendor", world_drop: "world", rare_npc: "rare" };
const q = (s) => '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"';
const n = (v) => (v == null ? "nil" : String(v));
const num = (v) => Math.round((Number(v) || 0) * 100) / 100;
const gameData = readFileSync(join(root, "addon", "WowAssistant", "GameData.lua"), "utf8");
const have = new Set([...gameData.matchAll(/^\s*\{ (\d+), /gm)].map((m) => m[1]));

const rows = [];
const counts = {};
let noShape = 0;
for (const [id, f] of Object.entries(facts)) {
  let source = SOURCE[f.sourceType];
  if (!source || have.has(id)) continue;
  if (source === "vendor" && f.reqRep && f.reqRep.length) source = "rep";
  const shp = tips[id] ? shape(tips[id]) : null;
  const st = stats[id];
  if (!shp || !st) {
    noShape++;
    continue;
  }
  const who = f.npc ?? f.questName ?? null;
  // the tooltip's "Classes: Priest, Mage" line (items only some classes may use) and, where the item
  // data has no level, its "Requires Level N" line
  const cm = /^Classes: (.+)$/m.exec(tips[id] ?? "");
  const classes = cm ? cm[1].split(",").map((c) => c.trim().toUpperCase()).join(",") : "";
  const lm = /^Requires Level (\d+)/m.exec(tips[id] ?? "");
  const reqLevel = f.reqLevel || (lm ? Number(lm[1]) : 0);
  if (!reqLevel) {
    // no level anywhere: it would be offered at every level, so it is left out
    noShape++;
    continue;
  }
  const sideNo = source === "quest" ? questSide[id] : source === "vendor" || source === "rep" ? vendorSide[id] : dropSide[id];
  const rep = source === "rep" ? f.reqRep.map((r) => `${r[0]} – ${r[1]}`).join(", ") : null;
  const weapon = st.dps > 0 && st.spd > 0 ? Math.round(st.dps * st.spd * 10) / 10 : null;
  rows.push(
    `    { ${id}, 0, ${q(f.name)}, ${n(f.quality)}, ${n(f.ilvl)}, ${reqLevel}, ${shp.slot}, ${shp.cls}, ${shp.sub}, ${who ? q(who) : "nil"}, nil, ${q(source)}, ` +
      `${sideNo ?? 0}, nil, ${num(st.agi)}, ${num(st.str)}, ${num(st.ap)}, ${num(st.crit)}, ${num(st.hit)}, ${n(weapon)}, ${n(weapon)}, ${n(weapon ? st.spd : null)}, ${num(st.rap)}, ` +
      `${num(st.int)}, ${num(st.damageDone || st.sp)}, ${q(classes)}, ${num(st.expertise)}, ${q(f.zone ?? "")}, "", ${rep ? q(rep) : "nil"}, ${num(st.sta)}, ${num(st.armor)}, ${num(st.defense)}, ${num(st.dodge)} },`,
  );
  counts[source] = (counts[source] ?? 0) + 1;
}

writeFileSync(
  out,
  [
    `-- Generated by scripts/build-extra-loot.mjs on ${new Date().toISOString().slice(0, 10)}. Do not edit.`,
    "-- { item, 0, name, quality, item level, required level, slot, class, subclass, who (NPC or quest), nil,",
    "--   source (quest | vendor | rep | world | rare), side, nil, agi, str, ap, crit, hit, weapon min, max, speed,",
    "--   ranged AP, intellect, spell power, classes, expertise, zone name, \"\" (no text of the other addon is kept), reputation, stamina, armor, defense, dodge % }",
    "WowAssistantData = WowAssistantData or {}",
    "WowAssistantData.extra = {",
    ...rows,
    "}",
    "",
  ].join("\n"),
);
console.log(`${out}: ${rows.length} rows`, counts, `(${noShape} skipped without slot or stats)`);

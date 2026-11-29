// Builds addon/WowAssistant/Boosts.lua: the items you put on your gear yourself, apart from the
// enchanter's enchants (those are Enchants.lua): sharpening stones, weightstones, wizard and mana
// oils, poisons, firestones and spellstones, the mage's imbue scrolls, armor kits, scopes, the
// counterweight and the shield spikes.
//
// Sources, both pinned or cached so a build is repeatable:
//   * WoWSims Forever's database (assets/database/db.json at the commit below): which weapons each
//     temporary enchant takes (the weapon subclass and inventory type masks the sim checks in
//     sim/core/consumes_imbues.go TakesItem), what it gives (stats, flat weapon damage, percents),
//     the classes it is for, and for the permanent ones (kits, scopes) their effect id and stats;
//   * each item's Wowhead Forever page (item=ID&xml): the level it needs, its quality and icon, its
//     "Use:" text (Elemental Sharpening Stone's 2% crit is only stated there), the item level a kit
//     needs on its target ("Only usable on items level 35 and above") and the profession that makes it.
// Both are saved under data/ (data/wowsims/db.json, data/boost-items.json). They and the output are
// generated game data and stay out of the repo.
//
//   node scripts/build-boosts.mjs [--install]
import { readFileSync, writeFileSync, existsSync, mkdirSync, copyFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const addonDir = join(root, "addon", "WowAssistant");
const SIM_COMMIT = "d514485543fafaeb37af2e985fd3e14a64054199";
const dbFile = join(root, "data", "wowsims", "db.json");
const cacheFile = join(root, "data", "boost-items.json");
const out = join(addonDir, "Boosts.lua");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

if (!existsSync(dbFile)) {
  const url = `https://raw.githubusercontent.com/wowsims/forever/${SIM_COMMIT}/assets/database/db.json`;
  const res = await fetch(url);
  if (!res.ok) { console.error(`${url}: HTTP ${res.status}`); process.exit(1); }
  mkdirSync(dirname(dbFile), { recursive: true });
  writeFileSync(dbFile, await res.text());
  console.log(`saved ${dbFile}`);
}
const db = JSON.parse(readFileSync(dbFile, "utf8"));

// WoWSims Forever proto/common.proto: enum Stat and enum PseudoStat -> the addon's stat keys
// (Enchant.lua: crit / hit / haste / dodge / block in percent, defense in points).
const STAT = {
  0: ["str", 1], 1: ["agi", 1], 2: ["sta", 1], 3: ["int", 1], 4: ["heal", 1], 5: ["sp", 1], 6: ["sp_arcane", 1],
  7: ["sp_fire", 1], 8: ["sp_frost", 1], 9: ["sp_holy", 1], 10: ["sp_nature", 1], 11: ["sp_shadow", 1], 13: ["spi", 1],
  14: ["ap", 1], 15: ["rap", 1], 17: ["hit", 1 / 10], 18: ["crit", 1 / 14], 19: ["haste", 1 / 10], 22: ["def", 1],
  23: ["block", 1 / 5], 25: ["dodge", 1 / 12], 27: ["armor", 1], 28: ["armor", 1], 29: ["hp", 1], 30: ["mana", 1], 31: ["mp5", 1],
};
const PSEUDO = {
  12: "hit_melee", 13: "hit_spell", 14: "crit_melee", 15: "crit_spell", 16: "block", 20: "haste_melee", 21: "haste_ranged",
  22: "haste_spell", 24: "hit_ranged", 25: "crit_ranged",
};
const round = (x) => Math.round(x * 100) / 100;
function stats(arr, pseudo) {
  const st = {};
  (arr ?? []).forEach((v, i) => { if (v && STAT[i]) { const [k, f] = STAT[i]; st[k] = round((st[k] ?? 0) + v * f); } });
  (pseudo ?? []).forEach((v, i) => { if (v && PSEUDO[i]) st[PSEUDO[i]] = round((st[PSEUDO[i]] ?? 0) + v); });
  return st;
}
// the healing a "spell damage and healing" bonus gives is listed twice by the sim (HealingPower and
// SpellDamage): the addon keeps both keys, as Enchants.lua does
const CLASS_ID = { 1: "WARRIOR", 2: "PALADIN", 3: "HUNTER", 4: "ROGUE", 5: "PRIEST", 7: "SHAMAN", 8: "MAGE", 9: "WARLOCK", 11: "DRUID" };

// the rows: the temporary enchants (consumable types 6 Imbue and 13 WeaponImbue) and the item enchants
// a profession makes (kits, scopes, the counterweight and chain, shield spikes; WoWSims sources
// "crafted" with profession 2 Blacksmithing, 4 Engineering, 8 Leatherworking)
const rows = [];
for (const c of db.consumables) {
  if (c.type !== 6 && c.type !== 13) continue;
  const t = c.temporaryEnchant ?? {};
  rows.push({
    id: c.id, kind: c.type === 6 ? "temp" : "imbue", effect: t.effectId ?? 0, wsub: c.weaponSubclassMask ?? 0,
    winv: c.weaponInventoryTypeMask ?? 0, classes: (c.classAllowlist ?? []).map((x) => CLASS_ID[x]).filter(Boolean),
    stats: stats(t.stats, t.pseudoStats), dmg: t.weaponDamage ?? 0, use: c.itemEffects?.[0]?.buffId ?? 0, ilvl: c.lvl ?? 0,
  });
}
const KIND_OF_ENCHANT = (e) => {
  if (e.type === 5 && /Armor Kit$/.test(e.name)) return "kit";
  if (e.type === 14) return "scope";
  if (e.type === 13 && e.enchantType === 2) return "shield";
  if (e.type === 13) return "weapon";
  return null;
};
for (const e of db.enchants) {
  if (!e.itemId || !(e.sources ?? []).some((s) => s.crafted && [2, 4, 8].includes(s.crafted.profession))) continue;
  const kind = KIND_OF_ENCHANT(e);
  if (!kind) continue;
  rows.push({
    id: e.itemId, kind, effect: e.effectId, wsub: 0, winv: 0, classes: [], stats: stats(e.stats, e.pseudoStats),
    dmg: e.weaponDamage ?? 0, proc: e.procKind ? true : false, enchantType: e.enchantType ?? 0, use: e.spellId ?? 0, ilvl: e.lvl ?? 0,
  });
}

// each item's Wowhead Forever page, once
const cache = existsSync(cacheFile) ? JSON.parse(readFileSync(cacheFile, "utf8")) : {};
let fetched = 0;
for (const r of rows) {
  if (cache[r.id]) continue;
  const res = await fetch(`https://www.wowhead.com/forever/item=${r.id}&xml`, { headers: { "User-Agent": "Mozilla/5.0" } });
  if (!res.ok) { console.warn(`item ${r.id}: HTTP ${res.status}`); continue; }
  cache[r.id] = await res.text();
  fetched++;
  await sleep(200);
}
mkdirSync(dirname(cacheFile), { recursive: true });
writeFileSync(cacheFile, JSON.stringify(cache, null, 1));

const tag = (x, t) => {
  const m = x.match(new RegExp(`<${t}[^>]*>(?:<!\\[CDATA\\[)?([\\s\\S]*?)(?:\\]\\]>)?</${t}>`));
  return m ? m[1] : "";
};
const textOf = (html) => html.replace(/<br\s*\/?>/g, " ").replace(/<[^>]+>/g, " ").replace(/&nbsp;/g, " ").replace(/\s+/g, " ").trim();
const problems = [];
for (const r of rows) {
  const x = cache[r.id];
  if (!x || !x.includes("<item")) { problems.push(`${r.id}: no Wowhead page`); r.skip = true; continue; }
  r.name = tag(x, "name");
  r.quality = Number(x.match(/<quality id="(\d+)"/)?.[1] ?? 1);
  r.icon = tag(x, "icon");
  const json = tag(x, "json");
  r.reqlevel = Number(json.match(/"reqlevel":(\d+)/)?.[1] ?? 0);
  const tip = textOf(tag(x, "htmlTooltip"));
  r.text = (tip.match(/Use: (.*?)(?: Max Stack| Sell Price|$)/)?.[1] ?? "").trim();
  r.minIlvl = Number(r.text.match(/Only usable on items level (\d+) and above/)?.[1] ?? 0);
  // the profession that makes it: the recipe in "sourcemore" (t 6 = a spell, s = its skill line)
  const sm = json.match(/"sourcemore":\[(.*?)\]/)?.[1] ?? "";
  r.skill = Number(sm.match(/"s":(\d+)/)?.[1] ?? 0);
  // what the sim's numbers do not carry, from the stated text: a crit percent (Elemental Sharpening
  // Stone, "Increase critical chance on a melee weapon by 2%"), a creature type it works against
  // (Consecrated Sharpening Stone, Blessed Wizard Oil: "against Undead"), a proc ("chance")
  if (!Object.keys(r.stats).length && !r.dmg) {
    const crit = r.text.match(/critical (?:strike )?chance[^.]*?by (\d+)%/i);
    if (crit) r.stats[/melee/i.test(r.text) ? "crit_melee" : "crit"] = Number(crit[1]);
  }
  // the spell that makes it (a warlock's Create Firestone: no level on the item, the spell's)
  r.made = Number(tag(x, "createdBy").match(/<spell id="(\d+)"/)?.[1] ?? 0);
  // the weapon types the text names, where the sim gives no mask: a scope ("to a bow or gun", "to a
  // bow, gun, or crossbow"), the counterweight ("to a two-handed sword, mace, axe or polearm")
  r.subs = [];
  const WORD_SUB = r.kind === "scope" ? { bow: 2, gun: 3, crossbow: 18 } : { sword: 8, mace: 5, axe: 1, polearm: 6 };
  if (r.kind === "scope" || (r.kind === "weapon" && r.enchantType === 1)) {
    const list = r.text.match(/to a ((?:two-handed )?[a-z ,]+?)(?: that| making)/i)?.[1] ?? "";
    for (const [w, sub] of Object.entries(WORD_SUB)) if (new RegExp(`\\b${w}\\b`, "i").test(list)) r.subs.push(sub);
    if (!r.subs.length) problems.push(`${r.id} ${r.name}: no weapon type in "${r.text}"`);
  }
  const vs = r.text.match(/against (Undead|Demons|Beasts|Elementals|Dragonkin)/i);
  if (vs) r.vs = vs[1];
  if (/chance|poison/i.test(r.text) && !Object.keys(r.stats).length && !r.dmg) r.proc = true;
}
const keep = rows.filter((r) => !r.skip);

const s = (x) => JSON.stringify(String(x ?? "")).replace(/\\u([0-9a-f]{4})/gi, (_, h) => `\\${parseInt(h, 16)}`);
const luaStats = (st) => `{ ${Object.entries(st).sort().map(([k, v]) => `${k} = ${v}`).join(", ")} }`;
const KIND_ORDER = { temp: 1, imbue: 2, kit: 3, scope: 4, weapon: 5, shield: 6 };
keep.sort((a, b) => KIND_ORDER[a.kind] - KIND_ORDER[b.kind] || a.reqlevel - b.reqlevel || a.id - b.id);
const lines = [
  `-- Generated by scripts/build-boosts.mjs on ${new Date().toISOString().slice(0, 10)}. Do not edit.`,
  `-- Sources: WoWSims Forever ${SIM_COMMIT.slice(0, 8)} assets/database/db.json (masks, stats, classes, effect ids)`,
  `-- and the items' Wowhead Forever pages (level, quality, icon, the Use: text, the target's item level).`,
  `-- { id, kind, name, icon, quality, reqlevel, effect, wsub, winv, { classes }, { stats }, weapon damage,`,
  `--   minIlvl, skill, proc, vs, use spell, "Use: text", enchantType, made (the spell that makes it), item level,`,
  `--   { weapon subclasses the text names } }`,
  `WowAssistantBoosts = {`,
  `  sim = ${s("WoWSims Forever " + SIM_COMMIT.slice(0, 8))},`,
];
for (const r of keep) {
  lines.push(`  { ${r.id}, ${s(r.kind)}, ${s(r.name)}, ${s(r.icon)}, ${r.quality}, ${r.reqlevel}, ${r.effect}, ${r.wsub}, ${r.winv}, ` +
    `{ ${r.classes.map(s).join(", ")} }, ${luaStats(r.stats)}, ${r.dmg}, ${r.minIlvl}, ${r.skill}, ${r.proc ? "true" : "false"}, ` +
    `${r.vs ? s(r.vs) : "nil"}, ${r.use}, ${s(r.text)}, ${r.enchantType ?? 0}, ${r.made}, ${r.ilvl}, { ${r.subs.join(", ")} } },`);
}
lines.push(`}`, ``);
writeFileSync(out, lines.join("\n"));
console.log(`wrote ${out}: ${keep.length} items (${fetched} pages fetched)`);
if (problems.length) console.warn(problems.join("\n"));
if (process.argv.includes("--install")) {
  const game = process.env.WOW_ADDON_DIR ?? "F:/World of Warcraft/_forever_/Interface/AddOns/WowAssistant";
  if (existsSync(game)) { copyFileSync(out, join(game, "Boosts.lua")); console.log(`copied to ${game}`); }
}

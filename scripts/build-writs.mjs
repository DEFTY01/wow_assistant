// Builds addon/WowAssistant/Writs.lua: the Craftsman's Writs, what each asks for and what it gives.
//
// Sources, per entry, from the Wowhead Forever tooltips (cached in data/writs.json):
//   * the writ item (name, tier, the quest it begins): tooltip/item/ID, ids 264001..264200;
//   * the quest's "Requirements" (the item to hand in and how many): tooltip/quest/ID.
// The required item's id comes from its name: WoWSims Forever's database (data/wowsims/db.json),
// the recipe lists (data/wowhead/*.json); a name found in neither is left out and said.
// Reputation by tier (75 / 125 / 200) is not in the tooltips: two community guides agree on it
// (willocompanion.com/articles/craftsmans-writ-wow-forever, forevergoldcraft.com/craftsmans-writs,
// read 2026-12-06); Blizzard's hotfix list to that day changes none of it.
// The output is generated game data and stays out of the repo.
//
//   node scripts/build-writs.mjs [--install]
import { copyFileSync, existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const root = join(import.meta.dirname, "..");
const cacheFile = join(root, "data", "writs.json");
const out = join(root, "addon", "WowAssistant", "Writs.lua");
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const TIERS = { Journeyman: [1, 75], Expert: [2, 125], Artisan: [3, 200] };

async function tooltip(kind, id) {
  const res = await fetch(`https://nether.wowhead.com/forever/tooltip/${kind}/${id}`);
  if (res.status === 404) return null;
  const body = await res.json();
  if (body.error) return null;
  await sleep(150);
  return body;
}

const text = (html) => html.replace(/<br\s*\/?>/g, "\n").replace(/<[^>]*>/g, "").replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'").replace(/&amp;/g, "&");

let writs = existsSync(cacheFile) ? JSON.parse(readFileSync(cacheFile, "utf8")) : null;
if (!writs) {
  writs = [];
  for (let id = 264001; id <= 264200; id++) {
    const item = await tooltip("item", id);
    if (!item?.name?.startsWith("Craftsman's Writ: ")) continue;
    const quest = Number(/quest=(\d+)/.exec(item.tooltip)?.[1]);
    const tier = Object.keys(TIERS).find((t) => item.tooltip.includes(`>${t}<`));
    const q = quest ? await tooltip("quest", quest) : null;
    const need = q && text(q.tooltip).split("Requirements:")[1]?.split("\n")
      .map((l) => l.replace(/^\s*-\s*/, "").trim()).filter((l) => l && !l.startsWith("Craftsman's Writ:"));
    if (!tier || !need || need.length !== 1) { console.warn(`${id} ${item.name}: tier or requirement not read`); continue; }
    const m = /^(.*?)(?: x (\d+))?$/.exec(need[0]);
    writs.push({ id, quest, tier, need: m[1], count: Number(m[2] ?? 1) });
  }
  writeFileSync(cacheFile, JSON.stringify(writs, null, 1));
}

const ids = new Map();
const add = (name, id) => { if (name && id && !ids.has(name.toLowerCase())) ids.set(name.toLowerCase(), id); };
const db = join(root, "data", "wowsims", "db.json");
if (existsSync(db)) for (const i of JSON.parse(readFileSync(db, "utf8")).items) add(i.name, i.id);
const walk = (v) => {
  if (Array.isArray(v)) v.forEach(walk);
  else if (v && typeof v === "object") {
    add(v.name, v.itemId ?? v.item_id);
    Object.values(v).forEach(walk);
  }
};
const namesFile = join(root, "data", "writ-item-names.json"); // id -> name, from item tooltips
const names = existsSync(namesFile) ? JSON.parse(readFileSync(namesFile, "utf8")) : {};
for (const [id, name] of Object.entries(names)) add(name, Number(id));
// what is still unknown is looked for among the recipes' products (and their materials)
const wanted = () => writs.some((w) => !ids.has(w.need.toLowerCase()));
const recipes = join(root, "addon", "WowAssistant", "Recipes.lua");
if (existsSync(recipes) && wanted()) {
  const list = new Set();
  for (const m of readFileSync(recipes, "utf8").matchAll(/^\s*\{\d+,\d+,\d+,(\d+),[^"]*"[^"]*",\{([\d,]*)\}/gm)) {
    if (Number(m[1])) list.add(Number(m[1]));
    m[2].split(",").forEach((v, i) => { if (i % 2 === 0 && v) list.add(Number(v)); });
  }
  let n = 0;
  for (const id of list) {
    if (!wanted()) break;
    if (names[id] != null) continue;
    names[id] = (await tooltip("item", id))?.name ?? "";
    add(names[id], id);
    if (++n % 200 === 0) { writeFileSync(namesFile, JSON.stringify(names)); console.log(`${n} item names`); }
  }
  writeFileSync(namesFile, JSON.stringify(names));
}

// Where each quest is handed in: the zone(s) of its end NPC, from the Wowhead Forever quest page
// (End: <npc>) and that NPC's page (its map locations). data/writ-zones.json =
// { quest: { npc, name, zones: [..] } }, collected in a browser by scripts/collect-writ-zones.js.
const zonesFile = join(root, "data", "writ-zones.json");
const zones = existsSync(zonesFile) ? JSON.parse(readFileSync(zonesFile, "utf8")) : {};

const lua = (s) => JSON.stringify(String(s)); // the names are plain ASCII
const rows = [];
const missing = [];
for (const w of writs) {
  const need = ids.get(w.need.toLowerCase());
  if (!need) { missing.push(w.need); continue; }
  const [tier, rep] = TIERS[w.tier];
  const zone = (zones[w.quest]?.zones ?? []).join(" / ");
  rows.push(`  { ${w.id}, ${w.quest}, ${tier}, ${rep}, ${need}, ${w.count}, ${lua(w.need)}, ${lua(zone)} },`);
}
writeFileSync(out, `-- Generated by scripts/build-writs.mjs from Wowhead Forever data. Do not edit.
-- { writ item, quest, tier (1 Journeyman, 2 Expert, 3 Artisan), reputation, item to hand in, how many, its name, the zone it is handed in at ("" unknown; "A / B" more than one) }
WowAssistantWrits = {
${rows.join("\n")}
}
`);
console.log(`${out}: ${rows.length} of ${writs.length} writs; no item id: ${missing.join("; ") || "-"}`);

if (process.argv.includes("--install")) {
  const env = existsSync(join(root, ".uploader.env")) ? readFileSync(join(root, ".uploader.env"), "utf8") : "";
  const wow = process.env.WOW_DIR ?? env.match(/^WOW_DIR=(.+)$/m)?.[1]?.trim() ?? "F:/World of Warcraft/_forever_";
  const dir = wow && join(wow, "Interface", "AddOns", "WowAssistant");
  if (dir && existsSync(dir)) { copyFileSync(out, join(dir, "Writs.lua")); console.log(`copied to ${dir}`); }
  else console.warn("WOW_DIR not found: not installed");
}

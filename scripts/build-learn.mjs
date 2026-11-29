// Builds addon/WowAssistant/LearnData.lua: what each class and profession learns outside the
// trainer, and where, from Wowhead Forever.
//
//   - each class's spell names (the trainer list is judged by them: another class's list, or a pet
//     trainer's, is not yours)
//   - class spells a quest or an item teaches: the quests (side, races, start NPC, its zone and
//     coordinates, and the objectives: items with their count and the mobs that drop them, mobs,
//     objects) and the items (sold by whom, where and for how much, a quest reward, or a drop and
//     the mobs it drops from)
//   - each profession's ranks (Apprentice … Artisan) and the spells a quest teaches (a rank, a
//     specialization, a recipe), with the same where
//   - the recipe items of each profession (its recipe list) and where they come from; what a
//     vendor asks besides gold (a currency, an item) is named from costNames
//
// The data comes from the Forever pages of wowhead.com (class and profession spell lists, spell,
// quest and item pages, the zone list), saved to data/wowhead/learn.json by hand from a browser: Wowhead
// refuses scripted requests. That file and the output are generated Wowhead data and stay out of
// the repo. Training costs are not taken: the trainer window gives the real ones. Item prices on
// the auction house come from the player's scans in the game, not from here.
//
// In the game only the playing class's part is built (each class is a function), the rest is
// dropped (Game.lua, G.ClassLearn).
//
//   node scripts/build-learn.mjs [--install] [--src learn.json] [--out LearnData.lua]
import { readFileSync, writeFileSync, existsSync, copyFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const arg = (name) => { const i = process.argv.indexOf(name); return i > 0 ? process.argv[i + 1] : undefined; };
const src = arg("--src") ?? join(root, "data", "wowhead", "learn.json");
const out = arg("--out") ?? join(root, "addon", "WowAssistant", "LearnData.lua");
if (!existsSync(src)) {
  console.error(`missing ${src}: save it from the Wowhead Forever pages first`);
  process.exit(1);
}
const d = JSON.parse(readFileSync(src, "utf8"));

const CLASSES = { warrior: "WARRIOR", paladin: "PALADIN", hunter: "HUNTER", rogue: "ROGUE", priest: "PRIEST",
  shaman: "SHAMAN", mage: "MAGE", warlock: "WARLOCK", druid: "DRUID" };
// Wowhead's profession pages and the client's skill line ids (Recipes.lua uses the same ids)
const PROFESSIONS = { alchemy: [171, "Alchemy"], blacksmithing: [164, "Blacksmithing"], enchanting: [333, "Enchanting"],
  engineering: [202, "Engineering"], leatherworking: [165, "Leatherworking"], tailoring: [197, "Tailoring"],
  mining: [186, "Mining"], herbalism: [182, "Herbalism"], skinning: [393, "Skinning"], cooking: [185, "Cooking"],
  "first-aid": [129, "First Aid"], fishing: [356, "Fishing"] };
const RANKS = ["Apprentice", "Journeyman", "Expert", "Artisan"];
// Wowhead's Forever class lists also hold Season of Discovery's rune engravings ("Engrave Chest - ...",
// sold by a Rune Broker): Forever has no runes, so they are left out.
const notForever = (name) => String(name ?? "").startsWith("Engrave ");

const s = (x) => JSON.stringify(String(x ?? "")).replace(/\\u([0-9a-f]{4})/gi, (_, h) => `\\${parseInt(h, 16)}`);
const n = (x) => (Number.isFinite(Number(x)) ? String(Number(x)) : "0");

const npcZone = (id) => {
  const z = d.npcs?.[id]?.zones;
  return z && z.length ? z.join(", ") : "";
};
// A quest: { id, name, side (1 Alliance, 2 Horde, 3 both), reqlevel, race mask, class mask,
// start NPC (or object / item), its zone }
function quest(q) {
  const page = d.quests?.[q.id] ?? {};
  const st = page.start;
  const who = st ? st.name : "";
  // the quest page's map gives the start's zone and coordinates
  const c = Array.isArray(page.coord) && page.coord.length === 2 ? ` (${Number(page.coord[0]).toFixed(1)}, ${Number(page.coord[1]).toFixed(1)})` : "";
  const where = page.zone ? page.zone + c : (st && st.type === "npc" ? npcZone(st.id) : "");
  const kind = st ? st.type : "";
  // what the quest asks for (its objectives): { kind, id, name, count, the mobs the item drops from, their zone }
  const need = (page.need ?? []).slice(0, 8).map((x) =>
    `{ ${s(x.type)}, ${n(x.id)}, ${s(x.name)}, ${n(x.qty || 1)}, ${s((x.mobs ?? []).slice(0, 3).join(", "))}, ${s(x.dropZone || "")} }`);
  return `{ ${n(q.id)}, ${s(page.title || q.name)}, ${n(q.side)}, ${n(q.reqlevel || q.level)}, ${n(q.reqrace)}, ${n(q.reqclass)}, ${s(who)}, ${s(where)}, ${s(kind)}, need = { ${need.join(", ")} } }`;
}
// Wowhead's react pair [Alliance, Horde]: 1 friendly, 0 neutral, -1 hostile, null not there. No
// pair at all: not known, both.
const reacts = (r, i) => (!Array.isArray(r) || r.length === 0 ? true : r[i] === 1 || r[i] === 0);
// The name of a currency or an item a vendor asks for (learn.json's costNames, from their Wowhead
// Forever pages). Missing: "?", and the build says so.
const missingCost = new Set();
const costName = (kind, id) => {
  const name = d.costNames?.[kind]?.[id] ?? (kind === "item" ? d.items?.[id]?.title : undefined);
  if (!name) missingCost.add(`${kind} ${id}`);
  return name ?? "?";
};
// An item that teaches: { id, name, vendors = { { npc, zone, alliance ok, horde ok, copper, pay } },
// quests, drop, dropFrom (the mobs that drop it most) }. pay: what the vendor asks besides gold,
// { { "currency" | "item", id, count, name } } (Wowhead's cost: [copper, [[currency, count]],
// [[item, count]]]).
function item(it) {
  const page = d.items?.[it.id] ?? fromList(it.id);
  const vendors = (page.soldBy ?? []).slice(0, 6).map((v) => {
    const r = v.react ?? [];
    const zone = (v.location ?? []).map((z) => d.zones?.[z]).filter(Boolean).join(", ") || npcZone(v.id);
    const c = Array.isArray(v.cost) && Array.isArray(v.cost[0]) ? v.cost[0] : Array.isArray(v.cost) ? v.cost : [];
    const list = (kind, xs) => (Array.isArray(xs) ? xs : []).filter((x) => Array.isArray(x) && x[0])
      .map(([id, qty]) => `{ ${s(kind)}, ${n(id)}, ${n(qty || 1)}, ${s(costName(kind, id))} }`);
    const pay = [...list("currency", c[1]), ...list("item", c[2])];
    return `{ ${s(v.name)}, ${s(zone)}, ${reacts(r, 0)}, ${reacts(r, 1)}, ${n(Number(c[0]) || 0)}, { ${pay.join(", ")} } }`;
  });
  const quests = (page.rewardFrom ?? []).map(quest);
  const dropFrom = (page.dropTop ?? []).slice(0, 3).map((m) => {
    const z = (m.location ?? []).map((x) => d.zones?.[x]).filter(Boolean)[0];
    return z ? `${m.name} (${z})` : m.name;
  }).join(", ");
  return `{ id = ${n(it.id)}, name = ${s(page.title || it.name)}, vendors = { ${vendors.join(", ")} }, quests = { ${quests.join(", ")} }, drop = ${page.droppedBy > 0 ? "true" : "false"}, dropFrom = ${s(dropFrom)} }`;
}
// The recipe items of each profession (Wowhead Forever's recipe lists: "Recipe: Westfall Stew"
// teaches Westfall Stew), by the spell they teach: the item's name less its prefix is the spell's.
const RECIPE_PREFIX = /^(Recipe|Pattern|Plans|Schematic|Formula|Manual|Design|Technique|Book|Tome|Guide|Codex|Blueprint): /;
// names compared without case, punctuation or spaces ("Transmute: Iron to Gold", "Transmute Iron to Gold")
const key = (x) => String(x ?? "").toLowerCase().replace(/[^a-z0-9]/g, "");
const recipeList = new Map(); // item id -> its recipe list entry
const recipeItems = new Map(); // spell id -> [{ id, name }]
for (const [slug, list] of Object.entries(d.recipes ?? {})) {
  const byName = new Map();
  for (const x of d.professions?.[slug] ?? []) if (!byName.has(key(x.name))) byName.set(key(x.name), x);
  for (const it of list) {
    recipeList.set(Number(it.id), it);
    const sp = byName.get(key(String(it.name ?? "").trim().replace(RECIPE_PREFIX, "")));
    if (!sp) continue;
    const got = recipeItems.get(Number(sp.id)) ?? [];
    got.push({ id: it.id, name: it.name });
    recipeItems.set(Number(sp.id), got);
  }
}
// A recipe item with no item page (only a drop): what its recipe list entry says.
function fromList(id) {
  const x = recipeList.get(Number(id));
  if (!x) return {};
  const src = x.source ?? [];
  return { title: x.name, soldBy: [], rewardFrom: [], droppedBy: src.includes(2) ? 1 : 0,
    dropTop: src.includes(5) ? [] : (x.sourcemore ?? []).filter((m) => m.t === 1).map((m) => ({ name: m.n, location: m.z ? [m.z] : [] })) };
}
// How a spell is learned outside the trainer, or nil when only a trainer teaches it.
function learn(id) {
  const sp = d.spells?.[id];
  const page = sp && !sp.missing ? sp : {};
  const quests = (page.quest ?? []).map(quest);
  const seen = new Set();
  const items = [...(page.item ?? []), ...(recipeItems.get(Number(id)) ?? [])]
    .filter((x) => !seen.has(Number(x.id)) && seen.add(Number(x.id))).map(item);
  if (!quests.length && !items.length) return null;
  return { quests, items, trainer: (page.npc ?? []).length > 0, reqlevel: page.reqlevel || 0 };
}

const lines = [];
const today = new Date().toISOString().slice(0, 10);
lines.push(`-- Generated by scripts/build-learn.mjs on ${today} from Wowhead Forever data (fetched ${d.fetched ?? "?"}). Do not edit.`);
lines.push("-- classes[CLASS]() = { names = { [spell name] = true }, spells = { { id, name, rank, level, quests, items } } }");
lines.push("--   quest: { id, name, side (1 Alliance, 2 Horde, 3 both), required level, race mask, class mask, starts at, its zone, npc|object|item,");
lines.push("--            need = { { item|npc|object, id, name, count, the mobs an item drops from, their zone } } }");
lines.push("--   item: { id, name, vendors = { { npc, zone, Alliance can buy, Horde can buy, copper } }, quests, drop, dropFrom }");
lines.push("-- professions() = { { skill line, name, ranks = { { id, rank, required level, skill cap (0: not given), trainer, quests, items } },");
lines.push("--   spells = { { id, name, skill, level, trainer, quests, items } }: the ones a quest or an item (a recipe) teaches } }");
lines.push("WowAssistantLearn = {");
lines.push(`  fetched = ${s(d.fetched ?? "")},`);
lines.push("  classes = {");
let classSpells = 0;
for (const [slug, token] of Object.entries(CLASSES)) {
  const c = d.classes?.[slug];
  if (!c) continue;
  lines.push(`    ${token} = function() return {`);
  const names = [...new Set(c.names)].filter((x) => !notForever(x)).sort();
  lines.push(`      names = { ${names.map((x) => `[${s(x)}] = true`).join(", ")} },`);
  lines.push("      spells = {");
  for (const x of c.learn ?? []) {
    if (notForever(x.name)) continue;
    const l = learn(x.id);
    if (!l) continue;
    classSpells++;
    lines.push(`        { id = ${n(x.id)}, name = ${s(x.name)}, rank = ${s(x.rank)}, level = ${n(x.level || l.reqlevel)},` +
      ` quests = { ${l.quests.join(", ")} }, items = { ${l.items.join(", ")} } },`);
  }
  lines.push("      },");
  lines.push("    } end,");
}
lines.push("  },");
// built on first use in the game (Game.lua G.ProfLearn): the recipes take memory only then
lines.push("  professions = function() return {");
let profSpells = 0;
for (const [slug, [skill, name]] of Object.entries(PROFESSIONS)) {
  const list = d.professions?.[slug];
  if (!list) continue;
  const ranks = [], spells = [];
  for (const x of list) {
    const rank = String(x.rank ?? "").trim();
    const isRank = x.name === name && RANKS.includes(rank);
    const l = learn(x.id);
    const sp = d.spells?.[x.id] ?? {};
    if (isRank) {
      // the rank's skill cap, as the spell's Wowhead Forever text gives it ("… up to a maximum potential skill of 150"); 0 when it does not
      const cap = Number((String(sp.desc ?? "").match(/(?:\bskill|\bup to)\s+(?:of\s+|level\s+(?:of\s+)?)?(\d{2,3})\b/i) ?? [])[1] ?? 0);
      const capOk = cap >= 50 ? cap : 0;
      const trainer = (sp.npc ?? []).length > 0;
      // Forever lists each rank twice (the second, a custom id, with no source): the one with a
      // way to learn it stays, else the lower id
      const score = (l ? 2 : 0) + (trainer ? 1 : 0);
      ranks.push({ order: RANKS.indexOf(rank), id: Number(x.id), score, text: `{ id = ${n(x.id)}, rank = ${s(rank)}, level = ${n(sp.reqlevel)}, cap = ${n(capOk)}, trainer = ${trainer ? "true" : "false"},` +
        ` quests = { ${(l?.quests ?? []).join(", ")} }, items = { ${(l?.items ?? []).join(", ")} } }` });
    } else if (l) {
      profSpells++;
      spells.push(`{ id = ${n(x.id)}, name = ${s(x.name)}, skill = ${n(x.learnedat && x.learnedat < 9999 ? x.learnedat : 0)}, level = ${n(sp.reqlevel)},` +
        ` trainer = ${l.trainer ? "true" : "false"}, quests = { ${l.quests.join(", ")} }, items = { ${l.items.join(", ")} } }`);
    }
  }
  const best = new Map();
  for (const r of ranks) {
    const b = best.get(r.order);
    if (!b || r.score > b.score || (r.score === b.score && r.id < b.id)) best.set(r.order, r);
  }
  const oneEach = [...best.values()].sort((a, b) => a.order - b.order);
  lines.push(`    { skill = ${skill}, name = ${s(name)},`);
  lines.push(`      ranks = { ${oneEach.map((r) => r.text).join(",\n        ")} },`);
  lines.push(`      spells = {${spells.length ? "\n        " + spells.join(",\n        ") + "\n      " : " "}},`);
  lines.push("    },");
}
lines.push("  } end,");
lines.push("}");
writeFileSync(out, lines.join("\n") + "\n");
if (missingCost.size) console.warn(`no name for what a vendor asks (costNames): ${[...missingCost].join(", ")}`);
console.log(`LearnData.lua: ${Object.keys(d.classes ?? {}).length} classes, ${classSpells} class spells and ${profSpells} profession spells learned outside the trainer`);

if (process.argv.includes("--install")) {
  const game = process.env.WOW_ADDON_DIR ?? "F:/World of Warcraft/_forever_/Interface/AddOns/WowAssistant";
  copyFileSync(out, join(game, "LearnData.lua"));
  console.log(`copied to ${game}`);
}

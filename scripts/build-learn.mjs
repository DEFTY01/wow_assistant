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
// An item that teaches: { id, name, vendors = { { npc, zone, alliance ok, horde ok, copper } }, quests,
// drop, dropFrom (the mobs that drop it most) }
function item(it) {
  const page = d.items?.[it.id] ?? {};
  const vendors = (page.soldBy ?? []).slice(0, 6).map((v) => {
    const r = v.react ?? [];
    const zone = (v.location ?? []).map((z) => d.zones?.[z]).filter(Boolean).join(", ") || npcZone(v.id);
    const cost = Array.isArray(v.cost) && Array.isArray(v.cost[0]) ? v.cost[0][0] : Array.isArray(v.cost) ? v.cost[0] : 0;
    return `{ ${s(v.name)}, ${s(zone)}, ${reacts(r, 0)}, ${reacts(r, 1)}, ${n(cost)} }`;
  });
  const quests = (page.rewardFrom ?? []).map(quest);
  const dropFrom = (page.dropTop ?? []).slice(0, 3).map((m) => {
    const z = (m.location ?? []).map((x) => d.zones?.[x]).filter(Boolean)[0];
    return z ? `${m.name} (${z})` : m.name;
  }).join(", ");
  return `{ id = ${n(it.id)}, name = ${s(page.title || it.name)}, vendors = { ${vendors.join(", ")} }, quests = { ${quests.join(", ")} }, drop = ${page.droppedBy > 0 ? "true" : "false"}, dropFrom = ${s(dropFrom)} }`;
}
// How a spell is learned outside the trainer, or nil when only a trainer teaches it.
function learn(id) {
  const sp = d.spells?.[id];
  if (!sp || sp.missing) return null;
  const quests = (sp.quest ?? []).map(quest);
  const items = (sp.item ?? []).map(item);
  if (!quests.length && !items.length) return null;
  return { quests, items, trainer: (sp.npc ?? []).length > 0, reqlevel: sp.reqlevel || 0 };
}

const lines = [];
const today = new Date().toISOString().slice(0, 10);
lines.push(`-- Generated by scripts/build-learn.mjs on ${today} from Wowhead Forever data (fetched ${d.fetched ?? "?"}). Do not edit.`);
lines.push("-- classes[CLASS]() = { names = { [spell name] = true }, spells = { { id, name, rank, level, quests, items } } }");
lines.push("--   quest: { id, name, side (1 Alliance, 2 Horde, 3 both), required level, race mask, class mask, starts at, its zone, npc|object|item }");
lines.push("--   item: { id, name, vendors = { { npc, zone, Alliance can buy, Horde can buy } }, quests, drop }");
lines.push("-- professions: { { skill line, name, ranks = { { id, rank, required level, skill cap (0: not given), trainer, quests, items } }, spells = { quest-taught } } }");
lines.push("WowAssistantLearn = {");
lines.push(`  fetched = ${s(d.fetched ?? "")},`);
lines.push("  classes = {");
let classSpells = 0;
for (const [slug, token] of Object.entries(CLASSES)) {
  const c = d.classes?.[slug];
  if (!c) continue;
  lines.push(`    ${token} = function() return {`);
  const names = [...new Set(c.names)].sort();
  lines.push(`      names = { ${names.map((x) => `[${s(x)}] = true`).join(", ")} },`);
  lines.push("      spells = {");
  for (const x of c.learn ?? []) {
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
lines.push("  professions = {");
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
lines.push("  },");
lines.push("}");
writeFileSync(out, lines.join("\n") + "\n");
console.log(`LearnData.lua: ${Object.keys(d.classes ?? {}).length} classes, ${classSpells} class spells and ${profSpells} profession spells learned outside the trainer`);

if (process.argv.includes("--install")) {
  const game = process.env.WOW_ADDON_DIR ?? "F:/World of Warcraft/_forever_/Interface/AddOns/WowAssistant";
  copyFileSync(out, join(game, "LearnData.lua"));
  console.log(`copied to ${game}`);
}

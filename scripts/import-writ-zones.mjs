// WA-042: where each writ quest is handed in, as a map id (uiMapID). The zones come from the
// community-collected data file of the Forever Courier addon (its ForeverCourier_Data pairs, the last
// field of each is the map of the zone where the quest is handed in, 0 = unknown), read from the
// installed copy; only the quest -> map id pairs are taken. Writes data/writ-zones.json (not in git),
// which scripts/build-writs.mjs puts into Writs.lua.
//   node scripts/import-writ-zones.mjs [path to Data.lua]
import { readFileSync, writeFileSync, existsSync, mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const env = existsSync(join(root, ".uploader.env")) ? readFileSync(join(root, ".uploader.env"), "utf8") : "";
const wow = process.env.WOW_DIR ?? env.match(/^WOW_DIR=(.+)$/m)?.[1]?.trim() ?? "F:/World of Warcraft/_forever_";
const file = process.argv[2] ?? join(wow, "Interface", "AddOns", "ForeverCourier", "Data.lua");
const text = readFileSync(file, "utf8");
const writs = JSON.parse(readFileSync(join(root, "data", "writs.json"), "utf8"));
const known = new Set(writs.map((w) => w.quest));
const zones = {};
for (const m of text.matchAll(/^\s*\{(\d+),(\d+),[^}]*,(\d+)\},?\s*$/gm)) {
  const quest = Number(m[2]);
  const map = Number(m[3]);
  if (known.has(quest) && map > 0) zones[quest] = map;
}
mkdirSync(join(root, "data"), { recursive: true });
writeFileSync(join(root, "data", "writ-zones.json"), JSON.stringify(zones));
const left = writs.filter((w) => !zones[w.quest]).length;
console.log(`${Object.keys(zones).length} of ${writs.length} quests have a zone map; ${left} unknown`);
const maps = {};
for (const v of Object.values(zones)) maps[v] = (maps[v] ?? 0) + 1;
console.log(`${Object.keys(maps).length} different maps`);

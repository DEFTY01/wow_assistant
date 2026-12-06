// Run in the console of any https://www.wowhead.com/forever/... page (a real browser; the site
// refuses scripts). It reads each writ quest's page (End: <npc>) and the npc's page (its map
// locations) and leaves the result in window.__w:
// { quests: { questId: [npcId, name] }, npcs: { npcId: [zone, ...] } }.
// Turn it into data/writ-zones.json ({ quest: { npc, name, zones } }) for scripts/build-writs.mjs.
//
// The site answers a fast run with a "Human Verification" page instead of the data (seen after
// about 150 requests at one every 350 ms). That page must be passed by a person in the browser;
// a run stops when it sees it (window.__w.blocked) and goes on slowly (SLOW ms a request).
const SLOW = 3000;
window.__w = window.__w || { quests: {}, npcs: {}, done: false, blocked: false, err: [] };
const ids = [94004]; for (let i = 94212; i <= 94360; i++) ids.push(i); // data/writs.json's quests
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
async function page(path) {
  const h = await (await fetch(path)).text();
  if (h.includes("Human Verification")) { window.__w.blocked = true; return null; }
  return h;
}
(async () => {
  window.__w.blocked = false;
  for (const q of ids) {
    if (window.__w.quests[q]) continue;
    const h = await page("/forever/quest=" + q);
    if (!h) return;
    const m = /End: \[url=\?\/forever\?\/npc=(\d+)[^\]]*\]([^\[]+)\[/.exec(h);
    window.__w.quests[q] = m ? [Number(m[1]), m[2].split("\\").join("")] : null;
    await sleep(SLOW);
  }
  for (const n of new Set(Object.values(window.__w.quests).filter(Boolean).map((x) => x[0]))) {
    if (window.__w.npcs[n]) continue;
    const h = await page("/forever/npc=" + n);
    if (!h) return;
    const zones = [];
    const i = h.indexOf("g_mapperData = ");
    if (i >= 0) {
      try {
        const d = JSON.parse(h.slice(i + 15, h.indexOf(";\n", i)));
        for (const k of Object.keys(d)) for (const e of d[k]) zones.push(e.uiMapName);
      } catch (e) { window.__w.err.push(["n", n, String(e)]); }
    }
    window.__w.npcs[n] = [...new Set(zones)];
    await sleep(SLOW);
  }
  window.__w.done = true;
})();

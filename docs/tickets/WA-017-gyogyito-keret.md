# WA-017 · Gyógyító keret: HPS, túlgyógyítás, mana

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 4. Gyógyítás | L | közepes | új funkció | részben kész (2.43.0, Harc oldal: 2.43.1-dev) |

**Előfeltétel:** [WA-016](WA-016-gyogyitas-naplo.md), [WA-032](WA-032-talent-hatas-keret.md)  
**Erre épül:** [WA-018](WA-018-gyogyitas-priest.md), [WA-019](WA-019-gyogyitas-paladin.md), [WA-020](WA-020-gyogyitas-druid.md), [WA-021](WA-021-gyogyitas-shaman.md)

## Cél

Közös gyógyítómodell és harcoldal a gyógyító szerepű karaktereknek.

## Miért

A szerepet a tehetségfákból már tudjuk (2.13.0). Gyógyítónak a DPS nem jó mérce.

## Teendők

- [x] Gyógyítás castonként (2.43.0, Rotation fül): rang, alapérték, a +gyógyítás együtthatója, cast-idő, mana; gyógyítás manánként és cast-másodpercenként.
- [ ] Harcoldal gyógyítónak: HPS, túlgyógyítás %, mana az idő függvényében, kifogyás; pontszám a gyógyító szempontjai szerint.
- [ ] Felszerelés: a +gyógyítás, az intellect és a mp5 súlya a modellből (az enchant rész már használja a szerepet).
- [ ] A szerepváltás (sebző / gyógyító) a tehetségfák szerint, kézzel felülírhatóan.

## Állapot (átnézve 2026-12-06)

A 2.43.0 óta (Rotation.lua, a Rotation fül) a négy gyógyító kaszt minden gyógyítása a te szintedre számolva megvan: rang, alapérték, gyógyítás-együttható, cast-idő, mana, a tehetséggyógyítások (Penance, Prayer of Mending, Holy Shock, Wild Growth, Riptide) csoportméret-szorzóval, és a javasolt választás (melyik rang). A WoWSims Forever nem ad gyógyítási sorrendet, ezért semmi nem másolt sorrend. A Harc oldal gyógyítónak kész (`C.HealReport`, `HealerSection` az UI.lua-ban, `G.Role`): HPS, túlgyógyítás %, gyógyítás képességenként, absorb, mana/s és gyógyítás/mana, valamint a mana kitartása a mostani pool-ból (becslés, regeneráció nélkül), a WA-016 naplóadatból. Pontszám nincs, mert gyógyításra nincs bizonyítható viszonyítás; a megjegyzések csak mért számokból jönnek. A szerepgombok (automatikus/DPS/Tank/Healer) a Harc oldalon is ott vannak (gyógyítónál, vagy ha kézzel választottál szerepet). A gyógyító súlyok (+healing, intellect, mp5) a két papi specre a Forever motor presetjéből megvannak (Enchant.lua); más gyógyítóra nincs saját forrás, ott a Holy Priesté szerepel kimondva. Még hátra: a kasztonkénti hiányok (Power Word: Shield, Lay on Hands, Swiftmend, Healing Stream Totem): ezekhez ellenőrzött Forever rangtáblázat kell (spell id, alapérték, együttható), amit nem találgatok; a Wowhead-oldalak olvasását a Human Verification miatt leállítottam. Játékban nem próbáltam.

## Elfogadás

- Egy gyógyító karakter Harc oldala HPS-t és túlgyógyítást mutat, forrással.
- Sebző specnél semmi nem változik.

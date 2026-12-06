# WA-017 · Gyógyító keret: HPS, túlgyógyítás, mana

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 4. Gyógyítás | L | közepes | új funkció | részben kész (2.43.0) |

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

A 2.43.0 óta (Rotation.lua, a Rotation fül) a négy gyógyító kaszt minden gyógyítása a te szintedre számolva megvan: rang, alapérték, gyógyítás-együttható, cast-idő, mana, a tehetséggyógyítások (Penance, Prayer of Mending, Holy Shock, Wild Growth, Riptide) csoportméret-szorzóval, és a javasolt választás (melyik rang). A WoWSims Forever nem ad gyógyítási sorrendet, ezért semmi nem másolt sorrend. Amit a 2.43.0 nem csinált: a Harc oldal gyógyítónak (HPS, túlgyógyítás, mana az idő függvényében), amihez az adat a WA-016 óta megvan (`G.HealFights`), de semmi nem használja.

## Elfogadás

- Egy gyógyító karakter Harc oldala HPS-t és túlgyógyítást mutat, forrással.
- Sebző specnél semmi nem változik.

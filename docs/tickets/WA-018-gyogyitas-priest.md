# WA-018 · Gyógyítómodell: Priest

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 4. Gyógyítás | M | alacsony | modell | részben kész (2.43.0) |

**Előfeltétel:** [WA-017](WA-017-gyogyito-keret.md)  
**Erre épül:** nincs

## Cél

A priest gyógyításainak modellje a WA-017 keretében.

## Miért

A Wowhead Forever értékei eltérhetnek a Classicétól, ezért minden rangot és együtthatót onnan kell venni.

## Teendők

- [x] Rangok, értékek (2.43.0, Rotation fül), együtthatók, cast-idő, mana: Lesser Heal, Heal, Flash Heal, Renew, Power Word: Shield, és a Forever Penance-a; a Holy és a Discipline külön (más talentek, más gyógyítás-választás).
- [x] Javasolt gyógyítás-választás (melyik rang mikor manánként a legjobb).
- [ ] Teszt szintetikus és, ha van, valódi naplóval.

## Állapot (átnézve 2026-12-06)

A kaszt gyógyítómodellje a Rotation fülön kész (2.43.0). A Harc oldali összesítő és a tanácsok a WA-017 Harc-oldali részére várnak.
Kész (2026-12-06): a Power Word: Shield számolt sor a Rotation fülön (abszorb: alap + 10% healing power, rangonként, crit nélkül, Improved Power Word: Shield szorzóval, 15 s per célpont). Források: WoWSims Forever `spells_auto_gen.go` (BasePoints, PPL, MaxLevel, SPCoef) és a Wowhead Forever tooltipek (mana, hűtés).

## Elfogadás

- A gyógyító Harc oldalán a kaszt saját összesítője és tanácsai megjelennek.

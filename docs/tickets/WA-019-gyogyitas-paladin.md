# WA-019 · Gyógyítómodell: Paladin

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 4. Gyógyítás | M | alacsony | modell | részben kész (2.43.0) |

**Előfeltétel:** [WA-017](WA-017-gyogyito-keret.md)  
**Erre épül:** nincs

## Cél

A paladin gyógyításainak modellje a WA-017 keretében.

## Miért

A Wowhead Forever értékei eltérhetnek a Classicétól, ezért minden rangot és együtthatót onnan kell venni.

## Teendők

- [x] Rangok, értékek (2.43.0, Rotation fül), együtthatók, cast-idő, mana: Holy Light, Flash of Light, Holy Shock (ha Foreveren van), Lay on Hands; Holy spec (a szólózás a WA-015b-ben).
- [x] Javasolt gyógyítás-választás (melyik rang mikor manánként a legjobb).
- [ ] Teszt szintetikus és, ha van, valódi naplóval.

## Állapot (átnézve 2026-12-06)

A kaszt gyógyítómodellje a Rotation fülön kész (2.43.0). A Harc oldali összesítő és a tanácsok a WA-017 Harc-oldali részére várnak.
Kész (2026-12-06): a Lay on Hands tippként szerepel (rang a szinted szerint, teljes gyógyítás, a teljes mana elvész, 20 perc, a cél manája rangonként), számolt értéke nincs, mert a teljes életerő a célponttól függ. Forrás: Wowhead Forever spell=633, 2800, 10310; szintek: `spells_auto_gen.go`.

## Elfogadás

- A gyógyító Harc oldalán a kaszt saját összesítője és tanácsai megjelennek.

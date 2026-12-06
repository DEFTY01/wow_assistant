# WA-020 · Gyógyítómodell: Druid

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 4. Gyógyítás | M | alacsony | modell | részben kész (2.43.0) |

**Előfeltétel:** [WA-017](WA-017-gyogyito-keret.md)  
**Erre épül:** nincs

## Cél

A druid gyógyításainak modellje a WA-017 keretében.

## Miért

A Wowhead Forever értékei eltérhetnek a Classicétól, ezért minden rangot és együtthatót onnan kell venni.

## Teendők

- [x] Rangok, értékek (2.43.0, Rotation fül), együtthatók, cast-idő, mana: Healing Touch, Rejuvenation, Regrowth, Swiftmend; Restoration spec.
- [x] Javasolt gyógyítás-választás (melyik rang mikor manánként a legjobb).
- [ ] Teszt szintetikus és, ha van, valódi naplóval.

## Állapot (átnézve 2026-12-06)

A kaszt gyógyítómodellje a Rotation fülön kész (2.43.0). A Harc oldali összesítő és a tanácsok a WA-017 Harc-oldali részére várnak.
Kész (2026-12-06): a Swiftmend tipp most számot is ad: annyit gyógyít, mint a teljes Rejuvenation a mostani rangodon, 15 s hűtés. Forrás: Wowhead Forever spell=18562 (a teljes periodikus hatás összege). A manaköltsége (az alapmana 20%-a) nincs számolva: az alapmana nincs forrásból.

## Elfogadás

- A gyógyító Harc oldalán a kaszt saját összesítője és tanácsai megjelennek.

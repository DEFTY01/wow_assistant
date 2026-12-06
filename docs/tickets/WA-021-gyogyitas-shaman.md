# WA-021 · Gyógyítómodell: Shaman

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 4. Gyógyítás | M | alacsony | modell | részben kész (2.43.0) |

**Előfeltétel:** [WA-017](WA-017-gyogyito-keret.md)  
**Erre épül:** nincs

## Cél

A shaman gyógyításainak modellje a WA-017 keretében.

## Miért

A Wowhead Forever értékei eltérhetnek a Classicétól, ezért minden rangot és együtthatót onnan kell venni.

## Teendők

- [x] Rangok, értékek (2.43.0, Rotation fül), együtthatók, cast-idő, mana: Healing Wave, Lesser Healing Wave, Chain Heal, Healing Stream Totem; Restoration spec.
- [x] Javasolt gyógyítás-választás (melyik rang mikor manánként a legjobb).
- [ ] Teszt szintetikus és, ha van, valódi naplóval.

## Állapot (átnézve 2026-12-06)

A kaszt gyógyítómodellje a Rotation fülön kész (2.43.0). A Harc oldali összesítő és a tanácsok a WA-017 Harc-oldali részére várnak.
Kész (2026-12-06): a Healing Stream Totem tippként szerepel rang szerint (tickenként 5/6/7/9/11 mindenkinek 30 yardon belül, 2 s, 5 perc, mana 40–80). Forrás: Wowhead Forever spell=5394, 6375, 6377, 10462, 10463. Healing power szorzót a tooltip nem ad, ezért nincs a számokban.

## Elfogadás

- A gyógyító Harc oldalán a kaszt saját összesítője és tanácsai megjelennek.

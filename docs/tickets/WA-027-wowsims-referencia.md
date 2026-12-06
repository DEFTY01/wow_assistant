# WA-027 · WoWSims Forever referencia 60-as szinten

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 6. Referencia, szabályok, webapp | M | alacsony | kutatás | kész (2026-12-06) |

**Előfeltétel:** nincs  
**Erre épül:** nincs

## Cél

Megvizsgálni, hogyan köthető be a WoWSims Forever szimuláció referenciaként 60-as karaktereknél.

## Miért

A Harc oldal "Referencia-szimuláció" sora most "nem értékelhető": a motor nincs bekötve, és 60 alatt nem ad szintazonos referenciát.

## Teendők

- [ ] Kideríteni, a motor futtatható-e helyben (CLI vagy WASM), milyen bemenet kell (felszerelés, talentek, rotáció).
- [ ] Ha igen: a feltöltő futtassa 60-as karakterekre, és az eredményt írja a `Fights.lua` mellé.
- [ ] Ha nem: a sor szövegének pontosítása, és döntés a `DECISIONS.md`-be.

## Elfogadás

- Írásos döntés: bekötjük vagy nem, indokkal.

## Megjegyzés

Kutatási feladat; a megvalósítás külön ticket lesz, ha megéri.

## Eredmény (2026-12-06)

A motor helyben futtatható (`wowsimcli sim`, a kiadások között kész Windows-bináris), 60-as szinten és csak az Alpha specekre. Döntés: most nem kötjük be, indokkal a `DECISIONS.md` D18-ban. A Harc oldal sora pontosabb szöveget kapott. Megvalósítás csak külön tickettel, ha 60-as karakterekkel megéri.

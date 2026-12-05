# WA-035 · Writ-adat generálása

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 7. Craftsman's Writs | S | magas | adat | kész |

**Előfeltétel:** nincs

## Cél

`scripts/build-writs.mjs` állítsa elő a `Writs.lua`-t: scroll, quest, fokozat, reputáció, leadandó tárgy és darabszám.

## Miért

A telepített Forever Courier 1.10.2 viselkedésének átnézéséből (2026-12-06). Kódját, szövegét és adattábláját nem vesszük át. A writ árrangsorához saját, visszakövethető adat kell.

## Teendők

- [x] Wowhead Forever item- és quest-tooltip (264001..264200).
- [x] Tárgynév → azonosító (WoWSims adatbázis, receptek termékei).
- [x] Reputáció fokozatonként 75 / 125 / 200: két közösségi útmutató; a Blizzard hotfix-listája 2026-12-06-ig nem módosítja. Játékban még nem ellenőrzött.
- [x] Generált fájl: `.gitignore`, kiadásnál kötelező.

## Elfogadás

- 150 writ, mind azonosított tárggyal.

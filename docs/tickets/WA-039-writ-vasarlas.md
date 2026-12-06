# WA-039 · Writ és tárgy megvétele egy kattintással

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 7. Craftsman's Writs | M | közepes | funkció | kész |

**Előfeltétel:** WA-037

## Cél

A kiválasztott sor writjének és tárgyának megvétele a Waystone ablakból, a Buy & resell vásárlási védelmeivel.

## Miért

A telepített Forever Courier 1.10.2 viselkedésének átnézéséből (2026-12-06). Kódját, szövegét és adattábláját nem vesszük át. Aranyat költ, ezért külön lépés, játékbeli próbával.

## Teendők

- [x] Élő ellenőrzés vásárlás előtt (a gomb az élő árat mutatja), saját aukció kihagyása.
- [x] Egy kattintás egy lépés: ellenőrzés, árajánlat, megerősítés; gear egy aukció egy kattintás. A megerősítés csak a gombon mutatott összegre szól, és ha az ajánlat 10%-nál többel magasabb az élő keresésnél, a Waystone nem vesz.

## Elfogadás

- Teszt (t_writs) zöld. Olcsó writen játékban kipróbálva: a felhasználóra vár.

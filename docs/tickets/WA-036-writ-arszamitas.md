# WA-036 · Writ ár reputációpontonként

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 7. Craftsman's Writs | S | magas | funkció | kész |

**Előfeltétel:** WA-035

## Cél

Writ ára + leadandó tárgyak ára a teljes AH scanből; ebből ár / reputáció.

## Miért

A telepített Forever Courier 1.10.2 viselkedésének átnézéséből (2026-12-06). Kódját, szövegét és adattábláját nem vesszük át.

## Teendők

- [x] Több darabnál a listák a legolcsóbbtól (order book).
- [x] Saját aukció nem számít; ami nincs elég, az nincs ár nélkül elrejtve, csak hátra kerül.
- [x] Élő ár gombnyomásra a 10 legjobb sorra, a háttérsor szabályai szerint.

## Elfogadás

- Kézzel ellenőrzött tesztadaton a sorrend és az összeg egyezik.

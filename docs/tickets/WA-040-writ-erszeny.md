# WA-040 · Coin Pouch értékének mérése

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 7. Craftsman's Writs | S | alacsony | adat | kész |

**Előfeltétel:** WA-038

## Cél

A leadásért kapott erszény tartalmát megjegyezni, és kérésre levonni az árból.

## Miért

Az értéke nincs a játék adataiban; csak mérni lehet.

## Teendők

- [x] Az erszényt a leadás jutalmából tanulja (táskába érkező "Coin Pouch"), nyitáskor a kapott aranyat menti fokozatonként (utolsó 20 mérés mediánja).
- [x] Levonás csak mért adatból, kapcsolóval (`/wa writs pouch on|off`, Options).

## Elfogadás

- Mért medián jelenik meg (`/wa writs pouch`), mérés nélkül semmi.

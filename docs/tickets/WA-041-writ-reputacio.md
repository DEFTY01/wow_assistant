# WA-041 · Reputáció mérése a leadáskor

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 7. Craftsman's Writs | S | közepes | adat | kész |

**Előfeltétel:** WA-038

## Cél

A fokozatok 75/125/200 reputációja két közösségi útmutatóból jön, nem Blizzard-forrásból. A leadáskor kapott valódi értéket kell mérni, és azt használni.

## Teendők

- [x] Leadáskor a "reputation ... increased by N" üzenetből fokozatonként mentés (karakterenként: a faji és céh bónusz benne van).
- [x] A lista a mért értéket használja, `*` jelzi; mérés nélkül az útmutatók értéke marad.

## Elfogadás

- Teszt (t_writs) zöld. Az első játékbeli leadás után a Rep oszlopban `*` jelenik meg.

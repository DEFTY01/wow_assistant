# WA-007a · Rotációs javaslat: Rogue – Assassination

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 3. Rotációs javaslatok | M | közepes | új funkció | kész (2.41.0) |

**Előfeltétel:** [WA-006](WA-006-rotacio-keret.md), [WA-032a](WA-032a-talent-rogue.md)  
**Erre épül:** nincs

## Cél

Rogue – Assassination: számításokkal alátámasztott rotáció a WA-006 keretében, a karakter szintjén elérhető képességekkel és rangokkal.

## Miért

A spec dönti el, mely képességek és talentek számítanak: két spec rotációja teljesen más lehet. A keret a kaszt modelljéből számol, ez a ticket a spec saját képességeit és szabályait adja hozzá.

## Teendők

- [ ] Finisherek és combo pontok: Eviscerate, Slice and Dice, Rupture; a combo pontot adó talentek hatása.
- [ ] Méregkezelés: Instant Poison (20-tól) és a többi méreg sebzése a modellben.
- [ ] Cold Blood és a hasonló cooldownok: mikor éri meg.
- [ ] A talentek hatása csak akkor kerül a számításba, ha a Wowhead Forever vagy a WoWSims Forever motor igazolja; ami nem ellenőrizhető, az megfigyelés.
- [ ] A javaslat összevetése a harcaid mért arányaival; a különbség DPS-ben.
- [ ] Teszt a kaszt tesztfájljában ezzel a speccel; valódi naplón is, ha van ilyen specű harc.

## Elfogadás

- A Harc oldalon ennél a specnél megjelenik a "Javasolt rotáció", minden számmal és forrással.
- Más spec esetén ez a rotáció nem jelenik meg.

## Eredmény (2.41.0)

- `Rotation.lua` `RogueRotation(ctx, 1)`: a pontgyűjtő a Mutilate (talent, tőr mindkét kézben; Wowhead Forever 399956 / 1241582 / 1241584), különben a Sinister Strike vagy a Backstab (tőr a main handben), amelyik több DPS-t ad. A Mutilate +20%-a csak akkor számít, ha a harcaidban van Deadly vagy Wound Poison.
- Finisherek: Slice and Dice a legjobb pontszámmal, Eviscerate 3+ ponttal a Mutilate után (5-tel egypontos pontgyűjtő után), Rupture csak ott, ahol a WoWSims-lista használja (Blood Splatter vagy Hemorrhage, Flawless Execution nélkül); a Cold Blood egy használatának értéke a cooldownok között.
- A Puncturing Wounds, Lethality, Opportunity, Seal Fate, Ruthlessness, Relentless Strikes és Coup de Grace a Wowhead Forever rangértékeivel számít.
- Nem számol vele: a mérgek külön modellje (a harcaidból mérve, egyéb források), a nyitás lopakodásból, az Expose Armor és a Kidney Shot.
- Teszt: `t_rogue_rot.lua` (Mutilate kézzel számolt sebzése, kard a main handben, mért harcok: a részek összege a teljes különbség), `t_rotation.lua` 3. és 7. rész.

# WA-007c · Rotációs javaslat: Rogue – Subtlety

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 3. Rotációs javaslatok | M | közepes | új funkció | kész (2.41.0) |

**Előfeltétel:** [WA-006](WA-006-rotacio-keret.md), [WA-032a](WA-032a-talent-rogue.md)  
**Erre épül:** nincs

## Cél

Rogue – Subtlety: számításokkal alátámasztott rotáció a WA-006 keretében, a karakter szintjén elérhető képességekkel és rangokkal.

## Miért

A spec dönti el, mely képességek és talentek számítanak: két spec rotációja teljesen más lehet. A keret a kaszt modelljéből számol, ez a ticket a spec saját képességeit és szabályait adja hozzá.

## Teendők

- [ ] Backstab (mögötte, tőrrel) és Hemorrhage energiánként; nyitás lopakodásból.
- [ ] Finisherek a Subtlety talentjeivel.
- [ ] A talentek hatása csak akkor kerül a számításba, ha a Wowhead Forever vagy a WoWSims Forever motor igazolja; ami nem ellenőrizhető, az megfigyelés.
- [ ] A javaslat összevetése a harcaid mért arányaival; a különbség DPS-ben.
- [ ] Teszt a kaszt tesztfájljában ezzel a speccel; valódi naplón is, ha van ilyen specű harc.

## Elfogadás

- A Harc oldalon ennél a specnél megjelenik a "Javasolt rotáció", minden számmal és forrással.
- Más spec esetén ez a rotáció nem jelenik meg.

## Eredmény (2.41.0)

- `Rotation.lua` `RogueRotation(ctx, 3)`: a pontgyűjtő a Hemorrhage (16511; tőrrel 145%) vagy a Backstab (tőrrel, hátulról), amelyik több DPS-t ad; Sinister Strike, ha egyik sincs. A Ghostly Strike (14278) cooldownon, ha megéri.
- Rupture a Hemorrhage +15%-ával és a Serrated Blades Rupture-részével; a Boot Knife combo pontjai a Shankből; a Death Mark (1316709, trénernél 1325756 / 1325757 / 1325758): amit 6 mp alatt tárol (a Rupture dupla arányban) és a plafonja. Death Mark talenttel nincs Eviscerate, ahogy a WoWSims-listában.
- Nem számol vele: a nyitás lopakodásból (Ambush, Garrote, Cheap Shot, Initiative, Dirty Deeds, Improved Ambush), a Vanish, a Preparation és a Premeditation.
- Teszt: `t_rogue_rot.lua` (Hemorrhage és Backstab összevetése, Death Mark plafonja kézzel, Flawless Execution mellett nincs Rupture, Death Mark 39-es szinten), `t_rotation.lua`.

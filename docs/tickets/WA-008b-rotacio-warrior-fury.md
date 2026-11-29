# WA-008b · Rotációs javaslat: Warrior – Fury

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 3. Rotációs javaslatok | M | közepes | új funkció | kész (2.41.0) |

**Előfeltétel:** [WA-006](WA-006-rotacio-keret.md), [WA-032b](WA-032b-talent-warrior.md)  
**Erre épül:** nincs

## Cél

Warrior – Fury: számításokkal alátámasztott rotáció a WA-006 keretében, a karakter szintjén elérhető képességekkel és rangokkal.

## Miért

A spec dönti el, mely képességek és talentek számítanak: két spec rotációja teljesen más lehet. A keret a kaszt modelljéből számol, ez a ticket a spec saját képességeit és szabályait adja hozzá.

## Teendők

- [ ] Bloodthirst cooldownon, Whirlwind, Execute; két fegyver a mellékkéz büntetésével.
- [ ] Heroic Strike rage-küszöbe két fegyverrel; Battle Shout fenntartása.
- [ ] A talentek hatása csak akkor kerül a számításba, ha a Wowhead Forever vagy a WoWSims Forever motor igazolja; ami nem ellenőrizhető, az megfigyelés.
- [ ] A javaslat összevetése a harcaid mért arányaival; a különbség DPS-ben.
- [ ] Teszt a kaszt tesztfájljában ezzel a speccel; valódi naplón is, ha van ilyen specű harc.

## Elfogadás

- A Harc oldalon ennél a specnél megjelenik a "Javasolt rotáció", minden számmal és forrással.
- Más spec esetén ez a rotáció nem jelenik meg.

## Eredmény (2.41.0)

- `Rotation.lua` `WarriorRotation(ctx, 2)`: ugyanaz a rage-költségvetés, mint az Armsnál, a Fury talentjeivel (Unbridled Wrath, Reckless Swings, Improved Berserker Rage +10 rage 30 mp-enként, Dual Wield Specialization off-hand rage-része).
- A WoWSims `fury.apl.json` (kétkezessel `fury_2h.apl.json`) sorrendje: Execute (20662) az utolsó 20%-ban mindenek előtt, Whirlwind (1680, Improved Whirlwind), Bloodthirst (23894: a támadóerő 45%-a + 48), Heroic Strike 40 rage-nél (kétkezessel 70). A Death Wish egy használatának értéke a cooldownok között (+20% 30 mp-ig, mínusz a 10 rage értéke).
- Nem számol vele: Overpower és Rend stance-váltással, Spearing Strike (a lista csak Giants és Dragonkin ellen használja), Sunder Armor, Battle Shout, Hamstring, Recklessness, Sweeping Strikes és Cleave több célponton.
- Teszt: `t_warrior_rot.lua` (Bloodthirst kézzel számolt sebzése, a Fury-sorrend, kétkezes fury_2h, 30-as szinten nincs Bloodthirst és Whirlwind, mért harcok), `t_talents.lua`.

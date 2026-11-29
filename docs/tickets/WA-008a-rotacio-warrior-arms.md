# WA-008a · Rotációs javaslat: Warrior – Arms

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 3. Rotációs javaslatok | M | közepes | új funkció | kész (2.41.0) |

**Előfeltétel:** [WA-006](WA-006-rotacio-keret.md), [WA-032b](WA-032b-talent-warrior.md)  
**Erre épül:** nincs

## Cél

Warrior – Arms: számításokkal alátámasztott rotáció a WA-006 keretében, a karakter szintjén elérhető képességekkel és rangokkal.

## Miért

A spec dönti el, mely képességek és talentek számítanak: két spec rotációja teljesen más lehet. A keret a kaszt modelljéből számol, ez a ticket a spec saját képességeit és szabályait adja hozzá.

## Teendők

- [ ] Mortal Strike cooldownon, Overpower dodge után, Rend, Execute 20% alatt.
- [ ] Heroic Strike rage-küszöbe a meglévő rage-modellből; Sweeping Strikes több célpontra.
- [ ] Kétkezes fegyver; Bloodrage és Charge a rage-túlcsordulás nélkül.
- [ ] A talentek hatása csak akkor kerül a számításba, ha a Wowhead Forever vagy a WoWSims Forever motor igazolja; ami nem ellenőrizhető, az megfigyelés.
- [ ] A javaslat összevetése a harcaid mért arányaival; a különbség DPS-ben.
- [ ] Teszt a kaszt tesztfájljában ezzel a speccel; valódi naplón is, ha van ilyen specű harc.

## Elfogadás

- A Harc oldalon ennél a specnél megjelenik a "Javasolt rotáció", minden számmal és forrással.
- Más spec esetén ez a rotáció nem jelenik meg.

## Eredmény (2.41.0)

- `Rotation.lua` `WarriorRotation(ctx, 1)`: rage-költségvetés. A bejövő rage a fehér ütésekből (WoWSims Forever `sim/core/rage.go`: talált ütésenként 3,46 × fegyversebesség, kétkezessel 4,5 ×, crit kétszer annyi, az off hand fele, × a Dual Wield Specialization rage-része) és a talentekből (Unbridled Wrath, Anger Management, Bloodrage + Improved Bloodrage, Reckless Swings) jön.
- A WoWSims `arms.apl.json` sorrendjét 0,1 mp-enként lejátssza 5 percen át az átlagos rage-bevétellel: Overpower (kitérés vagy Bloodthrill után, Battle Stance), Mortal Strike (21553), Slam Improved Slammel közvetlenül utána, Rend (11574, Improved Rend), Slam Improved Slam nélkül egy ütés után (a visszatartott ütés ára benne), Spearing Strike, Execute (20662) az utolsó 20%-ban, Heroic Strike 90 rage-nél csak Improved Slam nélkül. A main-hand ütések akkor hozzák a rage-üket, amikor találnak, így a Heroic Strike a helyettesített ütés fehér rage-ét is elviszi; a 100 fölötti rage elvész.
- Ha kevés a rage, az olcsóbb képességek kitöltik a hézagot, amíg a Mortal Strike rage-re vár (ahogy a lista lejátszva működik).
- Nem számol vele: a 80%-os visszatérítés kihagyott képességnél (a játékfájlok jelzője nem ismert), az Overpower ablak hossza (nincs a tooltipben: a cooldown alatt nyíló ablak elveszik), Sunder Armor, Battle Shout, Hamstring-weave, Whirlwind stance-váltással, Recklessness, Sweeping Strikes és Cleave több célponton.
- Teszt: `t_warrior_rot.lua` (Mortal Strike kézzel számolt sebzése, a fehér ütés rage-e kézzel, Improved Slam mellett nincs Heroic Strike, Improved Slam nélkül a visszatartott ütés, 20-as szinten nincs Execute, mért harcok: a részek összege a teljes különbség).

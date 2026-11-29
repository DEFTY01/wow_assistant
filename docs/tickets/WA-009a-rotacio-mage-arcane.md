# WA-009a · Rotációs javaslat: Mage – Arcane

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 3. Rotációs javaslatok | M | közepes | új funkció | kész (2.41.0) |

**Előfeltétel:** [WA-006](WA-006-rotacio-keret.md), [WA-032c](WA-032c-talent-mage.md)  
**Erre épül:** nincs

## Cél

Mage – Arcane: számításokkal alátámasztott rotáció a WA-006 keretében, a karakter szintjén elérhető képességekkel és rangokkal.

## Miért

A spec dönti el, mely képességek és talentek számítanak: két spec rotációja teljesen más lehet. A keret a kaszt modelljéből számol, ez a ticket a spec saját képességeit és szabályait adja hozzá.

## Teendők

- [ ] Arcane Missiles és a többi nuke cast-másodpercenként és manánként.
- [ ] Arcane Power és a mana: mennyi ideig tartható, mikor kell lassabb rangra váltani.
- [ ] A talentek hatása csak akkor kerül a számításba, ha a Wowhead Forever vagy a WoWSims Forever motor igazolja; ami nem ellenőrizhető, az megfigyelés.
- [ ] A javaslat összevetése a harcaid mért arányaival; a különbség DPS-ben.
- [ ] Teszt a kaszt tesztfájljában ezzel a speccel; valódi naplón is, ha van ilyen specű harc.

## Elfogadás

- A Harc oldalon ennél a specnél megjelenik a "Javasolt rotáció", minden számmal és forrással.
- Más spec esetén ez a rotáció nem jelenik meg.

## Eredmény (2.41.0)

- `Rotation.lua` `ArcaneMage`: a WoWSims `arcane.apl.json` sorrendje 5 percen át lejátszva egy célponton: Arcane Missiles Missile Barrage-ra (0,5 mp-enként egy lövedék), Arcane Wrath (1326082) cooldownon (3,5 mp cast − Accelerant, 6 mp cooldown a cast végétől; a maximális mana 5%-a számít a varázssebzésének, `sim/mage/arcane_wrath.go`), Fire Blast, Arcane Blast (1239700).
- Arcane Charge (400573): castonként +1, legfeljebb 4, 18 mp-ig az elsőtől; egyenként az Intellect 12%-a varázssebzésként minden iskolára, az Arcane Blast sebzése előtt hozzáadva (`arcane_charge.go`). Missile Barrage: az Arcane Blasttől a teljes esély, az Arcane Wrathtól a fele; aktív proc csak frissül.
- A rangok sebzése a szinteden: alappont + szintenkénti növekmény a rang szintjétől az utolsó szintjéig (WoWSims Forever `sim/core/spelldata/spells_auto_gen.go`, `effect.go` AverageAt; a Wowhead Forever tooltip az utolsó szinten mutatja). A trainer rangjai számítanak; a könyves rang (Frostbolt XI, Fireball XII, Arcane Missiles VIII) csak akkor, ha a varázskönyvedben megvan (`Game.lua` `KnownSpellIds`).
- Presence of Mind az Arcane Wrath cast idejét spórolja meg (cast − 1,5 mp GCD) a rotáció DPS-ével; Arcane Power +30% 15 mp-ig. Az Arcane Blast talent nélkül nincs javaslat (a WoWSims-lista arra épül).
- Nem számol vele: a mana (minden Arcane Charge +100% Arcane Blast ár, Evocation 10%-nál), a pull előtti Arcane Wrath, a területi rész, a trinketek, az arcaneFireFill lista.
- Teszt: `t_mage_rot.lua` (egy Arcane Wrath kézzel az átlagos charge-okkal, a Missile Barrage gyakorisága, maximális mana nélkül nincs számolva, Arcane Blast nélkül nincs lista).

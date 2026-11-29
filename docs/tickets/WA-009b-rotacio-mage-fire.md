# WA-009b · Rotációs javaslat: Mage – Fire

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 3. Rotációs javaslatok | M | közepes | új funkció | kész (2.41.0) |

**Előfeltétel:** [WA-006](WA-006-rotacio-keret.md), [WA-032c](WA-032c-talent-mage.md)  
**Erre épül:** nincs

## Cél

Mage – Fire: számításokkal alátámasztott rotáció a WA-006 keretében, a karakter szintjén elérhető képességekkel és rangokkal.

## Miért

A spec dönti el, mely képességek és talentek számítanak: két spec rotációja teljesen más lehet. A keret a kaszt modelljéből számol, ez a ticket a spec saját képességeit és szabályait adja hozzá.

## Teendők

- [ ] Fireball fő nukeként, Fire Blast és Scorch beszúrása; Ignite és Combustion a talentek szerint.
- [ ] Manaköltségvetés: hány harc fér bele egy ivásba.
- [ ] A talentek hatása csak akkor kerül a számításba, ha a Wowhead Forever vagy a WoWSims Forever motor igazolja; ami nem ellenőrizhető, az megfigyelés.
- [ ] A javaslat összevetése a harcaid mért arányaival; a különbség DPS-ben.
- [ ] Teszt a kaszt tesztfájljában ezzel a speccel; valódi naplón is, ha van ilyen specű harc.

## Elfogadás

- A Harc oldalon ennél a specnél megjelenik a "Javasolt rotáció", minden számmal és forrással.
- Más spec esetén ez a rotáció nem jelenik meg.

## Eredmény (2.41.0)

- `Rotation.lua` `FireMage`: a WoWSims `deepFire.apl.json` sorrendje 5 percen át lejátszva egy célponton (30 mp bemelegítés után): Pyroblast 3 Heating Up stacknél (−25% cast stackenként), Fire Blast amikor kész (Improved Fire Blast), Scorch amíg a Fire Vulnerability 5 stack alatt van vagy 5 mp-nél kevesebb van hátra, Arcane Blast, ha az Arcane Charge-ok lejárnának, Arcane Missiles Missile Barrage-ra, Fireball, ha a Fire Blast nem lesz kész közben, különben Scorch.
- Heating Up (400625): a Fireball/Scorch/Fire Blast nem periodikus critje egy stack, a talált Fire Blast még egy. Ignite: a crit sebzésének 40%-a 4 mp alatt egy görgetett égésben, módosító nélkül. Fire Power: a Fire Vulnerability, az Ignite, a Fireball és a Pyroblast égése, legfeljebb 4. A Fireball és a Pyroblast égését az új cast levágja.
- Combustion (11129): 1 stackkel indul, talált Fire ütésenként +1 (legfeljebb 10), 3 crit után vége, a 3 perc cooldown utána indul (`sim/mage/combustion.go`); az értéke a többlet critek × a crit többlete (fél ütés + az Ignite része), dinamikus programozással a stackekre és a critekre.
- A rangok sebzése a szinteden: alappont + szintenkénti növekmény a rang szintjétől az utolsó szintjéig (WoWSims Forever `sim/core/spelldata/spells_auto_gen.go`, `effect.go` AverageAt; a Wowhead Forever tooltip az utolsó szinten mutatja). A trainer rangjai számítanak; a könyves rang (Frostbolt XI, Fireball XII, Arcane Missiles VIII) csak akkor, ha a varázskönyvedben megvan (`Game.lua` `KnownSpellIds`).
- Nem számol vele: a mana (Evocation, mana gem, Master of Elements), a pull előtti Pyroblast, a területi rész, a trinketek és a faji cooldownok, a Frostfire Bolt lista (ffb).
- Teszt: `t_mage_rot.lua` (Fire Blast, Fireball, Pyroblast, Scorch kézzel, a Combustion szélső esete: minden ütés crit → pontosan 3 ütés, a könyves rangok, 40-es szinten Pyroblast és Improved Scorch nélkül, mért harcok: a részek összege a teljes különbség).

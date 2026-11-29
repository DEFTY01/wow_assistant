# WA-009c · Rotációs javaslat: Mage – Frost

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 3. Rotációs javaslatok | M | közepes | új funkció | kész (2.41.0) |

**Előfeltétel:** [WA-006](WA-006-rotacio-keret.md), [WA-032c](WA-032c-talent-mage.md)  
**Erre épül:** nincs

## Cél

Mage – Frost: számításokkal alátámasztott rotáció a WA-006 keretében, a karakter szintjén elérhető képességekkel és rangokkal.

## Miért

A spec dönti el, mely képességek és talentek számítanak: két spec rotációja teljesen más lehet. A keret a kaszt modelljéből számol, ez a ticket a spec saját képességeit és szabályait adja hozzá.

## Teendők

- [ ] Frostbolt rangonként (melyik rang éri meg manánként), Frost Nova, Cone of Cold.
- [ ] Shatter (fagyott célpont crit) a talentek szerint; pálca a harc végén.
- [ ] A talentek hatása csak akkor kerül a számításba, ha a Wowhead Forever vagy a WoWSims Forever motor igazolja; ami nem ellenőrizhető, az megfigyelés.
- [ ] A javaslat összevetése a harcaid mért arányaival; a különbség DPS-ben.
- [ ] Teszt a kaszt tesztfájljában ezzel a speccel; valódi naplón is, ha van ilyen specű harc.

## Elfogadás

- A Harc oldalon ennél a specnél megjelenik a "Javasolt rotáció", minden számmal és forrással.
- Más spec esetén ez a rotáció nem jelenik meg.

## Eredmény (2.41.0)

- `Rotation.lua` `FrostMage`: a WoWSims `frost.apl.json` sorrendje egy célponton: Ice Barrier a Frigid Powerért (1326891: +15% Frostbolt, Ice Lance, Cone of Cold 1 percig; a lista 3 mp-nél újra casteli), Cone of Cold 5 Winter's Chill stacknél, Ice Lance az utolsó Fingers of Frost töltetet elhasználó Frostbolt után (+300% fagyott célponton, Shatter crit), Frostbolt.
- Fingers of Frost (400647): a talált Frostbolt vagy Cone of Cold töltetet ad; bosst nem lehet rootolni, így csak ettől fagyott a célpont (WoWSims). Az Ice Lance spell power része 0,115 csak az 56-os szintű rangra (WoWSims EV-0171).
- A rangok sebzése a szinteden: alappont + szintenkénti növekmény a rang szintjétől az utolsó szintjéig (WoWSims Forever `sim/core/spelldata/spells_auto_gen.go`, `effect.go` AverageAt; a Wowhead Forever tooltip az utolsó szinten mutatja). A trainer rangjai számítanak; a könyves rang (Frostbolt XI, Fireball XII, Arcane Missiles VIII) csak akkor, ha a varázskönyvedben megvan (`Game.lua` `KnownSpellIds`).
- Presence of Mind a Frostbolt cast idejét spórolja meg (cast − 1,5 mp GCD), Arcane Power +30% 15 mp-ig, Cold Snap egy célponton semmit sem ad (a Cone of Cold a Winter's Chillre vár).
- Nem számol vele: a mana (Evocation, mana gem, pálca, Frost Channeling), a területi rész (Blizzard), a trinketek.
- Teszt: `t_mage_rot.lua` (Frostbolt, Ice Lance, Cone of Cold kézzel, a könyves Frostbolt, Fingers of Frost nélkül nincs Ice Lance, mért harcok: a részek összege a teljes különbség).

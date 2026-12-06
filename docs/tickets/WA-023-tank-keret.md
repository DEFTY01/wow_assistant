# WA-023 · Tank keret: kivédés, mitigáció, fenyegetés

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 5. Tankolás | L | alacsony | új funkció | részben kész |

**Előfeltétel:** [WA-022](WA-022-tank-naplo.md), [WA-032](WA-032-talent-hatas-keret.md)  
**Erre épül:** [WA-024](WA-024-tank-warrior.md), [WA-025](WA-025-tank-paladin.md), [WA-026](WA-026-tank-druid.md)

## Cél

Közös tankmodell és harcoldal a tank szerepű karaktereknek.

## Miért

A Protection warrior és paladin, a Feral (medve) druid most csak enchant-súlyokat kap.

## Teendők

- [ ] Mitigáció az armorból és a szintből, kivédés a defense-ből és az agilityből (Forever-képletek a motorból).
- [ ] Harcoldal: elszenvedett DPS, kivédés %, fenyegetés/mp becslés, halálok.
- [ ] Felszerelés: armor, stamina, defense súlya.

## Elfogadás

- Egy tank karakter Harc oldala a tank-mutatókat mutatja, forrással.

## Állapot (2026-12-06)

**Kész:** a Harc oldalon tank szerepnél (Protection warrior/paladin, medve druid, vagy kézzel választva) a „Tanking" rész: kapott sebzés másodpercenként, kivédés % (miss, dodge, parry, block, absorb az összes támadásból), a mitigáció által levett rész (blokkolt, elnyelt, ellenállt), crit és crushing, kivédések fajtánként, halálok (`C.TankReport`, `TankSection`). Pontszám nincs: tankolásra nincs bizonyítható viszonyítás.
**Hátra:** fenyegetés/mp (nincs ellenőrzött szorzó), mitigáció az armorból és a szintből és kivédés a defense-ből (Forever-képletek a motorból), tank felszerelés-súlyok.

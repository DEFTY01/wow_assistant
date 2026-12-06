# WA-022 · Harcnapló: elszenvedett sebzés és védekezés

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 5. Tankolás | M | alacsony | adat | részben kész |

**Előfeltétel:** nincs  
**Erre épül:** [WA-023](WA-023-tank-keret.md)

## Cél

A feldolgozó rögzítse a téged ért sebzést és a kivédéseket (dodge, parry, block, miss), a halálokat.

## Miért

A tankmodellhez ez az adat kell. Ma a feldolgozó csak a saját (és a pet) sebzését olvassa.

## Teendők

- [ ] A rád irányuló `SWING_DAMAGE`, `SPELL_DAMAGE`, `*_MISSED` események: összeg, elnyelt és blokkolt rész, kivédés fajtája.
- [ ] Fenyegetés-becslés a saját sebzésből és a fenyegetést adó képességekből (a szorzók a WoWSims Forever motorból, ha ellenőrizhető; különben mért adatként, szorzó nélkül).
- [ ] Feltöltő és `Fights.lua`: új `taken` mező.

## Elfogadás

- Valódi naplóból a téged ért sebzés összege egyezik egy kézzel ellenőrzött mintával.

## Állapot (2026-12-06)

**Kész:** a feldolgozó rögzíti a téged ért sebzést és a kivédéseket harconként (`fight.taken`: találatok, sebzés, blokkolt, elnyelt és ellenállt rész, crit, crushing, kivédés fajtánként; `fight.died`: a saját halálod). Forrás: csak hostile vagy semleges mobok (a saját csoportod és a barátságos források nem), a harc időtartamán belül (a harc vége után tickelő DoT nem számít). Valódi naplón ellenőrizve (a saját rogue-on, 215 harc): egy harc minden eseménye kézzel összevetve a naplósorokkal; a kivédések száma és fajtája pontosan egyezik, a találatok összege a harc határán a kezdőidő kerekítése miatt legfeljebb egy tickkel tér el.
**Hátra:** a fenyegetés-becslés (a szorzók nincsenek Forever-forrással ellenőrizve, ezért nincs), egy tank karakter naplója a végső ellenőrzéshez (a saját naplókban csak rogue és vadász van). A Fights.lua-ban az új mező az uploader újrafuttatása után jelenik meg.

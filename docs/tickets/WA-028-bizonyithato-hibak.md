# WA-028 · Új bizonyítható hibaszabályok

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 6. Referencia, szabályok, webapp | M | közepes | szabály | részben kész (2026-12-06) |

**Előfeltétel:** [WA-005](WA-005-aura-idovonal.md), [WA-006](WA-006-rotacio-keret.md)  
**Erre épül:** nincs

## Cél

Az aura-idővonalra és a rotációs számításokra építve új, bizonyítható hibaszabályok, kasztonként.

## Miért

Most három bizonyítható hiba van (kevés combo pontos Eviscerate, manaital teli manánál, rage-túlcsordulás Bloodrage/Charge után). Minden más megfigyelés, mert a döntés pillanatának állapota nem látszott.

## Teendők

- [ ] Jelöltek: Slice and Dice lejárt, miközben volt combo pont és energia; nem sebző seal fent a harc egészében; a DoT újrarakása, mielőtt lejárt volna (a felülírt tickek a naplóból).
- [ ] Minden szabályhoz: Forever-forrás (Wowhead vagy a motor kódja), a pontos feltételek, és az esetek listája időponttal, mint az Eviscerate-nél.
- [ ] Ahol egy feltétel nem látszik, az megfigyelés marad, és ezt a tanács megírja.

## Elfogadás

- Minden új hibaszabály valódi naplón ellenőrizve, hamis pozitív nélkül.

## Állapot (2026-12-06)

**Kész: Serpent Sting korai újradobása (vadász).** A parser a napló `SPELL_AURA_REFRESH` eseményeiből rögzíti, mennyi ideje futott a DoT az újradobáskor (`fight.dotRefresh`, csak ha a kezdete ugyanabban a harcban látszik, megszakítás nélkül). Hiba, ha legalább 3 újradobásnál még legalább 5 s hátravolt a 15 s-ból. Szabály (`dotEarly`): egy újradobott DoT teljes időtartama újraindul, és a Serpent Sting tickjei tickenként olvassák a támadóerőt, tehát a korai újradobás csak a hátralévő időt dobja el, és GCD-be meg manába kerül. Források: WoWSims Forever d5144855 `sim/core/dot.go` (Dot.Apply), `sim/hunter/serpent_sting.go`; Wowhead Forever spell=1978.

**Valódi naplón ellenőrizve** (a saját vadász 597 harcán, 77 újradobás): mind a 77 esetnél a harc közben mért eltelt idő 1 és 14 s között van (egy sem éri el a 15 s-ot), és a két esemény között látott periodikus sebzések száma 75 esetben pontosan az eltelt idő/3 egész része, 2 esetben eggyel kevesebb (a tick épp a határon). Ebből 65 esetben maradt volna legalább 5 s. Az ellenőrzéshez külön, a parserbe nem épített szkriptet használtam. Az eredmény a Fights.lua újragenerálása után (uploader futtatása) jelenik meg a Harc oldalon.

**Megvizsgálva, de nem hibaszabály: Slice and Dice lejárt.** A valódi naplón (a saját rogue-on, 108 lejárat) látszik, hogy a lejárat után mikor volt combo pont és energia, de az, hogy az SnD akkor jobb volt-e, mint a következő lépés, a harc hátralévő hosszán múlik, ami a döntés pillanatában nem látszik; az Eviscerate-szabállyal ellentétben itt nincs „ugyanannyiba kerül, több sebzés" érv. Ezért megfigyelés marad (a meglévő „Slice and Dice is rarely up" is az).

**Hátra:** nem sebző seal egész harcon át (paladin; nincs paladin napló az ellenőrzéshez), többi DoT (Warlock, Priest, Druid: csak ha az időtartamuk Forever-forrással ellenőrzött).

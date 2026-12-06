# WA-029 · Webapp: a kasztmodellek és a játék közötti különbség

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 6. Referencia, szabályok, webapp | M | alacsony | döntés | kész (2026-12-06) |

**Előfeltétel:** nincs  
**Erre épül:** nincs

## Cél

Eldönteni, hogy a webapp harcoldala és coachja kövesse-e a játékbeli kasztmodelleket.

## Miért

A D10 szerint a játék és a webapp ugyanazt mutatta. Azóta a druid, warlock, mage, warrior, priest és paladin modellje csak Lua-ban létezik; a `src/` nem ismeri őket.

## Teendők

- [ ] Felmérni, mi tér el (`src/combat.ts`, `src/coach.ts`, `src/gear.ts` a Lua-modellekhez képest).
- [ ] Döntés: átírjuk TypeScriptre, a webapp csak a játék eredményét mutatja, vagy a webapp harcoldala megszűnik.
- [ ] A döntés a `DECISIONS.md`-be.

## Elfogadás

- Írásos döntés, és ha átírás, akkor külön ticketek kasztonként.

## Megjegyzés

A web-app-convert-wowhead munkamenet a webappon dolgozik; egyeztetni kell vele.

## Felmérés (2026-12-06)

**Méret.** A webapp harcoldala és coachja összesen kb. 575 sor (`src/combat.ts` 435, `src/coach.ts` 140), és **csak rogue-t ismer**: a `coach.ts` finisher- és builder-listája rogue-é (Eviscerate, Slice and Dice, Sinister Strike, Backstab), a `model.ts`-ben nincs kasztnév. A játékbeli oldalon kasztonként külön modul van (Mage, Warrior, Hunter, Shaman, Druid, Warlock, Priest, Paladin kb. 400–600 sor, Model.lua 1100, Rotation.lua 5000, plusz a gyógyító és tank rész).

**Mi tér el.** (1) A játék kilenc kaszt modelljét számolja (várható DPS, talent- és szintkalibráció, rangonkénti kalibráció, rotáció, gyógyító és tank oldal), a webapp egyet sem. (2) A modellek a játékkliens adatából dolgoznak (talent fák, `GetSpellBonus*`, spellbook, felszerelés), amihez a Worker oldalon nincs hozzáférés; a szerver csak a feltöltött pillanatképet és a harcokat látja. (3) A D10 feltevése („ugyanazt mutatja") ma már csak a rogue-ra igaz.

**Talált hiba a webappon (nem rogue karakternél).** A `src/combat.ts` tanácsai nem szűrnek kasztra: bármelyik kasztnál, ha nincs „poison" nevű sebzés, 20-as szinttől 120 s harc után a „Nincs méreg a fegyvereiden" tippet adja (vadász, mage, warrior stb. is megkapja), és az energiával, finisherrel kapcsolatos részek is rogue-feltevésre épülnek. A szöveg azt is mondja, hogy a Forever-feltételt nem ellenőrizte; a játékbeli szabály (`poison20`) azóta ellenőrzött.

## Lehetőségek

1. **Átírás TypeScriptre kasztonként.** Kilenc modell (kb. 10 000 sor Lua) kétszer karbantartva, és a kliensadat (talent, spellbook) hiányzik a szerverről, tehát csak egy gyengébb másolat lenne. Ellentmond az elsődleges szabálynak (bővíteni és javítani a meglévőt, nem újat csinálni).
2. **A webapp a játék eredményét mutatja.** Az addon az összesítőt (HPS, DPS, tanács) a pillanatképbe írja, a webapp megjeleníti; a webapp saját kasztmodellt nem számol. Új szinkron mező és nézet kell hozzá.
3. **A webapp harcoldala csak a nyers adatot mutatja, a coach rogue-ra korlátozva.** A legolcsóbb: a rogue-specifikus tanácsokat kasztra szűrni (a rossz „méreg" tipp is eltűnik), a többi kasztnál csak mért adat (sebzés, képességek, találati arányok) és egy sor, hogy a tanács a játékban van. Ez javítás, nem új funkció.

## Javaslat

A 3. lehetőség **most**, mert hibát javít és a legkisebb; a 2. csak akkor, ha a webappon is kell kasztonkénti tanács. Az 1. ne. A D10 szövege pontosításra szorul: „rogue-ra igaz". A webapp forráskódját a web-app-convert-wowhead munkamenet kezeli, ezért a `src/` módosítását nem kezdtem el; a döntés után azzal egyeztetve.

## Döntés (2026-12-06)

A tulajdonos: a webappon elég a rogue coach, mert csak ő használja a webappot; a kasztonkénti coach a játékban marad. Rögzítve: `DECISIONS.md` D19. A `src/` nem változott. A kasztra nem szűrő tanácsok (pl. a "Nincs méreg") ismert hiányosságként maradnak, külön kérésre javítható.

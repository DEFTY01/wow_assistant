# WA-042 · Writ leadási zónák

| Fázis | Méret | Prioritás | Típus | Állapot |
|---|---|---|---|---|
| 7. Craftsman's Writs | S | közepes | adat | kész |

**Előfeltétel:** WA-038

## Cél

A Writs fül mutassa, melyik zónában kell leadni az adott writ questjét, és az oszlop szerint rendezni is lehessen.

## Miért

A felhasználó kérte (2026-12-06). A Forever tooltipek nem tartalmazzák a leadás helyét; a Wowhead oldalai a gyors lekérésre „Human Verification” oldalt adtak (nem kerüljük meg). A telepített Forever Courier 1.10.2 adatfájlja a közösség által gyűjtött zóna-térképazonosítót (uiMapID) tartalmazza; a felhasználó kifejezetten kérte, hogy innen vegyük át.

## Teendők

- [x] `scripts/import-writ-zones.mjs`: a telepített Courier `Data.lua`-jából csak a quest → térképazonosító párokat veszi (129 / 150 ismert, 29 térkép); `data/writ-zones.json` (nincs gitben).
- [x] `scripts/build-writs.mjs`: a térképazonosító a `Writs.lua` sorainak 8. mezője (0 = ismeretlen).
- [x] `WritList.lua`: a zóna neve a játéktól (`C_Map.GetMapInfo`, a játék nyelvén), Zone oszlop (rendezhető), sor alatti sor, tooltip.
- [x] Sorrend a leadás helyénél: a quest térképjelölője, a legutóbb megjegyzett leadás, az adat.

## Elfogadás

- Teszt (t_writs) zöld; a 21 ismeretlen zónájú writnél a „térkép jelöli” üzenet marad.

# Waystone: adventurer's companion

Name and CurseForge texts of the addon (WoW Assistant until 2.3.1). "WoW" in an addon name uses
Blizzard's trademark; CurseForge asks authors not to, so the public name drops it. The folder, the
saved variables and the Lua globals keep the WowAssistant name, so saved data, the uploader and the
MCP need no change.

- **Name:** Waystone
- **Full title:** Waystone: Adventurer's Companion
- **Slash commands:** `/wa`, `/waystone` (and the old `/wowassistant`).
- **Logo:** `waystone-logo.svg` (source), `waystone-logo.png` (512×512, for CurseForge);
  in game `addon/WowAssistant/Media/Waystone.tga` (128×128): addon list icon and minimap button.

## Summary (CurseForge's one-line field)

Plan your leveling, read your fights, sort your gear and turn crafts into gold, all in one window.

## Description

Paste this into the project's description (CurseForge accepts Markdown).

```markdown
# Waystone: Adventurer's Companion

**Plan your leveling, read your fights, sort your gear and turn crafts into gold, all in one window.**

Waystone is a companion for the long road to max level. Type `/wa` and one window brings together
what you would otherwise piece together from spreadsheets, websites and a handful of other addons.
Everything is worked out inside the game, from your character's stats, gear, talents and spec, your
recorded fights, and what the auction house shows right now. Every number says where it comes from.
It wears its own **Runestone** look: dark slate with a rune-blue edge.

## Features

Every page is split into tabs, with its key numbers on top.

### A damage model for every class
- All nine classes have their own damage model, built from your current stats, gear, **talents** and
  **spec**. It tells you which spec you are in and how it knows.
- Your recorded fights **calibrate** the model: fights close to your current level count the most.
- Numbers come from the game, your own fights and Forever's game data.

### Combat page
- Every fight is recorded: damage, DPS, the abilities you used and a **combat score** (S to D).
- A raid-log style damage breakdown for your class, casts per minute, buff and DoT uptimes, and
  cooldown usage.
- The **aura timeline** remembers when your buffs and your debuffs on the target went up and down.
- **Suggested rotation**: the order to use your abilities in as a row of spell icons, with pro tips and
  the DPS the model expects from it. Rogue, mage, hunter and warlock (all specs), Arms and Fury warrior,
  Elemental and Enhancement shaman, Retribution and Protection paladin, Shadow priest, Balance and Feral
  (cat) druid.
- **Healers** (Discipline and Holy priest, Restoration druid and shaman, Holy paladin): every heal you
  have, calculated at your level with your healing power and talents, and which one to use when.
- Advice only calls something a mistake when your fight data and a rule checked for Forever prove it.
- Hunters: your pet's damage counts as yours.

### Talents
- An **in-game talent calculator** (`/wa talents`): your trees, a plan, and what every talent is
  worth in DPS with your current gear.
- The most valuable next point, and how your plan compares with your current talents.
- Dual spec: load either talent set into the plan.
- A **recommended leveling path** for every spec, from level 10 to 60, with a level slider.
- Checks that the talent data matches the game (`/wa talent`).

### Plan and gear
- **Plan**: what to buy and what to do next, from your level, gold, skills and class.
- **Only your class's spells**, and the ones a quest or an item teaches: which quest, where it
  starts, or who sells the book, for your side and race only. What the quest asks
  for, how many you have, and what the rest costs on the AH or at a merchant.
- **Gear**: what is worth replacing and which dungeon or quest drops the upgrade, scored with your
  class's damage model. Only what your class may use, from dungeons meant for your level; a weapon
  type you have not learned yet comes with the weapon master who teaches it.
- **The armor type you wear comes first**: mail for a shaman from level 40, plate for a warrior, and
  so on. A lighter piece shows only when it is clearly stronger (8 item levels).
- **Enchants** that suit your role, for every class.
- **Stones, oils, poisons, kits and scopes** for what you wear, by your role and weapon type, with AH prices.
- **Item levels**: every gear tooltip and every slot of the character window shows the item's level,
  and the Gear page shows your average item level (the game's own number) and each worn item's.

### AH → vendor: gold from merchants
A view of the main window (`/wa vendor`, or the button at the auction house) with two tabs, both living on the same
auction house prices. The scan **starts by itself** a few seconds after you open the auction house
(turn it off in Options or with `/wa ah auto off`); the **Scan the AH** button on the auction house and
the **Full AH scan** button on top start it by hand and show where it stands.
**One rule with every addon that scans the auction house** (Auctionator, Profession Master and the
rest): the server sends one full list every 15 minutes, for all addons together, so Waystone never
asks while a list is here or on its way, and reads that list instead.
The scan works about 10 milliseconds of each frame and loads items in small turns, so the game keeps
running smoothly while it reads tens of thousands of auctions.
Merchant sell prices come straight from the game client, so they are always exact.
The lists show as many rows as fit the window, with a scroll bar.

**Craft & sell**: which craft brings the most gold when you sell it to a merchant?
- Set how many times you craft (1, 5, 20 or **Best batch**). The costs, the vendor income and the net
  profit follow the number, because buying more reagents pulls in dearer listings.
- Prices come from **live auction house listings**: open the tab at the auction house and it checks
  the reagents of the 10 best crafts of **every profession**.
- Your own auctions are left out, and prices older than an hour are marked.

**Buy & resell**: auctions below the merchant price.
- One full auction house scan finds every auction that sells for less than a merchant pays for it.
  Buying on the auction house has no fee, so the profit shown is exact. Gear is priced by its own
  link, random-suffix variants included.
- Click an item: it is searched again, and **Buy** takes only what is still there and still pays,
  one click per purchase, never more than your gold covers. Stackable items are bought only at the
  total the game quoted and you confirmed.
- At a merchant, **Sell AH buys** sells exactly the stacks you bought this way. Your result counts
  only what you really sold.

### Professions
- The cheapest route to the next skill cap, with a shopping list.
- Reads the recipes you know from the profession window.
- **Where each rank is learned**: Apprentice to Artisan for every profession, with the quest or
  the book when the trainer does not teach it, where to get it and what it costs. Your professions,
  skill and rank are read from your character.
- **Where each recipe comes from**: the merchant on your side and its price (gold, or the currency
  or items it asks for), the mobs that drop it, or the quest that gives it and what it asks for.
- **On the AH**: what each of your crafts brings on the auction house after the 5% cut (or from a
  merchant, when that pays more), with the materials for one craft and the profit.
- **Auction house prices in item tooltips**, and what one craft brings for an item you make
  (`/wa ah tooltip off` hides them).

### Hunter pets
- **Your pet**: family, level, training points, happiness and the ranks it knows.
- **What to teach next**, and which beast to tame to learn it (where and at what level).
- **Best pet for your level** and a searchable **bestiary** of every tameable beast.

### Session bar
A thin, fixed-width strip with this session's playtime, XP and gold per hour, your gold goal and free
bag slots. Pick what it opens in Options: **Minimal** (the strip alone), **Detailed** (experience, the
gold account, goals, graphs) or **Loot** (what your group looted, with Need or Greed, fading out).

### Farming
- **A loot log**: which mob, chest or node dropped what, where, and how much coin.
- **The Farming page** (`/wa loot`): gold farmed per hour, every item that dropped (merchant and AH
  price, where it dropped most, from what), every zone's coin, loot and XP per hour, and the last
  loot windows.
- **Roll window**: who needed, greeded and rolled what, with the winner, on screen as the group rolls.
- **Group rolls**: who took each rolled item and how (Need or Greed, the winning roll).
- **Group loot as floating text**: in a party or raid, who looted what rises on the screen, the name
  in its class color (`/wa lootfeed`).

### Chronicle
A journal of your character's milestones week by week, with an optional weekly guild list.

### Options
Everything a command switches is in **Options** too, inside the main window (`/wa options`, the gear on the main
window, Ctrl-click on the minimap button, or Waystone in the game's AddOns settings): language,
window style, the minimap button, the combat log, the session bar and its goals, the group loot text,
Chronicle sharing,
the auction house scan and tooltip prices, and the tools. Each control's tooltip names its command.

### Also
- **English**, with a **partial Hungarian translation** (newer texts show in English): the EN/HU
  button next to the window's close button, or `/wa lang en` / `/wa lang hu`.
- Minimap button (left click: main window, right click: AH → vendor, Shift-click: session bar,
  Ctrl-click: options). It is listed in the addon compartment too.
- Search box on every page.
- **Shift + left click** an item in Waystone's windows to search for it on the auction house at once.
- Every window resizes from its bottom right corner and keeps its size; long pages and lists scroll.
- Three window styles: **Runestone** (the default), the game's gold frames, or a plain flat look
  (`/wa style rune | wow | flat`).

## Commands

| Command | What it does |
|---|---|
| `/wa` or `/waystone` | Main window |
| `/wa options` | Options: every setting in one window |
| `/wa plan`, `/wa combat`, `/wa gear`, `/wa prof`, `/wa pet`, `/wa loot` | Open one page |
| `/wa talents` | Talent calculator |
| `/wa vendor` | AH → vendor, Craft & sell: what to craft for a merchant |
| `/wa flip` | AH → vendor, Buy & resell: auctions below the merchant price |
| `/wa ah` | Full auction house scan (at the auction house) |
| `/wa ah auto on \| off` | Scan when the auction house opens |
| `/wa ah tooltip on \| off` | Auction house prices in item tooltips |
| `/wa log` | Combat log on or off |
| `/wa sbar ...` | Session bar: goal, advice, zones, summary, history, lock, scale, hide, show, view |
| `/wa rollwin [on \| off \| test]` | The group roll window |
| `/wa ilvl [on \| off]` | Item levels on tooltips and the character window; alone: your average item level |
| `/wa lootfeed on \| off` | Who in your group looted what, as floating text (also: self, quality, test, move) |
| `/wa azc ...` | Chronicle: share on or off, sync, week |
| `/wa lang en \| hu` | Interface language |
| `/wa minimap show \| hide \| icon` | Minimap button |
| `/wa style rune \| wow \| flat` | Window style |
| `/wa help` | Every command |

## Good to know
- Made for **Forever**: its numbers, not Classic's.
- The interface is **English** by default; Hungarian is one click away.
- Your data stays on your computer, in the game's saved variables.

## Feedback
Found a bug or have an idea? Leave a comment or open an issue.
```

---

## Összefoglaló (magyarul)

**Waystone**: kalandozótárs. Tervezd meg a szintlépést, nézd vissza a harcaidat, rendezd a
felszerelésed, és csinálj aranyat a szakmáidból, egyetlen ablakban.

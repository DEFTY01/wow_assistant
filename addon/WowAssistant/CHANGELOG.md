## 3.2.3

- **Changed:** guild members on the world map are round dots in their class colour with a 1 pixel black edge, and they keep the same small size on screen when you zoom the map in, so they no longer cover what is under them.

## 3.2.2

- **Fixed:** the full auction house scan stored wrong prices for items the game had not loaded yet: such an auction gave the whole stack's price as the price of one (Elixir of Firepower: 699 copper instead of 35). These auctions are now read once their item data is in, as Auctionator does; keep the auction house open while the scan says it waits for item data.

## 3.2.1

- **Fixed:** the battleground invite countdown could stay away: it now also looks every half second on its own, keeps looking while the invite has no time yet, and always reads the first three queue slots.
- **New:** what the game said about your queue slots is kept (last 30 changes) in the saved variables, to find the cause if the countdown still does not come up.

## 3.2.0

- **New:** a Role dropdown (Automatic, Damage, Tank, Healer) on the Plan and Gear pages, in the options and as /wa role. A Feral druid (or any tank) who picks Tank gets upgrades valued with the tank stat weights (stamina, armor, defense, dodge, strength, agility, attack power, crit, hit, weapon DPS), in EP, with stamina, armor and defense shown on the cards.
- **New:** guild members who run Waystone can show up as dots on your world map (name and class colour on hover). Sharing your own position is off until you turn it on (options, /wa map share on); it sends the map and coordinates at least every 30 seconds, never inside an instance. /wa map show on | off hides the dots.
- **Fixed:** the Gear page of a tank with nothing equipped no longer shows an endless gain.

## 3.1.0

- **New:** the Plan and Gear pages list upgrades from every source: dungeon drops, quest rewards, vendors, reputation vendors, world drops, rare NPC drops, crafted items, auction house offers and what you already own. Items carry their side, class and level; reputation items you have not earned the standing for are left out.
- **New:** filters on both pages, all dropdowns, with a Reset filters button: source, dungeon, slot, and when a dungeon counts (entry, middle or top of its level range). The same switches are in the options and in /wa filter.
- **New:** a Difficulty column: where your level stands in a dungeon's range (below, lower half, upper half, above).
- **New:** a countdown for battleground invites, with the game's own countdown tick for each of the last 10 seconds (/wa bg, options).
- **Improved:** in the Writs tab a click on a row checks the writ's and the items' price at once, so the first click on a buy button buys; the checked price expires after a minute.
- **Improved:** while a purchase is being decided, background auction searches stand back.

## 3.0.2

- **Fixed:** with Waystone as the only addon, the Plan, Combat, Gear, Professions, Farming and Session pages showed an error.
- **Fixed:** for the same players, known spells and temporary weapon enchants were not detected.

## 3.0.1

- **Fixed:** the Group rolls window showed every going roll twice (once from the chat, once from the Loot History); now one row per item.

## 3.0.0

The biggest update so far: the Combat page now knows healers and tanks, the models learn from your fights by spell rank, the new Writs tab buys and ranks Craftsman's Writs, and Options and the auction house got a lot of work.

### Combat
- **Healer Combat page**: healing per second, overheal, mana per second and healing per mana from your own fights, each heal in a row with the one-line advice. Power Word: Shield shows as an absorb row (all 10 ranks); Lay on Hands, Swiftmend and Healing Stream Totem have their own tips.
- **Tank Combat page**: damage taken per second, avoidance and mitigation, crit and crushing blows taken, the kinds of damage that hit you, and your deaths, all from the log.
- **Role buttons** on the Combat page (Damage, Healer, Tank): the role follows your spec, and you can set it by hand.
- **Calibration by rank**: the log keeps hits per spell id, and the models use the rank you have now. Covers Smite, Holy Fire, Shadow Bolt, Wrath, Starfire, Mortal Strike, Bloodthirst, Slam, Overpower and Execute, besides the earlier ones.
- **Serpent Sting put up again too early** is now a proven mistake: it is shown only when the log has the refresh events that prove it.
- **Healer talents** count in the numbers (Holy Shock, Penance, Prayer of Mending, Wild Growth, Riptide, Illumination ranks), and the priest healing crit is fixed.
- The hotfixes of 1, 4 and 7 December 2026 are in (hunter, rogue, shaman and priest talents, health per stamina).
- The reference-simulation row says what it is: not wired into the addon.

### Craftsman's Writs
- **New Writs tab**: every writ ranked by cost per reputation. Buy buttons under the first row buy the writ and its items in one step a click, with the live price of the clicked row; the addon measures the reputation and the coin pouch of the first hand-ins.
- Sorting by every column, and a **Zone column**: where the quest is handed in (129 of 150, named by the game).

### Auction house
- Your own searches and posts come first; there are no automatic price searches. "AH scan on opening" off stops the automatic live price searches too.
- With the auction house open, long jobs run in a short 4 ms slice and item data loads at 200 a second, so the game stays smooth.

### Options and loot
- **Options in tabs**: General, Chronicle, Auction house, Session bar, Windows and tools.
- Bought and mailed items are no longer listed as loot.
- Heroic Strike 9 and Flame Shock 6 count only when you have learned them.

### Behind the scenes
- The old SessionBar and AzerothChronicle folders are gone; Waystone is the only addon.
- Unused code and strings removed.
- New fight data appears after you run the uploader once (spell ids, damage taken, refreshes, deaths).

## 2.43.0

- **Pages in tabs**: Plan, Combat, Gear, Pet, Professions, Talents and Farming are split into tabs; the key numbers stay on top.
- **Gear**: the next upgrade of each slot as small cards.
- **Talents**: Import / Export has its own tab.
- **Session page** (was the "Session bar" entry): summary, advice, your zones and earlier sessions, with show/hide for the bar.
- **Options**: group loot and the roll window are part of the Session bar section; long labels fit.
- **Roll window**: finished rolls fold into one line after 30 s; click a line to open or fold it.
- **Your own loot**: every item (every quality) and looted money show in the session bar's loot view and the floating text, also when you are not in a group.
- **Healer specs** (Discipline, Holy, Restoration druid and shaman, Holy paladin): each heal calculated at your level with your healing power, crit and talents - healing, per second, per mana, and which one when. A calculation, not a fixed rotation.
- **Feral rotation**: counts Shifting Power (from your mana and fight length) and Omen of Clarity (when you have it).
- **Mage and hunter**: the damage model uses the Forever spell numbers (Frostbolt and Fireball at your level, book ranks only if learned; Arcane Shot, Multi-Shot, Aimed Shot, Raptor Strike, Serpent Sting).

## 2.42.2

- Fixed: the arrows and stars that showed as empty boxes in titles and column headers.

## 2.42.1

- **Everything in one window**: Options, AH → vendor and Chronicle now open inside the main window, in place of the page.
- **Fixed:** with an empty loot list, the session bar's arrow and resize corner no longer overlap.
- Session bar: free bag slots show as a bag icon and a number, yellow from 10, red under 5.

## 2.42.0

- **New session bar**: one block with its panel. **Minimal** is one thin strip (level progress on top, gold goal below); **Detailed** is an account book (experience, gold, goals, graphs); **Loot** shows who got what, how many, and the Need or Greed.
- The bar has a **fixed width**: nothing moves as the numbers change. The loot view is a clean list that fades out (15 s to 1 min, or while in the group) and shows only in a group.
- The view is chosen in **Options**; the switch under the bar is off unless you turn it on there. The roll window, the floating group loot and its direction have their own switches.
- **Shadow priest rotation**: Shadow Word: Pain, Devouring Plague, Mind Blast, Shadow Word: Death, Starshards, Mind Flay. Racial spells count only when your spellbook has them.
- **Balance druid rotation**: Moonfire, Insect Swarm, Wrath, and Starfire on Eclipse charges.
- **Feral (Cat Form) rotation**, simplified: Rake, Rip, Ferocious Bite, Shred or Claw.
- The pages no longer name outside sources.
- The new texts are **English**; the Hungarian translation is **partial** now and says so.
- Not in it yet: Discipline and Holy priest, Restoration druid and shaman, Holy paladin.

## 2.41.1

### New
- **Roll window**: who needed, greeded and rolled what, with the winner. It opens by itself on a group roll; test it with the button in Options or `/wa rollwin test`.
- **Session bar views**: Minimal; Detailed (experience, the gold account, goals, graphs); Loot (what your group looted, floating under the bar). Click the View line, or `/wa sbar view min | detail | loot`. The bar always opens downwards.
- **Group loot direction**: top to bottom or bottom to top (Options, `/wa lootfeed dir up | down`).
- **Item level on the pictures** can be turned off on its own (`/wa ilvl icons off`); the tooltip keeps it.
- **Creature names from Wowhead Forever** come with the addon, so a corpse in a dungeon has its exact name.
- **Profession ranks** moved to the Professions page: Apprentice to Artisan in one list, specializations and quest or item recipes in their own.

### Fixed
- **Your whole gold counted as loot** after logging in (loot log and session bar). A wrong entry of 10 gold or more is taken back out of the loot log.
- **Wrong and missing mob names**: no more guessing from the last kill, no more "NPC" and a number.
- **Wrong "off spec"** on group rolls: now only the client's Loot History says it.
- **One drop listed twice** in "Group rolls".
- **"unknown target"** for dungeon fights.
- **Runes are gone**: the "Engrave ..." entries are not part of Forever.

## 2.41.0

The Suggested rotation on the Combat page now covers all three rogue specs (Assassination and Subtlety join Combat), the Arms and Fury warrior, all three mage, hunter and warlock specs, the Elemental and Enhancement shaman and the Retribution and Protection paladin. Priest and druid are not in it yet.

- **Assassination**: Mutilate with a dagger in both hands (otherwise Sinister Strike, or Backstab when it gives more), Slice and Dice at the best number of points, Eviscerate at 3 or more points after Mutilate (5 after a one-point builder), Rupture where the WoWSims list uses it (with Blood Splatter), and what one Cold Blood is worth. Mutilate's +20% counts only when your fights show Deadly or Wound Poison.
- **Subtlety**: Hemorrhage or Backstab, whichever gives more (Backstab needs a dagger and the target's back), Ghostly Strike on cooldown when it pays, Rupture with Hemorrhage's +15% and Serrated Blades, the combo points Boot Knife adds to Shank, and Death Mark: what it stores in its 6 seconds and its cap. With the Death Mark talent there is no Eviscerate, as in the WoWSims list.
- **Arms and Fury warrior**: a rage budget. Rage comes in from your white hits (rage.go: 3.46 × weapon speed a landed hit, 4.5 × with a two-hander, a crit twice, the off hand half) and from Unbridled Wrath, Anger Management, Bloodrage, Reckless Swings and Improved Berserker Rage; the WoWSims list is played out every 0.1 s on that income, so the cheaper abilities fill the gaps while Mortal Strike or Bloodthirst waits for rage.
- **Arms**: Overpower when the target dodged (or Bloodthrill opened it), Mortal Strike, Slam (with Improved Slam right after Mortal Strike and the swing not held; without it right after a swing, its held swing priced in), Rend kept up, Spearing Strike, Execute in the last 20%, Heroic Strike at 90 rage only without Improved Slam, as in the WoWSims list.
- **Fury**: Execute first in the last 20%, then Whirlwind, Bloodthirst and Heroic Strike at 40 rage (70 with a two-hander, the fury_2h list); what one Death Wish is worth.
- The rage note says where each point goes: the list's abilities, Heroic Strike (its cost and the white rage of the swing it replaces), and what goes over 100 and is lost.
- **Mage ranks at your level**: a spell's damage is its rank's base points plus its gain per level from the rank's level up to its last level (the WoWSims spell data; Wowhead's tooltip shows it at the last level). The trainer's ranks count; a book's rank (Frostbolt XI, Fireball XII, Arcane Missiles VIII) counts once your spellbook has it, and the row says so.
- **Frost**: Frostbolt, Ice Lance right after the Frostbolt that uses the last Fingers of Frost charge (+300% on the Frozen target, Shatter's crit), Cone of Cold at 5 stacks of Winter's Chill, and Ice Barrier kept up for Frigid Power (+15% to Frostbolt, Ice Lance and Cone of Cold). A boss cannot be rooted, so Fingers of Frost is the only way the target is Frozen, as in WoWSims.
- **Fire** (the WoWSims deep Fire list): Pyroblast at 3 stacks of Heating Up, Fire Blast whenever it is ready, Scorch for 5 stacks of Fire Vulnerability, Arcane Blast for its Arcane Charge, Arcane Missiles on Missile Barrage, Fireball. Ignite rolls 40% of every Fire crit into one burn, Fire Power counts your Fire effects on the target, and the Fireball and Pyroblast burns end when a new one lands. Combustion says how many hits one use lasts and how many crits it adds.
- **Arcane** (the WoWSims Arcane list): Arcane Missiles on Missile Barrage, Arcane Wrath on cooldown (5% of your maximum mana counts as its spell damage), Fire Blast, Arcane Blast; every Arcane Charge gives 12% of your Intellect as spell damage to every school.
- Presence of Mind is worth the time it saves on its spell's cast, Arcane Power its +30% for 15 s. Mana is not in the mage calculations: the notes say what that leaves out (Evocation, the mana gem, the wand).
- Each row names its Wowhead Forever spell and the formula behind it (WoWSims Forever). With recorded fights the measured column sits beside the suggestion, and the per-ability gaps add up to the whole difference.
- The talent calculator says which rogue talents the Suggested rotation counts: Puncturing Wounds, Opportunity, Blood Splatter, Serrated Blades (its Rupture part), Mutilate, Hemorrhage, Ghostly Strike, Boot Knife, Death Mark, Cold Blood and the Death Mark part of Coup de Grace. Openers from Stealth, Expose Armor, Kidney Shot, Premeditation and Preparation say why they are not in it.
- The talent calculator says which warrior talents the Suggested rotation counts: Improved Heroic Strike, Improved Rend, Improved Overpower, Anger Management, Spearing Strike, Bloodthrill, Improved Slam, Mortal Strike, Improved Bloodrage, Unbridled Wrath, Reckless Swings, Improved Execute, Improved Berserker Rage, Death Wish, Improved Whirlwind, Bloodthirst and the rage part of Dual Wield Specialization. Charge, stance changes, Thunder Clap, Sunder Armor, Battle Shout, Lingering Rage and Focused Rage (its Wowhead Forever text does not say which abilities it covers) say why they are not in it.
- The talent calculator says which mage talents the Suggested rotation counts: Incineration, Pyroblast, Improved Fire Blast, Improved Scorch, Heating Up, Fire Power, Combustion, Ice Lance, Shatter, Improved Cone of Cold, Winter's Chill, Cold Snap, Fingers of Frost, Ice Barrier, Missile Barrage, Arcane Impact, Arcane Blast, Arcane Wrath, Presence of Mind, Arcane Power and the arcane crit part of Arcane Mind.
- **Group rolls**: when a roll ends, the loot feed shows the item, who took it and how, with the game's own Need or Greed button art and the winning roll ("Priest's Mace » Jaina  Need 87"), or that everyone passed. The winner's "receives loot" line right after is folded into it. It comes from the client's roll chat lines and, where the client has it, its Loot History; the two are one entry. The Farming page keeps the last 60 under "Group rolls: who took what"; hover a row for everyone's pick. `/wa lootfeed rolls on | off`, also in Options → Group loot.
- **Recommended leveling path** on the Talents page: for every class and all 27 specs the leveling talent order of the Forever sites' guides (Mobalytics, Icy Veins, Method.gg, Kami Labs, as kami-labs.fr lists them), one point a level from 10 to 60. A level slider (or ‹ ›, or My level) shows the trees at that level with the point of that level glowing gold and the next one green; the whole path runs above them as a chain of talent icons with their names and levels. Click a step or a talent to jump to its level, load any level or the whole path into the plan, and see where your talents at your level differ from the path. The spec starts at the tree you have the most points in. Every point was checked against Wowhead Forever's talent data with the game's rules (ranks, the points a row needs, prerequisites).
- **Hunter rotations** for Beast Mastery, Marksmanship and Survival, from the WoWSims Forever turret lists: Auto Shot all the time (it shoots through your casts), Hunter's Mark, Serpent Sting when it is not on the target, Arcane Shot, Aimed Shot on cooldown; Beast Mastery with the Summon Hawk talent casts hawk, hawk, Arcane Shot (they share a 6 s cooldown), Marksmanship and Survival fill the gaps with Sniper Shot when they have the talent. Every rank for your level with its WoWSims numbers, Hunter's Mark's attack power, Improved Arcane Shot, Lone Wolf, Barrage and your quiver in it, Rapid Fire as a cooldown, your fights beside it, the spell icons and tips (no ammo, Serpent Sting, the hawk order, Sniper Shot). The pet and the hawks' swings are not in the suggested DPS.
- **Warlock rotations** for Affliction, Demonology and Destruction, from the WoWSims Forever lists: the DoTs whenever they are not up (Bane of Agony or Bane of Doom), Wrack, Conflagrate, Shadowburn and Incinerate when you have them, Shadow Bolt on a Shadow Trance and otherwise. Every rank for your level with its WoWSims numbers (book ranks when your spellbook has them), your talents, your fights beside it, spell icons and tips. The demon is not in the suggested DPS.
- **Shaman rotations** for Elemental and Enhancement, from the WoWSims Forever lists: a fire totem always down, Flame Shock, Stormstrike, Earth Shock, Fire Nova, Lightning Bolt (at 5 Maelstrom Weapon for Enhancement), Chain Lightning on Clearcasting. Every rank for your level with its WoWSims numbers, your talents, your fights beside it, spell icons and tips. The weapon imbue's hits are not in the suggested DPS.
- **Paladin rotations** for Retribution and Protection, from the WoWSims Forever lists: the seal (Command, Righteousness or Fury), Judgement, Holy Strike, Consecration, Holy Shock and Swift Judgement, with your autos. Every rank for your level with its WoWSims numbers, your talents, your fights beside it, spell icons and tips.
- **Fixed:** a hunter's Serpent Sting learned from a book now counts in game (the spellbook was not read for hunters).
- **The rotation as spell icons.** The Suggested rotation on the Combat page starts with the order as a row of spell icons, each with its name under it and its place in the order on the corner: icon → icon → icon, and the circling arrows after the last (the first one you can use comes first again). Hover an icon for the game's own spell tooltip and the condition. The Plan page shows the same row, and the order, per-ability and cooldown tables show each spell's icon. The icons and spell ids come from Wowhead Forever.
- **Pro tips and tricks** under the icons, for each spec, from the numbers the rotation works out and the WoWSims list: for example Slice and Dice at the best number of points with what it adds, Shank under 80 energy, poison for Mutilate, two daggers for Mutilate, staying behind for Backstab, what Rupture adds; Heroic Strike's real cost (its rage plus the white swing's), rage lost over 100, Overpower after a dodge, the execute phase; Ice Lance only on a Frozen target, Ice Barrier for Frigid Power, Pyroblast at 3 Heating Up, Fire Vulnerability, Ignite's share; mana on the Arcane list, Missile Barrage, Arcane Wrath and your mana. With recorded fights the first tip is your biggest gain: the ability where the suggestion adds the most DPS over your fights.
- **Stones, oils and kits** on the Gear page: what to put on each item you wear, for your role (DPS, tank or healer, or your pick). A row of icons shows the best one for each weapon and armor slot at your level, with its AH price; the table under it gives its value (the damage model's DPS, or the EP weight for classes without one), what it adds, the price and what is on the item now (with the minutes left). It covers sharpening stones and weightstones, wizard and mana oils, rogue poisons, warlock firestones and spellstones, mage imbue scrolls, armor kits, scopes, the counterweight and shield spikes. Each weapon only gets what fits it: no sharpening stone on a mace, staff or fist weapon (a weightstone instead), no scope on a melee weapon, a kit only on an item of high enough level. Warlock stones count once you know their spell. A kit, scope, counterweight or spike that would replace the item's enchant says so. Items with a chance on hit or a bonus against one kind of mob are listed without a value. Pro tips explain sharp and blunt, a stone and a poison together, and the Elemental Sharpening Stone. Shift-click an item to search it on the AH; Details shows every rank. The data comes from WoWSims Forever (which weapon takes which, what each gives) and the items' Wowhead Forever pages.
- **Fix**: in combat the client can give the character sheet's numbers as secret values; the Plan page stopped with "attempt to perform arithmetic on a secret number value" (Game.lua). The last readable value of each number now stands in for a secret one.

## 2.40.0

Items show their item level, and the Gear page shows your average item level.

- **Item level on item tooltips.** Every piece of gear's tooltip says "Item Level 23", in your bags, on the character window, at the auction house, in the loot window and in chat links. When the game already writes the line, it is not added twice. The level is the client's own (C_Item.GetDetailedItemLevelInfo, else GetItemInfo).
- **Item levels on the character window.** Each equipment slot shows the level of what is in it, in the item's quality color.
- **Your average item level** on the Gear page: a new "Item level" card shows the game's own average (GetAverageItemLevel, the number the character window shows), and next to it the average with the best items you carry in your bags. The game counts your equipped items' levels over 17 slots (16 with a two-handed weapon or both hands empty); the shirt and the tabard do not count, and an empty slot counts 0.
- **"What you wear"** on the Gear page lists each slot with its item and item level; an empty slot shows 0, as the average counts it. Hover a row for the item's own tooltip, enchant included.
- **"iLvl" in Best upgrades and A few levels later**: each suggested item's level (Wowhead Forever).
- Turn the tooltip line and the slot numbers off in Options → General, or with `/wa ilvl off`. `/wa ilvl` alone prints your average item level in chat.

## 2.39.0

The Plan page shows only your class's spells. It now also names the spells and profession ranks that a quest or an item teaches: where to get them, what the quest asks for, and what you still have to buy at today's prices. Every recipe that a book or a quest teaches says where it comes from. Your professions are read from your character.

- **Spells from quests and items.** A new "Learn from quests and items" section on the Plan page lists your class's spells that a quest or an item teaches instead of the trainer. It shows only the ones you do not know yet, or a higher rank of them. Each row says how you learn it: which quest, from what level, and the NPC who starts it and the zone; or which item, who sells it on your side and where, or that it drops from mobs. Only the quests your side, race and class can take are listed. "The next levels" marks these spells "(quest)" or "(item)". The data comes from Wowhead Forever, and only your class's part is loaded.
- **Profession ranks: where to learn them.** On the Plan page, each rank of your professions (Apprentice, Journeyman, Expert, Artisan) shows whether you have it, which one is next, and where it is taught: at the trainer, from a quest (where it starts) or from a book (who sells it). The Professions page lists every profession's ranks this way, yours first.
- **What a quest asks for, and what it costs.** Hover a row to see the quest's objectives: each item with how many it takes, how many you have in your bags and bank, its price (at a merchant, or on the auction house from your scans) and the mobs it drops from; and the mobs or objects the quest needs. A new Cost column shows what you still have to buy for it, "+?" when an item has no price yet. For a book it is the cheapest of the merchants on your side and the auction house. Example: Expert Cooking comes from the Expert Cookbook (Wulan in Desolace for the Horde, Shandrina in Ashenvale for the Alliance). Artisan Cooking comes from the quest Clamlette Surprise in Tanaris, which takes 12 Giant Eggs, 10 Zesty Clam Meat and 20 Alterac Swiss.
- **Recipes from books and quests**, for every profession: who sells the recipe on your side, where and for how much, which mobs drop it, or which quest gives it and what that quest asks for, with its auction house price when you scanned it. Many recipe merchants ask for something other than gold. The row names it, such as 30 Merchant's Favor (with how much you have) or 15 Carved Centaur Totems (priced on the auction house). The Plan page lists the ones your rank can learn and you do not know yet; the Professions page lists all of your professions' recipes. The recipe sources come from Wowhead Forever's recipe lists and item pages.
- **Your professions from your character.** The Forever client has no skill line list, so the profession ranks did not show your professions at all. They now come from the client's profession list: your skill and skill cap. A rank counts as learned when your skill cap reaches it, when the trainer window marked it learned, or when the client says you know its spell. The trainer's "Journeyman Blacksmith" or "Apprentice Engineer" now count for Blacksmithing and Engineering. A spell or recipe the client says you know is not offered.
- **"You stop at …"** in the Professions section now names the next rank's quest or book when the trainer does not teach it.

## 2.38.1

- **Fix: another class's spells on the Plan page.** A rogue's "The next levels" listed Aimed Shot, Aspect of the Wild and Mend Pet. Characters of the same name once shared one saved record, and a hunter's trainer list stayed in it. The Plan page now shows only your class's trainer rows, and the class comes from the game client, never from the character's name. Each trainer row saved from now on carries your class. A list saved before this version stays only if its spells match your spellbook; the rest is deleted from the saved data at login. A saved record that another class left under your character is not used.

## 2.38.0

The session bar's dropdown keeps the numbers you play by and adds this session's loot by the mob that dropped it. A new Farming page shows what you looted, where and from what. In a party, who looted what rises on the screen. Gear and the Plan page put the armor type your class wears at its level first.

- **Fix: lighter armor suggested over the type you wear.** A shaman over level 40 was offered cloth, because its spell power counted for more in the damage model than the mail's armor. In the head, shoulder, chest, wrist, hands, waist, legs and feet slots, the heaviest type your class can wear at its level now comes first: mail for hunters and shamans from level 40, plate for warriors and paladins from level 40, leather or cloth for the rest. A lighter piece stays only when it is at least 8 item levels above the best piece of the right type for that slot, worn or on the same list, and its tooltip says so. This is GearQuest Forever's rule and margin. Gear and the Plan page both follow it.
- **A shorter session bar dropdown.** It showed about 50 rows at once: the same rates two or three times, every income and spending category, and advice. It now shows the session time, XP per hour and the next level, gold per hour, what you looted (coin, and the items at their merchant price), your kills, your goals, and free bag slots when few are left. Opened, it adds this session's loot by source: the top three mobs, what they dropped, and the best drop. A button opens the Farming page for the rest. To see every number as before, turn on "Detailed dropdown" in Options → Session bar, or type `/wa sbar detail on`.
- **A loot log**: each loot window is saved with what it came from (the mob, a chest or node, or an item you opened), the zone, the coin and the items. Mobs are named from your target, mouseover or nameplates, or from the kill message. It counts from this version on.
- **The Farming page** (`/wa loot`, or the Farming tab in the main window): gold farmed per hour, coin looted, loot value and net for this session. Then this session's loot by source; every item that dropped, with how many, its merchant price, its price in the last full AH scan, where it dropped most and from what; every source since the log started; each zone over every saved session (active time, kills, coin and quest money, grey and white loot, green and better drops, farm and XP per hour); the last 100 loot windows; this session's income and spending; earlier sessions; and the advice.
- **Group loot as floating text**: in a party or raid, each item a member loots rises on the screen, the name in its class color. From white items on by default. Set the lowest quality, add your own loot, test it or move it in Options → Group loot, or with `/wa lootfeed`.

## 2.37.4

The AH → vendor window shows what each item sells for on the auction house right now, and a review of 2.37.3 fixed eight bugs.

- **"AH / ea" in Buy & resell**: what one sells for on the auction house once the cheap auctions are bought, the cheapest other auction at or above the merchant price in the full scan. Green when it brings more there than at a merchant after the 5% auction house cut. Checking an item live updates it, and the line under the list says it in words.
- **"AH / ea" in Craft & sell**: the product's cheapest auction in the last full scan, green when it beats the merchant after the cut. Click the header to sort by it. The line under the list shows the price, how many are listed and what one brings after the cut.
- **Fix: a craft's materials on the AH were priced as whole stacks** when a listing sells only whole (the web app's prices mark those): one Bolt of Linen Cloth from a stack of 20 linen cost the whole stack. One craft now counts only the units it uses, on the Professions page and in tooltips.
- **Fix: "Your craft" on recipes you have not learned.** Tooltips said "Your craft" for every recipe at your skill. A recipe you have not learned now says "Craftable, not learned".
- **Fix: another addon's scan button within the 15 minutes made Waystone wait** for a list the server never sends, and the list already here could not be read. Requests the server refuses are no longer waited for.
- **Fix: a refused scan request left the scan "running".** If the game refused the full scan request, Scan answered "A scan is already running" until a reload, and the 15 minutes started anyway. Now nothing starts, and Scan works again.
- **Fix: a short freeze after a full scan with much gear.** Whether a class can use an AH gear offer is read from its tooltip, which was read for every offer at once. They are now read a few per frame, as the scan reads its auctions.
- **Fix: class-locked gear could stay "usable" for the session** when its tooltip had not loaded the first time it was checked. It is now checked again until the tooltip loads.
- **Fix: with more than 5% expertise worn, the expertise items you wear were overvalued.** The 5% dodge stops at 0, so taking one off gives back only what is over 5%. The warrior, rogue, paladin, shaman and druid models showed a loss for replacing it that was not there.
- **Fix: shift + click with no chat box open** (away from the auction house) also ran the row's own click, such as selecting the row. A shift + click on an item is now always taken.

## 2.37.3

The auction house is scanned by itself when you open it, and Waystone shares that scan with every other addon that downloads the auction house. Your crafts show what they bring on the auction house. Shift + click an item to search for it there. Gear values hit, crit and the new expertise correctly.

- **Fix: crit and hit on gear counted 10 to 14 times over.** The game gives hit and crit on items as ratings, which Waystone took for percentages. On Wowhead Forever's item pages, 14 crit rating is 1% crit and 10 hit rating is 1% hit. So "Increases your chance to parry by 1%" items such as Dreadforge Retaliator (42 attack power, 14 crit rating) were valued as if they had 14% crit, above items with 9 or 10 strength or agility. This hit auction house offers, crafted gear and what you wear. Dungeon drops were already right.
- **Expertise counts now**: "Reduces chance to be Dodged or Parried by 1%" (10 expertise rating on Wowhead Forever, for example Spaulders of Containment or Supreme Smasher) lowers the 5% dodge in the warrior, rogue, paladin, shaman and druid damage models. It is worth about as much as 1% hit for white and yellow hits. The expertise you wear counts too, and gear lines show it as "-1% dodge/parry".
- **The auction house scans by itself when you open it**: about 4 seconds after it opens, once the server allows a scan (every 15 minutes). Turn it off in Options → Auction house, or with `/wa ah auto off`.
- **One rule with every addon that scans the auction house** (Auctionator, Profession Master and others). The server sends one full list every 15 minutes, for all addons together. Waystone never asks while a list is here or on its way, whoever asked for it, and reads that list instead. Every addon's request counts toward the 15 minutes. When the auction house opens, Waystone waits a few seconds, so an addon that scans on opening goes first.
- **A "Scan the AH" button on the auction house**, left of "AH → vendor". It shows where the scan stands: downloading, reading, "Next scan: 12 min" or "Read the list". Its tooltip explains the rule. Both buttons now sit just above the auction house window's top right corner, so they no longer cover the buttons other addons put in its title bar (Auctionator, Profession Master).
- **What your crafts bring on the auction house**: the Professions page has an "On the AH" section for each profession. Every recipe at your skill is listed, known recipes first, with the cheapest auction price, how many are listed, what one craft sells for after the 5% auction house cut (or what a merchant pays, when more), the materials for one craft and the profit.
- **Auction house prices in item tooltips**: the cheapest price of the last full scan, and for an item you craft, what one craft brings after the cut, with the materials and the profit. Turn it off in Options or with `/wa ah tooltip off`.
- **Shift + left click on an item** in Waystone's windows (the main window's tables, Craft & sell, Buy & resell) searches for it on the auction house at once. Away from the auction house, it puts the item's link in the chat box, as in the game's own windows.

## 2.37.2

Gear suggests only what your class may use, from dungeons meant for your level. The talent calculator reads your talents in Forever, both sets with dual spec. The Plan page lists each profession once.

- **Fix: Gear suggested items for other classes.** A druid was offered The Shoveler, a mace only warriors may use. Every dungeon and quest drop now carries Wowhead Forever's "Classes:" line, and items for other classes are left out. Auction house offers and crafted gear are checked on the item's own tooltip in the game.
- **Fix: Gear suggested dungeons too hard for your level.** At level 36 it sent you to Uldaman, a dungeon for level 42 to 52. An item now counts from the level its dungeon is meant for (Wowhead Forever's level range). Forever's own dungeons have no range there, so they count from the usual required level of their drops, shown as "~40". A dungeon still too hard goes under "A few levels later", from the level it is meant for, and its tooltip says why. Dungeon quests on the Plan page follow the same rule.
- **A weapon type not learned yet**: the item is marked "(learn the weapon type)", and its tooltip names the weapon masters of your side who teach it, for example "Daggers is not trained yet: learn it from a weapon master: Sayoc (Orgrimmar) or Archibald (Undercity)". Waystone knows what you have learned from the game's weapon skill spells, or from what the weapon master's window showed. The weapon masters and what each teaches come from Wowhead Forever.
- **Fix: "Current talents" loaded nothing.** Forever keeps talents in a different kind of tree than Classic, which Waystone could not read, so the calculator, the damage model and the spec got no talents at all. Waystone reads Forever's talent tree now: your points, the ranks you have applied (not the ones still pending in the talent window), and which talent opens which.
- **Dual spec**: with two talent sets the talent page has a button for each, "Set 1 (active)" and "Set 2", and either loads its current talents into the plan. A set never used says so. Switching sets, or changing a talent, updates the windows.
- **Fix: the Plan page listed professions twice.** Each profession shows once now, even when the game reports one in two places.

## 2.37.1

The full AH scan no longer slows the game down. Every window resizes from its corner and scrolls where it runs long. Vendor crafting and AH → vendor are one window now, and AH → vendor fills up reliably.

- **Fix: the full AH scan froze the game.** Reading the downloaded auctions, the game stuttered badly, and stalled for seconds while the merchant prices loaded. Now:
  - every step of the scan works about 10 milliseconds of each frame instead of a fixed 2000 auctions, so the frame rate holds while it reads;
  - items the game has not loaded yet are asked for 50 at a time, twenty times a second (up to 1000 a second), instead of thousands at once (each one answered with an event that every addon handles);
  - the gear items the scan waits for go to the front of that queue, so the scan does not wait for every merchant price before it finishes;
  - while that data pours in, AH → vendor, Craft & sell and the main window wait and redraw once at the end, instead of every half second; Craft & sell redraws only for an item it shows;
  - opening Craft & sell or a page of the main window asks for its items in the same turns;
  - each auction costs less to read: your name, the auction's link, whether an item is gear and the material prices are worked out once;
  - the scan keeps its timings: how long the reading took and in how many frames, and how long the merchant prices took to load.

- **Every window resizes**: drag the grip in the bottom right corner of the main window, AH → vendor, the weekly contest or Options. The size is kept between sessions; right-click the grip for the default size. A window never gets bigger than the screen, nor smaller than its content needs.
  - **Main window**: the page takes the width and is laid out again; wide tables give their columns more room, and in a narrow window the columns shrink together instead of running off the edge. The talent trees stay side by side down to the least width.
  - **Weekly contest**: as many rows as fit, and it lists everyone now: it used to stop at 15. The wheel and a scroll bar move the list.
  - **Options**: side by side when wide, one column when narrow; the tool buttons wrap onto more lines.
  - **Session bar**: the grip in the corner of the opened panel sizes the bar and the panel together, the same setting as Scale in Options and `/wa sbar scale`. Right-click: back to 1.
- **Scroll bars**: the main window's pages and Options have a slim scroll bar in the window's colours, shown when the content is taller than the window. The wheel moves a quarter of the view a notch, a page with Shift.

- **One window, AH → vendor**, with two tabs: **Craft & sell** (what used to be Vendor crafting: buy the materials, craft, sell to a merchant) and **Buy & resell** (an auction below the merchant price, sold as it is). Both live on the same auction house prices. It opens on the tab you used last; `/wa vendor` and `/wa flip` open it on their tab. The auction house has one button for it, the main window's side menu one entry, and the minimap button's right click opens it.
- **Full AH scan in the window**: the row on top starts the scan and says where it stands: downloading, reading the auctions, loading the merchant prices (with how many items are left), or how many minutes until the server allows the next one.
- In AH → vendor the lists show as many rows as fit, and the recipe, product and item columns take the extra width.
- **Scroll bar** on both lists: drag it or click the track. The mouse wheel moves five rows a notch (it was three), a page with Shift.
- **Fix: AH → vendor could stay empty.** The server allows one full auction house download every 15 minutes, for every addon together. When another addon took it first (for example one that scans by itself when the auction house opens), Waystone's own request got no answer. Now Waystone reads the list that is already in the game, whoever asked for it: when another addon downloads it, Waystone reads it too, and the button reads the list that is here instead of asking again.
- AH → vendor shows what it found while the rest of the merchant prices are still loading, and fills up as they arrive. It used to show nothing until the last one, up to a minute and a half after the scan.
- Fix: an error during the full scan stopped it without a word, and every later `/wa ah` answered "A scan is already running" until a reload. The error is said in chat now, and the next scan can start. An error in AH → vendor no longer costs the scan's prices either.
- The slow scan (`/wa ah slow`) reads only gear, so its tooltip and the window say that AH → vendor needs the full scan.
- The auctions are dated when the list arrived, not when reading it finished.

## 2.37.0

A new look, an Options window, and AH → vendor: auctions that sell for less than a merchant pays for them.

- **New look, Runestone**: dark slate windows with a rune-blue edge, diamond studs in the corners and the Waystone emblem by the title. Selections in the side menu and the lists are rune blue, and the session bar wears the same colours. It is the new default. The earlier looks stay: pick "Game frame" or "Flat" in Options, or type `/wa style wow` or `/wa style flat` (`/wa style rune` goes back). A new style shows after a reload.
- **Options window**: `/wa options`, the gear next to the EN/HU button, "Options" in the main window's side menu, Ctrl + click on the minimap button, or Waystone in the game's AddOns settings. Everything a command switches is here too: language, window style, the minimap button and its icon, the combat log, the session bar (show, lock, scale, summary at login, gold and level goals, starting a new session), Chronicle sharing, and buttons for the windows and tools (status, auction house scans, talent data, save). Each control runs the same `/wa` command, and its tooltip names it.
- The main window's side menu lists AH → vendor too.
- Fix: the session summary stopped with a Lua error in 2.36.0, so `/wa sbar summary`, the summary at login and starting a new session (`/wa sbar reset`) did not work. They work again.
- **New window, AH → vendor** (`/wa flip`, or the button at the auction house). The full auction house scan (`/wa ah`) now compares every auction with the merchant price the game client reports, and lists the ones you can buy and sell to any merchant at a profit. Buying on the auction house has no fee, so the profit is exact.
- Gear is priced by its own item link, so a random-suffix variant that a merchant pays more for is counted at its own price. Items the client had not loaded during the scan are loaded afterwards, for as long as they keep arriving. Items no merchant buys and your own auctions are left out.
- **Buying with one click each**: click an item and it is searched again on the auction house. Buy takes only the auctions that are still there and still pay, and only as many as your gold covers. Gear: one auction per click, at its buyout. Stackable items: the game quotes its final price first, and you confirm it with a second click. Waystone confirms only the total the button showed, only while it still pays and only before the quote runs out; otherwise it cancels.
- If the game's answer to a purchase is late, it is still counted when it arrives within a minute.
- **Selling**: bought items arrive in your mailbox. At a merchant, the "Sell AH buys" button sells exactly the stacks you bought this way, at most 12 at a time, so the buyback tab can undo them. A sale by hand counts too, and an item bought back is to sell again. The window shows what is still to sell and your result from what was really sold.
- **One line to the auction house**: Waystone's searches go out one at a time, wait until the game knows the item, ask again when the first answer comes back empty, and stay within the game's search limit. While the AH → vendor window is open, the background price searches of vendor crafting wait.
- **Vendor crafting, more accurate**: your own auctions are no longer counted as materials you could buy, in the scan and in live prices. Live prices of materials sold as single auctions were divided by the number of auctions, which made them look cheaper than they were; fixed. An orange * marks a cost whose AH price is over an hour old, and the shopping list says how old each price is. When the materials cost more than your gold, it says how many crafts you can pay for.
- Full AH scan: it waits until the whole list has arrived and reads rows that were still blank once more. Items in the reagent bag now count as yours.

## 2.36.0

Waystone now speaks English, and you can switch it to Hungarian.

- **English by default**: every window, tooltip, piece of advice and chat message is in English, on all pages (Plan, Combat, Gear, Professions, Pet, Talents), the session bar, the chronicle and the minimap button. Numbers use a decimal point.
- **Language switch**: click the EN/HU button next to the main window's close button, or type `/wa lang en` or `/wa lang hu`. The interface reloads in the chosen language. The choice is saved for the whole account.
- **English commands**: `/wa talents` opens the talent calculator, `/wa help` lists every command. The old Hungarian names still work: `/wa talentek`, `/wa harc`, `/wa ah lassu`, and the session bar's `cel`, `tanacs`, `zonak`, `osszegzes`, `torol`.
- Nothing changed in the calculations: the same numbers, sources and rules in both languages.
- Fix: the Chronicle's weekly guild list showed your own character twice ("Name" and "Name Realm"). The game sends the sender's name as "Name Realm", which the addon did not recognise as you. It now does, and the duplicates already saved are merged on login.
- Fix: the vendor crafting chat message mixed up the number of professions and the number of crafts per profession.

## 2.34.0

Javasolt rotáció, elsőként a Combat rogue-nak.

- A Harc oldalon új rész: "Javasolt rotáció". Megmondja, milyen sorrendben érdemes használni a képességeidet, és mennyi DPS-t vár tőle a modell. Mellette a harcaid: képességenként hányszor használtad percenként, és ez mennyi DPS-be került vagy hozott.
- Combat rogue: Slice and Dice (hány ponttal éri meg a te harcaid hosszánál), Eviscerate 5 ponttal, Shank cooldownon 80 energia alatt, Blade Flurry és Adrenaline Rush (egy használat értéke). Minden szám mellett ott a forrás (Wowhead Forever, WoWSims Forever).
- A Haditervben egy sor összefoglalja.
- Ez számítás, nem hibalista: a harcaid átlagában benne van a futás, a célpontváltás és a rövid harc is.
- A többi spec rotációja a saját ticketjében jön; addig a rész megmondja, melyik.

## 2.33.0

Aura-idővonal: a harcnapló most azt is megjegyzi, mikor került fel és le egy buff vagy egy debuffod.

- Eddig csak az összidő volt meg (pl. a Slice and Dice a harc 70%-ában volt fent). Most az is, mikor: ebből lehet majd megmondani, fent volt-e a Slice and Dice, amikor lejárt, vagy fent volt-e a Shadow Word: Pain a Mind Flay alatt. Ez a rotációs javaslatok alapja.
- A saját buffjaid és a célponton lévő saját debuffjaid (DoT-ok, Sunder Armor, Faerie Fire) kerülnek bele.
- Az uploader frissítése után az új harcoknál jelenik meg; a régi harcok ugyanúgy működnek, mint eddig.

## 2.32.0

Szintfüggő kalibráció: a harcaid annyira számítanak, amennyire közel vannak a mostani szintedhez.

- A modell eddig minden rögzített harcodat egyformán vette figyelembe. Most egy harc súlya 5 szintenként a felére esik: ami 15 szinttel lejjebb volt (más rotáció, más rangok), az csak 1/8 súllyal számít, és a modell ennyivel jobban támaszkodik a Wowhead-alapértékekre.
- A Felszerelés oldalon a modell megjegyzései között egy új sor mondja meg, honnan jönnek a számok: hány harc, melyik szintekről, és a harcidőből mennyi számít.
- A Harc oldal statisztikái és tanácsai nem változtak: azok továbbra is az egész harcokat mutatják.

## 2.31.0

Specfelismerés: a modell tudja, melyik specben vagy, és kiírja, miből tudja.

- A spec az a talentfa, amelyikben a legtöbb pontod van. Egyenlő pontszámnál a mélyebb talent dönt. Bizonyítékként a fa mély talentjei is látszanak.
- Vegyes fánál kézzel is választhatsz specet a Harc oldalon, a "Modell a kasztodhoz" szakaszban. Ez a modellre és az enchant-ajánlásra is hat.
- A Harc oldalon a szakasz címe és első sora, a Felszerelés oldalon a modell első megjegyzése mondja meg, melyik spec szerint számol.
- A specfüggő részek (Balance druid, a mage fő varázslata, a priest Mind Flayje, a paladin seal-je) mostantól ebből dolgoznak.

## 2.30.0

Talent-kalkulátor a játékban: új Talentek oldal a /wa ablakban (/wa talentek).

- A három talentfád a játék adataiból: ikon, rang, előfeltételek. Arany: tele, zöld: van benne pont vagy most beletehetsz, szürke: zárva.
- Tervezés: bal klikk egy pont a tervbe, jobb klikk egy pont ki. A játék szabályai szerint: annyi pont, amennyi van, soronként 5 pont kell alatta, és az előfeltétel. Ha nem megy, megmondja, miért.
- A terv DPS-e a mostanihoz képest, és talentenként, mennyit ad az a változás, a forrással.
- Tooltip: a talent leírása, alatta mennyit ér a tervben és a következő pontja a mostani felszereléseddel, melyik stat ér miatta többet, és a forrás.
- A legtöbbet érő következő pont fénylő kerettel.
- Tervek mentése karakterenként, és megosztás szövegként (Waystone:KASZT:…), amit egy másik Waystone be tud tölteni.
- A terv csak terv: a talentet a játék talent-ablakában te tanulod meg.

## 2.29.0

Talentérték: mennyit ér egy talent a mostani felszereléseddel.

- A /wa talent most minden számolt talentednél kiírja:
  - mennyi DPS-t ad most (a modell a talenttel és nélküle);
  - mennyit adna a következő pont benne;
  - melyik stat ér miatta többet vagy kevesebbet (pl. a Careful Aim miatt az intellect).
- A végén: melyik talentbe érné meg most a legjobban a következő pontot tenni. Csak olyan talentet ajánl, amibe a játék szabályai szerint tehetsz pontot.
- A karakterlapon már benne lévő talenteket (crit, hit) is kiszámolja: a modell a lapról is levonja a részüket.
- A Felszerelés oldalon egy új sor mutatja, hogy a talentjeid miatt melyik stat mennyit ér.
- A tank- és gyógyító talentek a hatásukkal szerepelnek, érték nélkül, amíg a tank- és gyógyítómodell nincs kész.

## 2.28.0

Paladin: mindhárom talentfa a modellben. Ezzel mind a kilenc kaszt talentjei bekerültek.

- A paladin mind az 51 talentje besorolva. Amelyik az ütéseid, a sealjeid vagy a Holy Strike sebzését változtatja, azzal a modell most számol, a rangod Wowhead Forever számaival:
  - Seal of Command: ha megvan a talent, a modell vele számol a Seal of Righteousness helyett;
  - Improved Seals, Sacred Arbiter (Holy Strike) és Two-Handed Weapon Specialization (kétkezes fegyverrel minden sebzésed; a felszerelés-értékelés ezt egy egykezes fegyvernél nem adja meg);
  - Divine Strength, Divine Intellect és Champion of the Light: az intellectből spell power lesz, ezért a felszerelés-értékelés az intellectet is számolja;
  - a Conviction és a Precision a karakterlapodon már benne van.
- Amelyikkel nem számol, annál a /wa talent megmondja, miért: gyógyítás, tank (blokk, a téged érő ütések), mana, túlélés, vagy olyan hatás, amihez az aura-idővonal kell (Vengeance).
- Talentek nélkül a számok nem változtak.

## 2.27.0

Priest: mindhárom talentfa a modellben.

- A priest mind az 52 talentje besorolva. Amelyik a varázslataid vagy a pálcád sebzését változtatja, azzal a modell most számol, a rangod Wowhead Forever számaival:
  - Searing Light (holy), Darkness és Shadowform (shadow; Shadowformban a shadow crit dupla bónuszt ad), Twin Disciplines (Shadow Word: Pain), Improved Mind Flay;
  - Holy Precision, Shadow Focus (hit) és Holy Specialization (holy crit; az addon a játék holy és shadow critjéből látja, hogy a karakterlapodon már benne van-e);
  - Mind Flay: ha megvan a talent, a modell Mind Flay-jel számol a Smite helyett;
  - Divine Fury és Improved Mind Blast: rövidebb Smite és Mind Blast cooldown (amíg nincs harcnapló);
  - Mental Strength (intellect) és Wand Specialization (pálca).
- Amelyikkel nem számol, annál a /wa talent megmondja, miért: gyógyítás, mana, túlélés, cooldown, olyan hatás, amihez az aura-idővonal kell (Power in Light, Shadow Weaving), vagy a Penance, ami még nincs külön a modellben.
- Talentek nélkül a számok nem változtak.

## 2.26.0

Druid: mindhárom talentfa a modellben.

- A druid mind az 52 talentje besorolva. Eddig a druid modell egy talentet sem nézett, most a rangod Wowhead Forever számaival számol:
  - Cat Form: Ferocity, Savage Fury, Natural Instinct; a Sharpened Claws, a Leader of the Pack és a Predatory Strikes. Ha nem Cat Formban nézed a karakterlapot, ezeket a modell hozzáadja;
  - Heart of the Wild (intellect, Cat Formban strength) és Naturalist (minden sebzés);
  - varázslás: Vengeance, Eclipse és Moonkin Form (Moonkin Formban számol);
  - a Nature's Majesty és a Nature's Reach a karakterlapodon már benne van.
- Ha a legtöbb talentpontod a Balance fában van, a modell varázslóként számol akkor is, ha tudod a Cat Formot.
- A varázslataid hitjét a modell most a játékból olvassa (spell hit).
- Amelyikkel nem számol, annál a /wa talent megmondja, miért: medve (tank), gyógyítás, mana, túlélés, több célpont, vagy olyan hatás, ami a képességeid gyakoriságát változtatja (ezt a modell a harcaidból méri; a rotációs javaslatokkal jön).
- Talentek nélkül a számok nem változtak.

## 2.25.0

Shaman: mindhárom talentfa a modellben.

- A shaman mind az 50 talentje besorolva. Amelyik a közelharcod, a shockjaid, a Lightning Bolt vagy a totemjeid sebzését változtatja, azzal a modell most számol, a rangod Wowhead Forever számaival:
  - Concussion és Call of Flame: a Lightning Bolt, az Earth Shock, a Flame Shock és a tűztotemek. Hogy mennyi a shockjaidból Earth Shock és mennyi Flame Shock, azt a harcnaplóból látja;
  - Call of Thunder és Lightning Overload: a Lightning Bolt critje és a második, fél sebzésű villám;
  - Elemental Fury: a varázslataid critje többet sebez;
  - Ancestral Knowledge, Mental Dexterity, Mental Quickness: több intellect, és abból attack power és spell power. Ezért a felszerelés-értékelés enhancementnél az intellectet is számolja;
  - a Flurry, az Elemental Weapons és a Stormstrike ahogy eddig; a Thundering Strikes és a Tidal Focus a karakterlapodon már benne van.
- A varázslataid hitjét a modell most a játékból olvassa (spell hit).
- Amelyikkel nem számol, annál a /wa talent megmondja, miért: gyógyítás, mana, túlélés, több célpont, cooldown, vagy olyan hatás, ami a varázslataid gyakoriságát változtatja (ezt a modell a harcaidból méri; a rotációs javaslatokkal jön).
- Talentek nélkül a számok nem változtak.

## 2.24.0

Hunter: mindhárom talentfa a modellben.

- A hunter mind az 50 talentje besorolva. Amelyik a lövéseid, a közelharcod, a peted vagy a Serpent Sting sebzését változtatja, azzal a modell most számol, a rangod Wowhead Forever számaival:
  - Focused Fire (pettel) és Lone Wolf (pet nélkül): minden sebzésed;
  - Unleashed Fury: a peted sebzése;
  - Ranged Weapon Specialization, Barrage, Mortal Shots: a távolsági sebzés, a Multi-Shot, az Aimed Shot és a critek;
  - Improved Stings: a Serpent Sting;
  - Careful Aim: az intellectből attack power lesz, ezért a felszerelés-értékelés az intellectet is számolja;
  - Savage Strikes, Predator's Edge, Lightning Reflexes: a közelharc és az agility;
  - a Surefooted, a Lethal Attacks és a Trueshot Aura a karakterlapodon már benne van.
- Amelyikkel nem számol, annál a /wa talent megmondja, miért: túlélés, mana, mozgás, a pet fajtájától függő hatás, cooldown, vagy olyan képesség, ami még nincs külön a modellben (Counterattack, Mongoose Bite, Sniper Shot, csapdák…; ezek a rotációs javaslatokkal jönnek).
- Talentek nélkül a számok nem változtak.

## 2.23.0

Warlock: mindhárom talentfa a modellben.

- A warlock mind az 52 talentje besorolva. Amelyik a varázslataid, a DoT-jaid vagy a démonod sebzését változtatja, azzal a modell most számol, a rangod Wowhead Forever számaival:
  - Shadow Mastery, Agonizing Flames, Aftermath, Improved Corruption, Improved Bane of Agony, Improved Drains. Ezek a harcaidban mért arányon hatnak: a modell a harcnaplóból látja, mennyi a sebzésedből árnyék, Destruction, Corruption vagy drain;
  - Ruin: a Destruction varázslatok critje többet sebez (5/5-nél kétszeres);
  - Malevolence: árnyék crit. Az addon a játék árnyék és tűz critjének különbségéből látja, hogy a karakterlapodon már benne van-e;
  - Unholy Power: a démonod sebzése;
  - a Suppression és a Demonic Knowledge a karakterlapodon már benne van.
- Amelyikkel nem számol, annál a /wa talent megmondja, miért: mana, túlélés, a démon fajtájától függő hatás, olyan hatás, amihez az aura-idővonal kell (pl. Improved Shadow Bolt, Demonic Sacrifice), vagy olyan varázslat, ami még nincs külön a modellben (Shadowburn, Conflagrate, Incinerate, Wrack…; ezek a rotációs javaslatokkal jönnek).
- Talentek nélkül a számok nem változtak.

## 2.22.0

Mage: mindhárom talentfa a modellben.

- A mage mind az 53 talentje besorolva. Amelyik a fő varázslatod (Frostbolt vagy Fireball) vagy a pálcád sebzését változtatja, azzal a modell most számol, a rangod Wowhead Forever számaival:
  - Accelerant és Improved Frostbolt: rövidebb cast idő;
  - Ignite: a tűz critek égése. Ezzel a crit (és az intellect) többet ér;
  - Ice Shards: a fagy crit többet sebez (5/5-nél kétszeres);
  - Critical Mass: tűz crit. Az addon a játék tűz és fagy critjének különbségéből látja, hogy a karakterlapodon már benne van-e, így nem számolja kétszer;
  - Arcane Instability, Arcane Mind, Wand Specialization: több spell sebzés, több intellect, erősebb pálca.
- Javítva: a modell eddig a tűz és a fagy crit közül a nagyobbikkal számolt; most a fő varázslatod iskolájáéval.
- Amelyikkel nem számol, annál a /wa talent megmondja, miért: a manát a modell nem számolja, túlélés, több célpont, vagy olyan varázslat, ami még nincs külön a modellben (Fire Blast, Scorch, Pyroblast, Ice Lance, Arcane Missiles…; ezek a rotációs javaslatokkal jönnek).
- Talentek nélkül a számok nem változtak.

## 2.21.0

Warrior: mindhárom talentfa a modellben.

- A warrior mind az 53 talentje besorolva. Amelyik a sebzést, a critet, a sebességet vagy az off-handet változtatja, azzal a modell most számol, a rangod Wowhead Forever számaival:
  - Two-Handed Weapon Specialization: kétkezes fegyverrel több sebzés;
  - Bastion: pajzzsal több sebzés. A felszerelési javaslat ezt figyelembe veszi, ha pajzsot cserélsz vagy kétkezesre váltanál;
  - Impale: a Heroic Strike és a fegyveres specialok critje többet sebez;
  - Weaponmaster: karddal extra támadás;
  - Flurry: a crit utáni 3 ütés gyorsabb, így a crit többet ér;
  - Dual Wield Specialization és Furious Precision: több off-hand sebzés, kevesebb off-hand miss;
  - a Cruelty a karakterlapodon már benne van.
- Amelyikkel nem számol, annál a /wa talent megmondja, miért. A leggyakoribb ok a rage: a modell nem szimulálja, ezért a rage-et adó talentek (pl. Anger Management, Unbridled Wrath) a rotációs javaslatokkal jönnek. Más okok: túlélés vagy fenyegetés (a tankmodellbe kerül), több célpont, vagy olyan képesség, amit a modell a harcaidból mér (Mortal Strike, Bloodthirst, Deep Wounds).
- Talentek nélkül a számok nem változtak.

## 2.20.0

Rogue: mindhárom talentfa a modellben.

- A rogue mind az 54 talentje besorolva. Amelyik a sebzést, az energiát, a combo pontot vagy a találatot változtatja, azzal a modell most számol, a rangod Wowhead Forever számaival:
  - Efficient Strikes, Flawless Execution, Relentless Strikes: kevesebb energia egy Sinister Strike + Eviscerate körre;
  - Ruthlessness, Seal Fate: kevesebb Sinister Strike egy Eviscerate-hez. Seal Fate mellett a crit többet ér, ezt a felszerelési javaslat is figyelembe veszi;
  - Coup de Grace, Aggression, Lethality, Dual Wield Specialization: több sebzés;
  - Weapon Expertise: kevesebb dodge és parry; Hack and Slash: fejszével vagy karddal extra támadás, így a felszerelési javaslatban egy kard többet érhet, mint ugyanolyan buzogány;
  - a Malice és a Precision a karakterlapodon már benne van.
- Amelyikkel nem számol, annál a /wa talent megmondja, miért: túlélés (a tankmodellbe kerül), mozgás vagy lopakodás, vagy olyan képesség, ami még nincs a modellben (Backstab, Mutilate, Slice and Dice, Rupture…; ezek a rotációs javaslatokkal jönnek).
- Talentek nélkül a számok nem változtak.

## 2.19.0

Talentek: a talentek hatása egy közös kereten át jut a modellekbe, a Forever számaival.

- A talentek hatását eddig kasztonként, kézzel beírt számok adták (rogue, hunter, shaman). Most egy közös keret adja őket: a számot mindig a rangod Wowhead Forever szövegéből veszi. Például a Malice 3/5 3% crit, mert a 3. rang szövege ezt írja.
- A /wa talent most azt is kiírja, melyik talentedet számolja a modell (a számmal együtt), és melyiket még nem, indokkal: a kaszt ticketje (WA-032a – WA-032i), vagy hogy a talent nincs meg a Wowhead Forever adatában, vagy hogy a játék más rangszámot mutat. Amelyiket nem számolja, azzal a modell nem számol, és nem is talál ki rá számot.
- Javítva, mert a Forever talentjei mások, mint a Classicéi:
  - Hunter: a Classic Lethal Shots helyett a Foreveren Lethal Attacks van (rangonként +1% crit minden támadásra). Az addon eddig a Lethal Shotsot kereste, ezért ezt a talentet sosem találta meg.
  - Shaman Flurry: Foreveren rangonként 6% (6–30%). Eddig a Classic értékeivel számolt (10–30%), így 1–4. rangon túl sokat adott.
  - Shaman Elemental Fury: Foreveren 5 rangú, rangonként +20%-kal növeli a spell crit bónuszát (5/5-nél 2×). Eddig már 1 ponttól a teljes 2×-ost számolta.
  - Shaman Elemental Weapons: a Forever számaival hat az imbue-ra (Windfury 13/27/40%, Flametongue 5/10/15%, Rockbiter 7/13/20%). Az eddigi rangonkénti +2%-nak nem volt forrása.
  - Shaman, kétkezes fejsze és buzogány: a Forever talentfáiban nincs Two-Handed Axes and Maces talent. Eddig emiatt a játékban a felszerelési javaslat sosem ajánlott kétkezes fejszét vagy buzogányt, és a figyelmeztetés egy nem létező talentet kért. Most a fegyverskilled dönt: ha megvan a Two-Handed Axes vagy Two-Handed Maces skill, ajánlja, ha nincs, a figyelmeztetés a fegyvermestert említi.
- A többi kaszt talentjei még "nem számolt" állapotban vannak. Kasztonként jönnek: docs/tickets WA-032a – WA-032i.

## 2.18.0

Talentek: a Forever talentfái az addonban.

- Az addon most a teljes talentfádat ismeri, minden kasztnál: mindhárom fa minden talentjét, a helyét, a rangjait, az előfeltételét és a pontjaidat. A fák alakját a játékból olvassa.
- A rangok szövegét és számait a Wowhead Forever talent-kalkulátorának adataiból veszi (a Forevernek saját talentjei vannak, pl. a rogue Efficient Strikes vagy a mage Heating Up talentje, ezért a Classic adatai nem jók). Ez generált fájl (TalentData.lua): node scripts/build-talents.mjs --install. A CurseForge-os csomagban benne van.
- Új parancs: /wa talent. Kiírja a fáidat, az elköltött és a szabad pontjaidat, és fánként, hogy a Wowhead Forever adata hány talentben egyezik a játékkal. Ha egy talent a játékban más (másik rangszám vagy hely), vagy az adatban nincs meg, azt megnevezi: így egy Forever-frissítés nem marad észrevétlen.
- Ez az első lépés: a talentek hatása a sebzésmodellekben, a talentenkénti érték a jelenlegi felszereléseddel és a játékon belüli talent-kalkulátor a következő verziókban jön (docs/tickets, WA-032 – WA-034).

## 2.17.1

Paladin: a seal a harcnaplóból, és a Seal of Fury is sebző seal.

- Javítva: a paladin tanácsa azt írta, hogy az addon nem rögzíti a harcnapló aura-eseményeit, ezért nem tudni, melyik seal volt fent. Ez nem volt igaz: a feltöltő minden saját buff idejét harconként menti, és a seal is buffként szerepel a naplóban.
- Új a harcoldalon, "Seal a harcaidban" (mért adat): melyik seal a naplózott harcidő hány százalékában volt rajtad, és ebből mennyi volt sebző seal. A "Paladin összesítő" Seal kártyája a leggyakoribb sealt is mutatja.
- A "Nem sebez seal" megfigyelés most megnevezi, melyik seal volt fent (pl. Seal of the Crusader 95%). Hiba nem lesz belőle: a Crusader attack powert, a Wisdom manát, a Light gyógyulást ad, és hogy ez megérte-e, az a harcadatból nem mérhető. Az élő mérő harcainál megírja, hogy a seal csak a harcnaplóból látszik.
- Javítva: a Seal of Fury (34-es szinttől) Foreveren minden ütésre holy sebzést ad (Wowhead Forever spell=20419: 19 holy a legfelső rangon, pajzzsal elnyelő pajzs is). Eddig a modell az "egyéb" sebzéshez sorolta, így a Seal of Fury-t használó paladinnál a "Nem sebez seal" tévesen jelezhetett. Most sebző sealként számít; a Haditervben is megjelenik.
- A sealDamage szabály szövege a Forever tooltipjei szerint: a Righteousness és a Fury minden ütésre, a Command esélyre ad holy sebzést; a Crusader, Wisdom, Light és Justice ütésenként nem.
- Valódi naplóval ellenőrizve: egy Seal of Command-os paladin (86% Command), és egy Seal of Fury-s (66% Fury, a seal a sebzése 29%-a).

## 2.17.0

Paladin: saját modell, harcoldal és Haditerv. Ezzel mind a kilenc kasztnak van sebzésmodellje.

- A paladinnak saját sebzésmodellje van (Paladin.lua), a Wowhead Forever adatai alapján:
  - fehér ütések, 1 strength = 2 AP, az agility critet ad, egy fegyver (a paladin nem forgat két fegyvert);
  - Holy Strike (a Forever saját paladin-ütése, 10 mp cooldown): a fegyver sebzésének 25–50%-a + rangonként fix holy sebzés (6-os szinten 11–14, 60-ason 97–121) + a spell power 0,429-e;
  - Seal of Righteousness: holy sebzés minden ütésre, rangonként a tooltip képletéből (R/87–R/25 + a spell power 7,65–12%-a), a harcaid pontosítják;
  - Seal of Command (Retribution talent): az ütés 70%-a holy sebzésként esélyre; a Wowhead nem mutat proc-gyakoriságot, ezért a harcaidban mért arányt használja;
  - Judgement, Consecration, Exorcism és a Retribution Aura a harcaidból mérve;
  - szövet, bőr, mail, pajzs, és 40-től plate; fejsze, buzogány, kard, polearm.
- Harcoldal paladinnak:
  - pontszám: DPS a várthoz képest, folyamatos ütés, Holy Strike a cooldownjához képest (a harc hosszába hány fér), kárba ment manaital;
  - "Paladin összesítő": fehér ütés, Holy Strike, seal, Judgement és a többi aránya; miss, dodge, crit; Holy Strike percenként.
- Tanácsok paladinnak: a teli manánál ivott manaital hiba, ha a harcnapló igazolja; ha sok fehér ütés mellett egyik sebző seal sem sebez, az megfigyelés (az aura-eseményeket az addon nem rögzíti, így nem tudni, melyik seal volt fent).
- Holy talentfán a gyógyító, Protection talentfán a tank súlyok maradnak az enchant részben.
- Haditerv: a paladin trainer képességei fontosság szerint.

## 2.16.0

Priest: saját modell, harcoldal és Haditerv.

- A priestnek saját sebzésmodellje van (Priest.lua), a Wowhead Forever adatai alapján:
  - Smite, Mind Blast (8 mp cooldown), Shadow Word: Pain (18 mp, 3 mp-enként tick), Mind Flay (3 mp csatornázás, másodpercenként tick) és Holy Fire (direkt + DoT), rangonként a Forever tooltipjeiből;
  - a spell power együtthatók a Wowhead Forever Spell Details táblájából: Smite cast idő / 3,5 (0,429–0,714), Mind Blast 0,429, Shadow Word: Pain tickenként 0,2, Mind Flay tickenként 0,167, Holy Fire 0,75 és tickenként 0,05;
  - a harcnapló szerint Foreveren a DoT-tickek is critelnek (Shadow Word: Pain, Holy Fire), ezért a modell a tickekre is számol critet;
  - holy és shadow spell power külön (Smite és Holy Fire a holyt, a többi a shadow-t használja);
  - Shadow talentfán a töltelék a Mind Flay, egyébként a Smite; a harcaid felülírják, mit mennyit használsz;
  - szövet; tőr, egykezes buzogány, bot és pálca.
- Harcoldal priestnek:
  - pontszám: DPS a várthoz képest, folyamatos castolás (pálcával együtt), Shadow Word: Pain a 15 mp-nél hosszabb harcban (a tickekből), kárba ment manaital;
  - "Priest összesítő": a direkt varázslatok, a Mind Flay, a DoT-ok és a pálca aránya; Mind Blast percenként a 8 mp-es cooldownhoz képest; Shadow Word: Pain a harcidő arányában.
- Tanácsok priestnek: a teli manánál ivott manaital hiba, ha a harcnapló igazolja (ugyanaz a szabály, mint a mage-nél); a Mind Blast használata mért adat.
- A gyógyítást a modell nem számolja: Discipline és Holy talentfán az enchant rész a gyógyító súlyokat használja.
- Haditerv: a priest trainer képességei fontosság szerint.

## 2.15.0

Warrior: saját modell, harcoldal és Haditerv.

- A warriornak saját sebzésmodellje van (Warrior.lua), a Wowhead Forever és a WoWSims Forever adatai alapján:
  - fehér ütések, Heroic Strike a következő ütésre (rangonként +11-től +157-ig, Wowhead Forever), fegyveres specialek (Mortal Strike, Overpower, Slam, Whirlwind) fegyversebzés + fix sebzéssel; a többit (Rend, Execute, Bloodthirst) a harcaidból méri;
  - a Forever rage-szabálya: egy fehér ütés 3,46 × fegyversebesség rage-et ad, kétkezes fegyverrel 4,5 ×, critnél a dupláját, balkézzel a felét; 100 fölött a rage elvész (WoWSims Forever sim/core/rage.go). A Felszerelés oldal mutatja, mennyi rage-et adnak másodpercenként a fehér ütéseid;
  - 1 strength = 2 attack power, az agility critet ad;
  - szövet, bőr, mail, pajzs, és 40-től plate; minden közelharci fegyver; második fegyver 20-as szinttől, kétkezes mellé nem.
- Harcoldal warriornak:
  - pontszám: folyamatos ütés, a 100 fölött elveszett rage (a harcnapló rage-eseményeiből);
  - "Warrior összesítő": fehér ütés, Heroic Strike, special, Rend aránya; miss, dodge, crit; elveszett rage.
- Tanácsok warriornak:
  - a Bloodrage vagy a Charge teli rage-nél hiba, ha a harcnapló igazolja: a rage-esemény maga mondja meg, mennyi ment a 100 fölé (a Bloodrage tickjei nem számítanak, csak a megnyomott azonnali rage);
  - a passzív források (Shield Specialization, Unbridled Wrath...) 100 fölötti rage-e mért adat: ilyenkor a rage-ed tele volt;
  - ha egyetlen Heroic Strike sincs, pedig rage veszett el a 100 fölött, az oldal szól.
- A harcnapló-feldolgozó a harc közbeni rage-eseményeket is rögzíti (a tickeket külön jelölve).
- A plate páncél 40-es szinttől használható (warrior; a paladin jön).
- Haditerv: a warrior trainer képességei fontosság szerint.

## 2.14.0

Mage: saját modell, harcoldal és Haditerv.

- A mage-nek saját sebzésmodellje van (Mage.lua), a Wowhead Forever és a WoWSims Forever adatai alapján:
  - a fő varázslat a Frostbolt vagy a Fireball: amelyiket a harcaidban többször használod, harcok nélkül a tehetségfád szerint (Fire fa: Fireball);
  - a szintedhez tartozó rang a Wowhead Forever táblájából: a Frostbolt 1,5 mp-től 3 mp-ig, a Fireball 1,5 mp-től 3,5 mp-ig nő rangonként;
  - spell power-együttható: Frostbolt 0,407 (1,5 mp) és 0,814 (3 mp), Fire Blast és Scorch 0,429, Arcane Missiles 0,286 rakétánként (Wowhead Forever). A Fireballnál a Wowhead nem mutat együtthatót: a modell a Frostbolt mintáját követi (cast idő / 3,5), és ezt ki is írja;
  - a felszerelésnél a spell power és az intellect számít, a strength és az agility nem; a pálca a távolsági helyre megy, a sebzése nem nő a spell powerrel;
  - szövetpáncél; tőr, egykezes kard, bot és pálca.
- Harcoldal mage-nek:
  - pontszám: folyamatos castolás (a fő varázslat a rangja szerinti cast idővel, pálcalövésekkel együtt), kárba ment manaital vagy mana gem;
  - "Mage összesítő": honnan jön a sebzés (direkt varázslat, DoT, AoE, pálca), a fő varázslat percenként, crit és miss aránya, manaitalok.
- Tanácsok mage-nek:
  - a manaital vagy mana gem teli manánál hiba, ha a harcnapló igazolja: a mana-esemény maga mondja meg, mennyi ment a maximum fölé. Hiba, ha legalább a fele elveszett; a kisebb túlcsordulás csak mért adat;
  - sok pálcázás (nem megállapítható: a manád a harc alatt nem látszik).
- A harcnapló-feldolgozó a harc közbeni manaitalokat és mana gemeket is rögzíti ("Restore Mana", "Replenish Mana"), a kapott manával és a maximum fölötti résszel.
- Haditerv: a mage trainer képességei fontosság szerint (alap, helyzeti, kihagyható: Slow Fall, teleportok, portálok).
- Az enchant-ajánló mage-nél is a sebzésmodell DPS-ét használja.

## 2.13.0

Enchantok a szerepedre, minden kasztnak.

- A Felszerelés oldalon új rész: "Enchantok a szerepedre". Minden viselt tárgyadhoz a legjobb enchantok, a szerepedhez mérve: sebzőnek a sebzés, tanknak a túlélés, gyógyítónak a gyógyítás számít.
- A szerepet a tehetségfáidból olvassa (ahol a legtöbb pontod van): gyógyító a Restoration Druid és Shaman, a Holy Paladin, a Discipline és a Holy Priest; tank a Protection Warrior és Paladin, és a Feral Druid, ha Bear Formban vagy. Gombbal kézzel is választhatsz: automatikus, DPS, Tank, Gyógyító.
- Hogyan pontoz:
  - sebző, akinek a kasztját a sebzésmodell ismeri (rogue, hunter, shaman, druid, warlock): a modell DPS-e a jelenlegi tárgyaddal és az enchanttal;
  - minden más esetben a WoWSims Forever motor saját súlytáblája (EP) arra a specre: Bear tank, Protection Warrior, Holy és Discipline Priest, Shadow Priest, Retribution Paladin, Fury és Arms Warrior. Ahol a motornak nincs saját táblája (Protection Paladin, Holy Paladin, Restoration Druid és Shaman), a legközelebbi specét használja, és ezt ki is írja;
  - az enchant számait a motor saját átváltásaival számolja (14 crit rating = 1% crit, 12 dodge rating = 1% dodge, 10 életerő / Stamina);
  - a proc enchantok (Crusader, Fiery Weapon) listán vannak, de pontszám nélkül: a gyakoriságuk nincs megadva.
- Látszik, melyik tárgyadon van már enchant (a tárgylinkből), mennyibe kerülnek a reagensek (AH vagy vendor), és mekkora enchanting skill kell hozzá.
- Az enchantok a kasztmodell nélküli kasztoknál (mage, warrior, paladin, priest) is megjelennek a Felszerelés oldalon.
- Az enchantok adatai a Wowhead Forever leírásaiból jönnek (a Forever értékei eltérnek a Classicétól): node scripts/build-enchants.mjs --install. Az Enchants.lua generált fájl, nincs a repóban.

## 2.12.1

- A Felszerelés oldal most pálcát is ajánl (warlock). A Wowhead Forever a pálcáknak csak a DPS-ét és a sebességét adja, sebzéstartományt nem, ezért eddig a pálcák sebzés nélkül kerültek a játékadatba, és az oldal kihagyta őket. Most az átlagos ütés a DPS × sebesség, így a pálca DPS-e pontos.
- Ugyanez a hiány érintett öt dobófegyvert (Thrown) is: a hunter modellje most ezeket is értékeli.
- A játékadatot újra kell építeni, hogy az új számok bekerüljenek: npm run addon:recipes.

## 2.12.0

Warlock: saját modell, harcoldal és Haditerv.

- A warlocknak saját sebzésmodellje van (Warlock.lua), a Wowhead Forever és a WoWSims Forever motor adatai alapján:
  - Shadow Bolt (1,7 mp, a spell power 48,6%-a), DoT-ok, drainek, a démon és a pálca;
  - a felszerelésnél a spell power és az intellect számít, a strength és az agility nem; a pálca a távolsági helyre megy, a sebzése nem nő a spell powerrel;
  - szövetpáncél; tőr, egykezes kard, bot és pálca.
- Harcoldal warlocknak:
  - pontszám: folyamatos castolás (a pálcalövésekkel együtt), DoT a hosszabb harcban, kárba ment Life Tap;
  - "Warlock összesítő": honnan jön a sebzés (direkt varázslat, DoT, drain és Wrack, démon, pálca), a DoT-ok a harcidő hány százalékában sebeztek (a tickekből: a Corruption, az Immolate és a Siphon Life 3, a Bane of Agony 2 mp-enként), Life Tap.
  - A Wrack alatt a DoT-ok gyorsabban tickelnek, ezért ilyenkor a tickekből számolt érték felfelé torzít; az oldal ezt ki is írja.
- Tanácsok warlocknak:
  - a Life Tap teli manánál hiba, ha a harcnapló igazolja: a mana-esemény maga mondja meg, mennyi ment a maximum fölé. Hiba, ha egy Life Tap a manája legalább felét elvesztette (az életerőt ugyanúgy kifizetted); a kisebb túlcsordulás csak mért adat;
  - ritkán sebző DoT-ok (nem megállapítható: a manád és a célpont élete nem látszik), alig sebző démon.
- A harcnapló-feldolgozó a harc közbeni Life Tapeket is rögzíti, a kapott manával és a maximum fölötti résszel.
- Ismert hiány: a dungeon-loot adataiban a pálcáknak nincs sebzése, ezért a Felszerelés oldal pálcát nem ajánl; a felvett pálcádat a modell ismeri.

## 2.11.0

Druid: saját modell, harcoldal és Haditerv.

- A druidnak saját sebzésmodellje van (Druid.lua), a WoWSims Forever motor és a Wowhead Forever adatai alapján:
  - Cat Form előtt varázsló (Wrath, Moonfire, bot), utána Cat Form; hogy megtanultad-e, a varázskönyvedből látszik;
  - Cat Formban a mancs másodpercenként üt, a sebzése a főkezes fegyvered DPS-e: a fegyver sebessége nem számít, csak a DPS-e. A felszerelés-összehasonlítás is így számol;
  - a Cat Formban olvasott attack powert az addon megjegyzi, és akkor is azzal számol, ha éppen más formában vagy;
  - 1 agility = 1 AP Cat Formban: ez a klasszikus szabály, Foreverre nincs ellenőrizve, és a modell jegyzete ezt meg is mondja.
- Harcoldal druidnak:
  - pontszám: Cat Formban ütések folyamatossága, kárba ment energia, a finisherek combo pontjai, Rake a hosszabb harcban; Cat Form nélkül varázslatok percenként;
  - "Druid összesítő": honnan jön a sebzés (mancs, Cat Form-képesség, vérzés, medve, varázslat), a Rake és a Rip a harcidő hány százalékában vérzett (a tickekből: a Rake 3, a Rip 2 mp-enként), a finisherek átlagos combo pontja, teli energia.
- Tanácsok druidnak:
  - a kevés (1–2) combo pontos Ferocious Bite csak akkor hiba, ha a harcnapló igazolja: ugyanaz a szabály, mint a rogue Eviscerate-jénél (nem ölt, krittel sem ölt volna, és a célpont még legalább 8 mp-ig élt);
  - teli energia, ritka Rake (ez nem megállapítható: a harc várható hossza nem látszik), sok mellé ütés.
- Haditerv és Felszerelés druidnak: a trainer képességei rangsorolva; bőr- és szövetpáncél, buzogány, kétkezes buzogány, bot, ököl és tőr.
- A harcnapló-feldolgozó a Ferocious Bite-ot is rögzíti, a célpont életerejével együtt. Egy finisher combo pontja most a cast saját költségéből jön, ha a napló megadja; a számlálóból csak akkor, ha nem. A rogue Eviscerate-átlaga ezért pontosabb lett: a valódi naplóban 3,2 helyett 3,4.
- A Tiger's Fury Foreveren nincs a játékban (Wowhead Forever), ezért a modell nem is számol vele.

## 2.10.0

A kilenc kaszt modellje, és a motor három referenciafüggvénye.

- Új a harcoldalon, "Modell a kasztodhoz":
  - a kasztod mindhárom specje, és mi modellezi őket a WoWSims Forever motorban (d5144855): "Alpha" közösségi modell, vagy "GearPlanner";
  - a GearPlanner gyógyító specek csak felszerelést terveznek, ezekből HPS- vagy rotációs pontszám nem igazolható;
  - van-e hozzá Waystone szintezési modell (rogue, hunter, shaman);
  - a te fád, a talentpontjaid alapján;
  - 60 alatt, hogy a motor csak 60-as karaktert épít, ezért nincs szintazonos referencia. A saját mért adataid ettől még használhatók.
- Referenciafüggvények, a motor kódjából ellenőrizve:
  - Sinister Strike: +AP / 14 × a normalizált fegyversebesség (tőr 1,7, egykezes 2,4, kétkezes 3,3, távolsági 2,8). +140 AP egykezes karddal +24, tőrrel +17.
  - Hunter pet: a melee és a ranged AP közül a nagyobbik 10%-a, idézéskor rögzül. 700 / 1000 AP esetén +100.
  - Warlock démon: S = spell damage + max(shadow, fire); AP 0,17 × S, spell damage 0,10 × S. 300 / 100 / 50 esetén +68 AP és +40 spell damage.
  - A harcoldal mutatja a te értékeidet: a rogue Sinister Strike-ját, a hunter petjét, a warlock démonját.
- Javítva: a rogue modell a Sinister Strike-ot eddig a fegyver saját sebességével számolta. Foreveren a normalizált sebesség számít, így egy lassú (2,7-es) kard Sinister Strike-ja kevesebbet nyer az AP-ból, mint eddig mutatta. Ez a felszerelés-összehasonlítást is pontosítja. A webes modell ugyanígy számol.
- A "Referencia-szimuláció" sor most megnevezi a kasztod és a specced modelljét, GearPlanner specnél pedig azt is, hogy ott nincs referencia.

## 2.9.2

Javítások egy átnézés után. Mindhárom ugyanazt a szabályt sértette: csak azt mondjuk, ami igazolt.

- Kevés pontos Eviscerate:
  - "Indokolt" csak akkor jelenik meg, ha minden 1–2 pontos ellenőrizhető volt. Ha van ellenőrizetlen (régebbi napló, élő mérő, vagy nem látszik a célpont élete), akkor "nem megállapítható", és kiírja, hány indokolt és hány nem ellenőrizhető.
  - Hiba csak akkor, ha a célpontnak több mint négyszer annyi élete maradt, mint az ütés normál sebzése. A sebzés dobott része legfeljebb kétszerese a legkisebbnek, ehhez jön a krit (WoWSims Forever: csak a rang alapsebzése szór).
  - A blokkolt rész is beszámít.
  - Az ismeretlen max életerő "?", nem 0.
- Cooldownok: az élő mérő harcai ténylegesen kimaradnak. Eddig, ha volt bennük cast, beszámítottak, pedig a leírás mást mondott.
- A webes harcoldal és a coach ugyanígy számol.

## 2.9.1

- Javítva: a Stormstrike cooldownja Foreveren 8 mp (Wowhead Forever), nem 20, mint Classicban. A shaman modell ezért 10 mp-enként számol vele, a cooldownja 80%-ával. A pontszám percenként 6-nál ad teljes pontot (8 mp-es cooldownnal legfeljebb 7,5 lehet), és a szövege is 8 mp-et mond.

## 2.9.0

Új a harcoldalon: cooldownok kihasználtsága.

- A harcnapló castjaiból számolja, hogy a harcidő hány százalékában töltődött egy cooldownos képesség. A módszer a WoWAnalyzer CastEfficiency normál ága: befejezett töltődések, plusz a harc végén még futó töltődés, osztva a harcidővel.
- Csak a Foreverre ellenőrzött cooldownokkal számol (Wowhead Forever): Shank 10 mp, Blade Flurry 2 perc, Kidney Shot 20 mp, Arcane Shot 6 mp, a shockok közös 6 mp-e, Stormstrike 8 mp.
- Minden sor mutatja, miből jött: hány harc, mennyi harcidő, abból mennyi töltődés, hány mp húzódott át az előző harcból, és a cooldown forrása.
- Csak az első használat utáni harcok számítanak, mert előtte lehet, hogy még nem volt meg a képesség. Amit még sosem használtál, az nem 0%, hanem nincs sora.
- Csak a harcnapló harcai számítanak (2.9.2-től ténylegesen): az élő mérő harcának ideje a mérő sessionjéből jön, a castjainak ideje a harci óráról, és a kettő nem feltétlenül egyezik.
- A reaktív képességek (Riposte parry után, Kick egy castra) kimaradnak: hogy mikor lehetett használni, azt egy esemény dönti el, nem a töltődés.
- Az alacsony érték nem hiba, és nem is így jelenik meg.

## 2.8.3

Az első bizonyítható hiba: a kevés combo pontos Eviscerate, a harcnaplóból.

- A feltöltő minden Eviscerate-hez elmenti:
  - a combo pontokat, a cast saját költségéből;
  - a célpont életerejét előtte, ami a harcnapló szerint utána maradt plusz a sebzés;
  - a sebzést, és hogy kritelt-e vagy ölt-e;
  - hogy a célpont utána még meddig élt.
- Hiba csak akkor, ha mind igaz: 1–2 pont, eltalálta és nem ölt, a célpontnak több mint kétszer annyi élete maradt, mint a sebzés (krittel sem halt volna meg), és utána még legalább 8 mp-ig élt. Ennyi idő alatt 1–2 pont még felépíthető.
- A hiba felsorolja az eseteket (időpont, célpont, pontszám, életerő előtte, sebzés, hátralévő idő), így mindegyik visszakereshető a naplóban.
- Ha a kevés pontos Eviscerate-ek mind ölők vagy indokoltak voltak, nem hibaként jelenik meg, hanem megfigyelésként. Élő harcnál, ahol a célpont élete nem látszik, marad a "nem megállapítható".
- Javítva: a játéknak írt harcnapló-harcokból eddig kimaradt a pet, a túlsebzés és a "miből számoltuk", ezért a harcoldal ezeket nem mutatta.

## 2.8.2

A tanácsok szabályai Foreverre ellenőrizve: 17-ből 16, forrással.

- Forrás: a WoWSims Forever motor kódja (d5144855) a mechanikához, a Wowhead Forever spell-adatai a költséghez, cooldownhoz, szinthez és hatáshoz
- Ellenőrizve: teli energia, Eviscerate combo pontonként, Slice and Dice, parry csak szemből, Instant Poison 20-tól, glancing, hit, hunter pet, a hunter 8 yardos holttere, Serpent Sting, Arcane Shot, Aspect of the Hawk, a shockok közös 6 mp-es cooldownja, Searing Totem, Windfury, Lightning Shield
- Javítva a Forever szerint:
  - a glancing esélye azonos szintű mobon is 10%, és minden hiányzó fegyverskill-pont +2%
  - a Windfury Foreveren 2 extra támadást ad (Classicban 1-et)
- Nem ellenőrizhető: "az enhancement shaman sebzésének nagyja a fegyver" játékstílus, nem szabály; megfigyelés marad
- A tanácsok továbbra sem mondanak hibát: a szabály most már igazolt, de a döntés pillanatának állapota (a célpont élete, a manád, a pet, hol álltál) nem látszik a harcadatból; ezt a tanács meg is írja

## 2.8.1

Tanácsok: hibát csak akkor jelez, ha a harcadat és egy Foreverre ellenőrzött szabály igazolja.

- Minden tanács egy mért ténnyel kezdődik, utána jön, mit érdemes kipróbálni ("ha ...")
- Szürkén alatta: miért nem mondható hibának, vagyis mi nem látszik a harcadatból (például a célpont életereje az Eviscerate pillanatában, a manád, a pet állapota, hol álltál), és hogy a szabály Foreverre nincs ellenőrizve
- Három fajta: **mért adat**, **megfigyelés**, **nem megállapítható**; **hiba** csak ellenőrzött szabállyal és teljes adattal lehet. Egyik szabály sincs még a Forever 1.60.1-re ellenőrizve, ezért most egyetlen tanács sem hibajelzés
- Rogue, hunter és shaman tanácsok, a Haditerv "Tanácsok a harcaid alapján" része is
- A pontszám mellett: egy alacsony rész önmagában nem bizonyított hiba

## 2.8.0

Harc oldal: minden számnál látszik, miből jött és milyen fajta szám.

- Új "Honnan a számok" táblázat a kiválasztott harchoz: saját sebzés, pet sebzése, időtartam, DPS (saját + pet és pet nélkül), várt DPS, mért/várt arány, adatforrás
  - mindegyiknél az állapot: **mért** (harcnaplóból vagy a játék damage meteréből), **becsült** (óra szerinti hossz, a célpont ütései, nem igazolt pet), **szimulált** (a Waystone saját modellje), **nem értékelhető** (ilyenkor "–", nem 0)
  - és hogy miből számolta: melyik forrás, melyik képlet, mi hiányzik
- A harcnapló mostantól effektív sebzést számol: a túlsebzés (overkill) a gyilkos ütésből levonva
- A pet csak akkor a tiéd, ha a harcnapló jelzői szerint a tiéd (név alapján nem párosít); a damage meter pet-sora "részleges", ha közben újrahívtad
- A várt DPS-hez csak azonos szinten (és ha a harc rögzítette, azonos felszereléssel) hasonlít; másképp a pontszám DPS-része és az arány kimarad
- A játékban rögzített harc megjegyzi a felszerelést és a damage meter sessionjét; ugyanannak a sessionnek a későbbi frissítése nem ad hozzá új harcot
- WoWSims-referencia: nincs bekötve, és 60 alatt a Forever motor nem is ad szintazonos referenciát; a táblázat ezt "nem értékelhető"-ként mutatja

## 2.7.0

Shaman: a Haditerv, a Felszerelés és a Harc oldal mostantól shamannal is működik (1–60).

- Sebzésmodell (enhancement szintezés):
  - közelharc egy fegyverrel (kétkezes, vagy egykezes + pajzs), a fegyver-imbue szorzójával: Rockbiter, 10-től Flametongue, 30-tól Windfury (lassú kétkezesen a legjobb)
  - Earth Shock és Lightning Bolt rangonként, spell powerrel (a 20. szint előtti rangok kisebb együtthatóval)
  - Searing Totem, Stormstrike (40-től, talenttel), Flurry, Thundering Strikes, Elemental Fury
  - mindent a rögzített harcaidhoz igazít: ütések aránya, dodge, shock és Lightning Bolt percenként, az imbue és a totem sebzése
- Felszerelés:
  - shamannak való tárgyak: bot, buzogány, balta, ököl, tőr, pajzs; mail 40-től
  - a kétkezes balta és buzogány csak a Two-Handed Axes and Maces talenttel (a talentek beolvasása után)
  - strength, agility, intellect és spell power a tárgyakon (a Forever "+spell damage" tárgyai is)
- Haditerv: shaman trainer képességek (Earth Shock, Lightning Shield, imbue-k, totemek, Ghost Wolf), mi az alap és mi kihagyható
- Harc oldal shamannal:
  - pontszám: DPS a várthoz képest, ütések folyamatossága, shock percenként, totem a hosszú harcban, Stormstrike cooldownra
  - shaman összesítő: közelharc, imbue, varázslat, totem és DoT része, ütések aránya, shock percenként, Lightning Shield uptime
  - shaman tanácsok (sok castolás, ritka shock, nincs totem vagy Windfury, Lightning Shield)

## 2.6.0

Hunter: új **Pet** oldal, lőszerár, és a Harc oldal hunterre szabva.

- Pet oldal (`/wa pet`):
  - a petedet olvassa: család, szint, training point, boldogság, ismert rangok
  - mit taníts neki: a következő rang, mennyi training point, és ha még nem tudod tanítani, melyik állatot szelídítsd meg érte (hol, hányas szinten)
  - a legjobb sebző és tank pet a szintedhez: a család szorzója × a támadási sebesség (a Forever gyors állatai, például a Broken Tooth 1.0 mp-cel)
  - családok: sebzés, páncél, élet, mit eszik, mire jó, milyen képességeket tanulhat
  - bestiárium: mind a 666 szelídíthető állat a Wowhead Forever adataiból, kereshetően (név, család, zóna, képesség)
  - képességek rangonként: pet-szint, training point, mit csinál
- Lőszer:
  - a kereskedőnél látott árat megjegyzi (különben AH-ár vagy becslés)
  - 200 darab ára és egy óra folyamatos harc lőszerköltsége a Haditervben
- Harc oldal hunterrel:
  - a pet sebzése mostantól a tiéd (harcnapló és játékban rögzített harc is), "Pet: …" sorokkal
  - pontszám hunternek: DPS a várthoz képest, Auto Shot folyamatossága, a pet része, távolság, Serpent Sting, lövések percenként
  - hunter összesítő: honnan jön a sebzés (távolsági, pet, közelharc, DoT), képességek percenként és használatonként, Auto Shot-, Serpent Sting- és Aspect of the Hawk-uptime
  - hunter tanácsok a rogue-é helyett (gyenge pet, sok közelharc, sok miss, nincs Sting, ritka Arcane Shot)

## 2.5.0

A Haditerv és a Felszerelés oldal mostantól **hunterrel** is működik, 1-től 60-as szintig.

- Hunter sebzésmodell:
  - Auto Shot, lőszer és tegez-gyorsítás
  - Arcane Shot, Multi-Shot és Aimed Shot
  - Raptor Strike és közelharc a pet előtti szinteken
  - a pet és a Serpent Sting
  - a rögzített harcaidból kalibrálva
- Távolsági fegyverek (íj, puska, számszeríj, hajítófegyver), kétkezes fegyverek, mail páncél 40-től.
- Haditerv:
  - hunter trainer-képességek fontosság szerint
  - lőszer-ajánlás a szintedhez
  - tanácsok a harcaid alapján (kevés Auto Shot, sok közelharc, gyenge pet)
- Javítás minden kasztnak:
  - a dungeon-loot hit és crit értékei ratingek voltak, nem százalékok (10 hit rating = 1% hit, 14 crit rating = 1% crit)
  - a gyűrűk, nyakláncok, trinketek és köpenyek eddig kimaradtak az ajánlásokból

## 2.4.0

Az addon új neve **Waystone**.

- Új név és logó: ablakcím, chat-előtag, minimap gomb és az addonlista ikonja.
- Új parancs: `/waystone` (a `/wa` és a `/wowassistant` továbbra is működik).
- A mentett adatok és beállítások megmaradnak.

## 2.3.1

Első nyilvános kiadás.

- `/wa` főablak: terv, harc, felszerelés és szakmák oldal, kereséssel.
- Harci napló a játék saját sebzésmérőjéből, harci pontszámmal.
- Vendor gyártás: melyik gyártott tárgy hozza a legtöbb pénzt egy eladással, a megadott darabszámra,
  az aukciósház élő áraival (minden szakma 10 legjobb receptjére).
- Session sáv (XP, arany, idő) és Azeroth Chronicle napló.
- Minimap gomb.

# Changelog

## 1.2.1
- Privacy mode: the Baganator bag title reads "Bags" (it read "Bag Slots"). The name is now cut out of Baganator's own title instead of being replaced with the game's text.
- README: screenshots.

## 1.2.0
- **Privacy mode** (`/tradesman privacy`) for screenshots and streaming. Baganator's bag and bank titles drop your character name ("Bags", "Bank"), and character names in item tooltips (Tradesman's alt lines and Syndicator's inventory lines) are replaced by the character's class. Baganator's own files are left untouched, so its updates don't undo this.

## 1.1.0
- **Alt tracking:** every character you log in on is remembered: professions, skill and known recipes. At login, Tradesman also checks every recipe of your professions, so opening the windows is no longer needed for alts to see them.
- Gold border on items that only one of your alts would get a skill point from.
- Tooltips list the alts that would get a point, with profession and skill. Hold Shift for their recipes.
- Baganator: an alt's bags and bank are judged for that alt.
- Only characters you can mail to count (same faction and ruleset) unless you use `/tradesman alts all`.
- New commands: `/tradesman alts` (plus `tooltip`, `borders` and `all`) and `/tradesman forget <name>`.
- Characters are now saved under the same key Syndicator uses ("Name Surname-PvE"). 1.0.0 saved them by first name only; those records move over automatically.

## 1.0.0
- First release.
- Purple borders on bag items that are reagents of a known recipe that still gives you a skill point. Blue borders for Cooking, Fishing and First Aid.
- Item tooltips list every profession and recipe that uses the item, with the level each recipe is learned at, coloured by skill-up chance. Purple or blue lines would give you a point. Hold Shift for the full list.
- Crafted items show the profession that makes them.
- Baganator support (icon-corner widget) and Blizzard bags.
- Recipe data generated from the Forever 1.60.1.71309 client tables: 2,158 recipes.
- Profession windows are read whenever you open them. Every character's professions and known recipes are saved for later cross-character features.

<div align="center">

# Tradesman

**See at a glance which items in your bags still level your professions in World of Warcraft: Forever.**

</div>

---

## Screenshots

### Your bags at a glance
*Purple: reagents that still give a Blacksmithing or Mining point. Blue: the same for Cooking and First Aid. The green rims are the game's own quality borders.*

![Bags with Tradesman borders](docs/bags.png)

### Tooltips
| Copper Bar | Linen Cloth | Malachite |
|---|---|---|
| ![Copper Bar tooltip](docs/tooltip-copper-bar.png) | ![Linen Cloth tooltip](docs/tooltip-linen-cloth.png) | ![Malachite tooltip](docs/tooltip-malachite.png) |
| Blacksmithing recipes that give a point are purple, with orange levels as in the profession window. Mining's Lodestone has gone grey, Smelt Bronze isn't learned yet, and the bars are *Made by Mining*. | Purple for Blacksmithing, blue for First Aid. Other professions are listed dimmed, and Shift shows the rest. | Recipes you know versus recipes you haven't learned yet. |

*Taken in privacy mode (`/tradesman privacy`), so character names show as their class.*

## Features

- **Purple borders** on bag items that are a reagent of a recipe you know **and** that would still give you a skill point in one of your main professions (Blacksmithing, Mining, Tailoring...).
- **Blue borders** for the same thing in Cooking, Fishing and First Aid, the professions every character can have. When an item qualifies for both, purple wins.
- **Tooltips** on every crafting item list each profession and recipe that uses it, with the skill level the recipe is learned at:
  - lines that would give *you* a point are purple (or blue),
  - for your own professions the level is coloured like the profession window colours it (orange, yellow, green, grey),
  - recipes you know but that went grey, and recipes you haven't learned yet, are greyed out,
  - other professions are listed too, dimmed, so you can tell what an item is good for.
  - Five recipes per profession are shown; hold **Shift** to see all of them.
- Crafted items say which profession makes them ("Made by Blacksmithing  35").
- **Alts:** every character you log in on is remembered: their professions, skill and known recipes.
  - Items that none of your own recipes need, but that one of your **alts** would get a point from, get a **gold border**.
  - Tooltips get a *Your alts would get a point* section with each alt, the profession and their skill. Hold **Shift** to see the alt's recipes.
  - In Baganator, when you look at an alt's bags or bank, items are judged **for that alt** (purple and blue for the alt, gold for everyone else).
  - Only alts you can mail to count by default: same faction and same ruleset (PvE, PvP, RP, HC). `/tradesman alts all` counts everyone.
- Works with **Baganator** (bags, bank, category and bag views) and with Blizzard's own bags.
- No libraries and no dependencies.

## How it decides

An item gets a border when **all** of these are true for at least one recipe that uses it:

1. The recipe belongs to a profession you have.
2. You know the recipe (or you turned on `/tradesman learnable` and could learn it now).
3. Your skill is below the recipe's grey level, so crafting it can still give a point.
4. You're not at your rank cap. At 75/75, for example, nothing gives a point until you train the next rank.

The recipe data (reagents, plus the yellow and grey levels) comes from the Forever client's own tables, so it matches the game. Your skill comes from the game. What you know comes from the game too, and **every time you open a profession window** Tradesman reads that window and uses its colours as the final word.

> **Tip:** log in once on every character (and open each profession window once). From then on Tradesman knows that character's recipes for your alts too. What it knows about an alt is from that alt's last login, so it catches up when you play them.

Holding raw materials doesn't level a gathering profession. Copper Ore only counts for Mining through *Smelt Copper*, and in Forever you learn that at Mining 25. Below 25 the tooltip shows Smelt Copper as *not learned*, and the ore gets no border until then.

## Installation

1. Copy the `Tradesman` folder into `World of Warcraft\_forever_\Interface\AddOns`. The folder must be named exactly **`Tradesman`**.
2. Restart the game or type `/reload`, and make sure **Tradesman** is enabled in your AddOns list.
3. **Baganator users:** Tradesman adds itself as an icon-corner widget named *Tradesman: profession border* (top-right list). It never takes up the corner, because it only draws the border. If you ever switch it off in Baganator's *Icons* settings, the borders go away. `/tradesman status` tells you if that happened.

## Commands

| Command | What it does |
|---|---|
| `/tradesman` | Lists all commands (`/tm` works too) |
| `/tradesman status` | Your professions, skill, recipes known, and whether each window has been read yet |
| `/tradesman item <item>` | Explains why an item does or doesn't get a border (shift-click the item into the command) |
| `/tradesman borders` | Turns the bag borders on or off |
| `/tradesman tooltip` | Turns the tooltip lines on or off |
| `/tradesman lines <1-30>` | How many recipes are shown per profession before "and N more" (default **5**) |
| `/tradesman other` | Shows or hides professions you don't have in tooltips |
| `/tradesman learnable` | Also marks items for recipes you could learn right now but haven't yet |
| `/tradesman alts` | Lists your characters, their professions and when Tradesman last saw them |
| `/tradesman alts tooltip` | Shows or hides the alt section in tooltips |
| `/tradesman alts borders` | Turns the gold alt borders on or off |
| `/tradesman alts all` | Counts every character, not just the ones you can mail to |
| `/tradesman forget <name>` | Removes a deleted character (e.g. `/tradesman forget Name Surname`) |
| `/tradesman privacy` | Privacy mode for screenshots and streaming: Baganator's "Name's Bags" and "Name's Bank" titles read just "Bags" and "Bank", and character names in item tooltips (Tradesman's alt lines and Syndicator's inventory lines) show the class instead |

## Updating the recipe data

`Data/Recipes.lua` is generated. When a Forever patch adds recipes, re-run:

```bash
python tools/gen_recipes.py <build> "<WoW>/_forever_/Interface/AddOns/WhatsTraining/Crafting/Recipes/Camelot"
```

`<build>` is the client version (for example `1.60.1.71309`, see `.build.info` in your WoW folder; the product is `wowf`). The script downloads the client tables from [wago.tools](https://wago.tools). The WhatsTraining folder is optional. It supplies the level each recipe is learned at, and the list of recipes Forever actually offers.

Until then, any recipe you know that the data doesn't have yet is picked up from your profession window and works anyway.

## Compatibility

- **Game:** World of Warcraft: Forever (Interface `16001`).
- **Bags:** Baganator, Blizzard's bags. Other bag addons get the tooltips but not the borders.

## License

[MIT](LICENSE). The recipe levels come from WhatsTraining (MIT), see [THIRD_PARTY.md](THIRD_PARTY.md).

#!/usr/bin/env python3
"""
Builds Data/Recipes.lua for Tradesman from the game's own DB2 tables.

    python tools/gen_recipes.py <build> [WhatsTrainingRecipesDir] [--out Data/Recipes.lua] [--cache DIR]

  <build>   the WoW: Forever client build, e.g. 1.60.1.71309 (see the launcher, or
            .build.info in the WoW folder; product "wowf").
  WhatsTrainingRecipesDir  optional: ...\\AddOns\\WhatsTraining\\Crafting\\Recipes\\Camelot
            Its "skill = N" values are the trainer/recipe requirement (the level at which
            a recipe turns orange), which the DB2 tables do not carry. Its recipe list is
            also what Forever actually offers, so only recipes it lists are kept (the DB2
            also holds Season of Discovery and unreleased recipes). Without it every DB2
            recipe is kept and the orange level falls back to the DB2 minimum (often 1).

Tables are downloaded as CSV from wago.tools and cached in --cache (default: a
"db2-<build>" folder next to this script).

What comes from where
  SkillLineAbility  which profession a recipe spell belongs to, its yellow
                    (TrivialSkillLineRankLow) and grey (TrivialSkillLineRankHigh) levels
  SpellReagents     the reagent item ids and counts
  SpellEffect       the item a recipe creates (effect 24, CREATE_ITEM)
  WhatsTraining     the orange (learn) level, MIT licensed, see THIRD_PARTY.md
"""
import argparse
import csv
import glob
import os
import re
import sys
import urllib.request

PROFESSIONS = {
    164: "Blacksmithing",
    165: "Leatherworking",
    171: "Alchemy",
    197: "Tailoring",
    202: "Engineering",
    333: "Enchanting",
    186: "Mining",
    182: "Herbalism",
    393: "Skinning",
    755: "Jewelcrafting",
    185: "Cooking",
    356: "Fishing",
    129: "First Aid",
}
TABLES = ["SkillLineAbility", "SpellReagents", "SpellEffect", "SpellName"]
CREATE_ITEM = "24"


def fetch(build, cache):
    os.makedirs(cache, exist_ok=True)
    for table in TABLES:
        path = os.path.join(cache, table + ".csv")
        if os.path.exists(path) and os.path.getsize(path) > 0:
            continue
        url = f"https://wago.tools/db2/{table}/csv?build={build}"
        print("downloading", url)
        req = urllib.request.Request(url, headers={"User-Agent": "tradesman-gen-recipes"})
        with urllib.request.urlopen(req, timeout=300) as resp, open(path, "wb") as out:
            out.write(resp.read())


def rows(cache, table):
    with open(os.path.join(cache, table + ".csv"), encoding="utf-8", newline="") as f:
        yield from csv.DictReader(f)


def read_whatstraining(folder):
    learn = {}
    if not folder:
        return learn
    for path in glob.glob(os.path.join(folder, "*.lua")):
        text = open(path, encoding="utf-8").read()
        for line in text.splitlines():
            spell = re.search(r"\{ spell = (\d+)", line)
            skill = re.search(r"\bskill = (\d+)", line)
            if spell and skill and "rank =" not in line:
                learn[int(spell.group(1))] = int(skill.group(1))
    return learn


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument("build")
    ap.add_argument("whatstraining", nargs="?")
    ap.add_argument("--out", default=os.path.join(here, "..", "Data", "Recipes.lua"))
    ap.add_argument("--cache")
    args = ap.parse_args()
    cache = args.cache or os.path.join(here, "db2-" + args.build)

    fetch(args.build, cache)
    learn = read_whatstraining(args.whatstraining)

    reagents = {}
    for r in rows(cache, "SpellReagents"):
        items = []
        for i in range(8):
            item, count = int(r[f"Reagent_{i}"]), int(r[f"ReagentCount_{i}"])
            if item > 0 and count > 0:
                items += [item, count]
        if items:
            reagents[int(r["SpellID"])] = items

    creates = {}
    for r in rows(cache, "SpellEffect"):
        if r["Effect"] == CREATE_ITEM and r["EffectIndex"] == "0" and int(r["EffectItemType"]) > 0:
            creates.setdefault(int(r["SpellID"]), int(r["EffectItemType"]))

    names = {int(r["ID"]): r["Name_lang"] for r in rows(cache, "SpellName")}

    recipes = {}
    for r in rows(cache, "SkillLineAbility"):
        line, spell = int(r["SkillLine"]), int(r["Spell"])
        if line not in PROFESSIONS or spell not in reagents or spell in recipes:
            continue
        if learn and spell not in learn:
            continue  # not obtainable in Forever (Season of Discovery, unreleased, removed)
        low, high = int(r["TrivialSkillLineRankLow"]), int(r["TrivialSkillLineRankHigh"])
        if int(r["NumSkillUps"]) <= 0:
            high = 0  # never gives a point
        orange = learn.get(spell) or int(r["MinSkillLineRank"]) or 1
        recipes[spell] = (line, orange, low, high, creates.get(spell, 0), reagents[spell])

    used = sorted({p for p in (v[0] for v in recipes.values())})
    out = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- GENERATED by tools/gen_recipes.py from WoW: Forever build %s. Do not edit by hand.\n" % args.build)
        f.write("-- [recipeSpellID] = { skillLine, orange, yellow, grey, createdItemID, reagentItemID, count, ... }\n")
        f.write("--   orange = level the recipe is learned at; yellow / grey = where skill-ups get less likely / stop\n")
        f.write("--   (green starts halfway between). grey 0 = never gives a skill point.\n")
        f.write("local _, T = ...\n")
        f.write('T.DATA_BUILD = "%s"\n' % args.build)
        f.write("T.RECIPES = {\n")
        for line in used:
            f.write("\t-- %s\n" % PROFESSIONS[line])
            for spell, (l, orange, low, high, made, items) in sorted(
                    recipes.items(), key=lambda kv: (kv[1][1], kv[1][2], kv[0])):
                if l != line:
                    continue
                vals = [l, orange, low, high, made] + items
                f.write("\t[%d] = { %s }, -- %s\n" % (spell, ", ".join(map(str, vals)),
                                                      names.get(spell, "?").replace("\n", " ")))
        f.write("}\n")
    counts = {PROFESSIONS[p]: sum(1 for v in recipes.values() if v[0] == p) for p in used}
    print("wrote", out, len(recipes), "recipes", counts)
    if not learn:
        print("note: no WhatsTraining folder given, orange levels fall back to the DB2 minimum", file=sys.stderr)


if __name__ == "__main__":
    main()

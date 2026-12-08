--[[
  Tradesman 1.2.1  —  for WoW: Forever
  Knows which of your items still level your professions.

  * Bag items that are a reagent of a recipe you know and that would still give
    you a skill point get a purple border (Blacksmithing, Mining, Tailoring ...)
    or a blue one (Cooking, Fishing, First Aid).
  * Item tooltips list every profession and recipe that uses the item, with the
    level the recipe is learned at; lines that would give you a point are
    purple / blue.

  Where the data comes from
  -------------------------
  Data\Recipes.lua is generated from the Forever client's own tables (see
  tools/gen_recipes.py): reagents, and the yellow and grey skill levels of every
  recipe. Your skill comes from the game (GetProfessions), and what you know from
  IsPlayerSpell plus a scan of the profession window whenever you open it. While
  a window is open its own colours win over the computed ones.

  Everything a character learns is saved per character in TradesmanDB.chars
  (under Syndicator's key, e.g. "Name Surname-PvE"). Items that only one of your
  alts would level get a gold border, and tooltips list those alts.
]]

local ADDON, T = ...
Tradesman = T -- for /dump and other addons

T.VERSION = "1.2.1"
T.PURPLE = { 0.70, 0.30, 1.00 } -- primary professions
T.BLUE   = { 0.20, 0.60, 1.00 } -- Cooking, Fishing, First Aid
T.GOLD   = { 1.00, 0.76, 0.10 } -- one of your alts would get a point

-- skillLine -> English name (fallback) and icon
T.PROFESSIONS = {
	[164] = { "Blacksmithing",  "Interface\\Icons\\Trade_BlackSmithing" },
	[165] = { "Leatherworking", "Interface\\Icons\\Trade_LeatherWorking" },
	[171] = { "Alchemy",        "Interface\\Icons\\Trade_Alchemy" },
	[197] = { "Tailoring",      "Interface\\Icons\\Trade_Tailoring" },
	[202] = { "Engineering",    "Interface\\Icons\\Trade_Engineering" },
	[333] = { "Enchanting",     "Interface\\Icons\\Trade_Engraving" },
	[186] = { "Mining",         "Interface\\Icons\\Trade_Mining" },
	[182] = { "Herbalism",      "Interface\\Icons\\Trade_Herbalism" },
	[393] = { "Skinning",       "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
	[755] = { "Jewelcrafting",  "Interface\\Icons\\INV_Misc_Gem_01" },
	[185] = { "Cooking",        "Interface\\Icons\\INV_Misc_Food_15" },
	[356] = { "Fishing",        "Interface\\Icons\\Trade_Fishing" },
	[129] = { "First Aid",      "Interface\\Icons\\Spell_Holy_SealOfSacrifice" },
}
-- Professions every character can have next to their two main ones: blue, not purple.
T.SECONDARY = { [185] = true, [356] = true, [129] = true }

-- A spell of each profession, whose (localized) name matches the skill's name in the
-- skills list, for clients where GetProfessions does not report every profession.
local NAME_SPELLS = {
	[129] = 3273, [186] = 2575, [185] = 2550, [393] = 8613, [182] = 9134, [164] = 2018,
	[356] = 7620, [171] = 2259, [165] = 2108, [197] = 3908, [333] = 7411, [202] = 4036, [755] = 25229,
}

local DEFAULTS = {
	borders   = true,  -- coloured borders in the bags
	tooltip   = true,  -- profession lines in item tooltips
	lines     = 5,     -- recipes shown per profession before "and N more" (Shift shows all)
	learnable = false, -- also count recipes you could learn right now but haven't
	other     = true,  -- tooltip: also list professions you don't have
	alts      = true,  -- tooltip: list alts that would get a point
	altBorders = true, -- gold border when only an alt would get a point
	altsAll   = false, -- count every character, not just ones you can mail to
	privacy   = false, -- hide character names (screenshots, streaming)
}

local DIFF = { OPTIMAL = 0, MEDIUM = 1, EASY = 2, TRIVIAL = 3 }
T.DIFF = DIFF

local RECIPES = T.RECIPES
T.reagentOf, T.madeBy = {}, {}
T.skills = {}         -- skillLine -> { rank, max } for the current character
local db, char        -- TradesmanDB, TradesmanDB.chars[me]
local knownCache = {} -- spell -> bool (IsPlayerSpell), cleared when you learn something
local statusCache = {} -- character record -> itemID -> status
local altCache = {}    -- character record -> list of alts
local refreshQueued = false

function T.Print(msg)
	print("|cffb34dffTrades|r|cff3399ffman|r: " .. msg)
end

---------------------------------------------------------------------------
-- Recipe index
---------------------------------------------------------------------------
local function AddTo(index, itemID, spell)
	local list = index[itemID]
	if not list then
		list = {}
		index[itemID] = list
	end
	for i = 1, #list do
		if list[i] == spell then return end
	end
	list[#list + 1] = spell
end

local function IndexRecipe(spell, r)
	if r[5] and r[5] > 0 then AddTo(T.madeBy, r[5], spell) end
	for i = 6, #r, 2 do
		AddTo(T.reagentOf, r[i], spell)
	end
end

local function BuildIndex()
	-- Recipes the profession window showed us that the generated data doesn't have
	-- (a newer patch than the data): thresholds unknown, so their colour comes from the scan.
	for spell, r in pairs(db.extra) do
		if not RECIPES[spell] then RECIPES[spell] = r end
	end
	for spell, r in pairs(RECIPES) do
		IndexRecipe(spell, r)
	end
end

---------------------------------------------------------------------------
-- The character's professions
---------------------------------------------------------------------------
function T.ProfessionName(line)
	local name = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName and C_TradeSkillUI.GetTradeSkillDisplayName(line)
	if name and name ~= "" then return name end
	return T.PROFESSIONS[line] and T.PROFESSIONS[line][1] or ("Skill " .. line)
end

function T.ProfessionIcon(line)
	local icon = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillTexture and C_TradeSkillUI.GetTradeSkillTexture(line)
	return icon or (T.PROFESSIONS[line] and T.PROFESSIONS[line][2])
end

local function SpellName(spell)
	if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spell) end
	return GetSpellInfo and (GetSpellInfo(spell))
end
T.SpellName = SpellName

local function ReadProfessions()
	local found = {}
	if GetProfessions and GetProfessionInfo then
		local list = { GetProfessions() }
		for i = 1, 6 do
			local index = list[i]
			if index then
				local _, _, rank, maxRank, _, _, line = GetProfessionInfo(index)
				if line and T.PROFESSIONS[line] then
					found[line] = { rank = rank or 0, max = maxRank or 0 }
				end
			end
		end
	end
	-- The skills list, for anything GetProfessions left out (First Aid on some clients).
	if GetNumSkillLines and GetSkillLineInfo then
		local byName = {}
		for line, spell in pairs(NAME_SPELLS) do
			local name = SpellName(spell)
			if name then byName[name] = line end
			byName[T.ProfessionName(line)] = line
		end
		for i = 1, GetNumSkillLines() do
			local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
			local line = name and not isHeader and byName[name]
			if line and not found[line] then
				found[line] = { rank = rank or 0, max = maxRank or 0 }
			end
		end
	end

	local changed = false
	for line, s in pairs(found) do
		local old = T.skills[line]
		if not old or old.rank ~= s.rank or old.max ~= s.max then changed = true end
	end
	for line in pairs(T.skills) do
		if not found[line] then changed = true end
	end
	if changed then
		T.skills = found
		char.professions = found
	end
	return changed
end
T.ReadProfessions = ReadProfessions

---------------------------------------------------------------------------
-- Knowledge and skill-up colours, for any character
-- A character record is TradesmanDB.chars[key]: { name, realm, faction, class,
-- professions = { [skillLine] = { rank, max } }, known = { [spell] = true },
-- scan = { [spell] = { diff, rank } } }. For the character you're logged in on,
-- skills and knowledge are live; for alts they're what was saved last time.
---------------------------------------------------------------------------
local function SkillsOf(c)
	if c == char then return T.skills end
	return c.professions or {}
end
T.SkillsOf = SkillsOf

function T.KnowsFor(c, spell)
	if c ~= char then return c.known ~= nil and c.known[spell] == true end
	if char.known[spell] then return true end
	local known = knownCache[spell]
	if known == nil then
		known = IsPlayerSpell and IsPlayerSpell(spell) or false
		knownCache[spell] = known
		if known then char.known[spell] = true end
	end
	return known
end

-- Classic rules: orange below the yellow level, yellow until halfway to grey,
-- then green, grey (no point) from the grey level on.
local function Computed(r, rank)
	local yellow, grey = r[3], r[4]
	if grey <= 0 then return nil end
	if rank >= grey then return DIFF.TRIVIAL end
	if rank >= math.floor((yellow + grey) / 2) then return DIFF.EASY end
	if rank >= yellow then return DIFF.MEDIUM end
	return DIFF.OPTIMAL
end

-- Skill-up colour of a recipe for a character, nil if it's not their profession
-- (or nothing is known about it).
function T.DifficultyFor(c, spell)
	local r = RECIPES[spell]
	local s = r and SkillsOf(c)[r[1]]
	if not s then return nil end
	local scan = c.scan and c.scan[spell]
	if scan and scan.rank == s.rank then return scan.diff end -- the game told us at this very skill
	return Computed(r, s.rank) or (scan and scan.diff)
end

function T.AtCapFor(c, line)
	local s = SkillsOf(c)[line]
	return s ~= nil and s.max ~= nil and s.max > 0 and s.rank >= s.max
end

-- Would crafting this recipe give the character a skill point?
function T.GivesPointFor(c, spell)
	local r = RECIPES[spell]
	local s = r and SkillsOf(c)[r[1]]
	if not s or T.AtCapFor(c, r[1]) then return false end
	if T.KnowsFor(c, spell) or (db.learnable and s.rank >= r[2]) then
		local diff = T.DifficultyFor(c, spell)
		return diff ~= nil and diff ~= DIFF.TRIVIAL
	end
	return false
end

-- "primary", "secondary" or nil: the border an item gets for that character.
function T.ItemStatusFor(c, itemID)
	if not (c and itemID) then return nil end
	local cache = statusCache[c]
	if not cache then
		cache = {}
		statusCache[c] = cache
	end
	local status = cache[itemID]
	if status == nil then
		status = false
		local spells = T.reagentOf[itemID]
		if spells then
			for i = 1, #spells do
				local spell = spells[i]
				if T.GivesPointFor(c, spell) then
					if T.SECONDARY[RECIPES[spell][1]] then
						status = "secondary"
					else
						status = "primary"
						break
					end
				end
			end
		end
		cache[itemID] = status
	end
	return status or nil
end

-- The current character (wrappers kept short for the tooltip and bag code).
function T.IsKnown(spell) return T.KnowsFor(char, spell) end
function T.Difficulty(spell) return T.DifficultyFor(char, spell) end
function T.AtCap(line) return T.AtCapFor(char, line) end
function T.GivesPoint(spell) return T.GivesPointFor(char, spell) end
function T.ItemStatus(itemID) return T.ItemStatusFor(char, itemID) end

---------------------------------------------------------------------------
-- Alts
---------------------------------------------------------------------------
-- The other characters you could mail an item to from `viewer` (same realm or
-- ruleset, same faction; everyone with /tradesman alts all), that have a profession.
function T.AltsOf(viewer)
	viewer = viewer or char
	local list = altCache[viewer]
	if list then return list end
	list = {}
	for _, c in pairs(db.chars) do
		if c ~= viewer and next(SkillsOf(c)) ~= nil
			and (db.altsAll or (c.realm == viewer.realm and c.faction == viewer.faction)) then
			list[#list + 1] = c
		end
	end
	table.sort(list, function(a, b) return (a.name or "") < (b.name or "") end)
	altCache[viewer] = list
	return list
end

-- "alt" if one of the viewer's alts would get a point from the item, else nil.
function T.AltStatus(viewer, itemID)
	if not (db.altBorders and itemID and T.reagentOf[itemID]) then return nil end
	for _, c in ipairs(T.AltsOf(viewer)) do
		if T.ItemStatusFor(c, itemID) then return "alt" end
	end
	return nil
end

-- The border an item gets in the bags of `viewer` (default: you).
function T.BorderFor(viewer, itemID)
	viewer = viewer or char
	return T.ItemStatusFor(viewer, itemID) or T.AltStatus(viewer, itemID)
end

function T.CharByKey(key)
	return key and db.chars[key] or nil
end

---------------------------------------------------------------------------
-- Refresh: something about the character changed, redraw what depends on it.
---------------------------------------------------------------------------
T.refreshers = {}

function T.Invalidate(knowledge)
	wipe(statusCache)
	wipe(altCache)
	if knowledge then wipe(knownCache) end
	if refreshQueued then return end
	refreshQueued = true
	C_Timer.After(0.2, function()
		refreshQueued = false
		for _, fn in ipairs(T.refreshers) do pcall(fn) end
	end)
end

---------------------------------------------------------------------------
-- Profession window scan
---------------------------------------------------------------------------
local function IsOwnWindow()
	for _, name in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting" }) do
		local check = C_TradeSkillUI and C_TradeSkillUI[name]
		if check and check() then return false end
	end
	return true
end

local function ReadSchematic(spell, line)
	local schematic = C_TradeSkillUI.GetRecipeSchematic and C_TradeSkillUI.GetRecipeSchematic(spell, false)
	if not schematic then return nil end
	local r = { line, 1, -1, -1, schematic.outputItemID or 0 }
	local basic = Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
	for _, slot in ipairs(schematic.reagentSlotSchematics or {}) do
		local first = slot.reagents and slot.reagents[1]
		if first and first.itemID and (basic == nil or slot.reagentType == basic) then
			r[#r + 1] = first.itemID
			r[#r + 1] = slot.quantityRequired or 1
		end
	end
	return #r > 5 and r or nil
end

local scanQueued = false
function T.ScanProfession()
	if not (C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeInfo) then return end
	if not IsOwnWindow() then return end
	local base = C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
	local line = base and base.professionID
	if not (line and T.PROFESSIONS[line]) then return end
	-- The skill sits on the child (expansion) profession where there is one, else on the base.
	local info = C_TradeSkillUI.GetChildProfessionInfo and C_TradeSkillUI.GetChildProfessionInfo()
	if not (info and info.maxSkillLevel and info.maxSkillLevel > 0) then info = base end
	local rank = info.skillLevel
	if rank and rank > 0 then
		T.skills[line] = { rank = rank, max = info.maxSkillLevel or 0 }
		char.professions = T.skills
	else
		rank = T.skills[line] and T.skills[line].rank
	end

	local learned, added = {}, false
	for _, spell in ipairs(C_TradeSkillUI.GetAllRecipeIDs() or {}) do
		local info = C_TradeSkillUI.GetRecipeInfo(spell)
		if info and info.learned then
			learned[spell] = true
			-- canSkillUp is also false at the rank cap, which training fixes without a
			-- new scan, so only the colour is kept (the cap is checked on its own).
			local diff = info.relativeDifficulty
			if diff and rank then char.scan[spell] = { diff = diff, rank = rank } end
			if not RECIPES[spell] then
				local r = ReadSchematic(spell, line)
				if r then
					db.extra[spell] = r
					RECIPES[spell] = r
					IndexRecipe(spell, r)
					added = true
				end
			end
		end
	end
	if next(learned) then
		-- The window is the truth for this profession: forget recipes it doesn't list.
		for spell in pairs(char.known) do
			local r = RECIPES[spell]
			if r and r[1] == line and not learned[spell] then char.known[spell] = nil end
		end
		for spell in pairs(learned) do char.known[spell] = true end
		char.scanned[line] = time()
	end
	T.Invalidate(true)
	return added
end

local function QueueScan()
	if scanQueued then return end
	scanQueued = true
	C_Timer.After(0.5, function()
		scanQueued = false
		T.ScanProfession()
	end)
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function OnOff(v) return v and "|cff40ff40on|r" or "|cffff4040off|r" end

local function Status()
	T.Print(("v%s · data from Forever build %s · %d recipes"):format(T.VERSION, T.DATA_BUILD or "?", (function()
		local n = 0
		for _ in pairs(RECIPES) do n = n + 1 end
		return n
	end)()))
	print(("  borders %s · tooltips %s (%d lines, other professions %s) · count learnable recipes %s")
		:format(OnOff(db.borders), OnOff(db.tooltip), db.lines, OnOff(db.other), OnOff(db.learnable)))
	local any = false
	for line, s in pairs(T.skills) do
		any = true
		local known = 0
		for spell in pairs(char.known) do
			if RECIPES[spell] and RECIPES[spell][1] == line then known = known + 1 end
		end
		local color = T.SECONDARY[line] and "|cff3399ff" or "|cffb34dff"
		print(("  %s%s|r %d/%d · %d recipes known%s%s"):format(color, T.ProfessionName(line), s.rank, s.max, known,
			char.scanned[line] and "" or " |cff999999(open its window once so Tradesman can read it)|r",
			T.AtCap(line) and " |cffffd100· at cap, visit a trainer|r" or ""))
	end
	if not any then print("  no professions found on this character") end
	print(("  alts: %d counted · tooltip %s · gold borders %s · /tradesman alts for the list")
		:format(#T.AltsOf(char), OnOff(db.alts), OnOff(db.altBorders)))
	if T.BaganatorStatus then print("  " .. T.BaganatorStatus()) end
end

local function Help()
	T.Print("commands:")
	print("  /tradesman borders  — toggle the bag borders")
	print("  /tradesman tooltip  — toggle the tooltip lines")
	print("  /tradesman lines <1-30>  — recipes per profession in tooltips (now " .. db.lines .. "; hold Shift for all)")
	print("  /tradesman other  — toggle listing professions you don't have")
	print("  /tradesman learnable  — also mark items for recipes you could learn now but haven't")
	print("  /tradesman item <link or id>  — explain why an item is (not) marked")
	print("  /tradesman alts  — list your characters and their professions")
	print("  /tradesman alts tooltip  — toggle the alt lines in tooltips")
	print("  /tradesman alts borders  — toggle gold borders for items only an alt can use")
	print("  /tradesman alts all  — count every character, not just ones you can mail to")
	print("  /tradesman forget <name>  — remove a deleted character")
	print("  /tradesman privacy  — hide character names (bag titles, tooltips) for screenshots")
	print("  /tradesman status")
end

local function Ago(t)
	if not t then return "never" end
	local d = time() - t
	if d < 3600 then return "just now" end
	if d < 86400 then return math.floor(d / 3600) .. "h ago" end
	return math.floor(d / 86400) .. "d ago"
end

local function ClassName(c)
	local color = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
	local name = T.DisplayName and T.DisplayName(c) or c.name or "?"
	return color and color.colorStr and ("|c" .. color.colorStr .. name .. "|r") or name
end
T.ClassName = ClassName

local function ListAlts()
	T.Print(("characters (%s):"):format(db.altsAll and "all" or "ones you can mail to are counted"))
	local keys = {}
	for key in pairs(db.chars) do keys[#keys + 1] = key end
	table.sort(keys)
	local counted = {}
	for _, c in ipairs(T.AltsOf(char)) do counted[c] = true end
	for _, key in ipairs(keys) do
		local c = db.chars[key]
		local parts = {}
		for line, sk in pairs(SkillsOf(c)) do
			local color = T.SECONDARY[line] and "|cff3399ff" or "|cffb34dff"
			parts[#parts + 1] = ("%s%s|r %d/%d"):format(color, T.ProfessionName(line), sk.rank, sk.max)
		end
		table.sort(parts)
		local tag = c == char and " |cff40ff40(you)|r" or (counted[c] and "" or " |cff808080(not counted)|r")
		print(("  %s (%s)%s · seen %s"):format(ClassName(c), key:match("%-([^%-]+)$") or "?", tag, Ago(c.updated)))
		print("     " .. (#parts > 0 and table.concat(parts, ", ") or "|cff808080no professions|r"))
	end
end

local function Forget(arg)
	arg = strlower(strtrim(arg or ""))
	if arg == "" then return T.Print("usage: /tradesman forget <name>") end
	local matches = {}
	for key, c in pairs(db.chars) do
		if strlower(key) == arg or strlower(c.name or "") == arg then matches[#matches + 1] = key end
	end
	if #matches == 0 then return T.Print("no character called '" .. arg .. "' (see /tradesman alts)") end
	if #matches > 1 then return T.Print("more than one match, use the full name-ruleset: " .. table.concat(matches, ", ")) end
	if db.chars[matches[1]] == char then return T.Print("that's you, log in on another character to forget this one.") end
	db.chars[matches[1]] = nil
	T.Print("forgot " .. matches[1])
	T.Invalidate()
end

local function Explain(arg)
	local itemID = tonumber(arg) or (arg and C_Item.GetItemInfoInstant(arg))
	if not itemID then return T.Print("usage: /tradesman item <shift-click an item, or its id>") end
	local spells = T.reagentOf[itemID]
	T.Print(("item %d: %s"):format(itemID, tostring(T.ItemStatus(itemID) or "no border")))
	if not spells then return print("  not a reagent of any recipe Tradesman knows") end
	for _, c in ipairs(T.AltsOf(char)) do
		local st = T.ItemStatusFor(c, itemID)
		if st then print(("  alt %s: %s"):format(ClassName(c), st)) end
	end
	for _, spell in ipairs(spells) do
		local r = RECIPES[spell]
		if T.skills[r[1]] then
			print(("  %s: %s [%d/%d/%d] known %s, colour %s, point %s"):format(T.ProfessionName(r[1]), SpellName(spell) or spell,
				r[2], r[3], r[4], tostring(T.IsKnown(spell)), tostring(T.Difficulty(spell)), tostring(T.GivesPoint(spell))))
		end
	end
end

SLASH_TRADESMAN1 = "/tradesman"
SLASH_TRADESMAN2 = "/tm"
SlashCmdList.TRADESMAN = function(msg)
	if not db then return end
	local cmd, arg = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	cmd = strlower(cmd or "")
	if cmd == "borders" then
		db.borders = not db.borders
		T.Print("bag borders " .. OnOff(db.borders))
		T.Invalidate()
	elseif cmd == "tooltip" or cmd == "tooltips" then
		db.tooltip = not db.tooltip
		T.Print("tooltip lines " .. OnOff(db.tooltip))
	elseif cmd == "lines" then
		local n = tonumber(arg)
		if n then
			db.lines = math.floor(math.max(1, math.min(30, n)))
			T.Print("showing " .. db.lines .. " recipes per profession")
		else
			T.Print("usage: /tradesman lines <1-30>")
		end
	elseif cmd == "other" then
		db.other = not db.other
		T.Print("other professions in tooltips " .. OnOff(db.other))
	elseif cmd == "learnable" then
		db.learnable = not db.learnable
		T.Print("count recipes you could learn now " .. OnOff(db.learnable))
		T.Invalidate()
	elseif cmd == "item" then
		Explain(arg)
	elseif cmd == "alts" or cmd == "alt" then
		local sub = strlower(arg or "")
		if sub == "tooltip" or sub == "tooltips" then
			db.alts = not db.alts
			T.Print("alts in tooltips " .. OnOff(db.alts))
		elseif sub == "borders" or sub == "border" then
			db.altBorders = not db.altBorders
			T.Print("gold alt borders " .. OnOff(db.altBorders))
			T.Invalidate()
		elseif sub == "all" then
			db.altsAll = not db.altsAll
			T.Print(db.altsAll and "counting every character" or "counting only characters you can mail to (same ruleset and faction)")
			T.Invalidate()
		else
			ListAlts()
		end
	elseif cmd == "forget" then
		Forget(arg)
	elseif cmd == "privacy" then
		if not T.SetPrivacy then
			return T.Print("privacy mode is a new file: exit and restart the game once (/reload isn't enough).")
		end
		T.SetPrivacy(not db.privacy)
		T.Print("privacy mode " .. OnOff(db.privacy) .. (db.privacy and " — character names hidden in bag titles and tooltips" or ""))
	elseif cmd == "status" then
		Status()
	else
		Help()
	end
end

---------------------------------------------------------------------------
-- Who am I: the same key Syndicator (and so Baganator) uses, e.g. "Name Surname-PvE"
-- on Forever (region-wide names with a surname, grouped by ruleset), "Name-Realm"
-- elsewhere. Matching it lets Baganator's alt views find the right character.
---------------------------------------------------------------------------
local function Ruleset()
	local active = C_GameRules and C_GameRules.IsGameRuleActive
	local R = Enum.GameRule
	if not (active and R) then return "PvE" end
	local function on(rule) return rule ~= nil and active(rule) end
	if on(R.PvPRuleset) and on(R.RPRuleset) then return "RPPvP" end
	if on(R.PvPRuleset) then return "PvP" end
	if on(R.RPRuleset) then return "RP" end
	if on(R.HardcoreRuleset) then return "HC" end
	return "PvE"
end

local function Identity()
	local name, realm
	if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() then
		local first, surname = UnitName("player")
		local sep = Constants and Constants.CharacterNameSeparatorConsts
			and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR or " "
		name = (surname and surname ~= "") and (first .. sep .. surname) or first
		realm = Ruleset()
	else
		local realmName
		name, realmName = UnitFullName("player")
		realm = realmName or GetRealmName()
	end
	local key = name .. "-" .. realm
	-- what 1.0.0 used: first name only on Forever
	local first, oldRealm = UnitFullName("player")
	local oldKey = first .. "-" .. (oldRealm or GetRealmName())
	return key, name, realm, oldKey
end

-- At login: note every recipe of your professions the game says you know, so your
-- alts see this character's recipes without its profession windows being opened.
local function SweepKnown()
	if not (IsPlayerSpell and next(T.skills)) then return end
	for spell, r in pairs(RECIPES) do
		if T.skills[r[1]] then
			if IsPlayerSpell(spell) then char.known[spell] = true end
		elseif char.known[spell] then
			char.known[spell] = nil -- profession dropped
		end
	end
end

---------------------------------------------------------------------------
-- Boot
---------------------------------------------------------------------------
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" then
		if arg1 ~= ADDON then return end
		TradesmanDB = TradesmanDB or {}
		db = TradesmanDB
		for k, v in pairs(DEFAULTS) do
			if db[k] == nil then db[k] = v end
		end
		db.chars = db.chars or {}
		db.extra = db.extra or {}
		if db.extraBuild ~= T.DATA_BUILD then -- new data covers what the old scans filled in
			wipe(db.extra)
			db.extraBuild = T.DATA_BUILD
		end
		T.db = db
		BuildIndex()
	elseif event == "PLAYER_LOGIN" then
		local key, name, realm, oldKey = Identity()
		if oldKey ~= key and db.chars[oldKey] and not db.chars[key] then
			db.chars[key] = db.chars[oldKey]
		end
		if oldKey ~= key then db.chars[oldKey] = nil end
		db.chars[key] = db.chars[key] or {}
		char = db.chars[key]
		T.key = key
		char.name, char.realm = name, realm
		char.class = select(2, UnitClass("player"))
		char.faction = UnitFactionGroup("player")
		char.known = char.known or {}
		char.scan = char.scan or {}
		char.scanned = char.scanned or {}
		char.updated = time()
		T.char = char
		ReadProfessions()
		if T.OnLogin then T.OnLogin() end

		self:RegisterEvent("SKILL_LINES_CHANGED")
		self:RegisterEvent("LEARNED_SPELL_IN_TAB")
		self:RegisterEvent("NEW_RECIPE_LEARNED")
		self:RegisterEvent("TRADE_SKILL_SHOW")
		self:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
		self:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
		-- Skills can still be settling at login.
		C_Timer.After(3, function()
			ReadProfessions()
			SweepKnown()
			T.Invalidate(true)
		end)
	elseif event == "SKILL_LINES_CHANGED" then
		if ReadProfessions() then T.Invalidate() end
	elseif event == "LEARNED_SPELL_IN_TAB" or event == "NEW_RECIPE_LEARNED" then
		if event == "NEW_RECIPE_LEARNED" and arg1 then char.known[arg1] = true end
		ReadProfessions()
		T.Invalidate(true)
	elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
		QueueScan()
	end
end)

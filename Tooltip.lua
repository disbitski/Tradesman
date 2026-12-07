-- Tooltip lines: every profession and recipe an item is used in, with the level the
-- recipe is learned at. Lines that would give this character a skill point are purple
-- (blue for Cooking, Fishing, First Aid); the level is coloured like the profession
-- window colours it.
local _, T = ...

local DIFF = T.DIFF
local DIFF_COLOR = {
	[DIFF.OPTIMAL] = "|cffff8040",
	[DIFF.MEDIUM]  = "|cffffff00",
	[DIFF.EASY]    = "|cff40c040",
	[DIFF.TRIVIAL] = "|cff808080",
}
local GREY, DIM, GOLD = "|cff808080", "|cffb0b0b0", "|cffffd100"

local function Hex(c)
	return ("|cff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255)
end
local PURPLE, BLUE = Hex(T.PURPLE), Hex(T.BLUE)

local AddAlts
local function PointColor(line)
	return T.SECONDARY[line] and BLUE or PURPLE
end

-- Order of the profession groups: yours (main ones first), then the rest by name.
local function GroupOrder(a, b)
	local ha, hb = T.skills[a] ~= nil, T.skills[b] ~= nil
	if ha ~= hb then return ha end
	local sa, sb = T.SECONDARY[a] or false, T.SECONDARY[b] or false
	if sa ~= sb then return not sa end
	return T.ProfessionName(a) < T.ProfessionName(b)
end

-- Within a profession: recipes that give you a point first (best colour first), then
-- recipes you know, then by level.
local function RecipeRank(spell)
	if T.GivesPoint(spell) then return 0 + (T.Difficulty(spell) or 0) end
	if T.IsKnown(spell) then return 10 end
	return 20
end

local function AddGroup(tooltip, line, spells, showAll)
	local recipes = T.RECIPES
	local mine = T.skills[line]
	local ranks = {}
	for _, spell in ipairs(spells) do ranks[spell] = RecipeRank(spell) end
	table.sort(spells, function(a, b)
		if ranks[a] ~= ranks[b] then return ranks[a] < ranks[b] end
		if recipes[a][2] ~= recipes[b][2] then return recipes[a][2] < recipes[b][2] end
		return a < b
	end)

	local icon = T.ProfessionIcon(line)
	local title = (icon and ("|T" .. icon .. ":0|t ") or "") .. T.ProfessionName(line)
	local right = ""
	if mine then
		right = ("%d/%d"):format(mine.rank, mine.max)
		if T.AtCap(line) then right = right .. " " .. GOLD .. "(cap)|r" end
	end
	tooltip:AddDoubleLine((mine and GOLD or DIM) .. title .. "|r", DIM .. right .. "|r")

	local limit = showAll and #spells or T.db.lines
	for i = 1, math.min(limit, #spells) do
		local spell = spells[i]
		local r = recipes[spell]
		local name = T.SpellName(spell) or ("Recipe " .. spell)
		local left, level
		if mine then
			local diff = T.Difficulty(spell)
			level = (diff and DIFF_COLOR[diff] or DIM) .. r[2] .. "|r"
			if T.GivesPoint(spell) then
				left = PointColor(line) .. name .. "|r"
				if not T.IsKnown(spell) then left = left .. GREY .. " (learnable)|r" end
			elseif T.IsKnown(spell) then
				left = GREY .. name .. "|r"
			else
				left = DIM .. name .. "|r" .. GREY .. " (not learned)|r"
			end
		else
			left = DIM .. name .. "|r"
			level = DIM .. r[2] .. "|r"
		end
		tooltip:AddDoubleLine("   " .. left, level)
	end
	if #spells > limit then
		tooltip:AddLine("   " .. GREY .. ("... and %d more (hold Shift)"):format(#spells - limit) .. "|r")
	end
end

-- Your alts that would get a point from the item: one line per alt and profession,
-- with the recipes listed under it while Shift is held.
local ALT = Hex(T.GOLD)
AddAlts = function(tooltip, uses, showAll, added)
	local any = false
	for _, c in ipairs(T.AltsOf()) do
		local byLine, order = {}, {}
		for _, spell in ipairs(uses) do
			if T.GivesPointFor(c, spell) then
				local line = T.RECIPES[spell][1]
				if not byLine[line] then
					byLine[line] = {}
					order[#order + 1] = line
				end
				table.insert(byLine[line], spell)
			end
		end
		table.sort(order, function(a, b)
			local sa, sb = T.SECONDARY[a] or false, T.SECONDARY[b] or false
			if sa ~= sb then return not sa end
			return T.ProfessionName(a) < T.ProfessionName(b)
		end)
		for i, line in ipairs(order) do
			if not any then
				if not added then tooltip:AddLine(" ") end
				tooltip:AddLine(ALT .. "Your alts would get a point|r")
				any = true
			end
			local sk = T.SkillsOf(c)[line]
			local spells = byLine[line]
			tooltip:AddDoubleLine("   " .. (i == 1 and T.ClassName(c) or ""),
				PointColor(line) .. ("%s %d/%d"):format(T.ProfessionName(line), sk.rank, sk.max) .. "|r"
				.. GREY .. (" · %d"):format(#spells) .. "|r")
			if showAll then
				table.sort(spells, function(a, b) return T.RECIPES[a][2] < T.RECIPES[b][2] end)
				for _, spell in ipairs(spells) do
					local diff = T.DifficultyFor(c, spell)
					tooltip:AddDoubleLine("      " .. DIM .. (T.SpellName(spell) or spell) .. "|r",
						(diff and DIFF_COLOR[diff] or DIM) .. T.RECIPES[spell][2] .. "|r")
				end
			end
		end
	end
	if any and not showAll then
		tooltip:AddLine("   " .. GREY .. "hold Shift for their recipes|r")
	end
	return any
end

function T.AddTooltipLines(tooltip, itemID)
	local uses, made = T.reagentOf[itemID], T.madeBy[itemID]
	if not uses and not made then return end
	local showAll = IsShiftKeyDown()
	local added = false

	if uses then
		local groups, order = {}, {}
		for _, spell in ipairs(uses) do
			local line = T.RECIPES[spell][1]
			if T.skills[line] or T.db.other then
				if not groups[line] then
					groups[line] = {}
					order[#order + 1] = line
				end
				table.insert(groups[line], spell)
			end
		end
		table.sort(order, GroupOrder)
		for _, line in ipairs(order) do
			if not added then
				tooltip:AddLine(" ")
				added = true
			end
			AddGroup(tooltip, line, groups[line], showAll)
		end
	end

	if made then
		for _, spell in ipairs(made) do
			local r = T.RECIPES[spell]
			if T.skills[r[1]] or T.db.other then
				if not added then
					tooltip:AddLine(" ")
					added = true
				end
				local color = T.GivesPoint(spell) and PointColor(r[1]) or DIM
				local diff = T.skills[r[1]] and T.Difficulty(spell)
				tooltip:AddDoubleLine(color .. "Made by " .. T.ProfessionName(r[1]) .. "|r",
					(diff and DIFF_COLOR[diff] or DIM) .. r[2] .. "|r")
			end
		end
	end
	if uses and T.db.alts then
		added = AddAlts(tooltip, uses, showAll, added) or added
	end
	if added then tooltip:Show() end
end

local function ItemIDFromTooltip(tooltip, data)
	if data and data.id then return data.id end
	local _, link = tooltip:GetItem()
	return link and C_Item.GetItemInfoInstant(link)
end

local function OnItemTooltip(tooltip, data)
	if not (T.db and T.db.tooltip and T.char) then return end
	if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
	local itemID = ItemIDFromTooltip(tooltip, data)
	if itemID then T.AddTooltipLines(tooltip, itemID) end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, OnItemTooltip)
else
	GameTooltip:HookScript("OnTooltipSetItem", function(tooltip) OnItemTooltip(tooltip) end)
	ItemRefTooltip:HookScript("OnTooltipSetItem", function(tooltip) OnItemTooltip(tooltip) end)
end

-- Pressing or releasing Shift re-draws the tooltip so the full list shows.
local mod = CreateFrame("Frame")
mod:RegisterEvent("MODIFIER_STATE_CHANGED")
mod:SetScript("OnEvent", function(_, _, key)
	if not (key == "LSHIFT" or key == "RSHIFT") or not GameTooltip:IsShown() then return end
	local owner = GameTooltip:GetOwner()
	if owner and owner.UpdateTooltip then
		pcall(owner.UpdateTooltip, owner)
	elseif owner and owner:GetScript("OnEnter") then
		pcall(owner:GetScript("OnEnter"), owner)
	end
end)

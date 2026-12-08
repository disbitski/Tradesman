-- Privacy mode (/tradesman privacy): hides your character names for screenshots
-- and streaming. While it's on:
--   * Baganator's bag and bank titles ("Name's Bags") read just "Bags" / "Bank".
--   * Character names in item tooltips (Syndicator's inventory lines, Tradesman's
--     alt lines) are replaced by the character's class, e.g. "Paladin".
-- Baganator's own files are left alone: the titles are rewritten as Baganator
-- sets them, so a Baganator update doesn't undo this.
local _, T = ...

local names        -- { { name, replacement }, ... } longest name first
local titled = {}  -- frame -> { raw = title as Baganator set it, tag = "backpack" | "bank" }

local function ClassLabel(classToken)
	local label = classToken and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[classToken]
	local color = classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
	label = label or "Hero"
	return label, color
end

local function Names()
	if names then return names end
	local seen = {}
	names = {}
	local function add(name, classToken)
		if type(name) ~= "string" or #name < 2 or seen[name] then return end
		seen[name] = true
		names[#names + 1] = { name, (ClassLabel(classToken)) }
	end
	for _, c in pairs(T.db.chars) do add(c.name, c.class) end
	if Syndicator and Syndicator.API and Syndicator.API.GetAllCharacters then
		for _, key in ipairs(Syndicator.API.GetAllCharacters() or {}) do
			local data = Syndicator.API.GetByCharacterFullName(key)
			local d = data and data.details
			if d then add(d.character, d.className) end
		end
	end
	table.sort(names, function(a, b) return #a[1] > #b[1] end)
	return names
end

local function Escape(s)
	return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- The text with every known character name replaced by that character's class.
function T.MaskNames(text)
	if not (T.db and T.db.privacy) or type(text) ~= "string" then return text end
	for _, entry in ipairs(Names()) do
		if text:find(entry[1], 1, true) then
			text = text:gsub(Escape(entry[1]), (entry[2]:gsub("%%", "%%%%")))
		end
	end
	return text
end

-- How a character is shown in Tradesman's own lines.
function T.DisplayName(c)
	if T.db and T.db.privacy then return (ClassLabel(c.class)) end
	return c.name or "?"
end

---------------------------------------------------------------------------
-- Baganator window titles
---------------------------------------------------------------------------
local function HasName(text)
	for _, entry in ipairs(Names()) do
		if text:find(entry[1], 1, true) then return true end
	end
	return false
end

local function TitleFontString(frame)
	if frame.GetTitleText then return frame:GetTitleText() end
	return frame.TitleContainer and frame.TitleContainer.TitleText or frame.TitleText
end

-- "Name Surname's Bags" -> "Bags": the name, and the words tying it to the rest,
-- are cut out of Baganator's own (localized) title.
local function StripName(text)
	for _, entry in ipairs(Names()) do
		if text:find(entry[1], 1, true) then
			text = text:gsub(Escape(entry[1]), "")
		end
	end
	text = strtrim(text)
	text = text:gsub("^'s%s+", "")       -- "'s Bags"
	text = text:gsub("%s+de$", "")       -- "Sacs de"
	text = text:gsub("^%-%s*", ""):gsub("%s*%-$", "") -- "- сумки"
	text = strtrim(text)
	if text == "" then return nil end
	return text:sub(1, 1):upper() .. text:sub(2)
end

local function ApplyTitle(frame)
	local info = titled[frame]
	local fs = info and info.raw and TitleFontString(frame)
	if not fs then return end
	local text = info.raw
	if T.db.privacy and HasName(text) then
		text = StripName(text) or (info.tag == "bank" and (BANK or "Bank") or "Bags")
	end
	fs:SetText(text)
end

local function WatchFrame(details)
	local frame, tags = details and details.region, details and details.tags
	if not (frame and details.regionType == "ButtonFrame" and type(tags) == "table" and frame.SetTitle) then return end
	local tag = (tContains(tags, "bank") and "bank") or (tContains(tags, "backpack") and "backpack") or nil
	if not tag or titled[frame] then return end
	local fs = TitleFontString(frame)
	titled[frame] = { raw = fs and fs:GetText(), tag = tag }
	hooksecurefunc(frame, "SetTitle", function(self, text)
		titled[self].raw = text
		if T.db.privacy then ApplyTitle(self) end
	end)
	if T.db.privacy then ApplyTitle(frame) end
end

local function SetupBaganator()
	local skins = Baganator and Baganator.API and Baganator.API.Skins
	if not (skins and skins.GetAllFrames and skins.RegisterListener) then return end
	for _, details in ipairs(skins.GetAllFrames() or {}) do WatchFrame(details) end
	skins.RegisterListener(WatchFrame)
end

---------------------------------------------------------------------------
-- Tooltip lines other addons add (Syndicator's inventory list). This post-call is
-- registered at login, after theirs, so it sees their lines.
---------------------------------------------------------------------------
local function MaskTooltip(tooltip)
	if not (T.db and T.db.privacy) or tooltip:IsForbidden() then return end
	local name = tooltip:GetName()
	if not name then return end
	for i = 1, tooltip:NumLines() do
		for _, side in ipairs({ "TextLeft", "TextRight" }) do
			local fs = _G[name .. side .. i]
			local text = fs and fs:GetText()
			if text then
				local masked = T.MaskNames(text)
				if masked ~= text then fs:SetText(masked) end
			end
		end
	end
end

function T.SetPrivacy(on)
	T.db.privacy = on
	names = nil
	for frame in pairs(titled) do ApplyTitle(frame) end
end

local boot = CreateFrame("Frame")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function()
	SetupBaganator()
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
		C_Timer.After(0, function()
			TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, MaskTooltip)
		end)
	else
		GameTooltip:HookScript("OnTooltipSetItem", MaskTooltip)
	end
end)

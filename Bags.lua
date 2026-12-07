-- Coloured borders around bag items that would level one of your professions.
-- Works with Baganator (through its item-widget API) and with Blizzard's own bags.
local _, T = ...

local THICK = 2

---------------------------------------------------------------------------
-- A border: four solid edges plus a soft inner glow, drawn above the icon and
-- above the game's own quality border.
---------------------------------------------------------------------------
local function NewBorder(parent, target)
	local b = { edges = {} }
	for i = 1, 4 do
		local t = parent:CreateTexture(nil, "OVERLAY", nil, 7)
		t:SetColorTexture(1, 1, 1, 1)
		t:Hide()
		b.edges[i] = t
	end
	local top, bottom, left, right = unpack(b.edges)
	top:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
	top:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
	top:SetHeight(THICK)
	bottom:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
	bottom:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
	bottom:SetHeight(THICK)
	left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
	left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT")
	left:SetWidth(THICK)
	right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
	right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
	right:SetWidth(THICK)

	local glow = parent:CreateTexture(nil, "OVERLAY", nil, 6)
	glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
	glow:SetBlendMode("ADD")
	glow:SetPoint("CENTER", target, "CENTER")
	glow:Hide()
	b.glow = glow
	b.target = target

	function b:Set(status)
		local c = status == "primary" and T.PURPLE or status == "secondary" and T.BLUE
			or status == "alt" and T.GOLD or nil
		if c and T.db and T.db.borders then
			for _, t in ipairs(self.edges) do
				t:SetVertexColor(c[1], c[2], c[3], 1)
				t:Show()
			end
			local w = self.target:GetWidth()
			if w and w > 0 then self.glow:SetSize(w * 1.75, w * 1.75) end
			self.glow:SetVertexColor(c[1], c[2], c[3], status == "alt" and 0.3 or 0.55)
			self.glow:Show()
		else
			for _, t in ipairs(self.edges) do t:Hide() end
			self.glow:Hide()
		end
	end
	return b
end

---------------------------------------------------------------------------
-- Baganator
-- Its item buttons are locked against hooks, so Tradesman joins in as a corner
-- widget. The widget itself is an invisible 1x1 frame that never asks for its
-- corner (onUpdate returns false, so it doesn't push other widgets aside); the
-- border hangs off it, so Baganator hides it with the widgets whenever a slot is
-- refilled or emptied, and dims it with them when a search filters the item out.
---------------------------------------------------------------------------
local BAGANATOR_ID = "tradesman_border"

-- Whose bags a Baganator button is showing: its view frame remembers the character
-- (Syndicator's "Name Surname-Ruleset" key, the same key Tradesman saves under).
-- Guild banks and anything unknown count as you.
local function ViewedCharacter(widget)
	local frame = widget:GetParent()
	for _ = 1, 12 do
		if not frame then break end
		local key = rawget(frame, "lastCharacter")
		if key then return T.CharByKey(key) end
		frame = frame:GetParent()
	end
	return nil
end

local function SetupBaganator()
	if not (Baganator and Baganator.API and Baganator.API.RegisterCornerWidget) then return false end
	local ok, err = pcall(Baganator.API.RegisterCornerWidget,
		"Tradesman: profession border", BAGANATOR_ID,
		function(widget, details)
			local status = T.char and details and details.itemID
				and T.BorderFor(ViewedCharacter(widget), details.itemID) or nil
			widget.border:Set(status)
			widget:SetShown(status ~= nil and T.db.borders)
			return false
		end,
		function(itemButton)
			local widget = CreateFrame("Frame", nil, itemButton)
			widget:SetSize(1, 1)
			widget.border = NewBorder(widget, itemButton)
			return widget
		end,
		{ corner = "top_right", priority = 1 },
		true -- fast: a table lookup, never needs to wait for item data
	)
	if not ok then
		T.Print("couldn't join Baganator: " .. tostring(err))
		return false
	end
	tinsert(T.refreshers, function() Baganator.API.RequestItemButtonsRefresh() end)

	function T.BaganatorStatus()
		local corner = Baganator.API.GetCurrentCornerForWidget and Baganator.API.GetCurrentCornerForWidget(BAGANATOR_ID)
		if corner then return "Baganator: border widget active (" .. corner:gsub("_", " ") .. " corner list)" end
		return "|cffff8040Baganator: the 'Tradesman: profession border' icon corner widget is switched off. Turn it on in Baganator's settings (Icons > Corners).|r"
	end
	return true
end

---------------------------------------------------------------------------
-- Blizzard bags
---------------------------------------------------------------------------
local blizzBorders = setmetatable({}, { __mode = "k" })

local function GetItemID(bag, slot)
	if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
	return GetContainerItemID and GetContainerItemID(bag, slot)
end

local function UpdateBlizzButton(button, bag)
	if not button then return end
	bag = bag or (button.GetBagID and button:GetBagID()) or (button:GetParent() and button:GetParent():GetID())
	local slot = button:GetID()
	local border = blizzBorders[button]
	local status = bag and slot and T.BorderFor(nil, GetItemID(bag, slot))
	if not border then
		if not status then return end
		border = NewBorder(button, button)
		blizzBorders[button] = border
	end
	border:Set(status)
end

local function UpdateBlizzFrame(frame)
	if not frame or not frame:IsShown() then return end
	if frame.EnumerateValidItems then
		for _, button in frame:EnumerateValidItems() do UpdateBlizzButton(button) end
	elseif frame.size and frame:GetName() then
		local bag = frame:GetID()
		for i = 1, frame.size do UpdateBlizzButton(_G[frame:GetName() .. "Item" .. i], bag) end
	end
end

local blizzFrames = {}

local function SetupBlizzard()
	if ContainerFrameCombinedBags then tinsert(blizzFrames, ContainerFrameCombinedBags) end
	for i = 1, (NUM_CONTAINER_FRAMES or 13) do
		local frame = _G["ContainerFrame" .. i]
		if frame then tinsert(blizzFrames, frame) end
	end
	if ContainerFrame_Update then
		hooksecurefunc("ContainerFrame_Update", UpdateBlizzFrame)
	end
	for _, frame in ipairs(blizzFrames) do
		if frame.UpdateItems then hooksecurefunc(frame, "UpdateItems", UpdateBlizzFrame) end
	end
	tinsert(T.refreshers, function()
		for _, frame in ipairs(blizzFrames) do UpdateBlizzFrame(frame) end
	end)
end

---------------------------------------------------------------------------
-- Register with Baganator right away (it is loaded first, see OptionalDeps), so the
-- widget exists before Baganator builds its first item buttons.
SetupBaganator()

function T.OnLogin()
	SetupBlizzard()
	T.Invalidate()
end

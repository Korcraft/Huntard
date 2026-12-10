-- /huntard talents: a live test of what this client says about your talents,
-- and whether the game's own spell text already includes talent bonuses
-- (e.g. a Survival talent that lengthens Freezing Trap). If the spell text
-- already says "20 sec" with the talent, Huntard's countdown picks it up with
-- no extra code; if it still says the base length, Huntard has to add the
-- talent's bonus itself.

local H = Huntard

local function isSecret(v) return _G.issecretvalue and _G.issecretvalue(v) or false end
-- Plain printable text only: one odd byte or secret value blanks the window.
local function S(v)
	if isSecret(v) then return "<secret>" end
	return (tostring(v):gsub("[^\32-\126]", "?"):gsub("|", "||"))
end

local tip
local function tipLines(setter, ...)
	if not tip then
		tip = CreateFrame("GameTooltip", "HuntardTalentScanTip", UIParent, "GameTooltipTemplate")
	end
	tip:SetOwner(WorldFrame, "ANCHOR_NONE")
	tip:ClearLines()
	local ok = pcall(tip[setter], tip, ...)
	local out = {}
	if ok then
		for i = 1, tip:NumLines() do
			local fs = _G["HuntardTalentScanTipTextLeft" .. i]
			local t = fs and fs:GetText()
			if t and not isSecret(t) and t ~= "" then out[#out + 1] = S(t) end
		end
	end
	tip:Hide()
	return out, ok
end

-- Spells Huntard counts down, plus the other traps for comparison.
local SPELLS = { "Freezing Trap", "Frost Trap", "Immolation Trap", "Explosive Trap",
	"Serpent Sting", "Scorpid Sting", "Viper Sting" }

function H.TalentDump()
	local lines = { "Huntard talent test (" .. date("%Y-%m-%d %H:%M") .. ")", "" }
	local function add(s) lines[#lines + 1] = s end

	add("== Talent APIs ==")
	add("GetNumTalentTabs=" .. tostring(_G.GetNumTalentTabs ~= nil) .. " GetTalentInfo=" .. tostring(_G.GetTalentInfo ~= nil)
		.. " C_ClassTalents=" .. tostring(_G.C_ClassTalents ~= nil) .. " C_Traits=" .. tostring(_G.C_Traits ~= nil)
		.. " C_SpecializationInfo=" .. tostring(_G.C_SpecializationInfo ~= nil))
	add("")

	local okN, numTabs = pcall(function() return GetNumTalentTabs and GetNumTalentTabs() end)
	if not okN or type(numTabs) ~= "number" or isSecret(numTabs) then
		add("Talent tabs: unreadable (" .. S(numTabs) .. ")")
		numTabs = 0
	end
	for tab = 1, numTabs do
		local okT, a, b, c, d = pcall(GetTalentTabInfo, tab)
		-- Older clients: name, icon, points; newer: id, name, desc, icon, points.
		local tabName = type(a) == "string" and a or b
		add("== Tab " .. tab .. ": " .. (okT and S(tabName) or "?") .. " (raw: " .. S(a) .. ", " .. S(b) .. ", "
			.. S(c) .. ", " .. S(d) .. ") ==")
		local okC, count = pcall(GetNumTalents, tab)
		if not okC or type(count) ~= "number" or isSecret(count) then count = 0; add("  talents unreadable") end
		for i = 1, count do
			local okI, name, _, tier, column, rank, maxRank = pcall(GetTalentInfo, tab, i)
			if okI and name then
				local taken = type(rank) == "number" and not isSecret(rank) and rank > 0
				add((taken and "* " or "  ") .. S(name) .. "  " .. S(rank) .. "/" .. S(maxRank)
					.. "  (row " .. S(tier) .. ", col " .. S(column) .. ")")
				local desc = tipLines("SetTalent", tab, i)
				for n = 2, #desc do add("      " .. desc[n]) end
			else
				add("  #" .. i .. " unreadable: " .. S(name))
			end
		end
		add("")
	end

	add("== Spell text as the game shows it now (does it include talent bonuses?) ==")
	for _, spell in ipairs(SPELLS) do
		local okS, info = pcall(function() return C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell) end)
		local id = okS and type(info) == "table" and info.spellID
		if id and not isSecret(id) then
			local okD, desc = pcall(function()
				if C_Spell.GetSpellDescription then return C_Spell.GetSpellDescription(id) end
				return _G.GetSpellDescription and _G.GetSpellDescription(id)
			end)
			add(spell .. " (id " .. S(id) .. ")")
			add("   description: " .. (okD and S(desc) or "?"))
			local tipText = tipLines("SetSpellByID", id)
			add("   tooltip: " .. table.concat(tipText, " / "))
		else
			add(spell .. ": not known")
		end
	end

	H.ShowCopyableText("Huntard talents", table.concat(lines, "\n"))
end

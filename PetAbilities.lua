-- Huntard: PetAbilities.lua
-- Hunter pets on this server never auto-learn new ability ranks (or brand
-- new abilities) as they level -- confirmed via live research against
-- ForeverChanges' own WoW Forever hunter pet guide (foreverchanges.pro/
-- hunter-pets) and corroborated by a second independent source
-- (mmonster.co's "WoW Forever Pet Abilities" guide), plus your own direct
-- in-game experience with Claw. The split is clean, not per-ability
-- special-casing:
--   - PASSIVE/DEFENSIVE abilities (Growl, Great Stamina, Natural Armor, the
--     resistances) are bought straight from any pet trainer, new Growl rank
--     every 10 pet levels (10/20/30/40/50/60).
--   - ACTIVE abilities (Claw, Bite, Swipe, Dash, and presumably the
--     equivalent active abilities on other families) can ONLY be learned by
--     taming a beast that already knows that rank, learning it yourself,
--     then teaching your own pet via Beast Training -- a trainer visit
--     alone can never grant these, confirmed by your own Claw experience.
--
-- Bear family level table (the only family sourced so far -- confirmed via
-- the same two independent sources, cross-checked against each other):
--   Claw/Bite: ranks 1-8 at pet level 1/8/16/24/32/40/48/56
--   Swipe:     ranks 1-5 at pet level 12/24/36/48/60 (Forever-specific --
--              Classic already gave this to boar/cat/hyena/tallstrider/wolf,
--              bears are a Forever addition)
--   Dash:      ranks 1-3 at pet level 30/40/50 (also a Forever addition for
--              bears specifically)
--   Growl:     new rank at pet level 10/20/30/40/50/60, via trainer
--
-- DETECTION IS SPLIT BY CONFIDENCE, unlike everything else in this addon
-- which was fully live-verified before being trusted:
--   - "Missing ability entirely" is HIGH confidence: GetPetActionInfo across
--     the pet action bar slots (confirmed real on this client via grep
--     against TellMeWhen's own PlayerAttributes.lua condition code) tells
--     us the base ability NAMES your pet currently has, independent of
--     rank. If your level-appropriate family ability isn't in that list at
--     all, that's unambiguous.
--   - "Outdated RANK of a known ability" is LOWER confidence: there's no
--     addon on this client confirmed to read a specific pet ability's
--     currently-known rank number, and action-bar names typically don't
--     include a rank suffix (only tooltips historically did, on Classic-era
--     clients this interface number matches). This attempts a tooltip scan
--     for a "Rank N" pattern as a best effort, but it is NOT verified
--     working yet -- see /huntard petdebug, which dumps exactly what's
--     readable so this can be corrected against real data instead of
--     staying a guess.

local H = Huntard
H.PetAbilities = H.PetAbilities or {}

local METHOD_TRAINER = "trainer"
local METHOD_PET = "pet" -- needs the two-pet tame-learn-teach method

-- [creatureFamily] = { {name=, method=, levels={...levels, one per rank...}}, ... }
local FAMILY_ABILITIES = {
	Bear = {
		{ name = "Claw", method = METHOD_PET, levels = { 1, 8, 16, 24, 32, 40, 48, 56 } },
		{ name = "Bite", method = METHOD_PET, levels = { 1, 8, 16, 24, 32, 40, 48, 56 } },
		{ name = "Swipe", method = METHOD_PET, levels = { 12, 24, 36, 48, 60 } },
		{ name = "Dash", method = METHOD_PET, levels = { 30, 40, 50 } },
		{ name = "Growl", method = METHOD_TRAINER, levels = { 10, 20, 30, 40, 50, 60 } },
	},
}

local REMIND_INTERVAL = 24 * 60 * 60 -- 24 hours, in real seconds (time(), not GetTime())

local function dbState()
	H.db.petAbilities = H.db.petAbilities or {}
	return H.db.petAbilities
end

-- Highest rank unlocked at a given pet level, or 0 if the ability isn't
-- unlocked at all yet.
local function highestUnlockedRank(ability, petLevel)
	local rank = 0
	for i, reqLevel in ipairs(ability.levels) do
		if petLevel >= reqLevel then
			rank = i
		end
	end
	return rank
end

-- Scans the pet action bar for ability base names currently known, and
-- (best-effort) a rank number per name via tooltip text. Returns
-- knownNames[name] = true, and knownRanks[name] = rank or nil if the rank
-- couldn't be determined from the tooltip.
--
-- Iterates tooltip:GetRegions() looking for FontStrings rather than relying
-- on named globals like "HuntardPetScanTooltipTextLeft1" -- confirmed via
-- Auctionator's own ScanTooltip.lua as the more robust real-world pattern,
-- given how many naming/API assumptions have already broken on this client.
local scanTooltip = CreateFrame("GameTooltip", "HuntardPetScanTooltip", nil, "GameTooltipTemplate")
scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
local function scanPetActionBar()
	local knownNames, knownRanks = {}, {}
	local slots = NUM_PET_ACTION_SLOTS or 10
	for i = 1, slots do
		local ok, name = pcall(GetPetActionInfo, i)
		if ok and name and name ~= "" then
			knownNames[name] = true

			local okTip = pcall(function()
				scanTooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
				scanTooltip:SetPetAction(i)
			end)
			if okTip then
				for _, region in ipairs({ scanTooltip:GetRegions() }) do
					if region and region.GetObjectType and region:GetObjectType() == "FontString" then
						-- Tooltip text can come back as a secret string (seen in
						-- combat inside The Stockade); indexing it errors, so the
						-- read is pcall-guarded and a secret just means no rank.
						local text = region:GetText()
						local okMatch, rankNum = pcall(function()
							return text and text:match("Rank (%d+)")
						end)
						if not okMatch then rankNum = nil end
						if rankNum then
							knownRanks[name] = tonumber(rankNum)
							break
						end
					end
				end
				scanTooltip:Hide()
			end
		end
	end

	-- The pet spellbook too: a pet can know more active abilities than fit on
	-- its action bar (a trained Dash stayed "missing", 2026-11-30), and the
	-- spellbook gives the rank directly ("Rank 2" as the subtext).
	local function noteSpell(name, sub)
		if type(name) ~= "string" or name == "" then return end
		knownNames[name] = true
		local okR, r = pcall(function() return type(sub) == "string" and sub:match("(%d+)") end)
		r = okR and tonumber(r)
		if r and (not knownRanks[name] or r > knownRanks[name]) then knownRanks[name] = r end
	end
	pcall(function()
		local count
		if C_SpellBook and C_SpellBook.HasPetSpells then count = C_SpellBook.HasPetSpells()
		elseif _G.HasPetSpells then count = _G.HasPetSpells() end
		if type(count) ~= "number" then return end
		for i = 1, count do
			if C_SpellBook and C_SpellBook.GetSpellBookItemName and Enum and Enum.SpellBookSpellBank then
				noteSpell(C_SpellBook.GetSpellBookItemName(i, Enum.SpellBookSpellBank.Pet))
			elseif _G.GetSpellBookItemName then
				noteSpell(_G.GetSpellBookItemName(i, BOOKTYPE_PET or "pet"))
			end
		end
	end)
	return knownNames, knownRanks
end

local function popupKey(familyName, abilityName)
	return familyName .. ":" .. abilityName
end

local TRAINER_TEXT = "Your pet can learn a new rank of %s from the pet trainer (available since level %d)."
local TAME_TEXT = "Your pet is missing %s (or has an outdated rank) -- this can only be learned by taming another beast that knows it, then teaching your pet."

-- The answer is saved with the rank it was about, so a newer rank unlocking
-- later asks again even after "Don't Remind Me".
local function onAccept(self, data)
	dbState()[data.key] = { lastShown = time(), dismissed = false, rank = data.rank }
end
local function onCancel(self, data)
	dbState()[data.key] = { lastShown = time(), dismissed = true, rank = data.rank }
end

-- Each ability gets its OWN StaticPopupDialogs entry (registered lazily,
-- the first time it's actually needed) rather than sharing just two
-- templates split by method. Confirmed live: WoW's StaticPopup system does
-- NOT show two simultaneous instances of the identical "which" template --
-- a second StaticPopup_Show call for an already-visible "which" just
-- overwrites its text/data instead of stacking a new dialog, so Claw and
-- Bite (both the "tame another pet" type) were silently clobbering each
-- other and only the last one ever rendered. Giving every ability a
-- distinct dialog name (e.g. "HUNTARD_PET_ABILITY_Bear_Claw") makes them
-- fully independent, so any number of them can be visible at once (up to
-- Blizzard's own simultaneous-dialog limit).
local registeredDialogs = {}
local showWhereToLearn -- defined with the reminder list below

-- Info buttons (popup and /huntard petlist) toggle on click only, no hover
-- (the player's call, 2026-12-03): click opens the "where to learn it"
-- window, click again closes it. It also closes when the button goes away
-- (popup answered, list closed). The button's .row says which reminder.
function H.PetAbilities.MakeInfoToggle(button)
	local function isOpen(self) return GameTooltip:IsShown() and GameTooltip:IsOwned(self) end
	button:SetScript("OnClick", function(self)
		if isOpen(self) then
			GameTooltip:Hide()
		elseif self.row then
			showWhereToLearn(self, self.row)
		end
	end)
	button:SetScript("OnHide", function(self) if isOpen(self) then GameTooltip:Hide() end end)
end

-- The popup's Info button: the same hover tooltip as the list's Info button.
-- It's Huntard's own button beside the dialog, not a third
-- popup button, because popup buttons close the popup when clicked. The
-- game reuses its few popup frames, so each frame gets one button, made the
-- first time and pointed at whichever reminder that frame is showing.
local function attachInfoButton(dialog, data)
	if not (dialog and data) then return end
	local b = dialog.huntardInfo
	if not b then
		b = CreateFrame("Button", nil, dialog, "UIPanelButtonTemplate")
		b:SetSize(56, 22)
		-- Just outside the right edge, level with the two buttons: inside the
		-- dialog it would sit on top of the wrapped text.
		b:SetPoint("BOTTOMLEFT", dialog, "BOTTOMRIGHT", 2, 16)
		b:SetText("Info")
		H.PetAbilities.MakeInfoToggle(b)
		dialog.huntardInfo = b
	end
	b.row = { family = data.family, ability = data.ability, rank = data.rank }
	b:Show()
end

local function detachInfoButton(dialog)
	if dialog and dialog.huntardInfo then
		dialog.huntardInfo:Hide()
		dialog.huntardInfo.row = nil
	end
end

local function ensureDialogRegistered(familyName, ability)
	local dialogName = "HUNTARD_PET_ABILITY_" .. familyName .. "_" .. ability.name
	if registeredDialogs[dialogName] then return dialogName end
	StaticPopupDialogs[dialogName] = {
		text = (ability.method == METHOD_TRAINER) and TRAINER_TEXT or TAME_TEXT,
		button1 = "Remind Me",
		button2 = "Don't Remind Me",
		OnAccept = onAccept,
		OnCancel = onCancel,
		OnShow = function(self, data) attachInfoButton(self, data or self.data) end,
		OnHide = function(self) detachInfoButton(self) end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		showAlert = true,
	}
	registeredDialogs[dialogName] = true
	return dialogName
end

local function showPopup(familyName, ability, rank)
	local key = popupKey(familyName, ability.name)
	local state = dbState()[key]
	if state and state.rank and rank > state.rank then
		state = nil -- answered for an older rank
	end
	if state and state.dismissed then return end
	if state and state.lastShown and (time() - state.lastShown) < REMIND_INTERVAL then return end

	local dialogName = ensureDialogRegistered(familyName, ability)
	StaticPopup_Show(dialogName, ability.name .. " (Rank " .. rank .. ")", ability.levels[rank],
		{ key = key, rank = rank, family = familyName, ability = ability.name })
end

-- The rank the pet should have but doesn't (missing, or a lower rank known),
-- or nil if it's up to date / not unlocked yet.
-- For tamed abilities the rank is also capped at the highest one a beast at
-- or below YOUR level teaches (you can't tame higher), so it never asks for
-- a rank you can't get yet (Claw 5 at pet level 33: lowest teacher is 34).
local function obtainableRank(ability, rank)
	if ability.method ~= METHOD_PET or not (H.PetBeasts and H.PetBeasts.HighestTameable) then return rank end
	return H.PetBeasts.HighestTameable(ability.name, rank, UnitLevel("player")) or rank
end

local function rankNeeded(ability, petLevel, knownNames, knownRanks)
	local unlockedRank = obtainableRank(ability, highestUnlockedRank(ability, petLevel))
	if unlockedRank == 0 then return nil end
	if not knownNames[ability.name] then return unlockedRank end
	-- Only flag an outdated rank when a rank number was actually read --
	-- otherwise it'd be a guess, which this addon avoids throughout.
	local currentRank = knownRanks[ability.name]
	if currentRank and currentRank < unlockedRank then return unlockedRank end
	return nil
end

local lastCheckedLevel

local function checkPet()
	local family = UnitCreatureFamily("pet")
	local petLevel = UnitLevel("pet")
	if not family or not petLevel or petLevel <= 0 then return end

	local abilities = FAMILY_ABILITIES[family]
	if not abilities then return end -- family not sourced yet

	local knownNames, knownRanks = scanPetActionBar()

	for _, ability in ipairs(abilities) do
		local rank = rankNeeded(ability, petLevel, knownNames, knownRanks)
		if rank then showPopup(family, ability, rank) end
	end
end

-- /huntard pettest -- runs the same check Init() only normally runs on a
-- real pet level-up, so the popup(s) can be seen immediately without
-- waiting for your pet to actually level.
-- ---------------------------------------------------------------------------
-- The reminder list (/huntard petlist, or the button in Huntard's settings):
-- what the pet you have out is missing right now (rebuilt each time it opens),
-- with your answer to each reminder and an Undo.
--   "Don't Remind Me" -> never again
--   "Remind Me"       -> snoozed for 24 hours
-- Undo forgets the answer, so the reminder can show again next check.
-- ---------------------------------------------------------------------------

local listFrame

-- Checks your current pet first: a reminder it no longer needs (you've
-- trained it since) is dropped, and each one it still needs gets the rank
-- that's available now.
local function syncWithPet()
	local family = UnitCreatureFamily("pet")
	local petLevel = UnitLevel("pet")
	local abilities = family and FAMILY_ABILITIES[family]
	if not (abilities and petLevel and petLevel > 0) then return end
	local knownNames, knownRanks = scanPetActionBar()
	local state = dbState()
	for _, ability in ipairs(abilities) do
		local key = popupKey(family, ability.name)
		if state[key] then
			local rank = rankNeeded(ability, petLevel, knownNames, knownRanks)
			if rank then
				-- `rank` (what the answer was about) is kept, so a newer rank
				-- still asks again; `current` is only for the list's display.
				state[key].rank = state[key].rank or rank
				state[key].current = rank
			else
				state[key] = nil
			end
		end
	end
end

local function abilityLevel(family, abilityName, rank)
	for _, ability in ipairs(FAMILY_ABILITIES[family] or {}) do
		if ability.name == abilityName then return ability.levels[rank] end
	end
end

-- Built fresh from the pet you have out (the player's rule, 2026-11-30):
-- what it's missing right now, at the rank you can get, each with your
-- answer to its reminder if you gave one. Other pets' saved answers are
-- kept but not shown. Returns rows, plus a heading (or the reason there's
-- no list).
local function reminderRows()
	local family = UnitCreatureFamily("pet")
	local petLevel = UnitLevel("pet")
	if not family or not petLevel or petLevel <= 0 then
		return {}, "No pet out: summon the pet you want to check."
	end
	local abilities = FAMILY_ABILITIES[family]
	local petName = UnitName("pet") or "Your pet"
	local heading = petName .. " (" .. family .. ", level " .. petLevel .. ")"
	if not abilities then
		return {}, heading .. ": Huntard has no ability list for this family yet."
	end
	syncWithPet()
	local knownNames, knownRanks = scanPetActionBar()
	local rows = {}
	for _, ability in ipairs(abilities) do
		local rank = rankNeeded(ability, petLevel, knownNames, knownRanks)
		if rank then
			local key = popupKey(family, ability.name)
			local state = dbState()[key]
			local status
			if not state or (state.rank and rank > state.rank) then
				status = "|cff80ff80will remind you|r"
				state = nil
			elseif state.dismissed then
				status = "|cffff6060never remind|r"
			elseif state.lastShown and time() - state.lastShown < REMIND_INTERVAL then
				status = "snoozed until " .. date("%a %H:%M", state.lastShown + REMIND_INTERVAL)
			else
				status = "|cff80ff80snooze over (shows again)|r"
			end
			local level = ability.levels[rank]
			rows[#rows + 1] = {
				key = key, answered = state ~= nil,
				text = ability.name .. " Rank " .. rank .. (level and (" (pet level " .. level .. ")") or "") .. " -- " .. status,
				family = family, ability = ability.name, rank = rank,
			}
		end
	end
	if #rows == 0 then heading = heading .. ": has everything it can learn right now." end
	return rows, heading
end

local refreshList

local function abilityMethod(family, abilityName)
	for _, ability in ipairs(FAMILY_ABILITIES[family] or {}) do
		if ability.name == abilityName then return ability.method end
	end
end

-- The Info button's tooltip: where to learn that rank. Trainer abilities say
-- so; tamed ones list the closest beasts that teach it (PetBeasts.lua, from
-- Petopia Forever), closest and tameable first.
function showWhereToLearn(owner, row)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	local title = row.ability .. (row.rank and (" Rank " .. row.rank) or "")
	GameTooltip:AddLine(title, 1, 1, 1)
	if abilityMethod(row.family, row.ability) == METHOD_TRAINER then
		GameTooltip:AddLine("Learn it from any pet trainer.", nil, nil, nil, true)
	elseif not row.rank then
		GameTooltip:AddLine("Rank unknown: summon this pet and reopen the list.", nil, nil, nil, true)
	else
		-- (Called on its own line: "H.PetBeasts and Closest(...)" would keep
		-- only the first return value and lose `total`.)
		local beasts, total
		if H.PetBeasts then beasts, total = H.PetBeasts.Closest(row.ability, row.rank, 4) end
		total = total or 0
		if not beasts or #beasts == 0 then
			GameTooltip:AddLine("No beast listed for this rank.", nil, nil, nil, true)
		else
			GameTooltip:AddLine("Tame one of these, learn it, then teach your pet (Beast Training):", nil, nil, nil, true)
			for _, b in ipairs(beasts) do
				local levels = b.min == b.max and tostring(b.min) or (b.min .. "-" .. b.max)
				local line = b.name .. " (" .. levels .. ") - " .. b.zone
				if b.note then
					GameTooltip:AddLine(line .. " |cffff6060(" .. b.note .. ")|r", 1, 0.82, 0)
				else
					GameTooltip:AddLine(line, 1, 0.82, 0)
				end
			end
			if total > #beasts then
				GameTooltip:AddLine((total - #beasts) .. " more beasts teach this rank.", 0.6, 0.6, 0.6)
			end
			GameTooltip:AddLine("Closest first. Source: Petopia Forever.", 0.6, 0.6, 0.6)
		end
	end
	GameTooltip:Show()
end

local function undo(key)
	dbState()[key] = nil
	refreshList()
	H.PetAbilities.ForceCheck()
end

refreshList = function()
	if not listFrame then return end
	local rows, heading = reminderRows()
	listFrame.rowsShown = rows
	listFrame.heading:SetText(heading)
	local ROW_H, TOP = 26, 66
	for i, row in ipairs(rows) do
		local r = listFrame.rows[i]
		if not r then
			r = CreateFrame("Frame", nil, listFrame)
			r:SetSize(608, ROW_H)
			r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			r.text:SetPoint("LEFT", 0, 0)
			r.text:SetWidth(470)
			r.text:SetJustifyH("LEFT")
			r.button = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
			r.button:SetSize(70, 22)
			r.button:SetPoint("RIGHT", 0, 0)
			r.button:SetText("Undo")
			r.info = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
			r.info:SetSize(56, 22)
			r.info:SetPoint("RIGHT", r.button, "LEFT", -6, 0)
			r.info:SetText("Info")
			H.PetAbilities.MakeInfoToggle(r.info)
			listFrame.rows[i] = r
		end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 16, -TOP - (i - 1) * ROW_H)
		r.text:SetText(row.text)
		r.button:SetScript("OnClick", function() undo(row.key) end)
		r.button:SetEnabled(row.answered)
		if r.info.row and r.info.row.key ~= row.key and GameTooltip:IsOwned(r.info) then GameTooltip:Hide() end
		r.info.row = row
		r:Show()
	end
	for i = #rows + 1, #listFrame.rows do listFrame.rows[i]:Hide() end

	local anyAnswered = false
	for _, row in ipairs(rows) do if row.answered then anyAnswered = true end end
	listFrame.undoAll:SetEnabled(anyAnswered)
	local height = TOP + #rows * ROW_H + 50
	listFrame:SetSize(640, height)
end

function H.PetAbilities.ShowReminderList()
	if not listFrame then
		listFrame = CreateFrame("Frame", "HuntardPetReminderList", UIParent)
		listFrame:SetFrameStrata("DIALOG")
		listFrame:SetToplevel(true)
		listFrame:EnableMouse(true)
		listFrame:SetMovable(true)
		listFrame:RegisterForDrag("LeftButton")
		listFrame:SetScript("OnDragStart", listFrame.StartMoving)
		listFrame:SetScript("OnDragStop", listFrame.StopMovingOrSizing)
		listFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
		local bg = listFrame:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0.05, 0.05, 0.05, 0.95)
		local title = listFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
		title:SetPoint("TOP", 0, -12)
		title:SetText("Huntard: pet ability reminders")
		listFrame.heading = listFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		listFrame.heading:SetPoint("TOPLEFT", 16, -40)
		listFrame.heading:SetWidth(608)
		listFrame.heading:SetJustifyH("LEFT")
		listFrame.rows = {}
		listFrame.undoAll = CreateFrame("Button", nil, listFrame, "UIPanelButtonTemplate")
		listFrame.undoAll:SetSize(100, 22)
		listFrame.undoAll:SetPoint("BOTTOMLEFT", 16, 12)
		listFrame.undoAll:SetText("Undo All")
		listFrame.undoAll:SetScript("OnClick", function()
			-- Only the rows shown (the pet you have out); other pets' answers stay.
			local state = dbState()
			for _, row in ipairs(listFrame.rowsShown or {}) do state[row.key] = nil end
			refreshList()
			H.PetAbilities.ForceCheck()
		end)
		local close = CreateFrame("Button", nil, listFrame, "UIPanelButtonTemplate")
		close:SetSize(80, 22)
		close:SetPoint("BOTTOMRIGHT", -16, 12)
		close:SetText("Close")
		close:SetScript("OnClick", function() listFrame:Hide() end)
		table.insert(UISpecialFrames, "HuntardPetReminderList") -- Esc closes it
		listFrame:SetScript("OnShow", refreshList)
	end
	listFrame:Show()
	refreshList()
end

function H.PetAbilities.ForceCheck()
	checkPet()
end

function H.PetAbilities.Init()
	local watch = CreateFrame("Frame")
	watch:RegisterUnitEvent("UNIT_LEVEL", "pet")
	watch:RegisterEvent("PLAYER_ENTERING_WORLD")
	watch:RegisterEvent("PLAYER_REGEN_ENABLED")
	local pendingCheck = false
	watch:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then
			if pendingCheck then
				pendingCheck = false
				if UnitExists("pet") then checkPet() end
			end
			return
		end

		local petLevel = UnitLevel("pet")
		if not petLevel then return end

		if event == "PLAYER_ENTERING_WORLD" then
			-- Confirmed live: the pet action bar isn't reliably populated yet
			-- at the exact instant PLAYER_ENTERING_WORLD fires on login/reload
			-- -- checking immediately produced false "missing ability" popups
			-- for abilities the pet actually has (GetPetActionInfo reading
			-- empty slots that hadn't synced in yet). Give it a few seconds.
			lastCheckedLevel = petLevel
			C_Timer.After(3, function()
				if not UnitExists("pet") then return end
				if InCombatLockdown() then pendingCheck = true else checkPet() end
			end)
			return
		end

		if petLevel ~= lastCheckedLevel then
			lastCheckedLevel = petLevel
			-- A level-up mid-fight waits until combat ends: tooltip text is
			-- secret in combat, and a popup mid-pull is unwelcome anyway.
			if InCombatLockdown() then
				pendingCheck = true
			else
				checkPet()
			end
		end
	end)
end

-- /huntard petdebug -- dumps exactly what's readable about the active pet's
-- abilities, since the rank-detection piece above is a best-effort attempt,
-- not something confirmed working on this client yet.
function H.PetAbilities.Debug()
	local lines = {}
	local function add(s) table.insert(lines, s) end

	local family = UnitCreatureFamily("pet")
	local petLevel = UnitLevel("pet")
	add("pet exists: " .. tostring(UnitExists("pet")))
	add("pet family (UnitCreatureFamily): " .. tostring(family))
	add("pet level: " .. tostring(petLevel))
	add("")

	local knownNames, knownRanks = scanPetActionBar()
	add("-- Pet action bar scan (GetPetActionInfo) --")
	local slots = NUM_PET_ACTION_SLOTS or 10
	for i = 1, slots do
		local ok, name, texture, isToken = pcall(GetPetActionInfo, i)
		if ok and name and name ~= "" then
			add(string.format("slot %d: name=%q isToken=%s tooltipRank=%s",
				i, tostring(name), tostring(isToken), tostring(knownRanks[name])))
		end
	end

	add("")
	local abilities = FAMILY_ABILITIES[family or ""]
	if abilities then
		add("-- Comparison against known table for family " .. family .. " --")
		for _, ability in ipairs(abilities) do
			local unlockedRank = petLevel and highestUnlockedRank(ability, petLevel) or 0
			local reminderState = dbState()[popupKey(family, ability.name)]
			add(string.format("%s (%s): unlockedRank=%d knownInActionBar=%s detectedRank=%s reminderState=%s",
				ability.name, ability.method, unlockedRank,
				tostring(knownNames[ability.name]), tostring(knownRanks[ability.name]),
				reminderState and (reminderState.dismissed and "DISMISSED permanently" or "snoozed until " .. date("%c", reminderState.lastShown + 24 * 60 * 60)) or "none (never shown/responded to)"))
		end
	else
		add("No ability table sourced yet for family: " .. tostring(family))
	end

	H.ShowCopyableText("Huntard pet ability debug", table.concat(lines, "\n"))
end

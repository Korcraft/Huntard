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

-- The answers live in the reminder list window: the auto popup and
-- /huntard petlist are the same window (the player's call, 2026-12-07).
-- The answer is saved with the rank it was about, so a newer rank unlocking
-- later asks again even after "Don't Remind Me".
-- seconds: how long "Remind Me" snoozes it (the picker's 24h / 48h / 1 week);
-- nil means the old default, 24 hours.
local function answer(key, rank, dismissed, seconds)
	local now = time()
	dbState()[key] = { lastShown = now, dismissed = dismissed, rank = rank,
		untilTime = seconds and (now + seconds) or nil }
end

-- When a snooze runs out (nil: not snoozed, e.g. "Don't Remind Me").
local function snoozeEnds(state)
	if not state or state.dismissed then return nil end
	return state.untilTime or (state.lastShown and state.lastShown + REMIND_INTERVAL)
end

local function whenText(t)
	local fmt = (t - time() > 6 * 24 * 60 * 60) and "%a %d %b %H:%M" or "%a %H:%M"
	return date(fmt, t)
end

local showWhereToLearn -- defined with the reminder list below

-- Info buttons toggle on click only, no hover (the player's call,
-- 2026-12-03): click opens the "where to learn it" window, click again
-- closes it. It also closes when the button goes away (list closed).
-- The button's .row says which reminder.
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

-- ---------------------------------------------------------------------------
-- Ranks YOU know (the player's ask, 2026-12-23): a tamed rank you've already
-- learned (from an earlier beast, for another pet) only needs teaching in
-- Beast Training, not another tame. Huntard learns this two ways:
--   - Beast Training window: on Forever it's the trainer window of the pet
--     type, listing every ability rank you know (as WhatsTraining reads it on
--     this client). Read each time it opens.
--   - The "You have learned a new spell" system message when you learn one
--     from a tamed beast (Forever puts a spell link in it). Skipped if the
--     text comes back secret (can happen in combat); the next Beast Training
--     visit catches it then.
-- Saved per character; only tamed abilities from FAMILY_ABILITIES count.
-- ---------------------------------------------------------------------------

local TAMED_ABILITY = {}
for _, list in pairs(FAMILY_ABILITIES) do
	for _, ability in ipairs(list) do
		if ability.method == METHOD_PET then TAMED_ABILITY[ability.name] = true end
	end
end

local function learnedRanks()
	H.db.learnedPetRanks = H.db.learnedPetRanks or {}
	local char = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
	H.db.learnedPetRanks[char] = H.db.learnedPetRanks[char] or {}
	return H.db.learnedPetRanks[char]
end

local function youKnow(abilityName, rank)
	local ranks = learnedRanks()[abilityName]
	return (ranks and rank and ranks[rank]) and true or false
end

-- Saves "you know `name` rank `rank`" if it's a tamed ability. True if new.
local function noteLearned(name, rank)
	if not (name and rank and TAMED_ABILITY[name]) then return false end
	local all = learnedRanks()
	all[name] = all[name] or {}
	if all[name][rank] then return false end
	all[name][rank] = true
	return true
end

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

local lastCheckedLevel
local checkPet -- defined after the reminder list

-- ---------------------------------------------------------------------------
-- The reminder list (/huntard petlist, the button in Huntard's settings, and
-- the automatic popup -- all the same window): what the pet you have out is
-- missing right now (rebuilt each time it opens). Each new reminder gets
--   "Remind Me"       -> a picker: 24 hours, 48 hours, 1 week and/or a pet level
--   "Don't Remind Me" -> never again (until a newer rank unlocks)
-- and an answered one gets Undo, which forgets the answer so the reminder
-- shows again next check.
-- ---------------------------------------------------------------------------

local listFrame
local LIST_W = 800

-- Checks your current pet first: a reminder it no longer needs (you've
-- trained it since) is dropped, and each one it still needs gets the rank
-- that's available now.
local function syncWithPet(knownNames, knownRanks)
	local family = UnitCreatureFamily("pet")
	local petLevel = UnitLevel("pet")
	local abilities = family and FAMILY_ABILITIES[family]
	if not (abilities and petLevel and petLevel > 0) then return end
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

-- ---------------------------------------------------------------------------
-- Pet memory (the player's ask, 2026-12-07: the list should still help with
-- the pet stabled). A stabled pet's abilities can't be read, so each time a
-- pet is out Huntard saves what it knows; the list then shows every pet this
-- character has had out, as last seen. Stabled pets don't level, so the
-- saved copy stays right; the ranks you can tame are worked out again from
-- your level each time the list opens. Saved per character, keyed by pet
-- name + family (a renamed or abandoned pet stays until you click Forget).
-- ---------------------------------------------------------------------------

local function roster()
	H.db.petRoster = H.db.petRoster or {}
	local char = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
	H.db.petRoster[char] = H.db.petRoster[char] or {}
	return H.db.petRoster[char]
end

local function petKey(name, family) return name .. "|" .. family end

-- Saves the pet that's out. Skipped in combat (tooltip text is secret then,
-- so ranks would be lost) and when nothing is readable yet (the pet bar
-- fills in a moment after summoning or logging in).
local abandoned = {} -- pets abandoned this session, never saved again
local lastPetKey

-- Ranks only go up: a higher rank in the pet's saved copy (from the "your
-- pet has learned" message, or Beast Training showing the rank as already
-- known) beats a lower one read live, since the spellbook and pet bar can lag
-- behind or show an old rank (the player was asked to teach ranks the pet
-- already had, 2026-12-26).
local function mergeSaved(key, knownNames, knownRanks)
	local old = key and roster()[key]
	if not (old and old.ranks) then return end
	for name, r in pairs(old.ranks) do
		if (knownNames[name] or (old.known and old.known[name])) and (not knownRanks[name] or knownRanks[name] < r) then
			knownNames[name] = true
			knownRanks[name] = r
		end
	end
end

local function rememberPet()
	if InCombatLockdown() then return end
	local family, level, name = UnitCreatureFamily("pet"), UnitLevel("pet"), UnitName("pet")
	if not (family and name and level and level > 0) then return end
	local key = petKey(name, family)
	if abandoned[key] then return end
	local knownNames, knownRanks = scanPetActionBar()
	if not next(knownNames) then return end
	lastPetKey = key
	-- Ranks only go up: keep a higher one already saved (e.g. from the "your
	-- pet has learned" message) when the spellbook hasn't caught up yet.
	mergeSaved(key, knownNames, knownRanks)
	roster()[key] = {
		name = name, family = family, level = level,
		known = knownNames, ranks = knownRanks, seen = time(),
	}
end

-- "Remind me when this pet reaches level X" (the player's ask, 2026-12-23):
-- per pet (roster key) and ability, unlike the answers below, since pets of
-- one family level separately. Saved per character: [rosterKey][ability] = level.
local function levelReminders(rosterKey)
	H.db.petLevelReminders = H.db.petLevelReminders or {}
	local char = (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
	local all = H.db.petLevelReminders
	all[char] = all[char] or {}
	if not rosterKey then return {} end
	all[char][rosterKey] = all[char][rosterKey] or {}
	return all[char][rosterKey]
end

-- One row per ability the pet should have but doesn't, at the rank you can
-- get, each with your answer to its reminder if you gave one. Answers are
-- per family + ability, so two bears share them; a level reminder is per pet
-- and comes first.
local function abilityRows(family, petLevel, knownNames, knownRanks, isCurrent, rosterKey)
	local rows = {}
	for _, ability in ipairs(FAMILY_ABILITIES[family] or {}) do
		local rank = rankNeeded(ability, petLevel, knownNames, knownRanks)
		if rank then
			local key = popupKey(family, ability.name)
			local state = dbState()[key]
			-- pending = needs an answer now (new, or its snooze ran out); these
			-- are what make the window pop up on its own.
			local status, pending, dismissed
			local atLevel = rosterKey and levelReminders(rosterKey)[ability.name]
			if atLevel and petLevel >= atLevel then
				-- The level is reached: ask again, whatever was answered before.
				levelReminders(rosterKey)[ability.name] = nil
				atLevel = nil
				dbState()[key] = nil
				state = nil
			end
			-- A time and a level can both be picked: whichever comes first.
			local ends = snoozeEnds(state)
			if atLevel and ends and time() >= ends then
				levelReminders(rosterKey)[ability.name] = nil -- the time came first
				atLevel = nil
			end
			if atLevel then
				status = "until pet level " .. atLevel .. (ends and (" or " .. whenText(ends)) or "")
				state = state or { level = atLevel } -- counts as answered (Undo clears it)
			elseif not state or (state.rank and rank > state.rank) then
				status = "|cff80ff80new|r"
				state = nil
				pending = true
			elseif state.dismissed then
				status = "|cffff6060never remind|r"
				dismissed = true
			elseif ends and time() < ends then
				status = "snoozed until " .. whenText(ends)
			else
				status = "|cff80ff80snooze over|r"
				pending = true
			end
			local level = ability.levels[rank]
			local tamed = ability.method == METHOD_PET
			local known = tamed and youKnow(ability.name, rank)
			local detail = known and " |cff80ff80(you know it: teach it)|r"
				or (level and (" (pet level " .. level .. ")") or "")
			rows[#rows + 1] = {
				key = key, answered = state ~= nil, pending = pending or false,
				text = ability.name .. " Rank " .. rank .. detail .. " -- " .. status,
				family = family, ability = ability.name, rank = rank, current = isCurrent,
				tamed = tamed, known = known, dismissed = dismissed or false,
				rosterKey = rosterKey, petLevel = petLevel, atLevel = atLevel,
			}
		end
	end
	return rows
end

-- What the pet that's out is missing right now: read live, plus any higher
-- rank its saved copy has (see mergeSaved).
local function currentPetRows()
	local family, petLevel = UnitCreatureFamily("pet"), UnitLevel("pet")
	if not (family and petLevel and petLevel > 0 and FAMILY_ABILITIES[family]) then return {} end
	local knownNames, knownRanks = scanPetActionBar()
	local petName = UnitName("pet")
	local key = petName and petKey(petName, family)
	mergeSaved(key, knownNames, knownRanks)
	syncWithPet(knownNames, knownRanks)
	return abilityRows(family, petLevel, knownNames, knownRanks, true, key)
end

local function addPetSection(entries, heading, family, rows, forgetKey, petName)
	if not FAMILY_ABILITIES[family] then
		heading = heading .. ": Huntard has no ability list for this family yet."
	elseif #rows == 0 then
		heading = heading .. ": nothing new to learn right now."
	end
	entries[#entries + 1] = { header = true, text = heading, forgetKey = forgetKey }
	for _, row in ipairs(rows) do
		row.pet = petName
		entries[#entries + 1] = row
	end
end

-- One tame, several ranks: beasts that teach two or more of the tamed ranks
-- your pets need (all pets in the list, not just the one out; "Don't Remind
-- Me" ones left out). Worked out each time the list is rebuilt, from where
-- you are then; the Info tooltip reads the same result.
local MAX_SHARED_TIPS = 3
local sharedBeasts = {} -- last result of H.PetBeasts.Shared, for the tooltip
local sharedZones = {}  -- last result of H.PetBeasts.Zones, likewise

local function needLabel(row) return row.ability .. " " .. row.rank end

local function addSharedTips(entries)
	sharedBeasts, sharedZones = {}, {}
	if not (H.PetBeasts and H.PetBeasts.Shared) then return end
	local needs, petsFor, petCount, seenPet = {}, {}, 0, {}
	for _, e in ipairs(entries) do
		if not e.header and e.tamed and e.rank and not e.dismissed and not e.known then
			local label = needLabel(e)
			needs[#needs + 1] = { ability = e.ability, rank = e.rank }
			petsFor[label] = petsFor[label] or {}
			if e.pet and not petsFor[label][e.pet] then
				petsFor[label][e.pet] = true
				table.insert(petsFor[label], e.pet)
			end
			if e.pet and not seenPet[e.pet] then seenPet[e.pet] = true; petCount = petCount + 1 end
		end
	end
	sharedBeasts = H.PetBeasts.Shared(needs)
	sharedZones = H.PetBeasts.Zones and H.PetBeasts.Zones(needs) or {}
	local tips = {}

	-- "Claw 7, Swipe 4", naming the pets only when the list has more than one.
	-- `rareOnly` (optional): labels only a rare teaches there, tagged so.
	local function withPets(labels, sep, rareOnly)
		local parts = {}
		for _, label in ipairs(labels) do
			local pets = petsFor[label] or {}
			local part = (petCount > 1 and #pets > 0) and (label .. " (" .. table.concat(pets, ", ") .. ")") or label
			if rareOnly and rareOnly[label] then part = part .. "|r |cffc0c0ff(rare only)|r|cff80c0ff" end
			parts[#parts + 1] = part
		end
		return table.concat(parts, sep)
	end

	-- Zones first: where one trip gets the most ranks, from any beasts there.
	local wanted = 0
	for _ in pairs(petsFor) do wanted = wanted + 1 end
	if #sharedZones > 0 then
		tips[#tips + 1] = { header = true, text = "Best places to go (several ranks in one trip):" }
		for i = 1, math.min(MAX_SHARED_TIPS, #sharedZones) do
			local z = sharedZones[i]
			tips[#tips + 1] = { header = true, plain = true,
				text = "    |cffffffff" .. z.zone .. "|r: |cff80c0ff" .. withPets(z.teaches, ", ", z.rareOnly)
					.. "|r (" .. #z.teaches .. " of the " .. wanted .. " you need)" }
		end
	end

	if #sharedBeasts > 0 then
		tips[#tips + 1] = { header = true, text = "One tame covers several ranks (it teaches you all of them):" }
		for i = 1, math.min(MAX_SHARED_TIPS, #sharedBeasts) do
			local b = sharedBeasts[i]
			local levels = b.min == b.max and tostring(b.min) or (b.min .. "-" .. b.max)
			local text = "    |cffffffff" .. b.name .. "|r" .. (b.tag or "") .. " (" .. levels .. ") - " .. b.zone
				.. ": |cff80c0ff" .. withPets(b.teaches, " + ") .. "|r"
			if b.note then text = text .. " |cffff6060(" .. b.note .. ")|r" end
			tips[#tips + 1] = { header = true, plain = true, text = text }
		end
		if #sharedBeasts > MAX_SHARED_TIPS then
			tips[#tips + 1] = { header = true, plain = true,
				text = "    |cff999999" .. (#sharedBeasts - MAX_SHARED_TIPS) .. " more: see each Info button.|r" }
		end
	end
	for i = #tips, 1, -1 do table.insert(entries, 1, tips[i]) end
end

-- Which pet the list shows (the pet buttons at the top; the player's ask,
-- 2026-12-23): a roster key, or nil for all pets. Kept while the game runs.
local selectedPet

local function currentPetKey()
	local family, petName = UnitCreatureFamily("pet"), UnitName("pet")
	local petLevel = UnitLevel("pet")
	if family and petName and petLevel and petLevel > 0 then return petKey(petName, family) end
end

-- The whole list: the pet that's out first (read live), then every other
-- pet Huntard has seen on this character, as last seen; only the selected
-- pet's section when one is picked. Also returns the pets, for the buttons:
-- { key, name, out }.
local function listEntries()
	local entries, pets = {}, {}
	local family, petLevel, petName = UnitCreatureFamily("pet"), UnitLevel("pet"), UnitName("pet")
	local currentKey = currentPetKey()
	if currentKey then
		rememberPet()
		pets[#pets + 1] = { key = currentKey, name = petName, out = true }
	end

	local others = {}
	for key, pet in pairs(roster()) do
		if key ~= currentKey then others[#others + 1] = { key = key, pet = pet } end
	end
	table.sort(others, function(a, b) return a.pet.name < b.pet.name end)
	for _, o in ipairs(others) do pets[#pets + 1] = { key = o.key, name = o.pet.name } end

	-- A picked pet that's gone (forgotten, abandoned) falls back to all.
	local found = false
	for _, p in ipairs(pets) do if p.key == selectedPet then found = true end end
	if not found then selectedPet = nil end
	local function shown(key) return selectedPet == nil or selectedPet == key end

	if currentKey and shown(currentKey) then
		addPetSection(entries, petName .. " (" .. family .. ", level " .. petLevel .. ") -- out now",
			family, currentPetRows(), nil, petName)
	end
	if not currentKey and not selectedPet then
		entries[#entries + 1] = { header = true, text = #others > 0
			and "No pet out. Your other pets, as Huntard last saw them:"
			or "No pet out, and Huntard hasn't seen your pets yet: summon each one once." }
	end
	for _, o in ipairs(others) do
		if shown(o.key) then
			local p = o.pet
			addPetSection(entries,
				p.name .. " (" .. p.family .. ", level " .. p.level .. ") -- not out, last seen " .. date("%b %d", p.seen),
				p.family, abilityRows(p.family, p.level, p.known or {}, p.ranks or {}, false, o.key), o.key, p.name)
		end
	end
	addSharedTips(entries)
	return entries, pets
end

local refreshList

local function abilityMethod(family, abilityName)
	for _, ability in ipairs(FAMILY_ABILITIES[family] or {}) do
		if ability.name == abilityName then return ability.method end
	end
end

local function beastLine(b, also)
	local levels = b.min == b.max and tostring(b.min) or (b.min .. "-" .. b.max)
	local line = b.name .. (b.tag or "") .. " (" .. levels .. ") - " .. b.zone
	if also then line = line .. " |cff80c0ff+ " .. also .. "|r" end
	if b.note then line = line .. " |cffff6060(" .. b.note .. ")|r" end
	return line
end

-- "N more beasts teach this rank" (the player's ask, 2026-12-24): tooltips
-- can't be clicked, so a small button sits under the Info tooltip and opens a
-- second tooltip beside it with every beast for that rank, closest first.
-- Both go away when the Info tooltip closes or shows something else.
local moreButton, allTip
local function showMoreButton(owner, row, total, alsoFor)
	if not moreButton then
		moreButton = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
		moreButton:SetFrameStrata("TOOLTIP")
		moreButton:SetSize(170, 22)
		allTip = CreateFrame("GameTooltip", "HuntardAllBeastsTooltip", UIParent, "GameTooltipTemplate")
		moreButton:SetScript("OnUpdate", function(self)
			if not (GameTooltip:IsShown() and GameTooltip:IsOwned(self.owner)) then
				self:Hide()
				allTip:Hide()
			end
		end)
		moreButton:SetScript("OnClick", function(self)
			if allTip:IsShown() then allTip:Hide(); return end
			local r = self.row
			local beasts = H.PetBeasts.Closest(r.ability, r.rank, 99) or {}
			allTip:SetOwner(self, "ANCHOR_NONE")
			allTip:ClearAllPoints()
			-- Beside the Info tooltip, on whichever side has room.
			local right, screen = GameTooltip:GetRight(), UIParent:GetRight()
			if right and screen and right + 380 > screen then
				allTip:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -4, 0)
			else
				allTip:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 4, 0)
			end
			allTip:AddLine("All " .. #beasts .. " beasts teaching " .. r.ability .. " Rank " .. r.rank, 1, 1, 1)
			for _, b in ipairs(beasts) do
				allTip:AddLine(beastLine(b, self.alsoFor[b.name .. "|" .. b.zone]), 1, 0.82, 0)
			end
			allTip:AddLine("Closest first, common before rare. Source: Petopia Forever.", 0.6, 0.6, 0.6)
			allTip:Show()
		end)
	end
	allTip:Hide()
	moreButton.owner, moreButton.row, moreButton.alsoFor = owner, row, alsoFor
	moreButton:SetText("Show all " .. total .. " beasts")
	moreButton:ClearAllPoints()
	moreButton:SetPoint("TOP", GameTooltip, "BOTTOM", 0, -2)
	moreButton:SetFrameLevel((GameTooltip:GetFrameLevel() or 1) + 5)
	moreButton:Show()
end

-- The Info button's tooltip: where to learn that rank. Trainer abilities say
-- so; tamed ones list the closest beasts that teach it (PetBeasts.lua, from
-- Petopia Forever), closest and tameable first. Beasts that also teach
-- another rank your pets need are listed above those, and tagged "+ Swipe 3".
function showWhereToLearn(owner, row)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	local moreFor, moreTotal -- set when not every beast fits: shows the Show all button
	local title = row.ability .. (row.rank and (" Rank " .. row.rank) or "")
	GameTooltip:AddLine(title, 1, 1, 1)
	if abilityMethod(row.family, row.ability) == METHOD_TRAINER then
		GameTooltip:AddLine("Learn it from any pet trainer.", nil, nil, nil, true)
	elseif not row.rank then
		GameTooltip:AddLine("Rank unknown: summon this pet and reopen the list.", nil, nil, nil, true)
	elseif youKnow(row.ability, row.rank) then
		GameTooltip:AddLine("You already know this rank: no need to tame anything.", 0.5, 1, 0.5, true)
		GameTooltip:AddLine("Summon this pet, open Beast Training (in your spellbook) and teach it.", nil, nil, nil, true)
	else
		-- (Called on its own line: "H.PetBeasts and Closest(...)" would keep
		-- only the first return value and lose `total`.)
		local beasts, total
		if H.PetBeasts then beasts, total = H.PetBeasts.Closest(row.ability, row.rank, 4) end
		total = total or 0

		-- Beasts that teach this rank AND other ranks your pets need.
		local label = needLabel(row)
		local anyTagged = false -- a rare/elite was shown: explain the tags at the end
		local alsoFor = {} -- beast name|zone -> "Swipe 3 + Dash 2"
		local shared = {}
		for _, b in ipairs(sharedBeasts) do
			if b.covers[label] then
				local others = {}
				for _, l in ipairs(b.teaches) do if l ~= label then others[#others + 1] = l end end
				b.also = table.concat(others, " + ")
				alsoFor[b.name .. "|" .. b.zone] = b.also
				shared[#shared + 1] = b
			end
		end
		if #shared > 0 then
			GameTooltip:AddLine("One tame, more ranks: these also teach what your pets need:", 0.5, 0.75, 1, true)
			for i = 1, math.min(4, #shared) do
				local b = shared[i]
				if b.rare or b.elite then anyTagged = true end
				GameTooltip:AddLine(beastLine(b, b.also), 1, 0.82, 0)
			end
			GameTooltip:AddLine(" ")
		end

		if not beasts or #beasts == 0 then
			GameTooltip:AddLine("No beast listed for this rank.", nil, nil, nil, true)
		else
			GameTooltip:AddLine("Tame one of these, learn it, then teach your pet (Beast Training):", nil, nil, nil, true)
			for _, b in ipairs(beasts) do
				if b.rare or b.elite then anyTagged = true end
				GameTooltip:AddLine(beastLine(b, alsoFor[b.name .. "|" .. b.zone]), 1, 0.82, 0)
			end
			if total > #beasts then
				GameTooltip:AddLine((total - #beasts) .. " more beasts teach this rank: click Show all below.", 0.6, 0.6, 0.6)
				moreFor, moreTotal = alsoFor, total
			end
			-- Zones where this rank AND others can be tamed, by different beasts.
			local zoneLines = 0
			for _, z in ipairs(sharedZones) do
				if z.covers[label] and zoneLines < 3 then
					if zoneLines == 0 then
						GameTooltip:AddLine(" ")
						GameTooltip:AddLine("One trip, more ranks:", 0.5, 0.75, 1)
					end
					zoneLines = zoneLines + 1
					local others = {}
					for _, l in ipairs(z.teaches) do if l ~= label then others[#others + 1] = l end end
					local names = {}
					for n = 1, math.min(2, #z.beasts[label]) do
						local name = z.beasts[label][n]
						names[n] = name .. (H.PetBeasts.Tag and H.PetBeasts.Tag(name) or "")
						if H.PetBeasts.RARE and (H.PetBeasts.RARE[name] or H.PetBeasts.ELITE[name]) then anyTagged = true end
					end
					if #z.beasts[label] > 2 then names[#names + 1] = "..." end
					local otherText = {}
					for _, l in ipairs(others) do
						otherText[#otherText + 1] = l .. (z.rareOnly and z.rareOnly[l] and " (rare only)" or "")
					end
					GameTooltip:AddLine(z.zone .. " (" .. table.concat(names, ", ") .. ") |cff80c0ffalso has "
						.. table.concat(otherText, ", ") .. "|r", 1, 0.82, 0, true)
				end
			end
			if anyTagged then
				GameTooltip:AddLine(" ")
				GameTooltip:AddLine("|cffc0c0ff[Rare]|r spawns rarely and may be dead or already tamed: listed after common beasts. "
					.. "|cffffa040[Elite]|r is much tougher: bring help.", 0.8, 0.8, 0.8, true)
			end
			GameTooltip:AddLine("Closest first, common before rare. Source: Petopia Forever.", 0.6, 0.6, 0.6)
		end
	end
	GameTooltip:Show()
	if moreTotal then
		showMoreButton(owner, row, moreTotal, moreFor)
	elseif moreButton then
		moreButton:Hide()
		allTip:Hide()
	end
end

local function undo(key, row)
	dbState()[key] = nil
	if row and row.rosterKey then levelReminders(row.rosterKey)[row.ability] = nil end
	refreshList()
end

-- The Remind Me picker (the player's ask, 2026-12-24): a small box inside the
-- list window (a StaticPopup could open behind it, both being DIALOG strata)
-- with tick boxes for 24 hours, 48 hours, 1 week and "when the pet reaches
-- level X". The times are one choice (ticking one unticks the others); a
-- level can go with a time, and whichever comes first brings it back.
local REMIND_TIMES = {
	{ text = "In 24 hours", seconds = 24 * 60 * 60 },
	{ text = "In 48 hours", seconds = 48 * 60 * 60 },
	{ text = "In 1 week", seconds = 7 * 24 * 60 * 60 },
}
local remindBox
local function tickBox(parent, label)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(26, 26)
	cb.label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	cb.label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
	cb.label:SetText(label)
	return cb
end
local function askRemind(row)
	if not remindBox then
		local box = CreateFrame("Frame", nil, listFrame)
		remindBox = box
		box:SetSize(360, 236)
		box:SetPoint("CENTER")
		box:SetFrameLevel((listFrame:GetFrameLevel() or 1) + 20)
		box:EnableMouse(true)
		local bg = box:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0.12, 0.12, 0.12, 1)
		local edge = box:CreateTexture(nil, "BORDER")
		edge:SetPoint("TOPLEFT", -2, 2); edge:SetPoint("BOTTOMRIGHT", 2, -2)
		edge:SetColorTexture(1, 0.82, 0, 0.6)
		box.label = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		box.label:SetPoint("TOP", 0, -12)
		box.label:SetWidth(330)
		box.times = {}
		for i, t in ipairs(REMIND_TIMES) do
			local cb = tickBox(box, t.text)
			cb:SetPoint("TOPLEFT", 24, -38 - (i - 1) * 28)
			cb:SetScript("OnClick", function(self)
				if self:GetChecked() then
					for _, other in ipairs(box.times) do
						if other ~= self then other:SetChecked(false) end
					end
				end
				box.error:SetText("")
			end)
			box.times[i] = cb
		end
		box.level = tickBox(box, "")
		box.level:SetPoint("TOPLEFT", 24, -38 - #REMIND_TIMES * 28)
		box.level:SetScript("OnClick", function() box.error:SetText("") end)
		box.input = CreateFrame("EditBox", nil, box, "InputBoxTemplate")
		box.input:SetSize(36, 22)
		box.input:SetPoint("LEFT", box.level.label, "RIGHT", 10, 0)
		box.input:SetAutoFocus(false)
		box.input:SetNumeric(true)
		box.input:SetMaxLetters(2)
		-- Typing a level ticks its box.
		box.input:SetScript("OnTextChanged", function(self, userInput)
			if userInput then box.level:SetChecked(true); box.error:SetText("") end
		end)
		box.hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		box.hint:SetPoint("TOPLEFT", box.level, "BOTTOMLEFT", 4, -6)
		box.hint:SetWidth(310)
		box.hint:SetJustifyH("LEFT")
		box.hint:SetText("Tick a time, a level, or both: whichever comes first.")
		box.error = box:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
		box.error:SetPoint("TOPLEFT", box.hint, "BOTTOMLEFT", 0, -4)
		box.error:SetWidth(310)
		box.error:SetJustifyH("LEFT")
		box.ok = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
		box.ok:SetSize(80, 22)
		box.ok:SetPoint("BOTTOMRIGHT", box, "BOTTOM", -4, 10)
		box.ok:SetText("OK")
		local cancel = CreateFrame("Button", nil, box, "UIPanelButtonTemplate")
		cancel:SetSize(80, 22)
		cancel:SetPoint("BOTTOMLEFT", box, "BOTTOM", 4, 10)
		cancel:SetText("Cancel")
		cancel:SetScript("OnClick", function() box:Hide() end)
		box.input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		box.input:SetScript("OnEnterPressed", function() box.ok:Click() end)
	end
	local box = remindBox
	local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
	local current = row.petLevel or 0
	local petName = row.pet or "this pet"
	box.label:SetText("Remind me about " .. row.ability .. " Rank " .. row.rank .. " (" .. petName .. "):")
	box.error:SetText("")
	for i, cb in ipairs(box.times) do cb:SetChecked(i == 1) end -- 24 hours, as before
	-- A level needs to know which pet; pets the list only knows by family can't.
	local canLevel = row.rosterKey ~= nil and current < cap
	box.level:SetChecked(false)
	box.level:SetEnabled(canLevel)
	box.level.label:SetText("When " .. petName .. " reaches level")
	box.level.label:SetTextColor(canLevel and 1 or 0.5, canLevel and 1 or 0.5, canLevel and 1 or 0.5)
	box.input:SetShown(canLevel)
	box.input:SetText(tostring(math.min(cap, current + 1)))
	box.input:ClearFocus()
	box.ok:SetScript("OnClick", function()
		local seconds
		for i, cb in ipairs(box.times) do
			if cb:GetChecked() then seconds = REMIND_TIMES[i].seconds end
		end
		local lvl
		if canLevel and box.level:GetChecked() then
			lvl = tonumber(box.input:GetText())
			if not lvl or lvl <= current or lvl > cap then
				box.error:SetText("Pick a level from " .. math.min(cap, current + 1) .. " to " .. cap .. ".")
				return
			end
		end
		if not seconds and not lvl then
			box.error:SetText("Tick at least one box.")
			return
		end
		if seconds then
			answer(row.key, row.rank, false, seconds)
		else
			dbState()[row.key] = nil -- level only: no time limit
		end
		if row.rosterKey then levelReminders(row.rosterKey)[row.ability] = lvl end
		box:Hide()
		refreshList()
	end)
	box:Show()
end

refreshList = function()
	if not listFrame then return end
	local entries, pets = listEntries()
	local rows = {}
	for _, e in ipairs(entries) do if not e.header then rows[#rows + 1] = e end end
	listFrame.rowsShown = rows

	-- Pet buttons: [All] [pet out] [other pets...], wrapping onto more lines
	-- when they don't fit. The picked one stays lit.
	local BAR_Y, BTN_H, GAP = 40, 22, 6
	local choices = { { key = nil, name = "All pets" } }
	for _, p in ipairs(pets) do
		choices[#choices + 1] = { key = p.key, name = p.out and (p.name .. " (out)") or p.name }
	end
	listFrame.petButtons = listFrame.petButtons or {}
	local x, line = 16, 0
	for i, c in ipairs(choices) do
		local b = listFrame.petButtons[i]
		if not b then
			b = CreateFrame("Button", nil, listFrame, "UIPanelButtonTemplate")
			listFrame.petButtons[i] = b
		end
		b:SetText(c.name)
		local fs = b.GetFontString and b:GetFontString()
		local textW = fs and fs.GetStringWidth and fs:GetStringWidth()
		local w = math.max(70, (type(textW) == "number" and textW or #c.name * 7) + 24)
		if x > 16 and x + w > LIST_W - 16 then x, line = 16, line + 1 end
		b:SetSize(w, BTN_H)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", listFrame, "TOPLEFT", x, -BAR_Y - line * (BTN_H + 4))
		x = x + w + GAP
		if c.key == selectedPet then b:LockHighlight() else b:UnlockHighlight() end
		b:SetScript("OnClick", function()
			selectedPet = c.key
			GameTooltip:Hide()
			refreshList()
		end)
		b:Show()
	end
	for i = #choices + 1, #listFrame.petButtons do listFrame.petButtons[i]:Hide() end

	local ROW_H = 26
	local TOP = BAR_Y + (line + 1) * (BTN_H + 4) + 8
	for i, row in ipairs(entries) do
		local r = listFrame.rows[i]
		if not r then
			r = CreateFrame("Frame", nil, listFrame)
			r:SetSize(LIST_W - 32, ROW_H)
			r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			r.text:SetPoint("LEFT", 0, 0)
			r.text:SetJustifyH("LEFT")
			-- Right side: [Info] then either [Remind Me][Don't Remind Me]
			-- (needs an answer) or [Undo] (answered). Info stays in one column.
			-- A pet's heading line has only [Forget], for pets that aren't out.
			r.dont = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
			r.dont:SetSize(124, 22)
			r.dont:SetPoint("RIGHT", 0, 0)
			r.dont:SetText("Don't Remind Me")
			r.remind = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
			r.remind:SetSize(90, 22)
			r.remind:SetPoint("RIGHT", r.dont, "LEFT", -6, 0)
			r.remind:SetText("Remind Me")
			r.button = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
			r.button:SetSize(70, 22)
			r.button:SetPoint("RIGHT", 0, 0)
			r.button:SetText("Undo")
			r.info = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
			r.info:SetSize(56, 22)
			r.info:SetPoint("RIGHT", r.remind, "LEFT", -6, 0)
			r.info:SetText("Info")
			H.PetAbilities.MakeInfoToggle(r.info)
			r.forget = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
			r.forget:SetSize(70, 22)
			r.forget:SetPoint("RIGHT", 0, 0)
			r.forget:SetText("Forget")
			listFrame.rows[i] = r
		end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", listFrame, "TOPLEFT", 16, -TOP - (i - 1) * ROW_H)
		if row.header then
			r.text:SetWidth(LIST_W - 32 - 80)
			r.text:SetText(row.plain and row.text or ("|cffffd100" .. row.text .. "|r"))
			r.remind:Hide(); r.dont:Hide(); r.button:Hide(); r.info:Hide()
			r.info.row = nil
			r.forget:SetShown(row.forgetKey ~= nil)
			r.forget:SetScript("OnClick", function()
				roster()[row.forgetKey] = nil
				refreshList()
			end)
		else
			r.text:SetWidth(LIST_W - 32 - 296)
			r.text:SetText("    " .. row.text)
			r.forget:Hide()
			r.info:Show()
			r.remind:SetScript("OnClick", function() askRemind(row) end)
			r.dont:SetScript("OnClick", function() answer(row.key, row.rank, true); refreshList() end)
			r.remind:SetShown(row.pending)
			r.dont:SetShown(row.pending)
			r.button:SetScript("OnClick", function() undo(row.key, row) end)
			r.button:SetShown(not row.pending)
			r.button:SetEnabled(row.answered)
			if r.info.row and r.info.row.key ~= row.key and GameTooltip:IsOwned(r.info) then GameTooltip:Hide() end
			r.info.row = row
		end
		r:Show()
	end
	for i = #entries + 1, #listFrame.rows do listFrame.rows[i]:Hide() end

	local anyAnswered = false
	for _, row in ipairs(rows) do if row.answered then anyAnswered = true end end
	listFrame.undoAll:SetEnabled(anyAnswered)
	local height = TOP + #entries * ROW_H + 50
	listFrame:SetSize(LIST_W, height)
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
		listFrame.rows = {}
		listFrame.undoAll = CreateFrame("Button", nil, listFrame, "UIPanelButtonTemplate")
		listFrame.undoAll:SetSize(100, 22)
		listFrame.undoAll:SetPoint("BOTTOMLEFT", 16, 12)
		listFrame.undoAll:SetText("Undo All")
		listFrame.undoAll:SetScript("OnClick", function()
			-- Only the rows shown (your pets' families); other answers stay.
			local state = dbState()
			for _, row in ipairs(listFrame.rowsShown or {}) do
				state[row.key] = nil
				if row.rosterKey then levelReminders(row.rosterKey)[row.ability] = nil end
			end
			refreshList()
		end)
		local close = CreateFrame("Button", nil, listFrame, "UIPanelButtonTemplate")
		close:SetSize(80, 22)
		close:SetPoint("BOTTOMRIGHT", -16, 12)
		close:SetText("Close")
		close:SetScript("OnClick", function() listFrame:Hide() end)
		table.insert(UISpecialFrames, "HuntardPetReminderList") -- Esc closes it
		listFrame:SetScript("OnShow", refreshList)
		-- Closing without answering counts as "Remind Me" in 24 hours for
		-- the pet that's out, so the window doesn't pop up again on every
		-- login or level. Pets that aren't out are left as they are. Read
		-- fresh, not from the rows shown: another pet may be picked.
		listFrame:SetScript("OnHide", function()
			if remindBox then remindBox:Hide() end
			for _, row in ipairs(currentPetRows()) do
				if row.pending then answer(row.key, row.rank, false) end
			end
		end)
	end
	listFrame:Show()
	refreshList()
end

-- Opens the list on one pet (a roster key), e.g. the pet that's out.
function H.PetAbilities.ShowReminderListFor(key)
	selectedPet = key
	if listFrame and listFrame:IsShown() then refreshList() else H.PetAbilities.ShowReminderList() end
end

-- The automatic check (pet level-up, login): if anything needs an answer,
-- open the same window /huntard petlist shows.
checkPet = function()
	rememberPet()
	for _, row in ipairs(currentPetRows()) do
		if row.pending then
			-- Popping up on its own: show the pet that's out, where the new
			-- reminder is.
			H.PetAbilities.ShowReminderListFor(currentPetKey())
			return
		end
	end
end

-- /huntard pettest -- runs the automatic check now, without waiting for a
-- pet level-up.
function H.PetAbilities.ForceCheck()
	checkPet()
end

-- ---------------------------------------------------------------------------
-- Reading what you know (see "Ranks YOU know" above).
-- ---------------------------------------------------------------------------

local learnLog = {} -- this session, newest last, for /huntard trainingdebug
local function logLearn(s)
	learnLog[#learnLog + 1] = date("%H:%M:%S") .. "  " .. s
	if #learnLog > 30 then table.remove(learnLog, 1) end
end

local function rankFromText(sub)
	if type(sub) ~= "string" or isSecret(sub) then return nil end
	return tonumber(sub:match("(%d+)"))
end

-- Name and rank of a spell ID ("Claw", 7).
local function spellNameRank(id)
	local ok, name, sub = pcall(function()
		local n, s
		if C_Spell and C_Spell.GetSpellName then n = C_Spell.GetSpellName(id) elseif GetSpellInfo then n = (GetSpellInfo(id)) end
		if C_Spell and C_Spell.GetSpellSubtext then s = C_Spell.GetSpellSubtext(id) elseif GetSpellSubtext then s = GetSpellSubtext(id) end
		return n, s
	end)
	if not ok or isSecret(name) then return nil end
	return name, rankFromText(sub)
end

local function afterLearned()
	if listFrame and listFrame:IsShown() then refreshList() end
end

-- Is the trainer window that's open Beast Training? Unknown (old API) counts
-- as yes: only tamed ability names are saved anyway, and no NPC trainer
-- sells those.
local function isBeastTraining()
	if not (C_Trainer and C_Trainer.GetTrainerType and Enum and Enum.TrainerType and Enum.TrainerType.Pet) then return true end
	local ok, kind = pcall(C_Trainer.GetTrainerType)
	return ok and kind == Enum.TrainerType.Pet
end

-- Each line of the open trainer window as { name, rank, id, how }.
local function trainerLines()
	local out = {}
	local okN, count = pcall(GetNumTrainerServices)
	if not okN or type(count) ~= "number" then return out end
	for i = 1, count do
		local okI, name, sub, kind = pcall(GetTrainerServiceInfo, i)
		local line = { how = "service info" }
		if okI and type(name) == "string" and not isSecret(name) then
			line.name, line.rank = name, rankFromText(sub)
		end
		if okI and type(kind) == "string" and not isSecret(kind) then line.kind = kind end
		if not line.rank and C_TooltipInfo and C_TooltipInfo.GetTrainerService then
			local okT, data = pcall(C_TooltipInfo.GetTrainerService, i)
			if okT and type(data) == "table" and data.id then
				line.id = data.id
				local n, r = spellNameRank(data.id)
				if r then line.name, line.rank, line.how = n or line.name, r, "spell " .. data.id end
			end
		end
		out[#out + 1] = line
	end
	return out
end

local function readBeastTraining()
	if not isBeastTraining() then return end
	local added = {}
	for _, line in ipairs(trainerLines()) do
		if noteLearned(line.name, line.rank) then added[#added + 1] = line.name .. " " .. line.rank end
	end
	if #added > 0 then
		logLearn("Beast Training window: new " .. table.concat(added, ", "))
		afterLearned()
	end
end

-- "You have learned a new spell: %s." and the like, as Lua patterns, plus
-- the pet's own "Your pet has learned ..." (`pet` = true).
local learnPatterns
local function buildLearnPatterns()
	learnPatterns = {}
	local function add(key, pet)
		local tmpl = _G[key]
		if type(tmpl) == "string" then
			local pat = tmpl:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%%%%s", "(.+)")
			learnPatterns[#learnPatterns + 1] = { pat = "^" .. pat .. "$", pet = pet, key = key }
		end
	end
	add("ERR_LEARN_SPELL_S"); add("ERR_LEARN_ABILITY_S")
	add("ERR_PET_LEARN_SPELL_S", true); add("ERR_PET_LEARN_ABILITY_S", true)
	add("ERR_PET_SPELL_LEARNED_S", true)
end

-- The pet that's out just learned `name` rank `rank` (taught in Beast
-- Training): write it into its saved copy right away, so stabling it
-- straight after doesn't leave the old rank behind (the player hit this,
-- 2026-12-23: Bite 7 taught, pet stabled, list still asked for Bite 7).
local function notePetLearned(name, rank)
	local family, petName = UnitCreatureFamily("pet"), UnitName("pet")
	local key = (family and petName) and petKey(petName, family) or lastPetKey
	local saved = key and roster()[key]
	if not (saved and name) then return false end
	saved.known = saved.known or {}
	saved.ranks = saved.ranks or {}
	saved.known[name] = true
	if rank and (not saved.ranks[name] or rank > saved.ranks[name]) then saved.ranks[name] = rank end
	saved.seen = time()
	return true
end

-- Beast Training greys out ("used") the ranks the pet that's out already
-- has. Those go into its saved copy, so the list stops asking for them even
-- when its spellbook shows an older rank. Only trusted when some lines are
-- not "used" (if every line were, "used" would mean something else).
local function readPetKnownInTrainer()
	if not (UnitExists("pet") and isBeastTraining()) then return end
	local used, other = {}, 0
	for _, line in ipairs(trainerLines()) do
		if line.kind == "used" then
			if line.name and line.rank and TAMED_ABILITY[line.name] then used[#used + 1] = line end
		elseif line.kind then
			other = other + 1
		end
	end
	if other == 0 then return end
	local changed = {}
	for _, line in ipairs(used) do
		local family, petName = UnitCreatureFamily("pet"), UnitName("pet")
		local saved = family and petName and roster()[petKey(petName, family)]
		local had = saved and saved.ranks and saved.ranks[line.name]
		if not (had and had >= line.rank) and notePetLearned(line.name, line.rank) then
			changed[#changed + 1] = line.name .. " " .. line.rank
		end
	end
	if #changed > 0 then
		logLearn("Beast Training: pet already has " .. table.concat(changed, ", "))
		afterLearned()
	end
end

local function onSystemMessage(msg)
	if isSecret(msg) then
		logLearn("system message: SECRET (unreadable, likely in combat)")
		return
	end
	if type(msg) ~= "string" then return end
	if not learnPatterns then buildLearnPatterns() end
	local what, forPet
	for _, p in ipairs(learnPatterns) do
		what = msg:match(p.pat)
		if what then forPet = p.pet; break end
	end
	if not what then
		-- Unknown wording: keep any "learn" message for /huntard trainingdebug.
		if msg:lower():find("learn") then logLearn("unmatched message: " .. msg:gsub("|", "||")) end
		return
	end
	-- Forever sends a spell link; a plain "Claw (Rank 7)" works too.
	local name, rank
	local id = tonumber(what:match("|Hspell:(%d+)"))
	if id then name, rank = spellNameRank(id) end
	if not name then
		local plain = what:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
		name = plain:match("^%[?(.-)%]?%s*%(") or plain:match("^%[?(.-)%]?$")
		rank = rank or rankFromText(plain:match("%((.-)%)"))
	end
	-- Teaching your pet a rank also means you know it.
	local new = noteLearned(name, rank)
	local petSaved = forPet and notePetLearned(name, rank)
	logLearn((forPet and "pet learned message: " or "learned message: ") .. msg:gsub("|", "||")
		.. " -> " .. tostring(name) .. " " .. tostring(rank)
		.. (petSaved and " (pet's copy updated)" or "")
		.. (new and " (saved as known)" or (TAMED_ABILITY[name or ""] and " (already known)" or " (not a tamed pet ability)")))
	if new or petSaved then afterLearned() end
end

-- /huntard trainingdebug -- what Huntard knows about the ranks YOU know, the
-- learn messages it saw this session, and (with Beast Training open) exactly
-- what the window gives addons.
function H.PetAbilities.TrainingDebug()
	local lines = {}
	local function add(s) lines[#lines + 1] = s end
	add("Ranks you know (saved for this character):")
	local names = {}
	for name in pairs(learnedRanks()) do names[#names + 1] = name end
	table.sort(names)
	for _, name in ipairs(names) do
		local ranks = {}
		for r in pairs(learnedRanks()[name]) do ranks[#ranks + 1] = r end
		table.sort(ranks)
		add("  " .. name .. ": " .. table.concat(ranks, ", "))
	end
	if #names == 0 then add("  none yet: open Beast Training once") end
	add("")
	if not learnPatterns then buildLearnPatterns() end
	add("Learn patterns:")
	for _, p in ipairs(learnPatterns) do add("  " .. p.key .. (p.pet and " (pet)" or "") .. ": " .. p.pat) end
	add("")
	add("This session:")
	for _, s in ipairs(learnLog) do add("  " .. s) end
	if #learnLog == 0 then add("  nothing seen yet") end
	add("")
	local open = ClassTrainerFrame and ClassTrainerFrame:IsShown()
	add("Trainer window open: " .. tostring(open) .. ", Beast Training: " .. tostring(isBeastTraining()))
	if C_Trainer and C_Trainer.GetTrainerType then
		local ok, kind = pcall(C_Trainer.GetTrainerType)
		add("C_Trainer.GetTrainerType(): " .. tostring(ok and kind) .. " (Pet = " .. tostring(Enum and Enum.TrainerType and Enum.TrainerType.Pet) .. ")")
	end
	if open then
		for i, line in ipairs(trainerLines()) do
			local okI, n, sub, kind = pcall(GetTrainerServiceInfo, i)
			add(string.format("  %d: %s rank %s (via %s) | raw: %s | %s | %s", i, tostring(line.name), tostring(line.rank),
				line.how, tostring(okI and n), tostring(okI and sub), tostring(okI and kind)))
		end
	end
	H.ShowCopyableText("Huntard Beast Training debug", table.concat(lines, "\n"))
end

function H.PetAbilities.Init()
	local learn = CreateFrame("Frame")
	learn:RegisterEvent("TRAINER_SHOW")
	learn:RegisterEvent("TRAINER_UPDATE")
	learn:RegisterEvent("CHAT_MSG_SYSTEM")
	learn:SetScript("OnEvent", function(_, event, msg)
		if event == "CHAT_MSG_SYSTEM" then
			pcall(onSystemMessage, msg)
		else
			pcall(readBeastTraining)
			pcall(readPetKnownInTrainer)
		end
	end)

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

	-- Pet memory: save the pet a moment after it's summoned, after it learns
	-- something (its bar changes), and after combat. The wait lets the pet
	-- bar fill in, and a burst of events saves only once.
	-- Teaching a new rank of an ability the pet already has doesn't change
	-- its bar, so Beast Training (trainer window) and spell changes save it
	-- too, right away as well as after the wait: you may stable the pet
	-- within the two seconds.
	local memory = CreateFrame("Frame")
	memory:RegisterUnitEvent("UNIT_PET", "player")
	memory:RegisterEvent("PET_BAR_UPDATE")
	memory:RegisterEvent("PLAYER_REGEN_ENABLED")
	memory:RegisterEvent("SPELLS_CHANGED")
	memory:RegisterEvent("TRAINER_UPDATE")
	memory:RegisterEvent("TRAINER_CLOSED")
	local saveQueued = false
	memory:SetScript("OnEvent", function(_, event)
		if event ~= "UNIT_PET" and event ~= "PLAYER_REGEN_ENABLED" then rememberPet() end
		if saveQueued then return end
		saveQueued = true
		C_Timer.After(2, function()
			saveQueued = false
			rememberPet()
		end)
	end)

	-- Abandoning a pet (the game's Abandon Pet confirmation calls
	-- PetAbandon) drops it from the list. Hooked after the call, while the
	-- pet is usually still readable; if not, the last pet saved is the one.
	if type(PetAbandon) == "function" then
		hooksecurefunc("PetAbandon", function()
			local family, name = UnitCreatureFamily("pet"), UnitName("pet")
			local key = (family and name) and petKey(name, family) or lastPetKey
			if not key then return end
			abandoned[key] = true
			roster()[key] = nil
			if listFrame and listFrame:IsShown() then refreshList() end
		end)
	end
end

-- /huntard stabledebug -- what this client tells addons about the stable,
-- to check before Huntard trusts it (e.g. dropping pets you no longer own,
-- or reading a stabled pet's abilities without summoning it). Open the
-- stable master's window first: the data may only be there while it's open.
function H.PetAbilities.StableDebug()
	local lines = {}
	local function add(s) lines[#lines + 1] = s end
	local function show(v, depth)
		if type(v) ~= "table" then return tostring(v) end
		if depth > 2 then return "{...}" end
		local parts = {}
		for k, val in pairs(v) do parts[#parts + 1] = tostring(k) .. "=" .. show(val, depth + 1) end
		table.sort(parts)
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	local function spellName(id)
		local ok, n, sub = pcall(function()
			local name, rank
			if C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(id) else name = (GetSpellInfo(id)) end
			if C_Spell and C_Spell.GetSpellSubtext then rank = C_Spell.GetSpellSubtext(id)
			elseif GetSpellSubtext then rank = GetSpellSubtext(id) end
			return name, rank
		end)
		if not ok then return "?" end
		return tostring(n) .. ((sub and sub ~= "") and (" (" .. sub .. ")") or "")
	end
	-- Spell ID lists (petAbilities, specAbilities, abilities), by name and rank,
	-- in slot order.
	local function addSpellList(label, list)
		if type(list) ~= "table" then return end
		local idx = {}
		for k in pairs(list) do idx[#idx + 1] = k end
		table.sort(idx, function(a, b) return tostring(a) < tostring(b) end)
		if type(idx[1]) == "number" then table.sort(idx) end
		add("    " .. label .. " (" .. #idx .. "):")
		for _, k in ipairs(idx) do add("      " .. tostring(list[k]) .. " = " .. spellName(list[k])) end
	end
	for _, fn in ipairs({ "GetActivePetList", "GetStabledPetList" }) do
		if C_StableInfo and C_StableInfo[fn] then
			local ok, list = pcall(C_StableInfo[fn])
			if ok and type(list) == "table" then
				add(fn .. "(): " .. #list .. " pet(s)")
				for _, p in ipairs(list) do
					add("  " .. tostring(p.name) .. " (" .. tostring(p.familyName) .. ", level " .. tostring(p.level)
						.. ") petNumber=" .. tostring(p.petNumber) .. " slotID=" .. tostring(p.slotID))
				end
			else
				add(fn .. "(): " .. (ok and tostring(list) or ("error " .. tostring(list))))
			end
		end
	end

	add("stable window open: " .. tostring(PetStableFrame and PetStableFrame:IsShown()))
	add("C_StableInfo: " .. tostring(C_StableInfo ~= nil) .. ", GetStablePetInfo (old): " .. tostring(GetStablePetInfo ~= nil))
	if C_StableInfo then
		local fns = {}
		for k, v in pairs(C_StableInfo) do if type(v) == "function" then fns[#fns + 1] = k end end
		table.sort(fns)
		add("C_StableInfo functions: " .. table.concat(fns, ", "))
	end
	for _, fn in ipairs({ "GetNumStableSlots", "GetNumStablePets" }) do
		local f = _G[fn] or (C_StableInfo and C_StableInfo[fn])
		if f then
			local ok, a, b = pcall(f)
			add(fn .. "(): " .. tostring(ok and a) .. " " .. tostring(ok and b or ""))
		end
	end
	add("")
	for i = 0, 25 do
		if C_StableInfo and C_StableInfo.GetStablePetInfo then
			local ok, info = pcall(C_StableInfo.GetStablePetInfo, i)
			if ok and info then
				add("C_StableInfo slot " .. i .. ": " .. show(info, 0))
				if type(info) == "table" then
					addSpellList("petAbilities", info.petAbilities)
					addSpellList("specAbilities", info.specAbilities)
					addSpellList("abilities", info.abilities)
				end
			elseif not ok then
				add("C_StableInfo slot " .. i .. ": error " .. tostring(info))
			end
		end
		if GetStablePetInfo then
			local ok, a, b, c, d, e = pcall(GetStablePetInfo, i)
			if ok and (a or b) then
				add("GetStablePetInfo(" .. i .. "): " .. table.concat({ tostring(a), tostring(b), tostring(c), tostring(d), tostring(e) }, " | "))
			end
		end
	end
	add("")
	add("Huntard's saved pets on this character:")
	for key, p in pairs(roster()) do
		add("  " .. key .. " level " .. tostring(p.level) .. ", last seen " .. date("%c", p.seen or 0))
	end
	H.ShowCopyableText("Huntard stable debug", table.concat(lines, "\n"))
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
	add("-- Pet spellbook --")
	local okB, err = pcall(function()
		local count
		if C_SpellBook and C_SpellBook.HasPetSpells then count = C_SpellBook.HasPetSpells()
		elseif _G.HasPetSpells then count = _G.HasPetSpells() end
		add("spell count: " .. tostring(count))
		for i = 1, (type(count) == "number" and count or 0) do
			local n, sub
			if C_SpellBook and C_SpellBook.GetSpellBookItemName and Enum and Enum.SpellBookSpellBank then
				n, sub = C_SpellBook.GetSpellBookItemName(i, Enum.SpellBookSpellBank.Pet)
			elseif _G.GetSpellBookItemName then
				n, sub = _G.GetSpellBookItemName(i, BOOKTYPE_PET or "pet")
			end
			add(string.format("  %d: %s | %s", i, isSecret(n) and "SECRET" or tostring(n), isSecret(sub) and "SECRET" or tostring(sub)))
		end
	end)
	if not okB then add("error: " .. tostring(err)) end

	add("")
	local petName = UnitName("pet")
	local key = family and petName and petKey(petName, family)
	local saved = key and roster()[key]
	add("-- Saved copy (" .. tostring(key) .. ") --")
	if saved and saved.ranks then
		for name, r in pairs(saved.ranks) do add("  " .. name .. " rank " .. tostring(r)) end
	else
		add("  none")
	end
	local mergedNames, mergedRanks = {}, {}
	for k, v in pairs(knownNames) do mergedNames[k] = v end
	for k, v in pairs(knownRanks) do mergedRanks[k] = v end
	mergeSaved(key, mergedNames, mergedRanks)

	add("")
	local abilities = FAMILY_ABILITIES[family or ""]
	if abilities then
		add("-- What the list uses (live + saved, highest rank) --")
		for _, ability in ipairs(abilities) do
			local need = petLevel and rankNeeded(ability, petLevel, mergedNames, mergedRanks)
			add(string.format("  %s: has=%s rank=%s -> %s", ability.name, tostring(mergedNames[ability.name]),
				tostring(mergedRanks[ability.name]), need and ("asks for rank " .. need) or "nothing to ask"))
		end
		add("")
		add("-- Comparison against known table for family " .. family .. " --")
		for _, ability in ipairs(abilities) do
			local unlockedRank = petLevel and highestUnlockedRank(ability, petLevel) or 0
			local reminderState = dbState()[popupKey(family, ability.name)]
			add(string.format("%s (%s): unlockedRank=%d knownInActionBar=%s detectedRank=%s reminderState=%s",
				ability.name, ability.method, unlockedRank,
				tostring(knownNames[ability.name]), tostring(knownRanks[ability.name]),
				reminderState and (reminderState.dismissed and "DISMISSED permanently" or "snoozed until " .. date("%c", snoozeEnds(reminderState) or 0)) or "none (never shown/responded to)"))
		end
	else
		add("No ability table sourced yet for family: " .. tostring(family))
	end

	H.ShowCopyableText("Huntard pet ability debug", table.concat(lines, "\n"))
end
-- ---------------------------------------------------------------------------
-- Growl in dungeons. In a group dungeon the tank holds aggro, so your pet's
-- Growl should be off; out in the world you want it back on. A plain alert
-- in the alert row, once each way (you flip Growl yourself):
--   entering a group dungeon with Growl on   -> Growl icon, "OFF"
--   leaving the dungeon alive with Growl off -> greyed Growl icon, "ON"
-- Each stays until you flip Growl that way or click it away (at most 60
-- seconds), then fades. Dying and running back as a ghost
-- counts as the same visit (no alert either way), and so do /reload and
-- logging in. Nothing out in the world.
-- ---------------------------------------------------------------------------
H.GrowlAlert = H.GrowlAlert or {}
local G = H.GrowlAlert

local GROWL_SPELL = 2649 -- Growl rank 1; only used for its (localized) name
local SHOW_FOR = 5       -- seconds at full strength (the test)
local STAY_FOR = 60      -- a real alert stays till you flip Growl or click it, at most this long
local FADE_FOR = 1       -- then fades out over this long

local alert -- { mode = "off"|"on", texture, shownAt } while showing

local function growlName()
	local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(GROWL_SPELL)
	if not n and _G.GetSpellInfo then n = _G.GetSpellInfo(GROWL_SPELL) end
	return n or "Growl"
end

local function isSecret(v)
	return _G.issecretvalue and _G.issecretvalue(v)
end

-- Growl on the pet bar: slot, icon, autocast allowed, autocast on (nil when
-- there's no pet, no Growl, or the game won't say).
local function findGrowl()
	if not UnitExists("pet") then return nil end
	local want = growlName()
	for i = 1, (NUM_PET_ACTION_SLOTS or 10) do
		local ok, name, texture, isToken, _, allowed, enabled = pcall(GetPetActionInfo, i)
		if ok and name and not isSecret(name) then
			if isToken then name = _G[name] or name end
			if name == want then
				if isSecret(allowed) or isSecret(enabled) then return i, texture, nil, nil end
				return i, texture, allowed, enabled
			end
		end
	end
end

-- mode "off": Growl is on, say turn it off. mode "on": the reverse.
-- force: show it even if Growl is already the way the alert asks (the test).
function G.Show(mode, force)
	local slot, texture, allowed, enabled = findGrowl()
	if not slot then return false, "no pet with Growl on its bar" end
	if not force then
		if allowed == nil or enabled == nil then return false, "Growl's autocast can't be read" end
		if not allowed then return false, "Growl can't autocast" end
		if mode == "off" and not enabled then return false, "Growl is already off" end
		if mode == "on" and enabled then return false, "Growl is already on" end
	end
	alert = { mode = mode, texture = texture, shownAt = GetTime(), stay = force and SHOW_FOR or STAY_FOR }
	return true
end

-- AlertCluster provider.
function G.GetStatus()
	if not alert then return nil end
	local now = GetTime()
	local age = now - alert.shownAt
	-- Gone once you've flipped Growl the way it asks (checked twice a second).
	if alert.stay > SHOW_FOR and age < alert.stay and now - (alert.checkedAt or 0) >= 0.5 then
		alert.checkedAt = now
		local slot, _, _, enabled = findGrowl()
		if slot and enabled ~= nil and enabled == (alert.mode == "on") then
			alert.stay = math.max(SHOW_FOR, age) -- fade out from here
			alert.shownAt = now - alert.stay
			age = alert.stay
		end
	end
	if age >= alert.stay + FADE_FOR then
		alert = nil
		return nil
	end
	local off = alert.mode == "off"
	return {
		texture = alert.texture,
		label = off and "OFF" or "ON",
		desaturate = not off,
		alpha = age > alert.stay and (1 - (age - alert.stay) / FADE_FOR) or 1,
		tooltip = (off and "In a dungeon: turn your pet's Growl off (the tank holds aggro)."
			or "Out of the dungeon: turn your pet's Growl back on.") .. "\nClick to dismiss.",
		onClick = function() alert = nil end, -- leave Growl as it is
	}
end

local function inGroupDungeon()
	local inInstance, kind = IsInInstance()
	return inInstance and (kind == "party" or kind == "raid")
end

-- The last few loading-screen decisions, for /huntard growltest (kept across
-- reloads, so you can check after the fact why an alert did or didn't show).
local function logDecision(text)
	local s = H.db.growl
	s.log = s.log or {}
	local inInstance, kind = IsInInstance()
	local name = GetInstanceInfo()
	table.insert(s.log, 1, string.format("%s  %s  [instance=%s type=%s name=%s group=%s dead=%s]",
		date("%m-%d %H:%M:%S"), text, tostring(inInstance), tostring(kind), tostring(name),
		tostring(IsInGroup()), tostring(UnitIsDeadOrGhost("player"))))
	while #s.log > 12 do table.remove(s.log) end
end

local function show(mode)
	local ok, why = G.Show(mode)
	return ok and ("showed \"" .. mode:upper() .. "\" alert") or ("no \"" .. mode:upper() .. "\" alert: " .. tostring(why))
end

-- Each loading screen: did we just walk in, or just walk out?
local function onWorld(isLogin, isReload)
	local s = H.db.growl
	local how = isLogin and " (login)" or isReload and " (reload)" or ""
	if inGroupDungeon() then
		local here = GetInstanceInfo()
		local same = s.dungeon == here -- ghost run back, /reload, relog
		s.dungeon = here
		if same then return logDecision("in dungeon, same visit" .. how .. ": no alert") end
		if isLogin or isReload then return logDecision("in dungeon" .. how .. ": no alert") end
		if not s.enabled then return logDecision("entered dungeon: alerts switched off") end
		if not IsInGroup() then return logDecision("entered dungeon solo: no alert") end
		logDecision("entered dungeon: " .. show("off"))
	else
		if not s.dungeon then return logDecision("outside, no dungeon visit remembered" .. how) end
		if UnitIsDeadOrGhost("player") then return logDecision("outside as a ghost: visit continues") end
		s.dungeon = nil
		if isLogin or isReload then return logDecision("outside" .. how .. ": visit over, no alert") end
		if not s.enabled then return logDecision("left dungeon: alerts switched off") end
		logDecision("left dungeon: " .. show("on"))
	end
end

function G.Init()
	local ev = CreateFrame("Frame")
	ev:RegisterEvent("PLAYER_ENTERING_WORLD")
	ev:RegisterEvent("PLAYER_UNGHOST")
	ev:SetScript("OnEvent", function(_, event, isLogin, isReload)
		if event == "PLAYER_ENTERING_WORLD" then
			-- the pet bar fills in a moment after a loading screen
			C_Timer.After(3, function() pcall(onWorld, isLogin, isReload) end)
		elseif event == "PLAYER_UNGHOST" then
			-- Came back to life outside the dungeon (spirit healer) instead
			-- of running back in: that visit is over.
			C_Timer.After(5, function()
				if H.db.growl.dungeon and not inGroupDungeon() and not UnitIsDeadOrGhost("player") then
					pcall(onWorld, false, false)
				end
			end)
		end
	end)
end

-- /huntard growltest: shows the alert right now (whichever fits Growl's
-- current state) and what the game says about Growl.
function G.Test()
	local lines = { "Huntard Growl test " .. date("%Y-%m-%d %H:%M") }
	local function add(s) lines[#lines + 1] = s end
	add("Growl's name here: " .. tostring(growlName()))
	add("pet: " .. tostring(UnitExists("pet")))
	local slot, texture, allowed, enabled = findGrowl()
	add("Growl on pet bar: slot " .. tostring(slot) .. ", icon " .. tostring(texture))
	add("autocast allowed: " .. tostring(allowed) .. ", autocast on: " .. tostring(enabled))
	local inInstance, kind = IsInInstance()
	add("in instance: " .. tostring(inInstance) .. " (" .. tostring(kind) .. "), in group: " .. tostring(IsInGroup()))
	add("remembered dungeon visit: " .. tostring(H.db.growl.dungeon) .. ", alerts on: " .. tostring(H.db.growl.enabled))
	add("")
	add("Last loading screens (newest first):")
	for _, line in ipairs(H.db.growl.log or {}) do add("  " .. line) end
	if not (H.db.growl.log and H.db.growl.log[1]) then add("  (none yet)") end
	local mode = enabled and "off" or "on"
	local ok, why = G.Show(mode, true)
	add("")
	add(ok and ("Showing the \"" .. mode:upper() .. "\" alert now, for 5 seconds.")
		or ("Couldn't show the alert: " .. tostring(why)))
	H.ShowCopyableText("Huntard Growl test", table.concat(lines, "\n"))
end

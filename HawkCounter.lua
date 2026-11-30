-- Huntard: HawkCounter.lua
-- Summon Hawk in the alert cluster: the purple bird icon (Spell_Shadow_BurningSpirit, the player's pick) with
--   * the number of hawks out in a gold-ringed badge, top-right (like a phone notification)
--   * a bar under it: time left on the hawk that goes next
--   * the classic cooldown clock over it: Summon Hawk's cooldown, which
--     Arcane Shot shares
--
-- Shows (the player's rules, 2026-11-29):
--   * hawks out, in or out of combat
--   * no hawks, in combat: badge "0" (and the clock if it's running)
--   * no hawks, out of combat: nothing
--
-- HAWKS: timed from your own casts (UNIT_SPELLCAST_SUCCEEDED, readable in
-- combat), not read from the game: each cast is a hawk for 18 s; up to 2 at
-- once, and a cast with 2 out replaces the one with the least time left. A
-- hawk killed early still counts until its 18 s run out.
--
-- CLOCK: spell cooldowns are secret in combat on this client, so Huntard
-- hands them to a Cooldown frame without reading them, trying in order:
--   1. "duration": C_Spell.GetSpellCooldownDuration -> SetCooldownFromDurationObject
--   2. "secret":   C_Spell.GetSpellCooldown values straight into SetCooldown
--   3. "timed":    from the cast, with the cooldown length learned the last
--                  time it was readable (out of combat)
-- /huntard hawkdebug says which one is working.

local H = Huntard
H.HawkCounter = H.HawkCounter or {}
local C = H.HawkCounter

local SPELL = "Summon Hawk"
local SHARED = { [SPELL] = true, ["Arcane Shot"] = true } -- one shared cooldown
local LIFETIME = 18
local MAX_HAWKS = 2

local ICON = "Interface/Icons/Spell_Shadow_BurningSpirit" -- the purple bird (Burning Spirit, Dive): the player's pick

local hawks = {} -- expiry times (GetTime()), one per hawk
local clock
local lastCast -- GetTime() of the last Summon Hawk / Arcane Shot
local method, lastError = nil, nil

local function isSecret(v)
	return _G.issecretvalue and _G.issecretvalue(v) or false
end

local function spellInfo()
	return C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(SPELL)
end

local function known()
	local info = spellInfo()
	return info ~= nil
end

local function prune(now)
	for i = #hawks, 1, -1 do
		if hawks[i] <= now then table.remove(hawks, i) end
	end
end

-- ---------------------------------------------------------------------------
-- The cooldown clock
-- ---------------------------------------------------------------------------

local function cooldownSpell()
	local info = spellInfo()
	return info and info.spellID
end

-- Out of combat the cooldown is readable: remember its length for "timed".
local function learnLength(spellID)
	local ok, cd = pcall(C_Spell.GetSpellCooldown, spellID)
	if not ok or type(cd) ~= "table" or isSecret(cd.duration) then return end
	if type(cd.duration) == "number" and cd.duration > 1.6 then -- more than the global cooldown
		H.db.hawkCooldown = cd.duration
	end
end

local function updateClock()
	local spellID = cooldownSpell()
	if not (clock and spellID) then return end
	learnLength(spellID)

	if C_Spell.GetSpellCooldownDuration and clock.SetCooldownFromDurationObject then
		local ok, err = pcall(function()
			clock:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(spellID))
		end)
		if ok then method = "duration" return end
		lastError = "duration: " .. tostring(err)
	end

	local ok, err = pcall(function()
		local cd = C_Spell.GetSpellCooldown(spellID)
		clock:SetCooldown(cd.startTime, cd.duration)
	end)
	if ok then method = "secret" return end
	lastError = (lastError and (lastError .. " | ") or "") .. "secret: " .. tostring(err)

	if lastCast and H.db.hawkCooldown then
		method = "timed"
		clock:SetCooldown(lastCast, H.db.hawkCooldown)
	else
		method = "none (cooldown length not learned yet: cast it once out of combat)"
	end
end

-- ---------------------------------------------------------------------------
-- For AlertCluster
-- ---------------------------------------------------------------------------

function C.GetStatus()
	local now = GetTime()
	prune(now)
	if #hawks == 0 then
		if not (InCombatLockdown() and known()) then return nil end
		return { texture = ICON, badge = "0", clock = clock }
	end
	local first = hawks[1]
	for _, t in ipairs(hawks) do first = math.min(first, t) end
	local left = first - now
	return { texture = ICON, badge = tostring(#hawks), clock = clock,
		bar = { value = left, max = LIFETIME, text = tostring(math.ceil(left)) } }
end

local function onCast(spellID)
	local ok, name = pcall(function() return C_Spell.GetSpellName(spellID) end)
	if not ok or not SHARED[name] then return end
	lastCast = GetTime()
	C_Timer.After(0.1, updateClock) -- once the cooldown has started
	if name ~= SPELL then return end
	local now = GetTime()
	prune(now)
	if #hawks >= MAX_HAWKS then
		-- Replaces the hawk with the least time left.
		local oldest = 1
		for i, t in ipairs(hawks) do if t < hawks[oldest] then oldest = i end end
		table.remove(hawks, oldest)
	end
	hawks[#hawks + 1] = now + LIFETIME
end

-- /huntard hawkdebug
function C.Debug()
	local lines = {
		"spell: " .. tostring(cooldownSpell()) .. " (" .. SPELL .. ")",
		"clock method: " .. tostring(method or "not tried yet: cast Summon Hawk or Arcane Shot"),
		"last error: " .. tostring(lastError),
		"learned cooldown length: " .. tostring(H.db.hawkCooldown),
		"in combat: " .. tostring(InCombatLockdown()),
		"hawks out: " .. #hawks,
	}
	H.ShowCopyableText("Huntard hawk check", table.concat(lines, "\n"))
end

function C.Init()
	clock = CreateFrame("Cooldown", nil, UIParent, "CooldownFrameTemplate")
	clock:SetHideCountdownNumbers(true)
	clock:SetDrawEdge(true)
	local events = CreateFrame("Frame")
	events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	events:RegisterEvent("SPELL_UPDATE_COOLDOWN")
	events:SetScript("OnEvent", function(_, event, _, _, spellID)
		if event == "SPELL_UPDATE_COOLDOWN" then
			if lastCast then updateClock() end
		else
			onCast(spellID)
		end
	end)
end

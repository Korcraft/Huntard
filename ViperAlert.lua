-- Huntard: ViperAlert.lua
-- Viper Sting drains the target's mana and gives it to you. It is the one
-- sting with a cooldown (15 s) and its debuff is short (8 s), so it has its
-- own alerts:
--
--   1. CAST IT: the plain Viper Sting icon, while ALL of these hold:
--        - your mana is at or below the threshold (the /huntard slider)
--        - your target is an enemy that uses mana (it would be wasted otherwise)
--        - Viper Sting is off cooldown, and not already ticking on the target
--      Shows and hides the moment your mana crosses the threshold.
--   2. ON THE TARGET: the icon with an 8-second countdown from your cast,
--      while you target the mob you stung. Timed from the cast, so a miss
--      or immune counts down too: Huntard can't tell a hit from a miss on
--      this client (sting log, 28 Nov 2026: nothing about the debuff
--      reaches Lua). Switch target and it goes; switch back and it returns.
--   3. COOLDOWN: the icon with "CD" on it counting the last 3 seconds of
--      the cooldown, whoever you're targeting.
--
-- 2 and 3 are ordinary cluster alerts (GetStatus). 1 can't be: your current
-- mana is SECRET in combat (/huntard manadebug, 28 Nov 2026; max mana is
-- readable), so Lua can never ask "is it below the threshold?". It works like
-- the Mend Pet icon (PetHealth.lua): mana is handed straight to a hidden
-- StatusBar whose range is [alert, alert + 1], and the icon sits in the bar's
-- UNFILLED part, so the game reveals it at the alert number or less. Lua
-- never knows whether it's showing, so it sits in the row's next free spot,
-- like the game-drawn countdowns (AlertCluster -> PlaceAt).
--
-- The cooldown is NOT read from the game either (spell cooldowns are secret
-- in combat, /huntard traptest 26 Nov 2026): it runs from your cast
-- (UNIT_SPELLCAST_SUCCEEDED), which fires for a miss too.

local H = Huntard
H.ViperAlert = H.ViperAlert or {}

-- SWITCHED OFF (2026-12-02): on Forever, Viper Sting drains the target's mana
-- but gives the hunter nothing (player tested on a mana-using mob; the tooltip
-- only says "draining 616 mana over 8 sec"). Everything below is kept intact:
-- if the server ever makes it restore mana, set this to true and the alerts,
-- the settings slider and /huntard viperlow / vipertest all come back.
-- Sting tracking (SerpentSting.lua) still knows Viper Sting either way.
local ENABLED = false
H.ViperAlert.ENABLED = ENABLED

local VIPER_STING_NAME = "Viper Sting"
local VIPER_STING_SPELL_ID = 3034 -- rank 1
local VIPER_STING_FALLBACK_ICON = "Interface\\Icons\\Ability_Hunter_AimedShot"
local COOLDOWN = 15 -- seconds, all ranks (per the player, on Forever)
local DURATION = 8 -- the debuff (per the player)
local CD_WARN = 3 -- the cooldown alert's last seconds
local SIZE = 48
local TEST_SECONDS = 30
local MIN_THRESHOLD, MAX_THRESHOLD = 1, 99
local POWER_MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0

local viperIcon
local viperKnown = false
local lastCast -- GetTime() of your last Viper Sting cast
local testUntil -- /huntard vipertest: show the cast-it icon whatever else holds
local castFrame, castGate, gateMana -- the cast-it icon and its gate

local function isSecret(value)
	return _G.issecretvalue and _G.issecretvalue(value) or false
end

local function getSpellInfoCompat(identifier)
	if _G.GetSpellInfo then
		return _G.GetSpellInfo(identifier)
	end
	if C_Spell and C_Spell.GetSpellInfo then
		local info = C_Spell.GetSpellInfo(identifier)
		if info then return info.name, nil, info.iconID, info.spellID end
	end
	return nil
end

-- Modernized compat: C_SpellBook.IsSpellKnown, falling back to
-- IsPlayerSpell -- confirmed real pattern via Questie's own
-- QuestieCompat.IsSpellKnown on this client.
local function isSpellKnownCompat(spellId)
	if not spellId then return false end
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		return C_SpellBook.IsSpellKnown(spellId)
	end
	if _G.IsPlayerSpell then
		return _G.IsPlayerSpell(spellId)
	end
	return false
end

-- Checks rank 1 and whichever rank the name resolves to. Re-checked until
-- known, so learning it needs no reload.
local function knowsViperSting()
	if viperKnown then return true end
	local _, _, icon, fourth, _, _, seventh = getSpellInfoCompat(VIPER_STING_NAME)
	if icon then viperIcon = icon end
	local resolvedId = seventh or fourth
	viperKnown = (isSpellKnownCompat(VIPER_STING_SPELL_ID) or isSpellKnownCompat(resolvedId)) and true or false
	return viperKnown
end

local function icon()
	return viperIcon or VIPER_STING_FALLBACK_ICON
end

-- Seconds of cooldown left, or nil when Viper Sting is ready.
local function cooldownLeft()
	if not lastCast then return nil end
	local left = COOLDOWN - (GetTime() - lastCast)
	if left <= 0 then
		lastCast = nil
		return nil
	end
	return left
end

-- Seconds left of your Viper Sting on the current target (by cast timing), or nil.
local function onTarget()
	local sting, remaining = H.SerpentSting.GetTargetSting()
	if sting == VIPER_STING_NAME then return math.min(remaining, DURATION) end
	return nil
end

-- True when the target is an enemy that uses mana. UnitPowerType("target")
-- is readable in combat (sting log, 28 Nov 2026); unreadable = no.
local function targetUsesMana()
	if not H.Range.HasFightableTarget() then return false end
	local ok, powerType = pcall(UnitPowerType, "target")
	return ok and not isSecret(powerType) and powerType == POWER_MANA
end

-- The mana number the cast-it icon shows at, or nil if max mana is unreadable.
local function alertMana()
	local ok, maxMana = pcall(UnitPowerMax, "player", POWER_MANA)
	if not ok or isSecret(maxMana) or type(maxMana) ~= "number" or maxMana <= 0 then return nil end
	return math.floor(maxMana * H.db.viperAlert.lowThreshold / 100)
end

-- ---------------------------------------------------------------------------
-- Alerts 2 and 3: ordinary cluster statuses (AlertIcon -> AlertCluster)
-- ---------------------------------------------------------------------------

function H.ViperAlert.GetStatus()
	if not ENABLED or not knowsViperSting() then return nil end
	local left = onTarget()
	if left then
		return { texture = icon(), countdown = left, cooldownWindow = DURATION }
	end
	left = cooldownLeft()
	if left and left <= CD_WARN then
		return { texture = icon(), countdown = left, cooldownWindow = CD_WARN, label = "CD" }
	end
	return nil
end

-- ---------------------------------------------------------------------------
-- Alert 1: the cast-it icon, revealed by the game through the mana gate
-- ---------------------------------------------------------------------------

-- Whether the cast-it icon is in play (its mana condition still to come).
local function armed()
	if testUntil then
		if GetTime() < testUntil then return true end
		testUntil = nil
	end
	return knowsViperSting() and not cooldownLeft() and not onTarget() and targetUsesMana()
end

function H.ViperAlert.IsArmed()
	return castFrame ~= nil and armed()
end

-- Called by AlertCluster every layout: x is this icon's spot in the row.
function H.ViperAlert.PlaceAt(anchor, x)
	if not castFrame then return end
	local alert = armed() and alertMana()
	if not alert then
		castFrame:Hide()
		return
	end
	local size = SIZE * H.db.alertCluster.scale
	castFrame:SetSize(size, size)
	castFrame:ClearAllPoints()
	castFrame:SetPoint("CENTER", anchor, "CENTER", x, 0)
	castFrame.icon:SetTexture(icon())
	if alert ~= gateMana then
		gateMana = alert
		castGate:SetMinMaxValues(alert, alert + 1)
	end
	-- May be a secret value: only passed through to the widget, never read.
	local ok, mana = pcall(UnitPower, "player", POWER_MANA)
	castGate:SetValue(ok and mana or (alert + 1))
	castFrame:Show()
end

local function initCastIcon()
	castFrame = CreateFrame("Frame", "HuntardViperStingAlert", UIParent)
	castFrame:SetSize(SIZE, SIZE)
	castFrame:SetFrameStrata("MEDIUM")
	castFrame:SetFrameLevel(20)

	castGate = CreateFrame("StatusBar", nil, castFrame)
	castGate:SetAllPoints()
	castGate:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
	castGate:SetStatusBarColor(0, 0, 0, 0)
	castGate:SetMinMaxValues(0, 1)
	castGate:SetValue(1)

	-- The unfilled part of the bar: the whole icon at the alert number or
	-- less, nothing above it.
	local reveal = CreateFrame("Frame", nil, castGate)
	reveal:SetClipsChildren(true)
	reveal:SetPoint("TOPLEFT", castGate:GetStatusBarTexture(), "TOPRIGHT")
	reveal:SetPoint("BOTTOMRIGHT", castGate, "BOTTOMRIGHT")

	local content = CreateFrame("Frame", nil, reveal)
	content:SetAllPoints(castFrame)
	local tex = content:CreateTexture(nil, "ARTWORK")
	tex:SetAllPoints()
	castFrame.icon = tex
	tex:SetTexture(icon())

	castFrame:Hide()
end

-- ---------------------------------------------------------------------------
-- Settings and tests
-- ---------------------------------------------------------------------------

function H.ViperAlert.SetLowThreshold(pct)
	pct = math.max(MIN_THRESHOLD, math.min(MAX_THRESHOLD, math.floor(pct)))
	H.db.viperAlert.lowThreshold = pct
	return pct
end

-- /huntard vipertest: for TEST_SECONDS, the cast-it icon ignores everything
-- but your mana, so the gate can be checked before you know Viper Sting.
function H.ViperAlert.Test()
	if not ENABLED then
		print("|cff33ff99Huntard|r Viper Sting alerts are switched off: on this server Viper Sting doesn't give you mana.")
		return
	end
	testUntil = GetTime() + TEST_SECONDS
	local alert = alertMana()
	print("|cff33ff99Huntard|r Viper Sting icon test for " .. TEST_SECONDS .. " s: it shows while your mana is at or below "
		.. H.db.viperAlert.lowThreshold .. "%" .. (alert and (" (" .. alert .. " mana)") or "") .. ", target or not.")
end

-- /huntard manadebug: whether mana is readable right now, and the alert's state.
function H.ViperAlert.DebugMana()
	local function describe(ok, value)
		if not ok then return "error" end
		if isSecret(value) then return "BLOCKED (secret)" end
		return tostring(value)
	end
	local okMax, maxMana = pcall(UnitPowerMax, "player", POWER_MANA)
	local okMana, mana = pcall(UnitPower, "player", POWER_MANA)
	local okType, powerType = pcall(UnitPowerType, "target")
	local left = cooldownLeft()
	local lines = {
		"in combat: " .. tostring(UnitAffectingCombat("player") and true or false)
			.. ", in instance: " .. tostring(IsInInstance() and true or false),
		"current mana: " .. describe(okMana, mana) .. "  max mana: " .. describe(okMax, maxMana),
		"cast-it icon at or below: " .. tostring(H.db.viperAlert.lowThreshold) .. "% = "
			.. tostring(alertMana() or "?") .. " mana (the game decides; Lua can't read current mana in combat)",
		"target power type: " .. (UnitExists("target") and describe(okType, powerType) or "no target")
			.. " (0 = mana)  uses mana: " .. tostring(targetUsesMana()),
		"Viper Sting known: " .. tostring(knowsViperSting()) .. "  cast-it icon in play: " .. tostring(armed()),
		"on target: " .. (onTarget() and string.format("%.1f s left", onTarget()) or "no")
			.. "  cooldown: " .. (left and string.format("%.1f s left", left) or "ready"),
	}
	H.ShowCopyableText("Huntard mana check", table.concat(lines, "\n"))
end

function H.ViperAlert.Init()
	if not ENABLED then return end -- no frames, no events: PlaceAt/IsArmed stay inert
	local _, _, spellIcon = getSpellInfoCompat(VIPER_STING_SPELL_ID)
	viperIcon = spellIcon
	initCastIcon()

	local ev = CreateFrame("Frame")
	pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	ev:SetScript("OnEvent", function(_, _, _, _, spellId)
		if isSecret(spellId) then return end
		local name
		if C_Spell and C_Spell.GetSpellName then
			local ok, n = pcall(C_Spell.GetSpellName, spellId)
			if ok and not isSecret(n) then name = n end
		elseif _G.GetSpellInfo then
			local ok, n = pcall(_G.GetSpellInfo, spellId)
			if ok and not isSecret(n) then name = n end
		end
		if name == VIPER_STING_NAME then lastCast = GetTime() end
	end)
end

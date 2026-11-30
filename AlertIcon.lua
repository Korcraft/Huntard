-- Huntard: AlertIcon.lua
-- No longer owns a frame of its own -- see AlertCluster.lua, which draws
-- and positions every icon-style alert (this one, plus PetHealth.lua)
-- relative to one shared, player-placed anchor point instead of each
-- having its own independently-positioned window.
--
-- This file decides WHAT the two non-pet cluster slots show right now:
--   Sting slot:
--     (The sting countdown used to be here; the game draws it now, see
--     StingTimer.lua.)
--     Viper Sting (ViperAlert.lua): its 8 s countdown on the target, or the
--        "CD" 3-2-1 as its cooldown ends. (Its low-mana "cast it" icon is
--        revealed by the game, so it sits after the row: AlertCluster.)
--   Aspect slot (AspectAlert.lua) -- one state at a time: the "NO ASPECT"
--   icon, the travel aspect's own icon (Cheetah/Pack), or the generic
--   "ASPECT" icon if a different aspect than your preferred one is live.

local H = Huntard
H.AlertIcon = H.AlertIcon or {}

local NO_ASPECT_TEXTURE = "Interface/AddOns/Huntard/Textures/NoAspect.png"
local ASPECT_WARNING_TEXTURE = "Interface/AddOns/Huntard/Textures/Aspect.png"

-- Returns a display status table, or nil if nothing to show:
--   { texture = ..., countdown = secondsRemaining, cooldownWindow = windowSeconds }
--   { texture = ... } -- Viper Sting low-mana icon
-- The sting countdowns on your target are drawn by the game (StingTimer.lua).
function H.AlertIcon.GetStingStatus()
	return H.ViperAlert.GetStatus()
end

-- Returns { texture = ... }, or nil if nothing to show.
function H.AlertIcon.GetAspectStatus()
	local aspectStatus, aspectIcon = H.AspectAlert.GetStatus()
	if not aspectStatus then return nil end
	if aspectStatus == "travel" then
		return { texture = aspectIcon }
	elseif aspectStatus == "wrong" then
		return { texture = ASPECT_WARNING_TEXTURE }
	end
	return { texture = NO_ASPECT_TEXTURE } -- "none"
end

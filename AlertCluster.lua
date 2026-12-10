-- Huntard: AlertCluster.lua
-- A single shared anchor point for all the square icon-style alerts
-- (Serpent Sting / Viper / aspect via AlertIcon.lua, and pet health via
-- PetHealth.lua) instead of each owning its own independently-positioned
-- window. You drag ONE point into place; when only one alert is active it
-- appears centered exactly there, and when more than one is active at the
-- same time they fan out symmetrically around that same center point --
-- e.g. two active alerts show side-by-side, straddling the center --
-- rather than stacking in separate spots you'd have to manage individually.
--
-- AlertIcon.lua and PetHealth.lua no longer own any visible frame
-- themselves -- they only expose a GetDisplayStatus() query (what to show
-- right now, as a plain table, or nil) and this file owns every actual
-- visual and the layout math. New icon-style alerts added later just need
-- to be added to the PROVIDERS list below to join the same cluster.

local H = Huntard
H.AlertCluster = H.AlertCluster or {}

local ICON_SIZE = 48
local GAP = 10 -- pixels between adjacent icons at scale 1.0

-- Providers. The row is in the order alerts APPEARED: a new alert takes the
-- next slot to the right, and one that goes leaves its slot to the rest
-- (the player's choice: "the next alert should always take the next slot,
-- whatever order they appear in"). This list only breaks ties between alerts
-- that appear in the same moment. After them come the countdowns the game
-- draws (stings, then Freezing Trap), which Lua can't see showing, so they
-- simply take the next free spots (see the end of layout). Each returns a
-- display status table or nil:
--   { texture = ... } -- plain icon
--   any icon status may add label = "CD" -- short text across the top
--   any icon status may add badge = "2" -- notification badge (gold ring), top-right corner
--   any icon status may add bar = { value, max, text } -- thin bar under the icon
--   any icon status may add clock = cooldownFrame -- the provider's own Cooldown frame over the icon
--   any icon status may add desaturate = true -- greyed icon
--   any status may add alpha = 0..1 -- see-through (fading out)
--   { texture = ..., countdown = secondsRemaining, cooldownWindow = windowSeconds } -- icon + countdown + swipe
--   { text = "...", textColor = {r,g,b} } -- plain text, no icon
--   { portrait = "unit", slash = true } -- that unit's own 3D portrait, optionally with a red diagonal slash over it
--   { overlay = frame } -- holds the slot and pins the provider's own frame to it
--   { holder = frame } -- an ordinary slot that draws nothing itself; pins the provider's frame to it (Freezing Trap)
local PROVIDERS = {
	function() return H.AlertIcon and H.AlertIcon.GetStingStatus and H.AlertIcon.GetStingStatus() end,
	function() return H.AlertIcon and H.AlertIcon.GetAspectStatus and H.AlertIcon.GetAspectStatus() end,
	function() return H.PetHealth and H.PetHealth.GetHappinessStatus and H.PetHealth.GetHappinessStatus() end,
	function() return H.PetHealth and H.PetHealth.GetDisplayStatus and H.PetHealth.GetDisplayStatus() end,
	function() return H.HawkCounter and H.HawkCounter.GetStatus and H.HawkCounter.GetStatus() end,
	function() return H.GrowlAlert and H.GrowlAlert.GetStatus and H.GrowlAlert.GetStatus() end,
}

local anchor
local pool = {} -- reusable slot frames, grown as needed

local function applyLockState()
	anchor:EnableMouse(not H.db.locked)
	anchor:EnableMouseWheel(not H.db.locked) -- locked: no resizing, and the wheel zooms the camera again
	anchor.bg:SetShown(not H.db.locked)
end

function H.AlertCluster.Refresh()
	if not anchor then return end
	anchor:ClearAllPoints()
	anchor:SetPoint("CENTER", UIParent, "CENTER", H.db.alertCluster.x, H.db.alertCluster.y)
	local size = ICON_SIZE * H.db.alertCluster.scale
	anchor:SetSize(size, size)
	applyLockState()
end

local function createSlotFrame()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetFrameStrata("MEDIUM")

	f.bg = f:CreateTexture(nil, "BACKGROUND")
	f.bg:SetAllPoints()
	f.bg:SetColorTexture(0, 0, 0, 0.35)

	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetAllPoints()

	-- Real Blizzard cooldown-swipe widget (CooldownFrameTemplate, confirmed
	-- real via Questie's own TrackerItemButton.lua using this exact
	-- CreateFrame call) -- only driven when a provider supplies a countdown.
	f.cooldownSwipe = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
	f.cooldownSwipe:SetAllPoints(f.icon)
	f.cooldownSwipe:SetHideCountdownNumbers(true) -- Blizzard's own number would double up with our countdown fontstring

	f.countdown = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	f.countdown:SetPoint("BOTTOM", f, "BOTTOM", 0, 2)
	f.countdown:SetTextColor(1, 1, 1, 1)

	-- Short tag across the top of an icon (Viper Sting's "CD").
	f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	f.label:SetPoint("TOP", f, "TOP", 0, -2)
	f.label:SetTextColor(1, 0.82, 0, 1)
	f.label:Hide()

	-- Notification badge in the top-right corner (the hawk count): a white
	-- number in a thin gold ring on a dark disc. Its own frame, above the
	-- cooldown swipe.
	f.badge = CreateFrame("Frame", nil, f)
	f.badge:SetFrameLevel(f.cooldownSwipe:GetFrameLevel() + 2)
	local function disc(layer, sublevel, r, g, b, a)
		local t = f.badge:CreateTexture(nil, layer, nil, sublevel)
		t:SetColorTexture(r, g, b, a)
		local mask = f.badge:CreateMaskTexture()
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		mask:SetAllPoints(t)
		t:AddMaskTexture(mask)
		return t
	end
	f.badge.ring = disc("ARTWORK", 0, 1, 0.82, 0, 1)
	f.badge.ring:SetAllPoints()
	f.badge.circle = disc("ARTWORK", 1, 0, 0, 0, 0.85)
	f.badge.text = f.badge:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	-- Fills the badge and centres the digit in it both ways (a bare CENTER
	-- anchor left it off-centre in the ring).
	f.badge.text:SetAllPoints()
	f.badge.text:SetJustifyH("CENTER")
	f.badge.text:SetJustifyV("MIDDLE")
	f.badge.text:SetTextColor(1, 1, 1, 1)
	f.badge:Hide()

	-- A thin bar under the icon (the next hawk's time left), with its seconds.
	f.bar = CreateFrame("StatusBar", nil, f)
	f.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	f.bar:SetStatusBarColor(1, 0.7, 0, 1)
	f.bar.bg = f.bar:CreateTexture(nil, "BACKGROUND")
	f.bar.bg:SetAllPoints()
	f.bar.bg:SetColorTexture(0, 0, 0, 0.6)
	f.bar.text = f.bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	f.bar.text:SetPoint("CENTER", 0, 0)
	f.bar.text:SetTextColor(1, 1, 1, 1)
	f.bar:Hide()

	f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	f.text:SetAllPoints()
	f.text:SetJustifyH("CENTER")
	f.text:SetJustifyV("MIDDLE")

	-- Diagonal "forbidden" slash drawn as a thin rotated texture, corner to
	-- corner across the icon -- used for e.g. a dead pet's portrait. Plain
	-- color texture + SetRotation (both bog-standard Texture APIs), not a
	-- special "no" icon asset, so it scales cleanly with the slot size.
	f.slash = f:CreateTexture(nil, "OVERLAY", nil, 1)
	f.slash:SetColorTexture(0.85, 0.1, 0.1, 0.95)

	-- Clicks and tooltips, only for statuses that supply onClick/tooltip.
	-- No IsMouseOver() check here: it returns a secret boolean on this client
	-- (confirmed: Lua error clicking Feed Pet, 2026-11-24), which can't be tested.
	f:SetScript("OnMouseUp", function(self, button)
		if self.onClick then self.onClick(button) end
	end)
	f:SetScript("OnEnter", function(self)
		if not self.tooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(self.tooltip, 1, 1, 1)
		GameTooltip:Show()
	end)
	f:SetScript("OnLeave", function() GameTooltip:Hide() end)

	f:Hide()
	return f
end

local clockStash = CreateFrame("Frame") -- hidden parent for provider clocks not in a slot
clockStash:Hide()

local function applySlot(f, status, size)
	f:SetSize(size, size)
	f:SetAlpha(status.alpha or 1) -- fading alerts (Growl)

	-- Only clickable while the frame is locked, so it never blocks dragging
	-- the anchor underneath it.
	f.onClick, f.tooltip = status.onClick, status.tooltip
	f:EnableMouse((status.onClick ~= nil or status.tooltip ~= nil) and H.db.locked and true or false)

	if status.label and not status.text then
		f.label:SetFont(f.label:GetFont(), 18 * H.db.alertCluster.scale, "OUTLINE")
		f.label:SetText(status.label)
		f.label:Show()
	else
		f.label:Hide()
	end

	if status.badge then
		local scale = H.db.alertCluster.scale
		local d = 20 * scale
		f.badge:SetSize(d, d)
		local ring = math.max(1, 1.5 * scale)
		f.badge.circle:ClearAllPoints()
		f.badge.circle:SetPoint("TOPLEFT", ring, -ring)
		f.badge.circle:SetPoint("BOTTOMRIGHT", -ring, ring)
		f.badge:ClearAllPoints()
		f.badge:SetPoint("CENTER", f, "TOPRIGHT", -3 * scale, -3 * scale)
		f.badge.text:SetFont(f.badge.text:GetFont(), 13 * scale, "OUTLINE")
		f.badge.text:SetText(status.badge)
		f.badge:Show()
	else
		f.badge:Hide()
	end

	if status.bar then
		local scale = H.db.alertCluster.scale
		f.bar:ClearAllPoints()
		f.bar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -2 * scale)
		f.bar:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -2 * scale)
		f.bar:SetHeight(10 * scale)
		f.bar:SetMinMaxValues(0, status.bar.max)
		f.bar:SetValue(status.bar.value)
		f.bar.text:SetFont(f.bar.text:GetFont(), 9 * scale, "OUTLINE")
		f.bar.text:SetText(status.bar.text or "")
		f.bar:Show()
	else
		f.bar:Hide()
	end

	-- A provider's own Cooldown frame (the game drives it from a cooldown Lua
	-- may not be able to read), laid over this slot's icon. Taken off again
	-- when this slot shows something else.
	-- The clock remembers which slot holds it (clock.slot): when the alert
	-- moves to another slot, the old slot must not take it back later.
	if f.clock and f.clock ~= status.clock then
		if f.clock.slot == f then
			f.clock:SetParent(clockStash)
			f.clock.slot = nil
		end
		f.clock = nil
	end
	local c = status.clock
	if c and c.slot ~= f then
		if c.slot then c.slot.clock = nil end
		c.slot, f.clock = f, c
		c:SetParent(f)
		c:ClearAllPoints()
		c:SetAllPoints(f)
		c:SetFrameLevel(f.cooldownSwipe:GetFrameLevel())
	end

	local pinned = status.overlay or status.holder
	if pinned then
		f.bg:Hide()
		f.icon:Hide()
		f.cooldownSwipe:Hide()
		f.countdown:Hide()
		f.text:Hide()
		f.slash:Hide()
		if pinned.slot ~= f then
			pinned.slot = f
			pinned:ClearAllPoints()
			pinned:SetAllPoints(f)
		end
		return
	end

	f.bg:SetShown(not H.db.locked)

	if status.text then
		f.icon:Hide()
		f.cooldownSwipe:Hide()
		f.countdown:Hide()
		f.slash:Hide()
		local c = status.textColor or { 1, 1, 1 }
		f.text:SetFont(f.text:GetFont(), 20 * H.db.alertCluster.scale, "OUTLINE")
		f.text:SetText(status.text)
		f.text:SetTextColor(c[1], c[2], c[3], 1)
		f.text:Show()
		return
	end

	f.text:Hide()
	f.countdown:Hide()
	f.cooldownSwipe:Hide()

	if status.portrait then
		f.icon:ClearAllPoints()
		f.icon:SetAllPoints()
		f.icon:SetTexCoord(0.1, 0.9, 0.1, 0.9) -- portraits render with a lot of empty margin -- crop in a bit, same trick unit frames use
		f.icon:SetDesaturated(false)
		pcall(SetPortraitTexture, f.icon, status.portrait)
		f.icon:Show()
	else
		f.icon:ClearAllPoints()
		f.icon:SetAllPoints()
		f.icon:SetTexCoord(0, 1, 0, 1)
		f.icon:SetTexture(status.texture)
		f.icon:SetDesaturated(status.desaturate and true or false)
		f.icon:Show()
	end

	if status.slash then
		-- Thin rotated bar spanning corner-to-corner (diagonal length =
		-- size * sqrt(2)), pivoting around its own center by default.
		local thickness = math.max(2, size * 0.08)
		f.slash:SetSize(size * 1.42, thickness)
		f.slash:ClearAllPoints()
		f.slash:SetPoint("CENTER", f, "CENTER", 0, 0)
		f.slash:SetRotation(math.rad(45))
		f.slash:Show()
	else
		f.slash:Hide()
	end

	if status.countdown then
		f.countdown:SetFont(f.countdown:GetFont(), 22 * H.db.alertCluster.scale, "OUTLINE")
		f.countdown:SetText(tostring(math.ceil(status.countdown)))
		f.countdown:Show()
		-- startTime derived from `countdown` each call (not set once) so it
		-- stays accurate even if a layout pass gets skipped.
		local startTime = GetTime() - (status.cooldownWindow - status.countdown)
		f.cooldownSwipe:SetCooldown(startTime, status.cooldownWindow)
		f.cooldownSwipe:Show()
	end
end

local order = {} -- provider indexes, in the order their alerts appeared

local function layout()
	-- The Mend Pet overlay is kept apart and always placed rightmost.
	local byIndex, overlayStatus = {}, nil
	for i, provider in ipairs(PROVIDERS) do
		local ok, status = pcall(provider)
		if ok and status then
			if status.overlay then
				overlayStatus = status
			else
				byIndex[i] = status
			end
		end
	end
	-- Alerts that went leave the row; new ones join at the end.
	for j = #order, 1, -1 do
		if not byIndex[order[j]] then table.remove(order, j) end
	end
	for i = 1, #PROVIDERS do
		if byIndex[i] and not tContains(order, i) then order[#order + 1] = i end
	end
	local active = {}
	for _, i in ipairs(order) do active[#active + 1] = byIndex[i] end

	local size = ICON_SIZE * H.db.alertCluster.scale
	local gap = GAP * H.db.alertCluster.scale
	local step = size + gap
	local halfStep = step / 2
	local visibleCount = #active -- icons Lua knows are visible
	local overlayIndex
	if overlayStatus then
		overlayIndex = visibleCount + 1
		active[overlayIndex] = overlayStatus
	end
	local count = #active

	-- A living pet always holds a slot because Lua can't tell whether its Mend
	-- Pet icon is revealed. The other icons ride the pet shifter's fill edge:
	-- centered as their own row while the pet is healthy, and all moved one
	-- half-step left while Mend Pet is showing, so the full row stays centered.
	local shifter = overlayIndex and visibleCount > 0
		and H.PetHealth.GetLayoutShifter and H.PetHealth.GetLayoutShifter()
	if shifter then
		shifter:ClearAllPoints()
		shifter:SetPoint("LEFT", anchor, "CENTER", -halfStep, 0)
		shifter:SetSize(halfStep, 1)
	end

	-- Where the Feed Pet icon sits, as a plain offset from the anchor's center.
	-- The tray is placed from this rather than by reading the icon's screen
	-- position, which comes back secret here (the row can ride the pet-health
	-- shifter). With Mend Pet showing, the row shifts half a step left and the
	-- tray doesn't follow; close enough.
	local feedX
	local highWaterMark = math.max(count, #pool)
	for i = 1, highWaterMark do
		local f = pool[i]
		if not f then
			f = createSlotFrame()
			pool[i] = f
		end
		if i <= count then
			f:ClearAllPoints()
			if i == overlayIndex then
				-- Its place in the full row: 0 when alone, rightmost otherwise.
				f:SetPoint("CENTER", anchor, "CENTER", visibleCount * halfStep, 0)
			else
				local x = (i - (visibleCount + 1) / 2) * step
				if active[i].feedTray then feedX = x end
				if shifter then
					f:SetPoint("CENTER", shifter:GetStatusBarTexture(), "RIGHT", x, 0)
				else
					f:SetPoint("CENTER", anchor, "CENTER", x, 0)
				end
			end
			applySlot(f, active[i], size)
			f:Show()
		else
			f.onClick, f.tooltip = nil, nil
			f:EnableMouse(false)
			f:Hide()
		end
	end

	-- The countdowns the game draws (StingTimer.lua, FreezeTimer.lua): Lua can't
	-- see them showing (always secret, 26 Nov 2026), so they take the next free
	-- spots after the icons above: dead centre when nothing else shows, else
	-- to the right. The sting goes first; the trap moves one further over
	-- while Huntard's own cast timing says a sting countdown is probably
	-- showing (it can be wrong after a missed sting: then there's a gap).
	local function freeSpot(k)
		if visibleCount == 0 then return k * step end
		return ((visibleCount - 1) / 2 + 1 + k) * step
	end
	if H.StingTimer and H.StingTimer.PlaceAt then
		H.StingTimer.PlaceAt(anchor, freeSpot(0))
	end
	-- Then Viper Sting's cast-it icon (revealed by the game through a mana
	-- gate, ViperAlert.lua), then the trap.
	local okSting, stingLikely = pcall(function() return H.SerpentSting and H.SerpentSting.GetStatus() end)
	local nextSpot = (okSting and stingLikely) and 1 or 0
	if H.ViperAlert and H.ViperAlert.PlaceAt then
		pcall(H.ViperAlert.PlaceAt, anchor, freeSpot(nextSpot))
		local okArmed, isArmed = pcall(H.ViperAlert.IsArmed)
		if okArmed and isArmed then nextSpot = nextSpot + 1 end
	end
	if H.FreezeTimer and H.FreezeTimer.PlaceAt then
		H.FreezeTimer.PlaceAt(anchor, freeSpot(nextSpot))
	end

	if H.FeedTray and H.FeedTray.SetAnchorSlot then
		H.FeedTray.SetAnchorSlot(feedX and anchor or nil, feedX, -size / 2)
	end
end

function H.AlertCluster.Init()
	anchor = CreateFrame("Frame", "HuntardAlertAnchor", UIParent)
	anchor:SetSize(ICON_SIZE, ICON_SIZE)
	anchor:SetFrameStrata("MEDIUM")
	anchor:SetClampedToScreen(true)
	anchor:SetMovable(true)
	anchor:RegisterForDrag("LeftButton")
	anchor:SetScript("OnDragStart", function(self) self:StartMoving() end)
	anchor:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local x, y = self:GetCenter()
		local ux, uy = UIParent:GetCenter()
		H.db.alertCluster.x, H.db.alertCluster.y = x - ux, y - uy
	end)
	anchor:EnableMouseWheel(not H.db.locked)
	anchor:SetScript("OnMouseWheel", function(_, delta)
		H.db.alertCluster.scale = math.max(0.4, math.min(3, H.db.alertCluster.scale + delta * 0.1))
		H.AlertCluster.Refresh()
		if H.FreezeTimer and H.FreezeTimer.Refresh then H.FreezeTimer.Refresh() end -- the trap countdown keeps the same size
		if H.StingTimer and H.StingTimer.Refresh then H.StingTimer.Refresh() end
	end)

	anchor.bg = anchor:CreateTexture(nil, "BACKGROUND")
	anchor.bg:SetAllPoints()
	anchor.bg:SetColorTexture(0, 0, 0, 0.35) -- same as a real alert slot's background, so this previews exactly what one alert will look like

	H.AlertCluster.Refresh()

	local ticker = CreateFrame("Frame")
	ticker:SetScript("OnUpdate", function(self, elapsed)
		self.t = (self.t or 0) + elapsed
		if self.t > 0.1 then -- matches the old AlertIcon.lua cadence, fast enough for the Serpent Sting countdown
			self.t = 0
			layout()
		end
	end)
end

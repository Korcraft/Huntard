-- Huntard: Settings.lua
-- The settings window, opened with /huntard or from WoW's AddOns options.
-- Every control calls the same setter its slash command uses, so clamping
-- rules live in one place. Built from plain widgets (no dropdown or slider
-- templates) because template availability varies between clients.

local H = Huntard
H.Settings = H.Settings or {}

local WIDTH, HEIGHT = 420, 1060
local PAD = 20
local SYNC_INTERVAL = 0.5

local ASPECT_CHOICES = {
	{ label = "Any", key = "any" },
	{ label = "Hawk", key = "hawk", name = "Aspect of the Hawk" },
	{ label = "Cheetah", key = "cheetah", name = "Aspect of the Cheetah" },
	{ label = "Pack", key = "pack", name = "Aspect of the Pack" },
	{ label = "Wild", key = "wild", name = "Aspect of the Wild" },
	{ label = "Fox", key = "fox", name = "Aspect of the Fox" },
	{ label = "Beast", key = "beast", name = "Aspect of the Beast" },
	{ label = "Eagle", key = "eagle", name = "Aspect of the Eagle" },
	{ label = "Monkey", key = "monkey", name = "Aspect of the Monkey" },
}

local AMMO_FALLBACK = { 75, 50, 25 }

local frame
local syncers = {}

local function syncAll()
	for _, sync in ipairs(syncers) do sync() end
end

local function makeHeader(parent, y, text)
	local header = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	header:SetPoint("TOPLEFT", PAD, y)
	header:SetText(text)
end

local function makeSlider(parent, y, text, minValue, maxValue, get, set, describe)
	local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("TOPLEFT", PAD, y)
	label:SetText(text)

	local valueText = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	valueText:SetPoint("TOPRIGHT", -PAD, y)

	local slider = CreateFrame("Slider", nil, parent)
	slider:SetOrientation("HORIZONTAL")
	slider:SetPoint("TOPLEFT", PAD, y - 18)
	slider:SetPoint("TOPRIGHT", -PAD, y - 18)
	slider:SetHeight(16)
	slider:SetMinMaxValues(minValue, maxValue)
	slider:SetValueStep(1)
	slider:SetObeyStepOnDrag(true)
	slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
	slider:EnableMouseWheel(true)

	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("LEFT")
	track:SetPoint("RIGHT")
	track:SetHeight(4)
	track:SetColorTexture(0.4, 0.4, 0.4, 0.9)

	local syncing = false
	local function sync()
		local value = get()
		syncing = true
		slider:SetValue(value)
		syncing = false
		valueText:SetText(describe and describe(value) or (value .. "%"))
	end

	slider:SetScript("OnValueChanged", function(_, value)
		if syncing then return end
		set(math.floor(value + 0.5))
		sync()
	end)
	slider:SetScript("OnMouseWheel", function(self, delta)
		self:SetValue(self:GetValue() + delta)
	end)

	table.insert(syncers, sync)
end

local function makeCheckbox(parent, y, text, get, set)
	local check = CreateFrame("CheckButton", nil, parent)
	check:SetSize(24, 24)
	check:SetPoint("TOPLEFT", PAD, y)
	check:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
	check:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
	check:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
	check:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")

	local label = check:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	label:SetPoint("LEFT", check, "RIGHT", 4, 0)
	label:SetText(text)
	check:SetHitRectInsets(0, -(label:GetStringWidth() + 4), 0, 0)

	check:SetScript("OnClick", function(self)
		set(self:GetChecked() and true or false)
		syncAll()
	end)

	table.insert(syncers, function() check:SetChecked(get()) end)
end

local function makeAspectButtons(parent, y)
	local columns, gap, rowHeight = 3, 6, 26
	local buttonWidth = (WIDTH - PAD * 2 - gap * (columns - 1)) / columns

	for i, choice in ipairs(ASPECT_CHOICES) do
		local column = (i - 1) % columns
		local row = math.floor((i - 1) / columns)
		local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
		button:SetSize(buttonWidth, 22)
		button:SetPoint("TOPLEFT", PAD + column * (buttonWidth + gap), y - row * rowHeight)
		button:SetText(choice.label)
		button:SetScript("OnClick", function()
			H.AspectAlert.SetPreferredAspect(choice.key)
			syncAll()
		end)

		table.insert(syncers, function()
			if H.AspectAlert.GetPreferredAspect() == choice.name then
				button:LockHighlight()
			else
				button:UnlockHighlight()
			end
		end)
	end
end

-- A small pick-one menu under a bottom-row slot button: the three alerts,
-- the slot's current one ticked. Picking one puts it in that slot (the alert
-- it replaces takes the picked one's old slot). Plain widgets, like the rest.
local pickMenu
local function togglePickMenu(button, slot)
	if pickMenu and pickMenu:IsShown() and pickMenu.owner == button then
		pickMenu:Hide()
		return
	end
	local keys = H.AlertCluster.BOTTOM_KEYS
	local rowHeight = 20
	if not pickMenu then
		pickMenu = CreateFrame("Frame", nil, UIParent)
		pickMenu:SetFrameStrata("FULLSCREEN_DIALOG")
		pickMenu:EnableMouse(true)
		local border = pickMenu:CreateTexture(nil, "BACKGROUND")
		border:SetAllPoints()
		border:SetColorTexture(0.6, 0.5, 0.2, 1)
		local bg = pickMenu:CreateTexture(nil, "BORDER")
		bg:SetPoint("TOPLEFT", 1, -1)
		bg:SetPoint("BOTTOMRIGHT", -1, 1)
		bg:SetColorTexture(0.05, 0.05, 0.05, 0.95)
		pickMenu.rows = {}
		for i = 1, #keys do
			local row = CreateFrame("Button", nil, pickMenu)
			row:SetHeight(rowHeight)
			row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * rowHeight)
			row:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * rowHeight)
			row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
			row.check = row:CreateTexture(nil, "ARTWORK")
			row.check:SetSize(16, 16)
			row.check:SetPoint("LEFT", 2, 0)
			row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
			row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			row.text:SetPoint("LEFT", 22, 0)
			row:SetScript("OnClick", function(self)
				H.AlertCluster.SetBottomSlot(pickMenu.slot, self.key)
				pickMenu:Hide()
				syncAll()
			end)
			pickMenu.rows[i] = row
		end
	end
	local current = H.AlertCluster.GetBottomOrder()[slot]
	for i, row in ipairs(pickMenu.rows) do
		row.key = keys[i]
		row.text:SetText(H.AlertCluster.BOTTOM_NAMES[keys[i]])
		row.check:SetShown(keys[i] == current)
	end
	pickMenu.owner, pickMenu.slot = button, slot
	pickMenu:SetSize(button:GetWidth(), #keys * rowHeight + 8)
	pickMenu:ClearAllPoints()
	pickMenu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
	pickMenu:Show()
end

local function getAmmoThreshold(index)
	return H.db.ammoAlert.thresholds[index] or AMMO_FALLBACK[index]
end

-- Keeps the three thresholds strictly descending while dragging.
local function setAmmoThreshold(index, value)
	local thresholds = { getAmmoThreshold(1), getAmmoThreshold(2), getAmmoThreshold(3) }
	local highest = index > 1 and thresholds[index - 1] - 1 or 99
	local lowest = index < 3 and thresholds[index + 1] + 1 or 1
	thresholds[index] = math.max(lowest, math.min(highest, value))
	H.AmmoAlert.SetThresholds(thresholds)
end

local function describePetThreshold(pct)
	local health = H.PetHealth.GetAlertHealth()
	if health then
		return pct .. "% = " .. health .. " health"
	end
	return pct .. "%"
end

-- The page itself. Built twice -- into the standalone window and into the
-- AddOns options canvas -- and every control registers a syncer, so both
-- copies always show the current settings.
local function buildContent(page)
	makeHeader(page, -46, "Pet Health Alert")
	local reminders = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	reminders:SetSize(170, 22)
	reminders:SetPoint("TOPLEFT", PAD, -112) -- its own line, under the health slider
	reminders:SetText("Pet Ability Reminders")
	reminders:SetScript("OnClick", function() H.PetAbilities.ShowReminderList() end)
	makeSlider(page, -68, "Alert at", 10, 75,
		function() return H.db.petHealth.threshold end,
		H.PetHealth.SetThreshold,
		describePetThreshold)

	makeHeader(page, -146, "Viper Sting")
	if H.ViperAlert.ENABLED then
		makeSlider(page, -168, "Low mana alert at or below", 1, 99,
			function() return H.db.viperAlert.lowThreshold end,
			H.ViperAlert.SetLowThreshold,
			function(pct) return pct .. "% mana" end)
	else
		local note = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		note:SetPoint("TOPLEFT", PAD, -172)
		note:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
		note:SetJustifyH("LEFT")
		note:SetText("Alerts switched off: on this server Viper Sting drains the target's mana "
			.. "but doesn't give you any.")
	end

	makeHeader(page, -224, "Ammo Warnings")
	for index, text in ipairs({ "First warning", "Second warning", "Final warning" }) do
		makeSlider(page, -246 - (index - 1) * 42, text, 1, 99,
			function() return getAmmoThreshold(index) end,
			function(value) setAmmoThreshold(index, value) end)
	end

	makeHeader(page, -376, "Ammo Restock")
	makeCheckbox(page, -396, "Refill quiver / ammo pouch at vendors",
		function() return H.db.ammoRestock.enabled end,
		function(checked) H.db.ammoRestock.enabled = checked end)
	makeSlider(page, -426, "Keep this much of it filled", 0, 100,
		function() return H.db.ammoRestock.fillPercent end,
		H.AmmoRestock.SetFillPercent)
	makeSlider(page, -468, "Never spend below", 0, 100,
		function() return H.db.ammoRestock.goldFloor end,
		H.AmmoRestock.SetGoldFloor,
		function(gold) return gold .. " gold" end)

	makeHeader(page, -518, "Preferred Aspect (off for now: any combat aspect counts)")
	makeAspectButtons(page, -540)
	makeCheckbox(page, -620, "Aspect + Trueshot alerts only in combat",
		function() return H.db.aspectAlertRequireCombat end,
		function(checked) H.db.aspectAlertRequireCombat = checked end)
	makeCheckbox(page, -648, "Trueshot Aura reminder (when it's not on you)",
		function() return H.db.trueshotAlert ~= false end,
		function(checked) H.db.trueshotAlert = checked end)

	local function describeSeconds(s) return s .. (s == 1 and " second" or " seconds") end

	makeHeader(page, -684, "Stings (Serpent, Viper, Scorpid)")
	makeSlider(page, -706, "Count down the last", 1, 10,
		H.SerpentSting.GetWindow, H.SerpentSting.SetWindow, describeSeconds)

	makeHeader(page, -752, "Freezing Trap")
	makeCheckbox(page, -772, "Countdown before a freeze ends",
		function() return H.db.freezeTimer.enabled end,
		function(checked) H.FreezeTimer.SetEnabled(checked) end)
	-- The last step is the whole freeze, however long your rank lasts.
	makeSlider(page, -802, "Count down", 1, H.FreezeTimer.WHOLE,
		H.FreezeTimer.GetWindow, H.FreezeTimer.SetWindow,
		function(s)
			if s >= H.FreezeTimer.WHOLE then return "the whole freeze" end
			return "the last " .. describeSeconds(s)
		end)

	makeHeader(page, -850, "Growl in Dungeons")
	makeCheckbox(page, -870, "Growl alert when entering and leaving dungeons",
		function() return H.db.growl.enabled end,
		function(checked) H.db.growl.enabled = checked end)

	makeHeader(page, -900, "Layout")
	makeCheckbox(page, -922, "Lock positions",
		function() return H.db.locked end,
		function(checked)
			H.db.locked = checked
			H.RefreshMovables()
		end)

	local reset = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	reset:SetSize(130, 22)
	reset:SetPoint("TOPRIGHT", -PAD, -923)
	reset:SetText("Reset Positions")
	reset:SetScript("OnClick", H.ResetPositions)

	-- The bottom row's fixed slots (alerts only the game can see), left to
	-- right. Each slot opens a small menu of the three alerts.
	local rowLabel = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	rowLabel:SetPoint("TOPLEFT", PAD, -958)
	rowLabel:SetText("Bottom row (alerts only the game can see)")
	local gap = 6
	local buttonWidth = (WIDTH - PAD * 2 - gap * 2) / 3
	for i, side in ipairs({ "Left", "Middle", "Right" }) do
		local x = PAD + (i - 1) * (buttonWidth + gap)
		local sideLabel = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		sideLabel:SetPoint("TOPLEFT", x, -980)
		sideLabel:SetWidth(buttonWidth)
		sideLabel:SetJustifyH("CENTER")
		sideLabel:SetText(side)
		local button = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
		button:SetSize(buttonWidth, 22)
		button:SetPoint("TOPLEFT", x, -996)
		button:SetScript("OnClick", function(self) togglePickMenu(self, i) end)
		table.insert(syncers, function()
			local key = H.AlertCluster.GetBottomOrder()[i]
			button:SetText(H.AlertCluster.BOTTOM_NAMES[key] or "?")
		end)
	end
	page:HookScript("OnHide", function() if pickMenu then pickMenu:Hide() end end)
end

-- Re-syncs when shown, and every SYNC_INTERVAL while shown, so the health
-- number and lock state stay current if the pet changes or a slash command
-- is used while the page is open.
local function keepSynced(page)
	page:HookScript("OnShow", syncAll)
	page:HookScript("OnUpdate", function(self, elapsed)
		self.sinceSync = (self.sinceSync or 0) + elapsed
		if self.sinceSync >= SYNC_INTERVAL then
			self.sinceSync = 0
			syncAll()
		end
	end)
end

-- Blizzard's standard window style (ButtonFrameTemplate: portrait, title bar,
-- close button, inset), the same frame AutoVendor and Wayfinder use.
local CONTENT_TOP = 36 -- buildContent starts at -46; this pulls it up inside the inset

local function buildWindow()
	frame = CreateFrame("Frame", "HuntardSettingsFrame", UIParent, "ButtonFrameTemplate")
	frame:SetSize(WIDTH + 12, HEIGHT + 30)
	frame:SetTitle("Huntard")
	frame:SetPortraitToAsset("Interface\\Icons\\INV_Weapon_Bow_07")
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("HIGH")
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:SetMovable(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
	frame:Hide()
	table.insert(UISpecialFrames, "HuntardSettingsFrame") -- Esc closes it

	local page = CreateFrame("Frame", nil, frame.Inset)
	page:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT", 0, CONTENT_TOP)
	page:SetPoint("BOTTOMRIGHT", frame.Inset, "BOTTOMRIGHT")

	buildContent(page)
	keepSynced(frame)
end

function H.Settings.Show()
	if not frame then buildWindow() end
	frame:Show()
end

function H.Settings.Toggle()
	if frame and frame:IsShown() then
		frame:Hide()
	else
		H.Settings.Show()
	end
end

-- The same page under WoW's Options > AddOns > Huntard. The page is taller
-- than the canvas Blizzard gives it, so it sits in a scroll frame (the same
-- UIPanelScrollFrameTemplate setup Wayfinder's settings use on this client).
-- The standalone window (/huntard) stays the main way in: closing Blizzard's
-- settings panel reopens the game menu, the window doesn't.
function H.Settings.Init()
	if not (_G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory) then
		return
	end
	local canvas = CreateFrame("Frame", nil, UIParent)
	canvas:Hide()

	local title = canvas:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
	title:SetPoint("TOPLEFT", 16, -16)
	title:SetText("Huntard")

	local scroll = CreateFrame("ScrollFrame", nil, canvas, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, -20)
	scroll:SetPoint("BOTTOMRIGHT", canvas, "BOTTOMRIGHT", -27, 0)

	local content = CreateFrame("Frame", nil, scroll)
	content:SetPoint("TOPLEFT")
	content:SetSize(WIDTH, HEIGHT)
	scroll:SetScrollChild(content)

	-- buildContent lays out for the window's width; keep it at that width so
	-- the sliders and buttons look the same in both places.
	buildContent(content)
	keepSynced(canvas)

	pcall(function()
		_G.Settings.RegisterAddOnCategory(_G.Settings.RegisterCanvasLayoutCategory(canvas, "Huntard"))
	end)
end

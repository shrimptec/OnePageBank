-- OnePageBank: show every bank slot on one page instead of Blizzard's 88-slot pages.
--
-- How it works (Forever 1.60.1, Blizzard_UIPanels_Game/Camelot/BankFrame.xml):
--   BankPanel.maximumTotalSlotsPerPage = 88 decides when the bank splits into pages.
--   We raise it so Blizzard's own code draws every slot on page 1, then, after Blizzard
--   lays the buttons out (8 columns), re-place them in more columns once the bank is
--   taller than one full Blizzard page (11 rows), so the window grows wider, not off-screen.
-- Nothing runs per frame; all work happens when the bank redraws its slots.
local ADDON = ...

local BIG_PAGE = 100000   -- "no page limit"
local BASE_COLS = 8       -- Blizzard's column count
local MAX_ROWS = 11       -- a full Blizzard page: 88 slots = 11 rows of 8
local FIRST_X, FIRST_Y = 47, -63 -- Blizzard's first slot offset inside BankPanel
local GAP_X, GAP_Y = 13, 10      -- Blizzard's uniform slot spacing
local BASE_HEIGHT, ROW_HEIGHT, BASE_ROWS = 460, 47, 6 -- Blizzard's window height formula

local db
local origPerPage, origWidth
local hooked = false
local toggle
local last = { slots = 0, cols = BASE_COLS, rows = 0 }

local function say(msg)
	print("|cff66ccffOnePageBank|r: " .. msg)
end

local function usesPages()
	return C_Bank and C_Bank.ShouldUsePlayerBagsInBank and C_Bank.ShouldUsePlayerBagsInBank() and true or false
end

local function enabled()
	return db and db.enabled and usesPages()
end

local function setWidth(panel, width)
	if math.abs(panel:GetWidth() - width) > 0.5 then
		panel:SetWidth(width)
		local parent = panel:GetParent()
		if parent then parent:SetWidth(width) end
	end
end

-- Runs right after Blizzard's BankPanel:GenerateItemSlotsForSelectedTab.
local function relayout(panel)
	if not enabled() then return end
	local buttons = {}
	for button in panel:EnumerateValidItems() do
		buttons[#buttons + 1] = button
	end
	local n = #buttons
	if n == 0 then return end

	local cols = math.max(BASE_COLS, math.ceil(n / MAX_ROWS))
	local rows = math.ceil(n / cols)
	local w = buttons[1]:GetWidth()
	local h = buttons[1]:GetHeight()
	if not w or w <= 0 then w = 37 end
	if not h or h <= 0 then h = 37 end
	local pitchX, pitchY = w + GAP_X, h + GAP_Y
	last.slots, last.cols, last.rows = n, cols, rows

	if cols == BASE_COLS then
		-- Blizzard's own 8-column layout already fits; only undo any earlier widening.
		setWidth(panel, origWidth)
		return
	end

	-- Same order Blizzard uses: bank tabs in purchase order, then slot number.
	local tabOrder = {}
	for i, tab in ipairs(panel.purchasedBankTabData or {}) do
		tabOrder[tab.ID] = i
	end
	table.sort(buttons, function(a, b)
		local ta, tb = tabOrder[a:GetBankTabID()] or 999, tabOrder[b:GetBankTabID()] or 999
		if ta ~= tb then return ta < tb end
		return (a:GetContainerSlotID() or 0) < (b:GetContainerSlotID() or 0)
	end)

	for i, button in ipairs(buttons) do
		local c = (i - 1) % cols
		local r = math.floor((i - 1) / cols)
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", panel, "TOPLEFT", FIRST_X + c * pitchX, FIRST_Y - r * pitchY)
	end

	local width = origWidth + (cols - BASE_COLS) * pitchX
	local height = BASE_HEIGHT + math.max(0, rows - BASE_ROWS) * ROW_HEIGHT
	panel:SetSize(width, height)
	local parent = panel:GetParent()
	if parent then parent:SetSize(width, height) end
end

local function redraw()
	local panel = BankPanel
	if panel and panel:IsVisible() and panel.GenerateItemSlotsForSelectedTab then
		panel.currentPage = 1
		panel:GenerateItemSlotsForSelectedTab()
	end
end

-- Push the setting into Blizzard's panel. Only writes when something must change.
local function apply()
	local panel = BankPanel
	if not panel then return end
	if enabled() then
		if panel.maximumTotalSlotsPerPage ~= BIG_PAGE then
			panel.maximumTotalSlotsPerPage = BIG_PAGE
		end
	elseif panel.maximumTotalSlotsPerPage == BIG_PAGE then
		panel.maximumTotalSlotsPerPage = origPerPage
		setWidth(panel, origWidth)
		last.slots, last.cols, last.rows = 0, BASE_COLS, 0
	end
	if toggle then
		toggle:SetChecked(db.enabled and true or false)
		toggle:SetShown(usesPages())
	end
	redraw()
end

local function setEnabled(on)
	db.enabled = on and true or false
	apply()
end

-- Small tick box under the portrait, built by hand so it does not depend on template names.
local function makeToggle()
	if toggle or not BankFrame then return end
	local b = CreateFrame("CheckButton", "OnePageBankToggle", BankFrame)
	b:SetSize(22, 22)
	b:SetPoint("TOPLEFT", BankFrame, "TOPLEFT", 58, -29)
	b:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
	b:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
	b:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
	b:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
	local label = b:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	label:SetPoint("LEFT", b, "RIGHT", 1, 1)
	label:SetText("One page")
	b.Label = label
	b:SetHitRectInsets(0, -(label:GetStringWidth() + 4), 0, 0)
	b:SetScript("OnClick", function(self)
		setEnabled(self:GetChecked())
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("One page")
		GameTooltip:AddLine("Ticked: the whole bank on one page (wider window when needed).", 1, 1, 1, true)
		GameTooltip:AddLine("Unticked: Blizzard's normal pages.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	b:SetChecked(db.enabled and true or false)
	b:SetShown(usesPages())
	toggle = b
end

local function init()
	if hooked or not (BankPanel and BankFrame and db) then return end
	hooked = true
	origPerPage = BankPanel.maximumTotalSlotsPerPage
	origWidth = BankPanel:GetWidth()
	if not origWidth or origWidth <= 0 then origWidth = 480 end
	hooksecurefunc(BankPanel, "GenerateItemSlotsForSelectedTab", relayout)
	makeToggle()
	apply()
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" and name == ADDON then
		OnePageBankDB = OnePageBankDB or {}
		db = OnePageBankDB
		if db.enabled == nil then db.enabled = true end
	end
	if db then
		local ok, err = pcall(init)
		if not ok then say("could not attach to the bank window: " .. tostring(err)) end
	end
	if hooked then f:UnregisterAllEvents() end
end)

SLASH_ONEPAGEBANK1 = "/onepagebank"
SLASH_ONEPAGEBANK2 = "/opb"
SlashCmdList.ONEPAGEBANK = function(msg)
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if not db then return end
	if msg == "on" then
		setEnabled(true)
	elseif msg == "off" then
		setEnabled(false)
	elseif msg == "toggle" then
		setEnabled(not db.enabled)
	elseif msg ~= "" and msg ~= "status" then
		say("/onepagebank [on | off | toggle | status]")
		return
	end
	local state = db.enabled and "on" or "off"
	if not usesPages() then state = state .. " (this bank has no pages, nothing to do)" end
	local detail = ""
	if last.slots > 0 then
		detail = string.format(", last shown %d slots in %d columns x %d rows", last.slots, last.cols, last.rows)
	end
	say("one page is " .. state .. detail .. ".")
end

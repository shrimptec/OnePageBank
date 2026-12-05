-- luajit t/harness.lua : tests OnePageBank against a mock of Blizzard's Forever bank panel.
-- The mock's GenerateItemSlotsForSelectedTab ports the paging maths of
-- Blizzard_UIPanels_Game/Mainline/BankFrameTemplates.lua (1.60.1) so page counts match the game.
-- Proves logic only; drawing in the real client is unverified until tried in game.
local fails, passes = 0, 0
local function check(cond, msg)
	if cond then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. msg) end
end

-- ---------- tiny frame mock ----------
local Frame = {}
Frame.__index = function(t, k)
	local v = rawget(Frame, k)
	if v ~= nil then return v end
	return function() end -- swallow unknown methods
end
local function newFrame(kind, name, parent)
	local f = setmetatable({ kind = kind, shown = true, w = 0, h = 0, scripts = {}, points = {}, events = {}, parent = parent }, Frame)
	if name then _G[name] = f end
	return f
end
function Frame:SetSize(w, h) self.w, self.h = w, h end
function Frame:SetWidth(w) self.w = w end
function Frame:SetHeight(h) self.h = h end
function Frame:GetWidth() return self.w end
function Frame:GetHeight() return self.h end
function Frame:GetParent() return rawget(self, "parent") end
function Frame:Show() self.shown = true end
function Frame:Hide() self.shown = false end
function Frame:SetShown(s) self.shown = s and true or false end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() local p = rawget(self, "parent"); return self.shown and (not p or p:IsVisible()) end
function Frame:SetScript(k, fn) self.scripts[k] = fn end
function Frame:GetScript(k) return self.scripts[k] end
function Frame:HookScript(k, fn) local o = self.scripts[k]; self.scripts[k] = function(...) if o then o(...) end fn(...) end end
function Frame:ClearAllPoints() self.points = {} end
function Frame:SetPoint(p, rel, rp, x, y) self.points[#self.points + 1] = { p, rel, rp, x or 0, y or 0 } end
function Frame:SetChecked(c) self.checked = c and true or false end
function Frame:GetChecked() return self.checked end
function Frame:RegisterEvent(e) self.events[e] = true end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:CreateFontString() local fs = newFrame("FontString"); fs.GetStringWidth = function() return 50 end; return fs end

local onUpdateSet = 0
local rawSetScript = Frame.SetScript
Frame.SetScript = function(self, k, fn) if k == "OnUpdate" and fn then onUpdateSet = onUpdateSet + 1 end rawSetScript(self, k, fn) end

function CreateFrame(kind, name, parent) return newFrame(kind, name, parent) end
function hooksecurefunc(t, k, fn)
	local orig = t[k]
	t[k] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
local printed = {}
function print(...) local s = table.concat({ ... }, " "); printed[#printed + 1] = s end
SlashCmdList = {}
GameTooltip = newFrame("GameTooltip")

-- ---------- game state ----------
local usePages = true
local tabs = {}        -- list of { ID = bagID, slots = n }
C_Bank = { ShouldUsePlayerBagsInBank = function() return usePages end }
C_Container = { GetContainerNumSlots = function(id) for _, t in ipairs(tabs) do if t.ID == id then return t.slots end end return 0 end }
local function setBank(slotCounts)
	tabs = {}
	for i, n in ipairs(slotCounts) do tabs[i] = { ID = 5 + i, slots = n } end
	BankPanel.purchasedBankTabData = tabs
end

-- ---------- Blizzard bank mock ----------
BankFrame = newFrame("Frame", nil, nil)
BankFrame.shown = false
BankFrame:SetSize(480, 460)
BankPanel = newFrame("Frame", nil, BankFrame)
BankPanel:SetSize(480, 460)
BankPanel.maximumTotalSlotsPerPage = 88
BankPanel.currentPage = 1
BankPanel.selectedTabID = 6
BankPanel.active = {}
local generateCalls = 0
function BankPanel:GetMaximumTotalSlotsPerPage() return self.maximumTotalSlotsPerPage or 96 end
function BankPanel:EnumerateValidItems()
	local i = 0
	return function() i = i + 1; return self.active[i] end
end
local function newButton(tabID, slot)
	local b = newFrame("ItemButton", nil, BankPanel)
	b:SetSize(37, 37)
	b.bankTabID, b.containerSlotID = tabID, slot
	b.GetBankTabID = function(s) return s.bankTabID end
	b.GetContainerSlotID = function(s) return s.containerSlotID end
	return b
end
-- port of BankPanelMixin:GenerateItemSlotsForSelectedTab (player-bags branch)
function BankPanel:GenerateItemSlotsForSelectedTab()
	generateCalls = generateCalls + 1
	self.active = {}
	local total = 0
	for _, t in ipairs(self.purchasedBankTabData) do total = total + C_Container.GetContainerNumSlots(t.ID) end
	local per = self:GetMaximumTotalSlotsPerPage()
	local ratio = total / per
	local pages = math.ceil(ratio)
	if pages < self.currentPage then self.currentPage = pages end
	if self.currentPage < 1 then self.currentPage = 1 end
	local displayed = total
	if total > per then
		if pages == self.currentPage and ratio ~= self.currentPage then displayed = total % per else displayed = per end
	end
	local rows = math.ceil(displayed / 8)
	local height = 460 + math.max(0, (rows - 6) * 47)
	self:GetParent():SetSize(self:GetWidth(), height)
	self:SetSize(self:GetWidth(), height)
	self.pages = pages
	local lo, hi = (self.currentPage - 1) * per, self.currentPage * per
	local offset = 0
	for _, t in ipairs(self.purchasedBankTabData) do
		local n = C_Container.GetContainerNumSlots(t.ID)
		for gid = offset + 1, offset + n do
			if gid > lo and gid <= hi then
				local b = newButton(t.ID, gid - offset)
				local c = (gid - 1) % 8
				b:SetPoint("TOPLEFT", self, "TOPLEFT", 47 + c * 50, -63 - math.floor((#self.active) / 8) * 47)
				self.active[#self.active + 1] = b
			end
		end
		offset = offset + n
	end
end

-- ---------- load the addon (capturing its event frame) ----------
local eventFrame
local created = {}
local rawCreate = CreateFrame
CreateFrame = function(kind, name, parent) local f = rawCreate(kind, name, parent); created[#created + 1] = f; return f end
local chunk = assert(loadfile("OnePageBank/OnePageBank.lua"))
chunk("OnePageBank", {})
for _, f in ipairs(created) do if f.events and f.events.ADDON_LOADED then eventFrame = f end end
check(eventFrame ~= nil, "event frame found")
local function fire(ev, ...) eventFrame.scripts.OnEvent(eventFrame, ev, ...) end

local function positions()
	local seen, list = {}, {}
	for _, b in ipairs(BankPanel.active) do
		local p = b.points[#b.points]
		local key = p[4] .. "," .. p[5]
		list[#list + 1] = { x = p[4], y = p[5], tab = b.bankTabID, slot = b.containerSlotID }
		seen[key] = (seen[key] or 0) + 1
	end
	local dupes = 0
	for _, n in pairs(seen) do if n > 1 then dupes = dupes + 1 end end
	return list, dupes
end
local function openBank() BankFrame.shown = true; BankPanel.currentPage = 1; BankPanel:GenerateItemSlotsForSelectedTab() end

-- 1. first load: saved variable defaults to on, panel limit raised, toggle made
OnePageBankDB = nil
setBank({ 48 })
fire("ADDON_LOADED", "OnePageBank")
check(OnePageBankDB and OnePageBankDB.enabled == true, "defaults to enabled")
check(BankPanel.maximumTotalSlotsPerPage > 1000, "page limit raised")
check(OnePageBankToggle ~= nil and OnePageBankToggle:GetChecked() == true, "toggle exists and is ticked")
check(OnePageBankToggle.parent == BankFrame, "toggle sits on the bank window")

-- 2. small bank (48): Blizzard layout untouched, width stays 480
openBank()
check(#BankPanel.active == 48, "48 slots shown")
check(BankPanel:GetWidth() == 480 and BankFrame:GetWidth() == 480, "small bank keeps width 480")
check(BankPanel.pages == 1, "small bank is one page")

-- 3. full bank 48 + 8x20 = 208: all on one page, 19 columns x 11 rows, wider not taller
setBank({ 48, 20, 20, 20, 20, 20, 20, 20, 20 })
openBank()
check(#BankPanel.active == 208, "all 208 slots on one page (got " .. #BankPanel.active .. ")")
check(BankPanel.pages == 1, "one page")
local list, dupes = positions()
check(dupes == 0, "no two slots share a spot")
local maxX, minY = 0, 0
for _, p in ipairs(list) do if p.x > maxX then maxX = p.x end if p.y < minY then minY = p.y end end
check(maxX == 47 + 18 * 50, "19 columns (max x " .. maxX .. ")")
check(minY == -63 - 10 * 47, "11 rows (min y " .. minY .. ")")
check(BankPanel:GetWidth() == 480 + 11 * 50 and BankFrame:GetWidth() == 1030, "window widened to 1030 (got " .. BankFrame:GetWidth() .. ")")
check(BankFrame:GetHeight() == 460 + 5 * 47, "height same as a full Blizzard page (got " .. BankFrame:GetHeight() .. ")")
-- order: first slot of tab 2 comes right after slot 48 of tab 1
local order = {}
for _, p in ipairs(list) do order[#order + 1] = p end
table.sort(order, function(a, b) if a.y ~= b.y then return a.y > b.y end return a.x < b.x end)
check(order[1].tab == 6 and order[1].slot == 1, "first spot = tab 1 slot 1")
check(order[49].tab == 7 and order[49].slot == 1, "spot 49 = tab 2 slot 1")
check(order[208].tab == 14 and order[208].slot == 20, "last spot = last tab slot 20")

-- 4. untick: back to Blizzard pages (88), width 480, page 1 redrawn at once
OnePageBankToggle:SetChecked(false)
local before = generateCalls
OnePageBankToggle.scripts.OnClick(OnePageBankToggle)
check(OnePageBankDB.enabled == false, "untick saves off")
check(BankPanel.maximumTotalSlotsPerPage == 88, "page limit restored to 88")
check(generateCalls == before + 1, "bank redrawn on toggle")
check(#BankPanel.active == 88 and BankPanel.pages == 3, "Blizzard pages back: 88 shown, 3 pages")
check(BankFrame:GetWidth() == 480 and BankPanel:GetWidth() == 480, "width restored to 480")
local _, d2 = positions()
check(d2 == 0, "Blizzard layout untouched when off")

-- 5. tick again
OnePageBankToggle:SetChecked(true)
OnePageBankToggle.scripts.OnClick(OnePageBankToggle)
check(#BankPanel.active == 208 and BankFrame:GetWidth() == 1030, "tick again: one page, wide")

-- 6. bank shrinks to 96 (bags removed): 9 columns; then 80: back to 8 columns and width 480
setBank({ 48, 20, 20, 8 })
openBank()
check(#BankPanel.active == 96 and BankFrame:GetWidth() == 480 + 50, "96 slots -> 9 columns, width 530 (got " .. BankFrame:GetWidth() .. ")")
setBank({ 48, 20, 12 })
openBank()
check(#BankPanel.active == 80 and BankFrame:GetWidth() == 480, "80 slots -> Blizzard 8 columns, width back to 480")

-- 7. slash commands
printed = {}
SlashCmdList.ONEPAGEBANK("status")
check(printed[1] and printed[1]:find("is on"), "status says on: " .. tostring(printed[1]))
SlashCmdList.ONEPAGEBANK("off")
check(OnePageBankDB.enabled == false and OnePageBankToggle:GetChecked() == false, "/onepagebank off unticks the box")
SlashCmdList.ONEPAGEBANK("on")
check(OnePageBankDB.enabled == true and OnePageBankToggle:GetChecked() == true, "/onepagebank on ticks the box")
printed = {}
SlashCmdList.ONEPAGEBANK("bogus")
check(printed[1] and printed[1]:find("%[on"), "unknown word prints usage")

-- 8. closed bank: toggling does not redraw a hidden panel
BankFrame.shown = false
before = generateCalls
SlashCmdList.ONEPAGEBANK("toggle")
check(generateCalls == before, "no redraw while the bank is closed")
SlashCmdList.ONEPAGEBANK("toggle")

-- 9. a client without bank pages: addon stays out of the way
usePages = false
SlashCmdList.ONEPAGEBANK("on")
check(BankPanel.maximumTotalSlotsPerPage == 88, "no pages in this client -> limit untouched")
check(OnePageBankToggle:IsShown() == false, "no pages -> toggle hidden")
usePages = true
SlashCmdList.ONEPAGEBANK("on")

-- 10. cost: no per-frame work
check(onUpdateSet == 0, "no OnUpdate script set")

print = function(...) io.write(table.concat({ ... }, " "), "\n") end
print(string.format("%d passed, %d failed", passes, fails))
print(fails == 0 and "ALL PASSED" or "SOME FAILED")
os.exit(fails == 0 and 0 or 1)

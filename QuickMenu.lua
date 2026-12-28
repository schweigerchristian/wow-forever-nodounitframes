-- Quick menu: the "Quick menu" click-casting action opens this small menu. Raid markers 1-8, remove marker, set focus. Every entry
-- is a secure button, so it works in combat too; opening, filling and closing happen in secure
-- snippets (the restricted environment), never in addon code.
local _, NUF = ...

local SIZE, GAP, PADDING = 24, 4, 8
local menu, header

-- run before a unit frame's click: a keyed Menu click (marked by the bindings as an attribute
-- "nufquick-<help|harm>-<keys><button>") opens the menu for the frame's unit and swallows the click
local PRE_CLICK = [[
  local unit = self:GetAttribute("unit")
  -- (a party pet's cell has its owner's unit plus "pet")
  if not unit and self:GetAttribute("useparent-unit") then
    local p = self:GetParent()
    unit = p and p:GetAttribute("unit")
    if unit then unit = (unit == "player") and "pet" or (unit .. (self:GetAttribute("unitsuffix") or "")) end
  end
  if not unit or not UnitExists(unit) then return end
  local keys = ""
  if IsAltKeyDown() then keys = keys .. "alt-" end
  if IsControlKeyDown() then keys = keys .. "ctrl-" end
  if IsShiftKeyDown() then keys = keys .. "shift-" end
  -- Target with a key: the macro gets the frame's unit as it is now
  local tgt = self:GetAttribute("nuftgt-" .. keys .. button)
  if tgt then self:SetAttribute(tgt, "/target " .. unit) end
  local side = SecureCmdOptionParse("[@" .. unit .. ",harm] harm; help")
  local key = side .. "-" .. keys .. button
  -- (a keyed Game Menu click: the game's menu, opened by the addon (OpenUnitMenu). Not on enemies:
  -- there the game's menu looks the unit up with its hidden ID, which addon code may not do, so
  -- the menu fails - they get this quick menu instead (markers and focus, what that menu offers)
  if self:GetAttribute("nufgame-" .. key) and side == "help" then return "nufmenu" end
  if not (self:GetAttribute("nufquick-" .. key) or self:GetAttribute("nufgame-" .. key)) then return end
  local m = self:GetFrameRef("nufquick")
  -- the same click again: closes it
  if m:IsShown() and m:GetAttribute("unit") == unit then
    m:Hide()
    return false
  end
  m:SetAttribute("unit", unit)
  for i = 0, 8 do
    m:GetFrameRef("mark" .. i):SetAttribute("macrotext", "/tm [@" .. unit .. "] " .. i)
  end
  m:GetFrameRef("inspect"):SetAttribute("macrotext", "/inspect " .. unit)
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -6)
  m:Show()
  m:RegisterAutoHide(1.5)
  return false
]]

-- after an entry's click: the menu closes
local POST_ENTRY = [[ self:GetParent():Hide() ]]

local function entry(index)
  local b = CreateFrame("Button", nil, menu, "SecureActionButtonTemplate")
  b:SetSize(SIZE, SIZE)
  b:RegisterForClicks("AnyUp")
  b:SetAttribute("useOnKeyDown", false)
  b:SetAttribute("type", "macro")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("CENTER")
  b.icon:SetSize(SIZE - 6, SIZE - 6)
  b.hl = b:CreateTexture(nil, "BACKGROUND")
  b.hl:SetAllPoints()
  b.hl:Hide()
  b:SetScript("OnEnter", function(self) self.hl:Show() end)
  b:SetScript("OnLeave", function(self) self.hl:Hide() end)
  if index > 0 then
    b.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. index)
  else
    b.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
  end
  header:WrapScript(b, "OnClick", "", POST_ENTRY)
  SecureHandlerSetFrameRef(menu, "mark" .. index, b)
  return b
end

-- the game's unit menu, opened by the addon
local function menuType(unit)
  -- (in a fight these answers can be hidden: hidden counts as "no")
  local yes = NUF.yes
  if yes(UnitIsUnit(unit, "player")) then return "SELF" end
  if yes(UnitIsUnit(unit, "pet")) then return "PET" end
  if yes(UnitIsPlayer(unit)) then
    if not yes(UnitIsFriend("player", unit)) then return "ENEMY_PLAYER" end
    if UnitInRaid and yes(UnitInRaid(unit)) then return "RAID_PLAYER" end
    if UnitInParty and yes(UnitInParty(unit)) then return "PARTY" end
    return "PLAYER"
  end
  return "TARGET"
end

-- the game's unit menu opened by the addon (Game Menu with a key). Note: this taints the game's
-- menu system until a reload, so other addons' menus can fail in fights afterwards (Game Menu
-- without a key is opened by the game itself, cleanly)
function NUF:OpenUnitMenu(unit)
  if not UnitPopup_OpenMenu or not unit then return end
  local ok, err = pcall(function()
    if not UnitExists(unit) then return end
    local which = menuType(unit)
    UnitPopup_OpenMenu(which, { unit = unit, name = UnitName(unit) })
  end)
  if not ok then self:LogError("game menu on " .. tostring(unit), err) end
end

function NUF:CreateQuickMenu()
  if menu then return end
  if InCombatLockdown() then
    self:AfterCombat("quickmenu", function() self:CreateQuickMenu() end)
    return
  end
  header = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
  menu = CreateFrame("Frame", "NodoUnitFramesQuickMenu", UIParent, "SecureHandlerBaseTemplate")
  menu:SetFrameStrata("DIALOG")
  menu:EnableMouse(true)
  menu:Hide()
  menu.box = NUF:CreateBox(menu)
  local w = PADDING * 2 + 9 * SIZE + 8 * GAP
  menu:SetSize(w, PADDING * 2 + SIZE * 2 + GAP + 4)
  menu.entries = {}
  -- markers 1-8, then "remove"
  for i = 1, 9 do
    local index = i <= 8 and i or 0
    local b = entry(index)
    b:SetPoint("TOPLEFT", PADDING + (i - 1) * (SIZE + GAP), -PADDING)
    menu.entries[#menu.entries + 1] = b
  end
  -- set focus
  local focus = CreateFrame("Button", nil, menu, "SecureActionButtonTemplate")
  focus:SetPoint("TOPLEFT", PADDING, -PADDING - SIZE - GAP - 4)
  focus:SetPoint("RIGHT", -PADDING - SIZE - GAP, 0)
  -- close: the ×, Esc while the menu is open, or the same click again
  local close = CreateFrame("Button", "NodoUnitFramesQuickMenuClose", menu, "SecureHandlerClickTemplate")
  close:SetSize(SIZE, SIZE)
  close:SetPoint("TOPRIGHT", -PADDING, -PADDING - SIZE - GAP - 4)
  close:RegisterForClicks("AnyUp")
  close:SetAttribute("_onclick", [[ self:GetParent():Hide() ]])
  close.text = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  close.text:SetPoint("CENTER")
  close.text:SetText("×")
  close.hl = close:CreateTexture(nil, "BACKGROUND")
  close.hl:SetAllPoints()
  close.hl:Hide()
  close:SetScript("OnEnter", function(self) self.hl:Show() end)
  close:SetScript("OnLeave", function(self) self.hl:Hide() end)
  menu.close = close
  SecureHandlerSetFrameRef(menu, "close", close)
  header:WrapScript(menu, "OnShow", [[ self:SetBindingClick(true, "ESCAPE", "NodoUnitFramesQuickMenuClose") ]])
  header:WrapScript(menu, "OnHide", [[ self:ClearBindings() ]])
  focus:SetHeight(SIZE)
  focus:RegisterForClicks("AnyUp")
  focus:SetAttribute("useOnKeyDown", false)
  focus:SetAttribute("type", "focus")
  focus:SetAttribute("useparent-unit", true)
  focus.hl = focus:CreateTexture(nil, "BACKGROUND")
  focus.hl:SetAllPoints()
  focus.hl:Hide()
  focus.text = focus:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  focus.text:SetPoint("LEFT", 6, 0)
  focus.text:SetText("SET FOCUS")
  focus:SetScript("OnEnter", function(self) self.hl:Show() end)
  focus:SetScript("OnLeave", function(self) self.hl:Hide() end)
  header:WrapScript(focus, "OnClick", "", POST_ENTRY)
  menu.focus = focus
  local half = (w - 2 * PADDING - SIZE - 2 * GAP) / 2
  focus:ClearAllPoints()
  focus:SetPoint("TOPLEFT", PADDING, -PADDING - SIZE - GAP - 4)
  focus:SetSize(half, SIZE)
  -- inspect: a secure macro (/inspect <unit>), so it works in fights too - the game's menu entry
  -- is blocked there when the addon opened that menu
  local inspect = CreateFrame("Button", nil, menu, "SecureActionButtonTemplate")
  inspect:SetPoint("LEFT", focus, "RIGHT", GAP, 0)
  inspect:SetSize(half, SIZE)
  inspect:RegisterForClicks("AnyUp")
  inspect:SetAttribute("useOnKeyDown", false)
  inspect:SetAttribute("type", "macro")
  inspect.hl = inspect:CreateTexture(nil, "BACKGROUND")
  inspect.hl:SetAllPoints()
  inspect.hl:Hide()
  inspect.text = inspect:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  inspect.text:SetPoint("LEFT", 6, 0)
  inspect.text:SetText("INSPECT")
  inspect:SetScript("OnEnter", function(self) self.hl:Show() end)
  inspect:SetScript("OnLeave", function(self) self.hl:Hide() end)
  header:WrapScript(inspect, "OnClick", "", POST_ENTRY)
  SecureHandlerSetFrameRef(menu, "inspect", inspect)
  menu.inspect = inspect
  -- the rest of the game's unit menu (role, party, PvP, loot ...). Opened by the addon, so the game
  -- blocks the few entries only it may run (markers, focus: those are the secure ones above)
  local more = CreateFrame("Button", nil, menu)
  more:SetPoint("TOPRIGHT", -PADDING, -PADDING - SIZE - GAP - 4)
  more:SetSize((w - 2 * PADDING - GAP) / 2, SIZE)
  more.hl = more:CreateTexture(nil, "BACKGROUND")
  more.hl:SetAllPoints()
  more.hl:Hide()
  more.text = more:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  more.text:SetPoint("LEFT", 6, 0)
  more.text:SetText("MORE …")
  more:SetScript("OnEnter", function(self) self.hl:Show() end)
  more:SetScript("OnLeave", function(self) self.hl:Hide() end)
  menu.more = more
  more:Hide() -- (opened the game's menu from the addon: see OpenUnitMenu)
  self.quickMenuReady = true
  for _, f in ipairs(self.groupButtons or {}) do self:AddQuickMenuTo(f) end
  for _, f in pairs(self.frames) do
    SecureHandlerSetFrameRef(f, "nufquick", menu)
    header:WrapScript(f, "OnClick", PRE_CLICK)
  end
  self:StyleQuickMenu()
end

function NUF:StyleQuickMenu()
  if not menu then return end
  local sr, sg, sb = self:Color("surface")
  local br, bg, bb = self:Color("border")
  NUF:StyleBox(menu.box, math.min(self.db.radius, 10), sr, sg, sb, br, bg, bb, 0.97)
  local tr, tg, tb = self:Color("track")
  for _, b in ipairs(menu.entries) do
    self:ShapeTexture(b.hl, math.min(self.db.radius, 6))
    b.hl:SetVertexColor(tr, tg, tb, 1)
  end
  for _, b in ipairs({ menu.focus, menu.inspect, menu.more, menu.close }) do
    self:ShapeTexture(b.hl, math.min(self.db.radius, 6))
    b.hl:SetVertexColor(tr, tg, tb, 1)
    self:SetFont(b.text, true, b == menu.close and 14 or 10)
    b.text:SetTextColor(self:Color("text"))
  end
end

-- a frame made later (a group cell): the same click snippet (out of combat)
function NUF:AddQuickMenuTo(f)
  if not menu or f.nufQuick then return end
  f.nufQuick = true
  SecureHandlerSetFrameRef(f, "nufquick", menu)
  header:WrapScript(f, "OnClick", PRE_CLICK)
end

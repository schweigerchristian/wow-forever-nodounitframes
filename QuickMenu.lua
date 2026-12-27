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
  if not unit or not UnitExists(unit) then return end
  local keys = ""
  if IsAltKeyDown() then keys = keys .. "alt-" end
  if IsControlKeyDown() then keys = keys .. "ctrl-" end
  if IsShiftKeyDown() then keys = keys .. "shift-" end
  local side = SecureCmdOptionParse("[@" .. unit .. ",harm] harm; help")
  local key = side .. "-" .. keys .. button
  if self:GetAttribute("nufgame-" .. key) then
    -- the game's menu on a click with a key: renamed to the virtual button "nufmenu", which does
    -- nothing itself ("*type-nufmenu" is empty); the addon opens the menu after the click
    return "nufmenu"
  end
  if not self:GetAttribute("nufquick-" .. key) then return end
  local m = self:GetFrameRef("nufquick")
  m:SetAttribute("unit", unit)
  for i = 0, 8 do
    m:GetFrameRef("mark" .. i):SetAttribute("macrotext", "/tm [@" .. unit .. "] " .. i)
  end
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
  if UnitIsUnit(unit, "player") then return "SELF" end
  if UnitIsUnit(unit, "pet") then return "PET" end
  if UnitIsPlayer(unit) then
    if not UnitIsFriend("player", unit) then return "ENEMY_PLAYER" end
    if UnitInRaid and UnitInRaid(unit) then return "RAID_PLAYER" end
    if UnitInParty and UnitInParty(unit) then return "PARTY" end
    return "PLAYER"
  end
  return "TARGET"
end

function NUF:OpenUnitMenu(unit)
  if not (unit and UnitExists(unit)) or not UnitPopup_OpenMenu then return end
  pcall(UnitPopup_OpenMenu, menuType(unit), { unit = unit, name = UnitName(unit) })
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
  focus:SetPoint("RIGHT", -PADDING, 0)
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
  focus:ClearAllPoints()
  focus:SetPoint("TOPLEFT", PADDING, -PADDING - SIZE - GAP - 4)
  focus:SetWidth((w - 2 * PADDING - GAP) / 2)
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
  more:SetScript("OnClick", function()
    local unit = menu:GetAttribute("unit")
    if not InCombatLockdown() then menu:Hide() end
    NUF:OpenUnitMenu(unit)
  end)
  menu.more = more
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
  for _, b in ipairs({ menu.focus, menu.more }) do
    self:ShapeTexture(b.hl, math.min(self.db.radius, 6))
    b.hl:SetVertexColor(tr, tg, tb, 1)
    self:SetFont(b.text, true, 10)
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

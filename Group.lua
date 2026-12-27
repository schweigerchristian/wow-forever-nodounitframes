-- Party and raid grid: one simple cell per member, laid out by the game's secure group header
-- (so the roster can change in combat). A cell shows: health in the class colour with incoming
-- heals, the name (dark or light, whichever reads on the colour), the role icon, up to a few
-- debuffs with their type colour, dead / ghost / offline, out-of-range fading, an orange border on
-- aggro and a white one on your target. Click casting works on every cell.
local _, NUF = ...
local issecret = NUF.issecret

local MAX_BUTTONS = 40
NUF.groupButtons = {}
local byUnit = {}
local header, holder, handle

----------------------------------------------------------------------------------------------------
-- a cell

local function textPair(cell)
  -- the name twice: on the fill (dark on light class colours) and on the empty part (light), each
  -- cut at the fill's edge
  local bar, fill = cell.health, cell.health:GetStatusBarTexture()
  cell.onFill = CreateFrame("Frame", nil, bar)
  cell.onFill:SetClipsChildren(true)
  cell.onFill:SetPoint("TOPLEFT", bar, "TOPLEFT")
  cell.onFill:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
  cell.onTrack = CreateFrame("Frame", nil, bar)
  cell.onTrack:SetClipsChildren(true)
  cell.onTrack:SetPoint("TOPLEFT", fill, "TOPRIGHT")
  cell.onTrack:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
  for _, h in ipairs({ cell.onFill, cell.onTrack }) do h:SetFrameLevel(bar:GetFrameLevel() + 3) end
  cell.nameFill = cell.onFill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cell.nameTrack = cell.onTrack:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cell.statusFill = cell.onFill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cell.statusTrack = cell.onTrack:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  for _, fs in ipairs({ cell.nameFill, cell.nameTrack, cell.statusFill, cell.statusTrack }) do
    fs:SetWordWrap(false)
  end
end

function NUF:InitGroupButton(cell)
  cell.nufGroup = true
  cell:RegisterForClicks("AnyUp")
  cell.box = NUF:CreateBox(cell)
  cell.health = NUF:CreateBar(cell, true)
  cell.power = NUF:CreateBar(cell)
  textPair(cell)
  cell.role = cell:CreateTexture(nil, "OVERLAY")
  local roleHolder = CreateFrame("Frame", nil, cell)
  roleHolder:SetAllPoints()
  roleHolder:SetFrameLevel(cell.health:GetFrameLevel() + 5)
  cell.role:SetParent(roleHolder)
  cell.role:SetDrawLayer("OVERLAY")
  cell:HookScript("OnEnter", function(self)
    if GameTooltip_SetDefaultAnchor then GameTooltip_SetDefaultAnchor(GameTooltip, self) end
    local unit = self:GetAttribute("unit")
    if unit and GameTooltip:SetUnit(unit) then GameTooltip:Show() end
  end)
  cell:HookScript("OnLeave", function() GameTooltip:Hide() end)
  cell:HookScript("OnClick", function(self, mouse)
    if mouse == "nufmenu" then NUF:OpenUnitMenu(self:GetAttribute("unit")) end
  end)
  cell:HookScript("OnAttributeChanged", function(self, name)
    if name == "unit" then NUF:GroupUnitChanged(self) end
  end)
  NUF.groupButtons[#NUF.groupButtons + 1] = cell
  if NUF.db then NUF:LayoutCell(cell) end
end

-- debuffs: a small game-drawn aura row in the cell's bottom right corner
function NUF:CellAuras(cell)
  if cell.debuffs ~= nil or not self.MakeAuraBox then return end
  local g = self.db.group
  cell.debuffs = self:MakeAuraBox(cell, "HARMFUL", g.debuffMax, g.debuffSize, true, false) or false
  if cell.debuffs then
    cell.debuffs:SetFrameLevel(cell.health:GetFrameLevel() + 6)
    pcall(function()
      cell.debuffs:ClearAllPoints()
      cell.debuffs:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -3, 3)
      cell.debuffs:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
      cell.debuffs:SetFlowLayoutGrowthDirection(AnchorUtil.FlowDirection.Left, AnchorUtil.FlowDirection.Up)
    end)
  end
end

-- sizes and fonts (out of combat: the cells are secure)
function NUF:LayoutCell(cell)
  if InCombatLockdown() then return end
  local g, db = self.db.group, self.db
  local w, h = g.width, g.height
  cell:SetSize(w, h)
  local r = math.min(db.radius, 6)
  local powerH = g.power and math.max(3, math.floor(h / 10)) or 0
  cell.health:ClearAllPoints()
  cell.health:SetPoint("TOPLEFT", 2, -2)
  NUF:SizeBar(cell.health, w - 4, h - 4 - (powerH > 0 and powerH + 1 or 0), math.max(0, r - 2))
  cell.power:ClearAllPoints()
  cell.power:SetPoint("TOPLEFT", cell.health, "BOTTOMLEFT", 0, -1)
  NUF:SizeBar(cell.power, w - 4, math.max(powerH, 1), 0)
  cell.power:SetShown(powerH > 0)
  for _, fs in ipairs({ cell.nameFill, cell.nameTrack }) do
    NUF:SetFont(fs, false, g.fontSize, nil, fs == cell.nameFill)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", cell.health, "TOPLEFT", 5, -4)
    fs:SetPoint("RIGHT", cell.health, "RIGHT", -18, 0)
    fs:SetJustifyH("LEFT")
  end
  for _, fs in ipairs({ cell.statusFill, cell.statusTrack }) do
    NUF:SetFont(fs, true, math.max(8, g.fontSize - 2), nil, fs == cell.statusFill)
    fs:ClearAllPoints()
    fs:SetPoint("BOTTOMLEFT", cell.health, "BOTTOMLEFT", 5, 4)
    fs:SetJustifyH("LEFT")
  end
  cell.role:SetSize(12, 12)
  cell.role:ClearAllPoints()
  cell.role:SetPoint("TOPRIGHT", cell.health, "TOPRIGHT", -3, -3)
  self:CellAuras(cell)
  self:UpdateCell(cell)
end

----------------------------------------------------------------------------------------------------
-- updates

local function luminance(r, g, b) return 0.299 * r + 0.587 * g + 0.114 * b end

local function cellColor(unit)
  local _, class = UnitClass(unit)
  if NUF.db.classColors then
    local r, g, b = NUF:ClassColor(class)
    if r then return r, g, b end
  end
  return NUF:Color("health")
end

local calc
local function incoming(cell, unit, max)
  local inc = cell.health.incoming
  if not NUF.db.incomingHeals then inc:SetValue(0) return end
  inc:SetMinMaxValues(0, max)
  if calc == nil then
    calc = CreateUnitHealPredictionCalculator and CreateUnitHealPredictionCalculator() or false
    if calc and Enum.UnitIncomingHealClampMode and calc.SetIncomingHealClampMode then
      pcall(calc.SetIncomingHealClampMode, calc, Enum.UnitIncomingHealClampMode.MissingHealth)
    end
  end
  if calc then
    calc:ResetPredictedValues()
    UnitGetDetailedHealPrediction(unit, "player", calc)
    inc:SetValue((calc:GetIncomingHeals()))
  else
    inc:SetValue(UnitGetIncomingHeals and UnitGetIncomingHeals(unit) or 0)
  end
end

function NUF:UpdateCellHealth(cell)
  local unit = cell.unit
  if not unit or not UnitExists(unit) then return end
  local max = UnitHealthMax(unit)
  cell.health:SetMinMaxValues(0, max)
  local status
  if not UnitIsConnected(unit) then status = "OFFLINE"
  elseif UnitIsGhost and UnitIsGhost(unit) then status = "GHOST"
  elseif UnitIsDeadOrGhost(unit) then status = "DEAD" end
  cell.health:SetValue(status and 0 or UnitHealth(unit))
  -- the bottom line: dead / offline, else the health text set for the grid
  local g = self.db.group
  local lines = { cell.statusFill, cell.statusTrack }
  if status or (g.healthText == "none" and not g.percent) then
    for _, fs in ipairs(lines) do fs:SetText(status or "") end
  else
    local pct = g.percent and self.PercentOf(UnitHealthPercent, unit) or nil
    if not self.WriteBarText(lines, g, g.healthText, UnitHealth(unit), max, pct) then
      for _, fs in ipairs(lines) do fs:SetText("") end
    end
  end
  cell.health.track:SetVertexColor(self:Color("track"))
  local ir2, ig2, ib2 = self:Color("incoming")
  cell.health.incoming:GetStatusBarTexture():SetVertexColor(ir2, ig2, ib2, 0.55)
  local r, g, b = cellColor(unit)
  if status then r, g, b = self:Color("muted") end
  cell.health:GetStatusBarTexture():SetVertexColor(r, g, b, 0.85)
  -- text on the fill: dark on light colours (priest, rogue, druid ...), light on dark ones
  local dark = luminance(r, g, b) > 0.62
  local ir, ig, ib = self:Color(dark and "ink" or "text")
  cell.nameFill:SetTextColor(ir, ig, ib)
  cell.statusFill:SetTextColor(ir, ig, ib)
  pcall(incoming, cell, unit, max)
end

local POWER_KEYS = { MANA = "mana", RAGE = "rage", ENERGY = "energy", FOCUS = "energy" }
function NUF:UpdateCellPower(cell)
  local unit = cell.unit
  if not self.db.group.power or not unit or not UnitExists(unit) then return end
  cell.power:SetMinMaxValues(0, UnitPowerMax(unit))
  cell.power:SetValue(UnitPower(unit))
  local _, token = UnitPowerType(unit)
  cell.power:GetStatusBarTexture():SetVertexColor(self:Color(token and POWER_KEYS[token] or "mana"))
  cell.power.track:SetVertexColor(self:Color("track"))
end

function NUF:UpdateCellBorder(cell)
  local unit = cell.unit
  local db = self.db
  local sr, sg, sb = self:Color("surface")
  local br, bg, bb = self:Color("border")
  local w = 1
  local s = unit and UnitExists(unit) and UnitThreatSituation(unit)
  if s and not issecret(s) and s >= 2 then
    br, bg, bb = self:Color("hostile")
    w = 2
  elseif unit and UnitExists(unit) and UnitIsUnit(unit, "target") then
    br, bg, bb = self:Color("target")
    w = 2
  end
  NUF:StyleBox(cell.box, math.min(db.radius, 6), sr, sg, sb, br, bg, bb, db.opacity * db.alpha.surface, w,
    db.opacity * (w > 1 and 1 or db.alpha.border))
end

function NUF:UpdateCellInfo(cell)
  local unit = cell.unit
  if not unit or not UnitExists(unit) then return end
  local name = UnitName(unit) or ""
  self:SetNameText(cell.nameFill, name)
  self:SetNameText(cell.nameTrack, name)
  local tr, tg, tb = self:Color("text")
  cell.nameTrack:SetTextColor(tr, tg, tb)
  cell.statusTrack:SetTextColor(self:Color("muted"))
  local role = self.db.roleIcons and UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
  if role == "TANK" or role == "HEALER" or role == "DAMAGER" then
    self:SetRoleIcon(cell.role, role)
    cell.role:Show()
  else
    cell.role:Hide()
  end
end

function NUF:UpdateCellRange(cell)
  local unit = cell.unit
  if not unit or not UnitExists(unit) or not self.db.fadeOutOfRange then cell:SetAlpha(1) return end
  local spell = self:RangeSpell(true)
  local inRange
  if spell and C_Spell and C_Spell.IsSpellInRange then inRange = C_Spell.IsSpellInRange(spell, unit) end
  if inRange == nil and UnitInRange then inRange = UnitInRange(unit) end
  if inRange == nil then
    cell:SetAlpha(1)
  elseif issecret(inRange) then
    if cell.SetAlphaFromBoolean then cell:SetAlphaFromBoolean(inRange, 1, self.db.rangeAlpha) else cell:SetAlpha(1) end
  else
    cell:SetAlpha(inRange and 1 or self.db.rangeAlpha)
  end
end

function NUF:UpdateCell(cell)
  if not cell.unit or not UnitExists(cell.unit) then return end
  self:Try("cell", function()
    self:UpdateCellInfo(cell)
    self:UpdateCellHealth(cell)
    self:UpdateCellPower(cell)
    self:UpdateCellBorder(cell)
    self:UpdateCellRange(cell)
  end)
end

-- a cell got another member (roster change): the unit map and its debuff row follow
function NUF:GroupUnitChanged(cell)
  if cell.unit then
    local list = byUnit[cell.unit]
    if list then list[cell] = nil end
  end
  local unit = cell:GetAttribute("unit")
  cell.unit = unit
  if unit then
    byUnit[unit] = byUnit[unit] or {}
    byUnit[unit][cell] = true
  end
  if cell.debuffs then
    pcall(cell.debuffs.SetUnit, cell.debuffs, "none")
    if unit and self.db.group.debuffs then pcall(cell.debuffs.SetUnit, cell.debuffs, unit) end
  end
  if self.db then self:UpdateCell(cell) end
end

local function forUnit(unit, fn)
  local list = byUnit[unit]
  if not list then return end
  for cell in pairs(list) do
    if cell.unit == unit and cell:IsVisible() then fn(cell) end
  end
end

local function forAll(fn)
  for _, cell in ipairs(NUF.groupButtons) do
    if cell:IsVisible() then fn(cell) end
  end
end

local ev = CreateFrame("Frame")
local UNIT_EVENTS = {
  UNIT_HEALTH = "UpdateCellHealth", UNIT_MAXHEALTH = "UpdateCellHealth", UNIT_HEAL_PREDICTION = "UpdateCellHealth",
  UNIT_CONNECTION = "UpdateCell", UNIT_FLAGS = "UpdateCellHealth", UNIT_NAME_UPDATE = "UpdateCellInfo",
  UNIT_THREAT_SITUATION_UPDATE = "UpdateCellBorder", UNIT_POWER_UPDATE = "UpdateCellPower",
  UNIT_MAXPOWER = "UpdateCellPower", UNIT_DISPLAYPOWER = "UpdateCellPower",
}
ev:SetScript("OnEvent", function(_, event, unit)
  local method = UNIT_EVENTS[event]
  if method then
    forUnit(unit, function(cell) NUF[method](NUF, cell) end)
  elseif event == "PLAYER_TARGET_CHANGED" then
    forAll(function(cell) NUF:UpdateCellBorder(cell) end)
  else -- roster, roles
    forAll(function(cell) NUF:UpdateCell(cell) end)
  end
end)

local elapsed = 0
local function tick(_, e)
  elapsed = elapsed + e
  if elapsed < 0.25 then return end
  elapsed = 0
  forAll(function(cell) NUF:UpdateCellRange(cell) end)
end

----------------------------------------------------------------------------------------------------
-- the header: groups as columns (or rows), 5 per group

local function configureHeader()
  local g = NUF.db.group
  local rows = g.direction == "rows"
  header:SetAttribute("showPlayer", true)
  header:SetAttribute("showParty", g.party)
  header:SetAttribute("showRaid", true)
  header:SetAttribute("showSolo", not NUF.db.locked)
  header:SetAttribute("groupBy", "GROUP")
  header:SetAttribute("groupingOrder", "1,2,3,4,5,6,7,8")
  header:SetAttribute("maxColumns", 8)
  header:SetAttribute("unitsPerColumn", 5)
  header:SetAttribute("cellw", g.width)
  header:SetAttribute("cellh", g.height)
  if rows then
    -- a group per row: members side by side, groups downwards
    header:SetAttribute("point", "LEFT")
    header:SetAttribute("xOffset", g.spacing)
    header:SetAttribute("yOffset", 0)
    header:SetAttribute("columnAnchorPoint", "TOP")
    header:SetAttribute("columnSpacing", g.spacing)
  else
    -- a group per column: members downwards, groups side by side
    header:SetAttribute("point", "TOP")
    header:SetAttribute("xOffset", 0)
    header:SetAttribute("yOffset", -g.spacing)
    header:SetAttribute("columnAnchorPoint", "LEFT")
    header:SetAttribute("columnSpacing", g.spacing)
  end
end

-- Blizzard's party and raid frames out of the way
local hidden = CreateFrame("Frame")
hidden:Hide()
local function hideBlizzard()
  if not NUF.db.group.hideBlizzard then return end
  for _, name in ipairs({ "CompactRaidFrameManager", "CompactRaidFrameContainer", "CompactPartyFrame", "PartyFrame" }) do
    local f = _G[name]
    if f then
      pcall(f.UnregisterAllEvents, f)
      pcall(f.Hide, f)
      pcall(f.SetParent, f, hidden)
    end
  end
  for i = 1, 4 do
    local f = _G["PartyMemberFrame" .. i]
    if f then
      pcall(f.UnregisterAllEvents, f)
      pcall(f.Hide, f)
      pcall(f.SetParent, f, hidden)
    end
  end
end

function NUF:CreateGroup()
  if header then return end
  if InCombatLockdown() then
    self:AfterCombat("group", function() self:CreateGroup() end)
    return
  end
  if not self.db.group.enabled then return end
  holder = CreateFrame("Frame", "NodoUnitFramesGroupAnchor", UIParent)
  holder:SetSize(10, 10)
  holder:SetMovable(true)
  holder:SetClampedToScreen(true)
  local p = self.db.pos.group or { "TOPLEFT", "UIParent", "TOPLEFT", 40, -260 }
  holder:SetPoint(p[1], _G[p[2]] or UIParent, p[3], p[4], p[5])

  header = CreateFrame("Frame", "NodoUnitFramesGroupHeader", holder, "SecureGroupHeaderTemplate")
  header:SetPoint("TOPLEFT", holder, "TOPLEFT")
  header:SetAttribute("template", "NodoUnitFramesGroupButtonTemplate")
  -- each new cell takes its size from the header (runs securely, also in combat)
  header:SetAttribute("initialConfigFunction", [[
    local h = self:GetParent()
    self:SetWidth(h:GetAttribute("cellw"))
    self:SetHeight(h:GetAttribute("cellh"))
  ]])
  configureHeader()
  -- all 40 cells made now, out of combat, so click casting can be set on each of them
  header:SetAttribute("startingIndex", -MAX_BUTTONS + 1)
  header:Show()
  header:SetAttribute("startingIndex", 1)
  RegisterAttributeDriver(header, "state-visibility", "[group] show; hide")

  -- a handle to move the grid while the frames are unlocked
  handle = CreateFrame("Button", nil, holder)
  handle:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", 0, 4)
  handle:SetSize(120, 18)
  handle.box = NUF:CreateBox(handle)
  handle.text = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  handle.text:SetPoint("CENTER")
  handle.text:SetText("GROUP · DRAG")
  handle:RegisterForDrag("LeftButton")
  handle:SetScript("OnDragStart", function() if not InCombatLockdown() then holder:StartMoving() end end)
  handle:SetScript("OnDragStop", function()
    holder:StopMovingOrSizing()
    local a, rel, rp, x, y = holder:GetPoint(1)
    NUF.db.pos.group = { a, rel and rel:GetName() or "UIParent", rp, math.floor(x + 0.5), math.floor(y + 0.5) }
  end)
  handle:Hide()

  for event in pairs(UNIT_EVENTS) do pcall(ev.RegisterEvent, ev, event) end
  for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_ENTERING_WORLD" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  ev:SetScript("OnUpdate", tick)

  self:LayoutGroup()
  self:ApplyAllBindings()
  if self.AddQuickMenuTo then
    for _, cell in ipairs(self.groupButtons) do self:AddQuickMenuTo(cell) end
  end
  self:AfterCombat("blizzgroup", hideBlizzard)
end

-- sizes, spacing and direction changed (out of combat)
function NUF:LayoutGroup()
  if not header then return end
  if InCombatLockdown() then
    self:AfterCombat("layoutGroup", function() self:LayoutGroup() end)
    return
  end
  holder:SetScale(self.db.group.scale)
  for _, cell in ipairs(self.groupButtons) do self:LayoutCell(cell) end
  configureHeader()
  -- (the header lays its cells out again when an attribute changes)
  header:SetAttribute("unitsPerColumn", 5)
  local sr, sg, sb = self:Color("surface")
  local br, bg, bb = self:Color("border")
  NUF:StyleBox(handle.box, math.min(self.db.radius, 6), sr, sg, sb, br, bg, bb, 0.95)
  NUF:SetFont(handle.text, true, 9)
  handle.text:SetTextColor(self:Color("muted"))
end

-- unlocked: the handle shows, and the grid shows you even when you're alone
function NUF:GroupUnlocked(unlocked)
  if not header then return end
  handle:SetShown(unlocked)
  header:SetAttribute("showSolo", unlocked)
  UnregisterAttributeDriver(header, "state-visibility")
  RegisterAttributeDriver(header, "state-visibility", unlocked and "show" or "[group] show; hide")
end

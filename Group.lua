-- Party and raid grids: one simple cell per member, laid out by the game's secure group headers
-- (so the roster can change in combat). A cell shows: health in the class colour with incoming
-- heals, the name (dark or light, whichever reads on the colour), the role icon, an optional round
-- portrait, up to a few debuffs with their type colour, dead / ghost / offline, out-of-range
-- fading, an orange border on aggro and a white one on your target. Click casting works on every cell.
--
-- Party: one header. Raid: one header per raid group (1-8), each with its own position; while the
-- frames are unlocked they can be dragged one by one and snap to each other ("magnetic"), the gap
-- between docked groups being the spacing set for the raid. Party and raid have separate settings
-- (db.group.party / db.group.raid).
local _, NUF = ...
local issecret = NUF.issecret
local yes, plain, connected = NUF.yes, NUF.plain, NUF.connected

NUF.groupButtons = {}
local byUnit = {}
local groups = {} -- { mode = "party" | "raid", index, holder, header, handle }

local SNAP = 16 -- how close (in UI units) a dragged raid group snaps to another

----------------------------------------------------------------------------------------------------
-- settings

local DEFAULTS = {
  party = { enabled = true, scale = 1, width = 110, height = 44, spacing = 3, direction = "vertical",
    sort = "group", portrait = false, fontSize = 11, power = true, powerHeight = 4, healthText = "none",
    percent = false, numbers = "short", debuffs = true, debuffSize = 16, debuffMax = 3,
    hots = true, hotSize = 12, hotMax = 4, marker = true, markerSize = 20 },
  -- pets: their own grid (hunter, warlock pets ...), coloured in the owner's class colour
  pets = { enabled = true, raid = true, party = true, scale = 1, width = 72, height = 24, spacing = 2, direction = "vertical",
    perLine = 5, sort = "group", portrait = false, fontSize = 10, power = false, powerHeight = 2, healthText = "none",
    percent = false, numbers = "short", debuffs = false, debuffSize = 12, debuffMax = 2,
    hots = true, hotSize = 10, hotMax = 3 },
  raid = { enabled = true, scale = 1, width = 90, height = 40, spacing = 3, direction = "vertical",
    sort = "group", portrait = false, fontSize = 11, power = false, powerHeight = 3, healthText = "none",
    percent = false, numbers = "short", debuffs = true, debuffSize = 14, debuffMax = 3,
    hots = true, hotSize = 12, hotMax = 4, marker = true, markerSize = 14 },
}
NUF.GROUP_DEFAULTS = DEFAULTS

function NUF:GroupCfg(mode) return self.db.group[mode] end

-- the first grid version kept one flat set: carried over into both
function NUF:MigrateGroup()
  local g = self.db.group
  if type(g.party) == "table" and type(g.raid) == "table" then
    for mode, d in pairs(DEFAULTS) do
      g[mode] = g[mode] or {}
      for k, v in pairs(d) do if g[mode][k] == nil then g[mode][k] = v end end
    end
    return
  end
  local old = {}
  for k, v in pairs(g) do old[k] = v end
  for mode, d in pairs(DEFAULTS) do
    local c = {}
    for k, v in pairs(d) do c[k] = v end
    for _, k in ipairs({ "scale", "width", "height", "spacing", "fontSize", "power", "healthText", "percent",
      "numbers", "debuffs", "debuffSize", "debuffMax" }) do
      if old[k] ~= nil and mode ~= "pets" then c[k] = old[k] end
    end
    if old.direction then c.direction = old.direction == "rows" and "horizontal" or "vertical" end
    g[mode] = c
  end
  g.party.enabled = old.party ~= false and old.enabled ~= false
  g.raid.enabled = old.enabled ~= false
  for _, k in ipairs({ "enabled", "scale", "width", "height", "spacing", "direction", "fontSize",
    "power", "healthText", "percent", "numbers", "debuffs", "debuffSize", "debuffMax" }) do
    g[k] = nil
  end
  if g.hideBlizzard == nil then g.hideBlizzard = true end
end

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
  cell.cutMode = "fill"
  cell.nameFill = cell.onFill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cell.nameTrack = cell.onTrack:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  NUF:NameFont(cell.nameFill)
  NUF:NameFont(cell.nameTrack)
  cell.statusFill = cell.onFill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  cell.statusTrack = cell.onTrack:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  for _, fs in ipairs({ cell.nameFill, cell.nameTrack, cell.statusFill, cell.statusTrack }) do
    fs:SetWordWrap(false)
  end
end

-- what a cell is made of (also used by the test mode's look-alike cells)
local function cellParts(cell)
  cell.box = NUF:CreateBox(cell)
  cell.portrait = cell:CreateTexture(nil, "ARTWORK")
  cell.portraitMask = cell:CreateMaskTexture()
  cell.portraitMask:SetTexture(NUF.MEDIA .. "Circle", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  cell.portraitMask:SetAllPoints(cell.portrait)
  cell.portrait:AddMaskTexture(cell.portraitMask)
  cell.health = NUF:CreateBar(cell, true)
  cell.power = NUF:CreateBar(cell)
  textPair(cell)
  local roleHolder = CreateFrame("Frame", nil, cell)
  roleHolder:SetAllPoints()
  roleHolder:SetFrameLevel(cell.health:GetFrameLevel() + 5)
  cell.role = roleHolder:CreateTexture(nil, "OVERLAY")
  -- the raid target marker (star, skull ...); a layer below, so rez and ready check stay on top
  cell.marker = roleHolder:CreateTexture(nil, "ARTWORK")
  cell.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  cell.marker:Hide()
  -- someone is casting a resurrection on this member: the game's rez symbol in the middle
  cell.rez = roleHolder:CreateTexture(nil, "OVERLAY")
  cell.rez:SetTexture("Interface\\RaidFrame\\Raid-Icon-Rez")
  cell.rez:SetPoint("CENTER", cell, "CENTER")
  cell.rez:Hide()
  -- ready check: the game's tick / cross / question mark in the middle, while it runs and a few
  -- seconds after
  cell.ready = roleHolder:CreateTexture(nil, "OVERLAY")
  cell.ready:SetPoint("CENTER", cell, "CENTER")
  cell.ready:Hide()
end

-- where the two name halves are cut. With readable health: at the computed width (the fill texture's
-- own edge isn't laid out until the bar changes, which left full cells without a name); with hidden
-- health: at the fill texture's edge, which the game moves
local function cutText(cell, cur, max)
  local bar, onFill, onTrack = cell.health, cell.onFill, cell.onTrack
  if issecret(cur) or issecret(max) or not max or max <= 0 then
    if cell.cutMode ~= "fill" then
      local fill = bar:GetStatusBarTexture()
      onFill:ClearAllPoints()
      onFill:SetPoint("TOPLEFT", bar, "TOPLEFT")
      onFill:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
      onTrack:ClearAllPoints()
      onTrack:SetPoint("TOPLEFT", fill, "TOPRIGHT")
      onTrack:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
      cell.cutMode = "fill"
    end
    return
  end
  if cell.cutMode ~= "plain" then
    onFill:ClearAllPoints()
    onFill:SetPoint("TOPLEFT", bar, "TOPLEFT")
    onFill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT")
    onTrack:ClearAllPoints()
    onTrack:SetPoint("TOPRIGHT", bar, "TOPRIGHT")
    onTrack:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
    cell.cutMode = "plain"
  end
  local width = bar:GetWidth()
  local w = width * math.min(1, math.max(0, cur / max))
  onFill:SetWidth(math.max(w, 0.01))
  onTrack:SetWidth(math.max(width - w, 0.01))
end
NUF.CutCellText = cutText

function NUF:InitGroupButton(cell)
  cell.nufGroup = true
  cell.mode = cell:GetParent() and cell:GetParent().nufMode or "raid"
  cell:RegisterForClicks("AnyUp")
  cellParts(cell)
  cell:HookScript("OnEnter", function(self)
    if GameTooltip_SetDefaultAnchor then GameTooltip_SetDefaultAnchor(GameTooltip, self) end
    -- (cell.unit, not the attribute: a party pet's cell has none of its own)
    local unit = self.unit
    if unit and GameTooltip:SetUnit(unit) then GameTooltip:Show() end
  end)
  cell:HookScript("OnLeave", function() GameTooltip:Hide() end)
  cell:HookScript("OnAttributeChanged", function(self, name)
    if name == "unit" then NUF:GroupUnitChanged(self) end
  end)
  NUF.groupButtons[#NUF.groupButtons + 1] = cell
  if NUF.db then NUF:LayoutCell(cell) end
end

-- debuffs: a small game-drawn aura row in the cell's bottom right corner (made once: size and count
-- take effect after a reload)
-- the cell's aura rows (made once: size and count take effect after a reload), both inside the health
-- bar's bottom edge, above the power line: debuffs at the right, your own heals over time (Renew,
-- Rejuvenation, Riptide, shields ...) at the left, with the game's time swipe
-- your buffs that you cast on others (RAID: "auras the player can apply"): Riptide, Renew, Earth
-- Shield ...; your totems' auras also count as yours but aren't cast, so they stay out
local HOT_FILTERS = { "HELPFUL|PLAYER|RAID" }

function NUF:CellAuras(cell)
  if cell.debuffs ~= nil or cell.fake or not self.MakeAuraBox then return end
  local c = self:GroupCfg(cell.mode)
  local Flow = AnchorUtil and AnchorUtil.FlowDirection
  cell.debuffs = self.MakeAuraBox(cell, "HARMFUL", c.debuffMax, c.debuffSize, true, false) or false
  if cell.debuffs then
    cell.debuffs:SetFrameLevel(cell.health:GetFrameLevel() + 6)
    pcall(function()
      cell.debuffs:ClearAllPoints()
      cell.debuffs:SetPoint("BOTTOMRIGHT", cell.health, "BOTTOMRIGHT", -2, 2)
      cell.debuffs:SetFlowLayoutAnchorPoint("BOTTOMRIGHT")
      cell.debuffs:SetFlowLayoutGrowthDirection(Flow.Left, Flow.Up)
    end)
  end
  for _, filter in ipairs(HOT_FILTERS) do
    cell.hots = self.MakeAuraBox(cell, filter, c.hotMax, c.hotSize, false, false)
    if cell.hots then break end
  end
  cell.hots = cell.hots or false
  if cell.hots then
    cell.hots:SetFrameLevel(cell.health:GetFrameLevel() + 6)
    pcall(function()
      cell.hots:ClearAllPoints()
      cell.hots:SetPoint("BOTTOMLEFT", cell.health, "BOTTOMLEFT", 2, 2)
      cell.hots:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
      cell.hots:SetFlowLayoutGrowthDirection(Flow.Right, Flow.Up)
    end)
  end
end

-- the raid target marker's place. Party: outside, left of the cell's top left corner (above it when
-- the party runs horizontally, where the next cell is at the left). Raid: inside, top centre
function NUF:LayoutMarker(cell)
  local c = self:GroupCfg(cell.mode)
  if not c.markerSize then return end -- (pets have none)
  local m, size = cell.marker, c.markerSize
  m:ClearAllPoints()
  if cell.mode ~= "party" then
    size = math.min(size, c.height - 4)
    m:SetPoint("TOP", cell, "TOP", 0, -2)
  elseif c.direction == "horizontal" then
    m:SetPoint("BOTTOMLEFT", cell, "TOPLEFT", 0, 3)
  else
    m:SetPoint("TOPRIGHT", cell, "TOPLEFT", -3, 0)
  end
  m:SetSize(size, size)
end

-- sizes and fonts (out of combat: the cells are secure)
function NUF:LayoutCell(cell)
  if InCombatLockdown() then return end
  local c, db = self:GroupCfg(cell.mode), self.db
  local w, h = c.width, c.height
  cell:SetSize(w, h)
  local r = math.min(NUF:Radius(), 6)
  local left = 2
  cell.portrait:SetShown(c.portrait)
  if c.portrait then
    local d = h - 6
    cell.portrait:ClearAllPoints()
    cell.portrait:SetPoint("LEFT", 3, 0)
    cell.portrait:SetSize(d, d)
    left = d + 6
  end
  -- the power bar is just a thin line under the health (no numbers in the cells)
  local powerH = c.power and (c.powerHeight or 3) or 0
  local barW = w - left - 2
  cell.health:ClearAllPoints()
  cell.health:SetPoint("TOPLEFT", left, -2)
  NUF:SizeBar(cell.health, barW, h - 4 - (powerH > 0 and powerH + 1 or 0), math.max(0, r - 2))
  cell.power:ClearAllPoints()
  cell.power:SetPoint("TOPLEFT", cell.health, "BOTTOMLEFT", 0, -1)
  NUF:SizeBar(cell.power, barW, math.max(powerH, 1), 0)
  cell.power:SetShown(powerH > 0)
  for _, fs in ipairs({ cell.nameFill, cell.nameTrack }) do
    NUF:SetFont(fs, false, c.fontSize, nil, fs == cell.nameFill)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", cell.health, "TOPLEFT", 5, -4)
    fs:SetPoint("RIGHT", cell.health, "RIGHT", -18, 0)
    fs:SetJustifyH("LEFT")
  end
  for _, fs in ipairs({ cell.statusFill, cell.statusTrack }) do
    NUF:SetFont(fs, true, math.max(8, c.fontSize - 2), nil, fs == cell.statusFill)
    fs:ClearAllPoints()
    fs:SetPoint("BOTTOMLEFT", cell.health, "BOTTOMLEFT", 5, 4)
    fs:SetJustifyH("LEFT")
  end
  local rezSize = math.min(24, h - 8)
  cell.rez:SetSize(rezSize, rezSize)
  cell.ready:SetSize(rezSize, rezSize)
  cell.role:SetSize(12, 12)
  cell.role:ClearAllPoints()
  cell.role:SetPoint("TOPRIGHT", cell.health, "TOPRIGHT", -3, -3)
  self:LayoutMarker(cell)
  self:CellAuras(cell)
  self:LayoutDispel(cell)
  self:UpdateCell(cell)
end

----------------------------------------------------------------------------------------------------
-- updates

local function luminance(r, g, b) return 0.299 * r + 0.587 * g + 0.114 * b end
local DARK_TEXT_ABOVE = 0.95 -- (priest white 1.0; the next lightest, rogue yellow, 0.91, keeps light text)

-- the class colour; in dungeons and raids the game may hand the class over hidden during a fight:
-- then the class the cell had when it was last readable (a cell keeps its member until the roster
-- changes)
-- a pet's owner: pet -> player, partypet2 -> party2, raidpet7 -> raid7
local function ownerOf(unit)
  if unit == "pet" then return "player" end
  return (unit:gsub("pet", ""))
end

local function cellColor(cell, unit)
  if cell.mode == "pets" then unit = ownerOf(unit) end
  local _, class = UnitClass(unit)
  if not issecret(class) and class then cell.classFile = class else class = cell.classFile end
  if NUF.db.classColors and class then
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
  if not connected(unit) then status = "OFFLINE"
  elseif UnitIsGhost and yes(UnitIsGhost(unit)) then status = "GHOST"
  elseif yes(UnitIsDeadOrGhost(unit)) then status = "DEAD" end
  local cur = status and 0 or UnitHealth(unit)
  cell.health:SetValue(cur)
  cutText(cell, cur, max)
  -- the bottom line: dead / offline, else the health text set for the grid
  local c = self:GroupCfg(cell.mode)
  local lines = { cell.statusFill, cell.statusTrack }
  if status or (c.healthText == "none" and not c.percent) then
    for _, fs in ipairs(lines) do fs:SetText(status or "") end
  else
    local pct = c.percent and self.PercentOf(UnitHealthPercent, unit) or nil
    if not self.WriteBarText(lines, c, c.healthText, UnitHealth(unit), max, pct) then
      for _, fs in ipairs(lines) do fs:SetText("") end
    end
  end
  cell.health.track:SetVertexColor(self:Color("track"))
  local ir, ig, ib = self:Color("incoming")
  cell.health.incoming:GetStatusBarTexture():SetVertexColor(ir, ig, ib, 0.55)
  local r, g, b = cellColor(cell, unit)
  if status then r, g, b = self:Color("muted") end
  cell.health:GetStatusBarTexture():SetVertexColor(r, g, b, 0.85)
  -- text on the fill: light, only on nearly white fills (priests) dark
  local dark = luminance(r, g, b) > DARK_TEXT_ABOVE
  local tr, tg, tb = self:Color(dark and "ink" or "text")
  cell.nameFill:SetTextColor(tr, tg, tb)
  cell.statusFill:SetTextColor(tr, tg, tb)
  if NUF.blizzard then
    NUF:FillText(cell.nameFill, r, g, b)
    NUF:FillText(cell.statusFill, r, g, b)
  end
  pcall(incoming, cell, unit, max)
end

local POWER_KEYS = { MANA = "mana", RAGE = "rage", ENERGY = "energy", FOCUS = "energy" }
function NUF:UpdateCellPower(cell)
  local unit = cell.unit
  if not self:GroupCfg(cell.mode).power or not unit or not UnitExists(unit) then return end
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
  if not issecret(s) and s and s >= 2 then
    br, bg, bb = self:Color("aggro")
    w = 2
  elseif unit and UnitExists(unit) and yes(UnitIsUnit(unit, "target")) then
    br, bg, bb = self:Color("target")
    w = 2
  end
  NUF:StyleBox(cell.box, math.min(NUF:Radius(), 6), sr, sg, sb, br, bg, bb, db.opacity * db.alpha.surface, w,
    db.opacity * (w > 1 and 1 or db.alpha.border))
end

function NUF:UpdateCellInfo(cell)
  local unit = cell.unit
  if not unit or not UnitExists(unit) then return end
  local name = UnitName(unit) or ""
  -- party: the member's level behind the name until the maximum (the game puts the text together, so
  -- a name handed over hidden works too; an unknown level, 0 or less, isn't shown)
  local level = cell.mode == "party" and plain(UnitLevel(unit))
  if level and level > 0 and level < self.MAX_LEVEL then
    cell.nameFill:SetFormattedText("%s %d", name, level)
    cell.nameTrack:SetFormattedText("%s %d", name, level)
  else
    self:SetNameText(cell.nameFill, name)
    self:SetNameText(cell.nameTrack, name)
  end
  cell.nameTrack:SetTextColor(self:Color("text"))
  cell.statusTrack:SetTextColor(self:Color("muted"))
  -- (a role hidden in a fight: the one the cell saw last)
  local role = UnitGroupRolesAssigned and plain(UnitGroupRolesAssigned(unit))
  if role then cell.roleSeen = role else role = cell.roleSeen end
  role = self.db.roleIcons and cell.mode ~= "pets" and role
  if role == "TANK" or role == "HEALER" or role == "DAMAGER" then
    self:SetRoleIcon(cell.role, role)
    cell.role:Show()
  else
    cell.role:Hide()
  end
  if self:GroupCfg(cell.mode).portrait then SetPortraitTexture(cell.portrait, unit) end
end

function NUF:UpdateCellRange(cell)
  local unit = cell.unit
  if not unit or not UnitExists(unit) or not self.db.fadeOutOfRange then cell:SetAlpha(1) return end
  local spell = self:RangeSpell(true)
  local inRange
  if spell and C_Spell and C_Spell.IsSpellInRange then inRange = C_Spell.IsSpellInRange(spell, unit) end
  if not issecret(inRange) and inRange == nil and UnitInRange then inRange = UnitInRange(unit) end
  if not issecret(inRange) and inRange == nil then
    cell:SetAlpha(1)
  elseif issecret(inRange) then
    if cell.SetAlphaFromBoolean then cell:SetAlphaFromBoolean(inRange, 1, self.db.rangeAlpha) else cell:SetAlpha(1) end
  else
    cell:SetAlpha(inRange and 1 or self.db.rangeAlpha)
  end
end

-- a resurrection on its way (someone is casting it): shown, so nobody else starts one
function NUF:UpdateCellRez(cell)
  local unit = cell.unit
  if not unit or not UnitExists(unit) or not UnitHasIncomingResurrection then cell.rez:Hide() return end
  local v = UnitHasIncomingResurrection(unit)
  if issecret(v) then
    cell.rez:Show()
    if cell.rez.SetAlphaFromBoolean then cell.rez:SetAlphaFromBoolean(v, 1, 0) end
  else
    cell.rez:SetAlpha(1)
    cell.rez:SetShown(v and true or false)
  end
end

-- the marker may come hidden: its type can still be read (a number, or nil without a marker), and the
-- game draws a hidden number itself
function NUF:UpdateCellMarker(cell)
  local unit = cell.unit
  local index
  if unit and self:GroupCfg(cell.mode).marker and UnitExists(unit) then index = GetRaidTargetIndex(unit) end
  if type(index) == "number" then
    cell.marker:SetSpriteSheetCell(index, 4, 4)
    cell.marker:Show()
  else
    cell.marker:Hide()
  end
end

-- /nuf debug
function NUF:PrintMarkers()
  local n = 0
  for _, cell in ipairs(self.groupButtons) do
    if cell:IsVisible() and cell.unit and cell.mode ~= "pets" then
      local index = GetRaidTargetIndex(cell.unit)
      if type(index) == "number" then
        n = n + 1
        self:Print("marker on %s: %s, icon %s, size %.0f", cell.unit, issecret(index) and "hidden number" or tostring(index),
          cell.marker:IsShown() and "shown" or "off", cell.marker:GetWidth() or 0)
      end
    end
  end
  if n == 0 then self:Print("markers: none on the group") end
end

-- (atlas names, not files: SetTexture shows nothing for them; the _RAID ones are the game's own for cells)
local READY = {
  ready = READY_CHECK_READY_TEXTURE_RAID or "UI-LFG-ReadyMark-Raid",
  notready = READY_CHECK_NOT_READY_TEXTURE_RAID or "UI-LFG-DeclineMark-Raid",
  waiting = READY_CHECK_WAITING_TEXTURE_RAID or "UI-LFG-PendingMark-Raid",
}
local readySeen = {} -- unit -> its last answer in this check (kept for the seconds after it)
local readyActive = false -- a ready check running, or just finished (shown a few seconds more)
local readyActive_token

function NUF:UpdateCellReady(cell)
  local unit = cell.unit
  if not readyActive or not unit or not UnitExists(unit) or not GetReadyCheckStatus then cell.ready:Hide() return end
  local raw = GetReadyCheckStatus(unit)
  local status = plain(raw)
  -- (for reading afterwards: what the game said, per unit, at the last ready check)
  local probe = NodoUnitFramesDB.readyProbe
  if probe and #probe < 200 then
    probe[#probe + 1] = ("%s %s: %s, cell %s, size %.0f"):format(date("%H:%M:%S"), tostring(unit),
      issecret(raw) and "hidden" or tostring(raw), tostring(cell:IsVisible()), cell.ready:GetWidth() or 0)
  end
  -- after the check the game may have no answer any more: the last one seen counts, and whoever
  -- didn't answer counts as not ready
  if readyActive == "done" then status = status or readySeen[unit] else readySeen[unit] = status end
  if readyActive == "done" and status == "waiting" then status = "notready" end
  local tex = status and READY[status]
  if tex then
    cell.ready:SetAtlas(tex, false)
    cell.ready:Show()
  else
    cell.ready:Hide()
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
    self:UpdateCellRez(cell)
    self:UpdateCellReady(cell)
    self:UpdateCellMarker(cell)
  end)
end

-- a cell got another member (roster change): the unit map and its debuff row follow
-- a party member's pet: pet (yours), partypet2 ...
local function petOf(unit)
  if not unit then return nil end
  if unit == "player" then return "pet" end
  local n = unit:match("^party(%d)$")
  return n and ("partypet" .. n) or nil
end

function NUF:GroupUnitChanged(cell)
  if cell.unit then
    local list = byUnit[cell.unit]
    if list then list[cell] = nil end
  end
  local unit = cell:GetAttribute("unit")
  if cell.ownerCell then unit = petOf(cell.ownerCell:GetAttribute("unit")) end
  cell.unit = unit
  cell.classFile, cell.roleSeen = nil, nil
  if unit then
    byUnit[unit] = byUnit[unit] or {}
    byUnit[unit][cell] = true
  end
  if cell.debuffs and self.db then
    pcall(cell.debuffs.SetUnit, cell.debuffs, "none")
    if unit and self:GroupCfg(cell.mode).debuffs then pcall(cell.debuffs.SetUnit, cell.debuffs, unit) end
  end
  if cell.hots and self.db then
    pcall(cell.hots.SetUnit, cell.hots, "none")
    if unit and self:GroupCfg(cell.mode).hots then pcall(cell.hots.SetUnit, cell.hots, unit) end
  end
  if self.db then self:DispelUnit(cell) end
  if self.db then self:UpdateCell(cell) end
  -- the pet beside it follows
  if cell.petCell then self:GroupUnitChanged(cell.petCell) end
end

function NUF:UpdateCellPet(cell)
  if cell.petCell then self:GroupUnitChanged(cell.petCell) end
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
  UNIT_LEVEL = "UpdateCellInfo",
  UNIT_THREAT_SITUATION_UPDATE = "UpdateCellBorder", UNIT_POWER_UPDATE = "UpdateCellPower",
  UNIT_MAXPOWER = "UpdateCellPower", UNIT_DISPLAYPOWER = "UpdateCellPower", UNIT_PORTRAIT_UPDATE = "UpdateCellInfo",
  INCOMING_RESURRECT_CHANGED = "UpdateCellRez", READY_CHECK_CONFIRM = "UpdateCellReady",
  UNIT_PET = "UpdateCellPet",
}
ev:SetScript("OnEvent", function(_, event, unit)
  local method = UNIT_EVENTS[event]
  if method then
    forUnit(unit, function(cell) NUF[method](NUF, cell) end)
  elseif event == "PLAYER_TARGET_CHANGED" then
    forAll(function(cell) NUF:UpdateCellBorder(cell) end)
  elseif event == "RAID_TARGET_UPDATE" then
    forAll(function(cell) NUF:UpdateCellMarker(cell) end)
  elseif event == "READY_CHECK" or event == "READY_CHECK_FINISHED" then
    if event == "READY_CHECK" then
      NodoUnitFramesDB.readyProbe = { date("%H:%M:%S") .. " ready check" }
      wipe(readySeen)
    end
    readyActive = event == "READY_CHECK" and true or "done"
    local check = {}
    readyActive_token = check
    forAll(function(cell) NUF:UpdateCellReady(cell) end)
    if event == "READY_CHECK_FINISHED" then
      C_Timer.After(8, function()
        if readyActive_token ~= check then return end -- (a new check started meanwhile)
        readyActive = false
        forAll(function(cell) NUF:UpdateCellReady(cell) end)
      end)
    end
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
-- headers

local CLASS_ORDER = "WARRIOR,PALADIN,SHAMAN,DRUID,PRIEST,ROGUE,HUNTER,MAGE,WARLOCK,DEATHKNIGHT,MONK,DEMONHUNTER,EVOKER"
local ROLE_ORDER = "TANK,HEALER,DAMAGER,NONE"

-- the size of one group's area (5 cells), for placing and snapping
local PET_LINES = 4 -- the pet grid: up to 4 lines of perLine pets

-- the size of one grid's area (5 cells; pets: perLine x 4), for placing, snapping and the outline
local function groupSize(c, mode)
  local n, lines = 5, 1
  if mode == "pets" then n, lines = c.perLine, PET_LINES end
  local along = function(size) return n * size + (n - 1) * c.spacing end
  local across = function(size) return lines * size + (lines - 1) * c.spacing end
  if c.direction == "horizontal" then return along(c.width), across(c.height) end
  return across(c.width), along(c.height)
end

local function configure(gr)
  local c = NUF:GroupCfg(gr.mode)
  local h = gr.header
  local horizontal = c.direction == "horizontal"
  h:SetAttribute("cellw", c.width)
  h:SetAttribute("cellh", c.height)
  local pets = gr.mode == "pets"
  h:SetAttribute("unitsPerColumn", pets and c.perLine or 5)
  h:SetAttribute("maxColumns", pets and PET_LINES or 1)
  h:SetAttribute("columnSpacing", c.spacing)
  h:SetAttribute("columnAnchorPoint", horizontal and "TOP" or "LEFT")
  if horizontal then
    h:SetAttribute("point", "LEFT")
    h:SetAttribute("xOffset", c.spacing)
    h:SetAttribute("yOffset", 0)
  else
    h:SetAttribute("point", "TOP")
    h:SetAttribute("xOffset", 0)
    h:SetAttribute("yOffset", -c.spacing)
  end
  -- the header only adds anchors to its cells, it never takes the old ones away: after a switch of
  -- direction each cell would hang on both and the group would run diagonally. So they go here, and
  -- the attributes set below make the header place its cells again (hidden: when it shows)
  local i = 1
  local cell = h:GetAttribute("child1")
  while cell do
    cell:ClearAllPoints()
    i = i + 1
    cell = h:GetAttribute("child" .. i)
  end
  -- sorting within the group
  -- (the header redraws on every attribute: the order has to be there before grouping by it, and
  -- grouping goes off before the order is taken away)
  local by = (c.sort == "class" and "CLASS") or (c.sort == "role" and "ASSIGNEDROLE") or nil
  if by then
    h:SetAttribute("groupingOrder", by == "CLASS" and CLASS_ORDER or ROLE_ORDER)
    h:SetAttribute("groupBy", by)
  else
    h:SetAttribute("groupBy", nil)
    h:SetAttribute("groupingOrder", nil)
  end
  h:SetAttribute("sortMethod", c.sort == "name" and "NAME" or "INDEX")
  if pets then
    h:SetAttribute("showRaid", c.raid)
    h:SetAttribute("showParty", false) -- (party pets: beside their owner's cell)
    h:SetAttribute("showPlayer", true)
    h:SetAttribute("filterOnPet", true)
  elseif gr.mode == "party" then
    h:SetAttribute("showParty", true)
    h:SetAttribute("showPlayer", true)
    h:SetAttribute("showRaid", false)
  else
    h:SetAttribute("showRaid", true)
    h:SetAttribute("groupFilter", tostring(gr.index))
  end
  h:SetAttribute("showSolo", not NUF.db.locked and (gr.mode == "party" or pets))
end

local function visibility(gr)
  local c = NUF:GroupCfg(gr.mode)
  if not c.enabled or NUF.testMode then return "hide" end
  if gr.mode == "pets" and not c.raid then return "hide" end
  if not NUF.db.locked then return "show" end
  if gr.mode == "party" then return "[group:raid] hide; [group:party] show; hide" end
  if gr.mode == "pets" then return "[group:raid] show; hide" end
  return "[group:raid] show; hide"
end

local function applyVisibility(gr)
  UnregisterAttributeDriver(gr.header, "state-visibility")
  RegisterAttributeDriver(gr.header, "state-visibility", visibility(gr))
end

-- default places: the party at the left; raid groups side by side (or under each other), docked
local function defaultPos(gr)
  local c = NUF:GroupCfg(gr.mode)
  if gr.mode == "party" then return { "TOPLEFT", "UIParent", "TOPLEFT", 40, -260 } end
  if gr.mode == "pets" then return { "TOPLEFT", "UIParent", "TOPLEFT", 40, -520 } end
  local w, h = groupSize(c, gr.mode)
  local i = gr.index - 1
  if c.direction == "horizontal" then
    return { "TOPLEFT", "UIParent", "TOPLEFT", 40, -260 - i * (h + c.spacing) }
  end
  return { "TOPLEFT", "UIParent", "TOPLEFT", 40 + i * (w + c.spacing), -260 }
end

local function posKey(gr)
  if gr.mode == "raid" then return "raid" .. gr.index end
  return gr.mode
end

local function place(gr)
  local p = NUF.db.groupPos[posKey(gr)] or defaultPos(gr)
  gr.holder:ClearAllPoints()
  gr.holder:SetPoint(p[1], _G[p[2]] or UIParent, p[3], p[4], p[5])
end

-- a raid group let go: its edges snap to the nearest other raid group's within SNAP units, with the
-- raid's spacing between them; the other edges line up when they're close too
local function snap(gr)
  local c = NUF:GroupCfg("raid")
  local gap = c.spacing
  local s = gr.holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local w, h = groupSize(c, gr.mode)
  w, h = w * s, h * s
  local l, t = gr.holder:GetLeft() * s, gr.holder:GetTop() * s
  local r, b = l + w, t - h
  local g = gap * s
  local bestX, bestY
  for _, o in ipairs(groups) do
    if o ~= gr and o.mode == "raid" and o.holder:GetLeft() then
      local ol, ot = o.holder:GetLeft() * s, o.holder:GetTop() * s
      local or_, ob = ol + w, ot - h
      local nearY = t > ob - SNAP and b < ot + SNAP
      local nearX = r > ol - SNAP and l < or_ + SNAP
      if nearY then -- side by side: the gap between, tops lined up
        for _, d in ipairs({ (or_ + g) - l, (ol - g) - r }) do
          if math.abs(d) <= SNAP and (not bestX or math.abs(d) < math.abs(bestX)) then bestX = d end
        end
        local dy = ot - t
        if math.abs(dy) <= SNAP and (not bestY or math.abs(dy) < math.abs(bestY)) then bestY = dy end
      end
      if nearX then -- above / below: the gap between, left edges lined up
        for _, d in ipairs({ (ob - g) - t, (ot + g) - b }) do
          if math.abs(d) <= SNAP and (not bestY or math.abs(d) < math.abs(bestY)) then bestY = d end
        end
        local dx = ol - l
        if math.abs(dx) <= SNAP and (not bestX or math.abs(dx) < math.abs(bestX)) then bestX = dx end
      end
    end
  end
  l, t = l + (bestX or 0), t + (bestY or 0)
  gr.holder:ClearAllPoints()
  gr.holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l / s, t / s)
end

local function makeGroup(mode, index)
  local gr = { mode = mode, index = index }
  local name = (mode == "party" and "NodoUnitFramesParty") or (mode == "pets" and "NodoUnitFramesPets")
    or ("NodoUnitFramesRaid" .. index)
  gr.holder = CreateFrame("Frame", name .. "Anchor", UIParent)
  gr.holder:SetSize(10, 10)
  gr.holder:SetMovable(true)
  gr.holder:SetClampedToScreen(true)
  gr.header = CreateFrame("Frame", name, gr.holder,
    mode == "pets" and "SecureGroupPetHeaderTemplate" or "SecureGroupHeaderTemplate")
  gr.header.nufMode = mode
  gr.header:SetPoint("TOPLEFT", gr.holder, "TOPLEFT")
  gr.header:SetAttribute("template", "NodoUnitFramesGroupButtonTemplate")
  -- each new cell takes its size from the header (runs securely, also in combat)
  gr.header:SetAttribute("initialConfigFunction", [[
    local h = self:GetParent()
    self:SetWidth(h:GetAttribute("cellw"))
    self:SetHeight(h:GetAttribute("cellh"))
  ]])
  configure(gr)
  -- all cells made now, out of combat, so click casting can be set on each of them (5; pets: as many
  -- as the largest pet grid can show)
  local count = 5
  if mode == "pets" then
    count = 10 * PET_LINES
    gr.header:SetAttribute("unitsPerColumn", 10)
  end
  gr.header:SetAttribute("startingIndex", 1 - count)
  gr.header:Show()
  gr.header:SetAttribute("startingIndex", 1)
  configure(gr)

  -- while unlocked: the group's outline with a drag handle
  local handle = CreateFrame("Button", nil, gr.holder)
  handle:SetPoint("TOPLEFT", gr.holder, "TOPLEFT")
  handle:SetFrameStrata("HIGH")
  handle.box = NUF:CreateBox(handle)
  handle.text = handle:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  handle.text:SetPoint("BOTTOMLEFT", handle, "TOPLEFT", 2, 3)
  handle.text:SetText((mode == "party" and "PARTY") or (mode == "pets" and "PETS") or ("GROUP " .. index))
  handle:RegisterForDrag("LeftButton")
  -- drag: this group; with Shift held, a raid group takes all eight along as they lie
  local function savePos(g)
    local a, rel, rp, x, y = g.holder:GetPoint(1)
    NUF.db.groupPos[posKey(g)] = { a, rel and rel:GetName() or "UIParent", rp, math.floor(x + 0.5), math.floor(y + 0.5) }
  end
  local moving -- { start x, start y, { [group] = { left, top } } } while the whole raid moves
  local function cursor()
    local x, y = GetCursorPosition()
    local s = gr.holder:GetEffectiveScale()
    return x / s, y / s
  end
  handle:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    if mode == "raid" and IsShiftKeyDown() then
      local cx, cy = cursor()
      moving = { cx, cy, {} }
      for _, g in ipairs(groups) do
        if g.mode == "raid" and g.holder:GetLeft() then moving[3][g] = { g.holder:GetLeft(), g.holder:GetTop() } end
      end
      handle:SetScript("OnUpdate", function()
        local x, y = cursor()
        local dx, dy = x - moving[1], y - moving[2]
        for g, p in pairs(moving[3]) do
          g.holder:ClearAllPoints()
          g.holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p[1] + dx, p[2] + dy)
        end
      end)
    else
      gr.holder:StartMoving()
    end
  end)
  handle:SetScript("OnDragStop", function()
    if moving then
      handle:SetScript("OnUpdate", nil)
      for g in pairs(moving[3]) do savePos(g) end
      moving = nil
      return
    end
    gr.holder:StopMovingOrSizing()
    if InCombatLockdown() then return end
    if mode == "raid" then snap(gr) end
    savePos(gr)
  end)
  handle:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine((mode == "party" and "Party") or (mode == "pets" and "Pets") or ("Raid group " .. index))
    GameTooltip:AddLine("Drag: move" .. (mode == "raid" and " (snaps to the other groups)" or ""), 1, 1, 1)
    if mode == "raid" then GameTooltip:AddLine("Shift + drag: move the whole raid", 1, 1, 1) end
    GameTooltip:Show()
  end)
  handle:SetScript("OnLeave", function() GameTooltip:Hide() end)
  handle:Hide()
  gr.handle = handle
  groups[#groups + 1] = gr
  return gr
end

-- Blizzard's party and raid frames out of the way
local hidden = CreateFrame("Frame")
hidden:Hide()
local function hideBlizzard()
  if not NUF.db.group.hideBlizzard then return end
  local names = { "CompactRaidFrameManager", "CompactRaidFrameContainer", "CompactPartyFrame", "PartyFrame" }
  for i = 1, 4 do names[#names + 1] = "PartyMemberFrame" .. i end
  for _, name in ipairs(names) do
    local f = _G[name]
    if f then
      pcall(f.UnregisterAllEvents, f)
      pcall(f.Hide, f)
      pcall(f.SetParent, f, hidden)
    end
  end
end

function NUF:CreateGroup()
  if #groups > 0 then return end
  if InCombatLockdown() then
    self:AfterCombat("group", function() self:CreateGroup() end)
    return
  end
  self:MigrateGroup()
  self.db.groupPos = self.db.groupPos or {}
  makeGroup("party", 0)
  for i = 1, 8 do makeGroup("raid", i) end
  makeGroup("pets", 0)
  -- party pets: a small secure cell beside each party cell. Its unit is the owner's with "pet"
  -- added (the game resolves that itself, also in fights and when the party changes); shown by the
  -- game while the pet exists
  for _, cell in ipairs({ unpack(self.groupButtons) }) do
    if cell.mode == "party" and not cell.petCell then
      cell.nufMode = "pets"
      local pet = CreateFrame("Button", nil, cell, "NodoUnitFramesGroupButtonTemplate")
      pet.mode, pet.ownerCell, cell.petCell = "pets", cell, pet
      pet:SetAttribute("useparent-unit", true)
      pet:SetAttribute("unitsuffix", "pet")
      self:PlacePartyPet(cell)
    end
  end

  for event in pairs(UNIT_EVENTS) do pcall(ev.RegisterEvent, ev, event) end
  for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "PLAYER_ENTERING_WORLD",
    "READY_CHECK", "READY_CHECK_FINISHED", "RAID_TARGET_UPDATE" }) do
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

-- the drag outline: while unlocked, or for the grids in test mode
function NUF:HandleShown(gr)
  if not self:GroupCfg(gr.mode).enabled then return false end
  local pets = gr.mode == "pets" and self:GroupCfg("pets")
  if self.testMode then
    if pets then return self.testMode == "raid" and pets.raid and true or false end
    return self.testMode == gr.mode
  end
  if pets and not pets.raid then return false end
  return not self.db.locked
end

-- a party pet beside its owner's cell (right of it; below it when the party runs horizontally)
function NUF:PlacePartyPet(cell)
  local pet = cell.petCell
  if not pet or InCombatLockdown() then return end
  local party, c = self:GroupCfg("party"), self:GroupCfg("pets")
  pet:ClearAllPoints()
  if party.direction == "horizontal" then
    pet:SetPoint("TOPLEFT", cell, "BOTTOMLEFT", 0, -party.spacing)
  else
    pet:SetPoint("TOPLEFT", cell, "TOPRIGHT", party.spacing, 0)
  end
  self:LayoutCell(pet)
  if c.party and c.enabled ~= false and not self.testMode then
    RegisterUnitWatch(pet)
  else
    UnregisterUnitWatch(pet)
    pet:Hide()
  end
end

-- sizes, spacing, direction, sorting changed (out of combat)
function NUF:LayoutGroup()
  if #groups == 0 then return end
  if InCombatLockdown() then
    self:AfterCombat("layoutGroup", function() self:LayoutGroup() end)
    return
  end
  for _, cell in ipairs(self.groupButtons) do
    if cell.ownerCell then self:PlacePartyPet(cell.ownerCell) else self:LayoutCell(cell) end
  end
  local sr, sg, sb = self:Color("surface")
  local br, bg, bb = self:Color("accent")
  for _, gr in ipairs(groups) do
    local c = self:GroupCfg(gr.mode)
    gr.holder:SetScale(c.scale)
    configure(gr)
    applyVisibility(gr)
    place(gr)
    local w, h = groupSize(c, gr.mode)
    gr.handle:SetSize(w, h)
    gr.handle:SetShown(self:HandleShown(gr))
    NUF:StyleBox(gr.handle.box, math.min(NUF:Radius(), 6), sr, sg, sb, br, bg, bb, self.testMode and 0 or 0.35, 1, 0.9)
    NUF:SetFont(gr.handle.text, true, 9)
    gr.handle.text:SetTextColor(self:Color("accent"))
  end
  if self.testMode then self:LayoutTest() end
end

-- unlocked: each group shows its outline (drag it; raid groups snap together), the party shows you
function NUF:GroupUnlocked(unlocked)
  if #groups == 0 then return end
  for _, gr in ipairs(groups) do
    gr.handle:SetShown(self:HandleShown(gr))
    configure(gr)
    applyVisibility(gr)
  end
end

-- raid groups back in a docked row (or column), the party back to its place
function NUF:ResetGroupPositions()
  self:AfterCombat("grouppos", function()
    wipe(self.db.groupPos)
    self:LayoutGroup()
  end)
end

----------------------------------------------------------------------------------------------------
-- test mode: look-alike cells filled with your guild (5 for the party, 40 for the raid; too few
-- members: some come twice; no guild: it's you 40 times) to set the grids up and move them around.
-- They are plain frames, not the secure ones: the real grids are hidden meanwhile, and a fight
-- ends the test.

local fakeCells = {}
local roster -- { name, class } list

local DEBUFF_ICONS = { "Interface\\Icons\\Spell_Shadow_ShadowWordPain", "Interface\\Icons\\Spell_Frost_FrostNova",
  "Interface\\Icons\\Ability_Creature_Poison_02", "Interface\\Icons\\Spell_Shadow_CurseOfTounges",
  "Interface\\Icons\\Ability_Creature_Disease_02", "Interface\\Icons\\Spell_Fire_Immolation" }
local DEBUFF_TYPES = { "Magic", "Magic", "Poison", "Curse", "Disease", "Magic" }
local HOT_ICONS = { "Interface\\Icons\\Spell_Holy_Renew", "Interface\\Icons\\Spell_Nature_Rejuvenation",
  "Interface\\Icons\\Spell_Nature_ResistNature", "Interface\\Icons\\Spell_Holy_PowerWordShield" }

local function guildRoster()
  local list = {}
  local n = IsInGuild and IsInGuild() and GetNumGuildMembers and GetNumGuildMembers() or 0
  for i = 1, n do
    local name, _, _, _, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
    if name and class then list[#list + 1] = { name = Ambiguate and Ambiguate(name, "short") or name, class = class } end
  end
  if #list == 0 then
    local _, class = UnitClass("player")
    list[1] = { name = UnitName("player"), class = class }
  end
  return list
end

-- a made-up member for slot i (party: you first)
local function member(mode, i)
  local m
  if mode == "party" and i == 1 then
    local _, class = UnitClass("player")
    m = { name = UnitName("player"), class = class }
  else
    m = roster[((i - 1) % #roster) + 1]
  end
  local slot = (i - 1) % 5 + 1
  local role = "DAMAGER"
  if mode == "party" then
    role = (i == 1 and "HEALER") or (i == 2 and "TANK") or "DAMAGER"
  elseif slot == 1 and i <= 10 then role = "TANK"
  elseif slot == 2 then role = "HEALER" end
  local max = role == "TANK" and math.random(5200, 7400) or math.random(2900, 4600)
  local state = math.random(100)
  local cur = math.floor(max * (math.random(25, 100) / 100))
  if math.random(3) == 1 then cur = max end
  local debuffs = {}
  for d = 1, (math.random(4) == 1 and math.random(1, 3) or 0) do debuffs[d] = math.random(#DEBUFF_ICONS) end
  local hots = {}
  for h = 1, (math.random(3) == 1 and math.random(1, 3) or 0) do hots[h] = math.random(#HOT_ICONS) end
  return { name = m.name, class = m.class, role = role, max = max, cur = cur,
    status = not (mode == "party" and i == 1) and ((state <= 4 and "DEAD") or (state == 5 and "OFFLINE")) or nil,
    incoming = math.random(3) == 1 and math.random(300, 1500) or 0,
    rez = math.random(2) == 1,
    marker = (mode == "party" and i <= 2 and i) or (mode == "raid" and i % 5 == 1 and (i + 4) / 5) or nil,
    power = math.random(20, 100) / 100, aggro = role == "TANK" and slot == 1 and i == 1,
    debuffs = debuffs, hots = hots }
end

local function makeFake(mode)
  local cell = CreateFrame("Frame", nil, UIParent)
  cell.fake, cell.mode = true, mode
  cellParts(cell)
  cell.hotIcons = {}
  for d = 1, 6 do
    local b = CreateFrame("Frame", nil, cell)
    b:SetFrameLevel(cell.health:GetFrameLevel() + 6)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cell.hotIcons[d] = b
  end
  cell.icons = {}
  for d = 1, 6 do
    local b = CreateFrame("Frame", nil, cell)
    b:SetFrameLevel(cell.health:GetFrameLevel() + 6)
    b.border = b:CreateTexture(nil, "BACKGROUND")
    b.border:SetAllPoints()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    cell.icons[d] = b
  end
  return cell
end

local function paintFake(cell, d)
  local c = NUF:GroupCfg(cell.mode)
  NUF:SetNameText(cell.nameFill, d.name)
  NUF:SetNameText(cell.nameTrack, d.name)
  cell.nameTrack:SetTextColor(NUF:Color("text"))
  cell.statusTrack:SetTextColor(NUF:Color("muted"))
  if NUF.db.roleIcons and d.role then NUF:SetRoleIcon(cell.role, d.role) cell.role:Show() else cell.role:Hide() end
  if c.portrait then
    cell.portrait:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    local t = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[d.class]
    if t then cell.portrait:SetTexCoord(t[1], t[2], t[3], t[4]) end
  end
  cell.health:SetMinMaxValues(0, d.max)
  cell.health:SetValue(d.status and 0 or d.cur)
  cutText(cell, d.status and 0 or d.cur, d.max)
  local lines = { cell.statusFill, cell.statusTrack }
  if d.status or (c.healthText == "none" and not c.percent) then
    for _, fs in ipairs(lines) do fs:SetText(d.status or "") end
  else
    NUF.WriteBarText(lines, c, c.healthText, d.cur, d.max, c.percent and d.cur / d.max * 100 or nil)
  end
  cell.health.track:SetVertexColor(NUF:Color("track"))
  local ir, ig, ib = NUF:Color("incoming")
  cell.health.incoming:GetStatusBarTexture():SetVertexColor(ir, ig, ib, 0.55)
  cell.health.incoming:SetMinMaxValues(0, d.max)
  cell.health.incoming:SetValue(NUF.db.incomingHeals and not d.status and d.incoming or 0)
  local r, g, b
  if NUF.db.classColors then r, g, b = NUF:ClassColor(d.class) end
  if not r then r, g, b = NUF:Color("health") end
  if d.status then r, g, b = NUF:Color("muted") end
  cell.health:GetStatusBarTexture():SetVertexColor(r, g, b, 0.85)
  local tr, tg, tb = NUF:Color(luminance(r, g, b) > DARK_TEXT_ABOVE and "ink" or "text")
  cell.nameFill:SetTextColor(tr, tg, tb)
  cell.statusFill:SetTextColor(tr, tg, tb)
  if NUF.blizzard then
    NUF:FillText(cell.nameFill, r, g, b)
    NUF:FillText(cell.statusFill, r, g, b)
  end
  cell.marker:SetShown(c.marker and d.marker and true or false)
  if d.marker then cell.marker:SetSpriteSheetCell(d.marker, 4, 4) end
  cell.rez:SetAlpha(1)
  cell.rez:SetShown(d.status == "DEAD" and d.rez)
  cell.power:SetMinMaxValues(0, 1)
  cell.power:SetValue(d.power)
  local pk = (d.class == "WARRIOR" and "rage") or (d.class == "ROGUE" and "energy") or "mana"
  cell.power:GetStatusBarTexture():SetVertexColor(NUF:Color(pk))
  cell.power.track:SetVertexColor(NUF:Color("track"))
  -- border: aggro on the first tank
  local db = NUF.db
  local sr, sg, sb = NUF:Color("surface")
  local br, bg, bb = NUF:Color(d.aggro and "aggro" or "border")
  local w = d.aggro and 2 or 1
  NUF:StyleBox(cell.box, math.min(NUF:Radius(), 6), sr, sg, sb, br, bg, bb, db.opacity * db.alpha.surface, w,
    db.opacity * (w > 1 and 1 or db.alpha.border))
  -- own heals over time, bottom left of the health bar, growing right
  for n, icon in ipairs(cell.hotIcons) do
    local which = c.hots and n <= c.hotMax and d.hots and d.hots[n]
    icon:SetShown(which and not d.status and true or false)
    if which then
      icon:SetSize(c.hotSize, c.hotSize)
      icon:ClearAllPoints()
      icon:SetPoint("BOTTOMLEFT", cell.health, "BOTTOMLEFT", 2 + (n - 1) * (c.hotSize + 2), 2)
      icon.icon:SetTexture(HOT_ICONS[which])
    end
  end
  NUF:FakeDispel(cell, not d.status and DEBUFF_TYPES[d.debuffs[1]] or nil)
  -- debuffs, bottom right, growing left
  local size = c.debuffSize
  for n, icon in ipairs(cell.icons) do
    local which = c.debuffs and n <= c.debuffMax and d.debuffs[n]
    icon:SetShown(which and true or false)
    if which then
      icon:SetSize(size, size)
      icon:ClearAllPoints()
      icon:SetPoint("BOTTOMRIGHT", cell.health, "BOTTOMRIGHT", -2 - (n - 1) * (size + 2), 2)
      icon.icon:SetTexture(DEBUFF_ICONS[which])
      local col = DebuffTypeColor and DebuffTypeColor[DEBUFF_TYPES[which]]
      if col then icon.border:SetColorTexture(col.r, col.g, col.b) else icon.border:SetColorTexture(0.8, 0, 0) end
    end
  end
end

local CLASS_RANK = {}
for i, cl in ipairs({ strsplit(",", CLASS_ORDER) }) do CLASS_RANK[cl] = i end
local ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }

-- places and paints the test cells, like the secure headers would
function NUF:LayoutTest()
  local mode = self.testMode
  if not mode then return end
  local c = self:GroupCfg(mode)
  local count = mode == "party" and 5 or 40
  fakeCells[mode] = fakeCells[mode] or {}
  local cells = fakeCells[mode]
  for other, list in pairs(fakeCells) do
    if other ~= mode and other ~= "pets" then for _, cell in ipairs(list) do cell:Hide() end end
  end
  self:LayoutTestPets()
  for i = 1, count do
    if not cells[i] then cells[i] = makeFake(mode) end
    cells[i].data = cells[i].data or member(mode, i)
  end
  for _, gr in ipairs(groups) do
    if gr.mode == mode then
      local first = mode == "party" and 1 or (gr.index - 1) * 5 + 1
      local members = {}
      for i = first, first + 4 do members[#members + 1] = cells[i] end
      if c.sort ~= "group" then
        table.sort(members, function(a, b)
          local x, y = a.data, b.data
          if c.sort == "class" and x.class ~= y.class then return (CLASS_RANK[x.class] or 99) < (CLASS_RANK[y.class] or 99) end
          if c.sort == "role" and x.role ~= y.role then return ROLE_RANK[x.role] < ROLE_RANK[y.role] end
          return x.name < y.name
        end)
      end
      for n, cell in ipairs(members) do
        cell:SetParent(gr.holder)
        cell:SetFrameStrata("MEDIUM")
        cell:ClearAllPoints()
        if c.direction == "horizontal" then
          cell:SetPoint("TOPLEFT", gr.holder, "TOPLEFT", (n - 1) * (c.width + c.spacing), 0)
        else
          cell:SetPoint("TOPLEFT", gr.holder, "TOPLEFT", 0, -(n - 1) * (c.height + c.spacing))
        end
        cell:SetShown(c.enabled)
        self:LayoutCell(cell)
        paintFake(cell, cell.data)
      end
    end
  end
end

-- test mode pets: a few made-up ones, in the colour of the class that has them
local TEST_PETS = { { "Wolf", "HUNTER" }, { "Voidwalker", "WARLOCK" }, { "Cat", "HUNTER" }, { "Imp", "WARLOCK" },
  { "Owl", "HUNTER" }, { "Felhunter", "WARLOCK" }, { "Boar", "HUNTER" }, { "Succubus", "WARLOCK" } }

function NUF:LayoutTestPets()
  local gr
  for _, g in ipairs(groups) do if g.mode == "pets" then gr = g end end
  local c = self:GroupCfg("pets")
  fakeCells.pets = fakeCells.pets or {}
  local cells = fakeCells.pets
  local show = gr and c.enabled and self.testMode and c[self.testMode]
  local count = show and (self.testMode == "raid" and #TEST_PETS or 2) or 0
  for i = 1, math.max(count, #cells) do
    local cell = cells[i]
    if i <= count then
      if not cell then cell = makeFake("pets") cells[i] = cell end
      if not cell.data then
        local p = TEST_PETS[i]
        cell.data = { name = p[1], class = p[2], max = math.random(1800, 3200), power = math.random(30, 100) / 100,
          incoming = 0, debuffs = {} }
        cell.data.cur = math.floor(cell.data.max * math.random(40, 100) / 100)
      end
      local line, n = math.floor((i - 1) / c.perLine), (i - 1) % c.perLine
      cell:SetParent(gr.holder)
      cell:SetFrameStrata("MEDIUM")
      cell:ClearAllPoints()
      local owner = self.testMode == "party" and fakeCells.party and fakeCells.party[i * 2]
      if owner then
        -- (party: beside a made-up owner, like the real party pets)
        local party = self:GroupCfg("party")
        if party.direction == "horizontal" then
          cell:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -party.spacing)
        else
          cell:SetPoint("TOPLEFT", owner, "TOPRIGHT", party.spacing, 0)
        end
      elseif c.direction == "horizontal" then
        cell:SetPoint("TOPLEFT", gr.holder, "TOPLEFT", n * (c.width + c.spacing), -line * (c.height + c.spacing))
      else
        cell:SetPoint("TOPLEFT", gr.holder, "TOPLEFT", line * (c.width + c.spacing), -n * (c.height + c.spacing))
      end
      cell:Show()
      self:LayoutCell(cell)
      paintFake(cell, cell.data)
    elseif cell then
      cell:Hide()
    end
  end
end

local testEvents = CreateFrame("Frame")
testEvents:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_DISABLED" then
    NUF:SetTestMode(nil)
    NUF:Print("test mode ended: fight started")
  elseif event == "GUILD_ROSTER_UPDATE" and NUF.testMode then
    local before = roster and #roster or 0
    roster = guildRoster()
    if #roster ~= before then -- names came in: the cells get them
      for _, list in pairs(fakeCells) do for _, cell in ipairs(list) do cell.data = nil end end
      NUF:LayoutTest()
    end
  end
end)

-- mode: "party", "raid" or nil (off)
function NUF:SetTestMode(mode)
  if mode and InCombatLockdown() then self:Print("not in combat") return end
  if #groups == 0 then return end
  self.testMode = mode
  if mode then
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
    roster = guildRoster()
    for _, list in pairs(fakeCells) do for _, cell in ipairs(list) do cell.data = nil end end
    testEvents:RegisterEvent("PLAYER_REGEN_DISABLED")
    testEvents:RegisterEvent("GUILD_ROSTER_UPDATE")
  else
    testEvents:UnregisterAllEvents()
    for _, list in pairs(fakeCells) do for _, cell in ipairs(list) do cell:Hide() end end
  end
  self:LayoutGroup()
  if self.RefreshOptions then self:RefreshOptions() end
end

-- Buffs and debuffs under the player and target frames. The game's AuraContainer draws them itself:
-- in combat addons may not read auras, the container still can. Debuffs get a frame in their type's
-- colour (Magic blue, Curse purple, Disease brown, Poison green), also set by the game.
local _, NUF = ...

local FlowDir = AnchorUtil and AnchorUtil.FlowDirection
local SPACING = 3

NUF.auraBoxes = {}

-- small fonts for the seconds and stacks on the icons (the game's are far too big for them)
local timerFont, countFont
local function fonts(size)
  if not timerFont then
    timerFont = CreateFont("NodoUnitFramesAuraTimerFont")
    countFont = CreateFont("NodoUnitFramesAuraCountFont")
  end
  local file = NUF.db.ownFonts and NUF.FONT_MONO or STANDARD_TEXT_FONT
  local px = math.max(7, math.floor(size * 0.38 + 0.5))
  timerFont:SetFont(file, px, "OUTLINE")
  countFont:SetFont(file, px, "OUTLINE")
  return timerFont, countFont
end

-- an icon, set up once when the game makes it (its aura buttons accept changes only then)
local function initIcon(btn, size, debuff)
  local tf, cf = fonts(size)
  pcall(btn.SetSize, btn, size, size)
  pcall(btn.SetIcon, btn, btn.Icon)
  local cd = btn.Cooldown
  if cd then
    pcall(btn.SetDurationCooldown, btn, cd)
    pcall(cd.SetHideCountdownNumbers, cd, size < 16)
    if cd.SetCountdownFont then pcall(cd.SetCountdownFont, cd, "NodoUnitFramesAuraTimerFont") end
    -- minutes as "2m", never "1:31"
    if cd.SetCountdownAbbrevThreshold then pcall(cd.SetCountdownAbbrevThreshold, cd, 60) end
    local secs = cd.GetCountdownFontString and cd:GetCountdownFontString()
    if secs then
      pcall(secs.SetFontObject, secs, tf)
      pcall(secs.ClearAllPoints, secs)
      pcall(secs.SetPoint, secs, "BOTTOMRIGHT", btn, "BOTTOMRIGHT", 1, -1)
    end
  end
  local count = btn.CountHolder and btn.CountHolder.Count
  if count then pcall(count.SetFontObject, count, cf) end
  if count and btn.SetApplicationCount then
    pcall(btn.CountHolder.SetFrameLevel, btn.CountHolder, btn:GetFrameLevel() + 5)
    pcall(btn.SetApplicationCount, btn, count)
  end
  if btn.Edge then
    btn.Edge:SetTexture(NUF.WHITE)
    local r, g, b = NUF:Color("border")
    btn.Edge:SetVertexColor(r, g, b, 1)
    if debuff and btn.AddDispelTypeTexture then
      local style = Enum.CustomAuraButtonDispelTypeTextureStyle
      pcall(btn.AddDispelTypeTexture, btn, btn.Edge, { style = style and style.PreserveAsset, showWhenHarmful = true })
    end
  end
  -- hovering shows the game's aura tooltip; clicks go through to the unit frame
  pcall(btn.SetMouseClickEnabled, btn, false)
  pcall(btn.SetMouseMotionEnabled, btn, true)
  pcall(btn.SetTooltipAnchorPoint, btn, "ANCHOR_RIGHT")
end

local function makeBox(frame, filter, max, size, debuff)
  if not FlowDir then return nil end
  local ok, box = pcall(CreateFrame, "AuraContainer", nil, frame, "CustomAuraContainerTemplate")
  if not ok or not box then return nil end
  local configured = pcall(function()
    box:EnableMouse(false)
    if box.SetEditModePreviewEnabled then box:SetEditModePreviewEnabled(false) end
    local sort
    if debuff and CustomAuraContainerAuraProcessingPolicy and AuraContainerSortMethod then
      -- the game's own order for debuffs: boss and dispellable ones first
      box:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.ProcessAura, { displayOnlyDispellableDebuffs = false })
      sort = AuraContainerSortMethod.UnitFrameDebuff
    end
    box:AddAuraGroup("main", filter, {
      maxFrameCount = max,
      sortMethod = sort,
      templateNames = { "NodoUnitFramesAuraTemplate" },
      initializeFrame = function(btn) initIcon(btn, size, debuff) end,
      layout = { elementSpacing = SPACING },
    })
  end)
  if not configured then box:Hide() return nil end
  box:SetUnit("none")
  return box
end

-- placed under the frame: buffs in the first row, debuffs in the second; a mirrored frame grows
-- them from the right
local function place(box, frame, row, size)
  local mirror = frame.mirror
  local point = mirror and "TOPRIGHT" or "TOPLEFT"
  pcall(function()
    box:ClearAllPoints()
    box:SetPoint(point, frame, mirror and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -4 - row * (size + 4))
    box:SetFlowLayoutAnchorPoint(point)
    box:SetFlowLayoutGrowthDirection(mirror and FlowDir.Left or FlowDir.Right, FlowDir.Down)
  end)
end

local function setUnit(box, unit)
  if not box then return end
  pcall(box.SetUnit, box, "none")
  if unit then pcall(box.SetUnit, box, unit) end
end

function NUF:CreateAuras()
  if InCombatLockdown() then
    self:AfterCombat("auras", function() self:CreateAuras() end)
    return
  end
  local db = self.db
  local size = db.auraSize
  self.auraSizeBuilt = size
  for _, key in ipairs({ "player", "target" }) do
    local f = self.frames[key]
    local boxes = {
      buffs = makeBox(f, "HELPFUL", key == "player" and 16 or 12, size, false),
      debuffs = makeBox(f, "HARMFUL", 10, size, true),
    }
    self.auraBoxes[key] = boxes
    if not boxes.buffs then
      self.aurasOK = false
      return
    end
  end
  self.aurasOK = true
  self:LayoutAuras()
end

-- positions and which rows show (secure frames' children: out of combat)
function NUF:LayoutAuras()
  if not self.aurasOK then return end
  if InCombatLockdown() then
    self:AfterCombat("layoutAuras", function() self:LayoutAuras() end)
    return
  end
  local db = self.db
  local size = self.auraSizeBuilt or db.auraSize
  for key, boxes in pairs(self.auraBoxes) do
    local f = self.frames[key]
    local row = 0
    if db.showBuffs[key] then
      place(boxes.buffs, f, row, size)
      boxes.buffs:Show()
      row = row + 1
    else
      boxes.buffs:Hide()
    end
    if db.showDebuffs[key] then
      place(boxes.debuffs, f, row, size)
      boxes.debuffs:Show()
    else
      boxes.debuffs:Hide()
    end
    self:UpdateAuraUnit(key)
  end
end

-- the containers follow the frame's unit (the target changes; unlocked, the target frame shows you)
function NUF:UpdateAuraUnit(key)
  local boxes = self.auraBoxes[key]
  if not boxes then return end
  local f = self.frames[key]
  local unit = UnitExists(f.unit) and f.unit or nil
  setUnit(boxes.buffs, self.db.showBuffs[key] and unit)
  setUnit(boxes.debuffs, self.db.showDebuffs[key] and unit)
end

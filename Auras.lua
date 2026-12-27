-- Buffs and debuffs under the player and target frames. The game's AuraContainer draws them itself:
-- in combat addons may not read auras, the container still can. Debuffs get a frame in their type's
-- colour (Magic blue, Curse purple, Disease brown, Poison green), also set by the game.
local _, NUF = ...

local FlowDir = AnchorUtil and AnchorUtil.FlowDirection
local SPACING = 3

NUF.auraBoxes = {}

-- an icon, set up once when the game makes it (its aura buttons accept changes only then)
local function initIcon(btn, size, debuff)
  NUF.auraInit = (NUF.auraInit or 0) + 1
  local ok, err = pcall(function()
    btn:SetSize(size, size)
    btn:SetIcon(btn.Icon)
    local cd = btn.Cooldown
    if cd then
      btn:SetDurationCooldown(cd)
      -- the time left under the icon, small, like the game's own buffs ("17 m", "18 s")
      local timers = NUF.db.auraTimers
      cd:SetHideCountdownNumbers(not timers)
      if timers then
        if cd.SetCountdownFont then pcall(cd.SetCountdownFont, cd, "NodoUnitFramesAuraFont") end
        -- minutes as "17m" instead of "16:42" (the game may refuse this for addons: then m:ss stays)
        if cd.SetCountdownAbbrevThreshold then pcall(cd.SetCountdownAbbrevThreshold, cd, 1) end
        local secs = cd.GetCountdownFontString and cd:GetCountdownFontString()
        if secs then
          secs:ClearAllPoints()
          secs:SetPoint("TOP", btn, "BOTTOM", 0, -2)
        end
      end
    end
    local holder = btn.CountHolder
    if holder and holder.Count and btn.SetApplicationCount then
      holder:SetFrameLevel(btn:GetFrameLevel() + 5)
      btn:SetApplicationCount(holder.Count)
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
  end)
  if not ok then NUF.auraInitError = tostring(err) end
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
    -- (each row leaves room under its icons for the time left)
    local rowH = size + 4 + (NUF.db.auraTimers and 11 or 0)
    box:SetPoint(point, frame, mirror and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, -4 - row * rowH)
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

-- Buffs and debuffs under the player, target, target-of-target and focus frames (each with its own size,
-- count and time setting in the Frames tab). The game's AuraContainer draws them itself:
-- in combat addons may not read auras, the container still can. Debuffs get a frame in their type's
-- colour (Magic blue, Curse purple, Disease brown, Poison green), also set by the game.
local _, NUF = ...

local FlowDir = AnchorUtil and AnchorUtil.FlowDirection
local SPACING = 3

NUF.auraBoxes = {}

-- an icon, set up once when the game makes it (its aura buttons accept changes only then)
local function initIcon(btn, size, debuff, timers)
  NUF.auraInit = (NUF.auraInit or 0) + 1
  local ok, err = pcall(function()
    btn:SetSize(size, size)
    btn:SetIcon(btn.Icon)
    local cd = btn.Cooldown
    if cd then
      btn:SetDurationCooldown(cd)
      -- the time left in the icon's bottom right corner, small ("17m", "18")
      cd:SetHideCountdownNumbers(not timers)
      if timers then
        if cd.SetCountdownFont then pcall(cd.SetCountdownFont, cd, "NodoUnitFramesAuraFont") end
        -- minutes as "17m" instead of "16:42" (the game may refuse this for addons: then m:ss stays)
        if cd.SetCountdownAbbrevThreshold then pcall(cd.SetCountdownAbbrevThreshold, cd, 1) end
        local secs = cd.GetCountdownFontString and cd:GetCountdownFontString()
        if secs then
          secs:ClearAllPoints()
          secs:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -1)
          secs:SetJustifyH("RIGHT")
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

local function makeBox(frame, filter, max, size, debuff, timers)
  if not FlowDir then return nil end
  local ok, box = pcall(CreateFrame, "AuraContainer", nil, frame, "CustomAuraContainerTemplate")
  if not ok or not box then
    NUF.auraBoxError = "making the row: " .. tostring(box)
    pcall(NUF.LogError, NUF, "aura row (made)", box)
    return nil
  end
  local configured, why = pcall(function()
    box:EnableMouse(false)
    if box.SetEditModePreviewEnabled then box:SetEditModePreviewEnabled(false) end
    local sort
    if debuff and CustomAuraContainerAuraProcessingPolicy and AuraContainerSortMethod then
      -- the game's own order for debuffs: boss and dispellable ones first
      box:SetAuraProcessingPolicy(CustomAuraContainerAuraProcessingPolicy.ProcessAura, { displayOnlyDispellableDebuffs = false })
      sort = AuraContainerSortMethod.UnitFrameDebuff
    end
    -- one filter, or several (each a group of the same row, one after the other)
    local filters = type(filter) == "table" and filter or { filter }
    for i, f in ipairs(filters) do
      box:AddAuraGroup("group" .. i, f, {
        maxFrameCount = max,
        sortMethod = sort,
        templateNames = { "NodoUnitFramesAuraTemplate" },
        initializeFrame = function(btn) initIcon(btn, size, debuff, timers) end,
        layout = { elementSpacing = SPACING },
      })
    end
  end)
  if not configured then
    -- (kept in the error log: which filter the game refused, and why)
    NUF.auraBoxError = tostring(filter) .. ": " .. tostring(why)
    pcall(NUF.LogError, NUF, "aura row " .. (type(filter) == "table" and table.concat(filter, " + ") or tostring(filter)), why)
    box:Hide()
    return nil
  end
  box:SetUnit("none")
  return box
end

NUF.MakeAuraBox = makeBox

-- placed under the frame (or under the row above): buffs first, debuffs under them; a mirrored frame
-- grows them from the right. A row wraps into a further line at the frame's width, and the rows
-- below follow it down (the game sizes the row to what it shows)
local function place(box, frame, above, y)
  local mirror = frame.mirror
  local point = mirror and "TOPRIGHT" or "TOPLEFT"
  pcall(function()
    box:ClearAllPoints()
    box:SetPoint(point, above or frame, mirror and "BOTTOMRIGHT" or "BOTTOMLEFT", 0, y)
    box:SetFlowLayoutAnchorPoint(point)
    box:SetFlowLayoutGrowthDirection(mirror and FlowDir.Left or FlowDir.Right, FlowDir.Down)
    if box.SetFlowLayoutMaximumLineSize then box:SetFlowLayoutMaximumLineSize(math.floor(frame:GetWidth())) end
  end)
end

local function setUnit(box, unit)
  if not box then return end
  pcall(box.SetUnit, box, "none")
  if unit then pcall(box.SetUnit, box, unit) end
end

-- the containers, made once per frame with the sizes, counts and times set then
-- (the game lets its aura icons be set up only when they are made: changes need a /reload)
function NUF:CreateAuras()
  if InCombatLockdown() then
    self:AfterCombat("auras", function() self:CreateAuras() end)
    return
  end
  self.auraBuilt = {}
  for _, key in ipairs({ "player", "target", "tot", "focus" }) do
    local f, c = self.frames[key], self:Cfg(key)
    -- a shaman's own buff row without his own totem buffs (they have the totem row). The game files
    -- them as "yours and not cancelable", so the row is: every buff you can cancel, then every buff
    -- you can't that isn't yours (another shaman's totems, paladin auras, ...). Other classes see all.
    local buffs
    local _, class = UnitClass("player")
    if key == "player" and class == "SHAMAN" then
      buffs = makeBox(f, { "HELPFUL|CANCELABLE", "HELPFUL|!CANCELABLE|!PLAYER" }, c.buffMax, c.buffSize, false,
        c.buffTimers)
    end
    local boxes = {
      buffs = buffs or makeBox(f, "HELPFUL", c.buffMax, c.buffSize, false, c.buffTimers),
      debuffs = makeBox(f, "HARMFUL", c.debuffMax, c.debuffSize, true, c.debuffTimers),
    }
    self.auraBoxes[key] = boxes
    self.auraBuilt[key] = { buff = c.buffSize, debuff = c.debuffSize }
    if not boxes.buffs then
      self.aurasOK = false
      return
    end
  end
  self.aurasOK = true
  self:LayoutAuras()
end

-- the lowest aura row under a frame (the totem row goes under it), or nil
function NUF:LowestAuraRow(key)
  local boxes = self.auraBoxes[key]
  return boxes and boxes.last
end

-- how far below the frame its aura rows reach, at one line each
-- with as many lines as each row can wrap into when full (the totem row sits under all of them)
function NUF:AuraRowsHeight(key)
  local c, built = self:Cfg(key), self.auraBuilt and self.auraBuilt[key]
  local f = self.frames and self.frames[key]
  local width = math.max(1, f and f:GetWidth() or c.width or 200)
  local function rows(size, max)
    local lineLen = max * (size + SPACING) - SPACING
    local lines = math.max(1, math.ceil(lineLen / width))
    return lines * (size + SPACING) - SPACING + 4
  end
  local h = 0
  if c.buffs then h = h + rows(built and built.buff or c.buffSize, c.buffMax) end
  if c.debuffs then h = h + rows(built and built.debuff or c.debuffSize, c.debuffMax) end
  return h
end

-- positions and which rows show (secure frames' children: out of combat)
function NUF:LayoutAuras()
  if not self.aurasOK then return end
  if InCombatLockdown() then
    self:AfterCombat("layoutAuras", function() self:LayoutAuras() end)
    return
  end
  for key, boxes in pairs(self.auraBoxes) do
    local f, c, built = self.frames[key], self:Cfg(key), self.auraBuilt[key]
    local last -- the lowest row so far (the next one goes under it)
    if c.buffs then
      place(boxes.buffs, f, nil, -4)
      boxes.buffs:Show()
      last = boxes.buffs
    else
      boxes.buffs:Hide()
    end
    if c.debuffs then
      place(boxes.debuffs, f, last, -4)
      boxes.debuffs:Show()
      last = boxes.debuffs
    else
      boxes.debuffs:Hide()
    end
    boxes.last = last
    self:UpdateAuraUnit(key)
  end
  if self.LayoutTotems then self:LayoutTotems() end
end

-- the containers follow the frame's unit (the target changes; unlocked, the target frame shows you)
function NUF:UpdateAuraUnit(key)
  local boxes = self.auraBoxes[key]
  if not boxes then return end
  local f, c = self.frames[key], self:Cfg(key)
  local unit = UnitExists(f.unit) and f.unit or nil
  setUnit(boxes.buffs, c.buffs and unit)
  setUnit(boxes.debuffs, c.debuffs and unit)
end

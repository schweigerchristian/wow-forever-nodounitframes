-- Dispellable debuffs on the party / raid / pet cells: a small triangle in the health bar's top left
-- corner, in the debuff type's colour. It comes on top of the debuff icons, which stay as they are.
-- Drawn by the game's AuraContainer like the icons (in a fight addons may not read debuffs), here with
-- one "aura slot": it shows the first debuff that fits, and nothing while there is none.
-- "Only own" is the game's own filter: HARMFUL|RAID = "harmful auras the player can dispel".
local _, NUF = ...

NUF.DISPEL_TYPES = { { "Magic", "dispelMagic" }, { "Curse", "dispelCurse" }, { "Disease", "dispelDisease" },
  { "Poison", "dispelPoison" } }

local SLOT = "dispel"
local TYPES = {}
for _, t in ipairs(NUF.DISPEL_TYPES) do TYPES[t[1]] = true end

local function filter() return NUF.db.dispel.onlyOwn and "HARMFUL|RAID" or "HARMFUL" end

-- the triangle's side in this cell (never bigger than the health bar is high)
local function sideFor(cell)
  return math.max(4, math.min(NUF.db.dispel.size, NUF:GroupCfg(cell.mode).height - 6))
end

-- the triangle whose corner is as round as the health bar's (Corner0-4: radius in eighths of the side)
local function cornerFile(side)
  local r = NUF.maskSlice == false and 0 or math.max(0, math.min(NUF.db.radius, 6) - 2)
  return NUF.MEDIA .. "Corner" .. math.min(4, math.floor(r / side * 8 + 0.5))
end

-- size and shape of a triangle and of the dark edge under it (so it reads on any class colour)
local function shape(holder, shade, corner, side)
  holder:SetSize(side, side)
  shade:SetTexture(cornerFile(side + 2))
  shade:SetVertexColor(0, 0, 0, 0.8)
  shade:SetSize(side + 2, side + 2)
  corner:SetTexture(cornerFile(side))
  corner:SetSize(side, side)
end

-- what the look of a cell's triangle depends on: only a change touches the game's aura button
local function signature(cell)
  local s = { sideFor(cell), NUF.db.radius, tostring(NUF.maskSlice) }
  for _, t in ipairs(NUF.DISPEL_TYPES) do
    for _, v in ipairs({ NUF:Color(t[2]) }) do s[#s + 1] = ("%.3f"):format(v) end
  end
  return table.concat(s, "|")
end

local function style(cell, btn)
  shape(btn, btn.Shade, btn.Corner, sideFor(cell))
  local colors = {}
  for _, t in ipairs(NUF.DISPEL_TYPES) do colors[t[1]] = CreateColor(NUF:Color(t[2])) end
  btn:ClearDispelTypeTextures()
  btn:AddDispelTypeTexture(btn.Corner, { style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
    showWhenHarmful = true, customDispelColorMap = colors })
end

local function make(cell)
  local ok, err = pcall(function()
    local box = CreateFrame("AuraContainer", nil, cell, "CustomAuraContainerTemplate")
    cell.dispel = box
    box:EnableMouse(false)
    if box.SetEditModePreviewEnabled then box:SetEditModePreviewEnabled(false) end
    -- (both corners set: the game sizes a container without icon rows to nothing)
    box:SetAllPoints(cell.health)
    box:SetFrameLevel(cell.health:GetFrameLevel() + 7)
    box:SetUnit("none")
    local styled, why
    box:AddAuraSlot(SLOT, filter(), {
      templateNames = { "NodoUnitFramesDispelTemplate" },
      candidateFilters = { includeDispelTypes = TYPES },
      initializeFrame = function(btn)
        cell.dispelButton = btn
        styled, why = pcall(function()
          btn:SetPoint("TOPLEFT", box, "TOPLEFT")
          btn:EnableMouse(false) -- (clicks and the unit's tooltip go through to the cell)
          style(cell, btn)
        end)
      end,
    })
    if not styled then error(why or "the game made no button", 0) end
    cell.dispelFilter, cell.dispelLook = filter(), signature(cell)
  end)
  if not ok then
    NUF.dispelError = tostring(err)
    pcall(NUF.LogError, NUF, "dispel corner (made)", err)
    if cell.dispel then pcall(cell.dispel.Hide, cell.dispel) end
    cell.dispel = false
  end
end

-- the triangle follows the cell's member
function NUF:DispelUnit(cell)
  if not cell.dispel then return end
  pcall(cell.dispel.SetUnit, cell.dispel, "none")
  if cell.unit and self.db.dispel.show then pcall(cell.dispel.SetUnit, cell.dispel, cell.unit) end
end

-- made once per cell; later only what changed. In dungeons the game may lock its aura buttons also
-- outside a fight: then the change waits for the next layout or /reload (returns false)
function NUF:LayoutDispel(cell)
  if cell.fake or InCombatLockdown() then return true end
  if cell.dispel == nil then
    if not self.db.dispel.show then return true end
    make(cell)
    self:DispelUnit(cell)
  end
  if not cell.dispel then return false end
  local ok, err = pcall(function()
    local f, look = filter(), signature(cell)
    if cell.dispelFilter ~= f then
      cell.dispel:SetAuraSlotFilterString(SLOT, f)
      cell.dispelFilter = f
    end
    if cell.dispelLook ~= look then
      style(cell, cell.dispelButton)
      cell.dispelLook = look
    end
  end)
  if not ok then self.dispelError = tostring(err) end
  return ok
end

-- a setting changed: every cell. False if the game refused a change for now
function NUF:UpdateDispel(units)
  if InCombatLockdown() then
    self:AfterCombat("dispel", function() self:UpdateDispel(true) end)
    return true
  end
  local ok = true
  for _, cell in ipairs(self.groupButtons or {}) do
    if not self:LayoutDispel(cell) then ok = false end
    if units then self:DispelUnit(cell) end
  end
  self.dispelPending = not ok
  if self.testMode and self.LayoutTest then self:LayoutTest() end
  return ok
end

-- test mode's look-alike cells: plain textures (kind: a debuff type, or nil)
function NUF:FakeDispel(cell, kind)
  local f = cell.dispelFake
  if not f then
    f = CreateFrame("Frame", nil, cell)
    f:SetPoint("TOPLEFT", cell.health, "TOPLEFT")
    f:SetFrameLevel(cell.health:GetFrameLevel() + 7)
    f.shade = f:CreateTexture(nil, "BACKGROUND")
    f.shade:SetPoint("TOPLEFT")
    f.corner = f:CreateTexture(nil, "ARTWORK")
    f.corner:SetPoint("TOPLEFT")
    cell.dispelFake = f
  end
  f:SetShown(kind ~= nil and self.db.dispel.show)
  if not kind then return end
  shape(f, f.shade, f.corner, sideFor(cell))
  for _, t in ipairs(self.DISPEL_TYPES) do
    if t[1] == kind then f.corner:SetVertexColor(self:Color(t[2])) end
  end
end

-- /nuf debug
function NUF:PrintDispel()
  local made, failed = 0, 0
  for _, cell in ipairs(self.groupButtons or {}) do
    if cell.dispel then made = made + 1 elseif cell.dispel == false then failed = failed + 1 end
  end
  self:Print("dispel corner: %s, filter %s, made %d, failed %d; last error: %s", self.db.dispel.show and "on" or "off",
    filter(), made, failed, tostring(self.dispelError or "none"))
end

-- The frames: player, target, target of target. Each is a secure unit button (click casting) with
-- a rounded card, name and state line, health bar with incoming heals, power bar.
-- Health and power reach addons only as hidden values: they go straight into bars and text.
local _, NUF = ...
local issecret = NUF.issecret

local PAD = 10
local UNITS = { player = "player", target = "target", tot = "targettarget" }
local NAMES = { player = "NodoUnitFramesPlayer", target = "NodoUnitFramesTarget", tot = "NodoUnitFramesTargetTarget" }

NUF.frames = nil

----------------------------------------------------------------------------------------------------
-- building

local function fontString(parent, layer)
  -- (a font right away: text set before the layout would be refused otherwise)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontHighlightSmall")
  fs:SetWordWrap(false)
  return fs
end

-- the health text twice: dark on the fill, light on the empty part. Each copy sits in a frame that
-- clips it to its side, so the text stays readable at any health (which we can't read ourselves)
local function healthText(f)
  local bar = f.health
  local fill = bar:GetStatusBarTexture()
  local onFill = CreateFrame("Frame", nil, bar)
  onFill:SetClipsChildren(true)
  onFill:SetPoint("TOPLEFT", bar, "TOPLEFT")
  onFill:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
  local onTrack = CreateFrame("Frame", nil, bar)
  onTrack:SetClipsChildren(true)
  onTrack:SetPoint("TOPLEFT", fill, "TOPRIGHT")
  onTrack:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
  for _, holder in ipairs({ onFill, onTrack }) do holder:SetFrameLevel(bar:GetFrameLevel() + 3) end
  f.onFill, f.onTrack = onFill, onTrack
  f.hpDark = fontString(onFill)
  f.hpLight = fontString(onTrack)
end

local function create(key)
  local unit = UNITS[key]
  local f = CreateFrame("Button", NAMES[key], UIParent, "SecureUnitButtonTemplate")
  f.key, f.unit = key, unit
  f:SetAttribute("unit", unit)
  f:RegisterForClicks("AnyUp")
  f:SetMovable(true)
  f:SetClampedToScreen(true)

  f.box = NUF:CreateBox(f)
  f.portrait = f:CreateTexture(nil, "ARTWORK")
  f.portraitMask = f:CreateMaskTexture()
  f.portraitMask:SetTexture(NUF.MEDIA .. "Circle", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  f.portraitMask:SetAllPoints(f.portrait)
  f.portrait:AddMaskTexture(f.portraitMask)
  f.portraitRing = f:CreateTexture(nil, "ARTWORK", nil, -1)
  f.portraitRing:SetTexture(NUF.MEDIA .. "Circle")

  f.role = f:CreateTexture(nil, "OVERLAY")
  f.leader = f:CreateTexture(nil, "OVERLAY")
  f.leader:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
  f.marker = f:CreateTexture(nil, "OVERLAY")
  f.marker:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
  f.name = fontString(f)
  f.name:SetJustifyH("LEFT")
  f.tag = fontString(f)
  f.tag:SetJustifyH("RIGHT")

  f.health = NUF:CreateBar(f, true)
  f.power = NUF:CreateBar(f)
  healthText(f)
  local holder = CreateFrame("Frame", nil, f.power)
  holder:SetAllPoints()
  holder:SetFrameLevel(f.power:GetFrameLevel() + 3)
  f.powerText = fontString(holder)

  -- tooltip like the game's own frames
  f:HookScript("OnEnter", function(self)
    if GameTooltip_SetDefaultAnchor then GameTooltip_SetDefaultAnchor(GameTooltip, self) end
    if GameTooltip:SetUnit(self.unit) then GameTooltip:Show() end
  end)
  f:HookScript("OnLeave", function() GameTooltip:Hide() end)
  -- after the click (read only): the click log, and the menu on a click with Shift / Ctrl / Alt,
  -- which the game itself only opens on a click without a key
  f:HookScript("OnClick", function(self, mouse)
    local get = SecureButton_GetModifiedAttribute
    local typ = get and get(self, "type", mouse)
    if typ == "togglemenu" and IsModifierKeyDown() then NUF:OpenUnitMenu(self, self.unit) end
    if not NUF.logClicks then return end
    local harm = get and get(self, "harmbutton", mouse)
    local mods = (IsControlKeyDown() and "Ctrl+" or "") .. (IsAltKeyDown() and "Alt+" or "") .. (IsShiftKeyDown() and "Shift+" or "")
    NUF:Print("%s%s on %s: type=%s spell=%s harmbutton=%s", mods, tostring(mouse), tostring(self.unit), tostring(typ),
      tostring(get and get(self, "spell", mouse)), tostring(harm))
  end)

  -- moving (only while unlocked, out of combat)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self)
    if not NUF.db.locked and not InCombatLockdown() then self:StartMoving() end
  end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if InCombatLockdown() then return end
    if NUF.db.snap then
      -- per direction, whichever of the frame's edges or its middle is nearest to a grid line goes
      -- onto it (lines every db.grid units, counted from the screen's middle)
      local s = self:GetEffectiveScale() / UIParent:GetEffectiveScale()
      local ux, uy = UIParent:GetCenter()
      local g = NUF.db.grid or 16
      local function nudge(values)
        local best
        for _, v in ipairs(values) do
          local d = math.floor((v / g) + 0.5) * g - v
          if not best or math.abs(d) < math.abs(best) then best = d end
        end
        return best
      end
      local l, r, b, t = self:GetLeft() * s - ux, self:GetRight() * s - ux, self:GetBottom() * s - uy, self:GetTop() * s - uy
      local cx, cy = (l + r) / 2, (b + t) / 2
      cx = cx + nudge({ l, r, cx })
      cy = cy + nudge({ b, t, cy })
      self:ClearAllPoints()
      self:SetPoint("CENTER", UIParent, "CENTER", cx / s, cy / s)
    end
    local p, rel, rp, x, y = self:GetPoint(1)
    NUF.db.pos[self.key] = { p, rel and rel:GetName() or "UIParent", rp, math.floor(x + 0.5), math.floor(y + 0.5) }
  end)
  return f
end

-- the unit's menu, opened by the addon (Menu bound to a key + click). Opened by an addon, the game
-- blocks a few of its entries (Set Focus); without a key the game's own menu opens instead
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

function NUF:OpenUnitMenu(frame, unit)
  if not (unit and UnitExists(unit)) then return end
  local which = menuType(unit)
  if UnitPopup_OpenMenu then
    local ok = pcall(UnitPopup_OpenMenu, which, { unit = unit, name = UnitName(unit) })
    if ok then return end
  end
  self:Print("this game version can't open the menu from an addon; bind Menu without a key")
end

----------------------------------------------------------------------------------------------------
-- layout (sizes, positions, fonts, shapes): secure frames, so only out of combat

local function place(f)
  f:ClearAllPoints()
  local p = NUF.db.pos[f.key] or NUF.DEFAULTS.pos[f.key]
  local rel = _G[p[2]] or UIParent
  if rel == f then rel = UIParent end
  f:SetPoint(p[1], rel, p[3], p[4], p[5])
end

-- the bars fill from the right on a mirrored frame; the dark/light text halves and the incoming
-- heal follow the fill's edge
local function setFillSide(f, mirror)
  local bar, fill = f.health, f.health:GetStatusBarTexture()
  bar:SetReverseFill(mirror)
  f.power:SetReverseFill(mirror)
  f.onFill:ClearAllPoints()
  f.onTrack:ClearAllPoints()
  local inc = bar.incoming
  inc:ClearAllPoints()
  inc:SetReverseFill(mirror)
  if mirror then
    f.onFill:SetPoint("TOPLEFT", fill, "TOPLEFT")
    f.onFill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
    f.onTrack:SetPoint("TOPLEFT", bar, "TOPLEFT")
    f.onTrack:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT")
    inc:SetPoint("TOPRIGHT", fill, "TOPLEFT")
    inc:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT")
  else
    f.onFill:SetPoint("TOPLEFT", bar, "TOPLEFT")
    f.onFill:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
    f.onTrack:SetPoint("TOPLEFT", fill, "TOPRIGHT")
    f.onTrack:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT")
    inc:SetPoint("TOPLEFT", fill, "TOPRIGHT")
    inc:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT")
  end
end

local function layoutBig(f, db)
  local w, h, r = db.width, db.height, db.radius
  f:SetSize(w, h)
  -- mirrored (the target, if set): portrait on the right, name right-aligned, bars from the right
  local mirror = f.key == "target" and db.mirrorTarget and true or false
  f.mirror = mirror
  local left, right = PAD, PAD
  local portrait = db.portrait
  f.portrait:SetShown(portrait)
  f.portraitRing:SetShown(portrait)
  if portrait then
    local d = h - 2 * PAD
    f.portrait:ClearAllPoints()
    if mirror then f.portrait:SetPoint("RIGHT", -(PAD + 2), 0) else f.portrait:SetPoint("LEFT", PAD + 2, 0) end
    f.portrait:SetSize(d - 4, d - 4)
    f.portraitRing:ClearAllPoints()
    f.portraitRing:SetPoint("CENTER", f.portrait)
    f.portraitRing:SetSize(d, d)
    if mirror then right = PAD + d + 10 else left = PAD + d + 10 end
  end
  local inner = w - left - right
  local nameH, gap = 14, 4
  local withText = db.powerBar and (db.powerText[f.key] or "none") ~= "none"
  -- bars share the room below the name: with mana text 1/3 mana, 2/3 health; else a thin mana line
  local avail = h - 2 * PAD - nameH - (db.powerBar and 2 * gap or gap)
  local powerH, healthH = 0, avail
  if db.powerBar then
    if withText then
      powerH = math.max(9, math.floor(avail / 3 + 0.5))
    else
      powerH = 6
    end
    healthH = avail - powerH
  end
  if healthH < 14 then
    -- the frame grows rather than squeezing the health bar below readable
    h = h + (14 - healthH)
    healthH = 14
    f:SetHeight(h)
  end
  local top = -PAD

  NUF:SetFont(f.name, false, 13)
  NUF:SetFont(f.tag, true, 10)
  f.role:SetSize(12, 12)
  f.leader:SetSize(12, 12)
  f.marker:SetSize(14, 14)
  f.role:ClearAllPoints()
  f.name:ClearAllPoints()
  f.tag:ClearAllPoints()
  f.leader:ClearAllPoints()
  if mirror then
    f.role:SetPoint("TOPRIGHT", -right, top - 1)
    f.name:SetPoint("TOPRIGHT", f.role, "TOPLEFT", -5, 0)
    f.name:SetPoint("LEFT", f, "LEFT", PAD, 0) -- (narrowed to the tag in FitName)
    f.name:SetJustifyH("RIGHT")
    f.tag:SetPoint("TOPLEFT", PAD, top - 2)
    f.tag:SetJustifyH("LEFT")
    f.leader:SetPoint("BOTTOM", f, "TOPRIGHT", -right - 8, -4)
  else
    f.role:SetPoint("TOPLEFT", left, top - 1)
    f.name:SetPoint("TOPLEFT", f.role, "TOPRIGHT", 5, 0)
    f.name:SetPoint("RIGHT", f, "RIGHT", -PAD, 0) -- (narrowed to the tag in FitName)
    f.name:SetJustifyH("LEFT")
    f.tag:SetPoint("TOPRIGHT", -PAD, top - 2)
    f.tag:SetJustifyH("RIGHT")
    f.leader:SetPoint("BOTTOM", f, "TOPLEFT", left + 8, -4)
  end
  f.name:SetHeight(nameH)
  f.marker:ClearAllPoints()
  f.marker:SetPoint("CENTER", f, "TOP", 0, 0)

  f.health:ClearAllPoints()
  f.health:SetPoint("TOPLEFT", left, top - nameH - gap)
  NUF:SizeBar(f.health, inner, healthH, r)
  f.power:ClearAllPoints()
  f.power:SetPoint("TOPLEFT", f.health, "BOTTOMLEFT", 0, -gap)
  NUF:SizeBar(f.power, inner, math.max(powerH, 1), r)
  f.power:SetShown(powerH > 0)
  setFillSide(f, mirror)

  NUF:SetFont(f.powerText, true, math.max(7, math.min(10, powerH - 2)))
  f.powerText:ClearAllPoints()
  if f.key == "player" then
    f.powerText:SetPoint("LEFT", f.power, "LEFT", 8, 0)
    f.powerText:SetJustifyH("LEFT")
  else
    f.powerText:SetPoint("RIGHT", f.power, "RIGHT", -8, 0)
    f.powerText:SetJustifyH("RIGHT")
  end
  f.powerText:SetShown(withText)
  local size = healthH >= 14 and 10 or 9
  for _, fs in ipairs({ f.hpDark, f.hpLight }) do
    NUF:SetFont(fs, true, size, nil, fs == f.hpDark)
    fs:ClearAllPoints()
    if f.key == "player" then
      fs:SetPoint("LEFT", f.health, "LEFT", 8, 0)
      fs:SetJustifyH("LEFT")
    else
      fs:SetPoint("RIGHT", f.health, "RIGHT", -8, 0)
      fs:SetJustifyH("RIGHT")
    end
  end
end

local function layoutSmall(f, db)
  local w, r = db.totWidth, math.min(db.radius, 8)
  f.mirror = false
  setFillSide(f, false)
  f.name:SetJustifyH("LEFT")
  local h = 46
  f:SetSize(w, h)
  f.portrait:Hide()
  f.portraitRing:Hide()
  NUF:SetFont(f.name, false, 12)
  NUF:SetFont(f.tag, true, 9)
  f.role:SetSize(10, 10)
  f.role:ClearAllPoints()
  f.role:SetPoint("TOPLEFT", PAD, -8)
  f.name:ClearAllPoints()
  f.name:SetPoint("TOPLEFT", f.role, "TOPRIGHT", 4, 1)
  f.name:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
  f.name:SetHeight(13)
  f.tag:ClearAllPoints()
  f.tag:SetPoint("TOPRIGHT", -PAD, -9)
  f.leader:SetSize(10, 10)
  f.leader:ClearAllPoints()
  f.leader:SetPoint("BOTTOM", f, "TOPLEFT", PAD + 6, -4)
  f.marker:SetSize(12, 12)
  f.marker:ClearAllPoints()
  f.marker:SetPoint("CENTER", f, "TOP", 0, 0)
  f.health:ClearAllPoints()
  f.health:SetPoint("TOPLEFT", PAD, -26)
  NUF:SizeBar(f.health, w - 2 * PAD, 10, r)
  f.power:Hide()
  NUF:SetFont(f.powerText, true, 8)
  f.powerText:Hide()
  -- the small frame shows its health text in the tag corner, not in its thin bar
  NUF:SetFont(f.hpDark, true, 9, nil, true)
  NUF:SetFont(f.hpLight, true, 9)
  f.hpDark:SetText("")
  f.hpLight:SetText("")
end

function NUF:Layout()
  if not self.frames then return end
  if InCombatLockdown() then
    self:AfterCombat("layout", function() self:Layout() end)
    return
  end
  local db = self.db
  for key, f in pairs(self.frames) do
    f:SetScale(db.scale)
    if key == "tot" then layoutSmall(f, db) else layoutBig(f, db) end
    place(f)
  end
  if self.LayoutAuras then self:LayoutAuras() end
  if self.LayoutCastBar then self:LayoutCastBar() end
  self:Restyle()
end

----------------------------------------------------------------------------------------------------
-- colours and shapes that don't touch the secure frame itself (allowed in combat)

function NUF:Restyle()
  if not self.frames then return end
  local db = self.db
  for key, f in pairs(self.frames) do
    local r = key == "tot" and math.min(db.radius, 8) or db.radius
    f.radius = r
    local tr, tg, tb = self:Color("track")
    f.health.track:SetVertexColor(tr, tg, tb, db.alpha.track)
    f.power.track:SetVertexColor(tr, tg, tb, db.alpha.track)
    local ir, ig, ib = self:Color("incoming")
    f.health.incoming:GetStatusBarTexture():SetVertexColor(ir, ig, ib, 0.55)
    f.health.incoming:SetShown(db.incomingHeals)
    local cr, cg, cb = self:Color("text")
    f.name:SetTextColor(cr, cg, cb)
    local kr, kg, kb = self:Color("ink")
    f.hpDark:SetTextColor(kr, kg, kb)
    f.hpLight:SetTextColor(cr, cg, cb)
    local pr, pg, pb = self:Color("health")
    f.portraitRing:SetVertexColor(pr, pg, pb)
    f.powerText:SetTextColor(cr, cg, cb)
    for _, fs in ipairs({ f.name, f.tag, f.hpDark, f.hpLight, f.powerText }) do self:ApplyShadow(fs) end
    self:UpdateAll(f)
  end
  if self.StyleCastBar then self:StyleCastBar() end
end

-- the card: border colour by state (aggro > your target > normal)
local function styleCard(f, threat)
  local db = NUF.db
  local sr, sg, sb = NUF:Color("surface")
  local br, bg, bb, w = NUF:Color("border")
  w = 1
  if threat then
    br, bg, bb = NUF:Color("hostile")
    w = 2
  end
  NUF:StyleBox(f.box, f.radius or db.radius, sr, sg, sb, br, bg, bb, db.opacity * db.alpha.surface, w,
    db.opacity * (threat and 1 or db.alpha.border))
end

----------------------------------------------------------------------------------------------------
-- updates

local POWER_KEYS = { MANA = "mana", RAGE = "rage", ENERGY = "energy", FOCUS = "energy", RUNIC_POWER = "rage" }

local function powerColor(unit)
  local _, token = UnitPowerType(unit)
  local key = token and POWER_KEYS[token]
  if key then return NUF:Color(key) end
  local c = token and PowerBarColor and PowerBarColor[token]
  if c then return c.r, c.g, c.b end
  return NUF:Color("mana")
end

-- low health turns the bar to the critical colour. The game tells us the share only as a hidden
-- value, so a colour curve does it: the game looks the colour up itself
local curves = {}
local function healthCurve(r, g, b)
  if NUF.curveOK == false or not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
  local hr, hg, hb = NUF:Color("hostile")
  local key = ("%.3f%.3f%.3f%.3f%.3f%.3f"):format(r, g, b, hr, hg, hb)
  local c = curves[key]
  if c == nil then
    local ok, curve = pcall(function()
      local cv = C_CurveUtil.CreateColorCurve()
      cv:AddPoint(0, CreateColor(hr, hg, hb, 1))
      cv:AddPoint(0.29, CreateColor(hr, hg, hb, 1))
      cv:AddPoint(0.31, CreateColor(r, g, b, 1))
      cv:AddPoint(1, CreateColor(r, g, b, 1))
      return cv
    end)
    c = ok and curve or false
    curves[key] = c
    if not ok then NUF.curveOK = false end
  end
  return c or nil
end

local function healthColor(f, unit)
  if not UnitIsConnected(unit) or UnitIsDeadOrGhost(unit) then return NUF:Color("muted") end
  if f.key ~= "player" then
    if UnitIsPlayer(unit) and NUF.db.classColors and not UnitCanAttack("player", unit) then
      local _, class = UnitClass(unit)
      local r, g, b = NUF:ClassColor(class)
      if r then return r, g, b end
    end
    if UnitCanAttack("player", unit) then
      local reaction = UnitReaction(unit, "player")
      if reaction and not issecret(reaction) and reaction >= 4 and not UnitIsPlayer(unit) then
        return NUF:Color(reaction == 4 and "neutral" or "health")
      end
      return NUF:Color("hostile")
    end
  end
  return NUF:Color("health")
end

local function setHealthColor(f, unit)
  local r, g, b = healthColor(f, unit)
  local tex = f.health:GetStatusBarTexture()
  local hostile = f.key ~= "player" and UnitCanAttack("player", unit)
  if NUF.db.lowHealth and not hostile and UnitIsConnected(unit) and not UnitIsDeadOrGhost(unit) then
    local curve = healthCurve(r, g, b)
    if curve and UnitHealthPercent then
      local ok, color = pcall(UnitHealthPercent, unit, false, curve)
      if ok and type(color) == "table" and color.GetRGB then
        local ok2 = pcall(tex.SetVertexColor, tex, color:GetRGB())
        if ok2 then NUF.curveOK = true return end
      end
      NUF.curveOK = false
    end
  end
  tex:SetVertexColor(r, g, b)
end

-- numbers on bars. The values are hidden, so the game formats them: short ("4.5K", "1.2M") with
-- AbbreviateNumbers, full ("4,436") with BreakUpLargeNumbers, else plain digits; whichever the
-- game accepts for hidden values (remembered in NUF.fullOK)
local function fullNumber(v)
  if NUF.fullOK ~= false and BreakUpLargeNumbers then
    local ok, text = pcall(BreakUpLargeNumbers, v)
    if ok and text ~= nil then return text, "%s" end
    NUF.fullOK = false
  end
  return v, "%d"
end

local function number(v, short)
  if NUF.db.numbers == "full" and not short then return fullNumber(v) end
  return AbbreviateNumbers(v), "%s"
end

-- writes cur / max / percent into fontstrings; returns false if the game refused it
local function writeValues(list, mode, cur, max, pct, short)
  return pcall(function()
    if mode == "percent" then
      for _, fs in ipairs(list) do fs:SetFormattedText("%.0f %%", pct) end
    elseif mode == "both" then
      local a, fa = number(cur, short)
      local b, fb = number(max, short)
      for _, fs in ipairs(list) do fs:SetFormattedText(fa .. " / " .. fb, a, b) end
    else
      local a, fa = number(cur, short)
      for _, fs in ipairs(list) do fs:SetFormattedText(fa, a) end
    end
  end)
end

local function percentOf(fn, unit)
  if not fn then return nil end
  local ok, pct = pcall(fn, unit, true, CurveConstants and CurveConstants.ScaleTo100 or nil)
  if ok and pct ~= nil then return pct end
end

local setHealthText
function setHealthText(f, unit)
  local mode = NUF.db.healthText[f.key] or "none"
  local status
  if not UnitIsConnected(unit) then status = "OFFLINE"
  elseif UnitIsGhost and UnitIsGhost(unit) then status = "GHOST"
  elseif UnitIsDeadOrGhost(unit) then status = "DEAD" end
  local list = f.key == "tot" and { f.tag } or { f.hpDark, f.hpLight }
  if status or mode == "none" then
    for _, fs in ipairs(list) do fs:SetText(status or "") end
    return
  end
  local pct
  if mode == "percent" then
    pct = NUF.percentOK ~= false and percentOf(UnitHealthPercent, unit)
    if not pct then mode = "value" end -- (the game refused the share: numbers instead)
  end
  local ok = writeValues(list, mode, UnitHealth(unit), UnitHealthMax(unit), pct)
  if mode == "percent" then NUF.percentOK = ok end
  if not ok and mode == "percent" then return setHealthText(f, unit) end
  if not ok and NUF.db.numbers == "full" then
    -- full numbers refused for hidden values: short ones rather than none
    NUF.fullOK = false
    ok = writeValues(list, mode, UnitHealth(unit), UnitHealthMax(unit), pct, true)
  end
  if not ok then for _, fs in ipairs(list) do fs:SetText("") end end
end

local function setPowerText(f, unit)
  local mode = NUF.db.powerText[f.key] or "none"
  local fs = f.powerText
  if mode == "none" or not NUF.db.powerBar or UnitIsDeadOrGhost(unit) then fs:SetText("") return end
  local max = UnitPowerMax(unit)
  if not issecret(max) and (max or 0) <= 0 then fs:SetText("") return end -- (no mana, rage or energy at all)
  local pct
  if mode == "percent" then
    pct = percentOf(UnitPowerPercent, unit)
    if not pct then mode = "value" end
  end
  if writeValues({ fs }, mode, UnitPower(unit), UnitPowerMax(unit), pct) then return end
  if writeValues({ fs }, mode, UnitPower(unit), UnitPowerMax(unit), pct, true) then return end
  fs:SetText("")
end

-- incoming heals: the game fills a calculator with hidden values, capped at the missing health
local calc
local function setIncoming(f, unit, max)
  local inc = f.health.incoming
  if not NUF.db.incomingHeals then return end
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
    local v = UnitGetIncomingHeals and UnitGetIncomingHeals(unit)
    inc:SetValue(v or 0)
  end
end

function NUF:UpdateHealth(f)
  local unit = f.unit
  if not UnitExists(unit) then return end
  local max = UnitHealthMax(unit)
  f.health:SetMinMaxValues(0, max)
  if UnitIsDeadOrGhost(unit) or not UnitIsConnected(unit) then
    f.health:SetValue(0)
  else
    f.health:SetValue(UnitHealth(unit))
  end
  setHealthColor(f, unit)
  setHealthText(f, unit)
  if f.key == "tot" then self:FitName(f) end
  pcall(setIncoming, f, unit, max)
end

function NUF:UpdatePower(f)
  local unit = f.unit
  if f.key == "tot" or not UnitExists(unit) then return end
  f.power:SetMinMaxValues(0, UnitPowerMax(unit))
  f.power:SetValue(UnitPower(unit))
  f.power:GetStatusBarTexture():SetVertexColor(powerColor(unit))
  setPowerText(f, unit)
end

local CLASSIFICATION = { worldboss = "BOSS", rareelite = "RARE ELITE", elite = "ELITE", rare = "RARE" }

function NUF:UpdateInfo(f)
  local unit = f.unit
  if not UnitExists(unit) then return end
  local db = self.db
  f.name:SetText(UnitName(unit) or "")
  local tr, tg, tb = self:Color("muted")
  local tag = ""
  if f.key == "player" then
    if UnitIsDeadOrGhost(unit) then
      tag = "DEAD" tr, tg, tb = self:Color("hostile")
    elseif UnitAffectingCombat(unit) then
      tag = "IN COMBAT" tr, tg, tb = self:Color("hostile")
    elseif IsResting() then
      tag = "RESTING" tr, tg, tb = self:Color("incoming")
    end -- (nothing to say when you're simply ready)
  elseif f.key == "target" then
    local level = UnitLevel(unit)
    local lvl = (not issecret(level) and level and level > 0) and tostring(level) or "??"
    local class = UnitClassification and UnitClassification(unit)
    if UnitIsPlayer(unit) then
      local className, file = UnitClass(unit)
      tag = ("%s · %s"):format((className or ""):upper(), lvl)
      local r, g, b = self:ClassColor(file)
      if r then tr, tg, tb = r, g, b end
    elseif class and CLASSIFICATION[class] and not issecret(class) then
      tag = class == "worldboss" and "BOSS" or (CLASSIFICATION[class] .. " · " .. lvl)
      if UnitCanAttack("player", unit) then tr, tg, tb = self:Color("hostile") end
    else
      tag = lvl
      if UnitCanAttack("player", unit) then tr, tg, tb = self:Color("hostile") end
    end
  end
  if f.key ~= "tot" then f.tag:SetText(tag) f.tagPlain = tag end
  f.tag:SetTextColor(tr, tg, tb)
  self:FitName(f)

  -- role icon (in a group), leader, raid marker
  local role = db.roleIcons and UnitGroupRolesAssigned and UnitGroupRolesAssigned(unit)
  local known = role == "TANK" or role == "HEALER" or role == "DAMAGER"
  f.role:SetShown(known and true or false)
  if known then
    self:SetRoleIcon(f.role, role)
    local size = f.key == "tot" and 12 or 14
    f.role:SetSize(size, size)
  else
    f.role:SetWidth(0.1)
  end
  f.leader:SetShown(UnitIsGroupLeader(unit) and true or false)
  local index = GetRaidTargetIndex(unit)
  if index and not issecret(index) and SetRaidTargetIconTexture then
    SetRaidTargetIconTexture(f.marker, index)
    f.marker:Show()
  else
    f.marker:Hide()
  end
  if db.portrait and f.key ~= "tot" then SetPortraitTexture(f.portrait, unit) end
end

-- the name ends before the tag. Not anchored to the tag itself: an empty text has no size, and
-- whatever hangs on it isn't drawn at all (the name vanished when the tag was empty)
function NUF:FitName(f)
  -- (the small frame's tag holds its health, a hidden value: never read back, a fixed room instead)
  local room
  if f.key == "tot" then
    room = 46
  else
    room = (f.tagPlain and f.tagPlain ~= "") and (f.tag:GetStringWidth() + 8) or 0
  end
  if f.mirror then
    f.name:SetPoint("LEFT", f, "LEFT", PAD + room, 0)
  else
    f.name:SetPoint("RIGHT", f, "RIGHT", -PAD - room, 0)
  end
end

-- the game's own role icons (the round ones of the group menu); its tiny atlas icons as a fallback
local ROLE_FILE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_ATLAS = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }
function NUF:SetRoleIcon(tex, role)
  tex:SetVertexColor(1, 1, 1)
  if GetTexCoordsForRoleSmallCircle then
    tex:SetTexture(ROLE_FILE)
    tex:SetTexCoord(GetTexCoordsForRoleSmallCircle(role))
  elseif tex.SetAtlas and ROLE_ATLAS[role] then
    tex:SetAtlas(ROLE_ATLAS[role])
  end
end

-- aggro: on your own frame when anything is on you; on a friendly target when it is tanking;
-- on a hostile target when it is attacking you
function NUF:UpdateThreat(f)
  local unit = f.unit
  local s
  if UnitExists(unit) then
    if f.key ~= "player" and UnitCanAttack("player", unit) then
      s = UnitThreatSituation("player", unit)
    else
      s = UnitThreatSituation(unit)
    end
  end
  local threat = s and not issecret(s) and s >= 2
  styleCard(f, threat)
end

-- range: plain yes/no from your first bound spell; a hidden answer fades through the game itself
function NUF:UpdateRange(f)
  local unit = f.unit
  if f.key == "player" or not self.db.fadeOutOfRange or not UnitExists(unit) then
    f:SetAlpha(1)
    return
  end
  local help = not UnitCanAttack("player", unit)
  local spell = self:RangeSpell(help)
  local inRange
  if spell and C_Spell and C_Spell.IsSpellInRange then
    inRange = C_Spell.IsSpellInRange(spell, unit)
  end
  if inRange == nil and help and UnitInRange then
    inRange = UnitInRange(unit)
  end
  if inRange == nil then
    f:SetAlpha(1)
  elseif issecret(inRange) then
    if f.SetAlphaFromBoolean then f:SetAlphaFromBoolean(inRange, 1, self.db.rangeAlpha) else f:SetAlpha(1) end
  else
    f:SetAlpha(inRange and 1 or self.db.rangeAlpha)
  end
end

function NUF:UpdateAll(f)
  if not UnitExists(f.unit) then return end
  self:UpdateInfo(f)
  self:UpdateHealth(f)
  self:UpdatePower(f)
  self:UpdateThreat(f)
  self:UpdateRange(f)
end

----------------------------------------------------------------------------------------------------
-- events

local byUnit = {}
local ev = CreateFrame("Frame")

local UNIT_EVENTS = {
  UNIT_HEALTH = "UpdateHealth", UNIT_MAXHEALTH = "UpdateHealth", UNIT_HEAL_PREDICTION = "UpdateHealth",
  UNIT_CONNECTION = "UpdateAll", UNIT_POWER_UPDATE = "UpdatePower", UNIT_MAXPOWER = "UpdatePower",
  UNIT_DISPLAYPOWER = "UpdatePower", UNIT_NAME_UPDATE = "UpdateInfo", UNIT_LEVEL = "UpdateInfo",
  UNIT_FLAGS = "UpdateInfo", UNIT_PORTRAIT_UPDATE = "UpdateInfo", UNIT_THREAT_SITUATION_UPDATE = "UpdateThreat",
  UNIT_THREAT_LIST_UPDATE = "UpdateThreat", UNIT_FACTION = "UpdateAll",
}

ev:SetScript("OnEvent", function(_, event, unit)
  local frames = NUF.frames
  if not frames then return end
  local method = UNIT_EVENTS[event]
  if method then
    local f = byUnit[unit]
    if f then NUF[method](NUF, f) end
    -- threat changes on you also change a hostile target's border
    if event:find("THREAT") and frames.target then NUF:UpdateThreat(frames.target) end
    return
  end
  if event == "PLAYER_TARGET_CHANGED" then
    NUF:UpdateAll(frames.target)
    NUF:UpdateAll(frames.tot)
    if NUF.UpdateAuraUnit then NUF:UpdateAuraUnit("target") end
  elseif event == "UNIT_TARGET" then
    if unit == "target" then NUF:UpdateAll(frames.tot) end
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_UPDATE_RESTING" then
    NUF:UpdateInfo(frames.player)
  elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" or event == "RAID_TARGET_UPDATE"
    or event == "PARTY_LEADER_CHANGED" then
    for _, f in pairs(frames) do NUF:UpdateInfo(f) end
  elseif event == "PLAYER_ENTERING_WORLD" then
    for _, f in pairs(frames) do NUF:UpdateAll(f) end
  end
end)

-- the target of target has no events of its own; it and range are checked a few times a second
local ticker = 0
local function onUpdate(_, elapsed)
  ticker = ticker + elapsed
  if ticker < 0.2 then return end
  ticker = 0
  local frames = NUF.frames
  if frames.tot:IsVisible() then NUF:UpdateAll(frames.tot) end
  if frames.target:IsVisible() then NUF:UpdateRange(frames.target) end
end

function NUF:CreateFrames()
  if self.frames then return end
  self.frames = {}
  for key in pairs(UNITS) do
    local f = create(key)
    self.frames[key] = f
    byUnit[f.unit] = f
  end
  self:Layout()
  self:ApplyAllBindings()
  RegisterUnitWatch(self.frames.target)
  RegisterUnitWatch(self.frames.tot)
  for event in pairs(UNIT_EVENTS) do pcall(ev.RegisterEvent, ev, event) end
  for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_TARGET", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_UPDATE_RESTING", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "RAID_TARGET_UPDATE",
    "PARTY_LEADER_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    pcall(ev.RegisterEvent, ev, event)
  end
  ev:SetScript("OnUpdate", onUpdate)
  self:CreateAuras()
  self:CreateCastBar()
  self:SetLocked(self.db.locked, true)
end

-- a grid over the screen while the frames are unlocked (like the game's edit mode): a line every
-- db.grid units from the middle, the middle lines in the health colour
local grid
local function showGrid(on)
  if not on then
    if grid then grid:Hide() end
    return
  end
  if not grid then
    grid = CreateFrame("Frame", nil, UIParent)
    grid:SetAllPoints()
    grid:SetFrameStrata("BACKGROUND")
    grid.lines = {}
  end
  for _, l in ipairs(grid.lines) do l:Hide() end
  local g = NUF.db.grid or 16
  local w, h = UIParent:GetWidth(), UIParent:GetHeight()
  local n = 0
  local function line(vertical, offset, middle)
    n = n + 1
    local l = grid.lines[n]
    if not l then
      l = grid:CreateTexture(nil, "BACKGROUND")
      l:SetTexture(NUF.WHITE)
      grid.lines[n] = l
    end
    l:ClearAllPoints()
    if vertical then
      l:SetPoint("TOP", grid, "TOP", offset, 0)
      l:SetPoint("BOTTOM", grid, "BOTTOM", offset, 0)
      l:SetWidth(middle and 2 or 1)
    else
      l:SetPoint("LEFT", grid, "LEFT", 0, offset)
      l:SetPoint("RIGHT", grid, "RIGHT", 0, offset)
      l:SetHeight(middle and 2 or 1)
    end
    if middle then
      local r, gg, b = NUF:Color("health")
      l:SetVertexColor(r, gg, b, 0.6)
    else
      l:SetVertexColor(1, 1, 1, 0.08)
    end
    l:Show()
  end
  for i = 0, math.floor(w / 2 / g) do
    line(true, i * g, i == 0)
    if i > 0 then line(true, -i * g) end
  end
  for i = 0, math.floor(h / 2 / g) do
    line(false, i * g, i == 0)
    if i > 0 then line(false, -i * g) end
  end
  grid:Show()
end

-- unlocked: target frames shown with your own data so they can be placed
local function rebuildUnits()
  wipe(byUnit)
  for _, f in pairs(NUF.frames) do
    if f.unit == UNITS[f.key] then byUnit[f.unit] = f end
  end
end

function NUF:SetLocked(locked, quiet)
  self:AfterCombat("lock", function()
    self.db.locked = locked
    for _, key in ipairs({ "target", "tot" }) do
      local f = self.frames[key]
      if locked then
        f.unit = UNITS[key]
        f:SetAttribute("unit", f.unit)
        RegisterUnitWatch(f)
      else
        UnregisterUnitWatch(f)
        f.unit = "player"
        f:SetAttribute("unit", "player")
        f:Show()
      end
    end
    rebuildUnits()
    showGrid(not locked)
    if self.UpdateAuraUnit then self:UpdateAuraUnit("target") end
    if self.CastBarPreview then self:CastBarPreview(not locked) end
    self:ApplyAllBindings()
    for _, f in pairs(self.frames) do self:UpdateAll(f) end
    if not quiet then self:Print(locked and "frames locked" or "frames unlocked: drag them with the left mouse button, /nuf lock when done") end
    if self.RefreshOptions then self:RefreshOptions() end
  end)
end

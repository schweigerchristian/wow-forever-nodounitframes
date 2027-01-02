-- The frames: player, target, target of target, focus. Each is a secure unit button (click casting) with
-- a rounded card, name and state line, health bar with incoming heals, power bar.
-- Health and power reach addons only as hidden values: they go straight into bars and text.
local _, NUF = ...
local issecret = NUF.issecret
local yes, plain, connected = NUF.yes, NUF.plain, NUF.connected

local PAD = 10
local UNITS = { player = "player", target = "target", tot = "targettarget", focus = "focus" }
local NAMES = { player = "NodoUnitFramesPlayer", target = "NodoUnitFramesTarget", tot = "NodoUnitFramesTargetTarget",
  focus = "NodoUnitFramesFocus" }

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
  NUF:NameFont(f.name)
  f.name:SetJustifyH("LEFT")
  f.tag = fontString(f)
  f.tag:SetJustifyH("RIGHT")

  f.health = NUF:CreateBar(f, true)
  f.power = NUF:CreateBar(f)
  f.health.edged, f.power.edged = true, true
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
  -- after the click (read only): the click log
  f:HookScript("OnClick", function(self, mouse)
    local get = SecureButton_GetModifiedAttribute
    local typ = get and get(self, "type", mouse)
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

local function layout(f, db)
  local cfg = NUF:Cfg(f.key)
  local w, h, r = cfg.width, cfg.height, NUF:Radius()
  local small = h < 52 -- (a small frame: smaller name and spacing)
  local pad = small and 8 or PAD
  f:SetSize(w, h)
  -- mirrored: name right-aligned, tag left, bars filling from the right
  local mirror = cfg.mirror and true or false
  f.mirror = mirror
  local left, right = pad, pad
  local portrait = cfg.portrait
  local portraitRight = cfg.portraitSide == "right"
  f.portrait:SetShown(portrait)
  f.portraitRing:SetShown(portrait)
  if portrait then
    local d = h - 2 * pad
    f.portrait:ClearAllPoints()
    if portraitRight then f.portrait:SetPoint("RIGHT", -(pad + 2), 0) else f.portrait:SetPoint("LEFT", pad + 2, 0) end
    f.portrait:SetSize(d - 4, d - 4)
    f.portraitRing:ClearAllPoints()
    f.portraitRing:SetPoint("CENTER", f.portrait)
    f.portraitRing:SetSize(d, d)
    if portraitRight then right = pad + d + 8 else left = pad + d + 8 end
  end
  local inner = w - left - right
  local nameH, gap = small and 12 or 14, small and 3 or 4
  local power = cfg.power
  local withText = power and cfg.powerText ~= "none"
  -- bars share the room below the name: with mana text 1/3 mana, 2/3 health; else a thin mana line
  local avail = h - 2 * pad - nameH - (power and 2 * gap or gap)
  local powerH, healthH = 0, avail
  if power then
    if withText then
      powerH = math.max(9, math.floor(avail / 3 + 0.5))
    else
      powerH = small and 4 or 6
    end
    healthH = avail - powerH
  end
  local minH = small and 8 or 14
  if healthH < minH then
    -- the frame grows rather than squeezing the health bar below readable
    h = h + (minH - healthH)
    healthH = minH
    f:SetHeight(h)
  end
  local top = -pad

  NUF:SetFont(f.name, false, small and 12 or 13)
  NUF:SetFont(f.tag, true, small and 9 or 10)
  f.role:SetSize(12, 12)
  f.leader:SetSize(12, 12)
  f.marker:SetSize(14, 14)
  f.role:ClearAllPoints()
  f.name:ClearAllPoints()
  f.tag:ClearAllPoints()
  f.leader:ClearAllPoints()
  f.pad, f.left, f.right = pad, left, right
  if mirror then
    f.role:SetPoint("TOPRIGHT", -right, top - 1)
    f.name:SetPoint("TOPRIGHT", f.role, "TOPLEFT", -5, 0)
    f.name:SetPoint("LEFT", f, "LEFT", left, 0) -- (narrowed to the tag in FitName)
    f.name:SetJustifyH("RIGHT")
    f.tag:SetPoint("TOPLEFT", left, top - 2)
    f.tag:SetJustifyH("LEFT")
    f.leader:SetPoint("BOTTOM", f, "TOPRIGHT", -right - 8, -4)
  else
    f.role:SetPoint("TOPLEFT", left, top - 1)
    f.name:SetPoint("TOPLEFT", f.role, "TOPRIGHT", 5, 0)
    f.name:SetPoint("RIGHT", f, "RIGHT", -right, 0) -- (narrowed to the tag in FitName)
    f.name:SetJustifyH("LEFT")
    f.tag:SetPoint("TOPRIGHT", -right, top - 2)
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
  if not mirror then
    f.powerText:SetPoint("LEFT", f.power, "LEFT", 8, 0)
    f.powerText:SetJustifyH("LEFT")
  else
    f.powerText:SetPoint("RIGHT", f.power, "RIGHT", -8, 0)
    f.powerText:SetJustifyH("RIGHT")
  end
  f.powerText:SetShown(withText)
  local size = healthH >= 14 and 10 or (healthH >= 11 and 9 or 8)
  for _, fs in ipairs({ f.hpDark, f.hpLight }) do
    NUF:SetFont(fs, true, size, nil, fs == f.hpDark)
    fs:ClearAllPoints()
    if not mirror then
      fs:SetPoint("LEFT", f.health, "LEFT", 8, 0)
      fs:SetJustifyH("LEFT")
    else
      fs:SetPoint("RIGHT", f.health, "RIGHT", -8, 0)
      fs:SetJustifyH("RIGHT")
    end
  end
end

function NUF:Layout()
  if not self.frames then return end
  if InCombatLockdown() then
    self:AfterCombat("layout", function() self:Layout() end)
    return
  end
  local db = self.db
  for key, f in pairs(self.frames) do
    self:Try("layout " .. key, function()
      f:SetScale(db.scale * NUF:Cfg(key).scale)
      layout(f, db)
      place(f)
    end)
  end
  if self.LayoutAuras then self:Try("auras", self.LayoutAuras, self) end
  if self.LayoutCastBar then self:Try("cast bars", self.LayoutCastBar, self) end
  if self.LayoutTotems then self:Try("totems", self.LayoutTotems, self) end
  if self.LayoutPillars then self:Try("pillars", self.LayoutPillars, self) end
  self:Restyle()
end

----------------------------------------------------------------------------------------------------
-- colours and shapes that don't touch the secure frame itself (allowed in combat)

function NUF:Restyle()
  if not self.frames then return end
  if self.UpdateComboPoints then self:Try("combo", function() self:UpdateComboPoints() end) end
  local db = self.db
  for key, f in pairs(self.frames) do self:Try("style " .. key, function()
    local r = NUF:Cfg(key).height < 52 and math.min(NUF:Radius(), 8) or NUF:Radius()
    f.radius = r
    local tr, tg, tb = self:Color("track")
    f.health.track:SetVertexColor(tr, tg, tb, db.alpha.track)
    f.power.track:SetVertexColor(tr, tg, tb, db.alpha.track)
    local ir, ig, ib = self:Color("incoming")
    f.health.incoming:GetStatusBarTexture():SetVertexColor(ir, ig, ib, 0.55)
    f.health.incoming:SetShown(db.incomingHeals)
    local cr, cg, cb = self:Color("text")
    f.name:SetTextColor(self:Color("title"))
    local kr, kg, kb = self:Color("ink")
    f.hpDark:SetTextColor(kr, kg, kb)
    f.hpLight:SetTextColor(cr, cg, cb)
    local pr, pg, pb = self:Color("ring")
    f.portraitRing:SetVertexColor(pr, pg, pb)
    f.powerText:SetTextColor(cr, cg, cb)
    for _, fs in ipairs({ f.name, f.tag, f.hpDark, f.hpLight, f.powerText }) do self:ApplyShadow(fs) end
    self:UpdateAll(f)
  end) end
  if self.StyleCastBar then self:StyleCastBar() end
  if self.StyleQuickMenu then self:StyleQuickMenu() end
  if self.StylePillars then self:StylePillars() end
  if self.UpdateDispel then self:UpdateDispel() end
end

-- the card: border colour by state (aggro > your target > normal)
local function styleCard(f, threat)
  local db = NUF.db
  local sr, sg, sb = NUF:Color("surface")
  local br, bg, bb, w = NUF:Color("border")
  w = 1
  if threat then
    br, bg, bb = NUF:Color("aggro")
    w = 2
  end
  NUF:StyleBox(f.box, f.radius or NUF:Radius(), sr, sg, sb, br, bg, bb, db.opacity * db.alpha.surface, w,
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
  if not connected(unit) or yes(UnitIsDeadOrGhost(unit)) then return NUF:Color("muted") end
  if NUF:Cfg(f.key).classColor and yes(UnitIsPlayer(unit)) and not yes(UnitCanAttack("player", unit)) then
    local _, class = UnitClass(unit)
    local r, g, b = NUF:ClassColor(class)
    if r then return r, g, b end
  end
  if f.key ~= "player" then
    if yes(UnitCanAttack("player", unit)) then
      local reaction = UnitReaction(unit, "player")
      if not issecret(reaction) and reaction and reaction >= 4 and not yes(UnitIsPlayer(unit)) then
        return NUF:Color(reaction == 4 and "neutral" or "health")
      end
      return NUF:Color("hostile")
    end
  end
  return NUF:Color("health")
end

local function setHealthColor(f, unit)
  local r, g, b = healthColor(f, unit)
  if NUF.blizzard then NUF:FillText(f.hpDark, r, g, b) end
  local tex = f.health:GetStatusBarTexture()
  local hostile = f.key ~= "player" and yes(UnitCanAttack("player", unit))
  if NUF.db.lowHealth and not hostile and connected(unit) and not yes(UnitIsDeadOrGhost(unit)) then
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

local function number(v, full)
  if full then return fullNumber(v) end
  return AbbreviateNumbers(v), "%s"
end

-- writes "cur / max", "cur" or nothing (mode "both" / "value" / "none"), plus " · 85 %" when a
-- share is given, into fontstrings; returns false if the game refused it
local function writeValues(list, mode, cur, max, pct, full)
  return pcall(function()
    local fmt, args = {}, {}
    if mode == "both" or mode == "value" then
      local a, fa = number(cur, full)
      if mode == "both" then
        local b, fb = number(max, full)
        fmt[#fmt + 1] = fa .. " / " .. fb
        args[#args + 1], args[#args + 2] = a, b
      else
        fmt[#fmt + 1] = fa
        args[#args + 1] = a
      end
    end
    if pct ~= nil then
      fmt[#fmt + 1] = "%.0f %%"
      args[#args + 1] = pct
    end
    local f = table.concat(fmt, " · ")
    for _, fs in ipairs(list) do
      if f == "" then fs:SetText("") else fs:SetFormattedText(f, unpack(args, 1, #args)) end
    end
  end)
end

local function percentOf(fn, unit)
  if not fn then return nil end
  local ok, pct = pcall(fn, unit, true, CurveConstants and CurveConstants.ScaleTo100 or nil)
  if ok and pct ~= nil then return pct end
end

-- write with the frame's number style; full numbers refused for hidden values: short ones instead
local function write(list, cfg, mode, cur, max, pct)
  local full = cfg.numbers == "full" and NUF.fullOK ~= false
  if writeValues(list, mode, cur, max, pct, full) then return true end
  if full then
    NUF.fullOK = false
    if writeValues(list, mode, cur, max, pct, false) then return true end
  end
  if pct ~= nil then
    NUF.percentOK = false
    return writeValues(list, mode, cur, max, nil, false)
  end
  return false
end

NUF.WriteBarText, NUF.PercentOf = write, percentOf

local function setHealthText(f, unit)
  local cfg = NUF:Cfg(f.key)
  local list = { f.hpDark, f.hpLight }
  local status
  if not connected(unit) then status = "OFFLINE"
  elseif UnitIsGhost and yes(UnitIsGhost(unit)) then status = "GHOST"
  elseif yes(UnitIsDeadOrGhost(unit)) then status = "DEAD" end
  if status then
    for _, fs in ipairs(list) do fs:SetText(status) end
    return
  end
  local pct = cfg.percent and NUF.percentOK ~= false and percentOf(UnitHealthPercent, unit) or nil
  if cfg.percent then NUF.percentOK = pct ~= nil end
  if not write(list, cfg, cfg.healthText, UnitHealth(unit), UnitHealthMax(unit), pct) then
    for _, fs in ipairs(list) do fs:SetText("") end
  end
end

local function setPowerText(f, unit)
  local cfg = NUF:Cfg(f.key)
  local mode = cfg.powerText
  local fs = f.powerText
  if mode == "none" or not cfg.power or yes(UnitIsDeadOrGhost(unit)) then fs:SetText("") return end
  local max = UnitPowerMax(unit)
  if not issecret(max) and (max or 0) <= 0 then fs:SetText("") return end -- (no mana, rage or energy at all)
  -- creatures' maximum is hidden, so "has none" can't be told from "0 / 0": no text on them
  if issecret(max) and not yes(UnitIsPlayer(unit)) then fs:SetText("") return end
  local pct
  if mode == "percent" then
    pct = percentOf(UnitPowerPercent, unit)
    mode = pct ~= nil and "none" or "value"
  end
  if not write({ fs }, cfg, mode, UnitPower(unit), max, pct) then fs:SetText("") end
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
  if yes(UnitIsDeadOrGhost(unit)) or not connected(unit) then
    f.health:SetValue(0)
  else
    f.health:SetValue(UnitHealth(unit))
  end
  setHealthColor(f, unit)
  setHealthText(f, unit)
  pcall(setIncoming, f, unit, max)
end

function NUF:UpdatePower(f)
  local unit = f.unit
  if not NUF:Cfg(f.key).power or not UnitExists(unit) then return end
  f.power:SetMinMaxValues(0, UnitPowerMax(unit))
  f.power:SetValue(UnitPower(unit))
  f.power:GetStatusBarTexture():SetVertexColor(powerColor(unit))
  setPowerText(f, unit)
end

local CLASSIFICATION = { worldboss = "BOSS", rareelite = "RARE ELITE", elite = "ELITE", rare = "RARE" }
local MAX_LEVEL = 60 -- your own level (and a party member's, see Group.lua) is shown until then
NUF.MAX_LEVEL = MAX_LEVEL

function NUF:UpdateInfo(f)
  local unit = f.unit
  if not UnitExists(unit) then return end
  self:SetNameText(f.name, UnitName(unit) or "")
  local tr, tg, tb = self:Color("muted")
  local tag, plainTag = "", nil
  if f.key == "player" then
    if yes(UnitIsDeadOrGhost(unit)) then
      tag = "DEAD" tr, tg, tb = self:Color("hostile")
    elseif yes(UnitAffectingCombat(unit)) then
      tag = "IN COMBAT" tr, tg, tb = self:Color("hostile")
    elseif IsResting() then
      tag = "RESTING" tr, tg, tb = self:Color("incoming")
    end -- (nothing to say when you're simply ready)
    local level = UnitLevel(unit)
    if not issecret(level) and level and level > 0 and level < MAX_LEVEL then
      tag = tag == "" and tostring(level) or ("%s · %d"):format(tag, level)
    end
  else
    local level = UnitLevel(unit)
    local lvl = (not issecret(level) and level and level > 0) and tostring(level) or "??"
    local class = UnitClassification and UnitClassification(unit)
    if yes(UnitIsPlayer(unit)) then
      -- (in some places the game hands other players' class over hidden: then the class token, or
      -- the hidden name as it is, without upper-casing it)
      local className, file = UnitClass(unit)
      local plainName = not issecret(className) and className
      local plainFile = not issecret(file) and file
      if plainName then
        tag = ("%s · %s"):format(className:upper(), lvl)
      elseif plainFile then
        tag = ("%s · %s"):format(file, lvl)
      elseif className then
        f.tag:SetFormattedText("%s · %s", className, lvl)
        tag, plainTag = nil, "PLAYER · " .. lvl
      else
        tag = lvl
      end
      local r, g, b = self:ClassColor(file)
      if r then tr, tg, tb = r, g, b end
    elseif not issecret(class) and class and CLASSIFICATION[class] then
      tag = class == "worldboss" and "BOSS" or (CLASSIFICATION[class] .. " · " .. lvl)
      if yes(UnitCanAttack("player", unit)) then tr, tg, tb = self:Color("hostile") end
    else
      tag = lvl
      if yes(UnitCanAttack("player", unit)) then tr, tg, tb = self:Color("hostile") end
    end
  end
  if tag then f.tag:SetText(tag) end
  f.tagPlain = tag or plainTag
  f.tag:SetTextColor(tr, tg, tb)
  self:FitName(f)

  -- role icon (in a group), leader, raid marker
  local role = self:Cfg(f.key).roleIcon and UnitGroupRolesAssigned and plain(UnitGroupRolesAssigned(unit))
  local known = role == "TANK" or role == "HEALER" or role == "DAMAGER"
  f.role:SetShown(known and true or false)
  if known then
    self:SetRoleIcon(f.role, role)
    local size = NUF:Cfg(f.key).height < 52 and 12 or 14
    f.role:SetSize(size, size)
  else
    f.role:SetWidth(0.1)
  end
  f.leader:SetShown(yes(UnitIsGroupLeader(unit)) and true or false)
  local index = GetRaidTargetIndex(unit)
  if not issecret(index) and index and SetRaidTargetIconTexture then
    SetRaidTargetIconTexture(f.marker, index)
    f.marker:Show()
  else
    f.marker:Hide()
  end
  if NUF:Cfg(f.key).portrait then SetPortraitTexture(f.portrait, unit) end
end

-- the name ends before the tag. Not anchored to the tag itself: an empty text has no size, and
-- whatever hangs on it isn't drawn at all (the name vanished when the tag was empty)
function NUF:FitName(f)
  local room = 0
  if f.tagPlain and f.tagPlain ~= "" then
    -- (a hidden tag has a hidden width: then the readable stand-in text's length)
    local w = f.tag:GetStringWidth()
    if issecret(w) then w = #f.tagPlain * 6.5 end
    room = w + 8
  end
  if f.mirror then
    f.name:SetPoint("LEFT", f, "LEFT", (f.left or PAD) + room, 0)
  else
    f.name:SetPoint("RIGHT", f, "RIGHT", -(f.right or PAD) - room, 0)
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
    if f.key ~= "player" and yes(UnitCanAttack("player", unit)) then
      s = UnitThreatSituation("player", unit)
    else
      s = UnitThreatSituation(unit)
    end
  end
  local threat = not issecret(s) and s and s >= 2
  styleCard(f, threat)
end

-- range, friends only (like the game, an enemy never fades: a spell can also say "no" because you stand
-- too close, like Throw in melee). Plain yes/no from your bound spell; a hidden answer fades through
-- the game itself
function NUF:UpdateRange(f)
  local unit = f.unit
  if f.key == "player" or not self.db.fadeOutOfRange or not UnitExists(unit)
    or yes(UnitCanAttack("player", unit)) then
    f:SetAlpha(1)
    return
  end
  local spell = self:RangeSpell(true)
  local inRange
  if spell and C_Spell and C_Spell.IsSpellInRange then
    inRange = C_Spell.IsSpellInRange(spell, unit)
  end
  if not issecret(inRange) and inRange == nil and UnitInRange
    and (yes(UnitInParty(unit)) or yes(UnitInRaid(unit))) then -- (it says "no" for anyone outside the group)
    inRange = UnitInRange(unit)
  end
  if not issecret(inRange) and inRange == nil then
    f:SetAlpha(1)
  elseif issecret(inRange) then
    if f.SetAlphaFromBoolean then f:SetAlphaFromBoolean(inRange, 1, self.db.rangeAlpha) else f:SetAlpha(1) end
  else
    f:SetAlpha(inRange and 1 or self.db.rangeAlpha)
  end
end

function NUF:UpdateAll(f)
  if not UnitExists(f.unit) then return end
  self:Try("name " .. f.key, self.UpdateInfo, self, f)
  self:Try("health " .. f.key, self.UpdateHealth, self, f)
  self:Try("power " .. f.key, self.UpdatePower, self, f)
  self:Try("aggro " .. f.key, self.UpdateThreat, self, f)
  self:Try("range " .. f.key, self.UpdateRange, self, f)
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

-- a new focus, or the focus is there again (it went out of reach: the game hides the frame, keeps
-- the focus, and sends no event when it's back)
local function updateFocus()
  if not NUF.frames then return end
  NUF:UpdateAll(NUF.frames.focus)
  if NUF.UpdateAuraUnit then NUF:UpdateAuraUnit("focus") end
  if NUF.UpdateFocusCast then NUF:UpdateFocusCast() end
end

ev:SetScript("OnEvent", function(_, event, unit)
  local frames = NUF.frames
  if not frames then return end
  local method = UNIT_EVENTS[event]
  if method then
    local f = byUnit[unit]
    if f then NUF[method](NUF, f) end
    -- threat changes on you also change a hostile target's (and focus's) border
    if event:find("THREAT") and frames.target then
      NUF:UpdateThreat(frames.target)
      NUF:UpdateThreat(frames.focus)
    end
    return
  end
  if event == "PLAYER_TARGET_CHANGED" then
    NUF:UpdateAll(frames.target)
    NUF:UpdateAll(frames.tot)
    if NUF.UpdateAuraUnit then NUF:UpdateAuraUnit("target") end
  elseif event == "PLAYER_FOCUS_CHANGED" then
    updateFocus()
  elseif event == "UNIT_TARGET" then
    if unit == "target" then NUF:UpdateAll(frames.tot) end
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_UPDATE_RESTING" then
    -- a fight starts while unlocked: locked again (the target frames show you then, and heals clicked
    -- on them would go to you). At this event the secure frames can still be changed
    if event == "PLAYER_REGEN_DISABLED" and not NUF.db.locked then
      NUF:SetLocked(true, true)
      NUF:Print("frames locked: fight started")
    end
    NUF:UpdateInfo(frames.player)
  elseif event == "PLAYER_LEVEL_CHANGED" then
    NUF:UpdateInfo(frames.player)
  elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" or event == "RAID_TARGET_UPDATE"
    or event == "PARTY_LEADER_CHANGED" then
    for _, f in pairs(frames) do NUF:UpdateInfo(f) end
  elseif event == "PLAYER_ENTERING_WORLD" then
    for _, f in pairs(frames) do NUF:UpdateAll(f) end
  end
end)

-- your own power bar: while power refills by itself, UNIT_POWER_UPDATE comes only once every two
-- seconds, so the bar would jump as if energy came in ticks. UNIT_POWER_FREQUENT comes with every
-- change. The times of the last energy changes are kept for /nuf debug (flowing or ticking?);
-- changes right after a cast of yours are left out (energy spent)
local powerEv = CreateFrame("Frame")
local energyTimes, lastCast = {}, 0
powerEv:SetScript("OnEvent", function(_, event, _, token)
  if event == "UNIT_SPELLCAST_SUCCEEDED" then lastCast = GetTime() return end
  if not NUF.frames then return end
  NUF:UpdatePower(NUF.frames.player)
  if token == "ENERGY" and GetTime() - lastCast > 0.25 then
    energyTimes[#energyTimes + 1] = GetTime()
    if #energyTimes > 40 then table.remove(energyTimes, 1) end
  end
end)

function NUF:PrintEnergy()
  local gaps = {}
  for i = 2, #energyTimes do
    local gap = energyTimes[i] - energyTimes[i - 1]
    if gap < 3 then gaps[#gaps + 1] = gap end -- (longer: the energy was full in between)
  end
  local line = "energy: no changes seen yet (spend some, wait a few seconds)"
  if #gaps >= 3 then
    table.sort(gaps)
    line = ("energy: %d changes, %.2f s apart (median)"):format(#gaps, gaps[math.floor(#gaps / 2) + 1])
  end
  self:Print("%s", line)
  NodoUnitFramesDB.energyProbe = line
end

-- the target of target has no events of its own; it and range are checked a few times a second
local ticker = 0
local function onUpdate(_, elapsed)
  ticker = ticker + elapsed
  if ticker < 0.2 then return end
  ticker = 0
  local frames = NUF.frames
  if frames.tot:IsVisible() then
    NUF:UpdateAll(frames.tot)
    -- its unit changes without an event: the aura rows are pointed at the new one
    -- (a hidden GUID can't be compared: then the rows are pointed again each time, and nothing kept)
    local guid = UnitGUID(frames.tot.unit)
    if NUF.issecret(guid) then
      frames.tot.lastGUID = nil
      if NUF.UpdateAuraUnit then NUF:Try("tot auras", NUF.UpdateAuraUnit, NUF, "tot") end
    elseif guid ~= frames.tot.lastGUID then
      frames.tot.lastGUID = guid
      if NUF.UpdateAuraUnit then NUF:Try("tot auras", NUF.UpdateAuraUnit, NUF, "tot") end
    end
  end
  if frames.target:IsVisible() then NUF:UpdateRange(frames.target) end
  if frames.focus:IsVisible() then NUF:UpdateRange(frames.focus) end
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
  for _, key in ipairs({ "target", "tot", "focus" }) do
    if self:Cfg(key).enabled ~= false then RegisterUnitWatch(self.frames[key]) else self.frames[key]:Hide() end
  end
  self.frames.focus:HookScript("OnShow", function() NUF:Try("focus", updateFocus) end)
  for event in pairs(UNIT_EVENTS) do pcall(ev.RegisterEvent, ev, event) end
  for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_TARGET", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "PLAYER_UPDATE_RESTING", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "RAID_TARGET_UPDATE",
    "PARTY_LEADER_CHANGED", "PLAYER_LEVEL_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    pcall(ev.RegisterEvent, ev, event)
  end
  for _, event in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_SPELLCAST_SUCCEEDED" }) do
    pcall(powerEv.RegisterUnitEvent, powerEv, event, "player")
  end
  ev:SetScript("OnUpdate", onUpdate)
  self:Try("CreateAuras", function() self:CreateAuras() end)
  self:Try("CreateCastBar", function() self:CreateCastBar() end)
  self:Try("CreateQuickMenu", function() self:CreateQuickMenu() end)
  self:Try("CreatePillars", function() self:CreatePillars() end)
  self:Try("CreateTotems", function() self:CreateTotems() end)
  self:Try("CreateSpellBar", function() self:CreateSpellBar() end)
  self:Try("combo", function() self:CreateComboPoints() end)
  self:Try("CreateGroup", function() self:CreateGroup() end)
  -- (loaded in the middle of a fight, e.g. by a /reload: locked)
  self:SetLocked(self.db.locked or InCombatLockdown(), true)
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
      local r, gg, b = NUF:Color("accent")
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

-- unlocked: target and focus frames shown with your own data so they can be placed
-- (target of target and focus only while they're switched on)
local function showUnit(key)
  local f, locked = NUF.frames[key], NUF.db.locked
  f.unit = locked and UNITS[key] or "player"
  f:SetAttribute("unit", f.unit)
  if NUF:Cfg(key).enabled == false then
    UnregisterUnitWatch(f)
    f:Hide()
  elseif locked then
    RegisterUnitWatch(f)
  else
    UnregisterUnitWatch(f)
    f:Show()
  end
end

local function rebuildUnits()
  wipe(byUnit)
  for _, f in pairs(NUF.frames) do
    if f.unit == UNITS[f.key] then byUnit[f.unit] = f end
  end
end

-- target of target or focus switched on or off (in a fight: once it's over)
function NUF:FrameToggled(key)
  self:AfterCombat("toggle " .. key, function()
    showUnit(key)
    self:UpdateAll(self.frames[key])
  end)
end

-- a frame's own scale; the saved offsets count in the frame's own scale: converted, so it stays where it is
function NUF:SetFrameScale(key, v)
  local c, p = self:Cfg(key), self.db.pos[key]
  if p then p[4], p[5] = p[4] * c.scale / v, p[5] * c.scale / v end
  c.scale = v
  self:Layout()
end

function NUF:SetLocked(locked, quiet)
  -- unlocking in a fight is ignored, not made up for afterwards
  if not locked and InCombatLockdown() then
    if not quiet then self:Print("can't unlock in combat") end
    return
  end
  self:AfterCombat("lock", function()
    self.db.locked = locked
    for _, key in ipairs({ "target", "tot", "focus" }) do showUnit(key) end
    rebuildUnits()
    showGrid(not locked)
    if self.UpdateAuraUnit then self:UpdateAuraUnit("target") self:UpdateAuraUnit("focus") end
    if self.CastBarPreview then self:CastBarPreview(not locked) end
    -- locking ends the group test mode (it's for setting up and placing)
    if locked and self.testMode and self.SetTestMode then self:SetTestMode(nil) end
    if self.GroupUnlocked then self:GroupUnlocked(not locked) end
    self:RefreshSpellBar()
    self:ApplyAllBindings()
    for _, f in pairs(self.frames) do self:UpdateAll(f) end
    if not quiet then self:Print(locked and "frames locked" or "frames unlocked: drag them with the left mouse button, /nuf lock when done") end
    if self.RefreshOptions then self:RefreshOptions() end
  end)
end

----------------------------------------------------------------------------------------------------
-- combo points (rogues, druids in cat form): round pips on the target frame's top edge, centred,
-- half over the border like gems; empty ones dim, the ones you have in the combo colour

local combo

local function comboShown()
  if not NUF.db.comboPoints or not UnitExists("target") then return false end
  local _, class = UnitClass("player")
  if class == "ROGUE" then return true end
  if class == "DRUID" then
    local _, token = UnitPowerType("player")
    return token == "ENERGY"
  end
  return false
end

function NUF:CreateComboPoints()
  local f = self.frames and self.frames.target
  if combo or not f then return end
  combo = CreateFrame("Frame", nil, f)
  combo:SetFrameLevel(f:GetFrameLevel() + 20)
  combo.pips = {}
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  pcall(ev.RegisterUnitEvent, ev, "UNIT_POWER_UPDATE", "player")
  pcall(ev.RegisterUnitEvent, ev, "UNIT_MAXPOWER", "player")
  pcall(ev.RegisterUnitEvent, ev, "UNIT_DISPLAYPOWER", "player")
  ev:SetScript("OnEvent", function() NUF:Try("combo", function() NUF:UpdateComboPoints() end) end)
  self:UpdateComboPoints()
end

function NUF:UpdateComboPoints()
  if not combo then return end
  if not comboShown() then combo:Hide() return end
  local kind = Enum and Enum.PowerType and Enum.PowerType.ComboPoints or 4
  local max = UnitPowerMax("player", kind)
  if not max or self.issecret(max) or max <= 0 then max = 5 end
  local n = UnitPower("player", kind)
  if (n == nil or self.issecret(n)) and GetComboPoints then n = GetComboPoints("player", "target") end
  if n == nil or self.issecret(n) then combo:Hide() return end
  local size, gap = 12, 5
  combo:SetSize(max * size + (max - 1) * gap, size)
  combo:ClearAllPoints()
  combo:SetPoint("CENTER", self.frames.target, "TOP", 0, 0)
  local cr, cg, cb = self:Color("combo")
  local tr, tg, tb = self:Color("track")
  local br, bg, bb = self:Color("surface")
  for i = 1, math.max(max, #combo.pips) do
    local pip = combo.pips[i]
    if not pip and i <= max then
      pip = CreateFrame("Frame", nil, combo)
      pip.ring = pip:CreateTexture(nil, "BACKGROUND")
      pip.ring:SetAllPoints()
      pip.dot = pip:CreateTexture(nil, "ARTWORK")
      pip.dot:SetPoint("TOPLEFT", 2, -2)
      pip.dot:SetPoint("BOTTOMRIGHT", -2, 2)
      combo.pips[i] = pip
    end
    if pip then
      pip:SetShown(i <= max)
      pip:SetSize(size, size)
      pip:ClearAllPoints()
      pip:SetPoint("LEFT", combo, "LEFT", (i - 1) * (size + gap), 0)
      self:ShapeTexture(pip.ring, size / 2)
      self:ShapeTexture(pip.dot, size / 2 - 2)
      pip.ring:SetVertexColor(br, bg, bb, 1)
      if i <= n then pip.dot:SetVertexColor(cr, cg, cb, 1) else pip.dot:SetVertexColor(tr, tg, tb, 1) end
    end
  end
  combo:Show()
end

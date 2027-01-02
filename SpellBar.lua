-- Spell indicators: up to ten spells as icons in a bar at your player frame (settings: Spell Indicators).
-- Every icon watches one of two things:
--   ready: bright with a glow while the spell is ready, dark with a countdown while it is not. Spells
--          with charges also show how many are left.
--   time:  a buff on yourself that runs out (Slice and Dice): the time left while it's up, grey without it.
--   buff:  the charges of a buff on yourself (Water Shield). When the buff is gone, a warning shows.
--
-- In a fight the game hides buffs from addons, so this one never reads them. The game's own aura
-- container draws the buff, on top of the warning: no buff, nothing drawn, the warning is visible.
-- "ready" runs on what the game never hides: your own casts, and whether a cooldown is running at all.
local _, NUF = ...

local MAX = 10
local SIZE = 40 -- the icons are drawn at this size, db.size scales the whole bar
local HOME_X, HOME_Y = 0, 6 -- above the player frame, at its right end
local MIN_FIGHT = 20 -- seconds: shorter fights get no chat line
local RIPTIDE, WATER_SHIELD = 408521, 408510
local GREEN, RED = { 0.2, 1, 0.4 }, { 1, 0.15, 0.15 }

local issecret = NUF.issecret

local db
local main, mover
local icons = {}  -- by place in the bar
local active = {} -- what the bar shows right now: { entry, mode, icon, ... }, in order
local fightStart, pending, lastError
local editing = false -- the settings page is open

-- spells --------------------------------------------------------------------------------------------

-- by name the game answers with the rank you have, and only for spells you have
local function spellRef(entry)
  return C_Spell.GetSpellInfo(entry.name) and entry.name or nil
end

local function maxCharges(ref)
  local info = C_Spell.GetSpellCharges and C_Spell.GetSpellCharges(ref)
  return info and info.maxCharges or 0, info
end

local function newEntry(id, mode)
  local info = C_Spell.GetSpellInfo(id)
  if not info or not info.name then return nil end
  local c = mode == "buff" and RED or GREEN
  return { id = id, name = info.name, mode = mode, color = { c[1], c[2], c[3] }, strength = mode == "time" and 0 or 0.7,
    pulse = true, sound = false, ids = {} }
end

local function buffNow(name)
  if InCombatLockdown() or not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return nil end
  local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
  if not ok or not aura or issecret(aura) or issecret(aura.spellId) then return nil end
  return aura.spellId
end

-- every rank is a buff of its own for the game: all ids this spell can have on you
local function collectIds(entry)
  local ids = entry.ids
  ids[entry.id] = true
  local mine = C_Spell.GetSpellInfo(entry.name)
  if mine and mine.spellID then ids[mine.spellID] = true end
  local seen = buffNow(entry.name)
  if seen then ids[seen] = true end
  local SB = C_SpellBook
  if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookItemInfo) then return end
  local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  for i = 1, SB.GetNumSpellBookSkillLines() do
    local line = SB.GetSpellBookSkillLineInfo(i)
    for idx = line and line.itemIndexOffset + 1 or 1, line and line.itemIndexOffset + line.numSpellBookItems or 0 do
      local info = SB.GetSpellBookItemInfo(idx, bank)
      if info and info.name == entry.name and info.spellID then ids[info.spellID] = true end
    end
  end
end

-- "ready" icons --------------------------------------------------------------------------------------

local function drawSwipe(a)
  local cd = a.icon.cooldown
  local getter = a.charges and C_Spell.GetSpellChargeDuration or C_Spell.GetSpellCooldownDuration
  local ok, duration = false, nil
  if getter then ok, duration = pcall(getter, a.ref, true) end
  if ok and duration and pcall(cd.SetCooldownFromDurationObject, cd, duration) then return end
  local length = db.lengths[a.entry.name]
  if a.castAt and length then cd:SetCooldown(a.castAt, length) end
end

local function setReady(a, ready, now)
  if ready == a.ready then return end
  a.ready = ready
  a.readyAt = ready and now or nil
  if not ready then
    drawSwipe(a)
  else
    if not a.charges then a.icon.cooldown:Clear() end
    if a.entry.sound and fightStart and not db.off then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON, "Master") end
  end
end

-- "active" and "only the global cooldown" are never hidden by the game, start and length can be.
-- isOnGCD only counts while the game's cooldown event runs (fromEvent)
local function readCooldown(a, now, fromEvent)
  -- (right after the cast the game's answer may still be the old one)
  if a.castAt and now - a.castAt < 0.4 then return end
  local info = C_Spell.GetSpellCooldown(a.ref)
  if not info then return end
  local length = db.lengths[a.entry.name]
  local over = a.castAt and length and now >= a.castAt + length + 0.1
  if not info.isActive then
    setReady(a, true, now)
  elseif fromEvent and info.isOnGCD then
    setReady(a, true, now)
  elseif fromEvent and info.isOnGCD == false then
    if over then a.castAt = nil end
    setReady(a, false, now)
    drawSwipe(a)
    -- readable outside fights: the real length (a set bonus can shorten it)
    local d = info.duration
    if not a.charges and not issecret(d) and d and d > 2 then db.lengths[a.entry.name] = d end
  elseif not fromEvent and not a.ready and over then
    setReady(a, true, now)
  end
end

local function readCharges(a)
  if not a.charges then return end
  local ok, text = pcall(C_Spell.GetSpellDisplayCount, a.ref)
  if ok then a.icon.count:SetText(text) end
  local _, info = maxCharges(a.ref)
  if info and info.isActive then drawSwipe(a) else a.icon.cooldown:Clear() end
end

local function onCast(a, now)
  if a.fight then a.fight.casts = a.fight.casts + 1 end
  -- (without a known cooldown, or with charges left, the game's cooldown event decides)
  if a.charges or not db.lengths[a.entry.name] then return end
  a.castAt = now
  a.ready, a.readyAt = false, nil
  a.icon.cooldown:SetCooldown(now, db.lengths[a.entry.name])
end

-- "buff" icons ----------------------------------------------------------------------------------------

-- the last charge in yellow, more in white (the game applies the rule, the number stays hidden from us)
local function chargeFormatter()
  if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter) then return nil end
  local ok, f = pcall(function()
    local f = C_StringUtil.CreateNumericRuleFormatter()
    f:SetBreakpoints({
      { threshold = 0, format = "|cffffd100%d|r" },
      { threshold = 2, format = "%d" },
    })
    assert(f:FormatNumber(1) == "|cffffd1001|r" and f:FormatNumber(3) == "3", "unexpected charge text")
    return f
  end)
  if ok then return f end
  lastError = "charge text: " .. tostring(f)
end

local function copyIds(entry)
  local t = {}
  for id in pairs(entry.ids) do t[id] = true end
  return t
end

-- the game's aura container for one place in the bar; outside fights only
local function dressCharges(btn)
  -- (should the game refuse our colours, it writes the number its own way: from 2 up)
  local f = chargeFormatter()
  local done, e = false, nil
  if f then done, e = pcall(btn.SetApplicationCount, btn, btn.Count, { formatter = f }) end
  if not done then
    if e then lastError = "charge text: " .. tostring(e) end
    btn:SetApplicationCount(btn.Count)
  end
end

-- the seconds left, counted down by the game
local function dressTime(btn)
  local cd = btn.Cooldown
  btn:SetDurationCooldown(cd)
  cd:SetHideCountdownNumbers(false)
  pcall(cd.SetMinimumCountdownDuration, cd, 0)
  pcall(cd.SetCountdownFont, cd, "NodoUnitFramesIndicatorFont")
  pcall(cd.SetCountdownAbbrevThreshold, cd, 1) -- ("2m" instead of "1:42")
end

local KINDS = {
  buff = { template = "NodoUnitFramesIndicatorTemplate", dress = dressCharges },
  time = { template = "NodoUnitFramesIndicatorTimeTemplate", dress = dressTime },
}

local function hideBox(b)
  b.key = nil
  pcall(b.frame.SetAuraSlotEnabled, b.frame, "buff", false)
  pcall(b.frame.Hide, b.frame)
end

-- a container per way of showing a buff, made when it's first needed
local function setBuff(icon, entry, kind)
  local b = icon.boxes[kind]
  if b and b.failed then return false end
  for other, o in pairs(icon.boxes) do
    if other ~= kind and o.key then hideBox(o) end
  end
  local key = {}
  for id in pairs(entry.ids) do key[#key + 1] = id end
  table.sort(key)
  key = table.concat(key, " ")
  if b and b.key == key then return true end
  local changing = b ~= nil
  b = b or {}
  local ok, err = pcall(function()
    local box = b.frame
    if changing then
      box:SetAuraSlotCandidateFilters("buff", { includeSpellIDs = copyIds(entry) })
      box:SetAuraSlotEnabled("buff", true)
      box:Show()
      return
    end
    box = CreateFrame("AuraContainer", nil, icon, "CustomAuraContainerTemplate")
    b.frame = box
    box:EnableMouse(false)
    if box.SetEditModePreviewEnabled then box:SetEditModePreviewEnabled(false) end
    box:SetAllPoints(icon)
    box:SetFrameLevel(icon:GetFrameLevel() + 10)
    local styled, why
    box:AddAuraSlot("buff", "HELPFUL", {
      templateNames = { KINDS[kind].template },
      candidateFilters = { includeSpellIDs = copyIds(entry) },
      initializeFrame = function(btn)
        styled, why = pcall(function()
          btn:SetPoint("TOPLEFT", box, "TOPLEFT")
          btn:SetSize(SIZE, SIZE)
          btn:EnableMouse(false)
          btn:SetIcon(btn.Icon)
          KINDS[kind].dress(btn)
        end)
      end,
    })
    if not styled then error(why or "the game made no button", 0) end
    box:SetUnit("player")
  end)
  icon.boxes[kind] = b
  if ok then
    b.key = key
    return true
  end
  lastError = tostring(err)
  b.key = nil
  if b.frame then pcall(b.frame.Hide, b.frame) end
  -- (in dungeons the game may refuse changes outside a fight too: the next refresh tries again)
  if changing then return false end
  b.failed = true
  pcall(NUF.LogError, NUF, "spell indicator (buff)", err)
  NUF:Print("a buff indicator could not be made, it stays off; details: /nuf debug")
  return false
end

local function clearBuff(icon)
  for _, b in pairs(icon.boxes) do
    if b.key then hideBox(b) end
  end
end

-- an icon -----------------------------------------------------------------------------------------------

local function makeIcon(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(SIZE, SIZE)
  f.boxes = {}
  f.edge = f:CreateTexture(nil, "BACKGROUND")
  f.edge:SetAllPoints()
  f.edge:SetTexture(NUF.WHITE)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetPoint("TOPLEFT", 2, -2)
  f.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  f.cooldown = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
  f.cooldown:SetAllPoints(f.icon)
  f.cooldown:SetDrawEdge(false)
  f.cooldown:SetDrawBling(false)
  f.cooldown:SetHideCountdownNumbers(false)
  -- the strength is the alpha of this frame, the pulse runs on the textures in it
  local glow = CreateFrame("Frame", nil, f)
  glow:SetAllPoints()
  glow:SetFrameLevel(f:GetFrameLevel() + 3)
  glow.ring = glow:CreateTexture(nil, "OVERLAY")
  glow.ring:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
  glow.ring:SetBlendMode("ADD")
  glow.ring:SetPoint("CENTER")
  glow.fill = glow:CreateTexture(nil, "ARTWORK")
  glow.fill:SetTexture(NUF.WHITE)
  glow.fill:SetBlendMode("ADD")
  glow.fill:SetAllPoints()
  glow.pulses = {}
  for _, tex in ipairs({ glow.ring, glow.fill }) do
    local group = tex:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local anim = group:CreateAnimation("Alpha")
    anim:SetFromAlpha(1)
    anim:SetToAlpha(0.25)
    anim:SetDuration(0.5)
    glow.pulses[#glow.pulses + 1] = group
  end
  -- (an animation may not start on something hidden: start it again whenever the glow appears)
  glow:SetScript("OnShow", function(self)
    for _, group in ipairs(self.pulses) do
      if self.pulsing then group:Play() else group:Stop() end
    end
  end)
  f.glow = glow
  local texts = CreateFrame("Frame", nil, f)
  texts:SetAllPoints()
  texts:SetFrameLevel(f:GetFrameLevel() + 5)
  f.text = texts:CreateFontString(nil, "OVERLAY", "NodoUnitFramesIndicatorFont")
  f.text:SetPoint("CENTER")
  f.count = texts:CreateFontString(nil, "OVERLAY", "NodoUnitFramesIndicatorSmallFont")
  f.count:SetPoint("BOTTOMRIGHT", -3, 3)
  return f
end

-- everything about an icon that does not change while you play
local function styleIcon(icon, entry, mode)
  local c, s = entry.color, entry.strength
  local buff = mode ~= "ready"
  icon.icon:SetTexture(C_Spell.GetSpellTexture(entry.id))
  icon.glow:SetAlpha(s)
  -- a ready spell glows around the icon; a missing buff only inside it, where the game's icon covers the
  -- warning as soon as the buff is back
  icon.glow.ring:SetShown(not buff)
  icon.glow.ring:SetSize(SIZE * (1.5 + 0.5 * s), SIZE * (1.5 + 0.5 * s))
  icon.glow.ring:SetVertexColor(c[1], c[2], c[3])
  icon.glow.fill:SetVertexColor(c[1], c[2], c[3], buff and 0.7 or 0.3 * s)
  icon.glow.pulsing = entry.pulse
  for _, group in ipairs(icon.glow.pulses) do
    if entry.pulse then group:Play() else group:Stop() end
  end
  icon.count:SetText("")
  icon.text:SetText("")
  icon.cooldown:Clear()
end

-- lit: it wants your attention. glowing: and may glow
local function drawIcon(icon, entry, mode, lit, glowing, seconds)
  local c = entry.color
  if mode ~= "ready" then
    icon.icon:SetDesaturated(true)
    icon.icon:SetVertexColor(0.6, 0.6, 0.6)
    icon.text:SetTextColor(1, 1, 1)
    icon.text:SetText(mode == "buff" and "0" or "")
  else
    local shade = lit and 1 or 0.45
    icon.icon:SetDesaturated(not lit)
    icon.icon:SetVertexColor(shade, shade, shade)
    icon.text:SetTextColor(1, 0.35, 0.25)
    icon.text:SetText(seconds and seconds >= 1.5 and ("+%d"):format(math.floor(seconds)) or "")
  end
  if lit and entry.strength > 0 then icon.edge:SetVertexColor(c[1], c[2], c[3])
  else icon.edge:SetVertexColor(0.05, 0.05, 0.05) end
  icon.glow:SetShown(glowing and lit or false)
end

local function drawBar(now)
  for _, a in ipairs(active) do
    local glowing = fightStart ~= nil or editing or not db.fightOnly
    if a.mode ~= "ready" then
      drawIcon(a.icon, a.entry, a.mode, true, glowing)
    else
      local waited = db.seconds and a.ready and fightStart and now - math.max(a.readyAt or 0, fightStart) or nil
      drawIcon(a.icon, a.entry, a.mode, a.ready, glowing, waited)
    end
  end
end

-- the bar ------------------------------------------------------------------------------------------------

local function anchorFrame() return NUF.frames and NUF.frames.player or UIParent end

-- db.x, db.y: from the anchor's top right corner to the bar's bottom right corner
local function place()
  main:ClearAllPoints()
  main:SetScale(db.size / SIZE)
  main:SetPoint("BOTTOMRIGHT", anchorFrame(), "TOPRIGHT", db.x, db.y)
end

-- after dragging: where the bar is now, seen from the anchor
local function keepPlace()
  local a = anchorFrame()
  local ms, as = main:GetEffectiveScale(), a:GetEffectiveScale()
  local right, bottom, aRight, aTop = main:GetRight(), main:GetBottom(), a:GetRight(), a:GetTop()
  if right and bottom and aRight and aTop then
    db.x, db.y = right - aRight * as / ms, bottom - aTop * as / ms
  end
end

function NUF:SpellBarSize(v)
  -- (offsets count in the bar's own scale: keep its corner where it is)
  db.x, db.y = db.x * db.size / v, db.y * db.size / v
  db.size = v
end

-- build the bar from db.slots. In a fight the game's buff icons may not be touched: afterwards
local function refreshBar(first)
  local fighting = InCombatLockdown()
  if fighting and not first then
    pending = true
    return
  end
  pending = false
  local now = GetTime()
  local old = {}
  for _, a in ipairs(active) do old[a.entry] = a end
  active = {}
  for _, entry in ipairs(db.slots) do
    local ref = spellRef(entry)
    local icon = icons[#active + 1]
    local ok = ref ~= nil
    if ok and entry.mode ~= "ready" then
      if fighting then
        ok, pending = false, true
      else
        collectIds(entry)
        ok = setBuff(icon, entry, entry.mode)
      end
    elseif ok then
      clearBuff(icon)
    end
    if ok then
      local a = old[entry] or { entry = entry, ready = true }
      a.icon, a.ref, a.mode = icon, ref, entry.mode
      a.charges = entry.mode == "ready" and maxCharges(ref) > 1 or false
      if fightStart and not a.fight then a.fight = { casts = 0, unused = 0 } end
      styleIcon(icon, entry, entry.mode)
      active[#active + 1] = a
      if entry.mode == "ready" then
        readCooldown(a, now)
        if not a.ready then drawSwipe(a) end
        readCharges(a)
      end
    end
  end
  local n = #active
  local step = SIZE + db.gap * SIZE / db.size -- (the gap in real pixels, whatever the size)
  for i, icon in ipairs(icons) do
    icon:SetShown(i <= n)
    if i > n then clearBuff(icon) end
    icon:ClearAllPoints()
    if db.vertical then icon:SetPoint("TOPLEFT", 0, -(i - 1) * step)
    else icon:SetPoint("TOPLEFT", (i - 1) * step, 0) end
  end
  local long = math.max(1, n) * step - (step - SIZE)
  main:SetSize(db.vertical and SIZE or long, db.vertical and long or SIZE)
  main:SetAlpha(db.off and 0 or 1)
  mover:SetShown((editing or not NUF.db.locked) and not db.off and not fighting)
  place()
  drawBar(now)
end

local function buildBar()
  main = CreateFrame("Frame", "NodoUnitFramesSpellBar", UIParent)
  main:SetSize(SIZE, SIZE)
  main:SetMovable(true)
  main:SetClampedToScreen(true)
  for i = 1, MAX do icons[i] = makeIcon(main) end
  mover = CreateFrame("Frame", nil, main)
  mover:SetAllPoints()
  mover:SetFrameLevel(main:GetFrameLevel() + 40)
  mover:EnableMouse(true)
  mover:RegisterForDrag("LeftButton")
  mover:SetScript("OnDragStart", function()
    if InCombatLockdown() then return end
    mover.moving = true
    main:StartMoving()
  end)
  function mover:Drop()
    if not self.moving then return end
    self.moving = nil
    main:StopMovingOrSizing()
    keepPlace()
    place()
  end
  mover:SetScript("OnDragStop", mover.Drop)
  mover.text = mover:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  NUF:SetFont(mover.text, true, 9)
  mover.text:SetTextColor(NUF:Color("incoming"))
  mover.text:SetPoint("BOTTOM", mover, "TOP", 0, 4)
  mover.text:SetText("DRAG TO MOVE")
  mover:Hide()
end

-- the list of spells ----------------------------------------------------------------------------------------

local function indexOf(entry)
  for i, e in ipairs(db.slots) do if e == entry then return i end end
end

-- whether the spell has a cooldown of its own; nil if that's not known (yet)
local function hasCooldown(id, name)
  if db.lengths[name] or maxCharges(id) > 1 then return true end
  local ok, ms = pcall(function() return GetSpellBaseCooldown(id) end)
  if ok and ms and not issecret(ms) then return ms > 0 end
end

local function guessMode(id, name)
  if name:find("Shield") then return "buff" end
  local cooldown = hasCooldown(id, name)
  -- nothing to wait for: what matters is the buff it leaves
  if cooldown == false or cooldown == nil and buffNow(name) then return "time" end
  return "ready"
end

function NUF:IndicatorMode(entry, mode)
  if mode == entry.mode then return end
  -- the time alone is meant to be grey without the buff; the other two live from their glow
  if mode == "time" then entry.strength = 0
  elseif entry.mode == "time" and entry.strength == 0 then entry.strength = 0.7 end
  entry.mode = mode
end

-- "ready" says nothing about a spell without a cooldown (Slice and Dice, put in before "time" existed):
-- changed over once, a choice made in the settings stays
local function correctModes()
  local any = false
  for _, entry in ipairs(db.slots) do
    if entry.mode == "ready" and not entry.picked and guessMode(entry.id, entry.name) == "time" then
      NUF:IndicatorMode(entry, "time")
      any = true
    end
  end
  return any
end

-- a new indicator for this spell, before place "at"; its entry, or nil and why not
function NUF:AddIndicator(id, at)
  local info = C_Spell.GetSpellInfo(id)
  if not info or not info.name then return nil, "unknown spell" end
  for _, e in ipairs(db.slots) do
    if e.name == info.name then return e end
  end
  if #db.slots >= MAX then return nil, "all ten slots are taken, drag one out first" end
  local entry = newEntry(id, guessMode(id, info.name))
  table.insert(db.slots, math.min(at or MAX, #db.slots + 1), entry)
  refreshBar()
  return entry
end

function NUF:MoveIndicator(entry, to)
  local from = indexOf(entry)
  if not from then return end
  table.remove(db.slots, from)
  table.insert(db.slots, math.min(to, #db.slots + 1), entry)
  refreshBar()
end

-- the entry next to it, for the settings to go on with
function NUF:RemoveIndicator(entry)
  local i = indexOf(entry)
  if not i then return end
  table.remove(db.slots, i)
  refreshBar()
  return db.slots[i] or db.slots[i - 1]
end

-- for the settings page ------------------------------------------------------------------------------------

NUF.INDICATORS_MAX = MAX
NUF.CreateIndicatorIcon = function(_, parent) return makeIcon(parent) end
function NUF:SpellBarDB() return db end
function NUF:RefreshSpellBar() if main then refreshBar() end end
function NUF:IndicatorKnown(entry) return spellRef(entry) ~= nil end

function NUF:IndicatorPreview(icon, entry)
  styleIcon(icon, entry, entry.mode)
  drawIcon(icon, entry, entry.mode, true, true)
end

-- the page is open: the bar can be dragged and shows its glow
function NUF:EditSpellBar(on)
  if editing == on then return end
  editing = on
  self:RefreshSpellBar()
end

function NUF:ResetSpellBarPlace()
  if not db then return end
  db.x, db.y = HOME_X, HOME_Y
  self:RefreshSpellBar()
end

-- fights ------------------------------------------------------------------------------------------------------

local function startFight(now)
  fightStart = now
  for _, a in ipairs(active) do a.fight = { casts = 0, unused = 0 } end
end

local function endFight(now)
  local length = fightStart and now - fightStart or 0
  fightStart = nil
  local out = {}
  for _, a in ipairs(active) do
    local f = a.fight
    a.fight = nil
    if f and a.mode == "ready" then
      out[#out + 1] = ("%s %d casts (%.1f per minute), ready but unused %d%%"):format(a.entry.name, f.casts,
        f.casts / math.max(length, 1) * 60, math.floor(f.unused / math.max(length, 1) * 100 + 0.5))
    end
  end
  if length < MIN_FIGHT or db.off or not db.report or #out == 0 then return end
  NUF:Print("%s", ("fight of %d s: "):format(math.floor(length + 0.5)) .. table.concat(out, "; "))
end

local since = 0
local function onUpdate(_, elapsed)
  since = since + elapsed
  if since < 0.1 then return end
  local step = since
  since = 0
  local now = GetTime()
  for _, a in ipairs(active) do
    if a.mode == "ready" then
      if a.fight and a.ready then a.fight.unused = a.fight.unused + step end
      readCooldown(a, now)
    end
  end
  drawBar(now)
end

-- start ---------------------------------------------------------------------------------------------------------

local function yes(v)
  if issecret(v) then return "hidden" end
  return tostring(v)
end

function NUF:PrintSpellBar()
  if not main then self:Print("spell indicators: not made") return end
  self:Print("spell indicators: %d of %d shown, in combat %s, waiting %s; error: %s", #active, #db.slots,
    yes(InCombatLockdown()), yes(pending), lastError or "none")
  for _, a in ipairs(active) do
    if a.mode ~= "ready" then
      local ids = {}
      for id in pairs(a.entry.ids) do ids[#ids + 1] = tostring(id) end
      self:Print("  %s: %s, icon made %s, ids %s", a.entry.name, a.mode, yes(a.icon.boxes[a.mode] and not a.icon.boxes[a.mode].failed), table.concat(ids, " "))
    else
      local info = C_Spell.GetSpellCooldown(a.ref)
      self:Print("  %s: ready %s, charges %s, cooldown %s s; game: active %s, GCD only %s, length %s", a.entry.name,
        yes(a.ready), yes(a.charges), yes(db.lengths[a.entry.name]), yes(info and info.isActive),
        yes(info and info.isOnGCD), yes(info and info.duration))
    end
  end
end

-- kept per character, like the click casting
local function load()
  local char = NUF.charDB
  if type(char.spellBar) ~= "table" then
    -- (the bar was part of NodoTweaks first: its settings move over once)
    local old = type(NodoTweaksCharDB) == "table" and NodoTweaksCharDB.bar
    char.spellBar = type(old) == "table" and NUF.DeepCopy(old) or {}
  end
  db = char.spellBar
  for k, v in pairs({ x = HOME_X, y = HOME_Y, size = SIZE, gap = 6, vertical = false, off = false,
    fightOnly = true, seconds = true, report = true }) do
    if db[k] == nil then db[k] = v end
  end
  db.lengths = db.lengths or {}
  if not db.slots then
    db.slots = {}
    local _, class = UnitClass("player")
    if class == "SHAMAN" then
      local riptide = newEntry(RIPTIDE, "ready")
      if riptide then
        db.slots[1] = riptide
        db.lengths[riptide.name] = 8
      end
      db.slots[#db.slots + 1] = newEntry(WATER_SHIELD, "buff")
    end
  end
end

local ev = CreateFrame("Frame")
local function onEvent(_, event, ...)
  local now = GetTime()
  if event == "PLAYER_REGEN_DISABLED" then
    mover:Drop()
    mover:Hide()
    startFight(now)
  elseif event == "PLAYER_REGEN_ENABLED" then
    endFight(now)
    -- (also brings back what moves the bar)
    refreshBar()
  elseif event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES" then
    for _, a in ipairs(active) do
      if a.mode == "ready" then
        if event == "SPELL_UPDATE_COOLDOWN" then readCooldown(a, now, true) end
        readCharges(a)
      end
    end
  elseif event == "SPELLS_CHANGED" then
    refreshBar()
    if editing then NUF:RefreshOptions() end
  elseif event == "UNIT_AURA" then
    -- outside fights buffs are readable: learn the id this one really has
    if InCombatLockdown() then return end
    if correctModes() then
      refreshBar()
      if editing then NUF:RefreshOptions() end
    end
    for _, a in ipairs(active) do
      local id = a.mode ~= "ready" and buffNow(a.entry.name)
      if id and not a.entry.ids[id] then
        a.entry.ids[id] = true
        setBuff(a.icon, a.entry, a.mode)
      end
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local _, _, spellID = ...
    if issecret(spellID) or not spellID then return end
    local info = C_Spell.GetSpellInfo(spellID)
    for _, a in ipairs(active) do
      if info and a.mode == "ready" and info.name == a.entry.name then onCast(a, now) end
    end
  end
end

function NUF:CreateSpellBar()
  if main then return end
  load()
  correctModes()
  buildBar()
  if InCombatLockdown() then startFight(GetTime()) end
  refreshBar(true)
  for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "SPELL_UPDATE_COOLDOWN",
    "SPELL_UPDATE_CHARGES", "SPELLS_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, event)
  end
  ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
  ev:RegisterUnitEvent("UNIT_AURA", "player")
  ev:SetScript("OnEvent", onEvent)
  ev:SetScript("OnUpdate", onUpdate)
end

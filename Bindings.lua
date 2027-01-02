-- Click casting: mouse button + modifiers -> spell (with rank), target or menu, separately for
-- friendly and hostile units. Written into the secure frames' attributes, only out of combat.
local _, NUF = ...

NUF.BUTTONS = { { 1, "Left" }, { 2, "Right" }, { 3, "Middle" }, { 4, "Button 4" }, { 5, "Button 5" } }
NUF.MODS = { "", "shift", "ctrl", "alt" }
NUF.MOD_NAMES = { [""] = "No key", shift = "Shift", ctrl = "Ctrl", alt = "Alt" }
NUF.KINDS = { "spell", "target", "menu", "quick", "none" }
NUF.KIND_NAMES = { spell = "Spell", target = "Target", menu = "Game Menu", quick = "NUF Menu", none = "—" }
local TYPE = { spell = "spell", target = "target", menu = "togglemenu" }

-- spell names in the player's language, from their ids
local function spellName(id)
  local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
  if type(info) == "table" then return info.name end
  return GetSpellInfo and (GetSpellInfo(id)) or nil
end
NUF.SpellName = spellName

-- every rank of a spell in your spellbook: { {rank=1, id=...}, ... }. Remembered per spell until the
-- bindings are applied again (with 80+ cells the spellbook was walked thousands of times in a row:
-- "script ran too long")
local ranksCache = {}
function NUF:ResetRanks() wipe(ranksCache) end

function NUF:Ranks(name)
  if name and ranksCache[name] then return ranksCache[name] end
  local list = {}
  local SB = C_SpellBook
  if not (name and SB and SB.GetNumSpellBookSkillLines) then return list end
  local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  local spellType = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
  local lname = name:lower()
  for i = 1, SB.GetNumSpellBookSkillLines() do
    local line = SB.GetSpellBookSkillLineInfo(i)
    if line and not line.shouldHide then
      for idx = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local info = SB.GetSpellBookItemInfo(idx, bank)
        if info and info.spellID and info.name and info.name:lower() == lname and not info.isPassive
          and (not spellType or info.itemType == spellType) then
          list[#list + 1] = { id = info.spellID, rank = tonumber((info.subName or ""):match("(%d+)")) or #list + 1, name = info.name }
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.rank < b.rank end)
  if name then ranksCache[name] = list end
  return list
end

-- what the "spell" attribute gets: the name for your highest rank, the spell id for a fixed rank
function NUF:SpellValue(action)
  if not action.spell or action.spell == "" then return nil end
  if action.rank then
    for _, r in ipairs(self:Ranks(action.spell)) do
      if r.rank == action.rank then return r.id end
    end
    return ("%s(Rank %d)"):format(action.spell, action.rank)
  end
  local ranks = self:Ranks(action.spell)
  return ranks[1] and ranks[1].name or action.spell
end

-- the class's first bindings (only spells you know; the rest is yours to set in /nuf)
local CLASS_DEFAULTS = {
  SHAMAN = {
    { "shift", 1, { 331 }, { 403 } },     -- Healing Wave / Lightning Bolt
    { "ctrl", 1, { 8004 }, { 8042 } },    -- Lesser Healing Wave / Earth Shock
    { "alt", 1, { 1064 }, { 370 } },      -- Chain Heal / Purge
    { "shift", 2, { 526 } },              -- Cure Poison
    { "ctrl", 2, { 2870 } },              -- Cure Disease
    { "alt", 2, { 2008 } },               -- Ancestral Spirit
  },
  PRIEST = {
    { "shift", 1, { 2050 }, { 585 } },    -- Lesser Heal / Smite
    { "ctrl", 1, { 2061 } },              -- Flash Heal
    { "alt", 1, { 139 } },                -- Renew
    { "shift", 2, { 17 } },               -- Power Word: Shield
    { "ctrl", 2, { 527 } },               -- Dispel Magic
  },
  PALADIN = {
    { "shift", 1, { 635 } },              -- Holy Light
    { "ctrl", 1, { 19750 } },             -- Flash of Light
    { "shift", 2, { 1152 } },             -- Purify
  },
  DRUID = {
    { "shift", 1, { 5185 }, { 5176 } },   -- Healing Touch / Wrath
    { "ctrl", 1, { 774 } },               -- Rejuvenation
    { "alt", 1, { 8936 } },               -- Regrowth
    { "shift", 2, { 8946 } },             -- Cure Poison
  },
}

local function action(kind, spell, rank)
  return { kind = kind, spell = spell, rank = rank }
end

-- bindings: binds["shift|1"] = { help = action, harm = action } (modifier | mouse button)
function NUF.BindKey(mod, button) return mod .. "|" .. button end

function NUF:DefaultBindings()
  local binds = {
    [self.BindKey("", 1)] = { help = action("target"), harm = action("target") },
    [self.BindKey("", 2)] = { help = action("menu"), harm = action("menu") },
  }
  local _, class = UnitClass("player")
  for _, d in ipairs(CLASS_DEFAULTS[class] or {}) do
    local help = d[3] and spellName(d[3][1])
    local harm = d[4] and spellName(d[4][1])
    if help or harm then
      binds[self.BindKey(d[1], d[2])] = {
        help = help and action("spell", help) or action("none"),
        harm = harm and action("spell", harm) or action("none"),
      }
    end
  end
  return binds
end

function NUF:SetupBindings()
  local db = self.charDB -- (click casting is per character: classes differ)
  if not db.binds then
    if db.bindings then
      -- the first version's list: the lower of two rows with the same key won, so it wins here too
      db.binds = {}
      for _, b in ipairs(db.bindings) do
        if b.mod and b.button then db.binds[self.BindKey(b.mod, b.button)] = { help = b.help, harm = b.harm } end
      end
    else
      db.binds = self:DefaultBindings()
    end
  end
  db.bindings = nil
end

-- the action on one slot (never nil)
function NUF:GetAction(mod, button, side)
  local b = self.charDB.binds[self.BindKey(mod, button)]
  return b and b[side] or action("none")
end

function NUF:SetAction(mod, button, side, act)
  local key = self.BindKey(mod, button)
  local b = self.charDB.binds[key] or { help = action("none"), harm = action("none") }
  b[side] = { kind = act.kind, spell = act.spell, rank = act.rank }
  if b.help.kind == "none" and b.harm.kind == "none" then b = nil end
  self.charDB.binds[key] = b
  self:ApplyAllBindings()
end

-- the attribute keys we wrote per frame, so a new set can clear the old one
local written = setmetatable({}, { __mode = "k" })

local function set(frame, key, value)
  frame:SetAttribute(key, value)
  local w = written[frame]
  if not w then w = {} written[frame] = w end
  w[key] = true
end

-- "target" and "togglemenu" run only on a click without Shift / Ctrl / Alt: with a key the game's
-- own click settings decide. So a Target slot with a key becomes the /target command (a secure
-- macro, works in combat too)
local MOUSE_NAMES = { "LeftButton", "RightButton", "MiddleButton", "Button4", "Button5" }

-- Game Menu: the game's unit menu. Without a key the game's own "togglemenu"; with a key the game
-- refuses it on a unit button, so the secure click snippet (QuickMenu.lua) renames the click to
-- "nufmenu", which clicks a secure button that opens it ("nufgame-..." marks those clicks). NUF Menu: the addon's quick menu.
local function applyAction(frame, typeKey, spellKey, macroKey, act, withKey, side, keyPart)
  if not act or act.kind == "none" then
    set(frame, typeKey, "")
    return
  end
  if act.kind == "quick" or (act.kind == "menu" and withKey) then
    set(frame, typeKey, "")
    set(frame, (act.kind == "quick" and "nufquick-" or "nufgame-") .. side .. "-" .. keyPart, true)
    return
  end
  if act.kind == "target" and withKey then
    set(frame, typeKey, "macro")
    set(frame, macroKey, "/target " .. (frame:GetAttribute("unit") or "target"))
    -- (the cell's unit changes with the roster: the secure click snippet (QuickMenu.lua) writes the
    -- current one into this macro right before the click - [@mouseover] didn't reach the cells)
    set(frame, "nuftgt-" .. keyPart, macroKey)
    return
  end
  set(frame, typeKey, TYPE[act.kind])
  if act.kind == "spell" then set(frame, spellKey, NUF:SpellValue(act)) end
end

local function same(a, b)
  return a.kind == b.kind and (a.kind ~= "spell" or (a.spell == b.spell and a.rank == b.rank))
end

function NUF:ApplyBindings(frame)
  if InCombatLockdown() then
    self:AfterCombat("bindings", function() self:ApplyAllBindings() end)
    return
  end
  for key in pairs(written[frame] or {}) do frame:SetAttribute(key, nil) end
  written[frame] = {}
  -- (the virtual button of a keyed Game Menu click)
  set(frame, "*type-nufmenu", "click")
  set(frame, "*clickbutton-nufmenu", self:GameMenuButton())
  for key, b in pairs(self.charDB.binds) do
    local mod, n = key:match("^(.*)|(%d+)$")
    n = tonumber(n)
    local prefix = mod ~= "" and (mod .. "-") or ""
    local help, harm = b.help or action("none"), b.harm or action("none")
    -- Target and Menu work on anyone: with nothing set for enemies, the friendly side's applies there too
    if harm.kind == "none" and (help.kind == "target" or help.kind == "menu" or help.kind == "quick") then harm = help end
    -- the friendly action on the button itself (also for you and neutral units); on a unit you can
    -- attack, the game's secure template swaps the button for its "harmbutton" (looked up again
    -- under the new name), so the same click does the enemy action there, also in combat
    local withKey = mod ~= ""
    local keyPart = prefix .. MOUSE_NAMES[n]
    applyAction(frame, prefix .. "type" .. n, prefix .. "spell" .. n, prefix .. "macrotext" .. n, help, withKey,
      "help", keyPart)
    if not same(help, harm) then
      local x = "nufharm" .. mod:gsub("%-", "") .. n
      set(frame, prefix .. "harmbutton" .. n, x)
      applyAction(frame, "*type-" .. x, "*spell-" .. x, "*macrotext-" .. x, harm, withKey, "harm", keyPart)
    elseif harm.kind == "quick" or (harm.kind == "menu" and withKey) then
      set(frame, (harm.kind == "quick" and "nufquick-" or "nufgame-") .. "harm-" .. keyPart, true)
    end
  end
end

function NUF:ApplyAllBindings()
  self:ResetRangeSpell()
  self:ResetRanks() -- (the spellbook may have changed: read once more, then shared by every frame)
  if InCombatLockdown() then
    self:AfterCombat("bindings", function() self:ApplyAllBindings() end)
    return
  end
  for _, f in pairs(self.frames or {}) do self:ApplyBindings(f) end
  for _, f in ipairs(self.groupButtons or {}) do self:ApplyBindings(f) end
end

-- the spell used to check range: of the spells bound for friends / enemies, the one reaching
-- furthest (Healing Wave 40 m beats Cure Disease 30 m); remembered until the bindings change
local rangeCache = {}
function NUF:RangeSpell(help)
  local key = help and "help" or "harm"
  if rangeCache[key] ~= nil then return rangeCache[key] or nil end
  local best, bestRange
  for _, mod in ipairs(self.MODS) do
    for n = 1, 5 do
      local a = self:GetAction(mod, n, key)
      if a.kind == "spell" and a.spell and a.spell ~= "" then
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(a.spell)
        local range = type(info) == "table" and info.maxRange or 0
        if NUF.issecret(range) or type(range) ~= "number" then range = 0 end
        if not best or range > bestRange then best, bestRange = a.spell, range end
      end
    end
  end
  rangeCache[key] = best or false
  return best
end

-- the attacks you know that reach no further than that spell. Throw, Auto Shot and the like also say
-- "not in range" when you stand too close, so a "no" from the range spell is checked against these
function NUF:CloseSpells()
  if rangeCache.close then return rangeCache.close end
  local list = {}
  rangeCache.close = list
  local SB, harmful = C_SpellBook, C_Spell and C_Spell.IsSpellHarmful
  local far = self:RangeSpell(false)
  local farInfo = far and C_Spell.GetSpellInfo(far)
  local limit = type(farInfo) == "table" and farInfo.maxRange
  if not (harmful and SB and SB.GetNumSpellBookSkillLines) or NUF.issecret(limit) or type(limit) ~= "number" then return list end
  local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  for i = 1, SB.GetNumSpellBookSkillLines() do
    local line = SB.GetSpellBookSkillLineInfo(i)
    if line and not line.shouldHide then
      for idx = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
        local item = SB.GetSpellBookItemInfo(idx, bank)
        local id = item and not item.isPassive and item.spellID
        local info = id and NUF.yes(harmful(id)) and C_Spell.GetSpellInfo(id)
        local range = type(info) == "table" and info.maxRange
        if not NUF.issecret(range) and type(range) == "number" and range <= limit then list[#list + 1] = id end
      end
    end
  end
  return list
end

function NUF:AnyCloseSpellInRange(unit)
  for _, id in ipairs(self:CloseSpells()) do
    if NUF.yes(C_Spell.IsSpellInRange(id, unit)) then return true end
  end
  return false
end

function NUF:ResetRangeSpell() wipe(rangeCache) end

-- spell ranks change when you learn one: the highest-rank names are looked up again
local learn = CreateFrame("Frame")
for _, e in ipairs({ "LEARNED_SPELL_IN_TAB", "LEARNED_SPELL_IN_SKILL_LINE", "SPELLS_CHANGED" }) do
  pcall(learn.RegisterEvent, learn, e) -- (not every client has all of them)
end
learn:SetScript("OnEvent", function()
  if NUF.frames then NUF:ApplyAllBindings() end
end)

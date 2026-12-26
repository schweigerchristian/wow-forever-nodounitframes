-- Click casting: mouse button + modifiers -> spell (with rank), target or menu, separately for
-- friendly and hostile units. Written into the secure frames' attributes, only out of combat.
local _, NUF = ...

NUF.BUTTONS = { { 1, "Left" }, { 2, "Right" }, { 3, "Middle" }, { 4, "Button 4" }, { 5, "Button 5" } }
NUF.MODS = { "", "shift", "ctrl", "alt", "ctrl-shift", "alt-shift", "alt-ctrl" }
NUF.MOD_NAMES = { [""] = "—", shift = "Shift", ctrl = "Ctrl", alt = "Alt",
  ["ctrl-shift"] = "Ctrl+Shift", ["alt-shift"] = "Alt+Shift", ["alt-ctrl"] = "Alt+Ctrl" }
NUF.KINDS = { "spell", "target", "menu", "none" }
NUF.KIND_NAMES = { spell = "Spell", target = "Target", menu = "Menu", none = "—" }
local TYPE = { spell = "spell", target = "target", menu = "togglemenu" }

-- spell names in the player's language, from their ids
local function spellName(id)
  local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id)
  if type(info) == "table" then return info.name end
  return GetSpellInfo and (GetSpellInfo(id)) or nil
end
NUF.SpellName = spellName

-- every rank of a spell in your spellbook: { {rank=1, id=...}, ... }
function NUF:Ranks(name)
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

function NUF:DefaultBindings()
  local list = {
    { mod = "", button = 1, help = action("target"), harm = action("target") },
    { mod = "", button = 2, help = action("menu"), harm = action("menu") },
  }
  local _, class = UnitClass("player")
  for _, d in ipairs(CLASS_DEFAULTS[class] or {}) do
    local help = d[3] and spellName(d[3][1])
    local harm = d[4] and spellName(d[4][1])
    if help or harm then
      list[#list + 1] = {
        mod = d[1], button = d[2],
        help = help and action("spell", help) or action("none"),
        harm = harm and action("spell", harm) or action("none"),
      }
    end
  end
  return list
end

function NUF:SetupBindings()
  if not self.db.bindings then self.db.bindings = self:DefaultBindings() end
end

-- the attribute keys we wrote per frame, so a new set can clear the old one
local written = setmetatable({}, { __mode = "k" })

local function set(frame, key, value)
  frame:SetAttribute(key, value)
  local w = written[frame]
  if not w then w = {} written[frame] = w end
  w[key] = true
end

local function applyAction(frame, typeKey, spellKey, act)
  if not act or act.kind == "none" then
    set(frame, typeKey, "")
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
  for i, b in ipairs(self.db.bindings) do
    local prefix = b.mod ~= "" and (b.mod .. "-") or ""
    local n = b.button
    local help, harm = b.help or action("none"), b.harm or action("none")
    if same(help, harm) then
      applyAction(frame, prefix .. "type" .. n, prefix .. "spell" .. n, help)
    else
      -- friendly and hostile differ: the button is renamed by the unit's reaction, then looked up again
      local h, x = "nufhelp" .. i, "nufharm" .. i
      set(frame, prefix .. "helpbutton" .. n, h)
      set(frame, prefix .. "harmbutton" .. n, x)
      applyAction(frame, "*type-" .. h, "*spell-" .. h, help)
      applyAction(frame, "*type-" .. x, "*spell-" .. x, harm)
      -- neither friend nor foe (a neutral critter): the friendly action
      applyAction(frame, prefix .. "type" .. n, prefix .. "spell" .. n, help)
    end
  end
end

function NUF:ApplyAllBindings()
  if InCombatLockdown() then
    self:AfterCombat("bindings", function() self:ApplyAllBindings() end)
    return
  end
  for _, f in pairs(self.frames or {}) do self:ApplyBindings(f) end
end

-- the spell used to check range: your first friendly / hostile spell from the bindings
function NUF:RangeSpell(help)
  for _, b in ipairs(self.db.bindings or {}) do
    local a = help and b.help or b.harm
    if a and a.kind == "spell" and a.spell and a.spell ~= "" then return a.spell end
  end
end

-- spell ranks change when you learn one: the highest-rank names are looked up again
local learn = CreateFrame("Frame")
for _, e in ipairs({ "LEARNED_SPELL_IN_TAB", "LEARNED_SPELL_IN_SKILL_LINE", "SPELLS_CHANGED" }) do
  pcall(learn.RegisterEvent, learn, e) -- (not every client has all of them)
end
learn:SetScript("OnEvent", function()
  if NUF.frames then NUF:ApplyAllBindings() end
end)

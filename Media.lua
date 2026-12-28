-- Media: rounded surfaces and bars, fonts.
-- WoW has no border radius: a surface is a white rounded-rectangle texture cut into nine pieces
-- (slice margins = the radius, so the corners keep their size however wide the frame is), tinted.
-- Bars get the same shape as a mask, so their fill and the incoming heal are cut at the ends too.
local _, NUF = ...

local MEDIA = NUF.path .. "Media\\"
NUF.FONT_NAME = NUF.path .. "Fonts\\SchibstedGrotesk-SemiBold.ttf"
NUF.FONT_MONO = NUF.path .. "Fonts\\JetBrainsMono-Medium.ttf"
NUF.WHITE = "Interface\\Buttons\\WHITE8X8"
NUF.MEDIA = MEDIA

local MAX_R = 16
function NUF:RoundTexture(r)
  r = math.floor((r or 0) + 0.5)
  if r <= 0 then return self.WHITE, 0 end
  if r > MAX_R then r = MAX_R end
  return MEDIA .. "Round" .. r, r
end

local SLICE = Enum and Enum.UITextureSliceMode and Enum.UITextureSliceMode.Stretched

-- a texture as a rounded rectangle with radius r
function NUF:ShapeTexture(tex, r)
  local file, rr = self:RoundTexture(r)
  tex:SetTexture(file)
  if tex.SetTextureSliceMargins then
    tex:SetTextureSliceMargins(rr, rr, rr, rr)
    if SLICE and tex.SetTextureSliceMode then tex:SetTextureSliceMode(SLICE) end
  end
end

-- a mask in the same shape; remembers whether the game can slice masks (else bars stay square)
function NUF:ShapeMask(mask, r)
  local file, rr = self:RoundTexture(r)
  if rr > 0 and not mask.SetTextureSliceMargins then
    self.maskSlice = false
    file, rr = self.WHITE, 0
  end
  mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
  if mask.SetTextureSliceMargins then
    local ok = pcall(mask.SetTextureSliceMargins, mask, rr, rr, rr, rr)
    if SLICE and mask.SetTextureSliceMode then pcall(mask.SetTextureSliceMode, mask, SLICE) end
    if rr > 0 then self.maskSlice = ok end
  end
end

-- an outline of width w (1 or 2) around a rounded rectangle with radius r, sliced like the shapes
function NUF:ShapeRing(tex, r, w)
  r = math.max(0, math.min(MAX_R, math.floor((r or 0) + 0.5)))
  w = (w or 1) >= 2 and 2 or 1
  tex:SetTexture(MEDIA .. "Ring" .. r .. "_" .. w)
  if tex.SetTextureSliceMargins then
    local m = math.max(r, w)
    tex:SetTextureSliceMargins(m, m, m, m)
    if SLICE and tex.SetTextureSliceMode then tex:SetTextureSliceMode(SLICE) end
  end
end

-- a rounded box: an outline (a real border, empty inside) and the surface inside it
function NUF:CreateBox(parent, layer)
  local box = {}
  box.border = parent:CreateTexture(nil, layer or "BACKGROUND", nil, -8)
  box.border:SetAllPoints(parent)
  box.fill = parent:CreateTexture(nil, layer or "BACKGROUND", nil, -7)
  box.fill:SetPoint("TOPLEFT", 1, -1)
  box.fill:SetPoint("BOTTOMRIGHT", -1, 1)
  return box
end

-- alpha: one number for both, or fill alpha with borderAlpha separately
function NUF:StyleBox(box, r, fr, fg, fb, br, bg, bb, alpha, borderWidth, borderAlpha)
  local w = borderWidth or 1
  self:ShapeRing(box.border, r, w)
  self:ShapeTexture(box.fill, math.max(0, r - w))
  box.fill:ClearAllPoints()
  box.fill:SetPoint("TOPLEFT", w, -w)
  box.fill:SetPoint("BOTTOMRIGHT", -w, w)
  box.border:SetVertexColor(br, bg, bb, borderAlpha or alpha or 1)
  box.fill:SetVertexColor(fr, fg, fb, alpha or 1)
end

-- a status bar on a rounded track, with an incoming-heal bar right after its fill.
-- All three are cut by one mask in the bar's shape.
function NUF:CreateBar(parent, withIncoming)
  local bar = CreateFrame("StatusBar", nil, parent)
  bar:SetStatusBarTexture(self.WHITE)
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(1)
  bar.track = bar:CreateTexture(nil, "BACKGROUND")
  bar.track:SetAllPoints()
  bar.track:SetTexture(self.WHITE)
  bar.mask = bar:CreateMaskTexture()
  bar.mask:SetAllPoints()
  bar.track:AddMaskTexture(bar.mask)
  bar:GetStatusBarTexture():AddMaskTexture(bar.mask)
  if withIncoming then
    local inc = CreateFrame("StatusBar", nil, bar)
    inc:SetStatusBarTexture(self.WHITE)
    inc:SetPoint("TOPLEFT", bar:GetStatusBarTexture(), "TOPRIGHT")
    inc:SetPoint("BOTTOMLEFT", bar:GetStatusBarTexture(), "BOTTOMRIGHT")
    inc:SetMinMaxValues(0, 1)
    inc:SetValue(0)
    inc:SetFrameLevel(bar:GetFrameLevel())
    inc:GetStatusBarTexture():AddMaskTexture(bar.mask)
    bar.incoming = inc
  end
  return bar
end

function NUF:SizeBar(bar, w, h, r)
  bar:SetHeight(h)
  if w then bar:SetWidth(w) end
  if bar.incoming then bar.incoming:SetWidth(w or bar:GetWidth()) end
  self:ShapeMask(bar.mask, math.min(r, math.floor(h / 2)))
end

-- every text gets the font, its outline and its shadow from the settings (Look: Text).
-- noShadow: dark text on light bars, where a dark shadow would only smear it
function NUF:SetFont(fs, mono, size, flags, noShadow)
  local db = self.db
  fs.nufMono, fs.nufSize, fs.nufFlags = mono, size, flags
  local file = db.ownFonts and (mono and self.FONT_MONO or self.FONT_NAME) or STANDARD_TEXT_FONT
  flags = flags or (db.textOutline and "OUTLINE" or "")
  -- names (players, spells): a font family - our font for Latin letters, and for Cyrillic, Korean
  -- or Chinese letters fonts that have them (our fonts are Latin only). Only a font object can do
  -- that, and a text that was ever given a font file directly keeps it, so names never get one
  local family = fs.nufName and self:NameFamily(file, size, flags)
  if family then
    fs:SetFontObject(family)
  elseif not fs:SetFont(fs.nufForeign and "Fonts\\ARIALN.TTF" or file, size, flags) then
    fs:SetFont(STANDARD_TEXT_FONT, size, flags)
  end
  fs.nufNoShadow = noShadow
  self:ApplyShadow(fs)
end

-- font families for names, one per font, size and outline (made once each)
local families = {}
local OTHER_LETTERS = {
  { "russian", "Fonts\\ARIALN.TTF" }, { "korean", "Fonts\\2002.TTF" },
  { "simplifiedchinese", "Fonts\\ARKai_T.ttf" }, { "traditionalchinese", "Fonts\\bLEI00D.ttf" },
}
local familyCount = 0
function NUF:NameFamily(file, size, flags)
  if not CreateFontFamily then return nil end
  local key = file .. "|" .. size .. "|" .. (flags or "")
  if families[key] == nil then
    local members = { { alphabet = "roman", file = file, height = size, flags = flags or "" } }
    for _, m in ipairs(OTHER_LETTERS) do
      members[#members + 1] = { alphabet = m[1], file = m[2], height = size, flags = flags or "" }
    end
    familyCount = familyCount + 1
    local ok, family = pcall(CreateFontFamily, "NodoUnitFramesNames" .. familyCount, members)
    families[key] = ok and family or false
  end
  return families[key] or nil
end

-- a text that shows names: gets its font as a family (see SetFont)
function NUF:NameFont(fs) fs.nufName = true end

function NUF:ApplyShadow(fs)
  local db = self.db
  if not fs.SetShadowOffset then return end
  if db.textShadow and not fs.nufNoShadow then
    local d = db.shadowDistance or 1
    fs:SetShadowOffset(d, -d)
    local r, g, b = self:Color("shadow")
    fs:SetShadowColor(r, g, b, db.shadowAlpha or 0.8)
  else
    fs:SetShadowOffset(0, 0)
    fs:SetShadowColor(0, 0, 0, 0)
  end
end

-- a name or spell into a text: with letters beyond Latin (Cyrillic, Greek, Asian scripts: UTF-8 lead
-- bytes from 0xCE on) the text switches to the game's font, which has them; back for Latin names
function NUF:SetNameText(fs, text)
  if not fs.nufName then
    -- (a text not made as a name text: the game's font for letters beyond Latin)
    local foreign = type(text) == "string" and not self.issecret(text) and text:find("[\206-\255]") ~= nil
    if foreign ~= (fs.nufForeign or false) and fs.nufSize then
      fs.nufForeign = foreign
      self:SetFont(fs, fs.nufMono, fs.nufSize, fs.nufFlags, fs.nufNoShadow)
    end
  end
  fs:SetText(text)
end

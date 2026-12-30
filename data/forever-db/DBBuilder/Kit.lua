-- DB-Builder's drawing kit: flat dark boxes with slightly rounded corners, copper and gold. With Questicus installed its colours and
-- font are used, so both look the same.
local ADDON, B = ...
_G.DBBuilder = B
B.ADDON, B.MEDIA = ADDON, "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local K = {}
B.K = K

function B.Secret(v) return issecretvalue and issecretvalue(v) or false end
function B.Clean(v) if v == nil or B.Secret(v) then return nil end return v end
function B.Print(msg) local f = DEFAULT_CHAT_FRAME if f then f:AddMessage("|cffe0a87fDB-Builder|r: " .. tostring(msg)) end end
function B.Now() return GetServerTime and GetServerTime() or time() end
function B.After(s, fn) if C_Timer and C_Timer.After then C_Timer.After(s, fn) end end

local function hex(h) return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 } end
local OWN = { bg = hex("131210"), bg2 = hex("1d1e20"), line = hex("3a3632"), accent = hex("e0a87f"), gold = hex("f0c060"), text = hex("ffffff"),
  dim = hex("a6a6a6"), good = hex("40ff59"), head1 = hex("0c0b0a"), sel = hex("2a2622"), track = hex("33312e"), button = hex("26272a"), dark = hex("131210"), map = hex("2b241b") }
function K.c(k)
  if type(k) == "table" then return k end
  local Q = rawget(_G, "Questicus")
  local t = type(Q) == "table" and type(Q.T) == "table" and type(Q.T.c) == "table" and Q.T.c[k]
  return type(t) == "table" and t[3] and t or OWN[k] or OWN.text
end
function K.Font()
  local Q = rawget(_G, "Questicus")
  local f = type(Q) == "table" and type(Q.T) == "table" and Q.T.FONT
  return type(f) == "string" and f ~= "" and f or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
end

-- a filled box with an edge. f.box:Set(fill, edge) changes its colours
local function piece(f, file, layer, sub)
  local t = f:CreateTexture(nil, layer, nil, sub)
  t:SetAllPoints()
  if t.SetTextureSliceMargins then
    t:SetTexture(B.MEDIA .. file)
    t:SetTextureSliceMargins(8, 8, 8, 8)
    if t.SetTextureSliceMode then t:SetTextureSliceMode(0) end
    return t
  end
  t:SetTexture(WHITE)
  if file == "edge" then t:Hide() end
  return t
end
function K.Box(f, fill, edge, alpha)
  local b = { a = piece(f, "fill", "BACKGROUND", 0), e = piece(f, "edge", "BORDER", 1) }
  function b:Set(fl, ed, al)
    local c = K.c(fl or "bg2")
    self.a:SetVertexColor(c[1], c[2], c[3], fl and (al or 1) or 0)
    c = K.c(ed or "line")
    self.e:SetVertexColor(c[1], c[2], c[3], ed and 1 or 0)
  end
  b:Set(fill, edge, alpha)
  f.box = b
  return b
end
function K.Text(parent, size, color, bold)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(K.Font(), size or 13, "")
  fs:SetJustifyH("LEFT")
  if bold then fs:SetShadowOffset(1, -1); fs:SetShadowColor(0, 0, 0, 0.8) end
  local c = K.c(color or "text")
  fs:SetTextColor(c[1], c[2], c[3])
  function fs:Color(k) local x = K.c(k); self:SetTextColor(x[1], x[2], x[3]) end
  return fs
end
function K.Icon(parent, name, size, color)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetSize(size or 18, size or 18)
  function t:Set(n, k) self:SetTexture(B.MEDIA .. "i_" .. n); local c = K.c(k or "accent"); self:SetVertexColor(c[1], c[2], c[3]) end
  if name then t:Set(name, color) end
  return t
end
function K.Button(parent, text, w, h, fn, main)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w or 120, h or 30)
  K.Box(b, main and "accent" or "button", main and "accent" or "line")
  b.label = K.Text(b, 13, main and "dark" or "text")
  b.label:SetPoint("LEFT", 8, 0); b.label:SetPoint("RIGHT", -8, 0); b.label:SetJustifyH("CENTER"); b.label:SetWordWrap(false)
  function b:Text(t) self.label:SetText(t) end
  function b:Main(on) main = on; self.box:Set(on and "accent" or "button", on and "accent" or "line"); self.label:Color(on and "dark" or "text") end
  b:SetScript("OnEnter", function(self) if self:IsEnabled() then self.box:Set(main and "gold" or "sel", main and "gold" or "accent") end end)
  b:SetScript("OnLeave", function(self) self:Main(main) end)
  b:SetScript("OnClick", function(self, btn) if fn then fn(self, btn) end end)
  b:Text(text or "")
  return b
end
function K.Bar(parent, w)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w or 100, 5)
  local a, b = f:CreateTexture(nil, "BACKGROUND"), f:CreateTexture(nil, "ARTWORK")
  a:SetAllPoints(); a:SetTexture(WHITE); local c = K.c("track"); a:SetVertexColor(c[1], c[2], c[3])
  b:SetPoint("TOPLEFT"); b:SetPoint("BOTTOMLEFT"); b:SetTexture(WHITE)
  function f:Set(p, k)
    p = math.max(0, math.min(1, p or 0))
    local x = K.c(k or "accent"); b:SetVertexColor(x[1], x[2], x[3])
    b:SetShown(p > 0); b:SetWidth(math.max(1, (self:GetWidth() or w or 100) * p))
  end
  return f
end
function K.Check(parent, text, get, set)
  local b = CreateFrame("CheckButton", nil, parent)
  b:SetSize(24, 24)
  local bx = CreateFrame("Frame", nil, b); bx:SetSize(18, 18); bx:SetPoint("LEFT")
  K.Box(bx, "button", "line")
  local tick = K.Icon(bx, "tick", 14, "dark"); tick:SetPoint("CENTER")
  b.label = K.Text(b, 13, "text"); b.label:SetPoint("LEFT", bx, "RIGHT", 10, 0); b.label:SetText(text)
  function b:Paint() local on = get() and true or false; self:SetChecked(on); bx.box:Set(on and "accent" or "button", on and "accent" or "line"); tick:SetShown(on) end
  b:SetHitRectInsets(0, -200, 0, 0)
  b:SetScript("OnClick", function(self) set(not get()); self:Paint() end)
  b:Paint()
  return b
end
-- a list that scrolls: L:Fill(rows, paint), each row a button of height h
function K.List(parent, w, h, rowH, gap, make)
  local s = CreateFrame("ScrollFrame", nil, parent)
  s:SetSize(w, h)
  local body = CreateFrame("Frame", nil, s)
  body:SetSize(w - 10, 1)
  s:SetScrollChild(body)
  s.pool = {}
  local bar = s:CreateTexture(nil, "OVERLAY"); bar:SetTexture(WHITE); bar:SetWidth(4)
  local c = K.c("line"); bar:SetVertexColor(c[1], c[2], c[3])
  local full, first = 0, 0
  local paint, rows
  -- (thousands of rows: only the ones in sight have a frame)
  local function draw()
    local step, off = rowH + gap, s:GetVerticalScroll() or 0
    first = math.floor(off / step)
    local n = math.min(#rows - first, math.ceil(h / step) + 1)
    for i = 1, math.max(n, #s.pool) do
      local r = s.pool[i]
      if i <= n then
        if not r then r = make(body); r:SetSize(w - 10, rowH); s.pool[i] = r end
        r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(first + i - 1) * step)
        r.o = rows[first + i]
        paint(r, r.o)
        r:Show()
      elseif r then r:Hide() end
    end
    local most = math.max(0, full - h)
    bar:SetShown(most > 0)
    if most > 0 then
      local len = math.max(24, h * h / full)
      bar:SetHeight(len); bar:ClearAllPoints(); bar:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, -(h - len) * off / most)
    end
  end
  function s:Fill(list, fn, keep)
    rows, paint = list, fn
    full = #list * (rowH + gap)
    body:SetHeight(math.max(1, full))
    self:SetVerticalScroll(keep and math.min(self:GetVerticalScroll() or 0, math.max(0, full - h)) or 0)
    draw()
  end
  s:EnableMouseWheel(true)
  s:SetScript("OnMouseWheel", function(self, d)
    if not rows then return end
    self:SetVerticalScroll(math.max(0, math.min(math.max(0, full - h), (self:GetVerticalScroll() or 0) - d * (rowH + gap) * 2)))
    draw()
  end)
  return s
end
function K.Tip(owner, title, ...)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:AddLine(title, 0.94, 0.75, 0.38)
  for _, l in ipairs({ ... }) do GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
  GameTooltip:Show()
end

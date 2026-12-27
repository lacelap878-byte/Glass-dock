-- GlassDock: hover magnify, scrolling, launch bounce, auto-hide, status and music
local N = 40
local n, vn, hover, focus, running = 0, 0, 0, 1, false
local size, bounce, shown = {}, {}, {}
local off, hideWait, atEdge = 0, 0, false
local sc, st = 0, 0            -- scroll position, scroll target
local music, mw = 0, 0         -- 0 none, 1 paused, 2 playing; current width of the music part
local MUSIC = 204
local open, heard = '', 0
local S, M, G, P, B, W, H, auto, T, MAX, COLS, LIMIT
local K = 1                    -- screen scaling; everything here is in unscaled units until it is drawn
local ZN = {{'Add', 34, 110}, {'More', 34, 106}, {'Grid', 48, 101}, {'Tray', 34, 108}, {'Vol', 44, 102}, {'Blue', 38, 107}, {'Wifi', 44, 103}, {'Bat', 80, 104}, {'Time', 60, 105}, {'Desk', 32, 109}}
local wide = false             -- opened out to show every app
local ex, ev, px, py = {[0] = 0}, {[0] = 0}, {}, {}   -- spring position and speed (0 = the glass itself)
local blue = 1                 -- 0 off, 1 on, 2 something connected
local mid, seen = {}, ''
local under, wait = 0, 0   -- zone under the pointer, ticks until the next glide

local function num(k) return tonumber(SKIN:GetVariable(k)) or 0 end
local function bang(...) SKIN:Bang(...) end
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function f2(v) return string.format('%.2f', v) end
local function set(m, k, v) bang('!SetOption', m, k, f2(v * K)) end
local function var(k, v) bang('!SetVariable', k, f2(v * K)) end
local function val(m) return SKIN:GetMeasure(m):GetValue() end
local function str(m) return SKIN:GetMeasure(m):GetStringValue() end
local function show(m, on)
  if shown[m] ~= on then shown[m] = on; bang(on and '!ShowMeter' or '!HideMeter', m) end
end

local live, wasDark = false, nil   -- glass is being kept up to date; last ink choice
local style = 3                -- 1 clear, 2 frosted light, 3 frosted dark, 4 liquid
local function ink(dark)
  bang('!SetVariable', 'Ink', dark and '28,30,38,235' or '255,255,255,240')
  bang('!SetOption', 'Sep', 'SolidColor', dark and '28,30,38,70' or '255,255,255,80')
end

-- tell AppSuite.ahk where the glass is; it keeps the picture behind it up to date until told to stop (21858)
local function picture(msg)
  if style < 2 or n == 0 then return end
  local cell, w, h = S + G, 0, S + 2 * P
  if wide then
    local C = math.min(n, COLS)
    w = C * cell - G + 2 * P + T; h = h + (math.ceil(n / C) - 1) * cell
  else w = vn * cell - G + 2 * P + (music > 0 and MUSIC or 0) + T end
  live = true
  local r = function(v) return math.floor(v * K + 0.5) end
  bang('!CommandMeasure', 'mMsg', string.format('SendMessage %d %d %d', msg, r((W - w) / 2) + r(H - B - h) * 65536, r(w) + r(h) * 65536))
end

function Initialize()
  K = math.max(1, num('K'))
  S, M, G, P, B = num('Icon'), num('IconMax'), num('Gap'), num('Pad'), num('Margin')
  W, H, T, MAX, auto = num('WinW'), num('WinH'), num('Status'), num('MaxShown'), num('AutoHide') == 1
  -- fit smaller screens: show fewer apps at once rather than running off the edge
  local screen = num('WORKAREAWIDTH') / K
  if screen < 600 then screen = 1536 end
  LIMIT = math.min(screen, W) - 10
  MAX = clamp(math.floor((screen - 60 - 2 * P - T - MUSIC) / (S + G)), 3, MAX)
  COLS = clamp(math.floor((math.min(screen, W) - 14 - 2 * P - T) / (S + G)), 3, 15)
  style = num('Glass')
  ink(style < 3)
  for i = 1, N do size[i] = S; bounce[i] = 0; ex[i] = 0; ev[i] = 0 end
end

local function target(i)
  if hover == 0 or hover > 100 then return S end
  local d = math.abs(i - hover)
  if wide then return d == 0 and S + (M - S) * 0.45 or S end
  return S + (M - S) * ((d == 0 and 1) or (d == 1 and 0.5) or (d == 2 and 0.15) or 0)
end
local function hideTarget()
  return (auto and hover == 0 and hideWait <= 0 and not wide and ex[0] < 0.1) and S + 2 * P + B + 8 or 0
end

local function tip(h)
  if h == 101 then return 'All apps  (right-click for tools)' end
  if h == 102 then local v = val('mVol'); return v < 0 and 'Muted' or 'Volume ' .. math.floor(v) .. '%  (scroll to change)' end
  if h == 103 then
    if val('mNet') ~= 1 then return 'No internet' end
    local s = str('mSSID')
    return (s ~= '' and s ~= '0' and s ~= '-1') and s or 'Connected'
  end
  if h == 104 then return math.floor(val('mBat')) .. '%' .. (val('mAC') == 1 and ', plugged in' or ' on battery') end
  if h == 105 then return str('mDate') end
  if h == 106 then return wide and 'Show fewer' or 'Show all ' .. n .. ' apps' end
  if h == 110 then return 'Add or remove apps' end
  if h == 108 then return 'Running in the background  (right-click for scripts and USB)' end
  if h == 109 then return 'Desktop  (hover to peek, click to show)' end
  if h == 107 then return '#Blue#' end
  if h == 201 then return '#Song#' end
  return h == 202 and 'Previous' or h == 203 and (music == 2 and 'Pause' or 'Play') or 'Next'
end

local function label(x, y, text)
  var('LabelX', x); var('LabelY', y)
  bang('!SetOption', 'Label', 'Text', text)
  show('Label', true); show('LabelBox', true)
end

local function draw()
  if n == 0 then return end
  local c, v, x, cell = {}, {}, 0, S + G
  for i = 1, n do
    local p = i - sc
    v[i] = clamp(p, 0, 1) * clamp(vn + 1 - p, 0, 1)
    local w = (size[i] + G) * v[i]
    c[i] = x + w / 2; x = x + w
  end
  local total = x
  local f = clamp(focus, math.min(n, sc + 1), math.min(n, sc + vn))
  local lo = math.floor(f); local hi = math.min(n, lo + 1)
  local at = c[lo] + (c[hi] - c[lo]) * (f - lo)
  local x0 = (W - vn * cell - mw - T) / 2
  local shift = x0 + (f - sc - 0.5) * cell - at
  local base = H - B - P + off
  -- opened out: every app at once, in rows of up to 15, first app top left
  local function mix(a, b, t) return a + (b - a) * t end
  local E, C = ex[0], math.min(n, COLS)
  local R = math.ceil(n / C)
  local rise, wx = (R - 1) * cell, (W - C * cell - T) / 2
  local left, right = mix(shift, wx, E), mix(shift + total, wx + C * cell, E)
  local gw = right - left - G + 2 * P + mw + T
  local over = math.max(0, gw - LIMIT) / 2   -- the bounce must not run off the screen
  var('DockX', left - P + G / 2 + over); var('DockY', base - S - P - E * rise)
  var('DockW', gw - 2 * over); var('DockH', S + 2 * P + E * rise)
  for i = 1, n do
    local e = ex[i]
    local seenBy = mix(v[i], 1, clamp(e, 0, 1))
    local on = seenBy > 0.02
    show('App' .. i, on); show('Zone' .. i, wide or v[i] > 0.5)
    show('Dot' .. i, seenBy > 0.9 and open:sub(i, i) == '1')
    if on then
      local s = size[i] * seenBy
      local lift = bounce[i] > 0 and math.abs(math.sin(bounce[i] * math.pi)) * 20 or 0
      local a, z = 'App' .. i, 'Zone' .. i
      local col, row = (i - 1) % C, math.floor((i - 1) / C)
      local rowY = base - (R - 1 - row) * cell
      local x, y = mix(shift + c[i], wx + (col + 0.5) * cell, e), mix(base, rowY, e)
      px[i], py[i] = x, y
      set(a, 'X', x - s / 2); set(a, 'Y', y - s - lift - (S - S * seenBy) / 2)
      set(a, 'W', s); set(a, 'H', s); bang('!SetOption', a, 'ImageAlpha', math.floor(255 * seenBy))
      set('Dot' .. i, 'X', x - 3); set('Dot' .. i, 'Y', y + 3)
      if wide then
        set(z, 'X', wx + col * cell); set(z, 'W', cell); set(z, 'Y', rowY - S - G / 2); set(z, 'H', cell)
      else
        set(z, 'X', x0 + (i - sc - 1) * cell); set(z, 'W', cell); set(z, 'Y', base - size[i]); set(z, 'H', size[i] + P)
      end
    end
  end
  local my, sx = base - S / 2 - E * rise / 2, right
  local flat = not wide and E < 0.05
  show('MoreL', flat and sc > 0.05); show('MoreR', flat and sc < n - vn - 0.05)
  set('MoreL', 'X', shift + 1); set('MoreL', 'Y', my); set('MoreR', 'X', sx - 1); set('MoreR', 'Y', my)
  set('Sep', 'X', sx + 5); set('Sep', 'Y', my - 20)
  local mus = mw > MUSIC - 12
  for _, m in ipairs({'TSong', 'TArtist', 'TPrev', 'TPlay', 'TNext', 'ZSong', 'ZPrev', 'ZPlay', 'ZNext'}) do show(m, mus) end
  if mus then
    local q = sx + 14
    set('TSong', 'X', q); set('TSong', 'Y', my - 9); set('TArtist', 'X', q); set('TArtist', 'Y', my + 9)
    set('TPrev', 'X', q + 128); set('TPlay', 'X', q + 154); set('TNext', 'X', q + 180)
    for _, m in ipairs({'TPrev', 'TPlay', 'TNext'}) do set(m, 'Y', my) end
    for m, r in pairs({ZSong = {0, 114}, ZPrev = {114, 26}, ZPlay = {140, 28}, ZNext = {168, 28}}) do
      set(m, 'X', q + r[1]); set(m, 'W', r[2]); set(m, 'Y', base - S); set(m, 'H', S + P)
    end
    mid[201], mid[202], mid[203], mid[204] = q + 57, q + 128, q + 154, q + 180
  end
  sx = sx + mw + 10
  for i, z in ipairs(ZN) do
    local m = 'Z' .. z[1]
    set(m, 'X', sx); set(m, 'W', z[2]); set(m, 'Y', my - S / 2); set(m, 'H', S + P)
    mid[z[3]] = sx + z[2] / 2; sx = sx + z[2]
  end
  set('TGrid', 'X', mid[101]); set('TVol', 'X', mid[102]); set('TWifi', 'X', mid[103])
  set('TAdd', 'X', mid[110]); set('TMore', 'X', mid[106]); set('TTray', 'X', mid[108]); set('TDesk', 'X', mid[109]); set('TBlue', 'X', mid[107])
  set('TBat', 'X', mid[104] - 20); set('TPct', 'X', mid[104] + 18); set('TTime', 'X', mid[105])
  for _, m in ipairs({'TAdd', 'TMore', 'TTray', 'TDesk', 'TBlue', 'TGrid', 'TVol', 'TWifi', 'TBat', 'TPct', 'TTime'}) do set(m, 'Y', my) end
  if hover > 100 and mid[hover] then label(mid[hover], my - S / 2 - 32, tip(hover))
  elseif hover > 0 and hover <= n then label(px[hover] or 0, (py[hover] or 0) - size[hover] - 26, str('mName' .. hover))
  else show('Label', false); show('LabelBox', false) end
  bang('!UpdateMeter', '*'); bang('!Redraw')
end

local function status()
  local net, q, b, ac, vol = val('mNet'), val('mWifi'), math.floor(val('mBat')), val('mAC') == 1, val('mVol')
  local w = 'E701'
  if net ~= 1 then w = 'EB5E'
  elseif q > 0 and q < 25 then w = 'E872' elseif q > 0 and q < 50 then w = 'E873' elseif q > 0 and q < 75 then w = 'E874' end
  local k = clamp(math.floor(b / 10 + 0.5), 0, 10)
  local g
  if ac then g = k == 10 and 'EA93' or k == 9 and 'E83E' or string.format('%X', 0xE85A + k)
  else g = k == 10 and 'E83F' or string.format('%X', 0xE850 + k) end
  local a = vol < 0 and 'E74F' or vol < 1 and 'E992' or vol < 34 and 'E993' or vol < 67 and 'E994' or 'E995'
  local now = table.concat({w, g, b, a, vol, str('mTime'), music, blue, wide and 1 or 0}, '|')
  if now == seen then return end
  seen = now
  local function glyph(m, code) bang('!SetOption', m, 'Text', '[\\x' .. code .. ']') end
  glyph('TAdd', 'E710'); glyph('TMore', wide and 'E73F' or 'E740'); glyph('TBlue', 'E702'); glyph('TTray', 'E70E'); glyph('TDesk', 'E7F4')
  bang('!SetOption', 'TBlue', 'FontColor', blue == 2 and '30,120,255,255' or blue == 1 and '#Ink#' or '128,128,128,130')
  glyph('TGrid', 'E71D'); glyph('TWifi', w); glyph('TBat', g); glyph('TVol', a)
  glyph('TPrev', 'E892'); glyph('TNext', 'E893'); glyph('TPlay', music == 2 and 'E769' or 'E768')
  bang('!SetOption', 'TPct', 'Text', b .. '%'); bang('!SetOption', 'TTime', 'Text', str('mTime'))
  draw()
end

local function start(force)
  if running and not force then return end
  running = true
  bang('!CommandMeasure', 'mAnim', 'Execute 1')
end

-- which way to glide: 1 when the pointer is on the last visible app or right arrow, -1 at the left end
local function edge()
  local d = 0
  if wide then return 0 end
  if hover == 302 then d = 1 elseif hover == 301 then d = -1
  elseif hover > 0 and hover <= n and n > vn then
    local p = hover - st
    d = p >= vn and 1 or p <= 1 and -1 or 0
  end
  if (d == 1 and st >= n - vn) or (d == -1 and st <= 0) then d = 0 end
  return d
end

function Step()
  local busy = false
  local d = edge()
  if d == 0 then wait = 20   -- short pause first, so just passing over an end app does nothing
  else
    busy = true; wait = wait - 1
    if wait <= 0 then Scroll(d); wait = 15 end
  end
  local function ease(now, goal, rate, eps)
    if math.abs(goal - now) > eps then busy = true; return now + (goal - now) * rate end
    return goal
  end
  for i = 1, n do
    size[i] = ease(size[i], target(i), 0.28, 0.4)
    if bounce[i] > 0 then bounce[i] = math.max(0, bounce[i] - 0.035); busy = true end
  end
  if hover > 0 and hover <= n then focus = ease(focus, hover, 0.35, 0.02) end
  off = ease(off, hideTarget(), 0.22, 0.5)
  if live and off > S + 2 * P + B then live = false; bang('!CommandMeasure', 'mMsg', 'SendMessage 21858 0 0') end
  sc = ease(sc, st, 0.25, 0.01)
  -- spring: overshoots and settles; earlier apps move first, so it opens like a wave
  local goal = wide and 1 or 0
  for i = 0, n do
    ev[i] = (ev[i] + (goal - ex[i]) * (0.11 + 0.07 * (1 - i / math.max(1, n)))) * (wide and 0.7 or 0.6)
    ex[i] = ex[i] + ev[i]
    if math.abs(goal - ex[i]) < 0.003 and math.abs(ev[i]) < 0.003 then ex[i] = goal; ev[i] = 0 else busy = true end
  end
  mw = ease(mw, music > 0 and not wide and MUSIC or 0, 0.22, 0.6)
  draw()
  if not busy then running = false; bang('!CommandMeasure', 'mAnim', 'Stop 1') end
end

function Over(i) if (i <= n or i > 100) and off < 12 then hover = i; under = i; hideWait = 2; start() end end
function Leave(i) if hover == i or under == i then hover = 0; under = 0; hideWait = 2; start() end end
-- liquid glass: dark or white symbols, whichever reads better on what is behind
function Shade(dark) if style == 4 and dark ~= wasDark then wasDark = dark; ink(dark == 1); seen = nil; status() end end

function Reveal()
  if off > S then picture(21854) end
  atEdge = true; hideWait = 3; start() end
function EdgeLeave() atEdge = false end

function Expand()
  wide = not wide; hideWait = 3
  picture(21856)
  status(); start()
end
function Blue(k) if k ~= blue then blue = k; status() end end

function Scroll(d)
  if wide then return end
  local goal = clamp(st + d, 0, math.max(0, n - vn))
  if goal == st then return end
  if hover > 0 and hover <= n then hover = clamp(hover + goal - st, 1, n) end
  st = goal; hideWait = 3; start()
end

-- told by AppSuite.ahk which dock apps have a window open, e.g. '10100000'
function Running(s)
  heard = os.time()
  if s ~= open then open = s; draw() end
end
function Music(k) if k ~= music then music = k; if live then picture(21856) end; status(); start() end end

function Launch(i)
  if wide then Expand() end
  if os.time() - heard < 25 then
    if open:sub(i, i) ~= '1' then bounce[i] = 2; start() end
    bang('!CommandMeasure', 'mMsg', 'SendMessage 21846 ' .. i .. ' 0')
    return
  end
  local p = str('mPath' .. i)
  if p ~= '' then bounce[i] = 2; start(); bang('["' .. p .. '"]') end
end

function Update()
  local c = math.min(N, val('mCount'))
  if c ~= n then
    n = c; vn = math.min(n, MAX); st = clamp(st, 0, n - vn); sc = st
    for i = n + 1, N do show('App' .. i, false); show('Zone' .. i, false); show('Dot' .. i, false) end
    picture(21854); draw()
  end
  if (auto or wide) and hover == 0 and not atEdge and hideWait > 0 then hideWait = hideWait - 1 end
  if wide and hover == 0 and not atEdge and hideWait <= 0 then hideWait = 2; Expand() end
  status()
  local stuck = false
  for i = 1, n do if size[i] ~= target(i) then stuck = true end end
  if running or stuck or (auto and math.abs(hideTarget() - off) > 0.5) then start(true) end
  return n
end

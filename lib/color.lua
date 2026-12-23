-- Colour arithmetic on {r, g, b} triples, 0..255. Knows nothing of the engine.
local M = {}

-- How far USE ADVANCED moves a colour toward the palette. OFF is absent: it
-- replaces colours rather than moving them.
M.BLEND = { tint = 0.55, full = 1.0 }

local function clamp255(v)
  v = math.floor(v + 0.5)
  if v < 0 then return 0 elseif v > 255 then return 255 end
  return v
end

-- a triple `t` of the way from one colour to another
local function mix(c, r, g, b, t)
  return {
    clamp255(c[1] + (r - c[1]) * t),
    clamp255(c[2] + (g - c[2]) * t),
    clamp255(c[3] + (b - c[3]) * t),
  }
end

function M.toHsv(c)
  local r, g, b = c[1] / 255, c[2] / 255, c[3] / 255
  local max = math.max(r, g, b)
  local span = max - math.min(r, g, b)
  local h = 0
  if span > 0 then
    if max == r then h = (g - b) / span % 6
    elseif max == g then h = (b - r) / span + 2
    else h = (r - g) / span + 4 end
    h = h / 6
  end
  return h, (max > 0 and span / max or 0), max
end

local function fromHsv(h, s, v)
  h = h % 1
  if s <= 0 then
    local g = clamp255(v * 255)
    return { g, g, g }
  end
  local sector = h * 6
  local i = math.floor(sector)
  local f = sector - i
  local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
  local r, g, b
  if i == 0 then r, g, b = v, t, p
  elseif i == 1 then r, g, b = q, v, p
  elseif i == 2 then r, g, b = p, v, t
  elseif i == 3 then r, g, b = p, q, v
  elseif i == 4 then r, g, b = t, p, v
  else r, g, b = v, p, q end
  return { clamp255(r * 255), clamp255(g * 255), clamp255(b * 255) }
end

-- ------- bending a colour toward a palette

-- where on the ramp a colour sits: not shadeLuma below, which is the metric
-- the rungs are ordered by
local function luminance(c)
  return 0.299 * c[1] + 0.587 * c[2] + 0.114 * c[3]
end

-- The ramp read as a curve, so that dozens of source colours come back as
-- dozens: luminance 255 is the first rung, 0 the last.
local function rampAt(ramp, l)
  local p = math.max(0, math.min(#ramp - 1, (255 - l) / 255 * (#ramp - 1)))
  local i = math.floor(p)
  local a, b, t = ramp[i + 1], ramp[math.min(i + 2, #ramp)], p - i
  return a[1] + (b[1] - a[1]) * t,
         a[2] + (b[2] - a[2]) * t,
         a[3] + (b[3] - a[3]) * t
end

-- the short way round the wheel: red to red must not pass through cyan
local function hueToward(from, to, t)
  local delta = (to - from) % 1
  if delta > 0.5 then delta = delta - 1 end
  return (from + delta * t) % 1
end

-- TINT works in HSV because the ramp answers one colour per luminance: in RGB,
-- grass and a roof of equal brightness converge on the same target. So value
-- follows the ramp, while hue and saturation give way the more saturated the
-- source is (squared, or Gold's vivid colours still drift to one hue).
-- `collapse` is FULL: onto the ramp and nothing else.
function M.recolor(c, ramp, amount, collapse)
  local r, g, b = rampAt(ramp, luminance(c))
  if collapse then return mix(c, r, g, b, amount) end
  local sh, ss, sv = M.toHsv(c)
  local th, ts, tv = M.toHsv({ r, g, b })
  local grey = 1 - ss
  return fromHsv(
    hueToward(sh, th, amount * grey * grey),
    ss + (ts - ss) * amount * grey,
    sv + (tv - sv) * amount)
end

-- The last answer per source palette: this runs per sprite and per zone every
-- frame, and the engine's own caches are keyed by the table it is handed.
local remembered = setmetatable({}, { __mode = "k" })

local function unchanged(source, colors)
  if #source ~= #colors * 3 then return false end
  for i, c in ipairs(colors) do
    local k = i * 3
    if source[k - 2] ~= c[1] or source[k - 1] ~= c[2] or source[k] ~= c[3] then return false end
  end
  return true
end

-- `how` is the USE ADVANCED setting, "tint" or "full"
function M.recolorAll(colors, ramp, how)
  local hit = remembered[colors]
  if hit and hit.ramp == ramp and hit.how == how and unchanged(hit.source, colors) then
    return hit.out
  end
  local out, source = {}, {}
  for i, c in ipairs(colors) do
    out[i] = M.recolor(c, ramp, M.BLEND[how] or M.BLEND.tint, how == "full")
    local k = i * 3
    source[k - 2], source[k - 1], source[k] = c[1], c[2], c[3]
  end
  remembered[colors] = { ramp = ramp, how = how, source = source, out = out }
  return out
end

-- ------- turning a hue without moving its brightness

-- the weights the suite orders the rungs by
function M.shadeLuma(c)
  return 0.2126 * c[1] + 0.7152 * c[2] + 0.0722 * c[3]
end

-- A hue at a given shadeLuma: scaled down if it carries more than that, mixed
-- with white if it cannot carry enough. Both are linear, so both are exact.
function M.atLuminance(h, s, target)
  local pure = fromHsv(h, s, 1)
  local carry = M.shadeLuma(pure)
  if carry >= target then return mix({ 0, 0, 0 }, pure[1], pure[2], pure[3], target / carry) end
  return mix(pure, 255, 255, 255, (target - carry) / (255 - carry))
end

return M

-- Which palettes this load offers, and the four colours each has right now.
--
-- Two of them move. Only their hue and saturation do: every rung keeps its
-- luminance, because a ramp that stops falling in brightness for one frame
-- turns the picture inside out for that frame. Holding HSV's value fixed would
-- not do it: a blue at value 1.0 is darker than a yellow at 0.8.
return function(palettes, settings, color)
  local TURNS_PER_SECOND = 0.085
  -- ACID's rungs, in turns per second: no common period, so the four never
  -- fall back into the arrangement they started in
  local ACID_DRIFT = { 0.11, -0.17, 0.23, -0.07 }

  local M = { list = {} }
  local byId = {}
  local pack = settings.packs()
  for _, p in ipairs(palettes) do
    if pack == "all" or (pack == "retro") == (p.retro == true) then
      byId[p.id] = p
      M.list[#M.list + 1] = p
    end
  end

  -- the suite runs without love: no clock means t=0, the table as written
  local function now()
    if love and love.timer and love.timer.getTime then return love.timer.getTime() end
    return 0
  end

  -- A pure function of time, so the suite can walk a whole turn of the wheel.
  function M.animate(id, t)
    local p = byId[id]
    if not p then return nil end
    if not p.motion then return p.colors end
    local out = {}
    for i, c in ipairs(p.colors) do
      local h, s = color.toHsv(c)
      if p.motion == "cycle" then
        -- one rigid wheel: the rungs keep their hue spacing
        h = h + t * TURNS_PER_SECOND
      else
        local pulse = 0.5 + 0.5 * math.sin(t * 1.7 + i)
        h = h + t * ACID_DRIFT[i]
        s = math.min(1, s * (0.75 + 0.5 * pulse))
      end
      out[i] = color.atLuminance(h, s, color.shadeLuma(c))
    end
    return out
  end

  function M.owns(id)
    return byId[id or ""] ~= nil
  end

  function M.moving(id)
    local p = byId[id or ""]
    return p ~= nil and p.motion ~= nil and settings.motion()
  end

  -- what to draw `id` with this frame, or nil when it is not one of ours
  function M.current(id)
    if M.moving(id) then return M.animate(id, now()) end
    local p = byId[id or ""]
    return p and p.colors
  end

  return M
end

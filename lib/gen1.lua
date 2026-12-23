-- Red/Blue/Yellow: the palettes on PaletteFX, behind OPTION -> COLORS.
--
-- COLORS is not a registry. PaletteFX keeps an array of mode ids and a set of
-- functions that turn the active one into colours, so this appends to the one
-- and wraps the others.
--
-- A palette reaches the screen by one of two paths:
--   * riding ADVANCED: the pokered-gbc pack gives every tile a real colour and
--     the palette bends each of them. Tiles and sprites are BAKED.
--   * four shades: the picture stays grey and the shader swaps in the ramp.
-- A moving palette always takes the second: a colour that changes every frame
-- would rebuild every atlas every frame, where a shader uniform is free.
return function(ramps, settings, color, engine)
  local PaletteFX = require("src.render.PaletteFX")

  engine.appendModes(PaletteFX, ramps.list)

  local originalUses = engine.original(PaletteFX, "usesGbcPack", "_groovyPaletteOriginalUses")
  local originalWorld = engine.original(PaletteFX, "worldGroupColors", "_groovyPaletteOriginalWorld")
  local originalObp = engine.original(PaletteFX, "spriteObp", "_groovyPaletteOriginalObp")
  local originalDarkKey = engine.original(PaletteFX, "darkKey", "_groovyPaletteOriginalDarkKey")
  local originalColors = engine.original(PaletteFX, "effectiveColors", "_groovyPaletteOriginalColors")
  local originalZones = engine.original(PaletteFX, "ensureZones", "_groovyPaletteOriginalZones")

  local function wantsAdvanced(mode)
    return ramps.owns(mode) and not ramps.moving(mode)
      and color.BLEND[settings.advanced()] ~= nil
  end

  -- The ramp to bend colours toward and the USE ADVANCED setting, or nil off
  -- the ADVANCED path. An install without the pack has nothing to ride.
  local function riding()
    if not wantsAdvanced(PaletteFX.mode) or not PaletteFX.gbcPack() then return nil end
    return ramps.current(PaletteFX.mode), settings.advanced()
  end

  -- the one gate the tile and sprite renderers ask before reading the pack
  PaletteFX.usesGbcPack = function(mode)
    mode = mode or PaletteFX.mode
    if wantsAdvanced(mode) then return PaletteFX.gbcPack() ~= nil end
    return originalUses(mode)
  end

  -- the overworld's eight background palettes
  PaletteFX.worldGroupColors = function(...)
    local groups = originalWorld(...)
    local ramp, how = riding()
    if not (groups and ramp) then return groups end
    local out = {}
    for i, palette in ipairs(groups) do
      out[i] = color.recolorAll(palette, ramp, how)
    end
    return out
  end

  PaletteFX.spriteObp = function(spriteDef, seed)
    local colors, group = originalObp(spriteDef, seed)
    local ramp, how = riding()
    if not (colors and ramp) then return colors, group end
    return color.recolorAll(colors, ramp, how), group
  end

  -- the suffix of every tile bake's cache key: without it one palette would be
  -- served another's atlas
  PaletteFX.darkKey = function()
    local base = originalDarkKey()
    local ramp, how = riding()
    if not ramp then return base end
    return base .. "#groovy:" .. tostring(PaletteFX.mode) .. ":" .. how
  end

  -- Always through the original, which applies the shade map last: a dark cave
  -- has to read dark in these palettes too.
  PaletteFX.effectiveColors = function(c)
    local ramp, how = riding()
    if ramp then
      return originalColors(c and color.recolorAll(c, ramp, how))
    end
    return originalColors(ramps.current(PaletteFX.mode) or c)
  end

  -- A screen without SGB data has no zones, and a palette no surface to land
  -- on: invent the whole-screen one the engine gives its own forced modes.
  PaletteFX.ensureZones = function(zones)
    if zones and zones[1] then return zones end
    if ramps.owns(PaletteFX.mode) and not riding() then
      return { PaletteFX.whole(PaletteFX.GRAYS) }
    end
    return originalZones(zones)
  end

  -- setMode only drops the baked colours when the mode moves
  return function()
    local mode = PaletteFX.mode
    if not ramps.owns(mode) then return end
    PaletteFX.mode = nil
    PaletteFX.setMode(mode)
  end
end

-- Gold: the same palettes on GbcPalette, behind OPTION -> COLOR.
--
-- Every colour of the Gen 2 port goes through GbcPalette.resolve, already as
-- one of dozens of real palettes, so bending each of them is the default here
-- and USE ADVANCED = OFF is the plain four-shade swap.
--
-- Out of reach: the title screen and the boot cinema. They pick between two
-- pre-rendered image sets and show the grey one for any mode but GBC.
return function(ramps, settings, color, engine)
  local GbcPalette = require("src.render.GbcPalette")
  local Font = require("src.render.Font")

  engine.appendModes(GbcPalette, ramps.list)

  local originalResolve = engine.original(GbcPalette, "resolve", "_groovyPaletteOriginalResolve")
  local originalPresent = engine.original(GbcPalette, "presentColors", "_groovyPaletteOriginalPresent")
  local originalDrawBox = engine.original(Font, "drawBox", "_groovyPaletteOriginalDrawBox")

  -- A moving palette is left to the original, which answers DMG greys: the map
  -- bakes once in grey and presentColors below colours the finished frame.
  GbcPalette.resolve = function(colors)
    local mode = GbcPalette.mode
    if not ramps.owns(mode) or ramps.moving(mode) then return originalResolve(colors) end
    local ramp, how = ramps.current(mode), settings.advanced()
    if how == "off" or not colors then return ramp end
    return color.recolorAll(colors, ramp, how)
  end

  -- The whole-screen pass CLASSIC uses, read every frame. Not for a still
  -- palette: it would flatten what resolve just coloured group by group.
  GbcPalette.presentColors = function()
    if ramps.moving(GbcPalette.mode) then return ramps.current(GbcPalette.mode) end
    return originalPresent()
  end

  -- Gold draws its boxes with no shader bound, so no palette reaches them and
  -- they stay white and black. A moving palette colours them in the present
  -- pass; on Gen 1 GbcPalette.mode is never one of ours.
  local function boxPalette()
    if ramps.moving(GbcPalette.mode) then return nil end
    local ramp = ramps.current(GbcPalette.mode)
    return ramp and GbcPalette.available() and ramp or nil
  end

  Font.drawBox = function(tx, ty, tw, th, fill)
    local ok, ramp = pcall(boxPalette)
    if not (ok and ramp) then return originalDrawBox(tx, ty, tw, th, fill) end
    -- restored, not cleared: the caller may have its own shader bound
    local previous = love.graphics.getShader()
    GbcPalette.useRaw(ramp)
    originalDrawBox(tx, ty, tw, th, fill)
    love.graphics.setShader(previous)
  end

  -- Gold keys its bakes by mode alone, so the same mode has to be flushed
  return function(game)
    if not ramps.owns(GbcPalette.mode) then return end
    require("src.render.SpriteRenderer").invalidate()
    local world = game and game.world
    if world and world.dropBakes then
      world.fadeRemapCache = nil
      world:dropBakes()
    end
  end
end

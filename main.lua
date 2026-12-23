-- Groovy Palette & Frames: more entries on the COLORS row and more borders.
--
--   lib/schemes.lua      the palettes: the place to add one
--   lib/frame_sheet.lua  the borders, as laid out in assets/frames.png
--   lib/settings.lua     the options
--   lib/color.lua        bending a colour toward a palette
--   lib/ramps.lua        the palettes on offer, and the two that move
--   lib/engine.lua       helpers shared by the two backends
--   lib/gen1.lua         Red/Blue/Yellow: PaletteFX
--   lib/gold.lua         Gold: GbcPalette, and its text boxes
--   lib/shuffle.lua      a random palette per launch
--   lib/browser.lua      the live preview screen
--   lib/frames.lua       the borders, on both generations
return function(mod)
  -- `require` only finds engine modules, so the mod's own files are read and
  -- compiled here. A missing or broken one has to stop the load.
  local function lib(name)
    local file = "lib/" .. name .. ".lua"
    local source = mod:read(file)
    if not source then error(file .. " is missing, reinstall the mod", 0) end
    return assert(load(source, "@" .. mod.path .. "/" .. file))()
  end

  local sheet = lib("frame_sheet")
  local color = lib("color")
  local engine = lib("engine")
  local settings = lib("settings")(mod, sheet)
  local ramps = lib("ramps")(lib("schemes"), settings, color)

  local rebakeGen1 = lib("gen1")(ramps, settings, color, engine)
  local rebakeGold = lib("gold")(ramps, settings, color, engine)
  mod.events:on("mod.options_changed", function(ev)
    if ev and ev.mod == "groovy_palette" and (ev.key == "advanced" or ev.key == "motion") then
      rebakeGen1()
      rebakeGold(mod.game)
    end
  end)
  lib("shuffle")(mod, ramps, settings, engine)
  if settings.browser() then lib("browser")(mod, engine) end
  lib("frames")(mod, settings, sheet, engine)

  -- for other mods, through mod.find("groovy_palette").exports
  mod.exports.palettes = function()
    local out = {}
    for _, p in ipairs(ramps.list) do
      out[#out + 1] = { id = p.id, label = p.label,
                        colors = p.colors, motion = p.motion }
    end
    return out
  end

  -- for the suite
  mod.exports.animate = ramps.animate
  mod.exports.recolor = color.recolor
end

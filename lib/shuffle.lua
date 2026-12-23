-- SHUFFLE: a random palette of the mod per launch, over the saved one.
--
-- Only the live mode moves. The saved option is never written, so switching
-- this off, or removing the mod, brings the player's own palette back.
return function(mod, ramps, settings, engine)
  local pick -- drawn once, so NEW GAME and CONTINUE keep the title's palette

  local function draw()
    local random = love and love.math and love.math.random or math.random
    return ramps.list[random(#ramps.list)].id
  end

  local function attach(module)
    local original = engine.original(module, "applyOptions", "_groovyPaletteOriginalApply")
    local options, shuffled, chosen

    -- the engine writes a choice straight to the module: finding anything but
    -- the pick there means the player chose, and that holds until a restart
    local function onScreen()
      return shuffled and module.mode == pick and not module.customRamp
    end

    module.applyOptions = function(opts)
      options = opts
      if shuffled and not onScreen() then chosen = true end
      local result = original(opts)
      if not settings.shuffle() then
        shuffled, chosen = false, false
      elseif not chosen then
        pick = pick or draw()
        module.setMode(pick)
        module.setCustomRamp(nil)
        shuffled = true
      end
      return result
    end

    return {
      refresh = function()
        if options then module.applyOptions(options) end
      end,
      -- back to the saved palette, for a screen that edits it
      yield = function()
        if onScreen() then
          chosen = true
          original(options)
        end
      end,
    }
  end

  local gen1 = attach(require("src.render.PaletteFX"))
  local gold = attach(require("src.render.GbcPalette"))

  mod.events:on("mod.options_changed", function(e)
    if e.mod ~= "groovy_palette" or e.key ~= "shuffle" then return end
    gen1.refresh()
    gold.refresh()
  end)

  -- Gen 1's palette screen resets the saved COLORS when the live mode bakes
  -- tiles, and a shuffled one does: it has to open on the saved palette.
  local Screens = require("src.ui.Screens")
  local push = engine.original(Screens, "push", "_groovyPaletteOriginalPush")
  Screens.push = function(game, id, ...)
    if id == "PaletteScreen" then gen1.yield() end
    return push(game, id, ...)
  end
end

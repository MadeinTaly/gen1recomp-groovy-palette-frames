-- The live palette browser, and the two ways into it.
--
-- The screen is not opaque, so the game keeps drawing behind it, and the
-- colours are applied to the finished frame: moving the cursor previews a
-- palette on the running game. All it draws itself is the palette's name.
return function(mod, engine)
  local PaletteFX = require("src.render.PaletteFX")
  local GbcPalette = require("src.render.GbcPalette")
  local Font = require("src.render.Font")

  local SCREEN = "GroovyPaletteBrowser"
  local SCREEN_TILES = 20
  local TEXT_X = 8
  local TEXT_MAX = 160 - TEXT_X * 2

  -- The two backends share MODES, MODE_LABELS, mode and setMode. Only the key
  -- in save.options differs, which is also the id of the OPTION row.
  local function backendFor(game)
    if engine.isGen2(game) then return GbcPalette, "color" end
    return PaletteFX, "colors"
  end

  local function fit(text)
    text = tostring(text or "")
    while #text > 1 and Font.width(text) > TEXT_MAX do
      text = text:sub(1, #text - 1)
    end
    return text
  end

  local function newBrowser(game)
    local backend, optionKey = backendFor(game)
    local options = game.save and game.save.options

    -- the whole ladder, the engine's own modes included
    local modes = {}
    for i, id in ipairs(backend.MODES) do modes[i] = id end

    local openedMode = backend.mode or "gbc"
    local openedOption = options and options[optionKey]
    -- the engine's own picker may have left a custom ramp, which hides any mode
    local openedPalette = options and options.palette
    local openedRamp = backend.customRamp

    local self = { game = game, isOpaque = false, index = 1 }
    for i, id in ipairs(modes) do
      if id == openedMode then self.index = i; break end
    end

    -- The option is written along with the mode, because parts of the engine
    -- read one and parts the other. Cancelling has to put both back.
    local function apply(mode, option, palette, ramp)
      backend.setMode(mode)
      backend.setCustomRamp(ramp)
      if game.save and game.save.options then
        game.save.options[optionKey] = option
        game.save.options.palette = palette
      end
    end

    local function walk(delta)
      self.index = (self.index - 1 + delta) % #modes + 1
      apply(modes[self.index], modes[self.index], "", nil)
    end

    function self:update()
      local input = game.input
      if #modes == 0 then game.stack:pop(); return end

      if input:wasPressed("left") or input:wasPressed("up") then
        walk(-1)
      elseif input:wasPressed("right") or input:wasPressed("down") then
        walk(1)
      elseif input:wasPressed("a") or input:wasPressed("start") then
        -- or quitting without a SAVE loses the choice
        if game.writeOptions then pcall(game.writeOptions, game) end
        game.stack:pop()
      elseif input:wasPressed("b") then
        apply(openedMode, openedOption, openedPalette, openedRamp)
        game.stack:pop()
      end
    end

    -- A box no wider than the name, at the top: the player and the world are
    -- in the middle and lower half. Bare text would be unreadable over a map.
    function self:draw()
      local id = modes[self.index]
      local label = fit(backend.MODE_LABELS[id] or id or "?")
      local tiles = math.min(SCREEN_TILES, math.ceil(Font.width(label) / 8) + 2)
      Font.drawBox(0, 0, tiles, 3)
      love.graphics.setColor(0, 0, 0, 1)
      Font.draw(label, TEXT_X, 8)
    end

    return self
  end

  mod.content.screens:register(SCREEN, { new = newBrowser })

  mod.hooks:wrap("ui.start_menu.items", function(next, game, items)
    local out = next(game, items)
    if type(out) ~= "table" then return out end
    return mod.ui.insertBefore(out, "SAVE", {
      label = "PALETTE",
      onSelect = function() mod.ui.push(game, SCREEN) end,
    })
  end)

  -- A on the engine's own COLORS / COLOR row, which keeps stepping with
  -- left/right. Left alone if another mod gave it an activate first.
  mod.hooks:wrap("ui.options.rows", function(next, game, rows)
    local out = next(game, rows)
    if type(out) ~= "table" then return out end
    local _, rowId = backendFor(game)
    for _, row in ipairs(out) do
      if row.id == rowId and row.activate == nil then
        row.activate = function(g) mod.ui.push(g or game, SCREEN) end
      end
    end
    return out
  end)
end

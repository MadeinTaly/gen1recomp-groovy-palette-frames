-- The borders. A box's edge is six font glyphs named by Font.BORDER, which
-- Font.drawBox reads on every call: a frame is those six pointed at our sheet.
--
-- Gen 1 picks one with the mod's FRAME option. Gold has eight frames and a
-- FRAME row of its own, so there the row is extended to 16 instead: its eight,
-- then ours. With the mod gone, a saved 9..16 falls back to Gold's frame 1.
return function(mod, settings, sheet, engine)
  local Font = require("src.render.Font")

  local GOLD_FRAMES = 8
  local GOLD_TOTAL = GOLD_FRAMES + #sheet.frames

  mod.content.font:register("groovy_frames", {
    image = mod.assets:path("assets/frames.png"),
    base = sheet.base,
    glyphsPerRow = #sheet.slots,
  })

  -- nil for "gb", and for an id this version does not know
  local function frameCodes(id)
    for row, frame in ipairs(sheet.frames) do
      if frame.id == id then
        local codes = {}
        for column, slot in ipairs(sheet.slots) do
          codes[slot] = sheet.base + (row - 1) * #sheet.slots + (column - 1)
        end
        return codes
      end
    end
    return nil
  end

  -- Font.BORDER is what the next box reads; data.font.border is what survives
  -- the Font.load that follows a touched sheet. nil hands both back.
  local function useCodes(codes)
    for slot, code in pairs(codes or Font.DEFAULT_BORDER) do Font.BORDER[slot] = code end
    local data = require("src.core.Data")
    if data and data.font then data.font.border = codes end
  end

  local function applyGoldFrame(index)
    index = math.floor(tonumber(index) or 1)
    if index < 1 or index > GOLD_TOTAL then index = 1 end
    local ours = sheet.frames[index - GOLD_FRAMES]
    useCodes(ours and frameCodes(ours.id))
    Font.setFrame(ours and 1 or index)
  end

  -- set on game.ready when the running game is Gold
  local goldGame = nil

  local function applyFrame()
    if goldGame then
      applyGoldFrame(goldGame.options and goldGame.options.frame or 1)
    else
      useCodes(frameCodes(settings.frame()))
    end
  end

  -- Not part of the browser's wrap: PREVIEW off must not take this row away.
  mod.hooks:wrap("ui.options.rows", function(next, game, rows)
    local out = next(game, rows)
    if type(out) ~= "table" or not engine.isGen2(game) then return out end
    for _, row in ipairs(out) do
      -- Gold's row has no id, only `frame`; its menu tries `step` first
      if row.frame and row.step == nil then
        row.step = function(g, delta)
          local options = (g and g.options) or game.options
          local index = ((options and options.frame or 1) - 1 + delta) % GOLD_TOTAL + 1
          if options then options.frame = index end
          applyGoldFrame(index)
        end
      end
    end
    return out
  end)

  mod.events:on("game.ready", function(ev)
    local game = ev and ev.game
    if engine.isGen2(game) then goldGame = game end
    applyFrame()
  end)

  -- so that a frame picked in the options shows without a restart
  mod.events:on("mod.options_changed", function(ev)
    if ev and ev.mod == "groovy_palette" and ev.key == "frame" then
      applyFrame()
    end
  end)

  applyFrame()

  mod.exports.applyFrame = applyFrame
  mod.exports.frameCodes = frameCodes
  mod.exports.applyGoldFrame = applyGoldFrame
  mod.exports.goldFrameCount = GOLD_TOTAL
end

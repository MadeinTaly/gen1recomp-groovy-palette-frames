-- Groovy Palette
--
-- Thirty more entries on the COLORS row: Amiga Workbench, the C64 boot
-- screen, a Virtual Boy, and a pile of colour ideas the Game Boy never had.
-- The same thirty play on Gold too, recolouring its own GBC palettes rather
-- than standing in for a mechanism Gold does not have -- see "Gold: the same
-- palettes, through the choke point Gold actually has" further down.
--
-- ------- where these plug in, on Red/Blue/Yellow
--
-- COLORS is not a registry. `src/render/PaletteFX.lua` keeps a plain array:
--
--   PaletteFX.MODES = { "ogred", "gbc", "redpp", "og", ... }
--
-- and the options row cycles it by index while `effectiveColors` turns the
-- active mode into four RGB triples. Both are ordinary Lua tables on a module
-- table, so a mod appends to one and wraps the other. That is the whole
-- mechanism -- there is no palette registry to go through, and inventing a
-- parallel one would have left the vanilla row still cycling seven modes.
--
-- Two functions need wrapping, not one:
--
--   effectiveColors(c)  turns the active mode into colours
--   ensureZones(zones)  invents a whole-screen zone when a mode FORCES a
--                       palette rather than tinting the map's own
--
-- The second is the one that is easy to miss. OG / OG INV / CLASSIC are named
-- explicitly there, and a mode not in that list gets no zone on a screen that
-- exposes none -- so the shade-remap shader never runs and the palette
-- silently does nothing on exactly the screens with no SGB data.
--
-- Gold has no equivalent of either function, because it has no equivalent
-- problem: it is never working from four greys with nothing else to draw
-- from. `src/render/GbcPalette.lua`'s `resolve` is the one function this mod
-- wraps there, and that section (further down, next to where it happens) is
-- where the difference is worth reading in full.
--
-- ------- turning the mod off
--
-- A save keeps the mode id. Disable this mod and the id is no longer in
-- MODES (PaletteFX's on Gen 1, GbcPalette's on Gen 2), so the resolving
-- function falls through its if-chain and returns the map's own colours
-- untouched -- SGB on Gen 1, the cart's own GBC palettes on Gen 2, both the
-- default either game already had. The player loses the palette, never the
-- game.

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
  local ramps = lib("ramps")(lib("palettes"), settings, color)

  lib("gen1")(ramps, settings, color, engine)
  lib("gold")(ramps, settings, color, engine)

-- The live palette browser.
--
-- Thirty-seven entries on a one-press ladder is a bad way to choose a
-- colour, because the OPTIONS menu is showing you a menu rather than the
-- game. This walks the same ladder with the world still on screen.
--
-- ------- how it shows the game
--
-- The state stack draws every state from the highest OPAQUE one upward, so
-- a screen that declares `isOpaque = false` leaves whatever is beneath it
-- drawing normally. Setting `PaletteFX.mode` then recolours that, because
-- colorisation happens at composite time on the finished frame -- not
-- inside the states, which know nothing about it.
--
-- So this is barely a screen at all: it moves an index, writes a module
-- field, and draws one small box. The preview is the game itself.
--
-- ------- cancelling has to actually restore
--
-- The mode is live the moment the cursor moves -- that is the whole point --
-- which means backing out has to put back both the mode AND the saved
-- option, or a cancelled browse silently becomes a choice the next time
-- anything reads save.options.colors.


local BOX_TILES_W = 20      -- the full 160px width in 8px tiles
local BOX_TILES_H = 4
local TEXT_X = 8
local TEXT_MAX = 160 - TEXT_X * 2

local function newBrowser(game)
  local Font = require("src.render.Font")

  -- Which module actually resolves the active id into colours, and which
  -- key on save.options carries it, are the only two things that differ
  -- between the generations -- everything below (the index, the box, the
  -- restore-on-cancel logic) is generation-agnostic once those are settled.
  -- PaletteFX and GbcPalette share the same shape on purpose (MODES,
  -- MODE_LABELS, mode, setMode(id)) -- see "Gold: the same palettes, through
  -- the choke point Gold actually has" above -- so one screen walks either
  -- ladder without knowing which one it is on.
  --
  -- The option key differs because the two mechanisms are different things
  -- wearing similar clothes: Gen 1's `colors` is an SGB-style whole-screen
  -- pack id (src/core/SaveData.lua), Gen 2's `color` is GbcPalette.MODES
  -- (src/core/gen2/Save.lua DEFAULT_OPTIONS), and sharing the flat key
  -- across generations would have each game quietly reinterpreting the
  -- other's save value.
  local isGen2 = game and game.save and game.save.generation == 2
  local Backend = isGen2 and require("src.render.GbcPalette")
    or require("src.render.PaletteFX")
  local optionKey = isGen2 and "color" or "colors"

  local function fit(text)
    text = tostring(text or "")
    while #text > 1 and Font.width(text) > TEXT_MAX do
      text = text:sub(1, #text - 1)
    end
    return text
  end

  -- The whole ladder, vanilla modes included: browsing should be able to
  -- walk back to GBC (or SGB, on Gen 1) as easily as it reaches AMIGA, and
  -- the engine's own modes are the ones a player is most likely to be
  -- returning to.
  local modes = {}
  for i, id in ipairs(Backend.MODES) do modes[i] = id end

  local opened = Backend.mode or "gbc"
  local index = 1
  for i, id in ipairs(modes) do
    if id == opened then index = i; break end
  end

  local self = {
    game = game,
    -- The reason this screen exists: everything below keeps drawing, so the
    -- palette is previewed on the actual game rather than on a swatch.
    isOpaque = false,
    index = index,
    opened = opened,
    openedOption = game.save and game.save.options and game.save.options[optionKey],
  }

  local function apply(id)
    Backend.setMode(id)
    -- Written as we go, not only on confirm: several parts of the engine
    -- read save.options[optionKey] rather than Backend.mode, and a preview
    -- that only half-applied would look different from the same palette
    -- chosen through OPTIONS.
    if game.save and game.save.options then game.save.options[optionKey] = id end
  end

  local function restore()
    Backend.setMode(self.opened)
    if game.save and game.save.options then
      game.save.options[optionKey] = self.openedOption
    end
  end

  function self:update()
    local input = game.input
    local n = #modes
    if n == 0 then game.stack:pop(); return end

    -- Left/right and up/down both walk the list. Left/right is the natural
    -- one: this screen is reached by pressing A on the COLORS row, which is
    -- stepped with left/right, so the hand is already there and the gesture
    -- carries on meaning the same thing.
    if input:wasPressed("left") or input:wasPressed("up") then
      self.index = self.index > 1 and self.index - 1 or n
      apply(modes[self.index])
    elseif input:wasPressed("right") or input:wasPressed("down") then
      self.index = self.index < n and self.index + 1 or 1
      apply(modes[self.index])
    elseif input:wasPressed("a") or input:wasPressed("start") then
      -- keep what is on screen; it is already applied and already saved
      game.stack:pop()
    elseif input:wasPressed("b") then
      restore()
      game.stack:pop()
    end
  end

  function self:draw()
    local id = modes[self.index]
    local label = fit(Backend.MODE_LABELS[id] or id or "?")

    -- The name and nothing else. The point of the screen is the game behind
    -- it, so every pixel of chrome is a pixel of the thing being previewed
    -- that the player cannot see -- the hint line this used to carry cost a
    -- third of the box for something you need once.
    --
    -- It cannot be bare text, though: a glyph is drawn in one shade and the
    -- world behind it is drawn in four, so over a busy map the name would
    -- be unreadable in exactly the palettes worth looking at. So it keeps a
    -- box, sized to the word rather than to the screen.
    --
    -- A box at the TOP: a Gen 1 screen puts the player and the world in the
    -- middle and lower half.
    local tiles = math.ceil(Font.width(label) / 8) + 2
    if tiles > BOX_TILES_W then tiles = BOX_TILES_W end
    Font.drawBox(0, 0, tiles, 3)
    love.graphics.setColor(0, 0, 0, 1)
    Font.draw(label, TEXT_X, 8)
  end

  return self
end

  -- ------- the live browser
  --
  -- A screen that declares isOpaque = false leaves the states beneath it
  -- drawing, and colorisation happens at composite time on the finished
  -- frame -- so moving the cursor recolours the actual game rather than a
  -- swatch. That is the whole feature; the screen itself is an index and a
  -- label box.
  --
  -- It is written inline for the same reason the palette table is: a
  -- mod-relative `require` does not resolve. modkit VALIDATES clean either
  -- way, because the screen factory is never called during validation --
  -- the failure only appears when a player opens the screen, which is the
  -- worst possible time to find it.

  if settings.browser() then
    local SCREEN = "GroovyPaletteBrowser"
    -- ------- which generation is running
    --
    -- Off the live game, never a version allow-list -- see "Gold: the same
    -- palettes, through the choke point Gold actually has" above for why
    -- this browser has something to preview there too. What still differs
    -- per generation is cosmetic: which row on OPTION carries `activate`,
    -- because the two screens spell the row differently (Gen 1's is
    -- "colors", Gen 2's "color" -- src/ui/gen2/OptionsMenu.lua:152). The
    -- browser screen itself (`newBrowser`) figures out which backend to
    -- drive by reading `game.save.generation`, same as this does.
    local function isGen2(game)
      local save = game and game.save
      return save ~= nil and save.generation == 2
    end

    mod.content.screens:register(SCREEN, { new = function(game)
      return newBrowser(game)
    end })

    mod.hooks:wrap("ui.start_menu.items", function(next, game, items)
      local out = next(game, items)
      if type(out) ~= "table" then return out end
      return mod.ui.insertBefore(out, "SAVE", {
        label = "PALETTE",
        onSelect = function() mod.ui.push(game, SCREEN) end,
      })
    end)

    -- ------- and from the COLORS/COLOR row itself, which is where you
    -- already are
    --
    -- Choosing a colour from a menu that is covering the game is choosing it
    -- blind, and OPTION -> COLORS (Gen 1) or OPTION -> COLOR (Gen 2) is
    -- exactly where a player goes to do it. An options row descriptor may
    -- carry `activate = fn(game)`, which both generations' OptionsMenu call
    -- on A (src/ui/OptionsMenu.lua and src/ui/gen2/OptionsMenu.lua:315-321,
    -- "if row.activate ... elseif input:wasPressed('a')"), and the rows run
    -- through this hook before either menu is built. So the row keeps
    -- stepping with left/right as it always did, and A now lifts the menu
    -- off the game instead.
    --
    -- Attached to the row the ENGINE calls "colors" (Gen 1) or "color"
    -- (Gen 2) rather than to one of ours, because that is the row the
    -- player is on. Left alone if a future engine renames it, or if another
    -- mod got there first and gave it an activate of its own.
    mod.hooks:wrap("ui.options.rows", function(next, game, rows)
      local out = next(game, rows)
      if type(out) ~= "table" then return out end
      local wantId = isGen2(game) and "color" or "colors"
      for _, row in ipairs(out) do
        if row.id == wantId and row.activate == nil then
          row.activate = function(g) mod.ui.push(g or game, SCREEN) end
        end
      end
      return out
    end)
  end

  -- ------- the frames
  --
  -- A box's border is not a texture, it is six FONT GLYPHS. Font.BORDER
  -- names them (tl h tr v bl br) and Font.drawBox reads that table fresh on
  -- every call, and the engine's own comment says the table "stays writable
  -- so a mod can retheme one corner without shipping a whole page". So a
  -- frame is a matter of pointing six entries somewhere else.
  --
  -- Somewhere else is our own glyph page: eight frames x six glyphs on one
  -- 48x64 sheet, registered at 0x200. Every pixel of it is generated by
  -- tools/make_frames.py from rules written out in that file -- no ROM, no
  -- cartridge dump, and not a pixel of the engine's font sheets either.
  --
  -- Written to BOTH Font.BORDER and data.font.border. The first is what the
  -- next drawBox reads, so a change shows immediately; the second is what
  -- Font.load rebuilds the table from, so the choice survives the reload
  -- that Assets fires when a sheet is touched.

  mod.content.font:register("groovy_frames", {
    image = mod.assets:path("assets/frames.png"),
    base = sheet.base,
    glyphsPerRow = #sheet.slots,
  })

  local Font = require("src.render.Font")

  local function frameCodes(id)
    for index, frame in ipairs(sheet.frames) do
      if frame.id == id then
        local codes = {}
        for slot, key in ipairs(sheet.slots) do
          codes[key] = sheet.base + (index - 1) * #sheet.slots + (slot - 1)
        end
        return codes
      end
    end
    return nil -- "gb", or an id from a future version this one does not know
  end

  -- Point the six slots at one of our frames, or hand them back to the
  -- engine. The `data.font.border` half is what survives the reload Assets
  -- fires when a sheet is touched; Font.BORDER is what the next drawBox reads.
  local function useCodes(codes)
    -- the loader's merge target is the engine's Data, which is also what
    -- Font.load reads; there is no mod.data to prefer
    local data = require("src.core.Data")
    if not codes then
      -- back to the engine's own six
      for key, code in pairs(Font.DEFAULT_BORDER) do Font.BORDER[key] = code end
      if data and data.font then data.font.border = nil end
      return
    end
    for key, code in pairs(codes) do Font.BORDER[key] = code end
    if data and data.font then data.font.border = codes end
  end

  -- ------- Gold already has this row, so do not build a second one
  --
  -- 0.6.0 put these frames on Gold by pointing Font.BORDER at our page, which
  -- works -- but Gold is not Gen 1 here: it ships its OWN eight frames and its
  -- own OPTION -> FRAME row to pick between them (src/ui/gen2/OptionsMenu.lua
  -- :81, and the ladder at :344-350). Overriding Font.BORDER wins over that
  -- row silently, because the codes it answers with ($79-$7e) are the only
  -- ones `pageFor` sends to the frame sheet (src/render/Font.lua:245-250) and
  -- ours are not among them. The player got two frame settings, one of which
  -- quietly did nothing.
  --
  -- So on Gold this mod stops carrying its own frame setting and EXTENDS
  -- Gold's instead: the row runs 1..16 now, its own eight first, then these
  -- eight. `row.step` is checked before `row.frame` in the menu's own cycle
  -- (OptionsMenu.lua:331-336), so attaching one takes the ladder over without
  -- touching the engine; `game.options` is the same table the menu is holding
  -- (Game2:showOptions passes `options = self.options` by reference), so the
  -- number the row prints follows along.
  --
  -- Uninstalling with 9..16 saved is safe: `Font.setFrame(12)` finds no such
  -- page and `pageFor` falls through to the ordinary font pages, which answer
  -- $79-$7e with the cart's own frame 1. A stale value degrades to a working
  -- border, not to a missing one.
  local GOLD_FRAMES = 8

  local function applyGoldFrame(index)
    index = math.floor(tonumber(index) or 1)
    if index < 1 or index > GOLD_FRAMES + #sheet.frames then index = 1 end
    if index <= GOLD_FRAMES then
      useCodes(nil)
      Font.setFrame(index)
    else
      useCodes(frameCodes(sheet.frames[index - GOLD_FRAMES].id))
      -- Gold's own sheet is no longer being asked for, but leave the index
      -- somewhere legal: a later uninstall reads it back.
      Font.setFrame(1)
    end
  end

  -- Which generation is running, learned from the live game rather than
  -- guessed. Nil until game.ready, which is also the first moment either
  -- branch below has anything to apply.
  local gen2Game = nil

  local function applyFrame()
    if gen2Game then
      applyGoldFrame(gen2Game.options and gen2Game.options.frame or 1)
      return
    end
    useCodes(frameCodes(settings.frame()))
  end

  -- The ladder itself. Its own wrap rather than a branch inside the browser's
  -- (further up), because the frames are not the browser's business and the
  -- PREVIEW switch must not take Gold's frame row away with it.
  mod.hooks:wrap("ui.options.rows", function(next, game, rows)
    local out = next(game, rows)
    if type(out) ~= "table" then return out end
    local save = game and game.save
    if not (save and save.generation == 2) then return out end
    for _, row in ipairs(out) do
      -- `frame = true` rather than an id: Gold's row carries no id at all
      -- (OptionsMenu.lua:81), and `key` is what it writes, not what it is.
      if row.frame and row.step == nil then
        row.step = function(g, delta)
          local options = (g and g.options) or (game and game.options)
          local total = GOLD_FRAMES + #sheet.frames
          local index = ((options and options.frame or 1) - 1 + delta) % total + 1
          if options then options.frame = index end
          applyGoldFrame(index)
        end
      end
    end
    return out
  end)

  mod.exports.applyFrame = applyFrame
  mod.exports.frameCodes = frameCodes
  mod.exports.applyGoldFrame = applyGoldFrame
  mod.exports.goldFrameCount = GOLD_FRAMES + #sheet.frames

  -- The page has to be merged and the font loaded before the codes resolve,
  -- so the first apply waits for the game rather than running at load time.
  mod.events:on("game.ready", function(ev)
    local game = ev and ev.game
    if game and game.save and game.save.generation == 2 then
      gen2Game = game
    end
    applyFrame()
  end)

  -- ...and again whenever the row moves. Without this the border only
  -- changed on the next boot: Font.drawBox does read Font.BORDER fresh on
  -- every call, so the change is instant once something writes it -- but
  -- nothing did. ManagerState:setOption emits this after storing the value,
  -- which is the moment to write it.
  mod.events:on("mod.options_changed", function(ev)
    if ev and ev.mod == "groovy_palette" and ev.key == "frame" then
      applyFrame()
    end
  end)

  applyFrame()

  -- Read by another mod through mod.find("groovy_palette").exports.
  mod.exports.palettes = function()
    local out = {}
    for _, p in ipairs(ramps.list) do
      out[#out + 1] = { id = p.id, label = p.label,
                        colors = p.colors, motion = p.motion }
    end
    return out
  end

  -- The animation as a pure function of time, so the suite can walk a whole
  -- turn of the wheel and assert the ramp stays legal at every step rather
  -- than sampling whatever second it happened to run in.
  mod.exports.animate = ramps.animate
  mod.exports.recolor = color.recolor
end

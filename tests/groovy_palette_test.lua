-- Standalone: luajit mods/groovy_palette/tests/groovy_palette_test.lua
--
-- The palettes are checked by arithmetic rather than by eye. Thirty of them
-- is far past what anyone will look at carefully, and the failure mode is
-- not "slightly ugly" -- a ramp that does not fall in brightness renders the
-- game inside out, because Game Boy shading IS the brightness order.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local Data = require("src.core.Data")
Data:load()

local PaletteFX = require("src.render.PaletteFX")
local vanillaModes = #PaletteFX.MODES

local DIR = os.getenv("GROOVY_PALETTE_DIR") or "mods/groovy_palette"

-- ------- the second pass: START MENU = off
--
-- Spawned by the main pass at the bottom of this file, because a mod can
-- only be loaded once per process (see the note there). It checks that
-- turning the browser off removes BOTH halves of it and leaves the palettes
-- -- the switch is meant to restore the pre-browser behaviour, not disable
-- the mod.
if os.getenv("GROOVY_PALETTE_BROWSER_OFF") then
  local SaveData = require("src.core.SaveData")
  local realLoadOptions = SaveData.loadOptions
  SaveData.loadOptions = function(fs)
    local opts = realLoadOptions(fs)
    opts.modOptions = opts.modOptions or {}
    opts.modOptions.groovy_palette = { browser = false, advanced = "off" }
    return opts
  end
  local off = T.sdk.loadMod(DIR, { data = Data })
  SaveData.loadOptions = realLoadOptions

  T.eq(#off.errors, 0, "loads clean with the browser off")
  T.check(Data.screens == nil or Data.screens.GroovyPaletteBrowser == nil,
    "START MENU off registers no screen")

  local items = require("src.mods.Runtime").call("ui.start_menu.items",
    function(_, i) return i end, {}, { { label = "POKéDEX" }, { label = "SAVE" } })
  local still = false
  for _, e in ipairs(items) do if e.label == "PALETTE" then still = true end end
  T.check(not still, "and adds no start menu row")

  local colorsRow = { id = "colors", label = "COLORS" }
  require("src.mods.Runtime").call("ui.options.rows",
    function(_, r) return r end, {}, { colorsRow })
  T.check(colorsRow.activate == nil,
    "and leaves the COLORS row exactly as the engine built it")

  T.check(#off.loader.exports.groovy_palette.palettes() >= 25,
    "but the palettes stay -- the switch is the browser, not the mod")

  -- USE ADVANCED = OFF restores the four-shade behaviour of 0.2.0: the
  -- palette replaces ADVANCED rather than riding it
  do
    local first = off.loader.exports.groovy_palette.palettes()[1]
    PaletteFX.setMode(first.id)
    T.check(not PaletteFX.usesGbcPack(),
      "USE ADVANCED off keeps a Groovy palette off the per-tile path")
    -- A forced palette needs a surface to be forced onto: a screen exposing
    -- no SGB zones gets a whole-screen one invented, exactly as CLASSIC
    -- does. Miss this and the palette silently does nothing there.
    local zones = PaletteFX.ensureZones(nil)
    T.check(zones and zones[1] ~= nil,
      "and it forces a whole-screen zone again, as a four-shade mode must")
    T.eq(PaletteFX.darkKey(), "",
      "and bakes under the engine's own cache key")

    -- the exact substitution 0.1.0 shipped, which is what OFF restores
    local got4 = PaletteFX.effectiveColors(PaletteFX.GRAYS)
    T.eq(got4[1][1], first.colors[1][1], "the palette replaces the zone colours outright")
    T.eq(got4[4][3], first.colors[4][3], "including the darkest rung")
  end

  off.release()
  T.finish("groovy_palette (START MENU off)")
  return
end

local run = T.sdk.loadMod(DIR, { data = Data })
T.eq(#run.errors, 0, "loads clean (" .. tostring(run.errors[1]) .. ")")

local exports = run.loader.exports.groovy_palette
T.check(type(exports.palettes) == "function", "the palette list is exported")
local list = exports.palettes()
T.check(#list >= 25, ("ships %d palettes"):format(#list))

-- ------- every palette must be a legal Game Boy ramp

local function luminance(c)
  return 0.2126 * c[1] + 0.7152 * c[2] + 0.0722 * c[3]
end

local seen, broken, flat, wide, longLabel = {}, {}, {}, 0, {}
for _, p in ipairs(list) do
  if seen[p.id] then broken[#broken + 1] = "duplicate id " .. p.id end
  seen[p.id] = true

  if #p.colors ~= 4 then
    broken[#broken + 1] = p.id .. " has " .. #p.colors .. " colours"
  else
    local previous
    for _, c in ipairs(p.colors) do
      if #c ~= 3 then broken[#broken + 1] = p.id .. " has a bad triple" end
      for _, channel in ipairs(c) do
        if channel < 0 or channel > 255 then
          broken[#broken + 1] = p.id .. " channel out of 0..255"
        end
      end
      local L = luminance(c)
      -- STRICTLY falling: two rungs of equal brightness collapse two Game Boy
      -- shades into one and lose a quarter of the picture's detail.
      if previous and L >= previous then
        broken[#broken + 1] = ("%s is not ordered light to dark"):format(p.id)
      end
      previous = L
    end
    local span = luminance(p.colors[1]) - luminance(p.colors[4])
    if span < 120 then
      flat[#flat + 1] = ("%s (span %d)"):format(p.id, span)
    end
  end

  -- The OPTIONS row draws this value beside its label, and every glyph
  -- advances 8 pixels on a 160-wide screen.
  if #p.label > 8 then longLabel[#longLabel + 1] = p.label end
end

T.eq(#broken, 0, "every palette is a legal ramp (" .. table.concat(broken, "; ") .. ")")
T.eq(#flat, 0, "every palette has usable contrast (" .. table.concat(flat, "; ") .. ")")
T.eq(#longLabel, 0, "every label fits 8 glyphs (" .. table.concat(longLabel, ",") .. ")")

-- ------- contrast, judged the way the web judges it
--
-- `span` above is a crude flat-luminance gap; WCAG's relative luminance
-- gamma-corrects each channel back to linear light before weighting it,
-- which is what makes two colours that "look" close in raw RGB read as
-- genuinely close (or genuinely not) to the eye. `contrast` is the ratio
-- the same spec defines: (lighter + 0.05) / (darker + 0.05).
--
-- Two rules, both from that one function:
--
--   paper (index 1) vs ink (index 4): >= 4.5, the web's own AA minimum for
--     body text -- this is the exact pair Chrome.printThrough (Gen 2) and
--     the box text this mod draws in the browser (Gen 1 and Gen 2 alike)
--     put a glyph over.
--   every ADJACENT pair (1-2, 2-3, 3-4): >= 1.3, a floor chosen to be
--     comfortably above "identical" (1.0) without demanding every scheme
--     read like a checkerboard -- a pair below it is two rungs a viewer
--     cannot tell apart once the shade shader has done its job, which is
--     the "does this read as a deliberate scheme" failure named in the
--     mod's own goals.
local function srgbToLinear(v)
  v = v / 255
  if v <= 0.03928 then return v / 12.92 end
  return ((v + 0.055) / 1.055) ^ 2.4
end

local function relLuminance(c)
  return 0.2126 * srgbToLinear(c[1]) + 0.7152 * srgbToLinear(c[2])
       + 0.0722 * srgbToLinear(c[3])
end

local function contrastRatio(a, b)
  local La, Lb = relLuminance(a), relLuminance(b)
  if La < Lb then La, Lb = Lb, La end
  return (La + 0.05) / (Lb + 0.05)
end

local ADJACENT_FLOOR, PAPER_INK_FLOOR = 1.3, 4.5
local weakAdjacent, weakPaperInk = {}, {}
for _, p in ipairs(list) do
  if #p.colors == 4 then
    for i = 1, 3 do
      local ratio = contrastRatio(p.colors[i], p.colors[i + 1])
      if ratio < ADJACENT_FLOOR then
        weakAdjacent[#weakAdjacent + 1] =
          ("%s rung %d-%d (%.2f)"):format(p.id, i, i + 1, ratio)
      end
    end
    local paperInk = contrastRatio(p.colors[1], p.colors[4])
    if paperInk < PAPER_INK_FLOOR then
      weakPaperInk[#weakPaperInk + 1] = ("%s (%.2f)"):format(p.id, paperInk)
    end
  end
end
T.eq(#weakAdjacent, 0,
  "every adjacent rung pair clears WCAG contrast " .. ADJACENT_FLOOR
  .. " (" .. table.concat(weakAdjacent, "; ") .. ")")
T.eq(#weakPaperInk, 0,
  "every paper/ink pair clears the web's AA text minimum " .. PAPER_INK_FLOOR
  .. " (" .. table.concat(weakPaperInk, "; ") .. ")")

-- ------- the engine actually offers them

T.eq(#PaletteFX.MODES, vanillaModes + #list,
  "every palette was appended to the COLORS ladder")
for i = 1, vanillaModes do
  T.check(PaletteFX.MODES[i] ~= nil, "vanilla mode " .. i .. " kept its position")
end
T.eq(PaletteFX.MODES[1], "ogred", "the vanilla ladder still starts where it did")

local sample = list[1]
T.eq(PaletteFX.MODE_LABELS[sample.id], sample.label, "and each carries its label")

-- ------- selecting one actually changes the colours

local before = PaletteFX.mode
PaletteFX.mode = sample.id
local got = PaletteFX.effectiveColors(PaletteFX.GRAYS)

-- What "changes the colours" means depends on which path the palette is
-- on, and that is the point of USE ADVANCED. Riding ADVANCED (the default,
-- when the pack is present) the greys are pulled TOWARD the palette rather
-- than replaced by it -- replacing them is what throws the variety away.
-- The exact-substitution assertions live in the four-shade pass at the
-- bottom of this file, which is where that behaviour now is.
if PaletteFX.gbcPack() then
  T.check(got[1][1] ~= PaletteFX.GRAYS[1][1] or got[1][2] ~= PaletteFX.GRAYS[1][2],
    "the active palette moves the zone colours off the DMG greys")
  local toward = math.abs(got[1][1] - sample.colors[1][1])
                 < math.abs(PaletteFX.GRAYS[1][1] - sample.colors[1][1])
  T.check(toward or got[1][1] == sample.colors[1][1],
    "and moves them toward the palette, not somewhere else")
else
  T.eq(got[1][1], sample.colors[1][1], "the active palette replaces the zone colours")
  T.eq(got[4][3], sample.colors[4][3], "including the darkest rung")
end

-- an unknown mode must fall through untouched: that is what a player sees
-- after disabling this mod with one of its palettes saved
PaletteFX.mode = "a_mode_no_longer_installed"
local fallback = PaletteFX.effectiveColors(PaletteFX.GRAYS)
T.eq(fallback[1][1], PaletteFX.GRAYS[1][1],
  "an uninstalled palette id degrades to the map's own colours")

-- ------- the Gen 2 route: the same palettes, reaching Gold
--
-- src/render/GbcPalette.lua is Gold's own module-level palette switch, the
-- direct equivalent of PaletteFX above, and `GbcPalette.MODES` /
-- `GbcPalette.mode` / `GbcPalette.setMode` are exactly what Gold's own
-- OPTION -> COLOR row reads and writes (src/ui/gen2/OptionsMenu.lua:152-159,
-- the row whose `cycle` calls `GbcPalette.setMode` / `.cycle` and whose
-- `text` calls `GbcPalette.modeLabel`). Asserting against those same
-- functions -- not a private copy of the mod's own state -- is what proves
-- the write actually lands where Gold reads it, rather than merely where
-- this mod remembers it.

local GbcPalette = require("src.render.GbcPalette")
local gen2VanillaModes = 3 -- gbc, dmg, classic (GbcPalette.MODES before this mod)

T.eq(#GbcPalette.MODES, gen2VanillaModes + #list,
  "every palette was appended to Gold's own COLOR ladder too")
T.eq(GbcPalette.MODES[1], "gbc", "Gold's own three modes keep their position")
T.eq(GbcPalette.MODES[2], "dmg", "and their order")
T.eq(GbcPalette.MODES[3], "classic", "all three of them")

T.eq(GbcPalette.MODE_LABELS[sample.id], sample.label,
  "and each carries its label there too")

-- the exact call OPTION -> COLOR's row.text makes
GbcPalette.setMode(sample.id)
T.eq(GbcPalette.modeLabel(), sample.label,
  "GbcPalette.modeLabel -- what the COLOR row actually prints -- sees it")

-- riding: TINT bends Gold's own (richer than four-shade) colours toward the
-- scheme rather than replacing them, exactly like ADVANCED does on Gen 1
local richInput = { { 12, 200, 40 }, { 250, 10, 210 }, { 90, 90, 250 }, { 5, 5, 5 } }
local tinted = GbcPalette.resolve(richInput)
T.check(tinted[1][1] ~= richInput[1][1] or tinted[1][2] ~= richInput[1][2]
        or tinted[1][3] ~= richInput[1][3],
  "TINT (the default) moves Gold's own colours toward the scheme")
T.check(tinted[1][1] ~= sample.colors[1][1] or tinted[1][2] ~= sample.colors[1][2],
  "but does not replace them outright the way OFF does")

-- FULL goes all the way onto the ramp's curve
do
  local loader = run.loader
  loader.modOptions = loader.modOptions or {}
  loader.modOptions.groovy_palette = loader.modOptions.groovy_palette or {}
  loader.modOptions.groovy_palette.advanced = "full"
  local full = GbcPalette.resolve(richInput)
  T.check(full[1][1] ~= tinted[1][1] or full[1][2] ~= tinted[1][2],
    "and FULL really differs from TINT")

  -- OFF is the flat swap: the same four-shade replacement DMG and CLASSIC
  -- already do for their own modes, and the fallback this mod had before
  -- ADVANCED existed at all
  loader.modOptions.groovy_palette.advanced = "off"
  local off = GbcPalette.resolve(richInput)
  T.eq(off[1][1], sample.colors[1][1], "OFF replaces Gold's colours outright")
  T.eq(off[4][3], sample.colors[4][3], "including the darkest rung")

  -- nil colours (GbcPalette.color(nil, n), used when a caller has no
  -- palette to hand) fall to the same flat ramp, matching what DMG_SHADES
  -- already does for an absent palette
  local nilResolved = GbcPalette.resolve(nil)
  T.eq(nilResolved[1][1], sample.colors[1][1],
    "and a nil palette resolves to the scheme's own colours, not a crash")

  loader.modOptions.groovy_palette.advanced = nil
end

-- an unknown mode must fall through untouched here too
GbcPalette.mode = "a_mode_no_longer_installed"
local gen2Fallback = GbcPalette.resolve({ { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 }, { 10, 11, 12 } })
T.eq(gen2Fallback[1][1], 255,
  "an uninstalled palette id degrades to Gold's own DMG fallback, not ours")
T.eq(gen2Fallback[2][1], 170, "the fallback is the hardware's own grey ramp")

GbcPalette.setMode("gbc")

-- ------- the live browser
--
-- The point of the screen is that it is NOT opaque: the states beneath keep
-- drawing, colorisation runs at composite time on the finished frame, and
-- so moving the cursor recolours the actual game rather than a swatch.

local Runtime = require("src.mods.Runtime")
local factory = Data.screens and Data.screens.GroovyPaletteBrowser
T.check(factory ~= nil, "the browser screen is registered")

-- it is reachable from the start menu
local startOut = Runtime.call("ui.start_menu.items", function(_, i) return i end,
  {}, { { label = "POKéDEX" }, { label = "SAVE" } })
local row
for _, e in ipairs(startOut) do if e.label == "PALETTE" then row = e end end
T.check(row ~= nil, "a PALETTE row is added to the start menu")

-- and selecting it must reach the screen. The row could carry a wrong id or
-- a wrong push and the assertion above would still pass, which is the same
-- class of hole as a registered screen that never opens.
do
  local Screens = require("src.ui.Screens")
  local pushed
  local realPush = Screens.push
  Screens.push = function(_, id) pushed = id end
  pcall(row.onSelect)
  Screens.push = realPush
  T.eq(pushed, "GroovyPaletteBrowser", "and selecting it opens the browser")
end

-- ------- and from the COLORS row, which is where a player actually is
--
-- An options row may carry activate = fn(game), which OptionsMenu calls on
-- A. The engine's own COLORS row has none, so pressing A there did nothing
-- -- and choosing a colour from a menu covering the game is choosing it
-- blind. This attaches one.
do
  local Screens = require("src.ui.Screens")
  local colorsRow = { id = "colors", label = "COLORS",
                      step = function() return true end }
  local otherRow = { id = "tilt", label = "TILT" }
  local out = Runtime.call("ui.options.rows", function(_, r) return r end,
    {}, { colorsRow, otherRow })

  T.check(type(colorsRow.activate) == "function",
    "the COLORS row gains an activate, so A does something there")
  T.check(otherRow.activate == nil, "and no other row is touched")
  T.check(colorsRow.step ~= nil, "while COLORS still steps with left/right")

  local pushed
  local realPush = Screens.push
  Screens.push = function(_, id) pushed = id end
  pcall(colorsRow.activate, {})
  Screens.push = realPush
  T.eq(pushed, "GroovyPaletteBrowser", "and A opens the preview")

  -- a row another mod already claimed is left alone
  local taken = { id = "colors", activate = function() end }
  local mine = taken.activate
  Runtime.call("ui.options.rows", function(_, r) return r end, {}, { taken })
  T.check(taken.activate == mine, "an activate another mod set is not stolen")
end

-- ------- and Gold's own COLOR row -- a different id, a different generation
--
-- Gen 2's OPTION screen spells the row "color" (src/ui/gen2/OptionsMenu.lua
-- :152), not "colors", so the hook has to tell the two apart by
-- game.save.generation rather than attach to both blindly -- a Gen 1 row
-- named "color" by some other mod must not be mistaken for Gold's, and vice
-- versa.
do
  local Screens = require("src.ui.Screens")
  local gen2Game = { save = { generation = 2 } }
  local colorRow = { id = "color", label = "COLOR" }
  local colorsRow = { id = "colors", label = "COLORS" }
  Runtime.call("ui.options.rows", function(_, r) return r end,
    gen2Game, { colorRow, colorsRow })

  T.check(type(colorRow.activate) == "function",
    "on a Gen 2 game, the COLOR row gains an activate")
  T.check(colorsRow.activate == nil,
    "and the Gen 1-shaped id is left alone even if it were present")

  local pushed
  local realPush = Screens.push
  Screens.push = function(_, id) pushed = id end
  pcall(colorRow.activate, gen2Game)
  Screens.push = realPush
  T.eq(pushed, "GroovyPaletteBrowser", "and it opens the same browser screen")
end

PaletteFX.setMode("gbc")
local pressed, closed = {}, false
local game = {
  data = Data,
  save = { options = { colors = "gbc" } },
  stack = { pop = function() closed = true end },
  input = { wasPressed = function(_, k) return pressed[k] end },
}

local browser = factory.new(game)
T.eq(browser.isOpaque, false, "the screen is NOT opaque, so the game draws behind it")

-- scrolling applies live, and writes the option as it goes: several parts of
-- the engine read save.options.colors rather than PaletteFX.mode
pressed = { down = true }; browser:update()
T.check(PaletteFX.mode ~= "gbc", "moving the cursor changes the live palette")

-- left/right is what the player asked for and what the COLORS row uses, so
-- it has to walk the list too -- and in the same directions
-- self-contained: it drives the palette as a side effect, and the
-- assertions after this one depend on where the one above left it
do
  local wasMode = PaletteFX.mode
  local wasOption = game.save.options.colors

  local probe = factory.new(game)
  local start = probe.index
  pressed = { right = true }; probe:update()
  local afterRight = probe.index
  pressed = { left = true }; probe:update()
  T.check(afterRight ~= start, "RIGHT walks the list")
  T.eq(probe.index, start, "and LEFT walks back the same step")
  pressed = { down = true }; probe:update()
  T.eq(probe.index, afterRight, "DOWN still agrees with RIGHT")

  PaletteFX.setMode(wasMode)
  game.save.options.colors = wasOption
end
pressed = { down = true }
T.eq(game.save.options.colors, PaletteFX.mode, "and the saved option follows it")
local previewed = PaletteFX.mode

-- B restores BOTH, or a cancelled browse silently becomes a choice
pressed = { b = true }; browser:update()
T.eq(PaletteFX.mode, "gbc", "B restores the palette that was active on entry")
T.eq(game.save.options.colors, "gbc", "and the saved option with it")
T.check(closed, "and closes")

-- A keeps what is on screen
PaletteFX.setMode("gbc")
game.save.options.colors = "gbc"
closed = false
browser = factory.new(game)
pressed = { down = true }; browser:update()
pressed = { a = true }; browser:update()
T.eq(PaletteFX.mode, previewed, "A keeps the previewed palette")
T.eq(game.save.options.colors, previewed, "and leaves it saved")
T.check(closed, "and closes")

-- ------- the same browser, driving Gold's ladder instead
--
-- newBrowser picks its backend off game.save.generation, so this is the
-- same screen factory as above -- not a second implementation that could
-- drift from it -- pointed at a save shaped like Gold's.
do
  GbcPalette.setMode("gbc")
  local gen2Pressed, gen2Closed = {}, false
  local gen2Game = {
    data = Data,
    save = { generation = 2, options = { color = "gbc" } },
    stack = { pop = function() gen2Closed = true end },
    input = { wasPressed = function(_, k) return gen2Pressed[k] end },
  }

  local gen2Browser = factory.new(gen2Game)
  T.eq(gen2Browser.isOpaque, false, "not opaque here either")

  gen2Pressed = { down = true }; gen2Browser:update()
  T.check(GbcPalette.mode ~= "gbc",
    "moving the cursor drives GbcPalette.mode, not PaletteFX.mode")
  T.check(PaletteFX.mode == "gbc" or PaletteFX.mode == previewed,
    "and leaves Gen 1's own mode alone")
  T.eq(gen2Game.save.options.color, GbcPalette.mode,
    "the saved option follows it, under Gen 2's own key")

  gen2Pressed = { b = true }; gen2Browser:update()
  T.eq(GbcPalette.mode, "gbc", "B restores Gold's palette")
  T.eq(gen2Game.save.options.color, "gbc", "and the saved option with it")
  T.check(gen2Closed, "and closes")
end

-- A custom palette from the engine's own picker outranks every mode, so the
-- browser has to lift it to preview anything, and hand it back on B.
for _, case in ipairs({ { PaletteFX, "colors" }, { GbcPalette, "color", 2 } }) do
  local backend, key, generation = case[1], case[2], case[3]
  local ramp = { { 1, 1, 1 }, { 2, 2, 2 }, { 3, 3, 3 }, { 4, 4, 4 } }
  local held, writes = {}, 0
  local g = {
    data = Data,
    save = { generation = generation, options = { [key] = "gbc", palette = "m:test" } },
    stack = { pop = function() end },
    input = { wasPressed = function(_, k) return held[k] end },
    writeOptions = function() writes = writes + 1 end,
  }
  backend.setMode("gbc")
  backend.setCustomRamp(ramp)
  local b = factory.new(g)
  held = { down = true }; b:update()
  T.check(backend.customRamp == nil, key .. ": previewing lifts the custom palette")
  T.eq(g.save.options.palette, "", key .. ": and the option that would restore it")
  held = { b = true }; b:update()
  T.check(backend.customRamp == ramp, key .. ": B puts the custom palette back")
  T.eq(g.save.options.palette, "m:test", key .. ": and its option")
  T.eq(writes, 0, key .. ": a cancelled browse writes nothing")

  b = factory.new(g)
  held = { down = true }; b:update()
  held = { a = true }; b:update()
  T.eq(writes, 1, key .. ": A writes the options file")
  backend.setCustomRamp(nil)
  backend.setMode("gbc")
end

-- USE ADVANCED and MOTION change colours that are already baked, under a mode
-- that stays the same: the bakes have to go, on both generations.
do
  local SpriteRenderer = require("src.render.SpriteRenderer")
  local loader = run.loader
  local realInvalidate, realGame = SpriteRenderer.invalidate, loader.game
  local sprites, maps = 0, 0
  SpriteRenderer.invalidate = function() sprites = sprites + 1 end
  loader.game = { world = { fadeRemapCache = {}, dropBakes = function() maps = maps + 1 end } }
  local function change(key)
    sprites, maps = 0, 0
    loader.events:emit("mod.options_changed", { mod = "groovy_palette", key = key })
  end

  PaletteFX.setMode(sample.id)
  change("advanced")
  T.eq(sprites, 1, "USE ADVANCED drops Gen 1's baked sprites")
  T.eq(PaletteFX.mode, sample.id, "and keeps the palette")
  T.eq(maps, 0, "without touching Gold, which is not on one of ours")
  PaletteFX.setMode("gbc")

  GbcPalette.setMode(sample.id)
  for _, key in ipairs({ "advanced", "motion" }) do
    change(key)
    T.eq(sprites, 1, key .. " drops Gold's baked sprites")
    T.eq(maps, 1, key .. " drops Gold's baked maps")
    T.check(loader.game.world.fadeRemapCache == nil, key .. " drops Gold's fade table")
  end
  change("frame")
  T.eq(sprites + maps, 0, "a frame rebakes nothing")
  GbcPalette.setMode("gbc")
  change("advanced")
  T.eq(sprites + maps, 0, "nor does an engine mode")

  SpriteRenderer.invalidate, loader.game = realInvalidate, realGame
end

-- A standing screen asks for the same colours every frame: it must get the same
-- table back, and a new one as soon as the palette or the source moves.
do
  local source = { { 200, 220, 90 }, { 120, 160, 60 }, { 60, 80, 120 }, { 8, 8, 8 } }
  GbcPalette.setMode(sample.id)
  local first = GbcPalette.resolve(source)
  T.check(GbcPalette.resolve(source) == first, "an unchanged palette is not rebuilt per frame")
  GbcPalette.setMode(list[2].id)
  local other = GbcPalette.resolve(source)
  T.check(other ~= first and other[2][1] ~= first[2][1], "another palette is not served the first one's")
  GbcPalette.setMode(sample.id)
  source[1][1] = 20
  local edited = GbcPalette.resolve(source)
  T.check(edited[1][1] ~= first[1][1] or edited[1][2] ~= first[1][2]
    or edited[1][3] ~= first[1][3], "nor is a source edited in place")
  GbcPalette.setMode("gbc")
end

-- the label box must fit the 160px screen, in the worst case
local Font = require("src.render.Font"); Font.load(Data)
local realDraw, realBox = Font.draw, Font.drawBox
local widest, worst = 0, ""
Font.draw = function(text, x)
  local w = x + Font.width(text)
  if w > widest then widest, worst = w, text end
end
Font.drawBox = function() end
PaletteFX.setMode(PaletteFX.MODES[#PaletteFX.MODES])
browser = factory.new(game)
browser:draw()
browser.index = #PaletteFX.MODES
browser:draw()
Font.draw, Font.drawBox = realDraw, realBox
T.check(widest <= 160,
  ("the browser box fits the screen (widest %d: %q)"):format(widest, worst))

-- ------- riding ADVANCED
--
-- The whole point of the option: a Groovy palette used to REPLACE the
-- richest colorization the engine has with four shades. These assert it
-- now rides it instead -- and count the colours, because "it looks more
-- colourful" is not something a test can be trusted to feel.

do
  local pack = PaletteFX.gbcPack()
  if not pack then
    T.check(true, "no pokered-gbc pack here, ADVANCED checks skipped")
  else
    local tileset = next(pack.world.groupColors)
    local groovy = exports.palettes()[1].id

    local function distinct(groups)
      local seen, n = {}, 0
      for _, palette in ipairs(groups) do
        for _, c in ipairs(palette) do
          local k = ("%d,%d,%d"):format(c[1], c[2], c[3])
          if not seen[k] then seen[k] = true; n = n + 1 end
        end
      end
      return n
    end

    -- the baseline ADVANCED itself resolves
    PaletteFX.setMode("redpp")
    local vanilla = PaletteFX.worldGroupColors(Data, tileset, nil, nil)
    T.check(vanilla ~= nil and #vanilla == 8,
      "ADVANCED resolves eight background palettes at once")
    local vanillaCount = distinct(vanilla)
    T.check(vanillaCount > 4,
      ("and more than four colours in them (%d)"):format(vanillaCount))

    -- a Groovy palette must now take that same path...
    PaletteFX.setMode(groovy)
    T.check(PaletteFX.usesGbcPack(),
      "a Groovy palette takes the ADVANCED path while USE ADVANCED is on")

    -- ...and keep the variety rather than flattening it to four
    local ridden = PaletteFX.worldGroupColors(Data, tileset, nil, nil)
    T.eq(#ridden, 8, "still eight palettes")
    local riddenCount = distinct(ridden)
    T.check(riddenCount > 4,
      ("the palette keeps ADVANCED's variety (%d colours, not 4)"):format(riddenCount))

    -- and it must actually be RECOLOURED, not passed through untouched
    local changed = false
    for i, palette in ipairs(ridden) do
      for j, c in ipairs(palette) do
        local v = vanilla[i][j]
        if c[1] ~= v[1] or c[2] ~= v[2] or c[3] ~= v[3] then changed = true end
      end
    end
    T.check(changed, "and it is recoloured, not merely passed through")

    -- the bake cache must not serve one palette's atlas for another
    local keyA = PaletteFX.darkKey()
    PaletteFX.setMode(exports.palettes()[2].id)
    T.check(PaletteFX.darkKey() ~= keyA,
      "two palettes bake under different cache keys")

    -- The engine asks for LIT colours when it applies a fade's own shades to
    -- them. Losing that argument darkens a cave twice, on its modes and ours.
    for _, mode in ipairs({ "redpp", groovy }) do
      PaletteFX.setMode(mode)
      PaletteFX.setDarkWorld(false)
      local bright = PaletteFX.worldGroupColors(Data, tileset, nil, nil)
      PaletteFX.setDarkWorld(true)
      local lit = PaletteFX.worldGroupColors(Data, tileset, nil, nil, true)
      local dark = PaletteFX.worldGroupColors(Data, tileset, nil, nil)
      PaletteFX.setDarkWorld(false)
      T.same(lit, bright, mode .. ": lit colours in a dark cave stay lit")
      T.check(dark[1][1][1] ~= bright[1][1][1], mode .. ": and unlit ones go dark")
    end

    -- USE ADVANCED = OFF is checked in the second pass below, where the
    -- option can actually be stored off before the mod loads
  end
end

-- ------- the frames
--
-- A border is six font glyphs. These check the whole chain: the page is
-- registered, the codes RESOLVE to real glyphs on it (a code pointing past
-- the sheet draws nothing and reports no error), the border table is
-- actually repointed, and GAME BOY puts the engine's own six back.

do
  local Font = require("src.render.Font")
  local api = run.loader.exports.groovy_palette

  T.check(type(api.frameCodes) == "function", "the frame surface is exported")

  local page = Data.font and Data.font.pages and Data.font.pages.groovy_frames
  T.check(page ~= nil, "the frame glyph page is registered")
  T.eq(page and page.base, 0x200, "at the base the codes are computed from")

  -- every frame's six codes must land ON the sheet. The page is 6 glyphs
  -- per row and one row per frame, so the last code of the last frame is
  -- the last glyph -- an off-by-one here draws an empty box and says
  -- nothing about it.
  local names = { "thin", "double", "triple", "thick",
                  "wide", "dash", "beads", "track" }
  local highest = 0
  for _, name in ipairs(names) do
    local codes = api.frameCodes(name)
    T.check(codes ~= nil, name .. " resolves to a set of codes")
    if codes then
      for _, key in ipairs({ "tl", "h", "tr", "v", "bl", "br" }) do
        T.check(codes[key] ~= nil, name .. " defines " .. key)
        if codes[key] and codes[key] > highest then highest = codes[key] end
      end
    end
  end

  -- The sheet's own size is the authority on how many glyphs exist, and it
  -- is read from the PNG header rather than through Assets -- a stubbed
  -- love returns a placeholder image whose dimensions prove nothing, which
  -- is how the first version of this check passed while testing nothing.
  local f = io.open(page.image, "rb")
  T.check(f ~= nil, "the frame sheet is where the manifest says it is")
  if f then
    local header = f:read(24)
    f:close()
    local function be32(s, at)
      local a, b, c, d = s:byte(at, at + 3)
      return ((a * 256 + b) * 256 + c) * 256 + d
    end
    T.eq(header:sub(2, 4), "PNG", "and it is a PNG")
    local w, h = be32(header, 17), be32(header, 21)
    local glyphs = (w / 8) * (h / 8)
    T.eq(highest - 0x200 + 1, glyphs,
      ("every code lands on the sheet (%d codes, %dx%d = %d glyphs)")
        :format(highest - 0x200 + 1, w, h, glyphs))
  end

  T.check(api.frameCodes("gb") == nil, "GAME BOY is not one of ours")

  -- and the border table must actually move
  local vanillaTl = Font.DEFAULT_BORDER.tl
  local codes = api.frameCodes("double")
  for key, code in pairs(codes) do Font.BORDER[key] = code end
  T.check(Font.BORDER.tl ~= vanillaTl, "pointing the border elsewhere takes")
  for key, code in pairs(Font.DEFAULT_BORDER) do Font.BORDER[key] = code end
  T.eq(Font.BORDER.tl, vanillaTl, "and GAME BOY restores the engine's own")

  -- ------- and it must not need a reboot
  --
  -- 0.4.0 applied the frame at load and on game.ready and nowhere else, so
  -- choosing one did nothing until the next launch. Font.drawBox reads
  -- Font.BORDER fresh every call, so the only thing missing was somebody
  -- writing it when the row moved.
  --
  -- Driven through the loader's own bus with the event ManagerState:setOption
  -- emits, rather than by calling applyFrame directly -- calling it directly
  -- would have passed in 0.4.0 too.
  do
    local loader = run.loader
    local function choose(value)
      loader.modOptions = loader.modOptions or {}
      loader.modOptions.groovy_palette = loader.modOptions.groovy_palette or {}
      loader.modOptions.groovy_palette.frame = value
      loader.events:emit("mod.options_changed",
        { mod = "groovy_palette", key = "frame", value = value })
    end

    choose("thick")
    T.eq(Font.BORDER.tl, api.frameCodes("thick").tl,
      "choosing a frame applies it immediately, without a restart")

    choose("beads")
    T.eq(Font.BORDER.tl, api.frameCodes("beads").tl,
      "and again when it changes to another")

    choose("gb")
    T.eq(Font.BORDER.tl, vanillaTl, "and GAME BOY comes back live too")

    -- someone else's option must not drag the border around
    choose("double")
    loader.events:emit("mod.options_changed",
      { mod = "some_other_mod", key = "frame", value = "gb" })
    T.eq(Font.BORDER.tl, api.frameCodes("double").tl,
      "another mod's option change is ignored")

    loader.modOptions.groovy_palette.frame = nil
    for key, code in pairs(Font.DEFAULT_BORDER) do Font.BORDER[key] = code end
  end

  -- ------- which other rows are live, checked rather than assumed
  --
  -- USE ADVANCED is read on every colour lookup rather than cached at load,
  -- so it should need no restart either. PACKS and START MENU genuinely do:
  -- one builds the MODES array and the other registers a screen and a menu
  -- row, both of which happen once. Asserting that here keeps the README
  -- honest if any of them ever changes.
  if PaletteFX.gbcPack() then
    local loader = run.loader
    loader.modOptions = loader.modOptions or {}
    loader.modOptions.groovy_palette = loader.modOptions.groovy_palette or {}
    local store = loader.modOptions.groovy_palette

    PaletteFX.setMode(exports.palettes()[1].id)
    store.advanced = "tint"
    local tinted = PaletteFX.worldGroupColors(Data, next(PaletteFX.gbcPack().world.groupColors), nil, nil)
    store.advanced = "off"
    T.check(not PaletteFX.usesGbcPack(),
      "USE ADVANCED takes effect without a restart")
    store.advanced = "full"
    local full = PaletteFX.worldGroupColors(Data, next(PaletteFX.gbcPack().world.groupColors), nil, nil)
    T.check(tinted[1][2][1] ~= full[1][2][1],
      "and TINT and FULL really differ")
    store.advanced = nil
  end
end

-- ------- the wash: what 0.8.0 exists to stop
--
-- 0.7.0's recolour blended toward `rampAt`'s answer in straight RGB, and
-- `rampAt` answers with ONE colour per luminance. So two sources of equal
-- brightness and opposite hue -- Gold's grass and its roofs, the pair this
-- was actually reported on -- were handed the same target and converged
-- toward it, closing the gap between them by the blend amount. Thirty-two
-- colours on screen collapsed toward one.
--
-- The property being defended is therefore not "the colours changed" (the
-- broken version changed them too) but "the colours are still TOLD APART".
-- That is measurable: the hue angle between two sources, before and after.
do
  local function hueOf(c)
    local r, g, b = c[1] / 255, c[2] / 255, c[3] / 255
    local max, min = math.max(r, g, b), math.min(r, g, b)
    local span = max - min
    if span == 0 then return nil end
    local h
    if max == r then h = (g - b) / span % 6
    elseif max == g then h = (b - r) / span + 2
    else h = (r - g) / span + 4 end
    return h / 6
  end

  -- shortest way round the wheel: 0 is identical, 0.5 is opposite
  local function hueApart(a, b)
    local ha, hb = hueOf(a), hueOf(b)
    if not (ha and hb) then return 0 end
    local d = math.abs(ha - hb) % 1
    return math.min(d, 1 - d)
  end

  local cherry = { { 255, 225, 225 }, { 235, 90, 90 }, { 150, 25, 45 }, { 40, 5, 15 } }
  local grass, roof = { 60, 180, 60 }, { 190, 70, 60 }
  local apart = hueApart(grass, roof)
  T.check(apart > 0.3, "the fixture pair really is far apart to begin with")

  -- TINT, the default, against a ramp with about as strong a hue as this mod
  -- ships. Keeping most of the separation is the whole fix.
  local tintG = exports.recolor(grass, cherry, 0.55, false)
  local tintR = exports.recolor(roof, cherry, 0.55, false)
  T.check(hueApart(tintG, tintR) > apart * 0.75,
    ("TINT keeps the hues apart (%.3f of %.3f)")
      :format(hueApart(tintG, tintR), apart))

  -- and it is not merely leaving them alone: a green under a red scheme has
  -- to have moved, or the palette would not read as a palette
  T.check(tintG[1] ~= grass[1] or tintG[2] ~= grass[2] or tintG[3] ~= grass[3],
    "while still recolouring them")

  -- FULL is the setting whose promise IS the collapse, so it must still
  -- collapse -- otherwise the two settings are one setting
  local fullG = exports.recolor(grass, cherry, 1.0, true)
  local fullR = exports.recolor(roof, cherry, 1.0, true)
  T.check(hueApart(fullG, fullR) < apart * 0.5,
    ("FULL still collapses them onto the ramp (%.3f of %.3f)")
      :format(hueApart(fullG, fullR), apart))

  -- a grey source has no hue worth keeping, so it takes the scheme's outright
  -- -- this is what stops the fix above turning the mod into a faint wash
  local grey = exports.recolor({ 128, 128, 128 }, cherry, 0.55, false)
  T.check(hueOf(grey) ~= nil, "a grey source picks the scheme's hue up")
end

-- ------- the moving palettes stay legal for the whole turn
--
-- RAINBOW and ACID are functions of the clock, so "the ramp is a legal ramp"
-- stops being one assertion and becomes one per frame. `animate(id, t)` is
-- exported as a pure function of t precisely so this can walk a full turn of
-- the wheel instead of sampling whichever second the suite happened to run
-- in -- forty-eight seconds at 20ms, which is several times round.
--
-- The rule at risk is the one the whole file is built on. Holding HSV's
-- "value" fixed would NOT have kept it: value is the largest channel, and a
-- blue at value 1.0 is darker to the eye than a yellow at 0.8, so four rungs
-- rotating at constant value cross over somewhere in the turn. lib/ramps.lua
-- moves them at constant LUMINANCE instead, and this is what proves it.
do
  local moving = {}
  for _, p in ipairs(list) do
    if p.motion then moving[#moving + 1] = p end
  end
  T.check(#moving >= 2, "the pack ships at least a cycling and a random one")

  local outOfOrder, thin, ranged = {}, {}, true
  local movedAt = {}
  for _, p in ipairs(moving) do
    local still = exports.animate(p.id, 0)
    for step = 0, 2400 do
      local t = step * 0.02
      local ramp = exports.animate(p.id, t)
      for i = 1, 4 do
        for _, channel in ipairs(ramp[i]) do
          if channel < 0 or channel > 255 then ranged = false end
        end
      end
      for i = 1, 3 do
        if luminance(ramp[i]) <= luminance(ramp[i + 1]) then
          outOfOrder[#outOfOrder + 1] = ("%s at t=%.2f rung %d"):format(p.id, t, i)
        end
        if contrastRatio(ramp[i], ramp[i + 1]) < ADJACENT_FLOOR then
          thin[#thin + 1] = ("%s at t=%.2f rungs %d-%d (%.2f)")
            :format(p.id, t, i, i + 1, contrastRatio(ramp[i], ramp[i + 1]))
        end
      end
      if contrastRatio(ramp[1], ramp[4]) < PAPER_INK_FLOOR then
        thin[#thin + 1] = ("%s at t=%.2f paper/ink"):format(p.id, t)
      end
      if ramp[2][1] ~= still[2][1] or ramp[2][2] ~= still[2][2] then
        movedAt[p.id] = true
      end
    end
  end

  T.eq(#outOfOrder, 0, "a moving ramp never stops falling in brightness ("
    .. table.concat(outOfOrder, "; ", 1, math.min(#outOfOrder, 3)) .. ")")
  T.eq(#thin, 0, "and never drops below the contrast floors ("
    .. table.concat(thin, "; ", 1, math.min(#thin, 3)) .. ")")
  T.check(ranged, "and stays inside 0..255")
  for _, p in ipairs(moving) do
    T.check(movedAt[p.id], p.id .. " actually moves")
  end

  -- t is the only input: the same instant must give the same colours, or a
  -- palette applied twice in one frame (world, then a menu over it) would
  -- disagree with itself
  local a = exports.animate(moving[1].id, 3.25)
  local b = exports.animate(moving[1].id, 3.25)
  T.eq(a[1][1], b[1][1], "the animation is a function of t and nothing else")
  T.eq(a[3][3], b[3][3], "on every rung")

  -- a palette that does not move answers with its own table, untouched
  local stillOne
  for _, p in ipairs(list) do if not p.motion then stillOne = p; break end end
  local frozen = exports.animate(stillOne.id, 9.5)
  T.eq(frozen[1][1], stillOne.colors[1][1],
    "a still palette ignores the clock")
end

-- ------- and a moving palette never lands on a path that BAKES
--
-- This is the performance contract, and it is invisible until it is broken:
-- the ADVANCED path caches an atlas per tileset under PaletteFX.darkKey, so
-- a colour that changes every frame would rebuild every one of them every
-- frame. Refusing the path is what keeps the animation a shader uniform.
do
  local mover
  for _, p in ipairs(list) do if p.motion then mover = p; break end end
  PaletteFX.setMode(mover.id)
  T.check(not PaletteFX.usesGbcPack(),
    "a moving palette stays off the per-tile path, whatever USE ADVANCED says")
  T.eq(PaletteFX.darkKey(), "",
    "and bakes under the engine's own cache key, so nothing is invalidated")

  -- on Gold the same rule, reached the other way: the frame renders in DMG
  -- greys (one stable bake) and the colour arrives in the present pass
  GbcPalette.setMode(mover.id)
  local resolved = GbcPalette.resolve({ { 12, 200, 40 }, { 250, 10, 210 },
                                        { 90, 90, 250 }, { 5, 5, 5 } })
  T.eq(resolved[1][1], 255, "on Gold a moving palette hands the frame to DMG")
  T.eq(resolved[2][1], 170, "the hardware's own grey ramp, unchanged")

  local present = GbcPalette.presentColors()
  T.check(present ~= nil,
    "and asks for a whole-screen present pass, the way CLASSIC does")
  T.eq(#present, 4, "which is an ordinary four-colour ramp")

  -- a still palette must NOT take that pass: it has already coloured each of
  -- Gold's eight groups separately, and a whole-screen ramp on top would
  -- flatten exactly the distinctions it just preserved
  GbcPalette.setMode(sample.id)
  T.check(GbcPalette.presentColors() == nil,
    "a still palette leaves the present pass alone")
  GbcPalette.setMode("gbc")
  PaletteFX.setMode("gbc")
end

-- ------- the frames, on the generation that already had some
--
-- Gold ships eight frames and a row to pick them; this mod shipped eight more
-- and a second row, and the second row silently won -- `pageFor` only sends
-- $79-$7e to Gold's frame sheet (src/render/Font.lua:245-250) and this mod's
-- codes are not among them. One ladder of sixteen is the fix.
do
  local Font = require("src.render.Font")

  T.eq(exports.goldFrameCount, 16, "Gold's ladder is its eight plus these eight")

  exports.applyGoldFrame(3)
  T.eq(Font.BORDER.tl, Font.DEFAULT_BORDER.tl,
    "1..8 hands the border codes back to Gold's own sheet")
  T.eq(Font.frameIndex(), 3, "and selects the frame the player asked for")

  exports.applyGoldFrame(9)
  T.eq(Font.BORDER.tl, 0x200, "9..16 points the six slots at this mod's page")
  T.check(Font.BORDER.br == 0x205, "all six of them")

  -- out of range is a saved value from a version that shipped more frames,
  -- or a corrupt one; either way it has to land somewhere drawable
  exports.applyGoldFrame(99)
  T.eq(Font.BORDER.tl, Font.DEFAULT_BORDER.tl, "an impossible index falls back")

  -- and the row itself: Gold's carries no id, only `frame = true`
  local gen2Game = { save = { generation = 2 }, options = { frame = 8 } }
  local frameRow = { label = "FRAME", key = "frame", frame = true }
  Runtime.call("ui.options.rows", function(_, r) return r end,
    gen2Game, { frameRow })
  T.check(type(frameRow.step) == "function",
    "Gold's FRAME row gains a step, which its menu checks before `frame`")

  frameRow.step(gen2Game, 1)
  T.eq(gen2Game.options.frame, 9,
    "stepping past Gold's eighth reaches this mod's first")
  T.eq(Font.BORDER.tl, 0x200, "and the border follows immediately")

  gen2Game.options.frame = 16
  frameRow.step(gen2Game, 1)
  T.eq(gen2Game.options.frame, 1, "the sixteenth wraps back to Gold's first")

  -- a Gen 1 game has no such row, and must not grow one
  local gen1Row = { label = "FRAME", key = "frame", frame = true }
  Runtime.call("ui.options.rows", function(_, r) return r end,
    { save = { generation = 1 } }, { gen1Row })
  T.check(gen1Row.step == nil, "and Gen 1 is left entirely alone")

  exports.applyGoldFrame(1)
end

-- ------- SHUFFLE: a random palette on screen, the saved one left alone
do
  local loader = run.loader
  loader.modOptions = loader.modOptions or {}
  loader.modOptions.groovy_palette = loader.modOptions.groovy_palette or {}
  local function shuffle(on)
    loader.modOptions.groovy_palette.shuffle = on
    loader.events:emit("mod.options_changed",
      { mod = "groovy_palette", key = "shuffle", value = on })
  end

  -- a fixed draw: the fifth palette, out of all of them
  local realLove, asked = love, nil
  love = setmetatable({ math = { random = function(n) asked = n; return 5 end } },
    { __index = realLove })
  local pick = list[5].id

  for _, case in ipairs({ { PaletteFX, "colors", "Gen 1" }, { GbcPalette, "color", "Gold" } }) do
    local module, key, name = case[1], case[2], case[3]
    local options = { [key] = "classic", palette = "" }

    module.applyOptions(options)
    T.eq(module.mode, "classic", name .. ": SHUFFLE is off by default")

    shuffle(true)
    T.eq(module.mode, pick, name .. ": SHUFFLE puts the drawn palette on screen")
    T.eq(options[key], "classic", name .. ": and leaves the saved one alone")
    module.applyOptions(options)
    T.eq(module.mode, pick, name .. ": CONTINUE keeps the same draw")

    shuffle(false)
    T.eq(module.mode, "classic", name .. ": off brings the saved palette back")

    shuffle(true)
    module.setMode("classic")
    module.applyOptions(options)
    T.eq(module.mode, "classic", name .. ": a manual choice wins, even the saved palette")
    shuffle(false)

    -- a custom ramp is painted over any mode
    shuffle(true)
    T.eq(module.customRamp, nil, name .. ": no custom ramp hides the draw")
    module.setCustomRamp(list[1].colors)
    module.applyOptions(options)
    T.eq(module.mode, "classic", name .. ": choosing a custom ramp counts as a choice")
    shuffle(false)
  end
  T.eq(asked, #list, "the draw is over every palette on offer")

  local options = { colors = "classic", palette = "" }
  PaletteFX.applyOptions(options)
  shuffle(true)
  local opened
  Data.screens.PaletteScreen = { new = function() opened = PaletteFX.mode; return {} end }
  require("src.ui.Screens").push({ data = Data, stack = { push = function() end } }, "PaletteScreen")
  Data.screens.PaletteScreen = nil
  T.eq(opened, "classic", "the engine's palette screen opens on the saved palette")
  PaletteFX.applyOptions(options)
  T.eq(PaletteFX.mode, "classic", "and the draw does not come back over it")

  shuffle(nil)
  love = realLove
  PaletteFX.applyOptions({})
  GbcPalette.applyOptions({})
end

PaletteFX.mode = before
run.release()

-- ------- the mod's own files
--
-- `require` resolves against the engine, never against the mod: one for a file
-- of ours would leave the mod dead in the game. So every file goes
-- through mod:read, and one that is missing or broken must stop the load.
-- Last, because each partial load leaves its wrappers on the engine's modules.
do
  local function slurp(path)
    local f = assert(io.open(DIR .. "/" .. path, "rb"))
    local text = f:read("*a")
    f:close()
    return text
  end

  local files = { "main.lua" }
  local ls = assert(io.popen(("ls %q"):format(DIR .. "/lib")))
  for name in ls:lines() do files[#files + 1] = "lib/" .. name end
  ls:close()
  T.check(#files > 1, "lib/ has files in it")

  local entry = slurp("main.lua")
  for _, file in ipairs(files) do
    for name in slurp(file):gmatch("require%s*%(?%s*[\"']([^\"']+)") do
      T.check(name:match("^src%."), ("%s requires only engine modules (%s)"):format(file, name))
    end
    local lib = file:match("^lib/(.+)%.lua$")
    if lib then
      T.check(entry:find(('lib("%s")'):format(lib), 1, true), file .. " is loaded by main.lua")
      -- the entry on its own, with a loader that cannot serve this one file
      for _, broken in ipairs({ false, "return (" }) do
        local stub = setmetatable({}, { __index = function() return function() end end })
        local content = setmetatable({}, { __index = function() return stub end })
        local ok, err = pcall(assert(loadfile(DIR .. "/main.lua"))(), {
          path = DIR, exports = {}, options = stub, hooks = stub, events = stub,
          assets = stub, content = content,
          read = function(_, path)
            if path == file then return broken or nil end
            return slurp(path)
          end })
        T.check(not ok and tostring(err):find(file, 1, true),
          ("%s %s stops the load and is named"):format(file, broken and "broken" or "missing"))
      end
    end
  end
end

-- ------- START MENU = off puts it back exactly as it was
--
-- The switch needs its own check: an option nothing asserts is an
-- option that can quietly stop working.
--
-- This needs a SECOND process, not a second loadMod. The loader's Builtins
-- pass registers vanilla content into the data target, and Data.statuses is
-- empty until it does -- so a second load in the same process finds the five
-- statuses the first one created and dies with "already registered: FRZ".
-- One mod load per process is the harness's real contract.
--
-- So the suite re-runs itself with the option forced off and fails if that
-- child fails. One command still covers both halves.

if not os.getenv("GROOVY_PALETTE_BROWSER_OFF") then
  -- the interpreter running this file: luajit need not be on PATH
  local cmd = ("GROOVY_PALETTE_BROWSER_OFF=1 GROOVY_PALETTE_DIR=%q %q %q")
    :format(DIR, arg and arg[-1] or "luajit",
      arg and arg[0] or "mods/groovy_palette/tests/groovy_palette_test.lua")
  local ok = os.execute(cmd .. " >/dev/null 2>&1")
  T.check(ok == true or ok == 0,
    "START MENU off: the second pass passes (re-run with "
    .. "GROOVY_PALETTE_BROWSER_OFF=1 to see it)")
end

T.finish("groovy_palette")

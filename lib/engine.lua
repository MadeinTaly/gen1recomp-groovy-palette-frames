-- What the Gen 1 and Gold halves both need from the engine.
local M = {}

-- The engine's own module.name. It is parked on the module the first time, so
-- that loading the mod again wraps the original and not the previous wrapper.
function M.original(module, name, key)
  module[key] = module[key] or module[name]
  return module[key]
end

-- Appended, never inserted: a save stores the id and the hotkey walks the
-- engine's own modes first. With the mod gone the id is unknown to setMode,
-- which falls back to the game's own colours.
function M.appendModes(module, palettes)
  local known = {}
  for _, id in ipairs(module.MODES) do known[id] = true end
  for _, p in ipairs(palettes) do
    if not known[p.id] then
      module.MODES[#module.MODES + 1] = p.id
      module.MODE_LABELS[p.id] = p.label
    end
  end
end

-- asked of the live game, never of a list of versions
function M.isGen2(game)
  local save = game and game.save
  return save ~= nil and save.generation == 2
end

return M

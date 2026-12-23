-- The mod's options: what the manager shows, and how the rest reads them.
return function(mod, sheet)
  local frames = { { "GAME BOY", "gb" } }
  for _, frame in ipairs(sheet.frames) do
    frames[#frames + 1] = { frame.label, frame.id }
  end

  mod.options:define({
    { key = "packs", label = "PACKS", type = "choice", default = "all",
      choices = {
        { "ALL", "all" },
        { "RETRO", "retro" },
        { "COLOUR", "colour" },
      } },
    { key = "browser", label = "PREVIEW", type = "toggle", default = true },
    -- whether a palette bends the colours already on screen or replaces them
    { key = "advanced", label = "USE ADVANCED", type = "choice", default = "tint",
      choices = {
        { "TINT", "tint" },
        { "FULL", "full" },
        { "OFF", "off" },
      } },
    -- also the accessibility answer to a screen that cycles hue continuously
    { key = "motion", label = "MOTION", type = "toggle", default = true },
    { key = "shuffle", label = "SHUFFLE", type = "toggle", default = false },
    { key = "frame", label = "FRAME", type = "choice", default = "gb",
      choices = frames },
  })

  local function read(key, fallback)
    local ok, value = pcall(function() return mod.options:get(key) end)
    if ok and value ~= nil then return value end
    return fallback
  end

  -- Functions, not values: only PACKS and PREVIEW are settled at load.
  return {
    packs = function() return read("packs", "all") end,
    browser = function() return read("browser", true) ~= false end,
    advanced = function() return read("advanced", "tint") end,
    motion = function() return read("motion", true) ~= false end,
    shuffle = function() return read("shuffle", false) == true end,
    frame = function() return read("frame", "gb") end,
  }
end

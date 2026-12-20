-- The palettes, in the order the COLORS row offers them.
--
-- Not named palettes.lua: modkit takes that for a copy of the engine's imported
-- file of the same name, and refuses to pack.
--
--   id      what a save stores: never rename one
--   label   at most 8 characters, or the OPTIONS row runs off the screen
--   retro   somebody's real hardware; PACKS splits the list on it
--   motion  "cycle" or "acid": a palette that moves (lib/ramps.lua)
--   colors  four RGB triples, LIGHTEST FIRST: paper to ink
--
-- The suite holds every row to three rules:
--   * brightness falls at every step, or the picture renders inside out;
--   * neighbouring rungs keep a WCAG contrast of 1.3, or they read as one;
--   * paper against ink keeps 4.5, because text is drawn with that pair.
return {

  -- ------- machines that actually looked like this (PACKS: RETRO)

  { id = "amiga_wb", label = "AMIGA", retro = true,
    -- Workbench 1.3's four colours, ordered by brightness: in Workbench's own
    -- order the orange sits below the blue and the ramp inverts. The grey is
    -- lifted from #AAAAAA, which read as bright as the orange (contrast 1.03).
    colors = { {210,210,210}, {255,136,0}, {0,85,170}, {0,0,0} } },

  { id = "amiga_dp", label = "DPAINT", retro = true,
    -- Deluxe Paint's default ramp -- cooler, and the one every Amiga demo
    -- artist actually stared at.
    colors = { {221,221,238}, {119,136,187}, {68,68,119}, {17,17,34} } },

  { id = "c64", label = "C64", retro = true,
    -- VIC-II: light blue on blue, the boot screen everyone remembers.
    colors = { {160,160,255}, {108,94,181}, {64,49,141}, {24,16,72} } },

  { id = "spectrum", label = "SPECCY", retro = true,
    -- ZX Spectrum's bright primaries: white, cyan, magenta, black.
    colors = { {255,255,255}, {0,204,204}, {204,0,204}, {0,0,0} } },

  { id = "cga", label = "CGA", retro = true,
    -- Palette 1 high intensity. The cyan is deepened from #55FFFF, which was
    -- too close to the white above it (contrast 1.23).
    colors = { {255,255,255}, {60,230,230}, {255,85,255}, {0,0,0} } },

  { id = "apple2", label = "APPLE II", retro = true,
    colors = { {200,255,200}, {80,220,110}, {30,130,60}, {8,32,16} } },

  { id = "pocket", label = "POCKET", retro = true,
    -- Game Boy Pocket: the greys that replaced the pea soup.
    colors = { {224,224,224}, {160,160,160}, {88,88,88}, {24,24,24} } },

  { id = "gblight", label = "GB LIGHT", retro = true,
    -- The backlit Light's indigo-tinted screen.
    colors = { {0,251,199}, {0,187,155}, {0,107,96}, {0,48,48} } },

  { id = "virtualboy", label = "VBOY", retro = true,
    -- Four reds and nothing else. Red is dark to the eye, so the top rung is
    -- lifted toward white-hot to buy the contrast back without another hue.
    colors = { {255,150,130}, {215,45,32}, {120,12,8}, {12,0,0} } },

  { id = "amber", label = "AMBER", retro = true,
    -- An amber CRT terminal.
    colors = { {255,196,64}, {200,140,30}, {120,76,10}, {24,12,0} } },

  { id = "phosphor", label = "PHOSPHR", retro = true,
    -- And the green one next to it.
    colors = { {170,255,170}, {80,200,90}, {30,110,45}, {5,25,10} } },

  { id = "plasma", label = "PLASMA", retro = true,
    colors = { {255,230,180}, {255,140,60}, {170,40,90}, {30,10,40} } },

  -- ------- colour ideas (PACKS: COLOUR)

  { id = "rainbow", label = "RAINBOW", motion = "cycle",
    -- Four shades cannot be a spectrum, so the hue walks the wheel while
    -- brightness falls. `motion` turns it in time too (lib/ramps.lua); these
    -- four are t=0, and what MOTION off freezes it at.
    colors = { {255,241,120}, {255,120,150}, {150,70,200}, {30,20,80} } },

  { id = "acid", label = "ACID", motion = "acid",
    -- Every rung drifts round the wheel at its own speed.
    colors = { {236,255,150}, {120,225,140}, {150,60,190}, {35,15,55} } },

  { id = "fuchsia", label = "FUCHSIA",
    colors = { {255,214,240}, {255,105,190}, {170,30,120}, {40,0,40} } },

  { id = "sunset", label = "SUNSET",
    colors = { {255,224,168}, {255,140,90}, {170,60,90}, {40,20,60} } },

  { id = "ocean", label = "OCEAN",
    colors = { {200,245,255}, {80,190,220}, {25,95,150}, {5,20,60} } },

  { id = "forest", label = "FOREST",
    colors = { {214,240,180}, {130,190,90}, {50,110,60}, {12,35,25} } },

  { id = "lava", label = "LAVA",
    colors = { {255,240,180}, {255,150,40}, {180,40,20}, {35,8,8} } },

  { id = "ice", label = "ICE",
    colors = { {240,252,255}, {170,220,245}, {80,130,190}, {20,35,80} } },

  { id = "candy", label = "CANDY",
    colors = { {255,235,245}, {255,160,200}, {190,90,160}, {60,25,70} } },

  { id = "vapor", label = "VAPOR",
    -- Vaporwave: pink and cyan, the cyan pulled down to clear the contrast
    -- floor against the lilac above it.
    colors = { {245,225,255}, {95,185,205}, {200,80,180}, {45,20,70} } },

  { id = "neon", label = "NEON",
    colors = { {225,255,90}, {60,230,180}, {200,40,160}, {15,10,35} } },

  { id = "toxic", label = "TOXIC",
    colors = { {225,255,60}, {130,210,30}, {60,120,25}, {15,30,10} } },

  { id = "sepia", label = "SEPIA",
    colors = { {240,224,196}, {186,155,116}, {110,84,58}, {32,24,18} } },

  { id = "noir", label = "NOIR",
    -- High-contrast monochrome: the midtones pushed apart so the shading
    -- stays legible when everything else is grey.
    colors = { {245,245,245}, {150,150,155}, {60,60,68}, {0,0,0} } },

  { id = "cherry", label = "CHERRY",
    colors = { {255,225,225}, {235,90,90}, {150,25,45}, {40,5,15} } },

  { id = "midnight", label = "MIDNITE",
    colors = { {180,195,235}, {90,110,180}, {40,50,110}, {8,10,30} } },

  { id = "gold", label = "GOLD",
    colors = { {255,244,200}, {228,190,80}, {150,110,30}, {40,28,8} } },

  { id = "mint", label = "MINT",
    colors = { {224,255,240}, {130,225,190}, {45,140,120}, {10,45,40} } },

  { id = "grape", label = "GRAPE",
    colors = { {235,220,255}, {170,130,225}, {95,55,150}, {28,12,50} } },
}

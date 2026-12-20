-- assets/frames.png as a font page: one frame per row, one border slot per
-- column. Drawn by tools/make_frames.py, whose FRAMES keep this order.
return {
  base = 0x200,
  -- Font.BORDER's own names
  slots = { "tl", "h", "tr", "v", "bl", "br" },
  -- `id` is what the FRAME option stores
  frames = {
    { id = "thin",   label = "THIN" },
    { id = "double", label = "DOUBLE" },
    { id = "triple", label = "TRIPLE" },
    { id = "thick",  label = "THICK" },
    { id = "wide",   label = "WIDE" },
    { id = "dash",   label = "DASH" },
    { id = "beads",  label = "BEADS" },
    { id = "track",  label = "TRACK" },
  },
}

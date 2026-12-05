-- < nur nach Buchstabe/Ziffer/: paaren (Vec<, ::<), damit `a < b` kein > bekommt
return {
  "nvim-mini/mini.pairs",
  opts = {
    mappings = {
      ["<"] = { action = "open", pair = "<>", neigh_pattern = "[%w:]." },
      [">"] = { action = "close", pair = "<>", neigh_pattern = "[^\\]." },
    },
  },
}

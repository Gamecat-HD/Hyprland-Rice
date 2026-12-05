-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

-- Transparenz macht jetzt catppuccin (lua/plugins/colorscheme.lua, <leader>uo).

-- Rust: live speichern, weil cargo check/clippy nur Dateien auf der Platte prueft.
-- Beim Tippen ohne rustfmt (wuerde Text unter dem Cursor umbauen), formatiert wird bei Esc/Fokusverlust.
local rust_timer = vim.uv.new_timer()
local function rust_save(buf, format)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  if not (vim.bo[buf].modified or (format and vim.b[buf].rust_unformatted)) then
    return
  end
  local af = vim.b[buf].autoformat
  if not format then
    vim.b[buf].autoformat = false
  end
  vim.api.nvim_buf_call(buf, function()
    vim.cmd("silent! write")
  end)
  vim.b[buf].autoformat = af
  vim.b[buf].rust_unformatted = not format
end
local rust_grp = vim.api.nvim_create_augroup("rust_autosave", { clear = true })
vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
  group = rust_grp,
  pattern = "*.rs",
  callback = function(ev)
    rust_timer:stop()
    rust_timer:start(800, 0, vim.schedule_wrap(function()
      rust_save(ev.buf, false)
    end))
  end,
})
-- Esc speichert nur: rustfmt wuerde sonst halb getippte Zeilen umbauen (z.B. Komma am Ende loeschen)
vim.api.nvim_create_autocmd("InsertLeave", {
  group = rust_grp,
  pattern = "*.rs",
  nested = true, -- sonst feuern BufWritePre/Post nicht: kein cargo check
  callback = function(ev)
    rust_timer:stop()
    rust_save(ev.buf, false)
  end,
})
-- rustfmt erst bei Fokusverlust (oder manuell mit :w)
vim.api.nvim_create_autocmd("FocusLost", {
  group = rust_grp,
  pattern = "*.rs",
  nested = true,
  callback = function(ev)
    rust_timer:stop()
    rust_save(ev.buf, true)
  end,
})

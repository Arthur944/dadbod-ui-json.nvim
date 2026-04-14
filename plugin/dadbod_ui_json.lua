if vim.g.loaded_dadbod_ui_json == 1 then
  return
end

vim.g.loaded_dadbod_ui_json = 1

require("dadbod_ui_json").setup(vim.g.dadbod_ui_json or {})

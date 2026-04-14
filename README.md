# dadbod-ui-json.nvim

Small Neovim companion plugin for `kristijanhusak/vim-dadbod-ui` that makes JSON values in `dbout` buffers easier to work with.

It does two things without patching `vim-dadbod-ui` itself:

- visually truncates long JSON cells inline using extmark overlays
- opens a floating preview with pretty-printed JSON when you press `<C-k>` on a JSON cell

The raw `dbout` buffer stays unchanged, so this avoids fighting `vim-dadbod-ui` internals.

## Requirements

- Neovim
- `kristijanhusak/vim-dadbod-ui`

## Install

### lazy.nvim

```lua
{
  dir = "~/nvim/dadbod-ui-json.nvim",
  main = "dadbod_ui_json",
  dependencies = {
    "tpope/vim-dadbod",
    "kristijanhusak/vim-dadbod-ui",
  },
  opts = {
    max_inline_length = 60,
  },
}
```

### packer.nvim

```lua
use {
  "~/nvim/dadbod-ui-json.nvim",
  requires = {
    "tpope/vim-dadbod",
    "kristijanhusak/vim-dadbod-ui",
  },
  config = function()
    require("dadbod_ui_json").setup()
  end,
}
```

## Setup

The plugin auto-runs with defaults, but you can override them:

```lua
require("dadbod_ui_json").setup({
  keymap = "<C-k>",
  truncate_inline = true,
  max_inline_length = 60,
  inline_highlight = "Comment",
  float = {
    border = "rounded",
    max_width = 100,
    max_height = 30,
  },
})
```

## Commands

- `:DadbodUiJsonPreview`
- `:DadbodUiJsonRefresh`

## Notes

- This currently targets grid-style `dbout` output where columns are aligned by separator lines.
- Inline truncation is visual only. The full cell contents stay in the buffer.
- The preview opens only when the current cell parses as a JSON object or array.

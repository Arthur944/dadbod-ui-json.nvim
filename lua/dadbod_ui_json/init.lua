local M = {}

local ns = vim.api.nvim_create_namespace("dadbod_ui_json")

local defaults = {
  keymap = "<C-k>",
  truncate_inline = true,
  max_inline_length = 60,
  max_scan_lines = 5000,
  inline_highlight = "Comment",
  ellipsis = "...",
  indent_size = 2,
  float = {
    border = "rounded",
    max_width = 100,
    max_height = 30,
    focusable = true,
    close_events = { "CursorMoved", "CursorMovedI", "BufHidden", "InsertCharPre", "WinScrolled" },
  },
}

local config = vim.deepcopy(defaults)

local function tbl_is_list(value)
  if type(value) ~= "table" then
    return false
  end

  local count = 0
  local max = 0
  for key, _ in pairs(value) do
    if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then
      return false
    end
    count = count + 1
    if key > max then
      max = key
    end
  end

  return count == max
end

local function encode_json(value)
  return vim.fn.json_encode(value)
end

local function pretty_json(value, level)
  level = level or 0

  if type(value) ~= "table" then
    return encode_json(value)
  end

  local indent = string.rep(" ", config.indent_size * level)
  local next_indent = string.rep(" ", config.indent_size * (level + 1))

  if tbl_is_list(value) then
    if vim.tbl_isempty(value) then
      return "[]"
    end

    local items = {}
    for index = 1, #value do
      local rendered = pretty_json(value[index], level + 1)
      rendered = rendered:gsub("\n", "\n" .. next_indent)
      items[#items + 1] = next_indent .. rendered
    end

    return "[\n" .. table.concat(items, ",\n") .. "\n" .. indent .. "]"
  end

  local keys = vim.tbl_keys(value)
  table.sort(keys, function(left, right)
    return tostring(left) < tostring(right)
  end)

  if vim.tbl_isempty(keys) then
    return "{}"
  end

  local items = {}
  for _, key in ipairs(keys) do
    local rendered = pretty_json(value[key], level + 1)
    rendered = rendered:gsub("\n", "\n" .. next_indent)
    items[#items + 1] = next_indent .. encode_json(key) .. ": " .. rendered
  end

  return "{\n" .. table.concat(items, ",\n") .. "\n" .. indent .. "}"
end

local function decode_json(text)
  text = vim.trim(text or "")
  if text == "" then
    return nil
  end

  local first = text:sub(1, 1)
  if first ~= "{" and first ~= "[" then
    return nil
  end

  if vim.json and vim.json.decode then
    local ok, decoded = pcall(vim.json.decode, text)
    if ok then
      return decoded
    end
  end

  local ok, decoded = pcall(vim.fn.json_decode, text)
  if ok then
    return decoded
  end

  return nil
end

local function line_is_separator(line)
  if line == "" or not line:find("%-") then
    return false
  end

  return line:find("[^%+%-%s]") == nil
end

local function compute_spans(separator_line)
  local spans = {}
  local start_col = nil

  for index = 1, #separator_line do
    local char = separator_line:sub(index, index)
    if char == "-" then
      if start_col == nil then
        start_col = index - 1
      end
    elseif start_col ~= nil then
      spans[#spans + 1] = { start_col = start_col, end_col = index - 2 }
      start_col = nil
    end
  end

  if start_col ~= nil then
    spans[#spans + 1] = { start_col = start_col, end_col = #separator_line - 1 }
  end

  return spans
end

local function find_spans_for_row(bufnr, row)
  if row < 1 then
    return nil
  end

  for index = row, 1, -1 do
    local line = vim.api.nvim_buf_get_lines(bufnr, index - 1, index, false)[1] or ""
    if line == "" then
      return nil
    end
    if line_is_separator(line) then
      return compute_spans(line)
    end
  end

  return nil
end

local function cell_from_spans(line, spans, cursor_col)
  local byte_col = math.max(cursor_col - 1, 0)

  for _, span in ipairs(spans or {}) do
    if byte_col >= span.start_col and byte_col <= span.end_col then
      local text = vim.trim(line:sub(span.start_col + 1, span.end_col + 1))
      if text ~= "" then
        return text, span
      end
    end
  end

  return nil, nil
end

local function get_cell_with_dbui()
  if vim.fn.exists("*db_ui#dbout#get_cell_value") == 0 then
    return nil
  end

  local view = vim.fn.winsaveview()
  local reg_z = vim.fn.getreginfo("z")
  local reg_unnamed = vim.fn.getreginfo('"')
  local reg_zero = vim.fn.getreginfo("0")

  local ok = pcall(function()
    vim.fn["db_ui#dbout#get_cell_value"]()
    vim.cmd('silent normal! "zy')
  end)

  local text = ok and vim.fn.getreg("z") or nil

  pcall(vim.fn.setreg, "z", reg_z)
  pcall(vim.fn.setreg, '"', reg_unnamed)
  pcall(vim.fn.setreg, "0", reg_zero)
  pcall(vim.fn.winrestview, view)

  if not ok then
    return nil
  end

  text = vim.trim(text or "")
  if text == "" then
    return nil
  end

  return text
end

local function get_current_cell()
  local bufnr = vim.api.nvim_get_current_buf()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_buf_get_lines(bufnr, row - 1, row, false)[1] or ""

  if line:find("|") then
    local spans = find_spans_for_row(bufnr, row)
    local text = cell_from_spans(line, spans, col)
    if text then
      return text
    end
  end

  return get_cell_with_dbui()
end

local function truncate_display(text, width)
  if vim.fn.strdisplaywidth(text) <= width then
    return text
  end

  local ellipsis = config.ellipsis
  local char_count = vim.fn.strchars(text)
  for index = 1, char_count do
    local candidate = vim.fn.strcharpart(text, 0, index)
    if vim.fn.strdisplaywidth(candidate .. ellipsis) > width then
      return vim.fn.strcharpart(text, 0, math.max(index - 1, 0)) .. ellipsis
    end
  end

  return ellipsis
end

local function summarize_json(text, width)
  local compact = vim.trim((text or ""):gsub("%s+", " "))
  local available = math.min(width, config.max_inline_length)
  local summary = truncate_display(compact, math.max(available, vim.fn.strdisplaywidth(config.ellipsis) + 1))
  local padding = width - vim.fn.strdisplaywidth(summary)
  if padding > 0 then
    summary = summary .. string.rep(" ", padding)
  end
  return summary
end

local function render_inline(bufnr)
  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)

  if not config.truncate_inline or vim.bo[bufnr].filetype ~= "dbout" then
    return
  end

  local line_count = math.min(vim.api.nvim_buf_line_count(bufnr), config.max_scan_lines)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, line_count, false)

  for index, line in ipairs(lines) do
    if line:find("|") then
      local spans = find_spans_for_row(bufnr, index)
      for _, span in ipairs(spans or {}) do
        local cell = vim.trim(line:sub(span.start_col + 1, span.end_col + 1))
        local width = span.end_col - span.start_col + 1
        if width > 0 and vim.fn.strdisplaywidth(cell) > config.max_inline_length and decode_json(cell) ~= nil then
          vim.api.nvim_buf_set_extmark(bufnr, ns, index - 1, span.start_col, {
            end_col = span.end_col + 1,
            virt_text = { { summarize_json(cell, width), config.inline_highlight } },
            virt_text_pos = "overlay",
            hl_mode = "combine",
            priority = 200,
          })
        end
      end
    end
  end
end

function M.preview_json()
  if vim.bo.filetype ~= "dbout" then
    return
  end

  local text = get_current_cell()
  local decoded = decode_json(text)
  if decoded == nil then
    return
  end

  local pretty = pretty_json(decoded)
  local lines = vim.split(pretty, "\n", { plain = true })
  local float_opts = vim.tbl_deep_extend("force", {}, config.float)
  local _, win = vim.lsp.util.open_floating_preview(lines, "json", float_opts)

  if win and vim.api.nvim_win_is_valid(win) then
    vim.wo[win].wrap = false
  end
end

function M.refresh(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  render_inline(bufnr)
end

function M.attach(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) or vim.bo[bufnr].filetype ~= "dbout" then
    return
  end

  if vim.b[bufnr].dadbod_ui_json_attached then
    M.refresh(bufnr)
    return
  end

  vim.b[bufnr].dadbod_ui_json_attached = true

  if config.keymap and config.keymap ~= "" then
    vim.keymap.set("n", config.keymap, M.preview_json, {
      buffer = bufnr,
      silent = true,
      desc = "Preview JSON cell",
    })
  end

  local group = vim.api.nvim_create_augroup("DadbodUiJsonBuffer" .. bufnr, { clear = true })
  vim.api.nvim_create_autocmd({ "BufEnter", "TextChanged", "TextChangedT", "WinScrolled" }, {
    group = group,
    buffer = bufnr,
    callback = function()
      M.refresh(bufnr)
    end,
  })

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = bufnr,
    callback = function()
      pcall(vim.api.nvim_del_augroup_by_id, group)
    end,
  })

  M.refresh(bufnr)
end

function M.setup(opts)
  config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})

  local group = vim.api.nvim_create_augroup("DadbodUiJson", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "dbout",
    callback = function(args)
      M.attach(args.buf)
    end,
  })

  if not M._commands_created then
    vim.api.nvim_create_user_command("DadbodUiJsonPreview", function()
      M.preview_json()
    end, {})

    vim.api.nvim_create_user_command("DadbodUiJsonRefresh", function()
      M.refresh(0)
    end, {})

    M._commands_created = true
  end
end

return M

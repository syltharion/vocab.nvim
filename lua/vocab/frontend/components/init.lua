-- vocab.frontend.components — UI component library
-- Float windows, input boxes, text rendering, buttons

local M = {}

--- Current active float info
local _current = nil

--- Create a floating window
--- @param opts? {width?: number, height?: number, title?: string, border?: string, enter?: boolean, keymaps?: table}
--- @return number buf_id Buffer ID
--- @return number win_id Window ID
function M.create_float(opts)
  opts = opts or {}

  local width_ratio = opts.width or 0.8
  local height_ratio = opts.height or 0.8
  local title = opts.title or "vocab.nvim"
  local border = opts.border or "rounded"
  local enter = opts.enter ~= false -- default true

  -- Calculate window dimensions
  local editor_width = vim.o.columns
  local editor_height = vim.o.lines
  local win_width = math.max(1, math.floor(editor_width * width_ratio))
  local win_height = math.max(1, math.floor(editor_height * height_ratio))

  -- Center the window
  local row = math.floor((editor_height - win_height) / 2)
  local col = math.floor((editor_width - win_width) / 2)

  -- Create buffer
  local buf_id = vim.api.nvim_create_buf(false, true)
  vim.bo[buf_id].bufhidden = "wipe"
  vim.bo[buf_id].modifiable = true

  -- Window config
  local win_config = {
    relative = "editor",
    width = win_width,
    height = win_height,
    row = row,
    col = col,
    style = "minimal",
    border = border,
    title = title,
    title_pos = "center",
  }

  -- Create window
  local win_id = vim.api.nvim_open_win(buf_id, enter, win_config)

  -- Set up keymaps
  local keymaps = opts.keymaps or {}

  -- Default: q and Esc close the window
  local function close_action()
    if vim.api.nvim_win_is_valid(win_id) then
      vim.api.nvim_win_close(win_id, true)
    end
  end

  -- Apply user keymaps
  for _, km in ipairs(keymaps) do
    vim.keymap.set(km.mode or "n", km.key, km.action, {
      buffer = buf_id,
      noremap = true,
      silent = true,
    })
  end

  -- Auto-close on BufLeave
  vim.api.nvim_create_autocmd("BufLeave", {
    buffer = buf_id,
    once = true,
    callback = function()
      if vim.api.nvim_win_is_valid(win_id) then
        pcall(vim.api.nvim_win_close, win_id, true)
      end
    end,
  })

  -- Track current float
  _current = { buf_id = buf_id, win_id = win_id }

  return buf_id, win_id
end

--- Create an input prompt
--- @param opts {prompt?: string, default?: string, on_confirm: fun(input: string|nil)}
function M.create_input(opts)
  opts = opts or {}
  vim.ui.input({
    prompt = opts.prompt or "> ",
    default = opts.default or "",
  }, function(input)
    if opts.on_confirm then
      opts.on_confirm(input)
    end
  end)
end

--- Close a floating window
--- @param win_id number Window ID
function M.close_float(win_id)
  if win_id and vim.api.nvim_win_is_valid(win_id) then
    pcall(vim.api.nvim_win_close, win_id, true)
  end
  if _current and _current.win_id == win_id then
    _current = nil
  end
end

--- Render text lines into a buffer
--- @param buf_id number Buffer ID
--- @param lines string[] Text lines
--- @param opts? {highlight?: boolean, filetype?: string}
function M.render_lines(buf_id, lines, opts)
  opts = opts or {}
  if not vim.api.nvim_buf_is_valid(buf_id) then
    return
  end

  vim.bo[buf_id].modifiable = true
  vim.api.nvim_buf_set_lines(buf_id, 0, -1, false, lines)
  vim.bo[buf_id].modifiable = false

  if opts.filetype then
    vim.bo[buf_id].filetype = opts.filetype
  end
end

--- Render buttons at the bottom of a buffer
--- @param buf_id number Buffer ID
--- @param buttons table {{label, key, action}, ...}
function M.render_buttons(buf_id, buttons)
  if not vim.api.nvim_buf_is_valid(buf_id) then
    return
  end

  local lines = { "", "────────────────────────────────" }
  local button_parts = {}
  for _, btn in ipairs(buttons) do
    table.insert(button_parts, string.format("[%s] %s", btn.key, btn.label))
  end
  table.insert(lines, "  " .. table.concat(button_parts, "  "))

  vim.bo[buf_id].modifiable = true
  local current_lines = vim.api.nvim_buf_get_lines(buf_id, 0, -1, false)
  for _, line in ipairs(lines) do
    table.insert(current_lines, line)
  end
  vim.api.nvim_buf_set_lines(buf_id, 0, -1, false, current_lines)
  vim.bo[buf_id].modifiable = false

  -- Set up button keymaps
  for _, btn in ipairs(buttons) do
    vim.keymap.set("n", btn.key, btn.action, {
      buffer = buf_id,
      noremap = true,
      silent = true,
    })
  end
end

--- Get current active float info
--- @return number|nil buf_id
--- @return number|nil win_id
function M.get_current()
  if _current and vim.api.nvim_win_is_valid(_current.win_id) then
    return _current.buf_id, _current.win_id
  end
  _current = nil
  return nil, nil
end

return M

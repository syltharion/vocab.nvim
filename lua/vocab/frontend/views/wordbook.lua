-- vocab.frontend.views.wordbook — Word book browser view

local M = {}

local components = require("vocab.frontend.components")
local store = require("vocab.core.store")

--- Open word book browser
--- @param on_select? fun(word: table) Callback when selecting a word
--- @param on_exit? fun() Callback on exit
function M.open(on_select, on_exit)
  local page_size = 20
  local offset = 0
  local selected = 1

  local function render()
    local words = store.list({ limit = page_size, offset = offset })

    if not words or #words == 0 then
      local lines = {
        "  ─── 单词本 ───",
        "",
        "  暂无单词，请先添加",
        "",
        "  按 q 退出",
      }
      components.render_lines(buf_id, lines)
      return
    end

    local lines = {
      string.format("  ─── 单词本 (第 %d-%d) ───", offset + 1, offset + #words),
      "",
    }

    for i, w in ipairs(words) do
      local prefix = (i == selected) and "  → " or "    "
      local status_str = ""
      -- Get status from reviews if available
      local def_short = w.definition and w.definition:sub(1, 30) or "暂无释义"
      table.insert(lines, string.format("%s%s — %s", prefix, w.word, def_short))
    end

    table.insert(lines, "")
    table.insert(lines, "  j/k: 上下移动  <Enter>: 查看详情  n/p: 翻页  q: 退出")

    components.render_lines(buf_id, lines)
    _words = words
  end

  local function move_up()
    if selected > 1 then
      selected = selected - 1
      render()
    end
  end

  local function move_down()
    if _words and selected < #_words then
      selected = selected + 1
      render()
    end
  end

  local function page_next()
    offset = offset + page_size
    selected = 1
    render()
  end

  local function page_prev()
    offset = math.max(0, offset - page_size)
    selected = 1
    render()
  end

  local function select_word()
    if _words and _words[selected] then
      if on_select then on_select(_words[selected]) end
    end
  end

  local function quit()
    components.close_float(win_id)
    if on_exit then on_exit() end
  end

  buf_id, win_id = components.create_float({
    width = 0.8,
    height = 0.7,
    title = "📖 单词本",
    keymaps = {
      { mode = "n", key = "j", action = move_down },
      { mode = "n", key = "k", action = move_up },
      { mode = "n", key = "<Down>", action = move_down },
      { mode = "n", key = "<Up>", action = move_up },
      { mode = "n", key = "<CR>", action = select_word },
      { mode = "n", key = "n", action = page_next },
      { mode = "n", key = "p", action = page_prev },
      { mode = "n", key = "q", action = quit },
      { mode = "n", key = "<Esc>", action = quit },
    },
  })

  render()
end

return M

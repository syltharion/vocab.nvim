-- vocab.frontend.views.learn — Learning view (daily new words)

local M = {}

local components = require("vocab.frontend.components")
local store = require("vocab.core.store")
local conf = require("vocab.core.conf")

--- Open learning interface (show new words one by one)
--- @param on_next? fun(word: table) Callback when moving to next word
--- @param on_exit? fun(learned_count: number) Callback when exiting
function M.open(on_next, on_exit)
  local cfg = conf.get()
  local new_words = store.get_new(cfg.learn.daily_new)

  if not new_words or #new_words == 0 then
    vim.notify("[vocab] 暂无新词可学", vim.log.levels.INFO)
    if on_exit then on_exit(0) end
    return
  end

  local index = 1
  local learned_count = 0
  local showing_definition = false

  local function render()
    if index > #new_words then
      -- All words learned
      components.close_float(win_id)
      vim.notify(string.format("[vocab] 学习完成！本次学习 %d 个新词", learned_count), vim.log.levels.INFO)
      if on_exit then on_exit(learned_count) end
      return
    end

    local w = new_words[index]
    local lines = {
      string.format("  ─── 今日新词 (%d/%d) ───", index, #new_words),
      "",
      "  " .. w.word,
    }

    if w.phonetic then
      table.insert(lines, "  " .. w.phonetic)
    end

    if showing_definition then
      table.insert(lines, "")
      table.insert(lines, "  " .. w.definition)
      table.insert(lines, "")
      table.insert(lines, "  按 <Enter> 继续下一个单词")
    else
      table.insert(lines, "")
      table.insert(lines, "  按 <Enter> 显示释义")
    end

    table.insert(lines, "")
    table.insert(lines, "  按 q 退出学习")

    components.render_lines(buf_id, lines)
  end

  local function next_word()
    if not showing_definition then
      -- Show definition
      showing_definition = true
      -- Mark as learning
      store.update_status(new_words[index].id, "learning")
      learned_count = learned_count + 1
      if on_next then on_next(new_words[index]) end
      render()
    else
      -- Move to next word
      index = index + 1
      showing_definition = false
      render()
    end
  end

  local function quit()
    components.close_float(win_id)
    if on_exit then on_exit(learned_count) end
  end

  buf_id, win_id = components.create_float({
    width = 0.6,
    height = 0.5,
    title = "📚 今日学习",
    keymaps = {
      { mode = "n", key = "<CR>", action = next_word },
      { mode = "n", key = "q", action = quit },
      { mode = "n", key = "<Esc>", action = quit },
    },
  })

  render()
end

return M

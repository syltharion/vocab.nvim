-- vocab.frontend.views.review — Review view (SRS card flip + rating)

local M = {}

local components = require("vocab.frontend.components")
local store = require("vocab.core.store")

--- Open review interface (card flip + 1-5 rating)
--- @param on_rate? fun(word_id: number, quality: number) Callback on rating
--- @param on_exit? fun(reviewed_count: number, correct_rate: number) Callback on exit
function M.open(on_rate, on_exit)
  local due_words = store.get_due()

  if not due_words or #due_words == 0 then
    vim.notify("[vocab] 暂无待复习单词", vim.log.levels.INFO)
    if on_exit then on_exit(0, 0) end
    return
  end

  local index = 1
  local reviewed_count = 0
  local correct_count = 0
  local showing_answer = false

  local function render()
    if index > #due_words then
      -- All reviewed
      local rate = reviewed_count > 0 and (correct_count / reviewed_count) or 0
      components.close_float(win_id)
      vim.notify(
        string.format("[vocab] 复习完成！共 %d 词，正确率 %.0f%%", reviewed_count, rate * 100),
        vim.log.levels.INFO
      )
      if on_exit then on_exit(reviewed_count, rate) end
      return
    end

    local w = due_words[index]
    local lines = {
      string.format("  ─── 复习 (%d/%d) ───", index, #due_words),
      "",
      "  " .. w.word,
    }

    if showing_answer then
      if w.phonetic then
        table.insert(lines, "  " .. w.phonetic)
      end
      table.insert(lines, "")
      table.insert(lines, "  " .. w.definition)
      table.insert(lines, "")
      table.insert(lines, "  请评分 (1-5):")
      table.insert(lines, "  1=完全忘记  2=勉强记得  3=记住了  4=较熟悉  5=非常熟悉")
    else
      table.insert(lines, "")
      table.insert(lines, "  按 <Enter> 翻转卡片")
    end

    table.insert(lines, "")
    table.insert(lines, "  按 q 退出复习")

    components.render_lines(buf_id, lines)
  end

  local function flip()
    if not showing_answer then
      showing_answer = true
      render()
    end
  end

  local function rate(quality)
    if not showing_answer then return end

    local w = due_words[index]
    store.update_review(w.id, quality)
    reviewed_count = reviewed_count + 1
    if quality >= 3 then
      correct_count = correct_count + 1
    end

    if on_rate then on_rate(w.id, quality) end

    -- Next word
    index = index + 1
    showing_answer = false
    render()
  end

  local function quit()
    local rate_val = reviewed_count > 0 and (correct_count / reviewed_count) or 0
    components.close_float(win_id)
    if on_exit then on_exit(reviewed_count, rate_val) end
  end

  buf_id, win_id = components.create_float({
    width = 0.6,
    height = 0.5,
    title = "📖 复习",
    keymaps = {
      { mode = "n", key = "<CR>", action = flip },
      { mode = "n", key = "1", action = function() rate(1) end },
      { mode = "n", key = "2", action = function() rate(2) end },
      { mode = "n", key = "3", action = function() rate(3) end },
      { mode = "n", key = "4", action = function() rate(4) end },
      { mode = "n", key = "5", action = function() rate(5) end },
      { mode = "n", key = "q", action = quit },
      { mode = "n", key = "<Esc>", action = quit },
    },
  })

  render()
end

return M

-- vocab.frontend.views.quiz — Quiz view (4-choice multiple choice)

local M = {}

local components = require("vocab.frontend.components")
local store = require("vocab.core.store")
local conf = require("vocab.core.conf")

--- Shuffle a table (Fisher-Yates)
local function shuffle(t)
  local result = vim.deepcopy(t)
  for i = #result, 2, -1 do
    local j = math.random(i)
    result[i], result[j] = result[j], result[i]
  end
  return result
end

--- Open quiz interface
--- @param on_answer? fun(word_id: number, correct: boolean) Callback on answer
--- @param on_exit? fun(total: number, correct: number, rate: number) Callback on exit
function M.open(on_answer, on_exit)
  local all_words = store.list({ limit = 200 })

  if not all_words or #all_words < 4 then
    vim.notify("[vocab] 单词数量不足，至少需要 4 个单词", vim.log.levels.WARN)
    if on_exit then on_exit(0, 0, 0) end
    return
  end

  local quiz_count = math.min(conf.get().quiz.count, #all_words)
  local questions = shuffle(all_words)
  local current_q = 1
  local correct_count = 0
  local answered = 0
  local showing_result = false
  local last_correct = false

  local function render()
    if current_q > quiz_count then
      -- Quiz complete
      local rate = answered > 0 and (correct_count / answered) or 0
      components.close_float(win_id)
      vim.notify(
        string.format("[vocab] 测验完成！%d/%d 正确率 %.0f%%", correct_count, answered, rate * 100),
        vim.log.levels.INFO
      )
      if on_exit then on_exit(answered, correct_count, rate) end
      return
    end

    local q = questions[current_q]
    -- Pick 3 distractors (different words)
    local distractors = {}
    local other_words = {}
    for _, w in ipairs(all_words) do
      if w.id ~= q.id then
        table.insert(other_words, w)
      end
    end
    other_words = shuffle(other_words)
    for i = 1, math.min(3, #other_words) do
      table.insert(distractors, other_words[i])
    end

    -- Build options: 1 correct + 3 distractors
    local options = {
      { word = q.word, definition = q.definition, is_correct = true },
    }
    for _, d in ipairs(distractors) do
      table.insert(options, { word = d.word, definition = d.definition, is_correct = false })
    end
    options = shuffle(options)

    local lines = {
      string.format("  ─── 测验 (%d/%d) ───", current_q, quiz_count),
      "",
      "  " .. q.word,
      "",
    }

    if showing_result then
      table.insert(lines, last_correct and "  ✅ 正确！" or "  ❌ 错误！")
      table.insert(lines, "")
      -- Show all options with correct highlighted
      for i, opt in ipairs(options) do
        local prefix = opt.is_correct and "  →" or "  "
        table.insert(lines, string.format("  %s %d. %s", prefix, i, opt.definition))
      end
      table.insert(lines, "")
      table.insert(lines, "  按 <Enter> 继续")
    else
      for i, opt in ipairs(options) do
        table.insert(lines, string.format("  %d. %s", i, opt.definition))
      end
      table.insert(lines, "")
      table.insert(lines, "  按 1-4 选择答案")
    end

    table.insert(lines, "")
    table.insert(lines, "  按 q 退出测验")

    components.render_lines(buf_id, lines)

    -- Store options for answer checking
    _options = options
  end

  local function answer(choice)
    if showing_result then return end
    if not _options or choice > #_options then return end

    local opt = _options[choice]
    last_correct = opt.is_correct
    showing_result = true
    answered = answered + 1

    if opt.is_correct then
      correct_count = correct_count + 1
    end

    local q = questions[current_q]
    store.record_quiz(q.id, opt.is_correct)
    if on_answer then on_answer(q.id, opt.is_correct) end

    render()
  end

  local function next_question()
    if not showing_result then return end
    current_q = current_q + 1
    showing_result = false
    render()
  end

  local function quit()
    local rate = answered > 0 and (correct_count / answered) or 0
    components.close_float(win_id)
    if on_exit then on_exit(answered, correct_count, rate) end
  end

  buf_id, win_id = components.create_float({
    width = 0.7,
    height = 0.6,
    title = "📝 测验",
    keymaps = {
      { mode = "n", key = "1", action = function() answer(1) end },
      { mode = "n", key = "2", action = function() answer(2) end },
      { mode = "n", key = "3", action = function() answer(3) end },
      { mode = "n", key = "4", action = function() answer(4) end },
      { mode = "n", key = "<CR>", action = next_question },
      { mode = "n", key = "q", action = quit },
      { mode = "n", key = "<Esc>", action = quit },
    },
  })

  render()
end

return M

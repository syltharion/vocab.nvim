-- vocab.commands — Command routing for 12 Vim commands

local M = {}

local store = require("vocab.core.store")
local word = require("vocab.core.word")
local import = require("vocab.core.import")
local util = require("vocab.core.util")
local components = require("vocab.frontend.components")

--- :VocabAdd [word] — Add word to vocabulary
function M.VocabAdd(opts)
  local w = opts.args
  if w == "" then
    w = word.get_cursor_word()
  end
  if not w or w == "" then
    vim.notify("[vocab] 未找到有效单词", vim.log.levels.WARN)
    return
  end

  local ok, err = store.add(w)
  if ok then
    -- Look up definition from dictionary
    local result = word.lookup(w)
    if result then
      vim.notify("[vocab] 已添加: " .. w .. " — " .. result.definition, vim.log.levels.INFO)
    else
      vim.notify("[vocab] 已添加: " .. w .. " (暂无释义)", vim.log.levels.INFO)
    end
  else
    vim.notify("[vocab] " .. (err or "添加失败"), vim.log.levels.WARN)
  end
end

--- :VocabRemove [word] — Remove word from vocabulary
function M.VocabRemove(opts)
  local w = opts.args
  if w == "" then
    w = word.get_cursor_word()
  end
  if not w or w == "" then
    vim.notify("[vocab] 未找到有效单词", vim.log.levels.WARN)
    return
  end

  local ok, err = store.remove(w)
  if ok then
    vim.notify("[vocab] 已删除: " .. w, vim.log.levels.INFO)
  else
    vim.notify("[vocab] " .. (err or "删除失败"), vim.log.levels.WARN)
  end
end

--- :VocabWord — Look up word under cursor
function M.VocabWord()
  local w = word.get_cursor_word()
  if not w or w == "" then
    vim.notify("[vocab] 未找到有效单词", vim.log.levels.WARN)
    return
  end

  local result, err = word.lookup(w)
  if not result then
    vim.notify("[vocab] 词典中无此单词: " .. w, vim.log.levels.INFO)
    return
  end

  local lines = {
    "  " .. result.word,
  }
  if result.phonetic then
    table.insert(lines, "  " .. result.phonetic)
  end
  table.insert(lines, "")
  table.insert(lines, "  " .. result.definition)

  if result.examples then
    table.insert(lines, "")
    table.insert(lines, "  例句:")
    for _, ex in ipairs(result.examples) do
      table.insert(lines, "    • " .. ex)
    end
  end

  if result.source == "dict" then
    table.insert(lines, "")
    table.insert(lines, "  ⚠ 该词未加入生词本")
  end

  table.insert(lines, "")
  table.insert(lines, "  按 q 关闭")

  local buf_id, win_id = components.create_float({
    width = 0.5,
    height = 0.4,
    title = "📖 " .. w,
    keymaps = {
      { mode = "n", key = "q", action = function() components.close_float(win_id) end },
      { mode = "n", key = "<Esc>", action = function() components.close_float(win_id) end },
    },
  })

  components.render_lines(buf_id, lines)
end

--- :VocabInput — Input word query
function M.VocabInput()
  components.create_input({
    prompt = "查询单词: ",
    on_confirm = function(input)
      if not input or input == "" then
        vim.notify("[vocab] 请输入有效单词", vim.log.levels.WARN)
        return
      end
      local result, err = word.lookup(input)
      if not result then
        vim.notify("[vocab] 词典中无此单词: " .. input, vim.log.levels.INFO)
        return
      end

      local lines = {
        "  " .. result.word,
      }
      if result.phonetic then
        table.insert(lines, "  " .. result.phonetic)
      end
      table.insert(lines, "")
      table.insert(lines, "  " .. result.definition)
      if result.examples then
        table.insert(lines, "")
        table.insert(lines, "  例句:")
        for _, ex in ipairs(result.examples) do
          table.insert(lines, "    • " .. ex)
        end
      end
      table.insert(lines, "")
      table.insert(lines, "  按 q 关闭")

      local buf_id, win_id = components.create_float({
        width = 0.5,
        height = 0.4,
        title = "📖 " .. input,
        keymaps = {
          { mode = "n", key = "q", action = function() components.close_float(win_id) end },
          { mode = "n", key = "<Esc>", action = function() components.close_float(win_id) end },
        },
      })

      components.render_lines(buf_id, lines)
    end,
  })
end

--- :VocabImport [tag] — Import word book
function M.VocabImport(opts)
  local tag = opts.args
  if tag == "" then
    -- Show available books
    local books = import.list_books()
    local lines = { "  可用词书:", "" }
    for _, book in ipairs(books) do
      table.insert(lines, string.format("  %-10s %s (%d 词)", book.tag, book.name, book.count))
    end
    table.insert(lines, "")
    table.insert(lines, "  使用 :VocabImport <tag> 导入")

    local buf_id, win_id = components.create_float({
      width = 0.5,
      height = 0.4,
      title = "📚 词书列表",
      keymaps = {
        { mode = "n", key = "q", action = function() components.close_float(win_id) end },
        { mode = "n", key = "<Esc>", action = function() components.close_float(win_id) end },
      },
    })
    components.render_lines(buf_id, lines)
    return
  end

  local added, skipped, err = import.import(tag)
  if err then
    vim.notify("[vocab] " .. err, vim.log.levels.ERROR)
  else
    vim.notify(string.format("[vocab] 导入完成: 新增 %d 词，跳过 %d 词（已存在）", added, skipped), vim.log.levels.INFO)
  end
end

--- :VocabBook — Browse word book
function M.VocabBook()
  local views = require("vocab.frontend.views.wordbook")
  views.open(function(selected)
    if selected then
      local word = require("vocab.core.word")
      local result = word.lookup(selected.word)
      if result then
        local lines = { "  " .. result.word }
        if result.phonetic then
          table.insert(lines, "  " .. result.phonetic)
        end
        table.insert(lines, "")
        table.insert(lines, "  " .. result.definition)
        if result.examples then
          table.insert(lines, "")
          table.insert(lines, "  例句:")
          for _, ex in ipairs(result.examples) do
            table.insert(lines, "    • " .. ex)
          end
        end
        table.insert(lines, "")
        table.insert(lines, "  按 q 关闭")

        local components = require("vocab.frontend.components")
        local buf_id, win_id = components.create_float({
          width = 0.5,
          height = 0.4,
          title = "📖 " .. selected.word,
          keymaps = {
            { mode = "n", key = "q", action = function() components.close_float(win_id) end },
            { mode = "n", key = "<Esc>", action = function() components.close_float(win_id) end },
          },
        })
        components.render_lines(buf_id, lines)
      end
    end
  end)
end

--- :VocabLearn — Today's learning
function M.VocabLearn()
  local views = require("vocab.frontend.views.learn")
  views.open()
end

--- :VocabReview — Review due words
function M.VocabReview()
  local views = require("vocab.frontend.views.review")
  views.open()
end

--- :VocabQuiz — Quiz mode
function M.VocabQuiz()
  local views = require("vocab.frontend.views.quiz")
  views.open()
end

--- :VocabStats — Show statistics
function M.VocabStats()
  local views = require("vocab.frontend.views.dashboard")
  views.open()
end

--- :VocabDebug — Show debug info
function M.VocabDebug()
  local info = util.debug_info()

  local lines = {
    "  ─── 调试信息 ───",
    "",
    string.format("  版本: %s", info.version),
    string.format("  数据库路径: %s", info.db_path),
    string.format("  数据库大小: %s", info.db_size and (info.db_size .. " bytes") or "N/A"),
    string.format("  数据库连接: %s", info.db_connected and "✓ 已连接" or "✗ 未连接"),
    string.format("  单词总数: %d", info.word_count),
    "",
    "  配置:",
    string.format("    daily_new: %d", info.config.learn.daily_new),
    string.format("    review_interval: %d", info.config.learn.review_interval),
    string.format("    ui.width: %.1f", info.config.ui.width),
    string.format("    ui.height: %.1f", info.config.ui.height),
    "",
    "  按 q 关闭",
  }

  local buf_id, win_id = components.create_float({
    width = 0.5,
    height = 0.5,
    title = "🔍 调试信息",
    keymaps = {
      { mode = "n", key = "q", action = function() components.close_float(win_id) end },
      { mode = "n", key = "<Esc>", action = function() components.close_float(win_id) end },
    },
  })

  components.render_lines(buf_id, lines)
end

--- :VocabHealth — Health check
function M.VocabHealth()
  local checks = util.health_check()

  local lines = {
    "  ─── 健康检查 ───",
    "",
  }

  for _, check in ipairs(checks) do
    local icon = check.ok and "✓" or "✗"
    table.insert(lines, string.format("  %s %s", icon, check.name))
    table.insert(lines, string.format("    %s", check.detail))
    table.insert(lines, "")
  end

  table.insert(lines, "  按 q 关闭")

  local buf_id, win_id = components.create_float({
    width = 0.6,
    height = 0.5,
    title = "🏥 健康检查",
    keymaps = {
      { mode = "n", key = "q", action = function() components.close_float(win_id) end },
      { mode = "n", key = "<Esc>", action = function() components.close_float(win_id) end },
    },
  })

  components.render_lines(buf_id, lines)
end

return M

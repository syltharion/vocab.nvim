-- vocab.frontend.views.dashboard — Statistics dashboard view

local M = {}

local components = require("vocab.frontend.components")
local store = require("vocab.core.store")

--- Open statistics dashboard
function M.open()
  local stats = store.stats()

  local lines = {
    "  ─── 学习统计 ───",
    "",
    string.format("  📊 单词总数: %d", stats.total),
    "",
    "  状态分布:",
    string.format("    🆕 新词:    %d", stats.new_count or 0),
    string.format("    📖 学习中:  %d", stats.learning_count or 0),
    string.format("    🔄 复习中:  %d", stats.review_count or 0),
    string.format("    ✅ 已掌握:  %d", stats.mastered_count or 0),
    "",
    string.format("  📅 今日复习: %d", stats.today_reviewed or 0),
  }

  if stats.quiz_avg then
    table.insert(lines, "")
    table.insert(lines, string.format("  📝 测验平均正确率: %.0f%%", (stats.quiz_avg or 0) * 100))
  end

  table.insert(lines, "")
  table.insert(lines, "  按 q 退出")

  local buf_id, win_id = components.create_float({
    width = 0.5,
    height = 0.5,
    title = "📊 统计面板",
    keymaps = {
      { mode = "n", key = "q", action = function()
        components.close_float(win_id)
      end },
      { mode = "n", key = "<Esc>", action = function()
        components.close_float(win_id)
      end },
    },
  })

  components.render_lines(buf_id, lines)
end

return M

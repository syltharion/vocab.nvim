-- vocab.nvim command registration
-- Registers all 12 user commands

local M = {}

--- Register all 12 user commands
function M.register()
  local commands = {
    "VocabAdd", "VocabRemove", "VocabWord", "VocabInput",
    "VocabImport", "VocabBook", "VocabLearn", "VocabReview",
    "VocabQuiz", "VocabStats", "VocabDebug", "VocabHealth",
  }

  for _, cmd in ipairs(commands) do
    vim.api.nvim_create_user_command(cmd, function(opts)
      local vocab = require("vocab")
      if not vocab.initialized then
        vim.notify("[vocab] 插件未初始化，请先调用 require('vocab').setup()", vim.log.levels.ERROR)
        return
      end
      local handler = require("vocab.commands")
      if handler[cmd] then
        handler[cmd](opts)
      else
        vim.notify("[vocab] 命令未实现: " .. cmd, vim.log.levels.WARN)
      end
    end, { nargs = "*" })
  end
end

return M

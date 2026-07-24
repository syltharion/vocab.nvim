local M = {}

M.initialized = false

function M.setup(user_opts)
  if M.initialized then
    return
  end

  local conf = require("vocab.core.conf")
  local db = require("vocab.core.db")
  local register = require("vocab.register")
  local util = require("vocab.core.util")

  -- 1. 合并配置
  local cfg = conf.setup(user_opts)
  util.log("配置初始化完成", vim.log.levels.DEBUG)

  -- 2. 打开数据库
  local ok, err = db.open(cfg.db_path)
  if not ok then
    util.log("数据库打开失败: " .. (err or "unknown"), vim.log.levels.ERROR)
    error("[vocab] 数据库打开失败: " .. (err or "unknown"))
  end
  util.log("数据库已打开: " .. cfg.db_path, vim.log.levels.DEBUG)

  -- 3. 注册命令
  register.register()
  util.log("命令注册完成", vim.log.levels.DEBUG)

  -- 4. 标记初始化完成
  M.initialized = true
end

return M

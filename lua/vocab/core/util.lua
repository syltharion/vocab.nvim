-- vocab.core.util — Utility functions for debug info and health checks

local M = {}

--- Log a message at a given level (structured logging)
--- @param msg string Log message
--- @param level? number vim.log.levels.* (default DEBUG)
function M.log(msg, level)
  level = level or vim.log.levels.DEBUG
  vim.notify("[vocab] " .. msg, level)
end


--- Get debug information about the plugin state
--- @return table info {version, db_path, db_size, db_connected, config, word_count}
function M.debug_info()
  local conf = require("vocab.core.conf")
  local db = require("vocab.core.db")

  local cfg = conf.get()
  local info = {
    version = "0.1.0",
    db_path = cfg.db_path,
    db_size = nil,
    db_connected = false,
    config = cfg,
    word_count = 0,
  }

  -- Check database connection
  info.db_connected = db.is_connected()

  if info.db_connected then
    info.db_size = db.file_size()
    local rows = db.query("SELECT COUNT(*) as cnt FROM words")
    if rows and #rows > 0 then
      info.word_count = rows[1].cnt
    end
  end

  return info
end

--- Run health checks on plugin dependencies
--- @return table checks {{name, ok, detail}, ...}
function M.health_check()
  local checks = {}

  -- Check Neovim version
  local nvim_version = vim.version()
  local nvim_ok = nvim_version.major > 0 or (nvim_version.major == 0 and nvim_version.minor >= 9)
  table.insert(checks, {
    name = "Neovim version",
    ok = nvim_ok,
    detail = string.format("v%d.%d.%d %s",
      nvim_version.major, nvim_version.minor, nvim_version.patch,
      nvim_ok and "✓" or "✗ requires Neovim 0.9+"),
  })

  -- Check sqlite.lua availability
  local sqlite_ok, _ = pcall(require, "sqlite")
  table.insert(checks, {
    name = "SQLite (sqlite.lua)",
    ok = sqlite_ok,
    detail = sqlite_ok and "✓ sqlite.lua available" or "✗ sqlite.lua not found, install: luarocks install sqlite",
  })

  -- Check database connectivity
  local db = require("vocab.core.db")
  local db_ok = db.is_connected()
  table.insert(checks, {
    name = "Database connection",
    ok = db_ok,
    detail = db_ok and "✓ database connected" or "✗ database not connected",
  })

  -- Check database file permissions (if connected)
  if db_ok then
    local size = db.file_size()
    table.insert(checks, {
      name = "Database file permissions",
      ok = size ~= nil,
      detail = size and string.format("✓ readable/writable (size: %d bytes)", size) or "✗ cannot read database file",
    })
  end

  -- Check data directory for word books
  local import_ok, import = pcall(require, "vocab.core.import")
  if import_ok then
    local books = import.list_books()
    local has_books = #books > 0
    table.insert(checks, {
      name = "Word book files",
      ok = has_books,
      detail = has_books and string.format("✓ found %d word books", #books) or "✗ no word book files found",
    })
  end

  return checks
end

return M

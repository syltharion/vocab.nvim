-- vocab.core.db — SQLite database layer
-- Uses kkharji/sqlite.lua for all database operations

local M = {}

local _db = nil -- sqlite.lua database handle
local _path = nil -- current database file path

--- Schema SQL statements
local SCHEMA_SQL = {
  [[CREATE TABLE IF NOT EXISTS words (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    word        TEXT    NOT NULL UNIQUE,
    phonetic    TEXT,
    definition  TEXT    NOT NULL,
    examples    TEXT,
    tags        TEXT,
    created_at  INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
  )]],
  [[CREATE UNIQUE INDEX IF NOT EXISTS idx_words_word ON words(word)]],
  [[CREATE TABLE IF NOT EXISTS reviews (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    word_id       INTEGER NOT NULL REFERENCES words(id) ON DELETE CASCADE,
    ease_factor   REAL    NOT NULL DEFAULT 2.5,
    interval      INTEGER NOT NULL DEFAULT 0,
    repetitions   INTEGER NOT NULL DEFAULT 0,
    next_review   INTEGER NOT NULL,
    last_review   INTEGER,
    status        TEXT    NOT NULL DEFAULT 'new'
                        CHECK(status IN ('new', 'learning', 'review', 'mastered')),
    UNIQUE(word_id)
  )]],
  [[CREATE INDEX IF NOT EXISTS idx_reviews_next_review ON reviews(next_review)]],
  [[CREATE INDEX IF NOT EXISTS idx_reviews_status ON reviews(status)]],
  [[CREATE TABLE IF NOT EXISTS quiz_history (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    word_id     INTEGER NOT NULL REFERENCES words(id) ON DELETE CASCADE,
    correct     INTEGER NOT NULL DEFAULT 0 CHECK(correct IN (0, 1)),
    answered_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
  )]],
  [[CREATE INDEX IF NOT EXISTS idx_quiz_history_word_id ON quiz_history(word_id)]],
  [[CREATE INDEX IF NOT EXISTS idx_quiz_history_answered_at ON quiz_history(answered_at)]],
}

--- Initialize schema in the database
local function init_schema()
  for _, sql in ipairs(SCHEMA_SQL) do
    local ok, err = M.exec(sql)
    if not ok then
      return false, "schema init failed: " .. (err or "unknown")
    end
  end
  M.exec("PRAGMA foreign_keys = ON")
  return true
end

--- Open (or create) a SQLite database connection
--- @param path string Database file path
--- @return boolean success
--- @return string|nil error
--- Find and ensure sqlite.lua is loadable
local function ensure_sqlite()
  -- First try normal require
  local ok, mod = pcall(require, "sqlite")
  if ok then return mod end

  -- Search common paths for sqlite.lua
  local search_paths = {
    vim.fn.stdpath("data") .. "/lazy/sqlite.lua/lua",
    "/tmp/sqlite.lua/lua",
    vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":h") .. "/../../../../.deps/sqlite.lua/lua",
  }
  for _, p in ipairs(search_paths) do
    local init = p .. "/sqlite/init.lua"
    if vim.fn.filereadable(init) == 1 then
      package.path = package.path .. ";" .. p .. "/?.lua;" .. p .. "/?/init.lua"
      ok, mod = pcall(require, "sqlite")
      if ok then return mod end
    end
  end
  return nil, "sqlite.lua not found"
end

function M.open(path)
  if _db then
    return true
  end

  local sqlite, sqlite_err = ensure_sqlite()
  if not sqlite then
    return false, "sqlite.lua not found: " .. tostring(sqlite_err)
  end

  -- Ensure parent directory exists
  local dir = vim.fn.fnamemodify(path, ":h")
  vim.fn.mkdir(dir, "p")

  local db_ok, db = pcall(sqlite.new, path)
  if not db_ok or not db then
    return false, "failed to create database object: " .. tostring(db)
  end

  _db = db
  _path = path

  -- Open connection explicitly
  local open_ok, open_err = pcall(function() _db:open() end)
  if not open_ok then
    _db = nil
    return false, "failed to open connection: " .. tostring(open_err)
  end

  -- Enable WAL mode
  pcall(function() _db:execute("PRAGMA journal_mode=WAL") end)

  -- Initialize schema
  local ok2, schema_err = init_schema()
  if not ok2 then
    _db:close()
    _db = nil
    return false, schema_err
  end

  return true
end

--- Close the database connection
function M.close()
  if _db then
    _db:close()
    _db = nil
    _path = nil
  end
end

--- Count the number of ? placeholders in a SQL string
--- @param sql string SQL statement
--- @return number count
local function count_placeholders(sql)
  local count = 0
  for _ in sql:gmatch("?") do
    count = count + 1
  end
  return count
end

--- Sanitize params for sqlite.lua: replace nil with empty string
--- Uses count_placeholders instead of #params to handle nil gaps
local function sanitize_params(sql, params)
  if not params then return nil end
  local count = count_placeholders(sql)
  local result = {}
  for i = 1, count do
    result[i] = params[i] == nil and "" or params[i]
  end
  return result
end

--- Execute a write operation (INSERT/UPDATE/DELETE/CREATE/PRAGMA)
--- @param sql string SQL statement
--- @param params? table Parameter list (positional ? placeholders)
--- @return boolean success
--- @return string|nil error
function M.exec(sql, params)
  if not _db then
    return false, "database not connected"
  end

  local ok, result = pcall(function()
    if params then
      return _db:eval(sql, sanitize_params(sql, params))
    else
      return _db:eval(sql)
    end
  end)

  if not ok then
    return false, tostring(result)
  end

  if result == true or type(result) == "table" then
    return true
  end

  return false, "exec returned unexpected result: " .. tostring(result)
end

--- Execute a query (SELECT)
--- @param sql string SQL statement
--- @param params? table Parameter list (positional ? placeholders)
--- @return table|nil rows List of row tables
--- @return string|nil error
function M.query(sql, params)
  if not _db then
    return nil, "database not connected"
  end

  local ok, result = pcall(function()
    if params then
      return _db:eval(sql, sanitize_params(sql, params))
    else
      return _db:eval(sql)
    end
  end)

  if not ok then
    return nil, tostring(result)
  end

  -- eval returns a table of rows for SELECT, or true/false for non-SELECT
  if type(result) == "table" then
    return result
  end

  -- If it returned true (non-SELECT), return empty table
  return {}
end

--- Execute a function inside a transaction
--- @param fn fun(exec_fn: function): ... Function to execute in transaction
--- @return boolean success
--- @return any ... Return values from fn
function M.transaction(fn)
  if not _db then
    return false, "database not connected"
  end

  local ok, err = M.exec("BEGIN TRANSACTION")
  if not ok then
    return false, "failed to begin transaction: " .. (err or "unknown")
  end

  local function exec_fn(sql, params)
    local success, exec_err = M.exec(sql, params)
    if not success then
      error(exec_err or "exec failed in transaction")
    end
    return success
  end

  local success, ret = xpcall(fn, debug.traceback, exec_fn)

  if success then
    local commit_ok, commit_err = M.exec("COMMIT")
    if not commit_ok then
      M.exec("ROLLBACK")
      return false, "failed to commit: " .. (commit_err or "unknown")
    end
    return true, ret
  else
    M.exec("ROLLBACK")
    return false, tostring(ret)
  end
end

--- Check if the database connection is alive
--- @return boolean connected
function M.is_connected()
  if not _db then
    return false
  end
  local ok = pcall(function()
    _db:eval("SELECT 1")
  end)
  return ok
end

--- Get database file size in bytes
--- @return number|nil size
function M.file_size()
  if not _db then
    return nil
  end
  local path = _path
  if not path or path == "" then
    return nil
  end
  local stat = vim.loop.fs_stat(path)
  if stat then
    return stat.size
  end
  return nil
end

return M

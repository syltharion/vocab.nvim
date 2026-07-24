-- vocab.core.conf — Configuration management
-- Handles defaults, deep-merge with user config, and validation

local M = {}

--- Default configuration
M.defaults = {
  db_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.db",
  json_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.json",
  learn = {
    daily_new = 10,
    review_interval = 1,
  },
  quiz = {
    count = 10,
  },
  word = {
    max_length = 100,
  },
  ui = {
    width = 0.8,
    height = 0.8,
  },
}

--- Internal state: current merged config (nil until setup())
local _config = nil

--- Reset internal state (for testing)
function M._reset()
  _config = nil
end

--- Initialize configuration by merging user opts with defaults
--- @param user_opts? table User configuration overrides
--- @return table config Merged configuration
function M.setup(user_opts)
  _config = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), user_opts or {})
  return vim.deepcopy(_config)
end

--- Get current configuration (returns a copy)
--- If setup() was not called, returns defaults
--- @return table config
function M.get()
  if _config then
    return vim.deepcopy(_config)
  end
  return vim.deepcopy(M.defaults)
end

--- Validate configuration options
--- @param opts table Configuration to validate
--- @return boolean valid
--- @return string|nil error Error message if invalid
function M.validate(opts)
  if type(opts) ~= "table" then
    return false, "opts must be a table"
  end

  -- Validate db_path
  if opts.db_path ~= nil then
    if type(opts.db_path) ~= "string" then
      return false, "db_path must be a string"
    end
    if opts.db_path == "" then
      return false, "db_path must not be empty"
    end
  end

  -- Validate learn table
  if opts.learn ~= nil then
    if type(opts.learn) ~= "table" then
      return false, "learn must be a table"
    end
    if opts.learn.daily_new ~= nil then
      if type(opts.learn.daily_new) ~= "number" or opts.learn.daily_new < 1 then
        return false, "learn.daily_new must be >= 1"
      end
    end
    if opts.learn.review_interval ~= nil then
      if type(opts.learn.review_interval) ~= "number" or opts.learn.review_interval < 1 then
        return false, "learn.review_interval must be >= 1"
      end
    end
  end

  -- Validate quiz table
  if opts.quiz ~= nil then
    if type(opts.quiz) ~= "table" then
      return false, "quiz must be a table"
    end
    if opts.quiz.count ~= nil then
      if type(opts.quiz.count) ~= "number" or opts.quiz.count < 1 then
        return false, "quiz.count must be >= 1"
      end
    end
  end

  -- Validate word table
  if opts.word ~= nil then
    if type(opts.word) ~= "table" then
      return false, "word must be a table"
    end
    if opts.word.max_length ~= nil then
      if type(opts.word.max_length) ~= "number" or opts.word.max_length < 1 then
        return false, "word.max_length must be >= 1"
      end
    end
  end

  -- Validate ui table
  if opts.ui ~= nil then
    if type(opts.ui) ~= "table" then
      return false, "ui must be a table"
    end
    if opts.ui.width ~= nil then
      if type(opts.ui.width) ~= "number" or opts.ui.width < 0.1 or opts.ui.width > 1.0 then
        return false, "ui.width must be between 0.1 and 1.0"
      end
    end
    if opts.ui.height ~= nil then
      if type(opts.ui.height) ~= "number" or opts.ui.height < 0.1 or opts.ui.height > 1.0 then
        return false, "ui.height must be between 0.1 and 1.0"
      end
    end
  end

  return true, nil
end

return M

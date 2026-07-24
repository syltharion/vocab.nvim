-- vocab.core.store — Data storage abstraction layer
-- Business-level CRUD operations, encapsulates db + srs

local M = {}

local db = require("vocab.core.db")
local srs = require("vocab.core.srs")
local conf = require("vocab.core.conf")
local util = require("vocab.core.util")

--- Add a word to the database
--- @param word string Word to add (stored lowercase)
--- @param opts? {definition?: string, phonetic?: string, examples?: string[], tags?: string}
--- @return boolean success
--- @return string|nil error
function M.add(word, opts)
  if word == nil or word == "" then
    return false, "单词不能为空"
  end

  if type(word) ~= "string" then
    return false, "单词必须是字符串"
  end

  local max_len = conf.get().word.max_length
  if #word > max_len then
    return false, "单词过长（最多" .. max_len .. "字符）"
  end

  opts = opts or {}
  local lower_word = word:lower()
  local definition = opts.definition or "暂无释义"
  local phonetic = opts.phonetic or nil
  local examples = opts.examples and (type(opts.examples) == "string" and opts.examples or vim.json.encode(opts.examples)) or nil
  local tags = opts.tags or nil

  -- Check for duplicates
  local existing = db.query("SELECT id FROM words WHERE word = ?", { lower_word })
  if existing and #existing > 0 then
    return false, "单词已存在: " .. lower_word
  end

  -- Use transaction to insert word + review record atomically
  local ok, err = db.transaction(function(exec_fn)
    exec_fn(
      "INSERT INTO words (word, phonetic, definition, examples, tags) VALUES (?, ?, ?, ?, ?)",
      { lower_word, phonetic, definition, examples, tags }
    )

    -- Get the inserted word id
    local rows = db.query("SELECT id FROM words WHERE word = ?", { lower_word })
    if not rows or #rows == 0 then
      error("failed to retrieve inserted word id")
    end
    local word_id = rows[1].id

    -- Create SRS review record with status='new'
    local next_review = os.time() + 86400
    exec_fn(
      "INSERT INTO reviews (word_id, ease_factor, interval, repetitions, next_review, status) VALUES (?, 2.5, 0, 0, ?, 'new')",
      { word_id, next_review }
    )
  end)

  if not ok then
    return false, "添加失败: " .. (err or "未知错误")
  end

  return true
end

--- Remove a word (cascade deletes reviews and quiz_history)
--- @param word string Word to remove
--- @return boolean success
--- @return string|nil error
function M.remove(word)
  if word == nil or word == "" then
    return false, "单词不能为空"
  end

  local lower_word = word:lower()

  -- Check existence
  local existing = db.query("SELECT id FROM words WHERE word = ?", { lower_word })
  if not existing or #existing == 0 then
    return false, "单词不存在: " .. lower_word
  end

  local ok, err = db.exec("DELETE FROM words WHERE word = ?", { lower_word })
  if not ok then
    return false, "删除失败: " .. (err or "未知错误")
  end

  return true
end

--- Get word details
--- @param word string Word to look up
--- @return table|nil word_record
--- @return string|nil error
function M.get(word)
  if word == nil or word == "" then
    return nil, "单词不能为空"
  end

  local lower_word = word:lower()
  local rows, err = db.query("SELECT * FROM words WHERE word = ?", { lower_word })

  if err then
    return nil, err
  end

  if rows and #rows > 0 then
    return rows[1]
  end

  return nil
end

--- List words with optional filtering and pagination
--- @param opts? {limit?: number, offset?: number, status?: string, tag?: string}
--- @return table words
--- @return string|nil error
function M.list(opts)
  opts = opts or {}
  local limit = opts.limit or 50
  local offset = opts.offset or 0

  local sql = "SELECT w.* FROM words w"
  local conditions = {}
  local params = {}

  if opts.status then
    sql = sql .. " JOIN reviews r ON w.id = r.word_id"
    table.insert(conditions, "r.status = ?")
    table.insert(params, opts.status)
  end

  if opts.tag then
    table.insert(conditions, "w.tags LIKE ?")
    local escaped = opts.tag:gsub("%%", "%%%%"):gsub("_", "%%_")
    table.insert(params, "%" .. escaped .. "%")
  end

  if #conditions > 0 then
    sql = sql .. " WHERE " .. table.concat(conditions, " AND ")
  end

  sql = sql .. " ORDER BY w.created_at DESC LIMIT ? OFFSET ?"
  table.insert(params, limit)
  table.insert(params, offset)

  local rows, err = db.query(sql, params)
  if err then
    return {}, err
  end

  return rows or {}
end

--- Get words due for review (next_review <= now)
--- @param limit? number Max results, default 20
--- @return table words
--- @return string|nil error
function M.get_due(limit)
  limit = limit or 20
  local now = os.time()

  local sql = [[
    SELECT w.*, r.ease_factor, r.interval, r.repetitions, r.next_review, r.last_review, r.status
    FROM words w
    JOIN reviews r ON w.id = r.word_id
    WHERE r.next_review <= ?
    ORDER BY r.next_review ASC
    LIMIT ?
  ]]

  local rows, err = db.query(sql, { now, limit })
  if err then
    return {}, err
  end

  return rows or {}
end

--- Get new words (status='new')
--- @param limit? number Max results, default from config
--- @return table words
--- @return string|nil error
function M.get_new(limit)
  if not limit then
    local conf = require("vocab.core.conf")
    limit = conf.get().learn.daily_new
  end

  local sql = [[
    SELECT w.*, r.ease_factor, r.interval, r.repetitions, r.next_review, r.status
    FROM words w
    JOIN reviews r ON w.id = r.word_id
    WHERE r.status = 'new'
    ORDER BY w.created_at ASC
    LIMIT ?
  ]]

  local rows, err = db.query(sql, { limit })
  if err then
    return {}, err
  end

  return rows or {}
end

--- Update review results using SM-2 algorithm
--- @param word_id number Word ID
--- @param quality number Rating (0-5)
--- @return boolean success
--- @return string|nil error
function M.update_review(word_id, quality)
  -- Get current review record
  local reviews, err = db.query("SELECT * FROM reviews WHERE word_id = ?", { word_id })
  if err then
    return false, "查询复习记录失败: " .. err
  end
  if not reviews or #reviews == 0 then
    return false, "未找到复习记录"
  end

  local review = reviews[1]
  local new_ef, new_interval, new_reps, next_review = srs.calculate(
    quality, review.repetitions, review.ease_factor, review.interval
  )

  local new_status = srs.determine_status(new_reps, new_interval)
  local now = os.time()

  local update_ok, update_err = db.exec(
    "UPDATE reviews SET ease_factor = ?, interval = ?, repetitions = ?, next_review = ?, last_review = ?, status = ? WHERE word_id = ?",
    { new_ef, new_interval, new_reps, next_review, now, new_status, word_id }
  )

  if not update_ok then
    return false, "更新复习记录失败: " .. (update_err or "未知错误")
  end

  return true
end

--- Record a quiz answer
--- @param word_id number Word ID
--- @param correct boolean Whether the answer was correct
--- @return boolean success
--- @return string|nil error
function M.record_quiz(word_id, correct)
  local correct_val = correct and 1 or 0
  local ok, err = db.exec(
    "INSERT INTO quiz_history (word_id, correct) VALUES (?, ?)",
    { word_id, correct_val }
  )

  if not ok then
    return false, "记录测验失败: " .. (err or "未知错误")
  end

  return true
end

--- Get learning statistics
--- @return table stats
function M.stats()
  local stats = {
    total = 0,
    new_count = 0,
    learning_count = 0,
    review_count = 0,
    mastered_count = 0,
    today_learned = 0,
    today_reviewed = 0,
    streak = 0,
    quiz_avg = nil,
  }

  -- Total word count
  local total_rows = db.query("SELECT COUNT(*) as cnt FROM words")
  if total_rows and #total_rows > 0 then
    stats.total = total_rows[1].cnt
  end

  -- Count by status
  local status_rows = db.query("SELECT status, COUNT(*) as cnt FROM reviews GROUP BY status")
  if status_rows then
    for _, row in ipairs(status_rows) do
      if row.status == "new" then
        stats.new_count = row.cnt
      elseif row.status == "learning" then
        stats.learning_count = row.cnt
      elseif row.status == "review" then
        stats.review_count = row.cnt
      elseif row.status == "mastered" then
        stats.mastered_count = row.cnt
      end
    end
  end

  -- Today's learning count (words reviewed today)
  local today_start = os.time({ year = os.date("*t").year, month = os.date("*t").month, day = os.date("*t").day, hour = 0, min = 0, sec = 0 })
  local today_rows = db.query("SELECT COUNT(*) as cnt FROM reviews WHERE last_review >= ?", { today_start })
  if today_rows and #today_rows > 0 then
    stats.today_reviewed = today_rows[1].cnt
  end

  -- Quiz average
  local quiz_rows = db.query("SELECT AVG(correct * 1.0) as avg FROM quiz_history")
  if quiz_rows and #quiz_rows > 0 and quiz_rows[1].avg then
    stats.quiz_avg = quiz_rows[1].avg
  end

  return stats
end

--- Update word status in reviews table
--- @param word_id number Word ID
--- @param status string New status
--- @return boolean success
--- @return string|nil error
function M.update_status(word_id, status)
  local valid_statuses = { new = true, learning = true, review = true, mastered = true }
  if not valid_statuses[status] then
    return false, "无效状态: " .. tostring(status)
  end

  local ok, err = db.exec("UPDATE reviews SET status = ? WHERE word_id = ?", { status, word_id })
  if not ok then
    return false, "更新状态失败: " .. (err or "未知错误")
  end

  return true
end

--- Batch add words (for imports)
--- @param words table List of {word, definition?, phonetic?, examples?, tags?}
--- @return number added Count of newly added words
--- @return number skipped Count of skipped (duplicate) words
--- @return string|nil error
function M.batch_add(words)
  if not words or #words == 0 then
    return 0, 0
  end

  local added = 0
  local skipped = 0

  local ok, err = db.transaction(function(exec_fn)
    for _, entry in ipairs(words) do
      local w = entry.word
      local max_len = conf.get().word.max_length
      if w and w ~= "" and #w <= max_len then
        local lower_word = w:lower()
        local definition = entry.definition or "暂无释义"
        local phonetic = entry.phonetic or nil
        local examples = entry.examples and (type(entry.examples) == "string" and entry.examples or vim.json.encode(entry.examples)) or nil
        local tags = entry.tags or nil

        -- Check duplicate
        local existing = db.query("SELECT id FROM words WHERE word = ?", { lower_word })
        if existing and #existing > 0 then
          skipped = skipped + 1
        else
          exec_fn(
            "INSERT INTO words (word, phonetic, definition, examples, tags) VALUES (?, ?, ?, ?, ?)",
            { lower_word, phonetic, definition, examples, tags }
          )

          -- Get word id and create review record
          local rows = db.query("SELECT id FROM words WHERE word = ?", { lower_word })
          if rows and #rows > 0 then
            local word_id = rows[1].id
            exec_fn(
              "INSERT INTO reviews (word_id, ease_factor, interval, repetitions, next_review, status) VALUES (?, 2.5, 0, 0, ?, 'new')",
              { word_id, os.time() + 86400 }
            )
          end
          added = added + 1
        end
      end
    end
  end)

  if not ok then
    return added, skipped, "批量导入失败: " .. (err or "未知错误")
  end

  return added, skipped
end

return M

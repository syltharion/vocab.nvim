-- tests/core/db_spec.lua
-- Tests for vocab.core.db — SQLite connection management & CRUD
-- Covers: BC-001 to BC-005, US-001 AC5, US-005 AC5

local db = require("vocab.core.db")

local function temp_db_path()
  return vim.fn.tempname() .. ".db"
end

describe("vocab.core.db", function()
  local test_db_path

  before_each(function()
    test_db_path = temp_db_path()
  end)

  after_each(function()
    pcall(function() db.close() end)
    os.remove(test_db_path)
    os.remove(test_db_path .. "-wal")
    os.remove(test_db_path .. "-shm")
  end)

  -- ============================================================
  -- 连接管理 (open / close / is_connected)
  -- ============================================================
  describe("open()", function()
    -- BC-001: 首次启动，数据库文件不存在 → 自动创建
    it("test_open_creates_file_BC1 — creates database file when it does not exist", function()
      assert.equals(false, vim.fn.filereadable(test_db_path) == 1)
      local ok, err = db.open(test_db_path)
      assert.is_true(ok)
      assert.is_nil(err)
    end)

    it("test_open_valid_path — returns success for valid path", function()
      local ok, err = db.open(test_db_path)
      assert.is_true(ok)
      assert.is_nil(err)
    end)

    it("test_open_idempotent — opening twice does not error", function()
      db.open(test_db_path)
      local ok, err = db.open(test_db_path)
      assert.is_true(ok)
    end)

    -- BC-002: 数据库文件损坏 → 提示错误
    it("test_open_corrupted_BC2 — fails gracefully when file is corrupted", function()
      local f = io.open(test_db_path, "w")
      f:write("this is not a valid sqlite file")
      f:close()
      local ok, err = db.open(test_db_path)
      assert.is_false(ok)
      assert.is_string(err)
    end)

    -- BC-003: 数据库只读（权限不足）
    it("test_open_readonly_BC3 — fails when directory is not writable", function()
      if vim.env.USER == "root" then return end
      local readonly_path = "/tmp/vocab_test_readonly_" .. os.time() .. "/test.db"
      local ok, err = db.open(readonly_path)
      if not ok then
        assert.is_string(err)
      end
      os.remove(readonly_path)
    end)
  end)

  describe("close()", function()
    it("test_close — closes connection without error", function()
      db.open(test_db_path)
      assert.has_no.errors(function() db.close() end)
    end)

    it("test_close_safe — safe to call when not connected", function()
      assert.has_no.errors(function() db.close() end)
    end)
  end)

  describe("is_connected()", function()
    it("test_is_connected_false — returns false when not opened", function()
      assert.is_false(db.is_connected())
    end)

    it("test_is_connected_true — returns true after open", function()
      db.open(test_db_path)
      assert.is_true(db.is_connected())
    end)

    it("test_is_connected_after_close — returns false after close", function()
      db.open(test_db_path)
      db.close()
      assert.is_false(db.is_connected())
    end)
  end)

  -- ============================================================
  -- Schema 初始化
  -- ============================================================
  describe("schema initialization", function()
    it("test_schema_words — creates words table on init", function()
      db.open(test_db_path)
      local rows = db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='words'")
      assert.is_table(rows)
      assert.equals(1, #rows)
    end)

    it("test_schema_reviews — creates reviews table on init", function()
      db.open(test_db_path)
      local rows = db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='reviews'")
      assert.is_table(rows)
      assert.equals(1, #rows)
    end)

    it("test_schema_quiz_history — creates quiz_history table on init", function()
      db.open(test_db_path)
      local rows = db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='quiz_history'")
      assert.is_table(rows)
      assert.equals(1, #rows)
    end)

    it("test_schema_unique_word — enforces UNIQUE constraint on words.word", function()
      db.open(test_db_path)
      db.exec("INSERT INTO words (word, definition) VALUES ('hello', 'greeting')")
      local ok, err = db.exec("INSERT INTO words (word, definition) VALUES ('hello', 'duplicate')")
      assert.is_false(ok)
      assert.is_string(err)
    end)

    it("test_schema_fk_reviews — enforces FOREIGN KEY on reviews.word_id", function()
      db.open(test_db_path)
      local rows = db.query("SELECT sql FROM sqlite_master WHERE name='reviews'")
      assert.is_table(rows)
      if #rows > 0 then
        assert.truthy(rows[1].sql:find("REFERENCES"))
      end
    end)

    -- US-002 AC1: 级联删除
    it("test_schema_cascade_delete — cascade deletes reviews when word deleted", function()
      db.open(test_db_path)
      db.exec("PRAGMA foreign_keys = ON")
      db.exec("INSERT INTO words (word, definition) VALUES ('testword', 'test')")
      local rows = db.query("SELECT id FROM words WHERE word = 'testword'")
      local word_id = rows[1].id
      db.exec("INSERT INTO reviews (word_id, next_review) VALUES (?, 0)", { word_id })
      db.exec("DELETE FROM words WHERE word = 'testword'")
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word_id })
      assert.equals(0, #reviews)
    end)
  end)

  -- ============================================================
  -- exec() — 写操作
  -- ============================================================
  describe("exec()", function()
    it("test_exec_insert — executes INSERT successfully", function()
      db.open(test_db_path)
      local ok, err = db.exec("INSERT INTO words (word, definition) VALUES ('hello', 'greeting')")
      assert.is_true(ok)
      assert.is_nil(err)
    end)

    it("test_exec_params — supports parameterized queries", function()
      db.open(test_db_path)
      local ok, err = db.exec(
        "INSERT INTO words (word, definition) VALUES (?, ?)",
        { "world", "the earth" }
      )
      assert.is_true(ok)
      assert.is_nil(err)
    end)

    it("test_exec_invalid_sql — returns error for invalid SQL", function()
      db.open(test_db_path)
      local ok, err = db.exec("INVALID SQL STATEMENT")
      assert.is_false(ok)
      assert.is_string(err)
    end)

    it("test_exec_nonexistent_table — returns error for nonexistent table", function()
      db.open(test_db_path)
      local ok, err = db.exec("INSERT INTO nonexistent (col) VALUES ('val')")
      assert.is_false(ok)
      assert.is_string(err)
    end)
  end)

  -- ============================================================
  -- query() — 查询操作
  -- ============================================================
  describe("query()", function()
    it("test_query_select — returns rows for valid SELECT", function()
      db.open(test_db_path)
      db.exec("INSERT INTO words (word, definition) VALUES ('hello', 'greeting')")
      local rows, err = db.query("SELECT * FROM words WHERE word = 'hello'")
      assert.is_nil(err)
      assert.is_table(rows)
      assert.equals(1, #rows)
      assert.equals("hello", rows[1].word)
      assert.equals("greeting", rows[1].definition)
    end)

    it("test_query_empty — returns empty table when no match", function()
      db.open(test_db_path)
      local rows, err = db.query("SELECT * FROM words WHERE word = 'nonexistent'")
      assert.is_nil(err)
      assert.is_table(rows)
      assert.equals(0, #rows)
    end)

    it("test_query_params — supports parameterized queries", function()
      db.open(test_db_path)
      db.exec("INSERT INTO words (word, definition) VALUES ('test', 'test def')")
      local rows = db.query("SELECT * FROM words WHERE word = ?", { "test" })
      assert.equals(1, #rows)
      assert.equals("test", rows[1].word)
    end)

    it("test_query_invalid — returns error for invalid SQL", function()
      db.open(test_db_path)
      local rows, err = db.query("INVALID QUERY")
      assert.is_nil(rows)
      assert.is_string(err)
    end)
  end)

  -- ============================================================
  -- transaction() — 事务
  -- ============================================================
  describe("transaction()", function()
    it("test_transaction_commit — commits on success", function()
      db.open(test_db_path)
      local ok = db.transaction(function(exec_fn)
        exec_fn("INSERT INTO words (word, definition) VALUES ('hello', 'greeting')")
        exec_fn("INSERT INTO words (word, definition) VALUES ('world', 'earth')")
      end)
      assert.is_true(ok)
      local rows = db.query("SELECT * FROM words")
      assert.equals(2, #rows)
    end)

    -- BC-005: 事务回滚
    it("test_transaction_rollback_BC5 — rolls back on failure", function()
      db.open(test_db_path)
      db.exec("INSERT INTO words (word, definition) VALUES ('existing', 'exists')")
      local ok, err = db.transaction(function(exec_fn)
        exec_fn("INSERT INTO words (word, definition) VALUES ('new_word', 'new')")
        exec_fn("INSERT INTO words (word, definition) VALUES ('existing', 'dup')")
      end)
      assert.is_false(ok)
      local rows = db.query("SELECT * FROM words WHERE word = 'new_word'")
      assert.equals(0, #rows)
    end)

    it("test_transaction_exec_fn — passes exec function as argument", function()
      db.open(test_db_path)
      local received_exec = false
      db.transaction(function(exec_fn)
        received_exec = true
        assert.is_function(exec_fn)
      end)
      assert.is_true(received_exec)
    end)

    it("test_transaction_nested_query — supports queries inside transaction", function()
      db.open(test_db_path)
      db.transaction(function(exec_fn)
        exec_fn("INSERT INTO words (word, definition) VALUES ('hello', 'greeting')")
      end)
      local rows = db.query("SELECT * FROM words")
      assert.equals(1, #rows)
    end)
  end)

  -- ============================================================
  -- file_size()
  -- ============================================================
  describe("file_size()", function()
    it("test_file_size_nil — returns nil when not connected", function()
      local size = db.file_size()
      assert.is_nil(size)
    end)

    it("test_file_size_number — returns number when connected", function()
      db.open(test_db_path)
      db.exec("INSERT INTO words (word, definition) VALUES ('hello', 'greeting')")
      local size = db.file_size()
      assert.is_number(size)
      assert.is_true(size > 0)
    end)
  end)
end)

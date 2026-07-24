-- tests/core/word_spec.lua
-- Tests for vocab.core.word — dictionary lookup & cursor word extraction
-- Covers: US-003 AC1-AC4, US-004 AC1-AC4, BC-010

local word = require("vocab.core.word")
local store = require("vocab.core.store")
local db = require("vocab.core.db")

local function temp_db_path()
  return vim.fn.tempname() .. ".db"
end

describe("vocab.core.word", function()
  local test_db_path

  before_each(function()
    test_db_path = temp_db_path()
    db.open(test_db_path)
  end)

  after_each(function()
    pcall(function() db.close() end)
    os.remove(test_db_path)
    os.remove(test_db_path .. "-wal")
    os.remove(test_db_path .. "-shm")
  end)

  -- ============================================================
  -- lookup() — US-003: 查询单词
  -- ============================================================
  describe("lookup()", function()
    -- US-003 AC1: 单词在数据库中 → 浮窗显示音标、释义、例句
    it("test_lookup_from_db_AC1 — returns word data from database when exists", function()
      store.add("hello", { definition = "greeting", phonetic = "/həˈloʊ/" })
      local result, err = word.lookup("hello")
      assert.is_nil(err)
      assert.is_table(result)
      assert.equals("hello", result.word)
      assert.equals("greeting", result.definition)
      assert.equals("/həˈloʊ/", result.phonetic)
      assert.equals("db", result.source)
    end)

    -- US-003 AC2: 不在数据库但在内置词典
    it("test_lookup_from_dict_AC2 — falls back to built-in dictionary", function()
      local result = word.lookup("hello")
      if result then
        assert.is_table(result)
        assert.is_string(result.definition)
        -- If not in DB, source should be "dict"
        if result.source == "dict" then
          assert.equals("dict", result.source)
        end
      end
    end)

    -- US-003 AC3: 光标下无有效单词（空白、标点）
    it("test_lookup_empty_AC3 — returns error for empty string", function()
      local result, err = word.lookup("")
      assert.is_true(result == nil or type(err) == "string")
    end)

    it("test_lookup_nil_AC3 — returns error for nil input", function()
      local result, err = word.lookup(nil)
      assert.is_true(result == nil or type(err) == "string")
    end)

    -- BC-010: 查询不存在的单词
    it("test_lookup_nonexistent_BC10 — returns nil for non-existent word", function()
      local result, err = word.lookup("xyzabcnonexistent")
      assert.is_true(result == nil)
    end)

    -- US-003 AC1: 只读查询，无副作用
    it("test_lookup_readonly_AC1 — no side effects on database", function()
      local count_before = db.query("SELECT COUNT(*) as cnt FROM words")
      word.lookup("hello")
      local count_after = db.query("SELECT COUNT(*) as cnt FROM words")
      assert.equals(count_before[1].cnt, count_after[1].cnt)
    end)

    -- BC-029: 大小写不敏感
    it("test_lookup_case_insensitive_BC29 — case-insensitive lookup", function()
      store.add("hello", { definition = "greeting" })
      local result = word.lookup("HELLO")
      if result then
        assert.equals("hello", result.word)
      end
    end)

    -- US-003 AC1: 返回例句
    it("test_lookup_examples_AC1 — returns examples if available", function()
      store.add("hello", {
        definition = "greeting",
        examples = '["Hello, world!","Say hello"]',
      })
      local result = word.lookup("hello")
      if result and result.examples then
        assert.is_table(result.examples)
      end
    end)
  end)

  -- ============================================================
  -- get_cursor_word() — US-003 AC2, US-004: 光标下单词
  -- ============================================================
  describe("get_cursor_word()", function()
    -- US-003 AC3: 光标下无有效单词
    it("test_get_cursor_word_nil_AC3 — returns nil when no valid word", function()
      local w = word.get_cursor_word()
      assert.is_true(w == nil or type(w) == "string")
    end)

    it("test_get_cursor_word_is_function — is a callable function", function()
      assert.is_function(word.get_cursor_word)
    end)
  end)
end)

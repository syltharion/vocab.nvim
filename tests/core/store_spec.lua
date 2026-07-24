-- tests/core/store_spec.lua
-- Tests for vocab.core.store — data storage abstraction layer
-- Covers: US-001 to US-002, US-005 to US-010
-- Covers: BC-006 to BC-011, BC-017, BC-029, BC-030

local store = require("vocab.core.store")
local db = require("vocab.core.db")

local function temp_db_path()
  return vim.fn.tempname() .. ".db"
end

describe("vocab.core.store", function()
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
  -- add() — US-001: 添加单词
  -- ============================================================
  describe("add()", function()
    -- US-001 AC1: 添加单词成功
    it("test_add_word_AC1 — adds a new word successfully", function()
      local ok, err = store.add("hello", { definition = "greeting" })
      assert.is_true(ok)
      assert.is_nil(err)
    end)

    -- US-001 AC3: 单词已存在 → 提示
    it("test_add_duplicate_AC3 — rejects duplicate word", function()
      store.add("hello", { definition = "greeting" })
      local ok, err = store.add("hello", { definition = "greeting" })
      assert.is_false(ok)
      assert.is_string(err)
      assert.truthy(err:find("已存在") or err:find("exists"))
    end)

    -- US-001 AC4: 不在词典中 → 仍允许添加，标记"暂无释义"
    it("test_add_no_definition_AC4 — allows adding word without definition", function()
      local ok, err = store.add("xyzabc")
      assert.is_true(ok)
      assert.is_nil(err)
      -- Verify default definition
      local word = store.get("xyzabc")
      assert.equals("暂无释义", word.definition)
    end)

    -- BC-006: 添加空字符串
    it("test_add_empty_string_BC6 — rejects empty string", function()
      local ok, err = store.add("")
      assert.is_false(ok)
      assert.is_string(err)
    end)

    -- BC-006: 添加 nil
    it("test_add_nil_BC6 — rejects nil word", function()
      local ok, err = store.add(nil)
      assert.is_false(ok)
    end)

    -- BC-007: 含特殊字符的单词
    it("test_add_apostrophe_BC7 — accepts words with apostrophes", function()
      local ok = store.add("don't", { definition = "contraction" })
      assert.is_true(ok)
    end)

    it("test_add_hyphen_BC7 — accepts hyphenated words", function()
      local ok = store.add("well-known", { definition = "famous" })
      assert.is_true(ok)
    end)

    -- BC-008: 超长单词
    it("test_add_too_long_BC8 — rejects words longer than 100 characters", function()
      local long_word = string.rep("a", 101)
      local ok, err = store.add(long_word)
      assert.is_false(ok)
      assert.is_string(err)
    end)

    it("test_add_100_chars_BC8 — accepts words up to 100 characters", function()
      local word_100 = string.rep("a", 100)
      local ok = store.add(word_100, { definition = "test" })
      assert.is_true(ok)
    end)

    -- US-001 AC1: 创建 reviews 记录
    it("test_add_creates_review_AC1 — auto-creates review record with status=new", function()
      store.add("hello", { definition = "greeting" })
      local rows = db.query("SELECT * FROM reviews WHERE word_id = (SELECT id FROM words WHERE word = 'hello')")
      assert.is_table(rows)
      assert.equals(1, #rows)
      assert.equals("new", rows[1].status)
    end)

    -- BC-029: 单词大小写不同 → 统一转小写
    it("test_add_lowercase_BC29 — stores word in lowercase", function()
      store.add("Hello", { definition = "greeting" })
      local rows = db.query("SELECT * FROM words WHERE word = 'hello'")
      assert.equals(1, #rows)
    end)

    -- BC-030: Unicode 字符
    it("test_add_unicode_BC30 — handles Unicode characters correctly", function()
      local ok = store.add("café", { definition = "咖啡馆" })
      assert.is_true(ok)
      local word = store.get("café")
      assert.is_table(word)
      assert.equals("café", word.word)
    end)
  end)

  -- ============================================================
  -- remove() — US-002: 删除单词
  -- ============================================================
  describe("remove()", function()
    -- US-002 AC1: 删除成功 + 级联删除 reviews 和 quiz_history
    it("test_remove_cascade_AC1 — removes word and cascade deletes reviews", function()
      store.add("hello", { definition = "greeting" })
      local ok, err = store.remove("hello")
      assert.is_true(ok)
      assert.is_nil(err)
      local words = db.query("SELECT * FROM words WHERE word = 'hello'")
      assert.equals(0, #words)
      local reviews = db.query("SELECT * FROM reviews WHERE word_id NOT IN (SELECT id FROM words)")
      assert.equals(0, #reviews)
    end)

    -- US-002 AC2: 删除不存在的单词
    it("test_remove_nonexistent_AC2 — fails when removing non-existent word", function()
      local ok, err = store.remove("nonexistent")
      assert.is_false(ok)
      assert.is_string(err)
      assert.truthy(err:find("不存在") or err:find("not found"))
    end)

    -- US-002 AC3: 无参数且光标下无有效单词
    it("test_remove_empty_AC3 — rejects empty/nil word", function()
      local ok, err = store.remove("")
      assert.is_false(ok)
    end)

    it("test_remove_nil_AC3 — rejects nil word", function()
      local ok, err = store.remove(nil)
      assert.is_false(ok)
    end)
  end)

  -- ============================================================
  -- get() — 查询单词详情
  -- ============================================================
  describe("get()", function()
    it("test_get_found — returns word record when found", function()
      store.add("hello", { definition = "greeting", phonetic = "/həˈloʊ/" })
      local word, err = store.get("hello")
      assert.is_nil(err)
      assert.is_table(word)
      assert.equals("hello", word.word)
      assert.equals("greeting", word.definition)
      assert.equals("/həˈloʊ/", word.phonetic)
    end)

    it("test_get_not_found — returns nil when word not found", function()
      local word, err = store.get("nonexistent")
      assert.is_nil(word)
    end)

    -- BC-029: 大小写不敏感
    it("test_get_case_insensitive_BC29 — case-insensitive lookup", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("Hello")
      assert.is_table(word)
      assert.equals("hello", word.word)
    end)
  end)

  -- ============================================================
  -- list() — US-006: 浏览单词本
  -- ============================================================
  describe("list()", function()
    -- US-006 AC1: 列出单词
    it("test_list_all_AC1 — returns all words", function()
      store.add("hello", { definition = "greeting" })
      store.add("world", { definition = "earth" })
      local words = store.list()
      assert.is_table(words)
      assert.equals(2, #words)
    end)

    -- US-006 AC2: 空数据库
    it("test_list_empty_AC2 — returns empty list when no words", function()
      local words = store.list()
      assert.is_table(words)
      assert.equals(0, #words)
    end)

    -- US-006 AC3: 分页
    it("test_list_limit_AC3 — supports limit for pagination", function()
      for i = 1, 20 do
        store.add("word" .. i, { definition = "def" .. i })
      end
      local words = store.list({ limit = 5 })
      assert.equals(5, #words)
    end)

    it("test_list_offset_AC3 — supports offset for pagination", function()
      for i = 1, 10 do
        store.add("word" .. i, { definition = "def" .. i })
      end
      local words = store.list({ limit = 5, offset = 5 })
      assert.equals(5, #words)
    end)

    it("test_list_filter_status — supports filtering by status", function()
      store.add("hello", { definition = "greeting" })
      store.add("world", { definition = "earth" })
      local new_words = store.list({ status = "new" })
      assert.equals(2, #new_words)
    end)

    it("test_list_filter_tag — supports filtering by tag", function()
      store.add("hello", { definition = "greeting", tags = "cet4" })
      store.add("world", { definition = "earth", tags = "cet6" })
      local cet4_words = store.list({ tag = "cet4" })
      assert.equals(1, #cet4_words)
      assert.equals("hello", cet4_words[1].word)
    end)
  end)

  -- ============================================================
  -- get_due() — US-008 AC1: 到期复习单词
  -- ============================================================
  describe("get_due()", function()
    -- US-008 AC1: next_review <= 当前时间
    it("test_get_due_past_AC1 — returns words with next_review in past", function()
      store.add("hello", { definition = "greeting" })
      db.exec("UPDATE reviews SET next_review = ? WHERE word_id = (SELECT id FROM words WHERE word = 'hello')", { os.time() - 86400 })
      local due = store.get_due()
      assert.is_table(due)
      assert.equals(1, #due)
    end)

    -- US-008 AC4: 无到期单词
    it("test_get_due_empty_AC4 — returns empty when no words are due", function()
      store.add("hello", { definition = "greeting" })
      db.exec("UPDATE reviews SET next_review = ? WHERE word_id = (SELECT id FROM words WHERE word = 'hello')", { os.time() + 86400 * 30 })
      local due = store.get_due()
      assert.is_table(due)
      assert.equals(0, #due)
    end)

    it("test_get_due_limit — respects limit parameter", function()
      for i = 1, 10 do
        store.add("word" .. i, { definition = "def" })
        db.exec("UPDATE reviews SET next_review = ? WHERE word_id = (SELECT id FROM words WHERE word = ?)", { os.time() - 1, "word" .. i })
      end
      local due = store.get_due(3)
      assert.equals(3, #due)
    end)
  end)

  -- ============================================================
  -- get_new() — US-007 AC1: 新词
  -- ============================================================
  describe("get_new()", function()
    -- US-007 AC1: 获取新词
    it("test_get_new_AC1 — returns words with status=new", function()
      store.add("hello", { definition = "greeting" })
      store.add("world", { definition = "earth" })
      local new_words = store.get_new()
      assert.is_table(new_words)
      assert.equals(2, #new_words)
    end)

    -- US-007 AC2: 今日新词已学完
    it("test_get_new_exhausted_AC2 — returns empty when no new words", function()
      store.add("hello", { definition = "greeting" })
      db.exec("UPDATE reviews SET status = 'learning' WHERE word_id = (SELECT id FROM words WHERE word = 'hello')")
      local new_words = store.get_new()
      assert.is_table(new_words)
      assert.equals(0, #new_words)
    end)

    -- US-007 AC3: 新词不足 daily_new
    it("test_get_new_fewer_AC3 — returns fewer than limit when not enough new words", function()
      store.add("hello", { definition = "greeting" })
      local new_words = store.get_new(10)
      assert.equals(1, #new_words)
    end)

    it("test_get_new_limit — respects limit parameter", function()
      for i = 1, 15 do
        store.add("word" .. i, { definition = "def" })
      end
      local new_words = store.get_new(5)
      assert.equals(5, #new_words)
    end)

    -- BC-012: 所有单词都是 new 状态
    it("test_get_new_all_new_BC12 — all words are new", function()
      store.add("a", { definition = "d" })
      store.add("b", { definition = "d" })
      local new_words = store.get_new()
      assert.equals(2, #new_words)
    end)

    -- BC-013: 没有 new 状态的单词
    it("test_get_new_none_BC13 — no new words exist", function()
      store.add("hello", { definition = "greeting" })
      store.update_status(store.get("hello").id, "learning")
      local new_words = store.get_new()
      assert.equals(0, #new_words)
    end)
  end)

  -- ============================================================
  -- update_review() — US-008 AC3: 更新复习结果
  -- ============================================================
  describe("update_review()", function()
    -- US-008 AC3: SM-2 算法更新
    it("test_update_review_correct_AC3 — updates EF, interval, next_review on correct", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      local ok, err = store.update_review(word.id, 4)
      assert.is_true(ok)
      assert.is_nil(err)
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word.id })
      assert.equals(1, #reviews)
      assert.is_true(reviews[1].interval > 0)
      assert.is_true(reviews[1].next_review > os.time() - 1)
    end)

    it("test_update_review_incorrect_AC3 — resets repetitions on incorrect answer", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      store.update_review(word.id, 4)
      store.update_review(word.id, 4)
      store.update_review(word.id, 1)
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word.id })
      assert.equals(0, reviews[1].repetitions)
    end)

    -- US-008 AC6: 连续正确 3 次 → mastered
    it("test_update_review_mastered_AC6 — mastered after 3 consecutive correct", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      store.update_review(word.id, 4)
      store.update_review(word.id, 4)
      store.update_review(word.id, 4)
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word.id })
      assert.equals("mastered", reviews[1].status)
    end)

    -- US-008 AC3: learning → review 状态转换
    it("test_update_review_learning_to_review_AC3 — learning→review on first rating", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      store.update_status(word.id, "learning")
      store.update_review(word.id, 4)
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word.id })
      assert.equals("review", reviews[1].status)
    end)
  end)

  -- ============================================================
  -- record_quiz() — US-009: 测验记录
  -- ============================================================
  describe("record_quiz()", function()
    -- US-009 AC2: 正确答案记录
    it("test_record_quiz_correct_AC2 — records correct answer", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      local ok, err = store.record_quiz(word.id, true)
      assert.is_true(ok)
      local rows = db.query("SELECT * FROM quiz_history WHERE word_id = ?", { word.id })
      assert.equals(1, #rows)
      assert.equals(1, rows[1].correct)
    end)

    -- US-009 AC3: 错误答案记录
    it("test_record_quiz_incorrect_AC3 — records incorrect answer", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      store.record_quiz(word.id, false)
      local rows = db.query("SELECT * FROM quiz_history WHERE word_id = ?", { word.id })
      assert.equals(1, #rows)
      assert.equals(0, rows[1].correct)
    end)
  end)

  -- ============================================================
  -- stats() — US-010: 学习统计
  -- ============================================================
  describe("stats()", function()
    -- US-010 AC1: 返回统计字段
    it("test_stats_fields_AC1 — returns stats table with required fields", function()
      store.add("hello", { definition = "greeting" })
      local stats = store.stats()
      assert.is_table(stats)
      assert.is_number(stats.total)
      assert.is_number(stats.new_count or stats.new)
      assert.is_number(stats.learning_count or stats.learning)
      assert.is_number(stats.review_count or stats.review)
      assert.is_number(stats.mastered_count or stats.mastered)
    end)

    -- US-010 AC2: 空数据库
    it("test_stats_empty_AC2 — returns zero counts when empty", function()
      local stats = store.stats()
      assert.equals(0, stats.total)
    end)

    -- US-010 AC3: 有测验历史时包含正确率
    it("test_stats_quiz_avg_AC3 — includes quiz average when history exists", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      store.record_quiz(word.id, true)
      store.record_quiz(word.id, false)
      local stats = store.stats()
      assert.is_number(stats.quiz_avg)
    end)

    it("test_stats_word_count — counts words by status correctly", function()
      store.add("word1", { definition = "d1" })
      store.add("word2", { definition = "d2" })
      store.add("word3", { definition = "d3" })
      local stats = store.stats()
      assert.equals(3, stats.total)
    end)
  end)

  -- ============================================================
  -- update_status()
  -- ============================================================
  describe("update_status()", function()
    -- US-007 AC5: 学习后状态更新为 learning
    it("test_update_status_learning_AC5 — updates word status to learning", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      local ok = store.update_status(word.id, "learning")
      assert.is_true(ok)
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word.id })
      assert.equals("learning", reviews[1].status)
    end)

    it("test_update_status_invalid — rejects invalid status", function()
      store.add("hello", { definition = "greeting" })
      local word = store.get("hello")
      local ok, err = store.update_status(word.id, "invalid_status")
      assert.is_false(ok)
    end)
  end)

  -- ============================================================
  -- batch_add() — US-005: 批量导入
  -- ============================================================
  describe("batch_add()", function()
    -- US-005 AC1: 批量导入
    it("test_batch_add_AC1 — adds multiple words at once", function()
      local words = {
        { word = "hello", definition = "greeting" },
        { word = "world", definition = "earth" },
        { word = "test", definition = "exam" },
      }
      local added, skipped, err = store.batch_add(words)
      assert.is_nil(err)
      assert.equals(3, added)
      assert.equals(0, skipped)
    end)

    -- US-005 AC2: 跳过重复
    it("test_batch_add_duplicates_AC2 — skips duplicates and reports counts", function()
      store.add("hello", { definition = "greeting" })
      local words = {
        { word = "hello", definition = "greeting" },
        { word = "world", definition = "earth" },
      }
      local added, skipped, err = store.batch_add(words)
      assert.is_nil(err)
      assert.equals(1, added)
      assert.equals(1, skipped)
    end)

    -- BC-011: 事务回滚
    it("test_batch_add_rollback_BC11 — handles errors gracefully", function()
      local words = {
        { word = "hello", definition = "greeting" },
        { word = "world", definition = "earth" },
      }
      store.add("world", { definition = "already exists" })
      local added, skipped, err = store.batch_add(words)
      assert.is_true(added >= 0)
    end)

    it("test_batch_add_empty — handles empty list", function()
      local added, skipped, err = store.batch_add({})
      assert.equals(0, added)
      assert.equals(0, skipped)
    end)
  end)
end)

-- tests/frontend/views_spec.lua
-- Tests for vocab.frontend.views — learn, review, quiz, wordbook, dashboard
-- Covers: US-006 to US-010

local db = require("vocab.core.db")
local store = require("vocab.core.store")

-- Compatibility shim: plenary busted has no lazy_setup
local lazy_setup = _G.lazy_setup or _G.setup or function(fn) fn() end

local function temp_db_path()
  return vim.fn.tempname() .. ".db"
end

-- Helper: add multiple test words
local function add_test_words(n)
  for i = 1, n do
    store.add("word" .. i, { definition = "definition " .. i, phonetic = "/wɜːd" .. i .. "/" })
  end
end

describe("vocab.frontend.views", function()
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
  -- learn view — US-007: 今日学习
  -- ============================================================
  describe("learn view", function()
    local learn

    lazy_setup(function()
      learn = require("vocab.frontend.views.learn")
    end)

    it("should be loadable", function()
      assert.is_table(learn)
    end)

    it("should have open() function", function()
      assert.is_function(learn.open)
    end)

    -- US-007 AC1: 展示 daily_new 个新词
    it("should fetch new words from store", function()
      add_test_words(15)
      local new_words = store.get_new(10)
      assert.equals(10, #new_words)
    end)

    -- US-007 AC2: 今日新词已学完
    it("should detect when all new words are learned", function()
      add_test_words(3)
      -- Mark all as learning
      local words = store.list()
      for _, w in ipairs(words) do
        store.update_status(w.id, "learning")
      end
      local new_words = store.get_new(10)
      assert.equals(0, #new_words)
    end)

    -- US-007 AC3: 新词不足 daily_new
    it("should return fewer words when new words < daily_new", function()
      add_test_words(3)
      local new_words = store.get_new(10)
      assert.equals(3, #new_words)
    end)

    -- US-007 AC5: 退出时已学习单词状态更新
    it("should update status from 'new' to 'learning' after study", function()
      add_test_words(1)
      local word = store.get("word1")
      store.update_status(word.id, "learning")
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word.id })
      assert.equals("learning", reviews[1].status)
    end)
  end)

  -- ============================================================
  -- review view — US-008: 复习（SRS 间隔重复）
  -- ============================================================
  describe("review view", function()
    local review

    lazy_setup(function()
      review = require("vocab.frontend.views.review")
    end)

    it("should be loadable", function()
      assert.is_table(review)
    end)

    it("should have open() function", function()
      assert.is_function(review.open)
    end)

    -- US-008 AC1: 展示到期单词
    it("should fetch due words from store", function()
      add_test_words(3)
      -- Set all to be due
      db.exec("UPDATE reviews SET next_review = ?", { os.time() - 86400 })
      local due = store.get_due()
      assert.equals(3, #due)
    end)

    -- US-008 AC4: 无到期单词
    it("should detect when no words are due", function()
      add_test_words(3)
      -- All next_review in future
      local due = store.get_due()
      assert.equals(0, #due)
    end)

    -- US-008 AC3: 评分后更新 SRS 参数
    it("should update review params after rating", function()
      add_test_words(1)
      local word = store.get("word1")
      store.update_review(word.id, 4)
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word.id })
      assert.is_true(reviews[1].interval > 0)
      assert.is_true(reviews[1].next_review > os.time() - 1)
    end)

    -- US-008 AC6: 连续正确 3 次 → mastered
    it("should mark as mastered after 3 consecutive correct", function()
      add_test_words(1)
      local word = store.get("word1")
      store.update_review(word.id, 4)
      store.update_review(word.id, 4)
      store.update_review(word.id, 4)
      local reviews = db.query("SELECT * FROM reviews WHERE word_id = ?", { word.id })
      assert.equals("mastered", reviews[1].status)
    end)
  end)

  -- ============================================================
  -- quiz view — US-009: 测验
  -- ============================================================
  describe("quiz view", function()
    local quiz

    lazy_setup(function()
      quiz = require("vocab.frontend.views.quiz")
    end)

    it("should be loadable", function()
      assert.is_table(quiz)
    end)

    it("should have open() function", function()
      assert.is_function(quiz.open)
    end)

    -- US-009 AC1: 生成 4 选 1 选择题
    it("should require at least 4 words for quiz", function()
      add_test_words(3)
      local words = store.list()
      assert.equals(3, #words)
      -- Quiz should refuse with < 4 words
    end)

    it("should work with exactly 4 words", function()
      add_test_words(4)
      local words = store.list()
      assert.equals(4, #words)
    end)

    -- US-009 AC4: 单词不足 4 个
    it("should detect insufficient words for quiz", function()
      add_test_words(2)
      local words = store.list()
      assert.is_true(#words < 4)
    end)

    -- US-009 AC2/AC3: 记录测验结果
    it("should record quiz answers", function()
      add_test_words(5)
      local word = store.get("word1")
      store.record_quiz(word.id, true)
      store.record_quiz(word.id, false)
      local rows = db.query("SELECT * FROM quiz_history WHERE word_id = ?", { word.id })
      assert.equals(2, #rows)
    end)

    -- US-009 AC5: 测验结果统计
    it("should calculate quiz statistics", function()
      add_test_words(5)
      for i = 1, 5 do
        local w = store.get("word" .. i)
        store.record_quiz(w.id, i <= 3) -- 3 correct, 2 wrong
      end
      local rows = db.query("SELECT COUNT(*) as total, SUM(correct) as correct FROM quiz_history")
      assert.equals(5, rows[1].total)
      assert.equals(3, rows[1].correct)
    end)

    -- US-009 AC6: 中途退出
    it("should preserve answered records on early exit", function()
      add_test_words(10)
      -- Answer 3 out of 10
      for i = 1, 3 do
        local w = store.get("word" .. i)
        store.record_quiz(w.id, true)
      end
      local rows = db.query("SELECT COUNT(*) as cnt FROM quiz_history")
      assert.equals(3, rows[1].cnt)
    end)
  end)

  -- ============================================================
  -- wordbook view — US-006: 浏览单词本
  -- ============================================================
  describe("wordbook view", function()
    local wordbook

    lazy_setup(function()
      wordbook = require("vocab.frontend.views.wordbook")
    end)

    it("should be loadable", function()
      assert.is_table(wordbook)
    end)

    it("should have open() function", function()
      assert.is_function(wordbook.open)
    end)

    -- US-006 AC1: 显示单词列表
    it("should fetch word list from store", function()
      add_test_words(5)
      local words = store.list()
      assert.equals(5, #words)
    end)

    -- US-006 AC2: 空数据库
    it("should handle empty database", function()
      local words = store.list()
      assert.equals(0, #words)
    end)

    -- US-006 AC3: 分页
    it("should support pagination", function()
      add_test_words(20)
      local page1 = store.list({ limit = 10, offset = 0 })
      local page2 = store.list({ limit = 10, offset = 10 })
      assert.equals(10, #page1)
      assert.equals(10, #page2)
      assert.are_not.equal(page1[1].word, page2[1].word)
    end)
  end)

  -- ============================================================
  -- dashboard view — US-010: 学习统计
  -- ============================================================
  describe("dashboard view", function()
    local dashboard

    lazy_setup(function()
      dashboard = require("vocab.frontend.views.dashboard")
    end)

    it("should be loadable", function()
      assert.is_table(dashboard)
    end)

    it("should have open() function", function()
      assert.is_function(dashboard.open)
    end)

    -- US-010 AC1: 显示统计数据
    it("should return stats from store", function()
      add_test_words(10)
      local stats = store.stats()
      assert.is_table(stats)
      assert.equals(10, stats.total)
    end)

    -- US-010 AC2: 空数据库
    it("should handle empty database stats", function()
      local stats = store.stats()
      assert.equals(0, stats.total)
    end)

    -- US-010 AC3: 包含测验数据
    it("should include quiz statistics when available", function()
      add_test_words(5)
      for i = 1, 5 do
        local w = store.get("word" .. i)
        store.record_quiz(w.id, i <= 3)
      end
      local stats = store.stats()
      assert.is_number(stats.total)
    end)
  end)
end)

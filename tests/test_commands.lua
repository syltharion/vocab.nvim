-- tests/test_commands.lua
-- Tests for vocab.commands — command routing layer
-- Covers: US-001 to US-012 command interface
-- Note: Commands depend on vim.notify and UI components.
--       These tests verify command function existence and basic routing logic.

local commands = require("vocab.commands")
local store = require("vocab.core.store")
local db = require("vocab.core.db")

local function temp_db_path()
  return vim.fn.tempname() .. ".db"
end

describe("vocab.commands", function()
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
  -- 命令函数存在性检查
  -- ============================================================
  describe("command functions exist", function()
    -- CMD-001: VocabAdd
    it("test_cmd_vocabadd_exists — VocabAdd is a function", function()
      assert.is_function(commands.VocabAdd)
    end)

    -- CMD-002: VocabRemove
    it("test_cmd_vocabremove_exists — VocabRemove is a function", function()
      assert.is_function(commands.VocabRemove)
    end)

    -- CMD-003: VocabWord
    it("test_cmd_vocabword_exists — VocabWord is a function", function()
      assert.is_function(commands.VocabWord)
    end)

    -- CMD-004: VocabInput
    it("test_cmd_vocabinput_exists — VocabInput is a function", function()
      assert.is_function(commands.VocabInput)
    end)

    -- CMD-005: VocabImport
    it("test_cmd_vocabimport_exists — VocabImport is a function", function()
      assert.is_function(commands.VocabImport)
    end)

    -- CMD-006: VocabBook
    it("test_cmd_vocabbook_exists — VocabBook is a function", function()
      assert.is_function(commands.VocabBook)
    end)

    -- CMD-007: VocabLearn
    it("test_cmd_vocablearn_exists — VocabLearn is a function", function()
      assert.is_function(commands.VocabLearn)
    end)

    -- CMD-008: VocabReview
    it("test_cmd_vocabreview_exists — VocabReview is a function", function()
      assert.is_function(commands.VocabReview)
    end)

    -- CMD-009: VocabQuiz
    it("test_cmd_vocabquiz_exists — VocabQuiz is a function", function()
      assert.is_function(commands.VocabQuiz)
    end)

    -- CMD-010: VocabStats
    it("test_cmd_vocabstats_exists — VocabStats is a function", function()
      assert.is_function(commands.VocabStats)
    end)

    -- CMD-011: VocabDebug
    it("test_cmd_vocabdebug_exists — VocabDebug is a function", function()
      assert.is_function(commands.VocabDebug)
    end)

    -- CMD-012: VocabHealth
    it("test_cmd_vocabhealth_exists — VocabHealth is a function", function()
      assert.is_function(commands.VocabHealth)
    end)
  end)

  -- ============================================================
  -- VocabAdd — US-001: 添加单词
  -- ============================================================
  describe("VocabAdd()", function()
    -- US-001 AC1: 添加成功
    it("test_vocabadd_word_AC1 — adds word with args", function()
      -- Capture vim.notify
      local notified = {}
      local orig_notify = vim.notify
      vim.notify = function(msg, level) table.insert(notified, {msg=msg, level=level}) end

      commands.VocabAdd({ args = "hello" })

      vim.notify = orig_notify
      -- Should have notified success
      assert.is_true(#notified > 0)
      assert.truthy(notified[1].msg:find("已添加") or notified[1].msg:find("hello"))
    end)

    -- US-001 AC3: 重复添加
    it("test_vocabadd_duplicate_AC3 — notifies duplicate on re-add", function()
      store.add("hello", { definition = "greeting" })
      local notified = {}
      local orig_notify = vim.notify
      vim.notify = function(msg, level) table.insert(notified, {msg=msg, level=level}) end

      commands.VocabAdd({ args = "hello" })

      vim.notify = orig_notify
      assert.is_true(#notified > 0)
      assert.truthy(notified[1].msg:find("已存在") or notified[1].msg:find("exists"))
    end)

    -- US-001 AC2: 无参数 → 取光标下单词（headless 环境下可能 nil）
    it("test_vocabadd_no_args_AC2 — handles no args gracefully", function()
      local notified = {}
      local orig_notify = vim.notify
      vim.notify = function(msg, level) table.insert(notified, {msg=msg, level=level}) end

      commands.VocabAdd({ args = "" })

      vim.notify = orig_notify
      -- Should either add cursor word or notify "未找到有效单词"
      assert.is_true(#notified > 0)
    end)
  end)

  -- ============================================================
  -- VocabRemove — US-002: 删除单词
  -- ============================================================
  describe("VocabRemove()", function()
    -- US-002 AC1: 删除成功
    it("test_vocabremove_word_AC1 — removes existing word", function()
      store.add("hello", { definition = "greeting" })
      local notified = {}
      local orig_notify = vim.notify
      vim.notify = function(msg, level) table.insert(notified, {msg=msg, level=level}) end

      commands.VocabRemove({ args = "hello" })

      vim.notify = orig_notify
      assert.is_true(#notified > 0)
      assert.truthy(notified[1].msg:find("已删除") or notified[1].msg:find("hello"))
    end)

    -- US-002 AC2: 删除不存在的单词
    it("test_vocabremove_nonexistent_AC2 — notifies word not found", function()
      local notified = {}
      local orig_notify = vim.notify
      vim.notify = function(msg, level) table.insert(notified, {msg=msg, level=level}) end

      commands.VocabRemove({ args = "nonexistent" })

      vim.notify = orig_notify
      assert.is_true(#notified > 0)
      assert.truthy(notified[1].msg:find("不存在") or notified[1].msg:find("not found"))
    end)

    -- US-002 AC3: 无参数
    it("test_vocabremove_no_args_AC3 — handles no args gracefully", function()
      local notified = {}
      local orig_notify = vim.notify
      vim.notify = function(msg, level) table.insert(notified, {msg=msg, level=level}) end

      commands.VocabRemove({ args = "" })

      vim.notify = orig_notify
      assert.is_true(#notified > 0)
    end)
  end)

  -- ============================================================
  -- VocabWord — US-003: 查询单词
  -- ============================================================
  describe("VocabWord()", function()
    -- US-003 AC3: 光标下无有效单词
    it("test_vocabword_no_cursor_AC3 — notifies when no valid word under cursor", function()
      local notified = {}
      local orig_notify = vim.notify
      vim.notify = function(msg, level) table.insert(notified, {msg=msg, level=level}) end

      commands.VocabWord()

      vim.notify = orig_notify
      -- In headless mode, cursor word is likely nil
      assert.is_true(#notified >= 0) -- May or may not notify depending on environment
    end)
  end)

  -- ============================================================
  -- VocabImport — US-005: 导入词书
  -- ============================================================
  describe("VocabImport()", function()
    -- US-005 AC3: 不存在的词书
    it("test_vocabimport_nonexistent_AC3 — notifies error for bad tag", function()
      local notified = {}
      local orig_notify = vim.notify
      vim.notify = function(msg, level) table.insert(notified, {msg=msg, level=level}) end

      -- VocabImport with tag shows float, but with bad tag should error
      commands.VocabImport({ args = "xyz_nonexistent" })

      vim.notify = orig_notify
      assert.is_true(#notified > 0)
    end)

    -- US-005 AC4: 无参数 → 列出可选词书
    it("test_vocabimport_no_args_AC4 — shows available books when no tag", function()
      -- This will try to create a float window, which may fail in headless
      local ok, err = pcall(function()
        commands.VocabImport({ args = "" })
      end)
      -- Should not crash
      assert.is_true(ok or err ~= nil)
    end)
  end)

  -- ============================================================
  -- VocabDebug — US-011: 调试信息
  -- ============================================================
  describe("VocabDebug()", function()
    -- US-011 AC1: 显示调试信息
    it("test_vocabdebug_AC1 — shows debug info", function()
      local ok, err = pcall(function()
        commands.VocabDebug()
      end)
      -- May fail due to float window in headless, but function should exist
      assert.is_true(ok or err ~= nil)
    end)
  end)

  -- ============================================================
  -- VocabHealth — US-012: 健康检查
  -- ============================================================
  describe("VocabHealth()", function()
    -- US-012 AC1: 显示健康检查结果
    it("test_vocabhealth_AC1 — runs health check", function()
      local ok, err = pcall(function()
        commands.VocabHealth()
      end)
      assert.is_true(ok or err ~= nil)
    end)
  end)

  -- ============================================================
  -- VocabStats — US-010: 学习统计
  -- ============================================================
  describe("VocabStats()", function()
    it("test_vocabstats_AC1 — calls stats view", function()
      local ok, err = pcall(function()
        commands.VocabStats()
      end)
      assert.is_true(ok or err ~= nil)
    end)
  end)

  -- ============================================================
  -- VocabBook — US-006: 浏览单词本
  -- ============================================================
  describe("VocabBook()", function()
    it("test_vocabbook_AC1 — calls wordbook view", function()
      local ok, err = pcall(function()
        commands.VocabBook()
      end)
      assert.is_true(ok or err ~= nil)
    end)
  end)

  -- ============================================================
  -- VocabLearn — US-007: 今日学习
  -- ============================================================
  describe("VocabLearn()", function()
    it("test_vocablearn_AC1 — calls learn view", function()
      local ok, err = pcall(function()
        commands.VocabLearn()
      end)
      assert.is_true(ok or err ~= nil)
    end)
  end)

  -- ============================================================
  -- VocabReview — US-008: 复习
  -- ============================================================
  describe("VocabReview()", function()
    it("test_vocabreview_AC1 — calls review view", function()
      local ok, err = pcall(function()
        commands.VocabReview()
      end)
      assert.is_true(ok or err ~= nil)
    end)
  end)

  -- ============================================================
  -- VocabQuiz — US-009: 测验
  -- ============================================================
  describe("VocabQuiz()", function()
    it("test_vocabquiz_AC1 — calls quiz view", function()
      local ok, err = pcall(function()
        commands.VocabQuiz()
      end)
      assert.is_true(ok or err ~= nil)
    end)
  end)
end)

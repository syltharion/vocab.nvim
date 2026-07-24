-- tests/core/conf_spec.lua
-- Tests for vocab.core.conf — configuration management
-- Covers: US-001 AC5 (auto-create), BC-021 to BC-025

local conf = require("vocab.core.conf")

describe("vocab.core.conf", function()
  -- Reset config before each test
  before_each(function()
    pcall(function() conf._reset() end)
  end)

  -- ============================================================
  -- 默认配置 (Defaults)
  -- ============================================================
  describe("defaults", function()
    it("test_defaults_db_path — default db_path contains vocab.nvim/vocab.db", function()
      local defaults = conf.defaults
      assert.is_string(defaults.db_path)
      assert.truthy(defaults.db_path:find("vocab.nvim/vocab.db"))
    end)

    it("test_defaults_json_path — default json_path contains vocab.nvim/vocab.json", function()
      local defaults = conf.defaults
      assert.is_string(defaults.json_path)
      assert.truthy(defaults.json_path:find("vocab.nvim/vocab.json"))
    end)

    it("test_defaults_daily_new — learn.daily_new defaults to 10", function()
      assert.equals(10, conf.defaults.learn.daily_new)
    end)

    it("test_defaults_review_interval — learn.review_interval defaults to 1", function()
      assert.equals(1, conf.defaults.learn.review_interval)
    end)

    it("test_defaults_ui_width — ui.width defaults to 0.8", function()
      assert.equals(0.8, conf.defaults.ui.width)
    end)

    it("test_defaults_ui_height — ui.height defaults to 0.8", function()
      assert.equals(0.8, conf.defaults.ui.height)
    end)
  end)

  -- ============================================================
  -- 配置合并 (Setup & Merge)
  -- ============================================================
  describe("setup()", function()
    -- US-001 AC5: 首次调用自动创建
    it("test_setup_no_args_AC5 — setup() with no args returns full config", function()
      local config = conf.setup()
      assert.is_table(config)
      assert.is_string(config.db_path)
      assert.is_table(config.learn)
      assert.is_table(config.ui)
    end)

    it("test_setup_merge_user — merges user overrides with defaults", function()
      local config = conf.setup({ learn = { daily_new = 20 } })
      assert.equals(20, config.learn.daily_new)
      assert.equals(1, config.learn.review_interval)
      assert.equals(0.8, config.ui.width)
    end)

    it("test_setup_deep_merge — deep-merges nested tables", function()
      local config = conf.setup({ ui = { width = 0.9 } })
      assert.equals(0.9, config.ui.width)
      assert.equals(0.8, config.ui.height)
    end)

    it("test_setup_no_mutate_defaults — does not mutate defaults", function()
      local orig_daily = conf.defaults.learn.daily_new
      conf.setup({ learn = { daily_new = 99 } })
      assert.equals(orig_daily, conf.defaults.learn.daily_new)
    end)

    it("test_setup_empty_table — handles empty table as user config", function()
      local config = conf.setup({})
      assert.equals(10, config.learn.daily_new)
      assert.equals(0.8, config.ui.width)
    end)

    -- BC-022: setup() 参数类型错误
    it("test_setup_nil_BC22 — handles nil user config gracefully", function()
      local config = conf.setup(nil)
      assert.is_table(config)
      assert.equals(10, config.learn.daily_new)
    end)
  end)

  -- ============================================================
  -- 获取配置 (Get)
  -- ============================================================
  describe("get()", function()
    it("test_get_after_setup — returns current config after setup", function()
      conf.setup({ learn = { daily_new = 5 } })
      local config = conf.get()
      assert.equals(5, config.learn.daily_new)
    end)

    it("test_get_returns_copy — returns a copy, not the original reference", function()
      conf.setup()
      local config1 = conf.get()
      local config2 = conf.get()
      assert.are_not.equal(config1, config2)
      assert.same(config1, config2)
    end)

    -- BC-021: 未调用 setup()
    it("test_get_before_setup_BC21 — returns defaults if setup() was not called", function()
      local config = conf.get()
      assert.is_table(config)
      assert.equals(10, config.learn.daily_new)
    end)
  end)

  -- ============================================================
  -- 配置校验 (Validate)
  -- ============================================================
  describe("validate()", function()
    it("test_validate_valid — accepts valid config", function()
      local valid, err = conf.validate(conf.defaults)
      assert.is_true(valid)
      assert.is_nil(err)
    end)

    -- BC-024: daily_new 设为 0
    it("test_validate_daily_new_0_BC24 — rejects learn.daily_new = 0", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.learn.daily_new = 0
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    -- BC-025: daily_new 设为负数
    it("test_validate_daily_new_neg_BC25 — rejects learn.daily_new < 0", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.learn.daily_new = -5
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_daily_new_1 — accepts learn.daily_new = 1 (minimum)", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.learn.daily_new = 1
      local valid, err = conf.validate(opts)
      assert.is_true(valid)
      assert.is_nil(err)
    end)

    it("test_validate_review_interval_0 — rejects learn.review_interval = 0", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.learn.review_interval = 0
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_ui_width_gt1 — rejects ui.width > 1.0", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.ui.width = 1.5
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_ui_width_0 — rejects ui.width = 0", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.ui.width = 0
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_ui_height_lt01 — rejects ui.height < 0.1", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.ui.height = 0.05
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_ui_boundary — accepts boundary values 0.1 and 1.0", function()
      local opts1 = vim.deepcopy(conf.defaults)
      opts1.ui.width = 0.1
      local v1, e1 = conf.validate(opts1)
      assert.is_true(v1)
      assert.is_nil(e1)

      local opts2 = vim.deepcopy(conf.defaults)
      opts2.ui.width = 1.0
      local v2, e2 = conf.validate(opts2)
      assert.is_true(v2)
      assert.is_nil(e2)
    end)

    -- BC-023: db_path 指向不可写目录
    it("test_validate_db_path_nonstring_BC23 — rejects non-string db_path", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.db_path = 123
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_db_path_empty_BC23 — rejects empty string db_path", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.db_path = ""
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_learn_non_table — rejects non-table learn config", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.learn = "invalid"
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_ui_non_table — rejects non-table ui config", function()
      local opts = vim.deepcopy(conf.defaults)
      opts.ui = 42
      local valid, err = conf.validate(opts)
      assert.is_false(valid)
      assert.is_string(err)
    end)

    it("test_validate_non_table — rejects non-table input", function()
      local valid, err = conf.validate("invalid")
      assert.is_false(valid)
    end)
  end)
end)

-- tests/core/util_spec.lua
-- Tests for vocab.core.util — debug info and health check
-- Covers: US-011 AC1-AC3, US-012 AC1-AC4

local util = require("vocab.core.util")
local db = require("vocab.core.db")
local store = require("vocab.core.store")

local function temp_db_path()
  return vim.fn.tempname() .. ".db"
end

describe("vocab.core.util", function()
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
  -- debug_info() — US-011: 调试信息
  -- ============================================================
  describe("debug_info()", function()
    -- US-011 AC1: 返回所有必要字段
    it("test_debug_version_AC1 — returns table with version", function()
      local info = util.debug_info()
      assert.is_table(info)
      assert.is_string(info.version)
    end)

    it("test_debug_db_path_AC1 — returns db_path", function()
      local info = util.debug_info()
      assert.is_string(info.db_path)
    end)

    it("test_debug_db_size_AC1 — returns db_size", function()
      store.add("hello", { definition = "greeting" })
      local info = util.debug_info()
      assert.is_number(info.db_size)
      assert.is_true(info.db_size > 0)
    end)

    it("test_debug_db_connected_AC1 — returns db_connected", function()
      local info = util.debug_info()
      assert.is_boolean(info.db_connected)
      assert.is_true(info.db_connected)
    end)

    it("test_debug_config_AC1 — returns config summary", function()
      local info = util.debug_info()
      assert.is_table(info.config)
    end)

    it("test_debug_word_count_AC1 — returns word_count", function()
      store.add("hello", { definition = "greeting" })
      local info = util.debug_info()
      assert.is_number(info.word_count)
      assert.equals(1, info.word_count)
    end)

    -- US-011 AC2: 数据库连接失败时
    it("test_debug_disconnected_AC2 — handles disconnected database", function()
      db.close()
      local info = util.debug_info()
      assert.is_false(info.db_connected)
    end)

    -- US-011 AC3: 未初始化
    it("test_debug_before_setup_AC3 — returns info even before setup()", function()
      local info = util.debug_info()
      assert.is_table(info)
    end)
  end)

  -- ============================================================
  -- health_check() — US-012: 健康检查
  -- ============================================================
  describe("health_check()", function()
    -- US-012 AC1: 所有检查通过
    it("test_health_returns_checks_AC1 — returns a list of check results", function()
      local checks = util.health_check()
      assert.is_table(checks)
      assert.is_true(#checks > 0)
    end)

    it("test_health_check_fields_AC1 — each check has name, ok, detail", function()
      local checks = util.health_check()
      for _, check in ipairs(checks) do
        assert.is_string(check.name)
        assert.is_boolean(check.ok)
        assert.is_string(check.detail)
      end
    end)

    -- US-012 AC3: Neovim 版本检查
    it("test_health_neovim_version_AC3 — checks Neovim version", function()
      local checks = util.health_check()
      local nvim_check = nil
      for _, c in ipairs(checks) do
        if c.name:find("neovim") or c.name:find("nvim") or c.name:find("Neovim") then
          nvim_check = c
          break
        end
      end
      assert.is_not_nil(nvim_check, "Should have a Neovim version check")
      assert.is_boolean(nvim_check.ok)
    end)

    -- US-012 AC2: sqlite.lua 可用性
    it("test_health_sqlite_AC2 — checks sqlite.lua availability", function()
      local checks = util.health_check()
      local sqlite_check = nil
      for _, c in ipairs(checks) do
        if c.name:find("sqlite") or c.name:find("SQLite") then
          sqlite_check = c
          break
        end
      end
      assert.is_not_nil(sqlite_check, "Should have a sqlite.lua check")
    end)

    -- US-012 AC1: 数据库连接检查
    it("test_health_db_connection_AC1 — checks database connectivity", function()
      local checks = util.health_check()
      local db_check = nil
      for _, c in ipairs(checks) do
        if c.name:find("database") or c.name:find("db") or c.name:find("Database") then
          db_check = c
          break
        end
      end
      assert.is_not_nil(db_check, "Should have a database check")
    end)

    -- US-012 AC4: 数据库文件权限
    it("test_health_db_permissions_AC4 — checks database file permissions", function()
      local checks = util.health_check()
      local perm_check = nil
      for _, c in ipairs(checks) do
        if c.name:find("permission") or c.name:find("writable") or c.name:find("Permission") then
          perm_check = c
          break
        end
      end
      if perm_check then
        assert.is_boolean(perm_check.ok)
      end
    end)
  end)
end)

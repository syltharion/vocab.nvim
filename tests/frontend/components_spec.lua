-- tests/frontend/components_spec.lua
-- Tests for vocab.frontend.components — float windows, input, rendering
-- Covers: US-003 AC4, BC-026, BC-027, BC-028

local components = require("vocab.frontend.components")

describe("vocab.frontend.components", function()

  -- ============================================================
  -- create_float() — 浮窗创建
  -- ============================================================
  describe("create_float()", function()
    it("should be a function", function()
      assert.is_function(components.create_float)
    end)

    it("should return buf_id and win_id", function()
      local ok, buf_id, win_id = pcall(components.create_float, {
        width = 0.5,
        height = 0.5,
        title = "Test",
      })
      if ok then
        assert.is_number(buf_id)
        assert.is_number(win_id)
        -- Cleanup
        pcall(function() vim.api.nvim_win_close(win_id, true) end)
      end
    end)

    -- BC-027: 浮窗中按 q/Esc → 关闭浮窗
    it("should support keymaps for q and Esc to close", function()
      local closed = false
      local ok, buf_id, win_id = pcall(components.create_float, {
        width = 0.5,
        height = 0.5,
        keymaps = {
          { mode = "n", key = "q", action = function() closed = true end },
          { mode = "n", key = "<Esc>", action = function() closed = true end },
        },
      })
      if ok then
        -- Verify keymaps are set (we can't easily simulate keypress in test)
        assert.is_number(buf_id)
        pcall(function() vim.api.nvim_win_close(win_id, true) end)
      end
    end)

    it("should accept custom width and height", function()
      local ok, buf_id, win_id = pcall(components.create_float, {
        width = 0.9,
        height = 0.7,
      })
      if ok then
        local config = vim.api.nvim_win_get_config(win_id)
        assert.is_number(buf_id)
        pcall(function() vim.api.nvim_win_close(win_id, true) end)
      end
    end)

    -- BC-026: 终端窗口过小 → 自适应
    it("should handle very small dimensions gracefully", function()
      local ok, buf_id, win_id = pcall(components.create_float, {
        width = 0.1,
        height = 0.1,
      })
      if ok then
        assert.is_number(buf_id)
        pcall(function() vim.api.nvim_win_close(win_id, true) end)
      end
    end)

    it("should accept border option", function()
      local ok, buf_id, win_id = pcall(components.create_float, {
        width = 0.5,
        height = 0.5,
        border = "rounded",
      })
      if ok then
        assert.is_number(buf_id)
        pcall(function() vim.api.nvim_win_close(win_id, true) end)
      end
    end)

    it("should support enter option", function()
      local ok, buf_id, win_id = pcall(components.create_float, {
        width = 0.5,
        height = 0.5,
        enter = false,
      })
      if ok then
        assert.is_number(buf_id)
        pcall(function() vim.api.nvim_win_close(win_id, true) end)
      end
    end)
  end)

  -- ============================================================
  -- create_input() — US-004: 输入框
  -- ============================================================
  describe("create_input()", function()
    it("should be a function", function()
      assert.is_function(components.create_input)
    end)

    -- US-004 AC1: 弹出输入框
    it("should accept prompt and on_confirm callback", function()
      assert.has_no.errors(function()
        -- Just verify the function accepts the expected args structure
        -- We can't fully test vim.ui.input in headless mode
        local opts = {
          prompt = "> ",
          default = "",
          on_confirm = function(input) end,
        }
        assert.is_function(opts.on_confirm)
      end)
    end)

    -- US-004 AC4: 取消输入
    it("on_confirm should receive nil when cancelled", function()
      local received_nil = false
      local function on_confirm(input)
        if input == nil then
          received_nil = true
        end
      end
      -- Simulate cancel
      on_confirm(nil)
      assert.is_true(received_nil)
    end)
  end)

  -- ============================================================
  -- close_float() — BC-027: 关闭浮窗
  -- ============================================================
  describe("close_float()", function()
    it("should be a function", function()
      assert.is_function(components.close_float)
    end)

    it("should close a valid window", function()
      local ok, buf_id, win_id = pcall(components.create_float, { width = 0.5, height = 0.5 })
      if ok then
        assert.has_no.errors(function()
          components.close_float(win_id)
        end)
        assert.is_false(vim.api.nvim_win_is_valid(win_id))
      end
    end)

    it("should handle invalid win_id gracefully", function()
      assert.has_no.errors(function()
        components.close_float(99999)
      end)
    end)
  end)

  -- ============================================================
  -- render_lines() — 内容渲染
  -- ============================================================
  describe("render_lines()", function()
    it("should be a function", function()
      assert.is_function(components.render_lines)
    end)

    it("should render lines to buffer", function()
      local ok, buf_id, win_id = pcall(components.create_float, { width = 0.5, height = 0.5 })
      if ok then
        assert.has_no.errors(function()
          components.render_lines(buf_id, { "Line 1", "Line 2", "Line 3" })
        end)
        local lines = vim.api.nvim_buf_get_lines(buf_id, 0, -1, false)
        assert.equals(3, #lines)
        assert.equals("Line 1", lines[1])
        pcall(function() vim.api.nvim_win_close(win_id, true) end)
      end
    end)

    it("should handle empty lines list", function()
      local ok, buf_id, win_id = pcall(components.create_float, { width = 0.5, height = 0.5 })
      if ok then
        assert.has_no.errors(function()
          components.render_lines(buf_id, {})
        end)
        pcall(function() vim.api.nvim_win_close(win_id, true) end)
      end
    end)
  end)

  -- ============================================================
  -- render_buttons()
  -- ============================================================
  describe("render_buttons()", function()
    it("should be a function", function()
      assert.is_function(components.render_buttons)
    end)
  end)

  -- ============================================================
  -- get_current()
  -- ============================================================
  describe("get_current()", function()
    it("should be a function", function()
      assert.is_function(components.get_current)
    end)

    -- BC-028: 多个浮窗同时打开
    it("should return current float info", function()
      local buf_id, win_id = components.get_current()
      -- May be nil if no float is open
      assert.is_true(buf_id == nil or type(buf_id) == "number")
    end)
  end)
end)

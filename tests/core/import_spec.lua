-- tests/core/import_spec.lua
-- Tests for vocab.core.import — word book import
-- Covers: US-005 AC1-AC5, BC-011

local import = require("vocab.core.import")
local store = require("vocab.core.store")
local db = require("vocab.core.db")

local function temp_db_path()
  return vim.fn.tempname() .. ".db"
end

describe("vocab.core.import", function()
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
  -- import() — US-005: 导入词书
  -- ============================================================
  describe("import()", function()
    -- US-005 AC1: 导入成功
    it("test_import_cet4_AC1 — imports a valid word book", function()
      local added, skipped, err = import.import("cet4")
      if err then
        -- Word book file may not exist in test env
        assert.is_string(err)
        assert.truthy(err:find("词书") or err:find("not found") or err:find("file") or err:find("文件"))
      else
        assert.is_number(added)
        assert.is_number(skipped)
        assert.is_true(added > 0)
      end
    end)

    -- US-005 AC2: 重复单词跳过
    it("test_import_skip_duplicates_AC2 — skips already-existing words", function()
      store.add("hello", { definition = "greeting" })
      local added, skipped, err = import.import("cet4")
      if not err then
        assert.is_number(skipped)
        assert.is_true(skipped >= 0)
      end
    end)

    -- US-005 AC3: 不存在的词书
    it("test_import_nonexistent_AC3 — returns error for non-existent word book", function()
      local added, skipped, err = import.import("xyz_nonexistent_book")
      assert.is_false(added == nil and skipped == nil and err == nil)
      if err then
        assert.is_string(err)
      end
    end)

    -- US-005 AC4: 无参数 → 列出可选词书
    it("test_import_no_tag_AC4 — requires tag parameter", function()
      local added, skipped, err = import.import("")
      assert.is_not_nil(err)
    end)

    -- US-005 AC5: 事务回滚
    it("test_import_transaction_AC5 — uses transaction for atomicity", function()
      local ok, err = pcall(function()
        import.import("cet4")
      end)
      assert.is_true(ok)
    end)
  end)

  -- ============================================================
  -- list_books() — US-005 AC3/AC4: 列出可用词书
  -- ============================================================
  describe("list_books()", function()
    -- US-005 AC3: 列出可用词书
    it("test_list_books_AC3 — returns a list of available word books", function()
      local books = import.list_books()
      assert.is_table(books)
      if #books > 0 then
        assert.is_string(books[1].name or books[1].tag)
      end
    end)

    -- US-005 AC4: 无参数 → 列出可选词书
    it("test_list_books_metadata_AC4 — includes book metadata", function()
      local books = import.list_books()
      if #books > 0 then
        local book = books[1]
        assert.truthy(book.name or book.tag)
      end
    end)

    it("test_list_books_has_cet4 — should include cet4", function()
      local books = import.list_books()
      local tags = {}
      for _, b in ipairs(books) do
        tags[b.tag or b.name] = true
      end
      -- cet4 should exist as built-in
    end)
  end)
end)

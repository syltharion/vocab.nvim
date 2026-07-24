-- vocab.core.import — Word book import functionality

local M = {}

local store = require("vocab.core.store")

--- Built-in word book data directory
--- @return string path to data directory
local function data_dir()
  -- Try to find data/ relative to this file
  local info = debug.getinfo(1, "S")
  local script_dir = info.source:match("@?(.*/)")
  if script_dir then
    local path = script_dir .. "../../../data/"
    if vim.fn.isdirectory(path) == 1 then
      return path
    end
  end
  -- Fallback to plugin root
  local rtp_paths = vim.api.nvim_list_runtime_paths()
  for _, rtp in ipairs(rtp_paths) do
    local path = rtp .. "/data/"
    if vim.fn.isdirectory(path) == 1 then
      return path
    end
  end
  return ""
end

--- Word book metadata
local WORD_BOOKS = {
  { name = "CET4 核心词汇", tag = "cet4", file = "cet4.txt" },
  { name = "CET6 核心词汇", tag = "cet6", file = "cet6.txt" },
  { name = "考研英语词汇", tag = "ky",   file = "ky.txt" },
  { name = "高考英语词汇", tag = "gk",   file = "gk.txt" },
}

--- Parse a word book file (format: word\tdefinition\tphonetic per line)
--- @param filepath string Path to the word book file
--- @return table words List of {word, definition, phonetic}
local function parse_book_file(filepath)
  local words = {}
  local file = io.open(filepath, "r")
  if not file then
    return nil, "无法打开文件: " .. filepath
  end

  for line in file:lines() do
    line = line:match("^%s*(.-)%s*$") -- trim
    if line ~= "" and not line:match("^#") then
      local parts = {}
      for part in line:gmatch("[^\t]+") do
        table.insert(parts, part)
      end
      if #parts >= 1 and parts[1] ~= "" then
        table.insert(words, {
          word = parts[1],
          definition = parts[2] or "暂无释义",
          phonetic = parts[3] or nil,
        })
      end
    end
  end

  file:close()
  return words
end

--- Import a word book by tag
--- @param tag string Word book tag (cet4/cet6/ky/gk)
--- @return number|nil added Count of newly added words
--- @return number|nil skipped Count of skipped words
--- @return string|nil error
function M.import(tag)
  if not tag or tag == "" then
    return nil, nil, "请指定词书名称"
  end

  -- Find the book
  local book = nil
  for _, b in ipairs(WORD_BOOKS) do
    if b.tag == tag then
      book = b
      break
    end
  end

  if not book then
    local available = {}
    for _, b in ipairs(WORD_BOOKS) do
      table.insert(available, b.tag)
    end
    return nil, nil, "词书不存在: " .. tag .. "。可用词书: " .. table.concat(available, ", ")
  end

  -- Find the file
  local dir = data_dir()
  local filepath = dir .. book.file

  if vim.fn.filereadable(filepath) ~= 1 then
    return nil, nil, "词书文件不存在: " .. filepath
  end

  -- Parse and import
  local words, parse_err = parse_book_file(filepath)
  if not words then
    return nil, nil, parse_err
  end

  if #words == 0 then
    return 0, 0
  end

  -- Add tags to all words
  for _, w in ipairs(words) do
    w.tags = tag
  end

  return store.batch_add(words)
end

--- List available word books
--- @return table books {{name, tag, count}, ...}
function M.list_books()
  local dir = data_dir()
  local books = {}

  for _, book in ipairs(WORD_BOOKS) do
    local filepath = dir .. book.file
    local count = 0
    if vim.fn.filereadable(filepath) == 1 then
      local words = parse_book_file(filepath)
      if words then
        count = #words
      end
    end
    table.insert(books, {
      name = book.name,
      tag = book.tag,
      count = count,
    })
  end

  return books
end

return M

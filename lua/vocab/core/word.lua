-- vocab.core.word — Dictionary lookup and cursor word extraction

local M = {}

--- Built-in mini dictionary for common words
local BUILTIN_DICT = {
  hello = {
    phonetic = "/həˈloʊ/",
    definition = "int. 你好；问候",
    examples = { "Hello, how are you?", "Say hello to your friend." },
  },
  world = {
    phonetic = "/wɜːrld/",
    definition = "n. 世界；地球",
    examples = { "Hello, world!", "The world is beautiful." },
  },
  test = {
    phonetic = "/test/",
    definition = "n. 测试；考验 v. 测试；检验",
    examples = { "This is a test.", "We need to test the code." },
  },
  apple = {
    phonetic = "/ˈæp.əl/",
    definition = "n. 苹果",
    examples = { "I ate an apple.", "An apple a day keeps the doctor away." },
  },
  good = {
    phonetic = "/ɡʊd/",
    definition = "adj. 好的；优秀的 n. 好处；善行",
    examples = { "Good morning!", "This is a good book." },
  },
  bad = {
    phonetic = "/bæd/",
    definition = "adj. 坏的；差的",
    examples = { "That's a bad idea.", "The weather is bad today." },
  },
  the = {
    phonetic = "/ðə/",
    definition = "art. 这个；那个（定冠词）",
    examples = { "The cat is on the mat." },
  },
  is = {
    phonetic = "/ɪz/",
    definition = "v. 是（be 的第三人称单数）",
    examples = { "He is a student.", "The sky is blue." },
  },
  a = {
    phonetic = "/ə/",
    definition = "art. 一个（不定冠词）",
    examples = { "I have a book.", "She is a teacher." },
  },
  you = {
    phonetic = "/juː/",
    definition = "pron. 你；你们",
    examples = { "How are you?", "You are welcome." },
  },
}

--- Look up a word definition
--- First checks the database (via store), then falls back to built-in dictionary
--- @param word string Word to look up
--- @return table|nil result {word, phonetic, definition, examples, source}
--- @return string|nil error
function M.lookup(word)
  if not word or word == "" then
    return nil, "单词不能为空"
  end

  if type(word) ~= "string" then
    return nil, "单词必须是字符串"
  end

  local lower_word = word:lower()

  -- First, try database lookup via store
  local store = require("vocab.core.store")
  local db_record = store.get(lower_word)
  if db_record then
    local result = {
      word = db_record.word,
      phonetic = db_record.phonetic,
      definition = db_record.definition,
      examples = nil,
      source = "db",
    }
    -- Parse examples JSON if present
    if db_record.examples then
      local ok, parsed = pcall(vim.json.decode, db_record.examples)
      if ok then
        result.examples = parsed
      end
    end
    return result
  end

  -- Fall back to built-in dictionary
  local dict_entry = BUILTIN_DICT[lower_word]
  if dict_entry then
    return {
      word = lower_word,
      phonetic = dict_entry.phonetic,
      definition = dict_entry.definition,
      examples = dict_entry.examples,
      source = "dict",
    }
  end

  return nil
end

--- Get the word under the cursor
--- @return string|nil word
function M.get_cursor_word()
  local word = vim.fn.expand("<cword>")
  if not word or word == "" then
    return nil
  end
  -- Strip non-alphanumeric chars (except apostrophes and hyphens)
  word = word:match("[%w'%-]+")
  return word
end

return M

-- vocab.nvim plugin entry point
-- Auto-initializes on VimEnter if not already setup by a plugin manager

vim.api.nvim_create_autocmd("VimEnter", {
  group = vim.api.nvim_create_augroup("VocabAutoInit", { clear = true }),
  callback = function()
    local ok, vocab = pcall(require, "vocab")
    if ok and not vocab.initialized then
      vocab.setup()
    end
  end,
})

-- tests/minimal_init.lua
-- Minimal Neovim initialization for running plenary.nvim busted tests
-- This file sets up the runtime path so require('vocab') and require('plenary') work.

local M = {}

-- Determine project root (parent of tests/)
local test_dir = debug.getinfo(1, "S").source:sub(2):match("(.*/)")
local project_root = test_dir and test_dir:gsub("tests/$", "") or "./"

-- Add project lua/ to runtimepath
vim.opt.runtimepath:prepend(project_root)

-- Alias lazy_setup to setup for plenary busted compatibility
-- plenary's busted redefines `setup` as a test lifecycle hook, shadowing busted's global.
-- We alias `lazy_setup` to the original busted `setup` so tests can use it safely.
_G.lazy_setup = _G.setup or function(fn) fn() end

-- Try to find plenary.nvim
local plenary_paths = {
  vim.fn.stdpath("data") .. "/lazy/plenary.nvim",
  vim.fn.stdpath("data") .. "/site/pack/packer/start/plenary.nvim",
  project_root .. ".deps/plenary.nvim",
}

for _, path in ipairs(plenary_paths) do
  if vim.fn.isdirectory(path) == 1 then
    vim.opt.runtimepath:prepend(path)
    break
  end
end

-- Try to find sqlite.lua (lazy.nvim dependency)
local sqlite_paths = {
  vim.fn.stdpath("data") .. "/lazy/sqlite.lua",
  "/tmp/sqlite.lua",
  project_root .. ".deps/sqlite.lua",
}

for _, path in ipairs(sqlite_paths) do
  if vim.fn.isdirectory(path) == 1 then
    vim.opt.runtimepath:prepend(path)
    break
  end
end

-- Minimal vim stubs for headless testing
vim.env.XDG_DATA_HOME = vim.env.XDG_DATA_HOME or (project_root .. ".test-data/data")
vim.env.XDG_CONFIG_HOME = vim.env.XDG_CONFIG_HOME or (project_root .. ".test-data/config")
vim.env.XDG_STATE_HOME = vim.env.XDG_STATE_HOME or (project_root .. ".test-data/state")

return M

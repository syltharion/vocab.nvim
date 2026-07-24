# vocab.nvim

> 使用Openclaw多agent开发的neovim小游戏，写代码累了？背背单词叭。纯娱乐😁。

Neovim 词汇学习插件 — 在编辑器内背单词、复习和测验。

vocab.nvim 基于 ECDICT 离线词典和 SM-2 间隔重复算法，提供单词添加、词书导入、每日学习、卡片复习、选择题测验和学习统计等功能，帮助你在编辑器内高效记忆英语单词。

## 功能特性

- **单词管理** — 添加、删除、查询光标下或手动输入的单词
- **离线词典** — 内置常用词释义，数据库优先查询
- **词书导入** — 一键导入 CET4/CET6/考研/高考核心词汇（共约 1200 词）
- **每日学习** — 按计划逐词展示新词，点击显示释义
- **间隔复习** — SM-2 算法自动安排复习计划，卡片翻转 + 1-5 评分
- **选择题测验** — 4 选 1 测验模式，记录答题历史和正确率
- **学习统计** — 总词数、状态分布、今日复习数、测验正确率
- **调试与健康检查** — 查看插件运行状态和依赖检查

## 依赖

| 依赖 | 版本要求 | 用途 |
|------|---------|------|
| [Neovim](https://neovim.io/) | >= 0.9 | 浮窗 API、核心运行时 |
| [sqlite.lua](https://github.com/kkharji/sqlite.lua) | latest | SQLite 数据库绑定 |
| [plenary.nvim](https://github.com/nvim-lua/plenary.nvim) | latest | 测试框架（仅开发） |

## 安装

### lazy.nvim

```lua
{
  "syltharion/vocab.nvim",
  dependencies = {
    "kkharji/sqlite.lua",
  },
  cmd = {
    "VocabAdd", "VocabRemove", "VocabWord", "VocabInput",
    "VocabImport", "VocabBook", "VocabLearn", "VocabReview",
    "VocabQuiz", "VocabStats", "VocabDebug", "VocabHealth",
  },
  config = function()
    require("vocab").setup()
  end,
}
```

### packer.nvim

```lua
use({
  "syltharion/vocab.nvim",
  requires = { "kkharji/sqlite.lua" },
  config = function()
    require("vocab").setup()
  end,
})
```

## 快速开始

### 1. 基本配置

```lua
require("vocab").setup({
  -- 所有选项均可省略，使用默认值
  db_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.db",
  learn = {
    daily_new = 10,         -- 每日新词数量（>= 1）
    review_interval = 1,    -- 复习间隔基数（天）
  },
  quiz = {
    count = 10,             -- 测验题数（>= 1）
  },
  ui = {
    width = 0.8,            -- 浮窗宽度比例（0.1-1.0）
    height = 0.8,           -- 浮窗高度比例（0.1-1.0）
  },
  word = {
    max_length = 100,       -- 单词最大字符数
  },
})
```

### 2. 导入词书

```vim
" 查看可用词书
:VocabImport

" 导入 CET4 核心词汇（约 171 词）
:VocabImport cet4
```

### 3. 学习与复习

```vim
:VocabLearn     " 开始今日新词学习
:VocabReview    " 复习到期单词
:VocabQuiz      " 选择题测验
```

### 4. 随时查词

```vim
" 将光标移到单词上，执行：
:VocabWord

" 或手动输入查询：
:VocabInput
```

## 命令

| 命令 | 参数 | 说明 |
|------|------|------|
| `:VocabAdd [word]` | word（可选） | 添加单词到生词本；省略参数时取光标下单词 |
| `:VocabRemove [word]` | word（可选） | 从生词本删除单词；省略参数时取光标下单词 |
| `:VocabWord` | 无 | 查询光标下单词，浮窗显示释义 |
| `:VocabInput` | 无 | 弹出输入框手动查词 |
| `:VocabImport [tag]` | tag（可选） | 导入词书；省略参数时列出可用词书 |
| `:VocabBook` | 无 | 浏览单词本（分页，j/k 导航，Enter 查看详情） |
| `:VocabLearn` | 无 | 今日新词学习（逐词展示，Enter 显示释义） |
| `:VocabReview` | 无 | 复习到期单词（卡片翻转，1-5 评分） |
| `:VocabQuiz` | 无 | 选择题测验（4 选 1，默认 10 题） |
| `:VocabStats` | 无 | 学习统计面板 |
| `:VocabDebug` | 无 | 调试信息（版本、数据库状态、配置） |
| `:VocabHealth` | 无 | 健康检查（Neovim 版本、sqlite.lua、数据库） |

## 可用词书

| 标签 | 名称 | 词数 |
|------|------|------|
| `cet4` | CET4 核心词汇 | ~171 |
| `cet6` | CET6 核心词汇 | ~263 |
| `gk` | 高考英语词汇 | ~214 |
| `ky` | 考研英语词汇 | ~601 |

词书格式为 TSV（`word\tdefinition\tphonetic`），数据文件位于 `data/` 目录。

## 配置选项

| 选项 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `db_path` | string | `stdpath("data")/vocab.nvim/vocab.db` | SQLite 数据库文件路径 |
| `json_path` | string | `stdpath("data")/vocab.nvim/vocab.json` | JSON 导出路径（备用） |
| `learn.daily_new` | number | `10` | 每日新词数量（>= 1） |
| `learn.review_interval` | number | `1` | 复习间隔基数，单位：天（>= 1） |
| `quiz.count` | number | `10` | 测验题数（>= 1） |
| `ui.width` | number | `0.8` | 浮窗宽度比例（0.1-1.0） |
| `ui.height` | number | `0.8` | 浮窗高度比例（0.1-1.0） |
| `word.max_length` | number | `100` | 单词最大字符数（>= 1） |

## 单词状态

每个单词通过 SM-2 间隔重复算法管理学习状态：

```
new → learning → review → mastered
              ←──┘
```

- **new** — 新添加，尚未学习
- **learning** — 已学习，等待首次复习
- **review** — 复习中，间隔逐渐增大
- **mastered** — 连续正确 >= 3 次

## 快捷键

### 通用

| 键 | 说明 |
|----|------|
| `q` / `<Esc>` | 关闭浮窗 |
| `<Enter>` | 确认 / 继续 |

### 单词本 (`:VocabBook`)

| 键 | 说明 |
|----|------|
| `j` / `<Down>` | 向下移动 |
| `k` / `<Up>` | 向上移动 |
| `n` | 下一页 |
| `p` | 上一页 |
| `<Enter>` | 查看选中单词详情 |

### 复习 (`:VocabReview`)

| 键 | 说明 |
|----|------|
| `<Enter>` | 翻转卡片 |
| `1`-`5` | 评分（1=完全忘记，5=非常熟悉） |

### 测验 (`:VocabQuiz`)

| 键 | 说明 |
|----|------|
| `1`-`4` | 选择答案 |
| `<Enter>` | 下一题（答题后） |

## 数据存储

数据库使用 SQLite，首次运行时自动创建。三张表：

- `words` — 单词表（word, phonetic, definition, examples, tags）
- `reviews` — SRS 复习状态表（ease_factor, interval, next_review, status）
- `quiz_history` — 测验历史记录表（correct, answered_at）

删除单词时，关联的 reviews 和 quiz_history 记录自动级联删除。

## 开发

```bash
# 运行测试
make test

# 代码检查
make lint
```

## 许可证

MIT

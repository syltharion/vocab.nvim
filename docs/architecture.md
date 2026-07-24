# vocab.nvim 架构设计文档

> Phase 2 架构设计 | Architect | 2026-07-23
> 状态：已接受
> 基于：`docs/requirements.md`、`docs/requirements-review.md`、现有代码 `lua/vocab/`

---

## 目录

1. [整体架构](#1-整体架构)
2. [模块架构图](#2-模块架构图)
3. [数据流图](#3-数据流图)
4. [依赖关系图](#4-依赖关系图)
5. [核心模块 API 设计](#5-核心模块-api-设计)
6. [UI 组件设计](#6-ui-组件设计)
7. [数据模型设计](#7-数据模型设计)
8. [配置管理设计](#8-配置管理设计)
9. [Issue 修复方案](#9-issue-修复方案)
10. [非功能需求架构支持](#10-非功能需求架构支持)
11. [错误处理策略](#11-错误处理策略)
12. [设计决策记录 (ADR)](#12-设计决策记录-adr)

---

## 1. 整体架构

### 1.1 架构风格

采用**分层架构**（Layered Architecture），将系统分为三层：

```
┌─────────────────────────────────────────────┐
│          命令层 (Commands Layer)             │  ← Vim 用户命令入口
│          commands.lua / register.lua         │
├─────────────────────────────────────────────┤
│          视图层 (View Layer)                 │  ← UI 交互逻辑
│          frontend/views/*.lua                │
├─────────────────────────────────────────────┤
│          核心层 (Core Layer)                 │  ← 业务逻辑 + 数据访问
│          core/store.lua, srs.lua, word.lua   │
├─────────────────────────────────────────────┤
│          基础设施层 (Infrastructure)          │  ← 数据库、配置、工具
│          core/db.lua, conf.lua, util.lua     │
└─────────────────────────────────────────────┘
```

### 1.2 设计原则

| 原则 | 应用 |
|------|------|
| **单一职责** | 每个模块只负责一类功能 |
| **依赖倒置** | 视图层通过 store 抽象层访问数据，不直接操作 db |
| **开闭原则** | 新增词书只需添加数据文件 + WORD_BOOKS 条目 |
| **关注点分离** | UI 逻辑（views）与业务逻辑（core）严格分离 |
| **纯函数优先** | srs.lua 完全纯函数，无副作用 |

---

## 2. 模块架构图

### 2.1 目录结构

```
lua/vocab/
├── init.lua                -- 插件入口：setup() → conf + db + register
├── register.lua            -- 命令注册：12 个 Vim 用户命令
├── commands.lua            -- 命令路由：分发到 handler / view
├── core/
│   ├── conf.lua            -- 配置管理：defaults, merge, validate
│   ├── db.lua              -- SQLite 连接层：open/close/exec/query/transaction
│   ├── store.lua           -- 数据存储抽象层：业务级 CRUD
│   ├── srs.lua             -- SM-2 间隔重复算法（纯函数）
│   ├── word.lua            -- 词典查询：DB → 内置词典 → wordbook 文件
│   ├── import.lua          -- 词书导入：解析文件 → batch_add
│   └── util.lua            -- 工具函数：debug_info, health_check
└── frontend/
    ├── components/
    │   └── init.lua        -- UI 组件库：浮窗、输入框、渲染
    └── views/
        ├── learn.lua       -- 学习视图：今日新词逐词展示
        ├── review.lua      -- 复习视图：卡片翻转 + SM-2 评分
        ├── quiz.lua        -- 测验视图：4 选 1 选择题
        ├── wordbook.lua    -- 单词本视图：列表浏览 + 分页
        └── dashboard.lua   -- 统计面板：学习进度可视化
```

### 2.2 模块职责矩阵

| 模块 | 职责 | 输入 | 输出 | 依赖 |
|------|------|------|------|------|
| `init.lua` | 插件入口 | user opts | 初始化状态 | conf, db, register |
| `register.lua` | 命令注册 | — | 12 个 Vim 命令 | commands |
| `commands.lua` | 命令路由 | Vim 命令 + args | 通知/UI | store, views, util, word, import |
| `conf.lua` | 配置管理 | user opts | config table | 无 |
| `db.lua` | SQLite 连接 | path | 连接状态 | sqlite.lua |
| `store.lua` | 业务 CRUD | word data | 成功/失败 | db, srs |
| `srs.lua` | SM-2 计算 | quality, state | 新 SM-2 参数 | 无（纯函数） |
| `word.lua` | 词典查询 | word string | 定义/音标/例句 | store（DB 查询） |
| `import.lua` | 词书导入 | tag | added/skipped | store |
| `util.lua` | 工具函数 | — | debug/health 信息 | db, conf |
| `components/init.lua` | UI 组件 | opts | buf_id, win_id | 无 |
| `views/*.lua` | 交互视图 | — | UI 状态 | components, store |

---

## 3. 数据流图

### 3.1 用户命令 → 数据流

```mermaid
flowchart TD
    User["👤 用户"] -->|":VocabAdd hello"| Register["register.lua"]
    Register -->|"nvim_create_user_command"| Commands["commands.lua"]
    Commands -->|"VocabAdd()"| Store["core/store.lua"]

    Store -->|"add(word)"| DB["core/db.lua"]
    DB -->|"INSERT words + reviews"| SQLite[("🗄️ SQLite")]

    Commands -->|"VocabWord()"| Word["core/word.lua"]
    Word -->|"lookup(word)"| Store
    Word -->|"内置词典"| BuiltinDict["BUILTIN_DICT"]
    Word -->|"wordbook 文件"| WordFiles["data/*.txt"]

    Commands -->|"VocabLearn()"| LearnView["views/learn.lua"]
    LearnView -->|"get_new()"| Store
    LearnView -->|"update_status()"| Store
    LearnView -->|"create_float()"| Components["components/init.lua"]

    Commands -->|"VocabReview()"| ReviewView["views/review.lua"]
    ReviewView -->|"get_due()"| Store
    ReviewView -->|"update_review()"| Store
    Store -->|"calculate()"| SRS["core/srs.lua"]

    Commands -->|"VocabQuiz()"| QuizView["views/quiz.lua"]
    QuizView -->|"list()"| Store
    QuizView -->|"record_quiz()"| Store

    Commands -->|"VocabImport()"| Import["core/import.lua"]
    Import -->|"batch_add()"| Store

    Commands -->|"VocabBook()"| WBView["views/wordbook.lua"]
    WBView -->|"list()"| Store

    Commands -->|"VocabStats()"| DashView["views/dashboard.lua"]
    DashView -->|"stats()"| Store

    Commands -->|"VocabDebug()"| Util["core/util.lua"]
    Util -->|"debug_info()"| DB
    Util -->|"conf.get()"| Conf["core/conf.lua"]

    Commands -->|"VocabHealth()"| Util
```

### 3.2 数据库读写路径

```
┌──────────────────────────────────────────────────────────────┐
│                        读操作 (SELECT)                        │
├──────────────────────────────────────────────────────────────┤
│ store.get(word)     → SELECT * FROM words WHERE word = ?     │
│ store.list(opts)    → SELECT * FROM words ORDER BY ... LIMIT │
│ store.get_due()     → SELECT w.*, r.* JOIN reviews ...       │
│ store.get_new()     → SELECT w.* JOIN reviews WHERE status   │
│ store.stats()       → SELECT COUNT(*), AVG(...) 聚合查询      │
└──────────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────────┐
│                   写操作 (INSERT/UPDATE/DELETE)                │
├──────────────────────────────────────────────────────────────┤
│ store.add()            → BEGIN; INSERT words; INSERT reviews;│
│                          COMMIT;                              │
│ store.remove()         → DELETE FROM words (CASCADE)         │
│ store.update_review()  → UPDATE reviews SET ef, int, ...     │
│ store.update_status()  → UPDATE reviews SET status = ?       │
│ store.record_quiz()    → INSERT INTO quiz_history            │
│ store.batch_add()      → BEGIN; loop INSERT; COMMIT;         │
└──────────────────────────────────────────────────────────────┘
```

---

## 4. 依赖关系图

### 4.1 模块 require 关系

```mermaid
graph TD
    Init["init.lua"] --> Conf["core/conf.lua"]
    Init --> DB["core/db.lua"]
    Init --> Register["register.lua"]

    Register --> Commands["commands.lua"]

    Commands --> Store["core/store.lua"]
    Commands --> Import["core/import.lua"]
    Commands --> Util["core/util.lua"]
    Commands --> Word["core/word.lua"]
    Commands --> LearnV["views/learn.lua"]
    Commands --> ReviewV["views/review.lua"]
    Commands --> QuizV["views/quiz.lua"]
    Commands --> WBV["views/wordbook.lua"]
    Commands --> DashV["views/dashboard.lua"]

    Store --> DB
    Store --> SRS["core/srs.lua"]

    Word --> Store

    Import --> Store

    Util --> DB
    Util --> Conf

    LearnV --> Components["components/init.lua"]
    LearnV --> Store

    ReviewV --> Components
    ReviewV --> Store

    QuizV --> Components
    QuizV --> Store

    WBV --> Components
    WBV --> Store

    DashV --> Components
    DashV --> Store

    style Init fill:#e1f5fe
    style Commands fill:#e1f5fe
    style Store fill:#fff3e0
    style SRS fill:#fff3e0
    style DB fill:#fce4ec
    style Conf fill:#fce4ec
    style Components fill:#e8f5e9
```

### 4.2 外部依赖

| 依赖 | 版本要求 | 用途 | 安装方式 |
|------|---------|------|---------|
| [sqlite.lua](https://github.com/kkharji/sqlite.lua) | latest | SQLite Lua 绑定 | lazy.nvim |
| Neovim | ≥ 0.9 | 浮窗 API、`vim.tbl_deep_extend` | 系统安装 |
| [plenary.nvim](https://github.com/nvim-lua/plenary.nvim) | latest | 测试框架（Busted）| lazy.nvim（开发依赖）|

---

## 5. 核心模块 API 设计

### 5.1 init.lua — 插件入口

```lua
local M = {}

M.initialized = false  -- 初始化标志

--- 插件初始化入口
--- @param user_opts? table 用户配置
--- @usage require('vocab').setup({ db_path = "...", learn = { daily_new = 20 } })
function M.setup(user_opts)
  -- 1. 合并配置: conf.setup(user_opts)
  -- 2. 打开数据库: db.open(cfg.db_path)
  -- 3. 注册命令: register.register()
  -- 4. 设置 initialized = true
end

return M
```

**初始化流程：**

```mermaid
sequenceDiagram
    participant U as 用户
    participant I as init.lua
    participant C as conf.lua
    participant D as db.lua
    participant R as register.lua

    U->>I: require('vocab').setup(opts)
    I->>C: conf.setup(opts)
    C-->>I: merged config
    I->>D: db.open(config.db_path)
    D-->>I: success/failure
    alt 连接成功
        I->>R: register.register()
        I->>I: initialized = true
        I-->>U: ✓
    else 连接失败
        I-->>U: ✗ error message
    end
```

### 5.2 register.lua — 命令注册

```lua
local M = {}

--- 注册 12 个 Vim 用户命令
--- 每个命令检查 initialized 状态，未初始化时提示用户
function M.register()
  -- VocabAdd, VocabRemove, VocabWord, VocabInput,
  -- VocabImport, VocabBook, VocabLearn, VocabReview,
  -- VocabQuiz, VocabStats, VocabDebug, VocabHealth
end

return M
```

### 5.3 commands.lua — 命令路由

```lua
local M = {}

--- :VocabAdd [word] — 添加单词
--- @param opts {args: string}
function M.VocabAdd(opts) end

--- :VocabRemove [word] — 删除单词
--- @param opts {args: string}
function M.VocabRemove(opts) end

--- :VocabWord — 查看光标下单词释义
function M.VocabWord() end

--- :VocabInput — 输入框查词
function M.VocabInput() end

--- :VocabImport [tag] — 导入词书
--- @param opts {args: string}
function M.VocabImport(opts) end

--- :VocabBook — 浏览单词本
function M.VocabBook() end

--- :VocabLearn — 今日学习
function M.VocabLearn() end

--- :VocabReview — 复习到期单词
function M.VocabReview() end

--- :VocabQuiz — 测验
function M.VocabQuiz() end

--- :VocabStats — 学习统计
function M.VocabStats() end

--- :VocabDebug — 调试信息
function M.VocabDebug() end

--- :VocabHealth — 健康检查
function M.VocabHealth() end

return M
```

### 5.4 core/conf.lua — 配置管理

```lua
local M = {}

--- 默认配置
M.defaults = {
  db_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.db",
  json_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.json",
  learn = {
    daily_new = 10,         -- ≥ 1, 每日新词数量
    review_interval = 1,    -- ≥ 1, 复习间隔基数（天）
  },
  quiz = {
    count = 10,             -- ≥ 1, 测验题数（ISSUE-002 修复）
  },
  ui = {
    width = 0.8,            -- 0.1-1.0, 浮窗宽度比例
    height = 0.8,           -- 0.1-1.0, 浮窗高度比例
  },
  word = {
    max_length = 100,       -- ≥ 1, 单词最大字符数（ISSUE-004 修复，=100 允许）
  },
}

--- 初始化配置
--- @param user_opts? table 用户配置覆盖项
--- @return table config 合并后的完整配置
function M.setup(user_opts) end

--- 获取当前配置（只读副本）
--- @return table config
function M.get() end

--- 校验配置项
--- @param opts table 待校验配置
--- @return boolean valid
--- @return string|nil error
function M.validate(opts) end

--- 重置内部状态（仅测试用）
function M._reset() end

return M
```

### 5.5 core/db.lua — SQLite 数据库层

```lua
local M = {}

--- 打开（或创建）SQLite 数据库连接
--- 自动创建目录、初始化 schema、启用 WAL 模式
--- @param path string 数据库文件路径
--- @return boolean success
--- @return string|nil error
function M.open(path) end

--- 关闭数据库连接
function M.close() end

--- 执行写操作（INSERT/UPDATE/DELETE/CREATE）
--- @param sql string SQL 语句（支持 ? 占位符）
--- @param params? table 参数列表
--- @return boolean success
--- @return string|nil error
function M.exec(sql, params) end

--- 执行查询操作（SELECT）
--- @param sql string SQL 语句（支持 ? 占位符）
--- @param params? table 参数列表
--- @return table|nil rows 结果行列表
--- @return string|nil error
function M.query(sql, params) end

--- 在事务中执行函数
--- @param fn fun(exec_fn: function): ... 事务函数，exec_fn 用于执行 SQL
--- @return boolean success
--- @return any ... fn 的返回值
function M.transaction(fn) end

--- 检查数据库连接是否存活
--- @return boolean connected
function M.is_connected() end

--- 获取数据库文件大小（字节）
--- @return number|nil size
function M.file_size() end

return M
```

### 5.6 core/store.lua — 数据存储抽象层

```lua
local M = {}

--- 添加单词到数据库（自动创建 SRS review 记录）
--- @param word string 单词（全小写存储）
--- @param opts? {definition?: string, phonetic?: string, examples?: string[], tags?: string}
--- @return boolean success
--- @return string|nil error
function M.add(word, opts) end

--- 删除单词（级联删除 reviews 和 quiz_history）
--- @param word string 单词
--- @return boolean success
--- @return string|nil error
function M.remove(word) end

--- 获取单词详情
--- @param word string 单词
--- @return table|nil word_record {id, word, phonetic, definition, examples, tags, created_at}
--- @return string|nil error
function M.get(word) end

--- 列出单词（支持分页、排序、筛选）
--- @param opts? {limit?: number, offset?: number, status?: string, tag?: string}
--- @return table words 单词列表
--- @return string|nil error
function M.list(opts) end

--- 获取到期复习的单词（next_review <= now）
--- @param limit? number 最大数量，默认 20
--- @return table words 到期单词列表（含 SRS 信息）
--- @return string|nil error
function M.get_due(limit) end

--- 获取新词（status='new'）
--- @param limit? number 最大数量，默认配置 daily_new
--- @return table words 新词列表
--- @return string|nil error
function M.get_new(limit) end

--- 更新复习结果（SM-2 算法计算后写入数据库）
--- @param word_id number 单词 ID
--- @param quality number 评分（0-5）
--- @return boolean success
--- @return string|nil error
function M.update_review(word_id, quality) end

--- 记录测验答案
--- @param word_id number 单词 ID
--- @param correct boolean 是否正确
--- @return boolean success
--- @return string|nil error
function M.record_quiz(word_id, correct) end

--- 获取学习统计
--- @return table stats {
---   total: number,            -- 单词总数
---   new_count: number,        -- 新词数
---   learning_count: number,   -- 学习中
---   review_count: number,     -- 复习中
---   mastered_count: number,   -- 已掌握
---   today_learned: number,    -- 今日学习数
---   today_reviewed: number,   -- 今日复习数
---   streak: number,           -- 连续学习天数
---   quiz_avg: number|nil,     -- 测验平均正确率
--- }
function M.stats() end

--- 更新单词状态
--- @param word_id number 单词 ID
--- @param status "new"|"learning"|"review"|"mastered"
--- @return boolean success
--- @return string|nil error
function M.update_status(word_id, status) end

--- 批量添加单词（用于词书导入）
--- @param words table [{word, definition?, phonetic?, examples?, tags?}, ...]
--- @return number added 新增数量
--- @return number skipped 跳过数量
--- @return string|nil error
function M.batch_add(words) end

return M
```

### 5.7 core/srs.lua — SM-2 间隔重复算法

```lua
local M = {}

--- SM-2 算法：计算下次复习参数
--- @param quality number 用户评分（0-5）
--- @param repetitions number 连续正确次数
--- @param ease_factor number 当前难度因子（≥ 1.3）
--- @param interval number 当前间隔天数
--- @return number new_ease_factor 新难度因子
--- @return number new_interval 新间隔天数
--- @return number new_repetitions 新连续正确次数
--- @return number next_review_timestamp 下次复习时间（Unix timestamp）
function M.calculate(quality, repetitions, ease_factor, interval) end

--- 判断单词是否到期需要复习
--- @param next_review number 下次复习时间（Unix timestamp）
--- @return boolean is_due
function M.is_due(next_review) end

--- 根据连续正确次数和间隔天数判断状态
--- @param repetitions number 连续正确次数
--- @param interval number 当前间隔天数
--- @return "new"|"learning"|"review"|"mastered" status
function M.determine_status(repetitions, interval) end

return M
```

**SM-2 算法规则：**

| 条件 | 操作 |
|------|------|
| `quality < 3`（错误） | `reps = 0`, `interval = 1` |
| `quality ≥ 3`（正确）且 `reps = 0` | `reps = 1`, `interval = 1` |
| `quality ≥ 3`（正确）且 `reps = 1` | `reps = 2`, `interval = 6` |
| `quality ≥ 3`（正确）且 `reps ≥ 2` | `reps + 1`, `interval = interval × EF` |
| 所有情况 | `EF = max(1.3, EF + 0.1 - (5-q) × (0.08 + (5-q) × 0.02))` |

**状态流转（ADR-006 决策）：**

```mermaid
stateDiagram-v2
    [*] --> new: 添加单词
    new --> learning: 首次学习（VocabLearn）
    learning --> review: 首次复习评分
    review --> mastered: 连续正确 ≥ 3 次
    review --> learning: 评分 < 3（错误）
    mastered --> review: 评分 < 3（遗忘）
```

> **ADR-006 决策**：`learning → review` 转换发生在**首次复习评分时**，而非学习阶段。学习阶段（VocabLearn）只做 `new → learning`。这解决了 ISSUE-001 的状态流转冲突。

### 5.8 core/word.lua — 词典查询

```lua
local M = {}

--- 查询单词释义（三级查询链）
--- 1. 查数据库（store.get）
--- 2. 查内置词典（BUILTIN_DICT）
--- 3. 查 wordbook 文件（data/*.txt）
--- @param word string 单词
--- @return table|nil result {word, phonetic, definition, examples, source}
---   source: "db" | "dict" | "wordbook"
--- @return string|nil error
function M.lookup(word) end

--- 获取光标下的单词
--- 过滤非字母字符（保留连字符和撇号）
--- @return string|nil word
function M.get_cursor_word() end

return M
```

**查询优先级：**

```mermaid
flowchart LR
    W["输入单词"] --> DB{"数据库?"}
    DB -->|命中| R1["返回 source=db"]
    DB -->|未命中| Dict{"内置词典?"}
    Dict -->|命中| R2["返回 source=dict"]
    Dict -->|未命中| WB{"wordbook 文件?"}
    WB -->|命中| R3["返回 source=wordbook"]
    WB -->|未命中| R4["返回 nil"]
```

### 5.9 core/import.lua — 词书导入

```lua
local M = {}

--- 导入指定词书
--- @param tag string 词书标识
--- @return number|nil added 新增数量
--- @return number|nil skipped 跳过数量
--- @return string|nil error
function M.import(tag) end

--- 列出可用词书
--- @return table books {{name: string, tag: string, count: number}, ...}
function M.list_books() end

return M
```

**词书扩展机制（ISSUE-003 修复）：**

词书通过 `WORD_BOOKS` 表定义，新增词书只需：
1. 在 `data/` 目录添加词书文件（TSV 格式：`word\tdefinition\tphonetic`）
2. 在 `WORD_BOOKS` 表添加元数据条目

```lua
local WORD_BOOKS = {
  { name = "CET4 核心词汇", tag = "cet4", file = "cet4.txt" },
  { name = "CET6 核心词汇", tag = "cet6", file = "cet6.txt" },
  { name = "考研英语词汇", tag = "ky",   file = "ky.txt" },
  { name = "高考英语词汇", tag = "gk",   file = "gk.txt" },
  -- 扩展点：添加新词书只需追加条目
}
```

### 5.10 core/util.lua — 工具函数

```lua
local M = {}

--- 获取调试信息
--- @return table info {
---   version: string,         -- 插件版本
---   db_path: string,         -- 数据库路径
---   db_size: number|nil,     -- 数据库文件大小（字节）
---   db_connected: boolean,   -- 数据库连接状态
---   config: table,           -- 当前配置摘要
---   word_count: number,      -- 单词总数
--- }
function M.debug_info() end

--- 健康检查
--- @return table checks {{name: string, ok: boolean, detail: string}, ...}
---   检查项：Neovim 版本、sqlite.lua、数据库连接、文件权限、词书文件
function M.health_check() end

return M
```

---

## 6. UI 组件设计

### 6.1 components/init.lua — 组件库

```lua
local M = {}

--- 创建浮窗
--- @param opts {
---   width?: number,       -- 宽度比例 0.1-1.0，默认 0.8
---   height?: number,      -- 高度比例 0.1-1.0，默认 0.8
---   title?: string,       -- 标题文本
---   border?: string,      -- 边框 "rounded"|"single"|"double"|"solid"|"none"
---   enter?: boolean,      -- 是否自动聚焦，默认 true
---   keymaps?: table,      -- {{mode: string, key: string, action: function}, ...}
--- }
--- @return number buf_id 缓冲区 ID
--- @return number win_id 窗口 ID
function M.create_float(opts) end

--- 创建输入框
--- @param opts {
---   prompt?: string,           -- 提示文本，默认 "> "
---   default?: string,          -- 默认值
---   on_confirm: fun(input: string|nil),  -- 确认回调（nil = 取消）
--- }
function M.create_input(opts) end

--- 关闭浮窗
--- @param win_id number 窗口 ID
function M.close_float(win_id) end

--- 渲染文本行到缓冲区
--- @param buf_id number 缓冲区 ID
--- @param lines string[] 文本行
--- @param opts? {highlight?: boolean, filetype?: string}
function M.render_lines(buf_id, lines, opts) end

--- 渲染底部按钮栏
--- @param buf_id number 缓冲区 ID
--- @param buttons table {{label: string, key: string, action: function}, ...}
function M.render_buttons(buf_id, buttons) end

--- 获取当前活跃浮窗
--- @return number|nil buf_id
--- @return number|nil win_id
function M.get_current() end

return M
```

### 6.2 视图交互模式

所有视图遵循统一的交互模式：

```
┌────────────────────────────────────────────┐
│  标题栏                                     │
├────────────────────────────────────────────┤
│                                            │
│  内容区域                                   │
│  （单词、释义、选项等）                       │
│                                            │
├────────────────────────────────────────────┤
│  操作提示: <Enter> 继续  q 退出              │
└────────────────────────────────────────────┘
```

**通用快捷键：**
- `q` / `<Esc>` — 关闭浮窗，退出
- `<Enter>` — 确认/继续
- `j/k` / `<Up>/<Down>` — 列表导航

### 6.3 views/learn.lua — 学习视图

```lua
local M = {}

--- 打开学习界面（逐词展示今日新词）
--- @param on_next? fun(word: table) 展示释义时的回调
--- @param on_exit? fun(learned_count: number) 退出时的回调
function M.open(on_next, on_exit) end

return M
```

**交互流程：**

```mermaid
stateDiagram-v2
    [*] --> ShowWord: get_new(daily_new)
    ShowWord --> ShowDefinition: <Enter>
    ShowDefinition --> ShowWord: <Enter> (下一个)
    ShowDefinition --> [*]: 最后一个单词
    ShowWord --> [*]: q/Esc
    ShowDefinition --> [*]: q/Esc

    note right of ShowWord: 更新状态 new→learning
    note right of ShowDefinition: 显示音标+释义+例句
```

### 6.4 views/review.lua — 复习视图

```lua
local M = {}

--- 打开复习界面（卡片翻转 + SM-2 评分）
--- @param on_rate? fun(word_id: number, quality: number) 评分回调
--- @param on_exit? fun(reviewed_count: number, correct_rate: number) 退出回调
function M.open(on_rate, on_exit) end

return M
```

**交互流程：**

```mermaid
stateDiagram-v2
    [*] --> ShowFront: get_due()
    ShowFront --> ShowBack: <Enter> 翻转
    ShowBack --> ShowFront: 1-5 评分
    ShowBack --> [*]: q/Esc

    note right of ShowFront: 单词（隐藏释义）
    note right of ShowBack: 释义 + 评分提示
    note left of ShowBack: update_review() 调用 SM-2
```

### 6.5 views/quiz.lua — 测验视图

```lua
local M = {}

--- 打开测验界面（4 选 1 选择题）
--- @param on_answer? fun(word_id: number, correct: boolean) 答题回调
--- @param on_exit? fun(total: number, correct: number, rate: number) 退出回调
function M.open(on_answer, on_exit) end

return M
```

**交互流程：**

```mermaid
stateDiagram-v2
    [*] --> ShowQuestion: list() + shuffle
    ShowQuestion --> ShowResult: 1-4 选择
    ShowResult --> ShowQuestion: <Enter> 下一题
    ShowResult --> [*]: 最后一题
    ShowQuestion --> [*]: q/Esc

    note right of ShowQuestion: 单词 + 4 个选项
    note right of ShowResult: 正确/错误 + 高亮答案
    note left of ShowResult: record_quiz()
```

### 6.6 views/wordbook.lua — 单词本视图

```lua
local M = {}

--- 打开单词本浏览
--- @param on_select? fun(word: table) 选中单词回调
--- @param on_exit? fun() 退出回调
function M.open(on_select, on_exit) end

return M
```

**功能：**
- 分页浏览（`n/p` 翻页，每页 20 词）
- 上下导航（`j/k`）
- 查看详情（`<Enter>`）
- 退出（`q`）

### 6.7 views/dashboard.lua — 统计面板

```lua
local M = {}

--- 打开统计面板
function M.open() end

return M
```

**展示内容：**
- 单词总数 + 各状态分布
- 今日学习/复习数
- 连续学习天数
- 测验平均正确率

---

## 7. 数据模型设计

### 7.1 Schema 定义

#### words 表（单词表）

```sql
CREATE TABLE IF NOT EXISTS words (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  word        TEXT    NOT NULL UNIQUE,              -- 单词（全小写存储）
  phonetic    TEXT,                                  -- 音标，如 "/həˈloʊ/"
  definition  TEXT    NOT NULL,                      -- 释义（JSON array 或纯文本）
  examples    TEXT,                                  -- 例句（JSON array）
  tags        TEXT,                                  -- 标签（逗号分隔，如 "cet4,custom"）
  created_at  INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))  -- Unix timestamp
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_words_word ON words(word);
```

#### reviews 表（SRS 学习状态表）

```sql
CREATE TABLE IF NOT EXISTS reviews (
  id            INTEGER PRIMARY KEY AUTOINCREMENT,
  word_id       INTEGER NOT NULL REFERENCES words(id) ON DELETE CASCADE,
  ease_factor   REAL    NOT NULL DEFAULT 2.5,         -- SM-2 难度因子（1.3-2.5）
  interval      INTEGER NOT NULL DEFAULT 0,            -- 间隔天数
  repetitions   INTEGER NOT NULL DEFAULT 0,            -- 连续正确次数
  next_review   INTEGER NOT NULL,                      -- 下次复习时间（Unix timestamp）
  last_review   INTEGER,                               -- 上次复习时间
  status        TEXT    NOT NULL DEFAULT 'new'
                      CHECK(status IN ('new', 'learning', 'review', 'mastered')),
  UNIQUE(word_id)
);

CREATE INDEX IF NOT EXISTS idx_reviews_next_review ON reviews(next_review);
CREATE INDEX IF NOT EXISTS idx_reviews_status ON reviews(status);
```

#### quiz_history 表（测验记录表）

```sql
CREATE TABLE IF NOT EXISTS quiz_history (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  word_id     INTEGER NOT NULL REFERENCES words(id) ON DELETE CASCADE,
  correct     INTEGER NOT NULL DEFAULT 0 CHECK(correct IN (0, 1)),
  answered_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))
);

CREATE INDEX IF NOT EXISTS idx_quiz_history_word_id ON quiz_history(word_id);
CREATE INDEX IF NOT EXISTS idx_quiz_history_answered_at ON quiz_history(answered_at);
```

### 7.2 ER 关系图

```mermaid
erDiagram
    words ||--o| reviews : "1:0..1"
    words ||--o{ quiz_history : "1:0..*"

    words {
        INTEGER id PK "自增主键"
        TEXT word UK "单词（唯一，全小写）"
        TEXT phonetic "音标"
        TEXT definition "释义"
        TEXT examples "例句 JSON"
        TEXT tags "标签（逗号分隔）"
        INTEGER created_at "创建时间 Unix"
    }

    reviews {
        INTEGER id PK "自增主键"
        INTEGER word_id FK "关联 words.id"
        REAL ease_factor "SM-2 难度因子"
        INTEGER interval "间隔天数"
        INTEGER repetitions "连续正确次数"
        INTEGER next_review "下次复习时间"
        INTEGER last_review "上次复习时间"
        TEXT status "new/learning/review/mastered"
    }

    quiz_history {
        INTEGER id PK "自增主键"
        INTEGER word_id FK "关联 words.id"
        INTEGER correct "0=错误 1=正确"
        INTEGER answered_at "答题时间 Unix"
    }
```

### 7.3 索引策略

| 表 | 索引 | 用途 | 查询场景 |
|----|------|------|---------|
| `words` | `idx_words_word` (UNIQUE) | 按单词精确查找 | `store.get()`, `store.add()` 去重 |
| `reviews` | `idx_reviews_next_review` | 按到期时间排序 | `store.get_due()` |
| `reviews` | `idx_reviews_status` | 按状态筛选 | `store.get_new()`, 统计 |
| `quiz_history` | `idx_quiz_history_word_id` | 按单词查历史 | 统计正确率 |
| `quiz_history` | `idx_quiz_history_answered_at` | 按时间查历史 | 今日测验统计 |

### 7.4 字段约束

| 字段 | 约束 | 说明 |
|------|------|------|
| `words.word` | NOT NULL, UNIQUE | 全小写存储，避免大小写重复（BC-029） |
| `words.definition` | NOT NULL | 无释义时填 "暂无释义" |
| `reviews.word_id` | FK, ON DELETE CASCADE | 删除单词自动清理 SRS 记录 |
| `reviews.status` | CHECK IN (4 states) | 状态机约束 |
| `reviews.ease_factor` | DEFAULT 2.5 | SM-2 初始值 |
| `quiz_history.correct` | CHECK IN (0, 1) | 布尔值用整数表示 |

---

## 8. 配置管理设计

### 8.1 完整配置结构

```lua
{
  db_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.db",
  json_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.json",
  learn = {
    daily_new = 10,         -- integer ≥ 1
    review_interval = 1,    -- integer ≥ 1
  },
  quiz = {
    count = 10,             -- integer ≥ 1, 默认 10
  },
  ui = {
    width = 0.8,            -- number 0.1-1.0
    height = 0.8,           -- number 0.1-1.0
  },
  word = {
    max_length = 100,       -- integer ≥ 1, =100 允许
  },
}
```

### 8.2 合并策略

使用 `vim.tbl_deep_extend("force", defaults, user_opts)`：
- 用户只传需要覆盖的字段
- 嵌套 table 支持部分覆盖
- 未知字段透传（不报错）

### 8.3 校验规则

| 字段 | 类型 | 范围 | 默认值 | 校验失败 |
|------|------|------|--------|---------|
| `db_path` | string | 非空 | `stdpath("data")/vocab.nvim/vocab.db` | warn + 用默认值 |
| `learn.daily_new` | integer | ≥ 1 | 10 | warn + 用默认值 |
| `learn.review_interval` | integer | ≥ 1 | 1 | warn + 用默认值 |
| `quiz.count` | integer | ≥ 1 | 10 | warn + 用默认值 |
| `ui.width` | number | 0.1-1.0 | 0.8 | warn + 用默认值 |
| `ui.height` | number | 0.1-1.0 | 0.8 | warn + 用默认值 |
| `word.max_length` | integer | ≥ 1 | 100 | warn + 用默认值 |

---

## 9. Issue 修复方案

### 9.1 ISSUE-002: 测验题数配置缺失

**问题**：CMD-009 说"默认 10 题，可配置"，但配置规范中无对应项。

**修复**：在 `conf.lua` defaults 中添加 `quiz.count = 10`。

```lua
-- conf.lua 新增
quiz = {
  count = 10,  -- 测验题数，≥ 1
},

-- quiz.lua 使用
local cfg = conf.get()
local quiz_count = math.min(cfg.quiz.count, #all_words)
```

**影响**：
- `conf.lua` — defaults 添加 `quiz` 字段
- `conf.validate()` — 添加 `quiz.count` 校验
- `quiz.lua` — 读取 `cfg.quiz.count` 替代硬编码 `10`

### 9.2 ISSUE-003: 词书扩展机制

**问题**：US-005 AC 只测试 cet4，未覆盖其他词书。

**修复**：在架构中明确定义词书扩展机制（见 5.9 节），并在 `import.lua` 中支持动态发现。

```lua
-- import.lua 扩展：支持通过配置添加自定义词书
-- 用户可在 setup() 中添加自定义词书路径
```

**验收补充**：至少 cet4 和 cet6 都应有测试覆盖。

### 9.3 ISSUE-004: 单词长度边界值

**问题**：BC-008 说 ">100 字符拒绝"，但 =100 是否允许？

**修复**：明确 **=100 允许**，即 `#word <= 100` 通过，`#word > 100` 拒绝。

```lua
-- store.lua 修改
local max_len = conf.get().word.max_length  -- 默认 100
if #word > max_len then
  return false, "单词过长（最多" .. max_len .. "字符）"
end
```

**配置化**：`word.max_length` 可配置，默认 100。

### 9.4 ISSUE-005: 连续学习天数定义

**问题**：US-010 "连续学习天数"定义模糊。

**修复**：明确定义——**连续学习天数**指从今天起，向前连续有多少天至少完成了 1 次学习或复习操作。

```sql
-- 实现方式：查询 reviews 表中 last_review 按天去重后的连续天数
-- 逻辑：从今天开始，逐天向前检查是否有 last_review 记录
-- 中断即停止计数
```

**具体实现**：`store.stats()` 中的 `streak` 计算逻辑：

```lua
-- 伪代码
function calculate_streak()
  local today = today_start_timestamp()
  local streak = 0
  local check_day = today

  while true do
    local rows = db.query(
      "SELECT COUNT(*) as cnt FROM reviews WHERE last_review >= ? AND last_review < ?",
      { check_day, check_day + 86400 }
    )
    if rows and rows[1].cnt > 0 then
      streak = streak + 1
      check_day = check_day - 86400  -- 向前一天
    else
      break
    end
  end

  return streak
end
```

---

## 10. 非功能需求架构支持

### 10.1 性能

| 操作 | 目标 | 实现方式 |
|------|------|---------|
| 单词查询 | < 100ms | SQLite UNIQUE 索引 + 参数化查询 |
| 词书导入 1000 词 | < 5s | 事务批量写入（单事务内循环 INSERT） |
| 单词本加载 | < 2s | 分页查询 `LIMIT/OFFSET`，每页 20-50 词 |
| 浮窗渲染 | 即时 | Neovim 原生 `nvim_open_win` API |
| 复习到期查询 | < 100ms | `idx_reviews_next_review` 索引 |
| 统计聚合 | < 200ms | 预计算 + `COUNT/SUM/AVG` 聚合 |

### 10.2 可测试性

**设计目标**：核心逻辑可独立测试（不依赖 Neovim UI）。

```
┌──────────────────────────────────────────────────┐
│              可测试的纯逻辑层                       │
│  srs.lua (完全纯函数)                              │
│  conf.lua (validate, merge — 无副作用)             │
│  word.lua (lookup — 依赖 store，可 mock)           │
│  store.lua (CRUD — 依赖 db，可用内存 SQLite 测试)   │
├──────────────────────────────────────────────────┤
│              需要 Neovim 环境的层                    │
│  db.lua (依赖 sqlite.lua)                         │
│  views/*.lua (依赖 nvim API)                      │
│  components/init.lua (依赖 nvim API)              │
│  commands.lua (依赖 vim.notify)                   │
└──────────────────────────────────────────────────┘
```

**测试策略**：
- `srs.lua` — 纯函数测试，无需 mock
- `conf.lua` — 输入输出测试
- `store.lua` — 使用内存 SQLite（`:memory:`）测试
- `views/*.lua` — 集成测试（需要 Neovim headless 模式）

### 10.3 兼容性

| 依赖 | 最低版本 | 检查方式 |
|------|---------|---------|
| Neovim | 0.9 | `vim.version()` |
| sqlite.lua | latest | `pcall(require, "sqlite")` |
| lazy.nvim | latest | 用户自行安装 |

### 10.4 数据安全

- **WAL 模式**：`PRAGMA journal_mode=WAL`，支持并发读写
- **事务保护**：所有批量写入使用 `db.transaction()`
- **级联删除**：`ON DELETE CASCADE` 保证数据一致性
- **自动建库**：首次使用自动创建目录和数据库文件

---

## 11. 错误处理策略

### 11.1 统一错误返回

所有函数遵循：`@return T|nil result, string|nil error`

调用方检查 `err ~= nil` 决定是否继续。

### 11.2 用户通知规范

```lua
-- 成功
vim.notify("[vocab] 已添加: hello", vim.log.levels.INFO)

-- 警告（用户操作问题）
vim.notify("[vocab] 单词已存在: hello", vim.log.levels.WARN)

-- 错误（系统问题）
vim.notify("[vocab] 数据库连接失败: " .. err, vim.log.levels.ERROR)
```

### 11.3 数据库错误处理

| 场景 | 处理 |
|------|------|
| `db.open()` 失败 | 提示错误，建议删除数据库文件重建 |
| `db.exec/query()` 失败 | 返回 error 字符串 |
| 事务失败 | 自动 ROLLBACK，返回 error |
| 磁盘空间不足 | 捕获错误，提示用户 |
| 数据库损坏 | 提示删除 `.db` 文件重启 |

---

## 12. 设计决策记录 (ADR)

### ADR-001: 使用 sqlite.lua 而非原生 sqlite3 CLI

**状态**：已接受

**背景**：需要在 Lua 中操作 SQLite 数据库。

**方案对比**：

| 方案 | 优势 | 劣势 |
|------|------|------|
| sqlite.lua | 原生绑定、参数化查询、事务支持 | 多一个外部依赖 |
| os.execute("sqlite3") | 无额外依赖 | 需 fork 子进程、SQL 注入风险、无事务 |

**决策**：使用 sqlite.lua

**理由**：性能好、API 统一、Neovim 社区标准。

### ADR-002: store.lua 作为数据访问抽象层

**状态**：已接受

**背景**：视图层和命令层需要访问数据库，但不应直接操作 SQL。

**决策**：引入 store.lua 作为业务级 CRUD 层。

**理由**：
- 视图层只需 `store.get(word)`，无需关心 SQL
- 业务逻辑（如添加单词同时创建 SRS 记录）集中在 store 层
- 便于测试（mock store 比 mock db 简单）

### ADR-003: 浮窗 UI 组件化

**状态**：已接受

**背景**：多个视图需要创建浮窗，代码重复。

**决策**：components/init.lua 提供统一接口。

**理由**：消除重复、统一风格、便于扩展。

### ADR-004: SM-2 算法独立为 srs.lua

**状态**：已接受

**背景**：间隔重复算法是核心功能。

**决策**：srs.lua 纯函数实现，store.lua 调用。

**理由**：可测试、可替换（未来可换 SM-17）。

### ADR-005: JSON fallback 存储（F8 需求）

**状态**：已接受

**背景**：当 SQLite 不可用时，需要降级方案。

**决策**：在 `conf.json_path` 指定的路径维护 JSON 文件作为 fallback。

**实现**：`store.lua` 检测 `db.is_connected()`，若为 false 则使用 JSON 文件读写。

**影响**：
- 正面：无 SQLite 环境也能使用基本功能
- 负面：性能较差，无事务保证
- 路径：`vim.fn.stdpath("data") .. "/vocab.nvim/vocab.json"`

### ADR-006: 状态流转规则明确化（ISSUE-001 修复）

**状态**：已接受

**背景**：US-008 AC-3 与状态流转逻辑冲突。

**决策**：
- `new → learning`：在 VocabLearn 中，用户首次查看单词释义时触发
- `learning → review`：在 VocabReview 中，用户首次对 learning 状态的单词评分时触发
- `review → mastered`：连续正确 ≥ 3 次时触发
- `review → learning`：评分 < 3 时重置

**理由**：学习阶段只做"认识"（new→learning），复习阶段才做"检验"（learning→review）。这符合语义——"学习"不等于"掌握"。

### ADR-007: quiz.count 配置化（ISSUE-002 修复）

**状态**：已接受

**背景**：CMD-009 说"可配置"但无对应配置项。

**决策**：添加 `quiz.count = 10` 到默认配置。

**理由**：满足需求文档要求，用户可自定义测验题数。

### ADR-008: 单词长度 =100 允许（ISSUE-004 修复）

**状态**：已接受

**背景**：BC-008 边界值不明确。

**决策**：`#word <= 100` 允许，`#word > 100` 拒绝。

**理由**：100 字符已是极端长度，=100 应该允许。配置化 `word.max_length` 让用户可调。

---

*文档版本：1.0 | 最后更新：2026-07-23 | Architect*

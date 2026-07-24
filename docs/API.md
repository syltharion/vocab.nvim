# vocab.nvim API 参考

> Phase 8 文档 | writer-dev | 2026-07-24
> 基于源码 `lua/vocab/` 实际实现

---

## 目录

1. [模块架构概览](#1-模块架构概览)
2. [vocab (入口)](#2-vocab-入口)
3. [vocab.core.conf — 配置管理](#3-vocabcoreconf--配置管理)
4. [vocab.core.db — SQLite 数据库层](#4-vocabcoredb--sqlite-数据库层)
5. [vocab.core.store — 数据存储抽象层](#5-vocabcorestore--数据存储抽象层)
6. [vocab.core.srs — SM-2 间隔重复算法](#6-vocabcoresrs--sm-2-间隔重复算法)
7. [vocab.core.word — 词典查询](#7-vocabcoreword--词典查询)
8. [vocab.core.import — 词书导入](#8-vocabcoreimport--词书导入)
9. [vocab.core.util — 工具函数](#9-vocabcoreutil--工具函数)
10. [vocab.frontend.components — UI 组件库](#10-vocabfrontendcomponents--ui-组件库)
11. [vocab.frontend.views — 视图模块](#11-vocabfrontendviews--视图模块)
12. [数据模型](#12-数据模型)

---

## 1. 模块架构概览

```
┌─────────────────────────────────────────────────┐
│  命令层    register.lua → commands.lua           │  Vim 用户命令入口
├─────────────────────────────────────────────────┤
│  视图层    frontend/views/*.lua                  │  UI 交互逻辑
├─────────────────────────────────────────────────┤
│  核心层    core/store.lua, srs.lua, word.lua     │  业务逻辑
├─────────────────────────────────────────────────┤
│  基础层    core/db.lua, conf.lua, import.lua     │  数据库、配置、导入
└─────────────────────────────────────────────────┘
```

**模块依赖关系：**

```
init.lua ──→ conf.lua
         ──→ db.lua
         ──→ register.lua ──→ commands.lua
                                   ├──→ store.lua ──→ db.lua, srs.lua
                                   ├──→ word.lua ──→ store.lua
                                   ├──→ import.lua ──→ store.lua
                                   ├──→ util.lua ──→ db.lua, conf.lua
                                   └──→ views/*.lua ──→ components/init.lua, store.lua
```

---

## 2. vocab (入口)

**文件：** `lua/vocab/init.lua`

插件入口模块，负责初始化配置、打开数据库、注册命令。

### `M.setup(user_opts?)`

初始化插件。幂等调用——重复调用时若已初始化则直接返回。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `user_opts` | `table?` | 用户配置覆盖项，结构见 [配置选项](#3-vocabcoreconf--配置管理) |

**行为：**

1. 合并用户配置与默认配置（`conf.setup`）
2. 打开 SQLite 数据库连接（`db.open`）
3. 注册 12 个 Vim 用户命令（`register.register`）
4. 设置 `M.initialized = true`

**异常：** 数据库打开失败时抛出 error。

**示例：**

```lua
require("vocab").setup({
  learn = { daily_new = 20 },
  quiz = { count = 15 },
})
```

### `M.initialized`

- **类型：** `boolean`
- **说明：** 插件是否已初始化。命令执行前会检查此标志，未初始化时提示用户调用 `setup()`。

---

## 3. vocab.core.conf — 配置管理

**文件：** `lua/vocab/core/conf.lua`

管理插件配置的默认值、用户覆盖、深度合并和校验。

### `M.defaults`

默认配置表（只读参考）：

```lua
{
  db_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.db",
  json_path = vim.fn.stdpath("data") .. "/vocab.nvim/vocab.json",
  learn = {
    daily_new = 10,
    review_interval = 1,
  },
  quiz = {
    count = 10,
  },
  word = {
    max_length = 100,
  },
  ui = {
    width = 0.8,
    height = 0.8,
  },
}
```

### `M.setup(user_opts?) → config`

合并用户配置与默认配置，存储为当前配置。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `user_opts` | `table?` | 用户配置覆盖项 |

**返回值：** `table` — 合并后的完整配置副本

**合并策略：** 使用 `vim.tbl_deep_extend("force", defaults, user_opts)`，用户只传需要覆盖的字段。

### `M.get() → config`

获取当前配置的只读副本。若未调用 `setup()`，返回 `defaults`。

**返回值：** `table` — 配置副本

### `M.validate(opts) → valid, error?`

校验配置选项的类型和范围。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `opts` | `table` | 待校验的配置表 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `valid` | `boolean` | 是否通过校验 |
| `error` | `string?` | 校验失败时的错误信息 |

**校验规则：**

| 字段 | 类型 | 范围 |
|------|------|------|
| `db_path` | string | 非空 |
| `learn.daily_new` | number | >= 1 |
| `learn.review_interval` | number | >= 1 |
| `quiz.count` | number | >= 1 |
| `word.max_length` | number | >= 1 |
| `ui.width` | number | 0.1-1.0 |
| `ui.height` | number | 0.1-1.0 |

### `M._reset()`

重置内部状态。仅用于测试。

---

## 4. vocab.core.db — SQLite 数据库层

**文件：** `lua/vocab/core/db.lua`

SQLite 连接管理，封装了所有底层数据库操作。使用 `kkharji/sqlite.lua` 作为 Lua 绑定。

### `M.open(path) → success, error?`

打开（或创建）SQLite 数据库连接。

**行为：**

1. 检查是否已有连接（有则直接返回）
2. 查找并加载 sqlite.lua
3. 创建数据库文件的父目录
4. 建立连接，启用 WAL 模式
5. 初始化 schema（words, reviews, quiz_history 三张表）

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `path` | `string` | 数据库文件路径 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `success` | `boolean` | 是否成功 |
| `error` | `string?` | 失败时的错误信息 |

**Schema 创建：** 自动创建 `words`、`reviews`、`quiz_history` 表及相关索引（详见[数据模型](#12-数据模型)）。

### `M.close()`

关闭数据库连接。若未连接则无操作。

### `M.exec(sql, params?) → success, error?`

执行写操作（INSERT/UPDATE/DELETE/CREATE/PRAGMA）。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `sql` | `string` | SQL 语句，使用 `?` 作为占位符 |
| `params` | `table?` | 参数列表（按位置对应 `?`） |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `success` | `boolean` | 是否成功 |
| `error` | `string?` | 失败时的错误信息 |

**示例：**

```lua
local ok, err = db.exec("INSERT INTO words (word, definition) VALUES (?, ?)", { "hello", "你好" })
```

### `M.query(sql, params?) → rows?, error?`

执行查询操作（SELECT）。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `sql` | `string` | SQL 语句，使用 `?` 作为占位符 |
| `params` | `table?` | 参数列表 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `rows` | `table?` | 结果行列表，每行为一个 table |
| `error` | `string?` | 失败时的错误信息 |

**示例：**

```lua
local rows, err = db.query("SELECT * FROM words WHERE word = ?", { "hello" })
if rows and #rows > 0 then
  print(rows[1].definition)
end
```

### `M.transaction(fn) → success, ...`

在事务中执行函数。成功时自动 COMMIT，失败时自动 ROLLBACK。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `fn` | `fun(exec_fn)` | 事务函数。`exec_fn(sql, params)` 用于执行 SQL，失败时抛出 error 触发回滚 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `success` | `boolean` | 事务是否成功提交 |
| `...` | `any` | `fn` 的返回值 |

**示例：**

```lua
local ok, err = db.transaction(function(exec_fn)
  exec_fn("INSERT INTO words (word, definition) VALUES (?, ?)", { "hello", "你好" })
  exec_fn("INSERT INTO reviews (word_id, next_review) VALUES (?, ?)", { 1, os.time() + 86400 })
end)
```

### `M.is_connected() → connected`

检查数据库连接是否存活。

**返回值：** `boolean` — 连接是否可用

### `M.file_size() → size?`

获取数据库文件大小（字节）。

**返回值：** `number?` — 文件大小，连接未建立时返回 nil

---

## 5. vocab.core.store — 数据存储抽象层

**文件：** `lua/vocab/core/store.lua`

业务级 CRUD 操作，封装了数据库访问和 SRS 算法调用。视图层和命令层通过此模块操作数据，不直接使用 `db.lua`。

### `M.add(word, opts?) → success, error?`

添加单词到数据库。自动创建关联的 SRS review 记录（status='new'）。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `word` | `string` | 要添加的单词（自动转小写存储） |
| `opts` | `table?` | 可选字段 |
| `opts.definition` | `string?` | 释义，默认 `"暂无释义"` |
| `opts.phonetic` | `string?` | 音标 |
| `opts.examples` | `string[]?` | 例句列表（自动编码为 JSON） |
| `opts.tags` | `string?` | 标签 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `success` | `boolean` | 是否成功 |
| `error` | `string?` | 失败原因（空单词、过长、已存在等） |

**错误情况：**

- 单词为空字符串
- 单词长度超过 `word.max_length`（默认 100）
- 单词已存在（UNIQUE 约束）

**示例：**

```lua
local ok, err = store.add("hello", {
  definition = "int. 你好",
  phonetic = "/həˈloʊ/",
  examples = { "Hello, how are you?" },
})
```

### `M.remove(word) → success, error?`

删除单词。级联删除关联的 reviews 和 quiz_history 记录。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `word` | `string` | 要删除的单词 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `success` | `boolean` | 是否成功 |
| `error` | `string?` | 失败原因（单词不存在等） |

### `M.get(word) → word_record?, error?`

获取单词详情。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `word` | `string` | 要查询的单词 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `word_record` | `table?` | 单词记录，包含 `id, word, phonetic, definition, examples, tags, created_at` |
| `error` | `string?` | 错误信息 |

### `M.list(opts?) → words, error?`

列出单词，支持分页和筛选。

**参数：**

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `opts.limit` | `number?` | 50 | 每页数量 |
| `opts.offset` | `number?` | 0 | 偏移量 |
| `opts.status` | `string?` | nil | 按 SRS 状态筛选（new/learning/review/mastered） |
| `opts.tag` | `string?` | nil | 按标签筛选 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `words` | `table` | 单词列表 |
| `error` | `string?` | 错误信息 |

### `M.get_due(limit?) → words, error?`

获取到期复习的单词（`next_review <= 当前时间`）。

**参数：**

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `limit` | `number?` | 20 | 最大返回数量 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `words` | `table` | 到期单词列表，包含 SRS 信息字段（`ease_factor, interval, repetitions, next_review, last_review, status`） |
| `error` | `string?` | 错误信息 |

### `M.get_new(limit?) → words, error?`

获取新词（status='new'）。

**参数：**

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `limit` | `number?` | `conf.get().learn.daily_new` | 最大返回数量 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `words` | `table` | 新词列表 |
| `error` | `string?` | 错误信息 |

### `M.update_review(word_id, quality) → success, error?`

更新复习结果。内部调用 `srs.calculate()` 计算新的 SM-2 参数并写入数据库。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `word_id` | `number` | 单词 ID |
| `quality` | `number` | 用户评分（0-5）。< 3 为错误，>= 3 为正确 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `success` | `boolean` | 是否成功 |
| `error` | `string?` | 错误信息 |

**副作用：** 更新 reviews 表的 `ease_factor, interval, repetitions, next_review, last_review, status`。

### `M.record_quiz(word_id, correct) → success, error?`

记录测验答案。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `word_id` | `number` | 单词 ID |
| `correct` | `boolean` | 是否答对 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `success` | `boolean` | 是否成功 |
| `error` | `string?` | 错误信息 |

### `M.stats() → stats`

获取学习统计数据。

**返回值：** `table` — 统计信息

| 字段 | 类型 | 说明 |
|------|------|------|
| `total` | `number` | 单词总数 |
| `new_count` | `number` | 新词数 |
| `learning_count` | `number` | 学习中 |
| `review_count` | `number` | 复习中 |
| `mastered_count` | `number` | 已掌握 |
| `today_learned` | `number` | 今日学习数 |
| `today_reviewed` | `number` | 今日复习数 |
| `streak` | `number` | 连续学习天数 |
| `quiz_avg` | `number?` | 测验平均正确率（0-1），无测验记录时为 nil |

### `M.update_status(word_id, status) → success, error?`

更新单词的 SRS 状态。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `word_id` | `number` | 单词 ID |
| `status` | `string` | 新状态：`"new"`, `"learning"`, `"review"`, `"mastered"` |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `success` | `boolean` | 是否成功 |
| `error` | `string?` | 错误信息（无效状态等） |

### `M.batch_add(words) → added, skipped, error?`

批量添加单词。用于词书导入，在单个事务中执行。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `words` | `table` | 单词列表，每项为 `{word, definition?, phonetic?, examples?, tags?}` |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `added` | `number` | 新增数量 |
| `skipped` | `number` | 跳过数量（已存在） |
| `error` | `string?` | 错误信息 |

**示例：**

```lua
local added, skipped, err = store.batch_add({
  { word = "hello", definition = "你好", phonetic = "/həˈloʊ/" },
  { word = "world", definition = "世界", phonetic = "/wɜːrld/" },
})
-- added=2, skipped=0
```

---

## 6. vocab.core.srs — SM-2 间隔重复算法

**文件：** `lua/vocab/core/srs.lua`

纯函数模块，实现 SM-2 间隔重复算法。无副作用，不依赖数据库。

### `M.calculate(quality, repetitions, ease_factor, interval) → new_ef, new_interval, new_reps, next_review`

SM-2 核心算法：根据用户评分计算下次复习参数。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `quality` | `number` | 用户评分（0-5） |
| `repetitions` | `number` | 当前连续正确次数 |
| `ease_factor` | `number` | 当前难度因子（>= 1.3） |
| `interval` | `number` | 当前间隔天数 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `new_ease_factor` | `number` | 新难度因子（>= 1.3） |
| `new_interval` | `number` | 新间隔天数 |
| `new_repetitions` | `number` | 新连续正确次数 |
| `next_review_timestamp` | `number` | 下次复习时间（Unix timestamp） |

**算法规则：**

| 条件 | 新间隔 | 新连续正确次数 |
|------|--------|---------------|
| quality < 3（错误） | 1 天 | 0（重置） |
| quality >= 3 且 reps = 0 | 1 天 | 1 |
| quality >= 3 且 reps = 1 | 6 天 | 2 |
| quality >= 3 且 reps >= 2 | interval × EF | reps + 1 |

**难度因子更新（所有情况）：**

```
new_ef = max(1.3, ef + 0.1 - (5 - quality) * (0.08 + (5 - quality) * 0.02))
```

**示例：**

```lua
local srs = require("vocab.core.srs")

-- 首次正确回答
local ef, interval, reps, next = srs.calculate(4, 0, 2.5, 0)
-- ef=2.36, interval=1, reps=1, next=明天

-- 第二次正确回答
local ef2, interval2, reps2, next2 = srs.calculate(4, 1, 2.36, 1)
-- interval2=6, reps2=2

-- 错误回答（重置）
local ef3, interval3, reps3, next3 = srs.calculate(2, 3, 2.36, 15)
-- interval3=1, reps3=0
```

### `M.is_due(next_review) → is_due`

判断单词是否到期需要复习。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `next_review` | `number` | 下次复习时间（Unix timestamp） |

**返回值：** `boolean` — `os.time() >= next_review`

### `M.determine_status(repetitions, interval) → status`

根据连续正确次数和间隔天数判断单词状态。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `repetitions` | `number` | 连续正确次数 |
| `interval` | `number` | 当前间隔天数 |

**返回值：** `string` — `"new"` | `"learning"` | `"review"` | `"mastered"`

**状态判定规则：**

| 条件 | 状态 |
|------|------|
| `reps = 0` 且 `interval = 0` | `"new"` |
| `reps = 0` 且 `interval > 0` | `"learning"` |
| `reps >= 3` | `"mastered"` |
| 其他 | `"review"` |

---

## 7. vocab.core.word — 词典查询

**文件：** `lua/vocab/core/word.lua`

提供单词释义查询功能，包含三级查询链：数据库 → 内置词典。

### `M.lookup(word) → result?, error?`

查询单词释义。

**查询优先级：**

1. **数据库**（通过 `store.get`） — 已添加到生词本的单词
2. **内置词典**（`BUILTIN_DICT`） — 常用词的内置释义

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `word` | `string` | 要查询的单词 |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `result` | `table?` | 查询结果 |
| `result.word` | `string` | 单词（小写） |
| `result.phonetic` | `string?` | 音标 |
| `result.definition` | `string` | 释义 |
| `result.examples` | `string[]?` | 例句列表 |
| `result.source` | `string` | 数据来源：`"db"` 或 `"dict"` |
| `error` | `string?` | 错误信息 |

**示例：**

```lua
local word = require("vocab.core.word")

local result = word.lookup("hello")
if result then
  print(result.definition)  -- "int. 你好；问候"
  print(result.source)      -- "db" 或 "dict"
end
```

### `M.get_cursor_word() → word?`

获取光标下的单词。自动过滤非字母字符（保留连字符和撇号）。

**返回值：** `string?` — 光标下的单词，无有效单词时返回 nil

---

## 8. vocab.core.import — 词书导入

**文件：** `lua/vocab/core/import.lua`

管理内置词书的导入功能。

### 内置词书

| 标签 | 名称 | 文件 | 格式 |
|------|------|------|------|
| `cet4` | CET4 核心词汇 | `data/cet4.txt` | `word\tdefinition\tphonetic` |
| `cet6` | CET6 核心词汇 | `data/cet6.txt` | 同上 |
| `gk` | 高考英语词汇 | `data/gk.txt` | 同上 |
| `ky` | 考研英语词汇 | `data/ky.txt` | 同上 |

### `M.import(tag) → added?, skipped?, error?`

导入指定词书的所有单词。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `tag` | `string` | 词书标识（`cet4`, `cet6`, `gk`, `ky`） |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `added` | `number?` | 新增单词数 |
| `skipped` | `number?` | 跳过数（已存在） |
| `error` | `string?` | 错误信息（词书不存在、文件不可读等） |

**示例：**

```lua
local import = require("vocab.core.import")

local added, skipped, err = import.import("cet4")
if err then
  vim.notify(err, vim.log.levels.ERROR)
else
  print(string.format("导入完成: 新增 %d, 跳过 %d", added, skipped))
end
```

### `M.list_books() → books`

列出所有可用词书。

**返回值：** `table` — 词书信息列表

| 字段 | 类型 | 说明 |
|------|------|------|
| `books[i].name` | `string` | 词书名称 |
| `books[i].tag` | `string` | 词书标识 |
| `books[i].count` | `number` | 词书单词数 |

---

## 9. vocab.core.util — 工具函数

**文件：** `lua/vocab/core/util.lua`

调试信息和健康检查工具。

### `M.log(msg, level?)`

结构化日志输出。

**参数：**

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `msg` | `string` | — | 日志消息 |
| `level` | `number?` | `vim.log.levels.DEBUG` | 日志级别 |

### `M.debug_info() → info`

获取插件运行状态信息。

**返回值：** `table`

| 字段 | 类型 | 说明 |
|------|------|------|
| `version` | `string` | 插件版本（当前 `"0.1.0"`） |
| `db_path` | `string` | 数据库文件路径 |
| `db_size` | `number?` | 数据库文件大小（字节） |
| `db_connected` | `boolean` | 数据库连接状态 |
| `config` | `table` | 当前配置摘要 |
| `word_count` | `number` | 单词总数 |

### `M.health_check() → checks`

运行健康检查，验证插件依赖是否正常。

**返回值：** `table` — 检查项列表

| 字段 | 类型 | 说明 |
|------|------|------|
| `checks[i].name` | `string` | 检查项名称 |
| `checks[i].ok` | `boolean` | 是否通过 |
| `checks[i].detail` | `string` | 详情（含 ✓/✗ 标记） |

**检查项：**

1. Neovim 版本（>= 0.9）
2. sqlite.lua 是否可用
3. 数据库连接状态
4. 数据库文件读写权限
5. 词书文件是否存在

---

## 10. vocab.frontend.components — UI 组件库

**文件：** `lua/vocab/frontend/components/init.lua`

提供浮窗创建、输入框、文本渲染等 UI 基础组件。所有视图模块共享此组件库。

### `M.create_float(opts?) → buf_id, win_id`

创建居中浮窗。

**参数：**

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `opts.width` | `number?` | 0.8 | 宽度比例（0.1-1.0） |
| `opts.height` | `number?` | 0.8 | 高度比例（0.1-1.0） |
| `opts.title` | `string?` | `"vocab.nvim"` | 标题文本 |
| `opts.border` | `string?` | `"rounded"` | 边框样式（rounded/single/double/solid/none） |
| `opts.enter` | `boolean?` | true | 是否自动聚焦 |
| `opts.keymaps` | `table?` | {} | 快捷键列表 `{mode, key, action}` |

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `buf_id` | `number` | 缓冲区 ID |
| `win_id` | `number` | 窗口 ID |

**行为：**

- 自动注册 `BufLeave` 事件关闭浮窗
- 设置缓冲区 `bufhidden=wipe`

### `M.create_input(opts)`

创建输入框。

**参数：**

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `opts.prompt` | `string?` | `"> "` | 提示文本 |
| `opts.default` | `string?` | `""` | 默认值 |
| `opts.on_confirm` | `fun(input: string\|nil)` | — | 确认回调（nil 表示取消） |

### `M.close_float(win_id)`

关闭浮窗。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `win_id` | `number` | 要关闭的窗口 ID |

### `M.render_lines(buf_id, lines, opts?)`

渲染文本行到缓冲区。设置缓冲区为不可修改状态。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `buf_id` | `number` | 缓冲区 ID |
| `lines` | `string[]` | 文本行列表 |
| `opts.filetype` | `string?` | 设置文件类型 |

### `M.render_buttons(buf_id, buttons)`

渲染底部按钮栏。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `buf_id` | `number` | 缓冲区 ID |
| `buttons` | `table` | 按钮列表 `{label, key, action}` |

### `M.get_current() → buf_id?, win_id?`

获取当前活跃浮窗信息。

**返回值：**

| 值 | 类型 | 说明 |
|----|------|------|
| `buf_id` | `number?` | 缓冲区 ID |
| `win_id` | `number?` | 窗口 ID |

---

## 11. vocab.frontend.views — 视图模块

所有视图遵循统一模式：通过 `components.create_float()` 创建浮窗，使用 `components.render_lines()` 渲染内容，`q`/`<Esc>` 关闭。

### views/dashboard.lua — 统计面板

**`:VocabStats` 对应视图。**

`M.open()`

显示学习统计：单词总数、各状态分布、今日复习数、测验正确率。

### views/wordbook.lua — 单词本

**`:VocabBook` 对应视图。**

`M.open(on_select?, on_exit?)`

分页浏览所有已添加的单词。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `on_select` | `fun(word: table)?` | 选中单词时的回调 |
| `on_exit` | `fun()?` | 退出时的回调 |

**交互：** `j/k` 导航，`n/p` 翻页（每页 20 词），`<Enter>` 查看详情。

### views/learn.lua — 学习视图

**`:VocabLearn` 对应视图。**

`M.open(on_next?, on_exit?)`

逐词展示今日新词。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `on_next` | `fun(word: table)?` | 展示释义时的回调 |
| `on_exit` | `fun(learned_count: number)?` | 退出时的回调 |

**行为：**

1. 获取 `conf.get().learn.daily_new` 个新词
2. 按 `<Enter>` 显示释义，状态从 `new` 更新为 `learning`
3. 再按 `<Enter>` 进入下一个单词
4. 全部完成后显示学习数量

### views/review.lua — 复习视图

**`:VocabReview` 对应视图。**

`M.open(on_rate?, on_exit?)`

卡片翻转复习 + SM-2 评分。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `on_rate` | `fun(word_id: number, quality: number)?` | 评分回调 |
| `on_exit` | `fun(reviewed_count: number, correct_rate: number)?` | 退出回调 |

**交互：**

1. 显示单词（释义隐藏）
2. 按 `<Enter>` 翻转卡片显示释义
3. 按 `1`-`5` 评分（1=完全忘记，5=非常熟悉）
4. 评分后自动调用 `store.update_review()` 更新 SM-2 参数

### views/quiz.lua — 测验视图

**`:VocabQuiz` 对应视图。**

`M.open(on_answer?, on_exit?)`

4 选 1 选择题测验。

**参数：**

| 参数 | 类型 | 说明 |
|------|------|------|
| `on_answer` | `fun(word_id: number, correct: boolean)?` | 答题回调 |
| `on_exit` | `fun(total: number, correct: number, rate: number)?` | 退出回调 |

**行为：**

1. 从单词列表中随机选取（默认 10 题）
2. 每题：1 个正确释义 + 3 个干扰项（Fisher-Yates 洗牌）
3. 按 `1`-`4` 选择答案
4. 答题后显示正确/错误，记录到 `quiz_history`
5. 按 `<Enter>` 进入下一题

**前提：** 数据库中至少需要 4 个单词。

---

## 12. 数据模型

### words 表

| 字段 | 类型 | 约束 | 说明 |
|------|------|------|------|
| `id` | INTEGER | PK, AUTOINCREMENT | 自增主键 |
| `word` | TEXT | NOT NULL, UNIQUE | 单词（全小写存储） |
| `phonetic` | TEXT | nullable | 音标，如 `/həˈloʊ/` |
| `definition` | TEXT | NOT NULL | 释义 |
| `examples` | TEXT | nullable | 例句（JSON array） |
| `tags` | TEXT | nullable | 标签（如 `cet4`） |
| `created_at` | INTEGER | NOT NULL, DEFAULT now | 创建时间（Unix timestamp） |

### reviews 表

| 字段 | 类型 | 约束 | 说明 |
|------|------|------|------|
| `id` | INTEGER | PK, AUTOINCREMENT | 自增主键 |
| `word_id` | INTEGER | FK → words(id), CASCADE | 关联单词 |
| `ease_factor` | REAL | NOT NULL, DEFAULT 2.5 | SM-2 难度因子（>= 1.3） |
| `interval` | INTEGER | NOT NULL, DEFAULT 0 | 复习间隔（天） |
| `repetitions` | INTEGER | NOT NULL, DEFAULT 0 | 连续正确次数 |
| `next_review` | INTEGER | NOT NULL | 下次复习时间（Unix timestamp） |
| `last_review` | INTEGER | nullable | 上次复习时间 |
| `status` | TEXT | NOT NULL, CHECK | 状态：new/learning/review/mastered |

**索引：** `idx_reviews_next_review`, `idx_reviews_status`

### quiz_history 表

| 字段 | 类型 | 约束 | 说明 |
|------|------|------|------|
| `id` | INTEGER | PK, AUTOINCREMENT | 自增主键 |
| `word_id` | INTEGER | FK → words(id), CASCADE | 关联单词 |
| `correct` | INTEGER | NOT NULL, CHECK(0,1) | 0=错误, 1=正确 |
| `answered_at` | INTEGER | NOT NULL, DEFAULT now | 答题时间（Unix timestamp） |

**索引：** `idx_quiz_history_word_id`, `idx_quiz_history_answered_at`

### 关系

```
words (1) ──→ (0..1) reviews      [ON DELETE CASCADE]
words (1) ──→ (0..*) quiz_history  [ON DELETE CASCADE]
```

---

*文档版本：1.0 | 基于源码 commit 8373e0b | 2026-07-24*

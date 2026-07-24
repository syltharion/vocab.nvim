# vocab.nvim 需求文档（细化版）

> Phase 1 需求分析产出 | Analyst | 2026-07-23

---

## 项目概述
一个 Neovim 插件，用于在编辑器内背单词、复习和测验。
技术栈：Lua + SQLite（luvit/luv sqlite binding）
插件管理器：lazy.nvim（用户使用 AstroNvim）

---

## 一、用户故事

### US-001: 添加单词
**As a** 英语学习者，**I want** 通过 `:VocabAdd` 命令将单词添加到生词本，**so that** 我可以在后续学习中复习这些单词。

**验收标准：**
1. Given 插件已初始化，When 用户执行 `:VocabAdd hello`，Then 单词 "hello" 被添加到 words 表，返回成功提示。
2. Given 光标下有单词 "world"，When 用户执行 `:VocabAdd`（无参数），Then 取光标下单词 "world" 并添加到数据库。
3. Given 单词 "hello" 已存在，When 用户再次执行 `:VocabAdd hello`，Then 提示"单词已存在"，不重复插入。
4. Given 单词不在内置词典中，When 用户执行 `:VocabAdd xyzabc`，Then 仍允许添加（definition 标记为"暂无释义"），提示用户可手动补充。
5. Given 数据库路径不存在，When 插件首次调用，Then 自动创建数据库文件和目录。

### US-002: 删除单词
**As a** 英语学习者，**I want** 通过 `:VocabRemove` 命令从生词本中移除单词，**so that** 我可以清理不需要的单词。

**验收标准：**
1. Given 单词 "hello" 已添加，When 用户执行 `:VocabRemove hello`，Then 从 words 表中删除该单词及其关联的 reviews 和 quiz_history 记录，返回成功提示。
2. Given 单词 "nonexistent" 不存在，When 用户执行 `:VocabRemove nonexistent`，Then 提示"单词不存在"，不执行删除。
3. Given 无参数且光标下无有效单词，When 用户执行 `:VocabRemove`，Then 提示用户指定单词。

### US-003: 查询单词
**As a** 英语学习者，**I want** 通过 `:VocabWord` 命令查看光标下单词的释义，**so that** 我可以在阅读时快速查词。

**验收标准：**
1. Given 光标下单词 "hello" 在数据库中，When 用户执行 `:VocabWord`，Then 浮窗显示该单词的音标、释义、例句。
2. Given 光标下单词不在数据库中但在内置词典中，When 用户执行 `:VocabWord`，Then 浮窗显示词典释义，并提示"该词未加入生词本"。
3. Given 光标下无有效单词（空白、标点），When 用户执行 `:VocabWord`，Then 提示"未找到有效单词"。
4. Given 浮窗已打开，When 用户按 `q` 或 `<Esc>`，Then 关闭浮窗。

### US-004: 输入查询
**As a** 英语学习者，**I want** 通过 `:VocabInput` 命令手动输入单词查询，**so that** 我可以在光标不在单词上时也能查词。

**验收标准：**
1. Given 插件已初始化，When 用户执行 `:VocabInput`，Then 弹出输入框让用户输入单词。
2. Given 用户输入 "apple"，When 确认后，Then 显示该单词的释义浮窗。
3. Given 用户输入空字符串，When 确认后，Then 提示"请输入有效单词"。
4. Given 用户取消输入（按 `<Esc>`），When 输入框关闭，Then 不执行查询，无副作用。

### US-005: 导入词书
**As a** 备考学生，**I want** 通过 `:VocabImport` 命令导入内置词书（如 CET4、CET6），**so that** 我可以快速建立词汇库。

**验收标准：**
1. Given 用户执行 `:VocabImport cet4`，When 词书文件存在，Then 所有 CET4 单词批量导入 words 表，返回导入数量。
2. Given 词书中某些单词已存在于数据库，When 导入时，Then 跳过重复单词，报告新增数量和跳过数量。
3. Given 用户指定不存在的词书名 `:VocabImport xyz`，When 词书不存在，Then 提示"词书不存在"并列出可用词书。
4. Given 用户执行 `:VocabImport`（无参数），When 不指定词书，Then 提示用户选择词书并列出可用选项。
5. Given 导入过程中数据库出错，When 事务回滚，Then 不留下半成品数据，提示导入失败。

### US-006: 浏览单词本
**As a** 英语学习者，**I want** 通过 `:VocabBook` 命令浏览所有已添加的单词，**so that** 我可以管理我的词汇库。

**验收标准：**
1. Given 数据库中有单词，When 用户执行 `:VocabBook`，Then 浮窗显示单词列表（单词、释义、添加时间、SRS 状态）。
2. Given 数据库为空，When 用户执行 `:VocabBook`，Then 显示"暂无单词，请先添加"。
3. Given 列表超过一屏，When 显示单词本，Then 支持分页或滚动浏览。
4. Given 用户在单词本中选中某单词，When 按 `<Enter>`，Then 显示该单词详情。
5. Given 单词数量较多（>100），When 显示单词本，Then 加载时间不超过 2 秒。

### US-007: 今日学习
**As a** 英语学习者，**I want** 通过 `:VocabLearn` 命令学习今日新词，**so that** 我可以按计划扩展词汇量。

**验收标准：**
1. Given 配置 `daily_new = 10`，When 用户执行 `:VocabLearn`，Then 从状态为 "new" 的单词中选取最多 10 个展示。
2. Given 今日新词已学完，When 用户再次执行 `:VocabLearn`，Then 提示"今日新词已学完"。
3. Given 新词不足 10 个（仅剩 3 个），When 执行学习，Then 展示剩余的 3 个新词。
4. Given 学习界面已打开，When 用户按 `<Enter>` 进入下一个单词，Then 切换到下一个新词。
5. Given 学习过程中用户按 `q` 退出，When 中途退出，Then 已学习的单词状态更新为 "learning"，下次不再作为新词。

### US-008: 复习（SRS 间隔重复）
**As a** 英语学习者，**I want** 通过 `:VocabReview` 命令复习到期单词，**so that** 我可以巩固记忆。

**验收标准：**
1. Given 有到期单词（next_review ≤ 当前时间），When 用户执行 `:VocabReview`，Then 展示到期单词的卡片复习界面。
2. Given 复习界面显示单词，When 用户按 `<Enter>`，Then 翻转卡片显示释义。
3. Given 用户看到释义后评分（1-5），When 评分完成，Then SM-2 算法更新 ease_factor、interval、next_review；若单词处于 "learning" 状态则转为 "review"，已在 "review" 状态则仅更新 SM-2 参数。
4. Given 无到期单词，When 用户执行 `:VocabReview`，Then 提示"暂无待复习单词"。
5. Given 所有到期单词复习完毕，When 复习结束，Then 显示本次复习统计（总数、正确率）。
6. Given 单词连续正确 3 次，When 评分后，Then 状态升级为 "mastered"。

### US-009: 测验
**As a** 英语学习者，**I want** 通过 `:VocabQuiz` 命令进行选择题测验，**so that** 我可以检验学习效果。

**验收标准：**
1. Given 数据库中有足够单词，When 用户执行 `:VocabQuiz`，Then 生成 4 选 1 选择题（1 个正确释义 + 3 个干扰项）。
2. Given 用户选择正确答案，When 点击后，Then 显示"正确"，记录 quiz_history（correct=1），切换到下一题。
3. Given 用户选择错误答案，When 点击后，Then 显示"错误"并高亮正确答案，记录 quiz_history（correct=0），切换到下一题。
4. Given 数据库单词不足 4 个，When 执行测验，Then 提示"单词数量不足，至少需要 4 个单词"。
5. Given 测验完成（默认 10 题），When 结束后，Then 显示测验结果（总题数、正确数、正确率）。
6. Given 用户按 `q` 中途退出，When 测验未完成，Then 已答题目记录保留，未答题目不记录。

### US-010: 学习统计
**As a** 英语学习者，**I want** 通过 `:VocabStats` 命令查看学习进度，**so that** 我可以了解自己的学习状况。

**验收标准：**
1. Given 数据库中有学习记录，When 用户执行 `:VocabStats`，Then 浮窗显示：总单词数、各状态数量（new/learning/review/mastered）、今日学习数、今日复习数、连续学习天数。
2. Given 数据库为空，When 执行统计，Then 显示"暂无学习数据"。
3. Given 有测验历史，When 显示统计，Then 包含平均正确率、最近一次测验成绩。

### US-011: 调试信息
**As a** 用户或开发者，**I want** 通过 `:VocabDebug` 命令查看插件运行状态，**so that** 我可以排查问题。

**验收标准：**
1. Given 插件已初始化，When 用户执行 `:VocabDebug`，Then 显示：插件版本、数据库路径、数据库文件大小、SQLite 连接状态、配置摘要、单词总数。
2. Given 数据库连接失败，When 执行调试，Then 显示错误信息和建议操作。
3. Given 未调用 setup()，When 执行调试，Then 提示"插件未初始化，请先调用 require('vocab').setup()"。

### US-012: 健康检查
**As a** 用户或开发者，**I want** 通过 `:VocabHealth` 命令检查插件依赖是否正常，**so that** 我可以确认环境配置正确。

**验收标准：**
1. Given 所有依赖正常，When 用户执行 `:VocabHealth`，Then 显示所有检查项通过：Neovim 版本、sqlite.lua 可用、数据库可读写、词典文件存在。
2. Given sqlite.lua 未安装，When 执行健康检查，Then 显示"sqlite.lua 不可用"并提示安装方法。
3. Given Neovim 版本低于 0.9，When 执行健康检查，Then 显示版本不兼容警告。
4. Given 数据库文件权限不足，When 执行健康检查，Then 显示权限错误并提示解决方案。

---

## 二、SQLite 数据库 Schema

### 表 1：words（单词表）

```sql
CREATE TABLE IF NOT EXISTS words (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  word        TEXT    NOT NULL UNIQUE,              -- 单词（唯一约束）
  phonetic    TEXT,                                  -- 音标，如 "/həˈloʊ/"
  definition  TEXT    NOT NULL,                      -- 释义（JSON 或纯文本）
  examples    TEXT,                                  -- 例句（JSON array）
  tags        TEXT,                                  -- 标签（逗号分隔，如 "cet4,custom"）
  created_at  INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))  -- 创建时间（Unix timestamp）
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_words_word ON words(word);
```

**字段说明：**
| 字段 | 类型 | 约束 | 说明 |
|------|------|------|------|
| id | INTEGER | PK, AUTOINCREMENT | 自增主键 |
| word | TEXT | NOT NULL, UNIQUE | 单词本身，全小写存储 |
| phonetic | TEXT | nullable | 音标，可为空（词典无音标时） |
| definition | TEXT | NOT NULL | 释义，支持多义项（JSON array 或 `\n` 分隔） |
| examples | TEXT | nullable | 例句，JSON array 格式 `["例句1","例句2"]` |
| tags | TEXT | nullable | 标签，逗号分隔，用于分类（如 cet4、cet6、自定义） |
| created_at | INTEGER | NOT NULL, DEFAULT now | 添加时间，Unix timestamp（秒） |

---

### 表 2：reviews（SRS 学习状态表）

```sql
CREATE TABLE IF NOT EXISTS reviews (
  id            INTEGER PRIMARY KEY AUTOINCREMENT,
  word_id       INTEGER NOT NULL REFERENCES words(id) ON DELETE CASCADE,
  ease_factor   REAL    NOT NULL DEFAULT 2.5,         -- SM-2 难度因子
  interval      INTEGER NOT NULL DEFAULT 0,            -- 间隔天数
  repetitions   INTEGER NOT NULL DEFAULT 0,            -- 连续正确次数
  next_review   INTEGER NOT NULL,                      -- 下次复习时间（Unix timestamp）
  last_review   INTEGER,                               -- 上次复习时间（Unix timestamp）
  status        TEXT    NOT NULL DEFAULT 'new'
                      CHECK(status IN ('new', 'learning', 'review', 'mastered')),
  UNIQUE(word_id)                                      -- 每个单词只有一条 SRS 记录
);

CREATE INDEX IF NOT EXISTS idx_reviews_next_review ON reviews(next_review);
CREATE INDEX IF NOT EXISTS idx_reviews_status ON reviews(status);
```

**字段说明：**
| 字段 | 类型 | 约束 | 说明 |
|------|------|------|------|
| id | INTEGER | PK, AUTOINCREMENT | 自增主键 |
| word_id | INTEGER | FK → words(id), ON DELETE CASCADE | 关联单词 |
| ease_factor | REAL | NOT NULL, DEFAULT 2.5 | SM-2 难度因子（1.3-2.5） |
| interval | INTEGER | NOT NULL, DEFAULT 0 | 复习间隔（天），0 表示新词 |
| repetitions | INTEGER | NOT NULL, DEFAULT 0 | 连续正确次数 |
| next_review | INTEGER | NOT NULL | 下次复习时间（Unix timestamp） |
| last_review | INTEGER | nullable | 上次复习时间（Unix timestamp） |
| status | TEXT | NOT NULL, CHECK | 状态：new/learning/review/mastered |

**状态流转：**
```
new → learning（首次学习）
learning → review（开始复习）
review → mastered（连续正确 ≥ 3 次）
review → learning（回答错误，重置）
mastered → review（长时间未复习后遗忘）
```

---

### 表 3：quiz_history（测验记录表）

```sql
CREATE TABLE IF NOT EXISTS quiz_history (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  word_id     INTEGER NOT NULL REFERENCES words(id) ON DELETE CASCADE,
  correct     INTEGER NOT NULL DEFAULT 0 CHECK(correct IN (0, 1)),  -- 0=错误, 1=正确
  answered_at INTEGER NOT NULL DEFAULT (strftime('%s', 'now'))       -- 答题时间（Unix timestamp）
);

CREATE INDEX IF NOT EXISTS idx_quiz_history_word_id ON quiz_history(word_id);
CREATE INDEX IF NOT EXISTS idx_quiz_history_answered_at ON quiz_history(answered_at);
```

**字段说明：**
| 字段 | 类型 | 约束 | 说明 |
|------|------|------|------|
| id | INTEGER | PK, AUTOINCREMENT | 自增主键 |
| word_id | INTEGER | FK → words(id), ON DELETE CASCADE | 关联单词 |
| correct | INTEGER | NOT NULL, CHECK(0或1) | 答题结果：0=错误, 1=正确 |
| answered_at | INTEGER | NOT NULL, DEFAULT now | 答题时间，Unix timestamp（秒） |

---

### ER 关系

```
words (1) ──→ (0..1) reviews     [ON DELETE CASCADE]
words (1) ──→ (0..*) quiz_history [ON DELETE CASCADE]
```

---

## 三、命令接口规范

### CMD-001: `:VocabAdd [word]`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabAdd` |
| 参数 | `word`（可选，字符串）— 要添加的单词；省略时取光标下单词 |
| 默认行为 | 无参数时取光标下单词 |
| 成功响应 | `"[vocab] 已添加: hello"` |
| 错误响应 | `"[vocab] 单词已存在: hello"` / `"[vocab] 未找到有效单词"` |
| 副作用 | words 表新增一条记录；reviews 表新增一条 status='new' 的记录 |

### CMD-002: `:VocabRemove [word]`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabRemove` |
| 参数 | `word`（可选，字符串）— 要删除的单词；省略时取光标下单词 |
| 默认行为 | 无参数时取光标下单词 |
| 成功响应 | `"[vocab] 已删除: hello"` |
| 错误响应 | `"[vocab] 单词不存在: hello"` / `"[vocab] 未找到有效单词"` |
| 副作用 | words 表删除记录；reviews 和 quiz_history 级联删除 |

### CMD-003: `:VocabWord`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabWord` |
| 参数 | 无（取光标下单词） |
| 成功响应 | 浮窗显示：单词、音标、释义、例句 |
| 错误响应 | `"[vocab] 未找到有效单词"` / `"[vocab] 词典中无此单词"` |
| 副作用 | 无（只读查询） |

### CMD-004: `:VocabInput`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabInput` |
| 参数 | 无（弹出输入框） |
| 成功响应 | 浮窗显示查询结果 |
| 错误响应 | `"[vocab] 请输入有效单词"` |
| 副作用 | 无（只读查询） |

### CMD-005: `:VocabImport [tag]`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabImport` |
| 参数 | `tag`（可选，字符串）— 词书标识（cet4/cet6/ky/gk）；省略时列出可选词书 |
| 默认行为 | 无参数时显示词书选择菜单 |
| 成功响应 | `"[vocab] 导入完成: 新增 1200 词，跳过 50 词（已存在）"` |
| 错误响应 | `"[vocab] 词书不存在: xyz"` / `"[vocab] 导入失败: 数据库错误"` |
| 副作用 | words 表批量新增；reviews 表批量新增 |

### CMD-006: `:VocabBook`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabBook` |
| 参数 | 无 |
| 成功响应 | 浮窗显示单词列表（可分页、可搜索） |
| 错误响应 | `"[vocab] 暂无单词，请先添加"` |
| 副作用 | 无（只读） |

### CMD-007: `:VocabLearn`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabLearn` |
| 参数 | 无（使用配置中 `daily_new` 数量） |
| 成功响应 | 学习界面：逐词展示新词（单词 → 按 Enter → 释义 → 下一个） |
| 错误响应 | `"[vocab] 今日新词已学完"` / `"[vocab] 暂无新词可学"` |
| 副作用 | 学习的单词状态从 "new" 更新为 "learning" |

### CMD-008: `:VocabReview`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabReview` |
| 参数 | 无 |
| 成功响应 | 复习界面：卡片翻转（单词 → 按 Enter → 释义 → 评分 1-5） |
| 错误响应 | `"[vocab] 暂无待复习单词"` |
| 副作用 | reviews 表更新 ease_factor、interval、next_review、status |

### CMD-009: `:VocabQuiz`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabQuiz` |
| 参数 | 无（默认 10 题，可配置） |
| 成功响应 | 测验界面：4 选 1 选择题，结束后显示成绩 |
| 错误响应 | `"[vocab] 单词数量不足，至少需要 4 个单词"` |
| 副作用 | quiz_history 表新增答题记录 |

### CMD-010: `:VocabStats`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabStats` |
| 参数 | 无 |
| 成功响应 | 浮窗显示统计面板（单词总数、各状态数、今日学习/复习数、正确率） |
| 错误响应 | `"[vocab] 暂无学习数据"` |
| 副作用 | 无（只读） |

### CMD-011: `:VocabDebug`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabDebug` |
| 参数 | 无 |
| 成功响应 | 浮窗显示：插件版本、数据库路径、数据库大小、SQLite 状态、配置摘要、单词总数 |
| 错误响应 | `"[vocab] 插件未初始化，请先调用 require('vocab').setup()"` |
| 副作用 | 无（只读） |

### CMD-012: `:VocabHealth`

| 项目 | 说明 |
|------|------|
| 命令名 | `:VocabHealth` |
| 参数 | 无 |
| 成功响应 | 浮窗显示健康检查结果（各项 ✓/✗） |
| 错误响应 | 根据检查结果显示具体错误 |
| 副作用 | 无（只读） |

---

## 四、边界条件和异常场景清单

### 4.1 数据库相关

| ID | 场景 | 预期行为 |
|----|------|---------|
| BC-001 | 首次启动，数据库文件不存在 | 自动创建目录和数据库文件，初始化 schema |
| BC-002 | 数据库文件损坏（无法打开） | 提示错误，建议删除数据库文件重建 |
| BC-003 | 数据库只读（权限不足） | 提示权限错误，给出 `chmod` 建议 |
| BC-004 | 并发写入（多个 Neovim 实例） | SQLite WAL 模式处理，写入失败时重试 |
| BC-005 | 磁盘空间不足 | 写入失败时捕获错误，提示用户 |

### 4.2 单词操作

| ID | 场景 | 预期行为 |
|----|------|---------|
| BC-006 | 添加空字符串 | 拒绝添加，提示"单词不能为空" |
| BC-007 | 添加含特殊字符的单词 | 允许（如 "don't"、"well-known"） |
| BC-008 | 添加超长单词（>100 字符） | 拒绝添加，提示"单词过长" |
| BC-009 | 删除不存在的单词 | 提示"单词不存在" |
| BC-010 | 查询不存在的单词 | 词典无结果时提示"词典中无此单词" |
| BC-011 | 批量导入中断（中途关闭 Neovim） | 事务回滚，数据一致性保证 |

### 4.3 学习/复习

| ID | 场景 | 预期行为 |
|----|------|---------|
| BC-012 | 所有单词都是 new 状态 | 正常展示新词 |
| BC-013 | 没有 new 状态的单词 | 提示"暂无新词可学" |
| BC-014 | 没有到期复习单词 | 提示"暂无待复习单词" |
| BC-015 | 评分时输入无效值 | 只接受 1-5 的整数，其他输入忽略 |
| BC-016 | 学习过程中 Neovim 崩溃 | 已学习的单词状态不丢失（SQLite 事务保证） |

### 4.4 测验

| ID | 场景 | 预期行为 |
|----|------|---------|
| BC-017 | 单词总数 < 4 | 无法生成选择题，提示"至少需要 4 个单词" |
| BC-018 | 单词总数 = 4 | 正常出题（1 正确 + 3 干扰项，无冗余） |
| BC-019 | 干扰项与正确答案相同（同义词） | 从不同释义的单词中选取干扰项 |
| BC-020 | 中途退出测验 | 已答题记录保留，未答题不记录 |

### 4.5 配置相关

| ID | 场景 | 预期行为 |
|----|------|---------|
| BC-021 | 未调用 setup() | 所有命令提示"插件未初始化" |
| BC-022 | setup() 参数类型错误 | 使用默认值，打印警告 |
| BC-023 | db_path 指向不可写目录 | 提示路径错误 |
| BC-024 | daily_new 设为 0 | 不允许学习新词，提示配置异常 |
| BC-025 | daily_new 设为负数 | 使用默认值 10，打印警告 |

### 4.6 UI 相关

| ID | 场景 | 预期行为 |
|----|------|---------|
| BC-026 | 终端窗口过小 | 浮窗自适应或提示窗口过小 |
| BC-027 | 浮窗中按 q/Esc | 关闭浮窗，回到正常模式 |
| BC-028 | 多个浮窗同时打开 | 关闭前一个浮窗再打开新的 |
| BC-029 | 单词大小写不同（Hello vs hello） | 统一转小写存储，避免重复 |
| BC-030 | 单词包含 Unicode 字符（如 é, ñ） | 正确处理，存储原始字符 |

---

## 五、配置规范

```lua
require('vocab').setup({
  -- 数据库路径
  db_path = vim.fn.stdpath('data') .. '/vocab.nvim/vocab.db',   -- string, 可选
  -- JSON 导出路径
  json_path = vim.fn.stdpath('data') .. '/vocab.nvim/vocab.json', -- string, 可选
  -- 学习配置
  learn = {
    daily_new = 10,         -- integer, ≥ 1, 每日新词数量
    review_interval = 1,    -- integer, ≥ 1, 复习间隔基数（天）
  },
  -- UI 配置
  ui = {
    width = 0.8,            -- float, 0.1-1.0, 浮窗宽度比例
    height = 0.8,           -- float, 0.1-1.0, 浮窗高度比例
  },
})
```

---

## 六、术语表

| 术语 | 说明 |
|------|------|
| SM-2 | SuperMemo 2 间隔重复算法，根据用户评分计算下次复习时间 |
| ease_factor | SM-2 难度因子，范围 1.3-2.5，越低越难 |
| interval | 两次复习之间的间隔天数 |
| SRS | Spaced Repetition System，间隔重复系统 |
| 浮窗 | Neovim floating window，浮动在编辑器上方的窗口 |
| 词书 | 预置的词汇列表文件（如 CET4、CET6） |
| 干扰项 | 测验中除正确答案外的其他选项 |

---

## 七、非功能需求

1. **性能**：单词查询响应时间 < 100ms；词书导入 1000 词 < 5s
2. **兼容性**：Neovim 0.9+，AstroNvim + lazy.nvim
3. **数据安全**：SQLite 事务保证，异常退出不丢数据
4. **可测试性**：核心逻辑可独立测试（不依赖 Neovim UI）
5. **代码规范**：Lua 代码风格统一，注释充分

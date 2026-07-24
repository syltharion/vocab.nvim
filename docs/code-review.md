# 代码审查报告 — vocab.nvim

> Phase 5 代码审查 | Reviewer-Dev | 2026-07-23

---

## 审查概要

| 项目 | 结果 |
|------|------|
| **审查结论** | **APPROVED（有条件）** |
| **测试通过率** | 209/209 (100%) ✅ |
| **Critical 问题** | 0 |
| **High 问题** | 1 |
| **Medium 问题** | 6 |
| **Low 问题** | 4 |
| **代码文件数** | 16 个 Lua 模块 |
| **总代码行数** | ~1,800 行 |

**结论说明**：代码整体质量高，架构清晰，测试覆盖充分。发现 1 个 High 问题（插件入口 `require` 路径错误，导致插件在正常使用中无法启动），需要在合并前修复。Medium/Low 问题不阻塞合并，建议后续迭代处理。

---

## 一、需求覆盖矩阵（US-001 ~ US-012）

### US-001: 添加单词 — ✅ 已实现（1 个 Medium 问题）

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | `:VocabAdd hello` 添加成功 | ✅ | `commands.VocabAdd` → `store.add()` |
| AC2 | 无参数取光标下单词 | ✅ | `word.get_cursor_word()` |
| AC3 | 重复添加提示"单词已存在" | ✅ | `store.add()` 检查重复 |
| AC4 | 不在词典中仍允许添加 | ⚠️ | 添加成功但定义固定为"暂无释义"，即使内置词典有释义也不写入数据库（**Medium-01**） |
| AC5 | 首次调用自动创建数据库 | ✅ | `db.open()` + `vim.fn.mkdir()` |

### US-002: 删除单词 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 删除单词及关联记录 | ✅ | `DELETE FROM words` + `ON DELETE CASCADE` |
| AC2 | 不存在的单词提示 | ✅ | `store.remove()` 检查存在性 |
| AC3 | 无参数且无光标单词提示 | ✅ | `commands.VocabRemove` 检查 |

### US-003: 查询单词 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 浮窗显示音标、释义、例句 | ✅ | `commands.VocabWord` 构建 lines |
| AC2 | 不在数据库但在词典中显示 | ✅ | `word.lookup()` 先查 DB 再查内置词典 |
| AC3 | 无有效单词提示 | ✅ | `get_cursor_word()` 返回 nil |
| AC4 | q/Esc 关闭浮窗 | ✅ | keymaps 绑定 |

### US-004: 输入查询 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | `:VocabInput` 弹出输入框 | ✅ | `vim.ui.input` |
| AC2 | 输入 "apple" 显示释义 | ✅ | `word.lookup()` |
| AC3 | 空字符串提示 | ✅ | 检查 `input == ""` |
| AC4 | 取消输入无副作用 | ✅ | `on_confirm(nil)` 不执行查询 |

### US-005: 导入词书 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | `:VocabImport cet4` 批量导入 | ✅ | `import.import()` → `store.batch_add()` |
| AC2 | 跳过重复单词 | ✅ | `batch_add()` 检查重复 |
| AC3 | 不存在的词书提示 | ✅ | 列出可用词书 |
| AC4 | 无参数显示词书列表 | ✅ | `import.list_books()` |
| AC5 | 事务回滚 | ✅ | `db.transaction()` |

### US-006: 浏览单词本 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 浮窗显示单词列表 | ✅ | `wordbook.open()` |
| AC2 | 空数据库提示 | ✅ | 检查 `#words == 0` |
| AC3 | 支持分页 | ✅ | `n/p` 翻页，`page_size=20` |
| AC4 | Enter 查看详情 | ✅ | `on_select` 回调 |
| AC5 | >100 单词加载 <2s | ✅ | LIMIT/OFFSET 分页查询 |

### US-007: 今日学习 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 展示最多 daily_new 个新词 | ✅ | `store.get_new(cfg.learn.daily_new)` |
| AC2 | 学完提示 | ✅ | `#new_words == 0` 时提示 |
| AC3 | 不足时展示剩余 | ✅ | `LIMIT ?` 自然处理 |
| AC4 | Enter 切换下一个 | ✅ | `next_word()` |
| AC5 | 退出时状态更新为 learning | ✅ | `store.update_status(id, "learning")` |

### US-008: 复习（SRS） — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 展示到期单词 | ✅ | `store.get_due()` |
| AC2 | Enter 翻转卡片 | ✅ | `flip()` |
| AC3 | 评分 1-5 更新 SM-2 | ✅ | `store.update_review()` → `srs.calculate()` |
| AC4 | 无到期单词提示 | ✅ | `#due_words == 0` |
| AC5 | 复习完毕显示统计 | ✅ | `correct_count / reviewed_count` |
| AC6 | 连续正确 3 次 → mastered | ✅ | `determine_status(reps >= 3)` |

### US-009: 测验 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 4 选 1 选择题 | ✅ | 1 正确 + 3 干扰项 |
| AC2 | 正确答案记录 | ✅ | `store.record_quiz(id, true)` |
| AC3 | 错误答案高亮正确 | ✅ | `→` 标记正确选项 |
| AC4 | 不足 4 个单词提示 | ✅ | `#all_words < 4` |
| AC5 | 测验完成显示成绩 | ✅ | 通知消息 |
| AC6 | 中途退出保留已答记录 | ✅ | 逐题记录到 `quiz_history` |

### US-010: 学习统计 — ⚠️ 部分实现（2 个 Medium 问题）

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 显示总单词数、各状态数 | ✅ | `store.stats()` |
| AC1 | 今日学习数 | ❌ | 未实现（**Medium-02**） |
| AC1 | 今日复习数 | ✅ | `today_reviewed` |
| AC1 | 连续学习天数 | ❌ | `streak` 始终为 0（**Medium-03**） |
| AC2 | 空数据库提示 | ✅ | dashboard 显示零值 |
| AC3 | 测验平均正确率 | ✅ | `quiz_avg` |

### US-011: 调试信息 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 显示版本、路径、大小、连接、配置、总数 | ✅ | `util.debug_info()` |
| AC2 | 数据库连接失败显示错误 | ✅ | `db_connected` 检查 |
| AC3 | 未初始化提示 | ✅ | `plugin/vocab.lua` 检查 `vocab.initialized` |

### US-012: 健康检查 — ✅ 已实现

| AC | 描述 | 状态 | 说明 |
|----|------|------|------|
| AC1 | 各项检查通过 | ✅ | `util.health_check()` |
| AC2 | sqlite.lua 不可用提示 | ✅ | `pcall(require, "lsqlite3")` |
| AC3 | Neovim 版本检查 | ✅ | `vim.version()` |
| AC4 | 数据库权限检查 | ✅ | `db.file_size()` |

---

## 二、边界条件覆盖（BC-001 ~ BC-028）

| ID | 场景 | 状态 | 说明 |
|----|------|------|------|
| BC-001 | 首次启动数据库不存在 | ✅ | `db.open()` 自动创建 + `mkdir` |
| BC-002 | 数据库文件损坏 | ✅ | `s3.open()` 返回错误 |
| BC-003 | 数据库只读 | ✅ | `exec()` 失败返回错误 |
| BC-004 | 并发写入 | ✅ | WAL 模式 `PRAGMA journal_mode=WAL` |
| BC-005 | 磁盘空间不足 | ✅ | `exec()` 返回错误 |
| BC-006 | 添加空字符串 | ✅ | `store.add()` 检查 `word == ""` |
| BC-007 | 含特殊字符的单词 | ✅ | 测试覆盖 "don't", "well-known" |
| BC-008 | 超长单词 >100 字符 | ✅ | `#word > 100` 检查 |
| BC-009 | 删除不存在的单词 | ✅ | `store.remove()` 检查 |
| BC-010 | 查询不存在的单词 | ✅ | `word.lookup()` 返回 nil |
| BC-011 | 批量导入中断 | ✅ | 事务回滚 |
| BC-012 | 所有单词都是 new | ✅ | `store.get_new()` 正常返回 |
| BC-013 | 没有 new 状态单词 | ✅ | 提示"暂无新词可学" |
| BC-014 | 没有到期复习单词 | ✅ | 提示"暂无待复习单词" |
| BC-015 | 评分无效值 | ✅ | 只绑定 1-5 键 |
| BC-016 | 学习中 Neovim 崩溃 | ✅ | SQLite 事务保证 |
| BC-017 | 单词总数 < 4 | ✅ | `#all_words < 4` 检查 |
| BC-018 | 单词总数 = 4 | ✅ | 正常出题 |
| BC-019 | 干扰项与正确答案相同 | ⚠️ | 未过滤同释义干扰项（**Medium-04**） |
| BC-020 | 中途退出测验 | ✅ | 已答题记录保留 |
| BC-021 | 未调用 setup() | ✅ | `plugin/vocab.lua` 检查 |
| BC-022 | setup() 参数类型错误 | ✅ | `conf.validate()` 校验 |
| BC-023 | db_path 不可写目录 | ✅ | `db.open()` 返回错误 |
| BC-024 | daily_new = 0 | ✅ | `validate()` 要求 `>= 1` |
| BC-025 | daily_new 为负数 | ✅ | `validate()` 要求 `>= 1` |
| BC-026 | 终端窗口过小 | ✅ | `math.max(1, ...)` 保证最小尺寸 |
| BC-027 | 浮窗中按 q/Esc | ✅ | keymaps 绑定 |
| BC-028 | 多个浮窗同时打开 | ✅ | `_current` 追踪 + `BufLeave` 自动关闭 |

---

## 三、问题清单

### High-01: 插件入口 `require("plugin.vocab")` 路径错误

| 项目 | 详情 |
|------|------|
| **级别** | High |
| **文件** | `lua/vocab/init.lua:39` |
| **描述** | `require("plugin.vocab")` 会查找 `lua/plugin/vocab.lua`，但该文件位于 `plugin/vocab.lua`（Neovim 插件脚本目录，不在 Lua 模块搜索路径中）。 |
| **影响** | 用户调用 `require('vocab').setup()` 时会报 `module 'plugin.vocab' not found` 错误，导致插件完全无法使用。 |
| **原因** | Neovim 的 `require()` 只搜索 rtp 中 `lua/` 子目录下的模块，`plugin/` 目录下的文件是自动加载脚本，不能通过 `require` 加载。 |
| **测试盲区** | 测试直接 `require("vocab.core.store")` 等子模块，绕过了 `init.lua` 的 `setup()` 入口。 |
| **建议** | 将命令注册逻辑内联到 `init.lua` 中，删除 `plugin/vocab.lua` 或将其改为被 `init.lua` 调用的函数。 |

### Medium-01: `store.add` 不使用内置词典释义

| 项目 | 详情 |
|------|------|
| **级别** | Medium |
| **文件** | `lua/vocab/core/store.lua:22-25` |
| **描述** | `store.add(word)` 不传 `opts` 时，定义固定为 `"暂无释义"`。即使内置词典有该词的释义，数据库中存储的仍是 `"暂无释义"`。 |
| **影响** | 通过 `:VocabAdd` 添加的单词在单词本中显示"暂无释义"；后续 `:VocabWord` 查询数据库时返回"暂无释义"而非词典释义。 |
| **建议** | 在 `commands.VocabAdd` 中，先查 `word.lookup(w)`，将释义作为 `opts.definition` 传入 `store.add()`。 |

### Medium-02: 缺少"今日学习数"统计

| 项目 | 详情 |
|------|------|
| **级别** | Medium |
| **文件** | `lua/vocab/core/store.lua` `stats()` 函数 |
| **描述** | US-010 AC1 要求"今日学习数、今日复习数"，但 `stats()` 只计算了 `today_reviewed`（今日复习数），未计算 `today_learned`（今日学习的新词数）。 |
| **建议** | 查询 `reviews` 表中 `status = 'learning'` 且 `last_review >= today_start` 的记录数，或追踪状态从 `new` 变为 `learning` 的时间戳。 |

### Medium-03: 连续学习天数（streak）未实现

| 项目 | 详情 |
|------|------|
| **级别** | Medium |
| **文件** | `lua/vocab/core/store.lua` `stats()` 函数 |
| **描述** | `stats.streak` 初始化为 0 但从未计算。US-010 AC1 要求显示"连续学习天数"。Dashboard 视图也未显示此字段。 |
| **建议** | 查询 `reviews.last_review` 和 `quiz_history.answered_at`，按天去重计算连续天数。 |

### Medium-04: 测验干扰项未过滤同释义单词（BC-019）

| 项目 | 详情 |
|------|------|
| **级别** | Medium |
| **文件** | `lua/vocab/frontend/views/quiz.lua:54-63` |
| **描述** | BC-019 要求"从不同释义的单词中选取干扰项"，但当前实现随机选取 3 个其他单词，不检查释义是否相同。 |
| **影响** | 测验中可能出现多个相同释义的选项，降低测验有效性。 |
| **建议** | 选取干扰项时过滤 `definition != correct_definition` 的单词。 |

### Medium-05: 视图模块使用隐式全局变量 `buf_id`/`win_id`

| 项目 | 详情 |
|------|------|
| **级别** | Medium |
| **文件** | `learn.lua:84`, `review.lua:96`, `quiz.lua:141`, `wordbook.lua:88` |
| **描述** | `buf_id, win_id = components.create_float(...)` 未使用 `local` 声明，导致这两个变量成为隐式全局变量。在 `render()` 等闭包中引用时依赖全局状态。 |
| **影响** | 污染全局命名空间；理论上如果多个视图同时打开可能互相覆盖。 |
| **建议** | 在 `M.open()` 函数顶部声明 `local buf_id, win_id`。 |

### Medium-06: `quiz.lua` 和 `wordbook.lua` 使用隐式全局变量

| 项目 | 详情 |
|------|------|
| **级别** | Medium |
| **文件** | `quiz.lua:105` (`_options`), `wordbook.lua:48` (`_words`) |
| **描述** | 模块内跨函数共享状态通过隐式全局变量实现，未使用 `local` 声明。 |
| **建议** | 在 `M.open()` 顶部声明 `local _options` 和 `local _words` 作为 upvalue。 |

### Low-01: `batch_add` 性能：每词 N*2 次查询

| 项目 | 详情 |
|------|------|
| **级别** | Low |
| **文件** | `lua/vocab/core/store.lua` `batch_add()` |
| **描述** | 每个单词先 SELECT 检查重复，再 INSERT，共 2 次查询。导入 1000 词需 2000 次查询。 |
| **建议** | 使用 `INSERT OR IGNORE` 或先批量查询已有单词再批量插入。 |

### Low-02: 标签 LIKE 查询可能误匹配

| 项目 | 详情 |
|------|------|
| **级别** | Low |
| **文件** | `lua/vocab/core/store.lua:103` |
| **描述** | `w.tags LIKE ?` 使用 `%tag%` 模式，搜索 "cet" 会匹配 "cet4" 和 "cet6"。 |
| **建议** | 使用精确匹配或 `FIND_IN_SET` 语义（如 `',' || tags || ',' LIKE '%,' || ? || ',%'`）。 |

### Low-03: 缺少 `math.randomseed` 调用

| 项目 | 详情 |
|------|------|
| **级别** | Low |
| **文件** | `lua/vocab/frontend/views/quiz.lua` |
| **描述** | `shuffle()` 使用 `math.random()` 但未调用 `math.randomseed()`。在 Lua 5.1 中可能导致每次启动后测验题目顺序相同。 |
| **建议** | 在插件初始化时调用 `math.randomseed(os.time())`。 |

### Low-04: Dashboard 未显示 `today_learned` 和 `streak`

| 项目 | 详情 |
|------|------|
| **级别** | Low |
| **文件** | `lua/vocab/frontend/views/dashboard.lua` |
| **描述** | Dashboard 只显示"今日复习"，缺少"今日学习"和"连续学习天数"的展示（依赖 Medium-02/03 的后端实现）。 |
| **建议** | 在 Medium-02/03 修复后，更新 Dashboard 视图添加对应显示。 |

---

## 四、架构一致性检查

| 检查项 | 结果 | 说明 |
|--------|------|------|
| 模块划分 | ✅ | 完全遵循 `architecture.md` 的目录结构 |
| 核心模块 API | ✅ | `conf`, `db`, `srs`, `store`, `word`, `import`, `util` 均按设计实现 |
| UI 组件接口 | ✅ | `components.create_float`, `create_input`, `close_float`, `render_lines` 均实现 |
| 视图层设计 | ✅ | `learn`, `review`, `quiz`, `wordbook`, `dashboard` 均按设计实现 |
| 数据流 | ✅ | 命令 → store → db 路径与架构文档一致 |
| 错误处理策略 | ✅ | 统一 `@return T|nil, string|nil` 格式 |
| 配置管理 | ✅ | `vim.tbl_deep_extend` 深度合并 + 类型校验 |
| SM-2 算法 | ✅ | 纯函数实现，与架构文档公式一致 |
| 外部依赖 | ✅ | `lsqlite3`（替代 `sqlite.lua`），`plenary.nvim`（测试） |

---

## 五、代码质量评估

| 维度 | 评分 | 说明 |
|------|------|------|
| 命名规范 | ⭐⭐⭐⭐ | 模块名、函数名、变量名清晰一致 |
| 注释 | ⭐⭐⭐⭐⭐ | 所有公共函数有 `@param`/`@return` 注释 |
| 代码风格 | ⭐⭐⭐⭐ | 风格统一，缩进一致 |
| 函数长度 | ⭐⭐⭐⭐ | 大部分函数 < 30 行，复杂度适中 |
| 错误处理 | ⭐⭐⭐⭐ | 统一的错误返回格式，用户友好的中文提示 |
| 安全性 | ⭐⭐⭐⭐⭐ | 全部使用参数化查询，无 SQL 注入风险 |
| 测试覆盖 | ⭐⭐⭐⭐⭐ | 209 个测试用例，覆盖所有 US 和大部分 BC |

---

## 六、最终结论

### **APPROVED（有条件）**

**合并条件**：修复 **High-01**（`require("plugin.vocab")` 路径错误）后可合并。

**建议处理**：
- Medium-01 ~ Medium-06 建议在下一个迭代中修复
- Low-01 ~ Low-04 可作为技术债务跟踪

### 修复优先级

1. **High-01** — 阻塞合并，必须修复
2. **Medium-01** — 影响用户体验，建议优先修复
3. **Medium-02/03** — 功能缺失，建议尽快修复
4. **Medium-04/05/06** — 代码质量，可后续修复
5. **Low-01 ~ Low-04** — 优化项，不紧急

---

*审查完成。Reviewer-Dev | 2026-07-23*

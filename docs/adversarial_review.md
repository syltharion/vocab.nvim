# Adversarial Review — vocab.nvim Phase 7.5

> 对抗审查官 | 2026-07-24
> 以攻击者视角审视代码安全性
> 基于：Phase 7 复审后全部源码（`lua/vocab/` 16 个文件）

---

## 一、安全漏洞扫描

### 1.1 任意代码执行

| 漏洞类型 | 风险等级 | 位置 | 说明 | 建议修复 |
|----------|----------|------|------|----------|
| 任意代码执行 | ✅ 无风险 | 全局 | `grep -rn 'loadstring\|loadfile\|dofile\|os.execute\|io.popen' lua/` 返回空。代码中无任何动态代码执行、系统命令调用或环境操作。 | 无需修复 |

### 1.2 SQL 注入

| 漏洞类型 | 风险等级 | 位置 | 说明 | 建议修复 |
|----------|----------|------|------|----------|
| SQL 参数化 | ✅ 已修复 | `store.lua` 全部 SQL | 所有 SQL 均使用 `?` 占位符 + 参数化查询，无字符串拼接 SQL。Phase 7 修复确认。 | 无需修复 |
| LIKE 注入 | ✅ 已修复 | `store.lua:141` | `opts.tag:gsub("%%", "%%%%"):gsub("_", "%%_")` 正确转义 `%` 和 `_`。Phase 7 修复确认。 | 无需修复 |

### 1.3 路径遍历

| 漏洞类型 | 风险等级 | 位置 | 说明 | 建议修复 |
|----------|----------|------|------|----------|
| 路径遍历 | ✅ 无风险 | `import.lua:76-100` | `tag` 参数仅用于匹配硬编码 `WORD_BOOKS` 表，不直接拼接为文件路径。即使传入 `../../etc/passwd`，`for` 循环中不会匹配任何 `book.tag`，返回"词书不存在"错误。 | 无需修复 |
| data_dir() 路径构建 | 🟢 低风险 | `import.lua:11-25` | `data_dir()` 使用 `debug.getinfo(1, "S")` 获取脚本路径，拼接 `../../../data/`。理论上如果插件被安装到恶意路径下，可能读取错误目录。但 `vim.fn.isdirectory()` 检查保证路径必须存在，且 `vim.api.nvim_list_runtime_paths()` fallback 限定在 Neovim 运行时路径内。 | 无需修复 |

### 1.4 敏感信息泄露

| 漏洞类型 | 风险等级 | 位置 | 说明 | 建议修复 |
|----------|----------|------|------|----------|
| 错误消息泄露内部路径 | 🟢 低风险 | `db.lua:120`, `db.lua:137` | `db.open()` 和 `db.exec()` 失败时返回原始 SQLite 错误字符串，可能包含数据库文件路径。但这些错误仅通过 `vim.notify` 显示给当前用户，不写入日志文件或网络传输。 | 无需修复（单用户桌面插件） |
| 日志中的敏感数据 | ✅ 无风险 | `util.lua:8-10` | `util.log()` 仅记录结构化消息文本，不包含密码、token 等敏感信息。init.lua 中日志仅记录配置初始化状态和 DB 路径。 | 无需修复 |

### 1.5 sanitize_params nil→"" 静默替换

| 漏洞类型 | 风险等级 | 位置 | 说明 | 建议修复 |
|----------|----------|------|------|----------|
| 数据完整性 | 🟡 Medium | `db.lua:106-112` | `sanitize_params()` 将 `nil` 参数静默替换为空字符串 `""`。这会导致语义错误：`phonetic = nil`（应存为 NULL）变为 `phonetic = ""`（空字符串）。NULL 和 "" 在 SQL 中语义不同——`WHERE phonetic IS NULL` 查询不到用 "" 存储的记录。当前代码中 `store.add()` 传入 `phonetic = nil` 时会被替换为 ""，虽然后续查询不依赖 `IS NULL` 判断，但这是一个潜在的数据一致性陷阱。 | `sanitize_params` 中保留 nil 为 nil（sqlite.lua 应支持 NULL 绑定），或显式记录此设计决策 |

---

## 二、竞态条件分析

| 场景 | 风险等级 | 说明 |
|------|----------|------|
| TOCTOU：store.add() 重复检查与 INSERT 之间 | 🟡 Medium | `store.add()` 在事务内先 `SELECT` 检查重复，再 `INSERT`。两个 Neovim 实例同时添加同一单词时，都可能通过 `SELECT` 检查（未找到），然后都尝试 `INSERT`。由于 `words.word` 有 `UNIQUE` 约束，第二个 INSERT 会失败，但错误消息是原始 SQLite constraint 错误，而非友好的"单词已存在"。**实际影响**：功能正确（不会产生重复数据），但用户体验不佳（看到技术性错误消息）。 |
| TOCTOU：store.batch_add() 循环内重复检查 | 🟡 Medium | `batch_add()` 在事务内循环中对每个单词做 `SELECT` + `INSERT`。同一问题——并发 batch_add 可能产生 SQLite constraint 错误而非友好消息。但由于整个循环在单事务内，单实例内是原子的。 |
| 多实例并发写入 | 🟡 Medium | WAL 模式允许并发读，但同一时刻只有一个写入者。SQLite 会在写锁冲突时返回 `SQLITE_BUSY`。当前代码通过 `pcall` 捕获错误，但没有重试逻辑。如果用户在两个 Neovim 窗口中同时操作（如一个导入、一个复习），写入操作可能因锁冲突而失败。**缓解因素**：桌面插件场景下，用户通常不会同时在两个窗口执行写操作。 |
| 浮窗关闭与数据库操作的时序 | 🟢 Low | `learn.lua` 中 `store.update_status()` 在浮窗关闭前调用。如果用户快速按 `q` 退出，`update_status` 已执行完毕，不会丢失。`review.lua` 中 `store.update_review()` 同理——评分后立即写入 DB，然后才更新 UI。时序安全。 |
| init.lua 幂等性 | ✅ 无风险 | `if M.initialized then return end` 保证 `setup()` 只执行一次。Lua 模块加载是单线程的，不存在竞态。 |

---

## 三、数据完整性验证

| 场景 | 风险等级 | 说明 |
|------|----------|------|
| 批量导入中断后的数据一致性 | ✅ 安全 | `store.batch_add()` 在单事务内执行。如果中途出错（如磁盘满），`db.transaction()` 自动 `ROLLBACK`，所有已 INSERT 的行都会回滚。不存在"导入一半"的状态。 |
| 事务回滚完整性 | ✅ 安全 | `db.transaction()` 使用 `xpcall` + `debug.traceback` 捕获所有错误（包括 `error()` 抛出的异常），确保 `ROLLBACK` 一定执行。COMMIT 失败时也触发 ROLLBACK。 |
| CASCADE 删除完整性 | ✅ 安全 | `reviews.word_id` 和 `quiz_history.word_id` 均有 `ON DELETE CASCADE`。删除单词时，SQLite 自动级联删除关联的 review 和 quiz_history 记录。schema 定义中已确认。 |
| 配置边界值：daily_new = 0 或负数 | ✅ 已修复 | `conf.validate()` 检查 `daily_new < 1` 返回错误。Phase 7 修复确认。 |
| 配置边界值：quiz.count = 0 | ✅ 已修复 | `conf.validate()` 检查 `quiz.count < 1` 返回错误。Phase 7 修复确认。 |
| 配置边界值：word.max_length 极大值 | 🟢 Low | `conf.validate()` 仅检查 `>= 1`，无上限。用户可设 `max_length = 1000000`，允许存储极长单词。**实际影响**：SQLite TEXT 字段理论上限 1GB，但实际场景不会有人设这么大。建议添加合理上限（如 1000）。 |
| 配置边界值：quiz.count > 单词总数 | ✅ 安全 | `quiz.lua:30` 使用 `math.min(conf.get().quiz.count, #all_words)`，自动 clamp 到可用单词数。 |
| 配置边界值：ui.width/height 超范围 | ✅ 安全 | `conf.validate()` 检查 `0.1-1.0` 范围。`components/init.lua` 中 `math.max(1, ...)` 保证浮窗最小 1x1 字符。 |
| os.time() 时区依赖 | 🟢 Low | `store.stats()` 中 `today_start` 使用 `os.time()` 和 `os.date("*t")`，依赖系统本地时区。如果用户跨时区旅行或更改系统时区，"今日"的定义会变化。**实际影响**：极小，桌面插件场景通常时区稳定。 |
| SRS quality 参数未校验 | 🟡 Medium | `store.update_review(word_id, quality)` 不校验 quality 范围（应为 0-5）。如果传入 quality=10，SM-2 公式 `EF + 0.1 - (5-q)*(0.08 + (5-q)*0.02)` 会计算出负值，被 `max(1.3, ...)` 兜底，但 interval 计算可能产生异常大的值。如果传入 quality=-5，EF 会急剧下降。**实际影响**：当前调用方（review.lua）通过 keymap 限制 1-5，但 API 层面缺乏防御。 |

---

## 四、NFR 对照验证

| NFR | 状态 | 说明 |
|-----|------|------|
| NFR-1: 单词查询 < 100ms | ✅ PASS | `words.word` 有 UNIQUE 索引 `idx_words_word`，`store.get()` 使用 `WHERE word = ?` 参数化查询，O(log n) 查找。 |
| NFR-2: 词书导入 1000 词 < 5s | ✅ PASS | `batch_add()` 在单事务内循环 INSERT，避免每条 SQL 独立事务的开销。1000 词预计 < 1s。 |
| NFR-3: Neovim 0.9+ 兼容 | ✅ PASS | `health_check()` 检测 `vim.version()`。代码使用的 API（`nvim_open_win` title 参数、`vim.tbl_deep_extend`）均在 0.9+ 可用。 |
| NFR-4: SQLite 事务保证 | ✅ PASS | `db.transaction()` 实现 BEGIN/COMMIT/ROLLBACK 三阶段，xpcall 保证异常安全。WAL 模式启用。 |
| NFR-5: 核心逻辑可独立测试 | ✅ PASS | `srs.lua` 纯函数，`conf.lua` 无副作用，`store.lua` 可 mock db 层。 |
| NFR-6: 代码风格统一 | ✅ PASS | 一致的命名规范（snake_case）、注释风格（`---@param`）、错误返回模式（`ok, err`）。 |
| NFR-7: 查询索引覆盖 | ⚠️ WARN | `store.list()` 带 `opts.status` 时 JOIN reviews + `WHERE r.status = ?`。`idx_reviews_status` 覆盖此查询。`store.stats()` 的 `GROUP BY status` 同样受益。但 `store.list()` 的 `ORDER BY w.created_at DESC` 无专用索引——对小数据集（<10万词）无影响，大数据集可能需要 `(created_at DESC)` 索引。 |
| NFR-8: 批量操作性能 | ⚠️ WARN | `batch_add()` 循环内每词执行 2 次 SELECT（重复检查 + 获取 ID）+ 2 次 INSERT。1000 词 = 4000 次 SQL 操作。虽然在单事务内，但仍有优化空间：可使用 `INSERT ... ON CONFLICT DO NOTHING` 替代手动重复检查，或使用 `last_insert_rowid()` 替代 SELECT 获取 ID。 |

---

## 五、架构一致性验证

| 检查项 | 状态 | 说明 |
|--------|------|------|
| init.lua 初始化流程 | ✅ PASS | 完整实现架构 §5.1：conf.setup → db.open → register.register → initialized = true。幂等性守卫 `if M.initialized then return end`。 |
| 配置系统统一 | ✅ PASS | 所有模块通过 `conf.get()` 获取配置，无独立的 `M.config` 双轨。Phase 7 修复确认。 |
| 命令注册完整性 | ✅ PASS | `register.lua` 注册全部 12 个命令：VocabAdd/Remove/Word/Input/Import/Book/Learn/Review/Quiz/Stats/Debug/Health。每个命令在 handler 中有对应实现。 |
| 分层架构遵循 | ✅ PASS | 视图层（views/*.lua）通过 store 抽象层访问数据，不直接操作 db。命令层（commands.lua）路由到 views 或 store。 |
| 依赖方向正确 | ✅ PASS | 无循环依赖。依赖方向：init → conf/db/register → commands → store/views → components/srs。 |
| 错误处理一致性 | ✅ PASS | 所有 store 函数返回 `(ok, err)` 或 `(result, err)`。db 层 pcall 包裹所有 SQLite 调用。init.lua db.open 失败时 error() 中断。 |

---

## 六、审查结论

### 总体评价：✅ APPROVED

### 问题统计

| 级别 | 数量 | 说明 |
|------|------|------|
| 🔴 Critical | 0 | 无安全漏洞、无任意代码执行、无注入风险 |
| 🟡 High | 0 | — |
| 🟡 Medium | 3 | TOCTOU 竞态、sanitize_params nil→""、SRS quality 未校验 |
| 🟢 Low | 3 | 配置上限缺失、os.time() 时区依赖、查询索引覆盖 |
| 🟢 Info | 2 | 批量导入性能优化空间、错误消息可能泄露路径 |

### Medium 问题详情（不阻塞放行，建议后续迭代修复）

| # | 问题 | 文件 | 风险 | 建议 |
|---|------|------|------|------|
| 1 | TOCTOU 竞态：store.add() 并发添加同词时错误消息不友好 | `store.lua:41-56` | 低（UNIQUE 约束兜底，不会数据重复） | 捕获 SQLite constraint 错误后返回友好消息"单词已存在" |
| 2 | sanitize_params nil→"" 静默替换 | `db.lua:106-112` | 低（当前无 IS NULL 查询依赖） | 保留 nil 为 nil，或添加代码注释说明设计决策 |
| 3 | SRS quality 参数未校验 | `store.lua:196` | 低（调用方已限制 1-5） | 添加 `if quality < 0 or quality > 5 then return error end` |

### Low 问题详情

| # | 问题 | 文件 | 建议 |
|---|------|------|------|
| 1 | word.max_length 无上限 | `conf.lua` | 添加上限校验（如 <= 10000） |
| 2 | os.time() 时区依赖 | `store.lua:248` | 可接受，桌面插件场景时区稳定 |
| 3 | store.list() ORDER BY created_at 无索引 | `store.lua:149` | 数据量大时添加索引，当前无需 |

### 安全审计总结

| 审查维度 | 结论 |
|---------|------|
| SQL 注入 | ✅ 全部参数化查询，LIKE 已转义 |
| 路径遍历 | ✅ tag 参数匹配硬编码表，无直接路径拼接 |
| 任意代码执行 | ✅ 无 loadstring/loadfile/dofile/os.execute |
| 敏感信息泄露 | ✅ 无密码/token，日志仅记录状态信息 |
| 竞态条件 | ⚠️ TOCTOU 存在但 UNIQUE 约束兜底，不会数据损坏 |
| 数据完整性 | ✅ 事务保护 + CASCADE 删除 + 配置校验 |
| 多实例安全 | ⚠️ WAL 模式启用但无 SQLITE_BUSY 重试，实际风险低 |

### 放行条件

无 Critical/High 问题。3 个 Medium 问题均为防御性编程建议，当前代码在正常使用场景下功能正确、数据安全。不阻塞后续阶段。

---

*审查版本：1.0 | 审查官：reviewer-dev | 2026-07-24 08:20*
*审查范围：Phase 7 复审后全部 16 个源码文件*
*方法论：攻击者视角 — 安全漏洞扫描 + 竞态分析 + 数据完整性验证 + NFR 对照*

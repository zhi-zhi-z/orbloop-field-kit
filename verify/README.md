# verify/：采集脚本的最小回归验证

`kit/collect-feedback.ps1` 对外的承诺是「包里只有结构摘要，没有对话正文、没有原始参数、没有 key、没有本机用户名」。任何一条回归，代价都是别人的现场数据被带出去，所以留一套能反复跑的最小验证：造一份假的出事现场，真跑采集脚本，再逐条断言包里该有什么、不该有什么。

`verify/` 不是分发包的一部分：它在 `kit/` 外面，打包时只打 `kit/` 里那 5 个文件，别把它放进 zip。

## 怎么跑

Windows PowerShell 5.1（系统自带那个，不用 PowerShell 7）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File verify\setup-fixture.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File verify\check.ps1
```

- 第一条造现场，打印造了哪些文件；第二条跑两次采集（默认包、deep-debug 包）并断言，末行是 `结果：28 条断言全部通过`。
- 退出码：`0` 全部通过，`1` 有断言失败或采集脚本根本没跑出包。
- 现场默认在 `%TEMP%\orbloop-field-kit-verify`，`check.ps1` 跑完会整目录删掉；要留现场排查加 `-KeepFixture`。
- 两个脚本都能用 `-Root <目录>` 换现场位置。`check.ps1` 还能用 `-Script <路径>` 指向另一份采集脚本——比如 `git show <旧提交>:kit/collect-feedback.ps1` 导出的那份，用它确认这套断言真的会红。
- 仓里不产生任何产物：造的和跑的都在临时目录，`git status` 跑完还是干净的。

## 现场是什么

假用户名固定是 `FixtureUser`：现场里每一处家目录路径都写成 `C:\Users\FixtureUser\...`，JSON 里是转义形式 `C:\\Users\\FixtureUser\\...`。于是「断言包里这个假用户名 0 命中」就等于「断言家目录前缀都被归一化成 `<home>`」，同时不把任何真实用户名、真实绝对路径带进这个公开仓库。

造的东西，对应采集脚本真正会扫的那些根：

| 现场 | 里面是什么 | 想验证 |
|---|---|---|
| `home\`（`ORBFIELD_HOME`） | `launcher-*` / `install-*` / `run-*` / `view-*` 四类启动器日志（路径都带假家目录）、`data\logs\ui-*.log` | 日志原文进包，且其中的路径被归一化 |
| `ws\`（`ORBFIELD_WORKSPACE`） | `.env`（一把假 key）、`.orbloop\sessions\<会话>\transcript.jsonl`（含对话正文、原始参数、失败输出）、`.orbloop\index\project.json`、`.orbloop\skills\ledger.yaml`、`.orbloop\config.yaml`（带假 key）、`.orbloop\workspace\ledger.html`、`.orbloop\logs\ui-*.log` | 摘要口径、凭据整份剔除、产物正文不收 |
| `userprofile\`（`USERPROFILE`） | 空目录 | 「默认 data home」这个根 |
| `ORBLOOP_DATA_HOME` | 指向 `C:\Users\FixtureUser\.orbloop`，**故意不创建** | 不存在的根也要写进 manifest，且路径归一化成 `<home>\.orbloop` |
| `out\`（`ORBFIELD_FEEDBACK_DIR`） | 采集产物 zip 与解压目录 | 产物不落在仓库里 |

`check.ps1` 会把工作目录切到现场根再调采集脚本，免得「当前目录的 `.orbloop`」把本机仓库路径写进 manifest。

## 断言什么

默认包、deep-debug 包各跑一遍，共 28 条。每条打印命中次数与命中到哪个文件；失败直接是 `[FAIL]` 加命中数，`结果：N 条通过，M 条失败`。

两种包都断言（12 条）：

| # | 断言 | 期望 |
|---|---|---|
| 1 | 假用户名 `FixtureUser` 命中 | 0 |
| 2 | JSON 转义形式 `C:\\Users\\FixtureUser` 命中 | 0 |
| 3 | 任何未归一化的家目录路径（`X:\Users\<名>`）命中 | 0 |
| 4 | `logs\launcher_*.log` 份数，且每份都含 `<home>` | 5 份，每份 ≥ 1 |
| 5 | `transcripts.json` 含 `<home>`（`errorHead` 里的路径） | ≥ 1 |
| 6 | manifest 里 `ORBLOOP_DATA_HOME` 的 `path` | 等于 `<home>\.orbloop` |
| 7 | `sk-` 开头的假 key 命中 | 0 |
| 8 | 两把 fixture 假 key 原文命中 | 0 |
| 9 | 包内 `.env` 文件 | 0 个 |
| 10 | `transcripts.json` 的 `"content"` 字段 | 0 |
| 11 | `transcripts.json` 的 `fullText` 字段 | 0 |
| 12 | `transcripts.json` 的 `"args"` 字段 | 0 |

默认包额外 1 条：

| # | 断言 | 期望 |
|---|---|---|
| 13 | 对话正文、技能正文、产物正文命中 | 0 |

deep-debug 包额外 3 条：

| # | 断言 | 期望 |
|---|---|---|
| 13 | 含假 key 的 `config.yaml` | 包内 0 个（整份剔除） |
| 14 | 干净的技能 yaml `ledger.yaml` | 1 个（只剔含 key 的那份） |
| 15 | `fullText` 命中位置 | 只出现在 `raw_*` 里 |

第 1、2、6、10–15 条就是这套验证存在的理由：它们分别对应「`manifest.json` 绕开脱敏」「JSON 转义路径漏脱敏」「`transcripts.json` 收进了正文/参数」「`.yaml` 里的 key 原样进 deep-debug 包」这几种回归。

## 这套断言真的会红

把 `-Script` 指向修复前的采集脚本（`git show d7c6eb8^:kit/collect-feedback.ps1`）跑同一套现场，13 条变红、退出码 1，命中的正是上面那几类：假用户名 8 处、`sk-` 1 处、`raw_工作区\工作区_config.yaml` 整份没剔。修复后的脚本 28 条全绿。也就是说这套验证不是「跑通就完事」，它能抓住它要抓的东西。

## 改采集脚本时要同步的地方

- 采集脚本新增/删除了字段（`transcripts.json` 的键名、`manifest.json` 的 roots 结构），这里的断言要一起改，否则会误报。
- 断言里的正则都是「包里全文匹配」，不依赖具体机器、也不依赖临时目录叫什么。
- 两个 `.ps1` 是 UTF-8 BOM + CRLF：PowerShell 5.1 读无 BOM 的脚本会按系统代码页解，中文会乱且可能解析失败。`.gitattributes` 是 `* -text`（不做换行转换），所以别用会把行尾改写的编辑器保存成混合行尾。
- 不要在 `verify/` 里写本机路径、真实用户名或任何一次性的绝对路径：现场一律由脚本按 `%TEMP%` 拼出来，假用户名一律是 `FixtureUser`。

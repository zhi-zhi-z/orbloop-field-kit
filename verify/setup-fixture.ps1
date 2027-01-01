# 造一份「出过事的现场」：假 home、假 data home、假工作区、一条假 key。
# 全部落在临时目录里，可以整目录删掉；仓库里不留任何产物。
# 假用户名固定用 FixtureUser：check.ps1 断言包里这个名字 0 命中，
# 所以现场里每一处家目录路径都写成 C:\Users\FixtureUser\...，不出现本机真实路径。
param(
  [string]$Root = ''
)

$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Join-Path ([System.IO.Path]::GetTempPath()) 'orbloop-field-kit-verify' }
$Root = [System.IO.Path]::GetFullPath($Root)

$fakeUser = 'FixtureUser'
$fakeHome = 'C:\Users\' + $fakeUser
# JSON 里的家目录是转义过的（C:\\Users\\FixtureUser），单独算一份
$fakeHomeJson = $fakeHome.Replace('\', '\\')

if (Test-Path -LiteralPath $Root) { Remove-Item -LiteralPath $Root -Recurse -Force }
$homeDir = Join-Path $Root 'home'
$ws = Join-Path $Root 'ws'
$up = Join-Path $Root 'userprofile'
$out = Join-Path $Root 'out'
$orb = Join-Path $ws '.orbloop'
$sess = Join-Path $orb 'sessions\20270101-120000-abcd'

$dirs = @(
  $homeDir, $ws, $up, $out,
  (Join-Path $homeDir 'data\logs'),
  $sess,
  (Join-Path $orb 'index'),
  (Join-Path $orb 'skills'),
  (Join-Path $orb 'workspace'),
  (Join-Path $orb 'logs'),
  (Join-Path $orb 'projects')
)
foreach ($d in $dirs) { New-Item -ItemType Directory -Force -Path $d | Out-Null }

$utf8 = New-Object System.Text.UTF8Encoding($false)
function W([string]$p, [string]$t) { [System.IO.File]::WriteAllText($p, $t, $utf8) }

# 1) 启动器运行环境：launcher / install / run / view 四类日志，路径都带假家目录
W (Join-Path $homeDir 'launcher-20270101-120000.log') @"
12:00:00 启动器开始 $fakeHome\AppData\Local\OrbloopTrial
12:00:01 node: $fakeHome\AppData\Local\OrbloopTrial\node\node.exe v24.14.0
12:00:02 工作区 $fakeHome\OrbloopTrial
12:00:03 === 结束 · 退出码 3 ===
"@
W (Join-Path $homeDir 'install-20270101-120000.log') "install 日志：$fakeHome\AppData\Local\OrbloopTrial\prefix`n"
W (Join-Path $homeDir 'run-20270101-120000.log') "子进程输出`nfake-orbloop stderr: 出错 $fakeHome\OrbloopTrial\.env`n"
W (Join-Path $homeDir 'view-20270101-120000.log') "打开 $fakeHome\OrbloopTrial\orbloop-guide.txt`n"
W (Join-Path $homeDir 'data\logs\ui-20270101-120000-abcd.log') "界面日志：打开设置页 $fakeHome\OrbloopTrial`n"

# 2) 工作区 .env：永远不该进包
W (Join-Path $ws '.env') "DEEPSEEK_API_KEY=sk-fixture-envonly-0000000000`n"

# 3) transcript.jsonl：有正文、原始参数、失败输出（errorHead 来源）
$jsonl = @'
{"type":"USER_INPUT","timestamp":1767200000000,"payload":{"text":"用户的原话"}}
{"type":"TOOL_CALL","timestamp":1767200001000,"payload":{"name":"read_file","args":{"path":"%%HOME%%\\project\\src\\a.ts","cmd":"rm -rf /"}}}
{"type":"TOOL_RESULT","timestamp":1767200002000,"payload":{"name":"read_file","success":false,"output":"错误：ENOENT %%HOME%%\\project\\src\\a.ts\n第二行不该进包\n第三行也不该"}}
{"type":"TOOL_RESULT","timestamp":1767200003000,"payload":{"name":"write_file","success":true,"output":"ok"}}
{"type":"LLM_RESPONSE_COMPLETE","timestamp":1767200004000,"payload":{"fullText":"模型的完整回答不该进包","finishReason":"stop","usage":{"total_tokens":123}}}
'@
$jsonlText = $jsonl.Replace('%%HOME%%', $fakeHomeJson).TrimEnd()
W (Join-Path $sess 'transcript.jsonl') ($jsonlText + "`n")

# 4) project.json：项目元数据（默认只留摘要）
$project = @'
{
  "projectRoot": "%%HOME%%\\project",
  "fileCount": 3,
  "totalLines": 120,
  "languages": { "ts": 3 },
  "files": [
    { "path": "%%HOME%%\\project\\src\\a.ts", "symbols": [ { "name": "a" }, { "name": "b" } ] }
  ],
  "dependencies": { "node": "1.0.0" },
  "entryPoints": [ "src/a.ts" ],
  "gitBranch": "feature/客户名",
  "gitRecentCommits": [ { "hash": "abc1234", "message": "客户名相关改动" } ],
  "scannedAt": "2027-01-01T12:00:00Z"
}
'@
W (Join-Path $orb 'index\project.json') $project.Replace('%%HOME%%', $fakeHomeJson)

# 5) 技能 YAML：默认只留摘要；标题故意超过 48 字，用来覆盖截断特征
W (Join-Path $orb 'skills\ledger.yaml') @'
id: ledger
name: "记一笔"
trigger: "当用户说要记账"
description: "用户的技能正文描述"
steps:
  - id: s1
    name: "读取账本（这一步的标题故意写得非常非常长以便超过四十八个字符的限制从而触发截断判断）"
    tools: ["read_file"]
    promptTemplate: |
      用户的技能正文
      第二行正文
'@

# 6) 只有 deep-debug 才会收的 Others：raw 配置里带一把假 key，必须整份剔除
W (Join-Path $orb 'config.yaml') "provider: deepseek`napiKey: sk-fixture-yamlonly-0000000000`nworkspace: $fakeHome\project`n"

# 7) 工作区产物：正文不该进包
W (Join-Path $orb 'workspace\ledger.html') '<html><body>记账网页正文-不该进包</body></html>'

# 8) 工作区的界面日志：默认不收，deep-debug 才收
W (Join-Path $orb 'logs\ui-20270101-120000-abcd.log') "界面：用户的原话 $fakeHome\project`n"

Write-Output "现场已就绪：$Root"
Get-ChildItem -LiteralPath $Root -Recurse -File | ForEach-Object { "   " + $_.FullName.Substring($Root.Length).TrimStart('\') }

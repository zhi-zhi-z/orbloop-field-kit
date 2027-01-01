# 回归验证：拿 setup-fixture.ps1 造好的假现场，跑 kit/collect-feedback.ps1 两种模式，
# 逐条断言包里该有/不该有什么。只读 kit/ 里的脚本；产物全在临时目录，跑完自动清掉。
# 退出码：0 = 全部断言通过；1 = 有断言失败，或采集脚本本身没跑出包。
param(
  [string]$Root = '',
  [string]$Script = '',
  [switch]$KeepFixture
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  $OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }

if (-not $Root) { $Root = Join-Path ([System.IO.Path]::GetTempPath()) 'orbloop-field-kit-verify' }
$Root = [System.IO.Path]::GetFullPath($Root)
if (-not $Script) { $Script = Join-Path (Split-Path $PSScriptRoot -Parent) 'kit\collect-feedback.ps1' }
$Script = (Resolve-Path -LiteralPath $Script).Path

$fakeUser = 'FixtureUser'
$fakeDataHome = 'C:\Users\' + $fakeUser + '\.orbloop'
$homeDir = Join-Path $Root 'home'
$ws = Join-Path $Root 'ws'
$up = Join-Path $Root 'userprofile'
$out = Join-Path $Root 'out'

if (-not (Test-Path -LiteralPath $homeDir)) {
  Write-Output "现场不存在：$Root"
  Write-Output '先跑 verify\setup-fixture.ps1 造现场，再跑本脚本。'
  exit 1
}

$script:Log = New-Object System.Collections.ArrayList
$script:Pass = 0
$script:Fail = 0
function Say([string]$t) { [void]$script:Log.Add($t) }
function Report([string]$name, [bool]$ok, [string]$detail) {
  if ($ok) { $script:Pass++ } else { $script:Fail++ }
  $tag = if ($ok) { 'PASS' } else { 'FAIL' }
  Say ("  [{0}] {1}：{2}" -f $tag, $name, $detail)
}

# --- 跑一次采集，把 zip 解开读成文本 ----------------------------------------------
function Invoke-Collect([string]$Mode) {
  Get-ChildItem -LiteralPath $out -File -ErrorAction SilentlyContinue | Remove-Item -Force
  Get-ChildItem -LiteralPath $homeDir -Directory -Filter 'feedback-*' -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force

  $env:ORBFIELD_HOME = $homeDir
  $env:ORBFIELD_WORKSPACE = $ws
  $env:ORBFIELD_FEEDBACK_DIR = $out
  $env:USERPROFILE = $up
  # 假用户名下的 data home，故意不存在：manifest 里这条根也要被归一化成 <home>\.orbloop
  $env:ORBLOOP_DATA_HOME = $fakeDataHome

  $argv = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Script, '-Pack')
  if ($Mode -eq 'deep') { $argv += '-DeepDebug' }
  $childLog = @()
  Push-Location -LiteralPath $Root
  try { $childLog = @(& powershell.exe @argv 2>&1 | ForEach-Object { $_.ToString() }) }
  finally { Pop-Location }
  $code = $LASTEXITCODE

  $zip = Get-ChildItem -LiteralPath $out -Filter '*.zip' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime | Select-Object -Last 1
  if ($code -ne 0 -or -not $zip) {
    Report ("{0} · 采集脚本跑出包" -f (Get-ModeName $Mode)) $false ("退出码 {0}，zip {1}" -f $code, $(if ($zip) { $zip.Name } else { '没产出' }))
    foreach ($t in @($childLog | Select-Object -Last 15)) { Say ("         | " + $t) }
    return $null
  }

  $dst = Join-Path $out ('unzip-' + $Mode)
  if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Recurse -Force }
  Expand-Archive -LiteralPath $zip.FullName -DestinationPath $dst -Force

  $texts = @{}
  $files = @(Get-ChildItem -LiteralPath $dst -Recurse -File)
  foreach ($f in $files) {
    $rel = $f.FullName.Substring($dst.Length).TrimStart('\')
    $texts[$rel] = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
  }
  Say ("== {0}（{1}，{2} 个文件，{3} 字节）" -f (Get-ModeName $Mode), $zip.Name, $files.Count, $zip.Length)
  return [pscustomobject]@{
    Name = (Get-ModeName $Mode)
    Mode = $Mode
    Dir  = $dst
    Texts = $texts
    Files = $files
  }
}

function Get-ModeName([string]$Mode) {
  if ($Mode -eq 'deep') { return 'deep-debug 包' }
  return '默认包'
}

# --- 断言工具 -------------------------------------------------------------------
function Get-Hits($pkg, [string]$pattern, [string]$only = '') {
  $sum = 0
  $where = New-Object System.Collections.ArrayList
  foreach ($rel in @($pkg.Texts.Keys | Sort-Object)) {
    if ($only -and -not ($rel -like $only)) { continue }
    $n = ([regex]::Matches($pkg.Texts[$rel], $pattern)).Count
    if ($n -gt 0) { $sum += $n; [void]$where.Add(("{0}={1}" -f $rel, $n)) }
  }
  return [pscustomobject]@{ Hits = $sum; Where = @($where) }
}

function Assert-Zero($pkg, [string]$label, [string]$pattern, [string]$only = '') {
  $r = Get-Hits $pkg $pattern $only
  $scope = if ($only) { "（只看 $only）" } else { '' }
  if ($r.Hits -eq 0) {
    Report ("{0} · {1}" -f $pkg.Name, $label) $true ("命中 0 处{0}" -f $scope)
  } else {
    Report ("{0} · {1}" -f $pkg.Name, $label) $false ("命中 {0} 处{1} → {2}" -f $r.Hits, $scope, ($r.Where -join '、'))
  }
}

function Assert-Min($pkg, [string]$label, [string]$pattern, [string]$only, [int]$min) {
  $r = Get-Hits $pkg $pattern $only
  $detail = if ($r.Hits -ge $min) { ("命中 {0} 处（至少 {1}）：{2}" -f $r.Hits, $min, ($r.Where -join '、')) } else { ("只命中 {0} 处，至少要 {1} 处（只看 {2}）" -f $r.Hits, $min, $only) }
  Report ("{0} · {1}" -f $pkg.Name, $label) ($r.Hits -ge $min) $detail
}

function Assert-EachMin($pkg, [string]$label, [string]$pattern, [string]$only, [int]$min, [int]$count) {
  $rel = @($pkg.Texts.Keys | Where-Object { $_ -like $only } | Sort-Object)
  $parts = New-Object System.Collections.ArrayList
  $bad = New-Object System.Collections.ArrayList
  foreach ($k in $rel) {
    $n = ([regex]::Matches($pkg.Texts[$k], $pattern)).Count
    [void]$parts.Add(("{0}={1}" -f (Split-Path $k -Leaf), $n))
    if ($n -lt $min) { [void]$bad.Add((Split-Path $k -Leaf)) }
  }
  $ok = ($bad.Count -eq 0 -and $rel.Count -eq $count)
  if ($rel.Count -ne $count) {
    $detail = ("文件 {0} 份，应为 {1} 份：{2}" -f $rel.Count, $count, ($parts -join '、'))
  } elseif ($bad.Count -gt 0) {
    $detail = ("有 {0} 份不到 {1} 处：{2}；全量 {3}" -f $bad.Count, $min, ($bad -join '、'), ($parts -join '、'))
  } else {
    $detail = ("{0} 份都 >= {1}：{2}" -f $rel.Count, $min, ($parts -join '、'))
  }
  Report ("{0} · {1}" -f $pkg.Name, $label) $ok $detail
}

function Assert-NoFile($pkg, [string]$label, [string]$like) {
  $hit = @($pkg.Texts.Keys | Where-Object { $_ -like $like } | Sort-Object)
  if ($hit.Count -eq 0) {
    Report ("{0} · {1}" -f $pkg.Name, $label) $true '包内 0 个'
  } else {
    Report ("{0} · {1}" -f $pkg.Name, $label) $false ("包内有 {0} 个：{1}" -f $hit.Count, ($hit -join '、'))
  }
}

function Assert-FileCount($pkg, [string]$label, [string]$like, [int]$count) {
  $hit = @($pkg.Texts.Keys | Where-Object { $_ -like $like } | Sort-Object)
  Report ("{0} · {1}" -f $pkg.Name, $label) ($hit.Count -eq $count) ("{0} 个文件，应为 {1}：{2}" -f $hit.Count, $count, ($hit -join '、'))
}

# --- 一个包要过哪些断言 ----------------------------------------------------------
function Test-Package($pkg, [bool]$isDeep) {
  # 一、家目录归一化
  Assert-Zero $pkg '假用户名 FixtureUser 命中' '(?i)FixtureUser'
  Assert-Zero $pkg 'JSON 转义形式 C:\\Users\\FixtureUser 命中' '(?i)C:\\\\Users\\\\FixtureUser'
  Assert-Zero $pkg '任何未归一化的家目录路径命中' '(?i)[A-Za-z]:[\\/]{1,2}Users[\\/]{1,2}[A-Za-z0-9._-]+'
  Assert-EachMin $pkg 'logs\ 下 launcher_*.log 每份都含 <home>' '<home>' 'logs\launcher_*.log' 1 5
  Assert-Min $pkg 'transcripts.json 含 <home>（errorHead 里的路径已归一化）' '<home>' 'transcripts.json' 1

  $mfPath = Join-Path $pkg.Dir 'manifest.json'
  $want = '<home>' + '\.orbloop'
  $got = '(manifest.json 读不出来)'
  $ok = $false
  try {
    $mf = Get-Content -LiteralPath $mfPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $node = @($mf.roots | Where-Object { $_.label -eq 'ORBLOOP_DATA_HOME' })
    if ($node.Count -eq 1) { $got = [string]$node[0].path; $ok = ($got -eq $want) }
  } catch { $got = '(manifest.json 解析失败)' }
  Report ("{0} · manifest 里 ORBLOOP_DATA_HOME 的 path 归一化成 {1}" -f $pkg.Name, $want) $ok ("实际 {0}" -f $got)

  # 二、假 key 与 .env
  Assert-Zero $pkg 'sk- 开头的假 key 命中' 'sk-'
  Assert-Zero $pkg '两把 fixture 假 key 原文命中' 'sk-fixture-(envonly|yamlonly)-0000000000'
  Assert-NoFile $pkg '.env 不进包' '*.env'

  # 三、transcripts.json 仍是结构摘要（两种模式都一样）
  Assert-Zero $pkg 'transcripts.json 的 "content" 字段' '"content"\s*:' 'transcripts.json'
  Assert-Zero $pkg 'transcripts.json 的 fullText 字段' 'fullText' 'transcripts.json'
  Assert-Zero $pkg 'transcripts.json 的 "args" 字段' '"args"\s*:' 'transcripts.json'

  if ($isDeep) {
    # 四、deep-debug：含假 key 的 yaml 整份剔除，干净的技能 yaml 仍在
    Assert-NoFile $pkg '含假 key 的 config.yaml 整份剔除' '*config.yaml'
    Assert-FileCount $pkg '干净的技能 yaml 仍在' '*ledger.yaml' 1
    $ft = Get-Hits $pkg 'fullText'
    $outside = @($ft.Where | Where-Object { $_ -notlike 'raw_*' })
    $detail = if ($ft.Hits -eq 0) { '全包 0 处（raw_* 也没收到原文）' } else { ("{0} 处，全在 raw_*：{1}" -f $ft.Hits, ($ft.Where -join '、')) }
    Report ("{0} · 对话正文原文只在 raw_* 里" -f $pkg.Name) ($outside.Count -eq 0) $detail
  } else {
    # 四、默认包：对话正文、技能正文、产物正文一律不进包
    Assert-Zero $pkg '对话正文 / 技能正文 / 产物正文命中' '用户的原话|模型的完整回答不该进包|用户的技能正文描述|记账网页正文-不该进包|第二行不该进包'
  }
}

# --- 主流程 ---------------------------------------------------------------------
Say ("现场：{0}" -f $Root)
Say ("采集脚本：{0}" -f $Script)
$default = Invoke-Collect 'default'
if ($default) { Test-Package $default $false }
$deep = Invoke-Collect 'deep'
if ($deep) { Test-Package $deep $true }

Say ''
if ($script:Fail -eq 0) {
  Say ("结果：{0} 条断言全部通过（默认包 {1} 个文件，deep-debug 包 {2} 个文件）" -f $script:Pass, $(if ($default) { $default.Files.Count } else { 0 }), $(if ($deep) { $deep.Files.Count } else { 0 }))
} else {
  Say ("结果：{0} 条通过，{1} 条失败" -f $script:Pass, $script:Fail)
}

if ($KeepFixture) {
  Say ("现场保留在：{0}（排查完自己删）" -f $Root)
} else {
  Remove-Item -LiteralPath $Root -Recurse -Force -ErrorAction SilentlyContinue
  Say '现场已清掉（临时目录，仓库里不留产物）'
}

Write-Output ($script:Log -join "`n")
if ($script:Fail -eq 0) { exit 0 } else { exit 1 }

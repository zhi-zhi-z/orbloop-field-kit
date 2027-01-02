# orbloop 现场采集脚本（Windows PowerShell 5.1+；由「反馈打包.bat」调起）
# 默认只收「结构摘要」：#89 D5 定稿 —— manifest / transcript 摘要 / project 摘要 / recipe 摘要。
# 不收 message content、不收原始工具参数、不收 projectRoot、文件路径、分支与提交原文；
# .env、key、token 永不收。原始正文只在显式选 deep-debug 时收，且必须先本地预览。
param(
  [switch]$DeepDebug,
  [switch]$Preview,
  [switch]$Pack
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  $OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }
try { $Host.UI.RawUI.WindowTitle = 'orbloop 反馈采集' } catch { }

function Write-Step([string]$text) { Write-Host ""; Write-Host ">> $text" -ForegroundColor Cyan }
function Write-Ok([string]$text) { Write-Host "   [OK] $text" -ForegroundColor Green }
function Write-Note([string]$text) { Write-Host "   $text" -ForegroundColor Gray }
function Write-Bad([string]$text) { Write-Host "   [!!] $text" -ForegroundColor Red }

$script:PackRule = 'd5-1'
$script:PackRule = 'd5-1'
# 安装位置与启动器同源：启动器首装时写一行到记录里，这里只读，不问、不建目录。
# 采集脚本自己不能决定安装位置，否则它会采到一个用户没在用的目录，包看起来是空的。
$script:RootRecord = Join-Path $env:APPDATA 'orbloop-field-kit\root.txt'

function Read-RootRecord {
  try {
    if (Test-Path -LiteralPath $script:RootRecord) {
      $line = Get-Content -LiteralPath $script:RootRecord -TotalCount 1 -ErrorAction Stop
      if ($line) { $p = $line.Trim(); if ($p) { return $p } }
    }
  } catch { }
  return ''
}

function Select-RootCandidate {
  $sys = ([System.IO.Path]::GetPathRoot($env:SystemDrive)).TrimEnd('\')
  $best = $null
  try {
    foreach ($d in [System.IO.DriveInfo]::GetDrives()) {
      if ($d.DriveType -ne [System.IO.DriveType]::Fixed) { continue }
      if (-not $d.IsReady) { continue }
      if ($d.Name.TrimEnd('\') -eq $sys) { continue }
      if ($d.AvailableFreeSpace -lt 2GB) { continue }
      if (-not $best -or $d.AvailableFreeSpace -gt $best.AvailableFreeSpace) { $best = $d }
    }
  } catch { }
  if ($best) { return (Join-Path $best.Name 'OrbloopField') }
  return (Join-Path $env:LOCALAPPDATA 'OrbloopField')
}

if ($env:ORBFIELD_HOME -or $env:ORBFIELD_WORKSPACE) {
  $script:Root = $null
} else {
  $script:Root = Read-RootRecord
  if (-not $script:Root) { $script:Root = Select-RootCandidate }
}
$script:Base = if ($env:ORBFIELD_HOME) { $env:ORBFIELD_HOME } elseif ($script:Root) { Join-Path $script:Root 'program' } else { Join-Path $env:LOCALAPPDATA 'OrbloopTrial' }
$script:Workspace = if ($env:ORBFIELD_WORKSPACE) { $env:ORBFIELD_WORKSPACE } elseif ($script:Root) { Join-Path $script:Root 'workspace' } else { Join-Path $env:USERPROFILE 'OrbloopTrial' }
$script:OutDir = if ($env:ORBFIELD_FEEDBACK_DIR) { $env:ORBFIELD_FEEDBACK_DIR } else { [Environment]::GetFolderPath('Desktop') }
$script:MaxFileBytes = 300 * 1024
$script:MaxFileLines = 200
# 一个 transcript 最多看多少条事件：只影响摘要的粒度，不影响收哪种字段。
$script:MaxEvents = 1000
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$script:StagingDir = $null
$script:SeenFiles = @{}

# 显式 -DeepDebug 但没说要打包、也没说预览时，按预览走：原文不能一次手滑就寄出去。
if ($DeepDebug -and (-not $Preview) -and (-not $Pack)) { $Preview = $true }

# --- 脱敏兜底 ------------------------------------------------------------------
# 1) 家目录前缀归一化：日志里的绝对路径不把对方用户名带出去。
$script:HomePrefixPatterns = @(
  '\\\\\?\\[A-Za-z]:[\\/][Uu]sers[\\/][^\\/\s]+'
  '[A-Za-z]:[\\/][Uu]sers[\\/][^\\/\s]+'
  '/mnt/[A-Za-z]/[Uu]sers/[^/\s]+'
  '/[A-Za-z]/[Uu]sers/[^/\s]+'
  # JSON 里的路径是转义过的（C:\\Users\\name）：不单列这一条，摘要 JSON 与 raw_*.json 就会漏。
  '[A-Za-z]:[\\/]{2}[Uu]sers[\\/]{2}[^\\/\s]+'
  '%USERPROFILE%'
  '~(?=[\\/\s]|$)'
)
# 2) 疑似凭据：命中任何一个就把整个文件排除出包（先排除，宁可不给，也不漏）。
$script:CredentialPatterns = @(
  @{ Pattern = 'sk-[A-Za-z0-9_-]{16,}'; IgnoreCase = $false }
  @{ Pattern = 'ghp_[A-Za-z0-9]{10,}'; IgnoreCase = $false }
  @{ Pattern = 'github_pat_[A-Za-z0-9_]{10,}'; IgnoreCase = $false }
  @{ Pattern = 'xox[bap]-[A-Za-z0-9-]{10,}'; IgnoreCase = $false }
  @{ Pattern = 'AKIA[0-9A-Z]{16}'; IgnoreCase = $false }
  @{ Pattern = 'Authorization:[ \t]*[^ \t\r\n]'; IgnoreCase = $true }
  @{ Pattern = 'Bearer[ \t]+[A-Za-z0-9._~+/-]{20,}'; IgnoreCase = $true }
)

function Read-TextWithEncoding([string]$path) {
  $bytes = [System.IO.File]::ReadAllBytes($path)
  if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
    return @{ Text = [System.Text.Encoding]::UTF8.GetString($bytes, 3, $bytes.Length - 3); Encoding = (New-Object System.Text.UTF8Encoding($true)) }
  }
  if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
    return @{ Text = [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2); Encoding = [System.Text.Encoding]::Unicode }
  }
  return @{ Text = [System.Text.Encoding]::UTF8.GetString($bytes); Encoding = (New-Object System.Text.UTF8Encoding($false)) }
}

function Test-CredentialHit([string]$text) {
  foreach ($p in $script:CredentialPatterns) {
    $opt = if ($p.IgnoreCase) { [System.Text.RegularExpressions.RegexOptions]::IgnoreCase } else { [System.Text.RegularExpressions.RegexOptions]::None }
    if ([System.Text.RegularExpressions.Regex]::IsMatch($text, $p.Pattern, $opt)) { return $true }
  }
  return $false
}

function ConvertTo-HomePath([string]$text) {
  foreach ($p in $script:HomePrefixPatterns) {
    $text = [System.Text.RegularExpressions.Regex]::Replace($text, $p, '<home>', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
  }
  return $text
}

function Invoke-SanitizeStaged([string]$dir) {
  $excluded = @()
  $textExtensions = @('.log', '.jsonl', '.txt', '.json', '.yaml', '.yml', '.env', '.toml', '.ini')
  $files = Get-ChildItem -LiteralPath $dir -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $textExtensions -contains $_.Extension -or $_.Name -like '.env*' }
  foreach ($f in $files) {
    try {
      $read = Read-TextWithEncoding $f.FullName
      $text = ConvertTo-HomePath $read.Text
      if (Test-CredentialHit $text) {
        Remove-Item -LiteralPath $f.FullName -Force
        $excluded += $f.Name
        continue
      }
      if ($text -ne $read.Text) { [System.IO.File]::WriteAllText($f.FullName, $text, $read.Encoding) }
    } catch { }
  }
  return $excluded
}

function Add-LogFile([string]$src, [string]$dstName, [string]$tmpDir) {
  $dst = Join-Path $tmpDir $dstName
  try {
    if ((Get-Item -LiteralPath $src).Length -gt $script:MaxFileBytes) {
      Get-Content -LiteralPath $src -Tail $script:MaxFileLines -ErrorAction Stop |
        Set-Content -LiteralPath $dst -Encoding UTF8
      Add-Content -LiteralPath $dst -Encoding UTF8 -Value "`n[只保留了最后 $script:MaxFileLines 行，原文件大于 300 KB]"
    } else {
      Copy-Item -LiteralPath $src -Destination $dst -Force
    }
    return $true
  } catch {
    return $false
  }
}

function Get-NodeVersion([string]$base) {
  $exe = Join-Path $base 'node\node.exe'
  if (Test-Path $exe) { try { return ((& $exe -v 2>$null | Out-String).Trim()) } catch { } }
  $sys = Get-Command node.exe -ErrorAction SilentlyContinue
  if ($sys) { try { return "$((& $sys.Path -v 2>$null | Out-String).Trim())（系统 Node）" } catch { } }
  return '未找到'
}

function Get-OrbloopVersion([string]$base) {
  $pkg = Join-Path $base 'prefix\node_modules\orbloop\package.json'
  if (Test-Path $pkg) { try { return (Get-Content -Path $pkg -Raw -Encoding UTF8 | ConvertFrom-Json).version } catch { } }
  return '未找到（可能尚未安装成功）'
}

function Get-KeyState([string]$envFile) {
  if (-not (Test-Path $envFile)) { return '工作区没有 .env（可能还没填过 key）' }
  try {
    foreach ($line in (Get-Content -Path $envFile -Encoding UTF8 -ErrorAction Stop)) {
      if ($line -match '^\s*DEEPSEEK_API_KEY\s*=\s*(.+?)\s*$') {
        if ($Matches[1].Trim()) { return '已设置 DEEPSEEK_API_KEY（值未收集）' }
        return 'DEEPSEEK_API_KEY 这一行是空的'
      }
    }
  } catch { return '读取 .env 失败' }
  return '.env 里没有 DEEPSEEK_API_KEY 这一行'
}

# --- 采集根 --------------------------------------------------------------------
# 补三处（#82）：默认 data home、ORBLOOP_DATA_HOME、各工作区下的 .orbloop。
function Get-Roots {
  $list = New-Object System.Collections.ArrayList
  $seen = @{}
  function Add-Root([string]$label, [string]$path, [string]$kind) {
    if (-not $path) { return }
    $norm = $path.TrimEnd('\', '/')
    if (-not $norm) { return }
    $key = $norm.ToLower()
    if ($seen.ContainsKey($key)) { return }
    $seen[$key] = $true
    [void]$list.Add([pscustomobject]@{ Label = $label; Path = $norm; Kind = $kind })
  }
  Add-Root '启动器运行环境' $script:Base 'launcher'
  Add-Root '工作区' $script:Workspace 'workspace'
  if ($env:ORBLOOP_DATA_HOME) { Add-Root 'ORBLOOP_DATA_HOME' $env:ORBLOOP_DATA_HOME 'data' }
  Add-Root '默认 data home' (Join-Path $env:USERPROFILE '.orbloop') 'data'
  Add-Root '运行环境的 data' (Join-Path $script:Base 'data') 'data'
  Add-Root '工作区的 .orbloop' (Join-Path $script:Workspace '.orbloop') 'data'
  try { Add-Root '当前目录的 .orbloop' (Join-Path (Get-Location).Path '.orbloop') 'data' } catch { }
  return $list
}

function Get-RootArtifacts([string]$root) {
  $found = [pscustomobject]@{
    Total = 0; Transcripts = @(); Projects = @(); Recipes = @(); Logs = @(); Others = @(); EnvSkipped = 0; Duplicates = 0
  }
  if (-not (Test-Path -LiteralPath $root)) { return $found }
  $files = Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue
  foreach ($f in $files) {
    # 自己的暂存目录、以及历史 feedback-* 预览目录都不收：否则会把上一次的包再包一遍。
    if ($script:StagingDir -and $f.FullName.StartsWith($script:StagingDir, [StringComparison]::OrdinalIgnoreCase)) { continue }
    if ($f.FullName -match '\\feedback-\d{8}-\d{6}\\') { continue }
    # 几个根会互相包含（工作区里就有 .orbloop），同一个文件只收一次。
    $key = $f.FullName.ToLower()
    if ($script:SeenFiles.ContainsKey($key)) { $found.Duplicates++; continue }
    $script:SeenFiles[$key] = $true
    $found.Total++
    if ($f.Name -eq '.env' -or $f.Name -like '.env.*') { $found.EnvSkipped++; continue }
    $rel = $f.FullName.Substring($root.Length).TrimStart('\')
    if ($f.Name -eq 'transcript.jsonl') { $found.Transcripts += $f; continue }
    if ($f.Name -eq 'project.json' -and $rel -match 'index') { $found.Projects += $f; continue }
    if ($f.Extension -eq '.yaml' -and $rel -match 'skills') { $found.Recipes += $f; continue }
    if ($f.Extension -eq '.log') { $found.Logs += $f; continue }
    $found.Others += $f
  }
  return $found
}

# --- 三类摘要（默认收的就是这些）---------------------------------------------
function Get-TranscriptSummary([string]$path) {
  $lines = @(Get-Content -LiteralPath $path -Encoding UTF8 -ErrorAction SilentlyContinue)
  $total = $lines.Count
  $kept = $lines
  $truncated = $false
  if ($total -gt $script:MaxEvents) {
    $kept = $lines[($total - $script:MaxEvents)..($total - 1)]
    $truncated = $true
  }
  $byType = [ordered]@{}
  $events = New-Object System.Collections.ArrayList
  $tokens = 0
  $toolErrors = 0
  $toolOk = 0
  foreach ($ln in $kept) {
    if (-not $ln -or -not $ln.Trim()) { continue }
    $o = $null
    try { $o = $ln | ConvertFrom-Json } catch { continue }
    $type = [string]$o.type
    if (-not $byType.Contains($type)) { $byType[$type] = 0 }
    $byType[$type]++
    $ev = [ordered]@{ type = $type }
    if ($null -ne $o.timestamp) { $ev.t = [math]::Round([double]$o.timestamp) }
    $p = $o.payload
    switch ($type) {
      'TOOL_CALL' {
        $ev.tool = [string]$p.name
        # 参数只留长度：原始参数里有命令、代码片段、URL、路径。
        try { $ev.argsChars = ([string]($p.args | ConvertTo-Json -Compress -Depth 6)).Length } catch { $ev.argsChars = 0 }
      }
      'TOOL_RESULT' {
        $ev.tool = [string]$p.name
        $ev.ok = [bool]$p.success
        try { $ev.outputChars = ([string]$p.output).Length } catch { $ev.outputChars = 0 }
        if ($ev.ok) { $toolOk++ } else {
          $toolErrors++
          # 只留失败那条的首行、截到 160 字：这是 #79/#80 要的证据，不带整段输出。
          try {
            $text = [string]$p.output
            $first = ($text -split "\r?\n" | Where-Object { $_.Trim() } | Select-Object -First 1)
            if ($first) { $ev.errorHead = $first.Trim().Substring(0, [Math]::Min(160, $first.Trim().Length)) }
          } catch { }
        }
      }
      'LLM_RESPONSE_COMPLETE' {
        try { $ev.textChars = ([string]$p.fullText).Length } catch { $ev.textChars = 0 }
        $ev.finishReason = [string]$p.finishReason
        try {
          if ($null -ne $p.usage.total_tokens) { $ev.tokens = [int]$p.usage.total_tokens; $tokens += [int]$p.usage.total_tokens }
        } catch { }
      }
      'USER_INPUT' {
        # 只留长度，不留原话。
        try { $ev.textChars = ([string]$p.text).Length } catch { $ev.textChars = 0 }
      }
      'TURN_LIMIT_EXCEEDED' {
        foreach ($k in @('reason', 'steps', 'llmCalls', 'toolCalls', 'elapsedMs', 'tokens', 'costUsd', 'phase')) {
          try { if ($null -ne $p.$k) { $ev[$k] = $p.$k } } catch { }
        }
      }
      default { }
    }
    [void]$events.Add($ev)
  }
  return [ordered]@{
    transcript = (Split-Path $path -Leaf)
    folder = (Split-Path (Split-Path $path -Parent) -Leaf)
    eventsTotal = $total
    eventsKept = $events.Count
    eventsTruncated = $truncated
    byType = $byType
    toolResultsOk = $toolOk
    toolResultsFailed = $toolErrors
    tokensTotal = $tokens
    events = $events
  }
}

function Get-ProjectSummary([string]$path) {
  $j = $null
  try { $j = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json } catch { return $null }
  $langs = [ordered]@{}
  $symbols = 0
  $filesWithSymbols = 0
  try {
    foreach ($k in $j.languages.PSObject.Properties) { $langs[[string]$k.Name] = [int]$k.Value }
  } catch { }
  try {
    foreach ($f in @($j.files)) {
      $n = 0
      try { $n = @($f.symbols).Count } catch { $n = 0 }
      $symbols += $n
      if ($n -gt 0) { $filesWithSymbols++ }
    }
  } catch { }
  $depCount = 0
  try { $depCount = @($j.dependencies.PSObject.Properties).Count } catch { }
  $entryCount = 0
  try { $entryCount = @($j.entryPoints).Count } catch { }
  $commitCount = 0
  try { $commitCount = @($j.gitRecentCommits).Count } catch { }
  # 有意不收：projectRoot、files[].path、dependents 的键（都是路径）、gitBranch、gitRecentCommits 原文。
  return [ordered]@{
    fileCount = [int]$j.fileCount
    totalLines = [int]$j.totalLines
    languages = $langs
    symbolCount = $symbols
    filesWithSymbols = $filesWithSymbols
    dependencyCount = $depCount
    entryPointCount = $entryCount
    hasGit = [bool]($j.gitBranch -or $commitCount -gt 0)
    gitCommitCount = $commitCount
    scanned = if ($null -ne $j.scannedAt) { 'yes' } else { 'no' }
  }
}

function Get-RecipeSummary([string]$path) {
  $text = ''
  try { $text = Get-Content -LiteralPath $path -Raw -Encoding UTF8 } catch { return $null }
  $slug = ''
  if ($text -match '(?m)^id:\s*(.+?)\s*$') { $slug = $Matches[1] }
  $nameLen = 0
  if ($text -match '(?m)^name:\s*"?(.*?)"?\s*$') { $nameLen = $Matches[1].Length }
  $triggerLen = 0
  if ($text -match '(?m)^trigger:\s*"?(.*?)"?\s*$') { $triggerLen = $Matches[1].Length }
  $descLen = 0
  if ($text -match '(?m)^description:\s*"?(.*?)"?\s*$') { $descLen = $Matches[1].Length }

  $lines = $text -split "\r?\n"
  $steps = New-Object System.Collections.ArrayList
  $cur = $null
  foreach ($line in $lines) {
    if ($line -match '^\s*-\s+id:\s*(\S+)') {
      if ($cur) { [void]$steps.Add($cur) }
      $cur = [ordered]@{ id = $Matches[1]; titleLength = 0; bodyLength = 0; bodyEmpty = $true; tools = @(); degradedUseTools = $false; bodyHasBracketImbalance = $false }
      continue
    }
    if (-not $cur) { continue }
    if ($line -match '^\s+name:\s*"?(.*?)"?\s*$') {
      $title = $Matches[1]
      $cur.titleLength = $title.Length
      $cur.titleTruncated48 = ($title.Length -ge 48)
      $cur.titleBracketImbalance = ([regex]::Matches($title, '（').Count -ne [regex]::Matches($title, '）').Count) -or ([regex]::Matches($title, '\(').Count -ne [regex]::Matches($title, '\)').Count)
      continue
    }
    if ($line -match '^\s+tools:\s*\[(.*)\]\s*$') {
      $cur.tools = @([regex]::Matches($Matches[1], '"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
      continue
    }
    if ($line -match '^\s+promptTemplate:') {
      $cur.bodyLength = 0
      $cur.bodyEmpty = $true
      continue
    }
    if ($line -match '^\s{4,}\S') {
      $body = $line.Trim()
      $cur.bodyLength = $cur.bodyLength + $body.Length
      if ($body) { $cur.bodyEmpty = $false }
      if ($body -match '^\(use tools:') { $cur.degradedUseTools = $true }
      if (([regex]::Matches($body, '（').Count -ne [regex]::Matches($body, '）').Count) -or ([regex]::Matches($body, '\(').Count -ne [regex]::Matches($body, '\)').Count)) { $cur.bodyHasBracketImbalance = $true }
    }
  }
  if ($cur) { [void]$steps.Add($cur) }

  $orchestration = @('orbloop:rm', 'rm', 'orbloop:finish:task', 'finish:task', 'orbloop:finish', 'finish')
  $onlyOrch = $false
  if ($steps.Count -gt 0) {
    $allTools = @()
    foreach ($s in $steps) { $allTools += $s.tools }
    if ($allTools.Count -gt 0) {
      $onlyOrch = $true
      foreach ($t in $allTools) { if ($orchestration -notcontains $t) { $onlyOrch = $false } }
    }
  }
  # 有意不收：promptTemplate / description 正文、name 原文（只要长度与截断特征，够定位 #83）。
  return [ordered]@{
    slug = $slug
    nameLength = $nameLen
    triggerLength = $triggerLen
    descriptionLength = $descLen
    stepCount = $steps.Count
    steps = $steps
    allToolsOrchestrationOnly = $onlyOrch
  }
}

function Write-Json([string]$path, $obj) {
  $json = $obj | ConvertTo-Json -Depth 12
  [System.IO.File]::WriteAllText($path, $json + "`n", $script:Utf8NoBom)
}

function Main {
  $roots = Get-Roots
  $anyRoot = $false
  foreach ($r in $roots) { if (Test-Path -LiteralPath $r.Path) { $anyRoot = $true; break } }
  if (-not $anyRoot) {
    Write-Step "第 1 步 / 2：看看有没有可打包的东西"
    Write-Bad "这台电脑上还没有跑过 Start-Orbloop，也没有找到任何 data home。"
    Write-Note "直接把出错的那个黑色窗口整张截图发回去，说明白你点了什么、看到什么。"
    Write-Note "没有日志可打包，所以不用发这个包。"
    $script:ExitCode = 1
    return
  }

  Write-Step "第 1 步 / 2：收集结构摘要"
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $tmpDir = Join-Path $script:Base "feedback-$stamp"
  $script:StagingDir = [IO.Path]::GetFullPath($tmpDir)
  if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null

  $manifestRoots = New-Object System.Collections.ArrayList
  $transcripts = New-Object System.Collections.ArrayList
  $projects = New-Object System.Collections.ArrayList
  $recipes = New-Object System.Collections.ArrayList
  $packedLogs = New-Object System.Collections.ArrayList
  $deepFiles = New-Object System.Collections.ArrayList

  foreach ($r in $roots) {
    $exists = Test-Path -LiteralPath $r.Path
    $art = Get-RootArtifacts $r.Path
    $entry = [ordered]@{
      label = $r.Label
      kind = $r.Kind
      # roots[].path 是整条绝对路径：写进 manifest 之前先归一化，别等脱敏（脱敏跑在 manifest 之前）。
      path = (ConvertTo-HomePath $r.Path)
      exists = $exists
      filesSeen = $art.Total
      transcripts = @($art.Transcripts).Count
      projects = @($art.Projects).Count
      recipes = @($art.Recipes).Count
      logs = @($art.Logs).Count
      otherFiles = @($art.Others).Count
      envFilesSkipped = $art.EnvSkipped
      duplicatesSkipped = $art.Duplicates
      packed = 0
    }

    foreach ($f in $art.Transcripts) {
      $s = Get-TranscriptSummary $f.FullName
      if ($s) { [void]$transcripts.Add($s); $entry.packed++ }
    }
    foreach ($f in $art.Projects) {
      $s = Get-ProjectSummary $f.FullName
      if ($s) { [void]$projects.Add($s); $entry.packed++ }
    }
    foreach ($f in $art.Recipes) {
      $s = Get-RecipeSummary $f.FullName
      if ($s) { [void]$recipes.Add($s); $entry.packed++ }
    }

    $logDir = Join-Path $tmpDir 'logs'
    New-Item -ItemType Directory -Force -Path $logDir | Out-Null
    foreach ($f in $art.Logs) {
      # 启动器日志（每次双击都在写）是诊断主线，默认收；data home 里的界面日志可能夹对话原文，默认不收。
      if ($r.Kind -eq 'launcher') {
        $name = 'launcher_' + $f.Name
        if (Add-LogFile $f.FullName $name $logDir) { [void]$packedLogs.Add($name); $entry.packed++ }
      } elseif ($DeepDebug) {
        $name = ($r.Label + '_' + $f.Name) -replace '[\\/:*?"<>|\s]', '_'
        if (Add-LogFile $f.FullName $name $logDir) { [void]$packedLogs.Add($name); $entry.packed++ }
      }
    }

    if ($DeepDebug) {
      $rawDir = Join-Path $tmpDir ('raw_' + ($r.Label -replace '[\\/:*?"<>|\s]', '_'))
      foreach ($f in @($art.Transcripts) + @($art.Projects) + @($art.Recipes) + @($art.Others)) {
        $name = ($r.Label + '_' + $f.Name) -replace '[\\/:*?"<>|\s]', '_'
        $rawDir | Out-Null
        New-Item -ItemType Directory -Force -Path $rawDir | Out-Null
        if (Add-LogFile $f.FullName $name $rawDir) { [void]$deepFiles.Add($name) }
      }
    }

    [void]$manifestRoots.Add($entry)
  }

  Write-Json (Join-Path $tmpDir 'transcripts.json') @($transcripts)
  Write-Json (Join-Path $tmpDir 'projects.json') @($projects)
  Write-Json (Join-Path $tmpDir 'recipes.json') @($recipes)

  $info = @()
  $info += "收集时间：$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
  $info += "打包规则：$script:PackRule（默认只收结构摘要；deep-debug：$(if ($DeepDebug) { '已选' } else { '未选' })）"
  $info += "操作系统：$([Environment]::OSVersion.VersionString)"
  $info += "PowerShell：$($PSVersionTable.PSVersion.ToString())"
  $info += "运行环境目录：$($script:Base)（存在：$(Test-Path $script:Base)）"
  $info += "工作区：$($script:Workspace)（存在：$(Test-Path $script:Workspace)）"
  $info += "Node：$(Get-NodeVersion $script:Base)"
  $info += "orbloop 版本：$(Get-OrbloopVersion $script:Base)"
  $info += "key 状态：$(Get-KeyState (Join-Path $script:Workspace '.env'))"
  $info += ""
  $info += "这个包里有什么："
  $info += "- transcripts.json：每个会话的事件类型、工具名、成功/失败、耗时、token 数；不含对话正文、不含原始工具参数。工具调用失败时会额外留一个 errorHead（来源是那条 TOOL_RESULT 的输出首行，截断到 160 字），这是定位问题要的证据。"
  $info += "- projects.json：文件数、总行数、语言分布、符号数、依赖数、入口数、是否有 git；不含 projectRoot、文件路径、分支与提交原文。"
  $info += "- recipes.json：每个技能的 slug、名字/标题长度、步数、每步正文长度与是否为空、是否命中 48 字截断、括号是否平衡、工具名；不含技能正文。"
  $info += "- logs/：启动器自己的安装日志与运行日志（install-*.log / launcher-*.log / run-*.log / view-*.log，每类按运行时间各一份）。这几份是日志原文（没有做结构摘要），大文件只保留最后 200 行。"
  $info += "- manifest.json：实际扫了哪些根、每个根多少文件、哪些根不存在、哪些字段被省略；roots[].path 里的家目录前缀已归一化成 <home>。"
  $info += "- .env、key、token 永不收；发现疑似凭据的文本文件会被整份剔除，并在下面说明。"
  if ($DeepDebug) {
    $info += "- 本次选了 deep-debug：raw_* 目录里是原始会话与元数据（含你自己的内容），发之前先自己看一遍。"
  }
  $info += ""
  $info += "注意：发之前先自己看一眼，不想给的内容先删掉。"

  $excluded = Invoke-SanitizeStaged $tmpDir
  foreach ($n in $excluded) {
    $info += "说明：文件 $n 里有像是密码/密钥的内容，为了安全没有放进这个包；其它内容都正常打包了，你不需要做任何事。"
  }
  if ($excluded.Count -gt 0) {
    $which = if ($excluded.Count -eq 1) { '有一个文件' } else { "有 $($excluded.Count) 个文件" }
    Write-Note ($which + '里含有像是密码/密钥的内容，为安全起见没有放进反馈包（其它内容都已正常打包，你不需要做任何事）')
  }

  $infoText = ConvertTo-HomePath (($info -join "`n") + "`n")
  [System.IO.File]::WriteAllText((Join-Path $tmpDir '信息.txt'), $infoText, $script:Utf8NoBom)

  $manifest = [ordered]@{
    packRule = $script:PackRule
    generatedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    deepDebug = [bool]$DeepDebug
    roots = @($manifestRoots)
    fieldsOmittedByDefault = @(
      'transcript: message content（只留长度）',
      'transcript: 原始工具参数（只留长度）',
      'transcript: TOOL_RESULT 的完整输出（只留长度；失败时另留 errorHead = 输出首行，截断到 160 字）',
      'project: projectRoot、files[].path、dependents 键',
      'project: gitBranch、gitRecentCommits 原文（只留条数）',
      'recipe: promptTemplate 与 description 正文（只留长度）',
      'workspace: 产物正文（只统计数量）',
      'manifest: roots[].path 的家目录前缀（归一化成 <home>）',
      '.env 与密钥字段：永不收'
    )
    files = @(
      @{ name = '信息.txt'; bytes = (Get-Item -LiteralPath (Join-Path $tmpDir '信息.txt')).Length }
      @{ name = 'manifest.json'; bytes = 0 }
      @{ name = 'transcripts.json'; bytes = (Get-Item -LiteralPath (Join-Path $tmpDir 'transcripts.json')).Length }
      @{ name = 'projects.json'; bytes = (Get-Item -LiteralPath (Join-Path $tmpDir 'projects.json')).Length }
      @{ name = 'recipes.json'; bytes = (Get-Item -LiteralPath (Join-Path $tmpDir 'recipes.json')).Length }
    )
    launcherLogs = @($packedLogs)
    deepDebugFiles = @($deepFiles)
  }
  $manifestPath = Join-Path $tmpDir 'manifest.json'
  Write-Json $manifestPath $manifest
  # manifest 自己的大小写在里面（生成后回填）
  $m = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
  $m.files[1].bytes = (Get-Item -LiteralPath $manifestPath).Length
  Write-Json $manifestPath $m

  # --- 结束时的可见性：收了哪些根、多少文件、哪些根不存在 ---
  Write-Step "采集结果（哪些根、多少文件、哪些不存在）"
  $missing = @()
  foreach ($e in $manifestRoots) {
    if (-not $e.exists) { $missing += $e.label }
  }
  foreach ($e in $manifestRoots) {
    if ($e.exists) {
      $dupNote = if ($e.duplicatesSkipped -gt 0) { "，跳过 " + $e.duplicatesSkipped + " 个已被别的根收过的文件" } else { "" }
      $line = "   " + $e.label + "：" + $e.path + "（扫到 " + $e.filesSeen + " 个文件" + $dupNote + "，收进包 " + $e.packed + " 个摘要）"
      Write-Note $line
    } else {
      Write-Note ("   " + $e.label + "：" + $e.path + "（不存在，跳过）")
    }
  }
  if ($missing.Count -gt 0) {
    Write-Note ("没找到的根：" + ($missing -join '、') + "（如果你确定用过，说明数据不在默认位置）")
  }

  if ($Preview) {
    Write-Step "第 2 步 / 2：本地预览（不生成 zip）"
    Write-Note "看完如果没问题，再双击一次“反馈打包”按你要的方式打包。"
    Write-Note "预览目录：$tmpDir"
    Write-Host ""
    Write-Host "要让别人看的内容清单：" -ForegroundColor Cyan
    Get-ChildItem -LiteralPath $tmpDir -Recurse -File | ForEach-Object {
      $rel = $_.FullName.Substring($tmpDir.Length).TrimStart('\')
      Write-Host ("   {0}  ({1} 字节)" -f $rel, $_.Length)
    }
    Write-Host ""
    Write-Host "信息.txt 的正文：" -ForegroundColor Cyan
    Get-Content -LiteralPath (Join-Path $tmpDir '信息.txt') -Encoding UTF8 | ForEach-Object { Write-Host "   $_" }
    if ($DeepDebug) {
      Write-Host ""
      Write-Host "deep-debug 里的原始文件（前 200 字，自己扫一眼）：" -ForegroundColor Yellow
      Get-ChildItem -LiteralPath $tmpDir -Recurse -File -Filter '*.jsonl' | Select-Object -First 3 | ForEach-Object {
        Write-Host ("--- " + $_.Name) -ForegroundColor Yellow
        $head = (Get-Content -LiteralPath $_.FullName -Encoding UTF8 | Select-Object -First 1)
        if ($head) { Write-Host ("    " + $head.Substring(0, [Math]::Min(200, $head.Length))) }
      }
    }
    $script:ExitCode = 0
    return
  }

  Write-Step "第 2 步 / 2：打包"
  if (-not (Test-Path $script:OutDir)) { New-Item -ItemType Directory -Force -Path $script:OutDir | Out-Null }
  $zip = Join-Path $script:OutDir "orbloop反馈-$stamp.zip"
  if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
  Compress-Archive -Path (Join-Path $tmpDir '*') -DestinationPath $zip -Force
  Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue

  $size = (Get-Item -LiteralPath $zip).Length
  if (-not $env:ORBFIELD_FEEDBACK_DIR) {
    Write-Note '这个 zip 就在你电脑的桌面上（桌面挪到别的盘也一样是桌面）；桌面上找不到，就照下面这行的完整路径去翻：'
  }
  Write-Ok "打包完成：$zip（$size 字节）"
  Write-Host ""
  Write-Host "============================================================" -ForegroundColor Cyan
  Write-Host " 把这个 zip 贴到本仓库的 Issues（或维护者给的长期反馈渠道），附上三句说明："
  Write-Host "   1. 你点了什么（哪个 .bat）"
  Write-Host "   2. 你看到什么（红字原话或截图；闪退来不及截的不用补，launcher-*.log 和 run-*.log 已经收进包里了）"
  Write-Host "   3. 你本来想让它干什么"
  Write-Host " 包的主体是结构摘要（事件类型、工具名、长度、token 数）；另有按设计保留的两类原文：失败工具输出的首行（截断到 160 字）和启动器日志全文。没有对话正文，也没有 key。"
  Write-Host "============================================================" -ForegroundColor Cyan
  $script:ExitCode = 0
}

$script:ExitCode = 0
try {
  Main
  exit $script:ExitCode
} catch {
  Write-Host ""
  Write-Bad "收集失败：$($_.Exception.Message)"
  Write-Note "也可以把整个黑色窗口截图发回去；运行记录在：$($script:Base) 里的 launcher-*.log"
  exit 1
}

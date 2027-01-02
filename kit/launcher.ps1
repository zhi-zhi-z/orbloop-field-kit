# orbloop 启动器（Windows PowerShell 5.1+；由 Start-Orbloop.bat 调起）
# 一条路：准备 Node、装 orbloop、要一把 key，然后启动 orbloop 本体。
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  $OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }
try { $Host.UI.RawUI.WindowTitle = 'orbloop 启动器' } catch { }

function Write-LogLine([string]$text) {
  try { Add-Content -LiteralPath $script:LauncherLog -Value ((Get-Date -Format 'HH:mm:ss') + '  ' + $text) -Encoding UTF8 -ErrorAction Stop } catch { }
}
function Write-Step([string]$text) { Write-Host ""; Write-Host ">> $text" -ForegroundColor Cyan; Write-LogLine ">> $text" }
function Write-Ok([string]$text) { Write-Host "   [OK] $text" -ForegroundColor Green; Write-LogLine "[OK] $text" }
function Write-Note([string]$text) { Write-Host "   $text" -ForegroundColor Gray; Write-LogLine $text }
function Write-Bad([string]$text) { Write-Host "   [!!] $text" -ForegroundColor Red; Write-LogLine "[!!] $text" }
# PowerShell 5.1 会把原生命令写进 stderr 的内容当成错误记录；脚本开头是 Stop，
# 于是程序哪怕退出码是 0、只是打了行警告，也会抛异常把流程打断。下面三个壳负责兜住这一层。
function Get-NativeText {
  param([scriptblock]$Command)
  $old = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try { return (& $Command 2>&1 | Out-String).Trim() } finally { $ErrorActionPreference = $old }
}
function Invoke-NativeLog {
  param([scriptblock]$Command, [string]$LogPath)
  $old = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try { & $Command *> $LogPath; return $LASTEXITCODE } finally { $ErrorActionPreference = $old }
}
function Invoke-NativeTee {
  param([scriptblock]$Command)
  $old = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    # 子进程的 stdout 与 stderr 都过一遍 Tee-Object：屏幕上照旧看得见，同时落进 run-<时间>.log，
    # 这样「窗口一闪就没了」也还能拿到 orbloop 自己的最后几句话。
    # 代价：子进程的 stdout 变成管道，orbloop 会按「非 TTY」降级（不画原地进度条、颜色简化）；
    # stdin 仍然是控制台，所以 y / a / A / n 那种单键确认照常可用。
    # 2>&1 之后 stderr 行会变成 ErrorRecord，直接 Out-Host 会把 PowerShell 的错误框也印进日志；先转成纯文本再 tee。
    & $Command 2>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { $_.ToString() } else { $_ } } | Tee-Object -FilePath $script:RunLog -Append | Out-Host
    return $LASTEXITCODE
  } finally { $ErrorActionPreference = $old }
}

# 安装位置：一次选定，记在一份一行文本里，之后每次读同一处。
# 便携 Node 与 npm 前缀各上百 MB，运行数据与生成的文件还会继续长；默认落系统盘等于把系统盘当仓库用。
# 记录里只有安装根；程序与运行数据、工作区仍是根下两个子目录，删的时候能分开处理。
$script:RootRecord = Join-Path $env:APPDATA 'orbloop-field-kit\root.txt'

function Select-RootCandidate {
  # 系统盘以外、可以写的本地固定磁盘里，挑剩余空间最大的那块。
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

function Test-UsableRoot([string]$root) {
  try {
    if (-not $root) { return $false }
    if ($root -match '^[A-Za-z]:\\?$') { return $false }
    New-Item -ItemType Directory -Force -Path $root | Out-Null
    $probe = Join-Path $root ('.probe-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    [System.IO.File]::WriteAllText($probe, 'ok')
    Remove-Item -LiteralPath $probe -Force
    return $true
  } catch { return $false }
}

function Read-RootRecord {
  try {
    if (Test-Path -LiteralPath $script:RootRecord) {
      $line = Get-Content -LiteralPath $script:RootRecord -TotalCount 1 -ErrorAction Stop
      if ($line) { $p = $line.Trim(); if ($p) { return $p } }
    }
  } catch { }
  return ''
}

function Save-RootRecord([string]$root) {
  try {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $script:RootRecord) | Out-Null
    [System.IO.File]::WriteAllText($script:RootRecord, $root + "`r`n", (New-Object System.Text.UTF8Encoding($false)))
  } catch { }
}

function Resolve-Root {
  $saved = Read-RootRecord
  if ($saved -and (Test-Path -LiteralPath $saved)) { return $saved }
  $candidate = Select-RootCandidate
  # 只问一次，不是每次双击都问：交互环境里给一次改的机会，直接回车就用候选位置。
  $interactive = $false
  try { $interactive = -not [Console]::IsInputRedirected } catch { $interactive = $false }
  if ($interactive -and (-not $env:ORBFIELD_NO_PROMPT)) {
    Write-Host ""
    Write-Host ">> 放在哪个位置" -ForegroundColor Cyan
    Write-LogLine ">> 询问安装位置，候选 $candidate"
    Write-Note "我默认放在系统盘以外的盘，只在这台电脑上选这一次。"
    Write-Note "直接回车就是：$candidate"
    Write-Note "想换，输入一个路径再回车（例如 D:\Orbloop）。"
    Write-Host "   位置：" -NoNewline
    $typed = ''
    try { $typed = [Console]::ReadLine() } catch { $typed = '' }
    if ($typed -and $typed.Trim()) {
      $t = $typed.Trim().Trim('"')
      if (Test-UsableRoot $t) { $candidate = $t }
      else { Write-Bad "这个位置写不进去（$t），这次先用候选位置。" }
    }
  }
  if (-not (Test-UsableRoot $candidate)) {
    $candidate = Join-Path $env:LOCALAPPDATA 'OrbloopField'
    Test-UsableRoot $candidate | Out-Null
  }
  Save-RootRecord $candidate
  return $candidate
}

if ($env:ORBFIELD_HOME -or $env:ORBFIELD_WORKSPACE) {
  # 显式指定路径（回归脚本与手工排障用）：不进询问、不写记录。
  $script:Root = $null
} else {
  $script:Root = Resolve-Root
}
$script:Base = if ($env:ORBFIELD_HOME) { $env:ORBFIELD_HOME } elseif ($script:Root) { Join-Path $script:Root 'program' } else { Join-Path $env:LOCALAPPDATA 'OrbloopField\program' }
$script:Workspace = if ($env:ORBFIELD_WORKSPACE) { $env:ORBFIELD_WORKSPACE } elseif ($script:Root) { Join-Path $script:Root 'workspace' } else { Join-Path $env:USERPROFILE 'OrbloopTrial' }
$script:NodeDir = Join-Path $script:Base 'node'
$script:Prefix = Join-Path $script:Base 'prefix'
$script:DataHome = Join-Path $script:Base 'data'
# 日志一律按运行时间命名：每次双击各一份，互相不覆盖，事后能对上具体是哪一次。
$script:Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$script:InstallLog = Join-Path $script:Base "install-$($script:Stamp).log"
$script:LauncherLog = Join-Path $script:Base "launcher-$($script:Stamp).log"
$script:ViewLog = Join-Path $script:Base "view-$($script:Stamp).log"
# 子进程（orbloop 本体）的输出单独一份：窗口被关掉也留得下最后几行。
$script:RunLog = Join-Path $script:Base "run-$($script:Stamp).log"
# Node 版本故意写死，保证这台电脑每次装出来是同一个版本；发新版安装包时同步改这一行。
$script:NodeVersion = 'v24.14.0'
try { New-Item -ItemType Directory -Force -Path $script:Base | Out-Null } catch { }
# 按运行时间命名之后没有单文件轮转了，靠这里封顶：每类日志只留最近 20 份。
foreach ($pattern in @('launcher-*.log', 'install-*.log', 'run-*.log', 'view-*.log')) {
  try {
    Get-ChildItem -LiteralPath $script:Base -Filter $pattern -File -ErrorAction SilentlyContinue |
      Sort-Object LastWriteTime -Descending | Select-Object -Skip 20 |
      Remove-Item -Force -ErrorAction SilentlyContinue
  } catch { }
}
Write-LogLine ("=== 开始 " + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + " ===")

function Get-NodeMajor([string]$exe) {
  try {
    $v = Get-NativeText { & $exe -v }
    if ($v -match '^v(\d+)\.') { return [int]$Matches[1] }
  } catch { }
  return 0
}

function Find-SystemNode {
  if ($env:ORBFIELD_FORCE_PORTABLE -eq '1') { return $null }
  $nc = Get-Command node.exe -ErrorAction SilentlyContinue
  $nm = Get-Command npm.cmd -ErrorAction SilentlyContinue
  if (-not $nc -or -not $nm) { return $null }
  $major = Get-NodeMajor $nc.Path
  if ($major -lt 22) { return $null }
  $label = Get-NativeText { & $nc.Path -v }
  return [pscustomobject]@{ NodeExe = $nc.Path; NpmCmd = $nm.Path; Label = "系统 Node $label"; Portable = $false }
}

function Install-PortableNode {
  $existing = Join-Path $script:NodeDir 'node.exe'
  if (Test-Path $existing) {
    $m = Get-NodeMajor $existing
    if ($m -ge 22) {
      $label = Get-NativeText { & $existing -v }
      return [pscustomobject]@{ NodeExe = $existing; NpmCmd = (Join-Path $script:NodeDir 'npm.cmd'); Label = "便携 Node $label"; Portable = $true }
    }
  }
  Write-Step "第 1 步 / 3：我来准备 Node.js（这台电脑上没有能用的 Node 22 以上，我下载一份便携版，约 35MB）"
  New-Item -ItemType Directory -Force -Path $script:Base | Out-Null
  $arch = 'win-x64'
  if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { $arch = 'win-arm64' }
  $name = "$($script:NodeVersion)-$arch"
  $urls = @(
    "https://npmmirror.com/mirrors/node/$($script:NodeVersion)/node-$name.zip",
    "https://nodejs.org/dist/$($script:NodeVersion)/node-$name.zip"
  )
  if ($env:ORBFIELD_NODE_URL) { $urls = @($env:ORBFIELD_NODE_URL) }
  $zip = Join-Path $script:Base "node-$arch.zip"
  $got = $false
  foreach ($u in $urls) {
    try {
      Write-Note "我正在下载 $u"
      if (Test-Path $zip) { Remove-Item $zip -Force }
      Invoke-WebRequest -UseBasicParsing -Uri $u -OutFile $zip -TimeoutSec 300
      if ((Test-Path $zip) -and ((Get-Item $zip).Length -gt 1000000)) { $got = $true; break }
    } catch {
      Write-Note "这个地址没下下来，我换下一个…"
    }
  }
  if (-not $got) {
    throw "下载 Node.js 失败。请检查网络后重试，或让发给你这个包的人帮你把 Node 便携版放好。"
  }
  $extract = Join-Path $script:Base 'node-extract'
  if (Test-Path $extract) { Remove-Item $extract -Recurse -Force }
  Write-Note "我正在解压 Node.js…"
  Expand-Archive -Path $zip -DestinationPath $extract -Force
  $inner = Get-ChildItem -Path $extract -Directory | Select-Object -First 1
  if (-not $inner) { throw "Node.js 压缩包解压后没有找到目录。" }
  if (Test-Path $script:NodeDir) { Remove-Item $script:NodeDir -Recurse -Force }
  Move-Item -Path $inner.FullName -Destination $script:NodeDir
  Remove-Item -Path $extract -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -Path $zip -Force -ErrorAction SilentlyContinue
  $nodeExe = Join-Path $script:NodeDir 'node.exe'
  $npmCmd = Join-Path $script:NodeDir 'npm.cmd'
  if (-not (Test-Path $nodeExe) -or -not (Test-Path $npmCmd)) { throw "Node.js 便携版不完整（缺少 node.exe 或 npm.cmd）。" }
  $label = Get-NativeText { & $nodeExe -v }
  Write-Ok "便携 Node 准备好了（$label），你不用管它放在哪"
  return [pscustomobject]@{ NodeExe = $nodeExe; NpmCmd = $npmCmd; Label = $label; Portable = $true }
}

function Get-RegistryVersion([string]$reg) {
  try {
    $code = Invoke-NativeLog { & $script:NpmCmd view orbloop version --registry=$reg } $script:ViewLog
    if ($code -ne 0) { return $null }
    $out = Get-Content -Path $script:ViewLog -Raw -ErrorAction SilentlyContinue
    $line = (($out | Out-String) -split "`r?`n" | Where-Object { $_ -match '^\s*\d+\.\d+\.\d+' } | Select-Object -First 1)
    if ($line) { return $line.Trim() }
  } catch { }
  return $null
}

function Compare-VersionString([string]$a, [string]$b) {
  $pa = ($a -split '[.\-+]'); $pb = ($b -split '[.\-+]')
  for ($i = 0; $i -lt 3; $i++) {
    $x = 0; $y = 0
    [void][int]::TryParse($pa[$i], [ref]$x)
    [void][int]::TryParse($pb[$i], [ref]$y)
    if ($x -gt $y) { return 1 }
    if ($x -lt $y) { return -1 }
  }
  return 0
}
function Read-KeyLine {
  $inputRedirected = $false
  try { $inputRedirected = [Console]::IsInputRedirected } catch { $inputRedirected = $false }
  if ($inputRedirected) {
    # Piped/non-interactive launch (tests, scripts): read one line instead of a
    # secure console prompt, which would wait forever without a real console.
    try { return [Console]::In.ReadLine() } catch { return $null }
  }
  $sec = $null
  try { $sec = Read-Host -AsSecureString "把 key 粘到这里，按回车（输入不会显示）" } catch { $sec = $null }
  if (-not $sec) { return $null }
  $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
  try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

# 有人会把整行（DEEPSEEK_API_KEY=sk-…）或带引号的串一起粘进来：先剥壳再校验。
function ConvertTo-KeyCandidate([string]$raw) {
  $s = ([string]$raw).Trim()
  $s = $s -replace '^(?i)\s*export\s+', ''
  $s = $s -replace '^(?i)\s*DEEPSEEK_API_KEY\s*=\s*', ''
  $s = $s.Trim()
  if ($s.Length -ge 2) {
    $quoteChars = [char[]](0x22, 0x27, 0x60, 0x201C, 0x201D, 0x2018, 0x2019)
    if (($quoteChars -contains $s[0]) -and ($quoteChars -contains $s[$s.Length - 1])) { $s = $s.Substring(1, $s.Length - 2).Trim() }
  }
  return ($s -replace '\s', '')
}

# 返回空字符串表示格式没问题；否则返回一句人话，说明哪里不对。
function Test-KeyShape([string]$key) {
  if (-not $key) { return '里面什么都没有' }
  if ($key -notmatch '^(?i)sk-') { return '不是 sk- 开头' }
  if ($key.Length -lt 20) { return '太短了，像是没复制全' }
  if ($key.Length -gt 100) { return '太长了，可能把别的字一起粘进来了' }
  if ($key -match '[^A-Za-z0-9_\-]') { return '里面有空格或别的字符' }
  return ''
}

function Read-ApiKey {
  $envFile = Join-Path $script:Workspace '.env'
  if (Test-Path $envFile) {
    try {
      foreach ($line in (Get-Content -Path $envFile -Encoding UTF8)) {
        if ($line -match '^\s*DEEPSEEK_API_KEY\s*=\s*(.+?)\s*$') {
          $k = $Matches[1].Trim()
          if ($k) {
            Write-Ok "我读到你上次保存的 DeepSeek API key（$envFile）"
            return $k
          }
        }
      }
    } catch { }
  }
  Write-Host ""
  Write-Note "第一次要一把 DeepSeek 的访问密钥（API key，sk- 开头），没有它进不了聊天界面。"
  Write-Note "申请地址：https://platform.deepseek.com/api_keys（申请条件、计费与实名要求以页面当时写的为准）"
  Write-Note "拿到后把整串粘到这里、按回车（输入不显示）。它长这样："
  Write-Note "  sk- 开头，后面接一串字母和数字（这里不印完整示例，免得被当成真 key）"
  Write-Note "输入 o 再回车，我替你打开上面那个页面。"
  $key = ''
  $attempt = 0
  while ($attempt -lt 3) {
    $raw = Read-KeyLine
    if ($null -eq $raw) { break }
    if ($raw.Trim() -match '^(?i)o$') {
      if ($env:ORBFIELD_NO_BROWSER -eq '1') {
        Write-Note "这个环境里我不开浏览器，请自己复制上面的地址。"
      } else {
        try { Start-Process 'https://platform.deepseek.com/api_keys'; Write-Note "申请页已经打开了；申请完把 key 复制回来粘这里。" } catch { Write-Note "浏览器没有自动打开，请手动复制上面的网址。" }
      }
      continue
    }
    $candidate = ConvertTo-KeyCandidate $raw
    $problem = Test-KeyShape $candidate
    if ($problem) {
      Write-Bad ("这串看着不像 key：" + $problem + "。只粘 sk- 开头那一串，再试一次。")
      $attempt++
      continue
    }
    $key = $candidate
    break
  }
  if (-not $key) {
    Write-Bad "我没拿到一个能用的 key，现在还不能开始。"
    Write-Note "申请到 key 之后，重新双击 Start-Orbloop 粘进来就行（key 是调模型用的，没有它进不了聊天界面）。"
    return ''
  }
  $lines = @()
  if (Test-Path $envFile) { try { $lines = @(Get-Content -Path $envFile -Encoding UTF8) } catch { $lines = @() } }
  $out = @()
  $found = $false
  foreach ($l in $lines) {
    if ($l -match '^\s*DEEPSEEK_API_KEY\s*=') { $out += "DEEPSEEK_API_KEY=$key"; $found = $true }
    elseif ($l.Trim() -ne '') { $out += $l }
  }
  if (-not $found) { $out += "DEEPSEEK_API_KEY=$key" }
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  [System.IO.File]::WriteAllText($envFile, (($out -join "`n") + "`n"), $utf8)
  Write-Ok "key 存好了：$envFile（只存在这台电脑上；只在调模型时发给 DeepSeek；双击「反馈打包」生成的包里不含这个 .env）"
  return $key
}

function Main {
  New-Item -ItemType Directory -Force -Path $script:Base, $script:Prefix, $script:Workspace, $script:DataHome | Out-Null

  $node = Find-SystemNode
  if ($node) {
    Write-Step "第 1 步 / 3：我来准备运行环境（这一步你不用动手）"
    Write-Ok "你这台电脑已经有 Node（$($node.Label)），我直接拿它用"
  } else {
    $node = Install-PortableNode
  }
  $script:NodeExe = $node.NodeExe
  $script:NpmCmd = $node.NpmCmd
  $pathParts = @($script:Prefix)
  if ($node.Portable) { $pathParts = @($script:NodeDir) + $pathParts }
  $env:PATH = (($pathParts + @($env:PATH)) -join ';')

  Write-Step "第 2 步 / 3：我来装 orbloop（这一步你不用动手；第一次要几分钟，之后每次几秒到几十秒）"
  $registries = @('https://registry.npmmirror.com', 'https://registry.npmjs.org')
  if ($env:ORBFIELD_NPM_REGISTRY) { $registries = @($env:ORBFIELD_NPM_REGISTRY) }
  $npmExit = 1
  foreach ($reg in $registries) {
    Write-Note "我正在从 $reg 下载 orbloop…（这一步不用你操作）"
    $npmExit = Invoke-NativeLog { & $script:NpmCmd install -g --prefix $script:Prefix orbloop --registry=$reg --no-audit --no-fund } $script:InstallLog
    if ($npmExit -eq 0) { break }
    if ($reg -ne $registries[$registries.Count - 1]) { Write-Note "这个源没装成（npm 退出码 $npmExit），我换下一个源…" }
  }
  if ($npmExit -ne 0) {
    Write-Note "npm 输出（最后几行）："
    try { Get-Content -Path $script:InstallLog -Tail 12 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "     $_" } } catch { }
    throw "安装 orbloop 失败（npm 退出码 $npmExit）。试过这些源：$($registries -join '、')。日志：$script:InstallLog"
  }
  $pkg = Join-Path $script:Prefix 'node_modules\orbloop\package.json'
  if (-not (Test-Path $pkg)) { throw "安装后找不到 orbloop 包（$pkg）。日志：$script:InstallLog" }
  $ver = '?'
  try { $ver = (Get-Content -Path $pkg -Raw | ConvertFrom-Json).version } catch { }
  Write-Ok "orbloop 装好了（$ver）"
  if (-not $env:ORBFIELD_NPM_REGISTRY) {
    $latest = Get-RegistryVersion 'https://registry.npmjs.org'
    if ($latest -and (Compare-VersionString $latest $ver) -gt 0) {
      Write-Note "镜像站给的是 $ver，不是最新的（最新 $latest），我改从官方源再装一遍…"
      $upgradeExit = Invoke-NativeLog { & $script:NpmCmd install -g --prefix $script:Prefix orbloop --registry=https://registry.npmjs.org --no-audit --no-fund } $script:InstallLog
      if ($upgradeExit -eq 0) {
        try { $ver = (Get-Content -Path $pkg -Raw | ConvertFrom-Json).version } catch { }
        Write-Ok "我已经把 orbloop 更新到 $ver 了"
      } else {
        Write-Note "官方源这次没装上，先用 $ver；下次双击我会自动再试。日志：$script:InstallLog"
      }
    } elseif (-not $latest) {
      Write-Note "我没能核对最新版（官方源没连上），先用 $ver。"
    }
  }

  Write-Note "配置文件（你想换成别家的模型服务商时，改这里）：$(Join-Path $script:DataHome 'config.yaml')"

  $key = Read-ApiKey
  if (-not $key) { $script:ExitCode = 1; return }

  Write-Step "第 3 步 / 3：我来启动它"
  $env:DEEPSEEK_API_KEY = $key
  $env:ORBLOOP_DATA_HOME = $script:DataHome
  Set-Location -Path $script:Workspace

  Write-Host ""
  Write-Host "============================================================" -ForegroundColor Cyan
  Write-Host " 装好了。接下来我在这个窗口里打开 orbloop，它会把文件写在工作区：$script:Workspace"
  Write-Host " 打开后屏幕上会出现一行以「试试：」开头的建议，后面那句就是给你照着打的例子"
  Write-Host " （第一次打开、工作区还是空的时候，那句是「做一个单文件记账网页，双击就能打开」；"
  Write-Host "   工作区里已经有文件之后，这句会换成别的）。"
  Write-Host " 照着那句打进去，orbloop 会在工作区里真的做出东西来，你一眼就知道通不通。"
  Write-Host " 想退出，输入 /exit 回车。"
  Write-Host "============================================================" -ForegroundColor Cyan
  Write-Host ""

  $shim = Join-Path $script:Prefix 'orbloop.cmd'
  # 让界面上的原文能被记录下来，反馈包里才能还原用户到底看到了什么。
  # 必须紧挨着启动这一行设置：放到脚本顶部会被后面的环境准备覆盖掉。
  # 注意：当前已发布版本的 orbloop 还不读这个变量，设了也不会写文件、不会报错，属于提前埋点，别以为它已经生效。
  $env:ORBLOOP_UI_LOG = "1"
  Write-LogLine ("子进程输出同时写：$script:RunLog")
  $code = Invoke-NativeTee { & $shim }
  Write-Host ""
  if ($code -eq 0) { Write-Ok "OrbLoop 已退出。" }
  else { Write-Bad "orbloop 退出码 $code。日志在 $script:LauncherLog，子进程输出在 $script:RunLog；把这两份贴到本仓库的 Issues。" }
  $script:ExitCode = $code
  Write-Note "本次记录在：$script:LauncherLog"
}

$script:ExitCode = 0
$script:StartedAt = Get-Date
# 用户按 Ctrl+C 时至少留一行，别让日志停在「第 3 步 / 3」让人以为是自己崩的。
try {
  $cancelHandler = [ConsoleCancelEventHandler]{
    param($sender, $e)
    try { Add-Content -LiteralPath $script:LauncherLog -Value ((Get-Date -Format 'HH:mm:ss') + '  === 收到 Ctrl+C：用户中断 ===') -Encoding UTF8 -ErrorAction SilentlyContinue } catch { }
  }
  [Console]::add_CancelKeyPress($cancelHandler)
} catch { }

try {
  # Call Main as a statement (not `$rc = Main`): native CLI output must flow
  # to this process's stdout, not be captured into the return value.
  Main
} catch {
  Write-Host ""
  Write-Bad "出错了：$($_.Exception.Message)"
  Write-Note "窗口关掉也不怕，上面这些已经写进日志：$script:LauncherLog"
  Write-Note "把那个日志文件贴到本仓库的 Issues 就行（地址见包外说明里的「出问题了」）。"
  if (Test-Path $script:InstallLog) { Write-Note "安装日志：$script:InstallLog" }
  $script:ExitCode = 1
} finally {
  # 不管正常结束、抛异常还是提前 return，都要有一行「结束」：退出码、耗时、是不是异常结束。
  $elapsed = [int](((Get-Date) - $script:StartedAt).TotalSeconds)
  $verdict = if ($script:ExitCode -eq 0) { '正常结束' } else { "异常结束（退出码 $($script:ExitCode)）" }
  try {
    Add-Content -LiteralPath $script:LauncherLog -Encoding UTF8 -ErrorAction SilentlyContinue -Value ((Get-Date -Format 'HH:mm:ss') + "  === 结束 " + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + " · 退出码 $($script:ExitCode) · 耗时 $elapsed 秒 · $verdict ===")
  } catch { }
  if ($script:ExitCode -ne 0) { try { Write-Note "这次是异常结束（退出码 $($script:ExitCode)）。日志：$script:LauncherLog" } catch { } }
}
exit $script:ExitCode

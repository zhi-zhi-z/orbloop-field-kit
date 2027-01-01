# Orbloop trial launcher (Windows PowerShell 5.1+ compatible; called by Start-Orbloop)
# Single path: prepares Node + orbloop + workspace + key, then launches the normal CLI.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  $OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }

function Write-LogLine([string]$text) {
  try { Add-Content -LiteralPath $script:TrialLog -Value ((Get-Date -Format 'HH:mm:ss') + '  ' + $text) -Encoding UTF8 -ErrorAction Stop } catch { }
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
function Invoke-NativeRun {
  param([scriptblock]$Command)
  $old = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try { & $Command; $script:LastNativeExit = $LASTEXITCODE } finally { $ErrorActionPreference = $old }
}

$script:Base = if ($env:ORBLOOP_TRIAL_HOME) { $env:ORBLOOP_TRIAL_HOME } else { Join-Path $env:LOCALAPPDATA 'OrbloopTrial' }
$script:Workspace = if ($env:ORBLOOP_TRIAL_WORKSPACE) { $env:ORBLOOP_TRIAL_WORKSPACE } else { Join-Path $env:USERPROFILE 'OrbloopTrial' }
$script:NodeDir = Join-Path $script:Base 'node'
$script:Prefix = Join-Path $script:Base 'prefix'
$script:DataHome = Join-Path $script:Base 'data'
$script:InstallLog = Join-Path $script:Base 'install.log'
$script:TrialLog = Join-Path $script:Base 'trial.log'
# Node 版本故意写死，保证这台电脑每次装出来是同一个版本；发新版安装包时同步改这一行。
$script:NodeVersion = 'v24.14.0'
# 这次运行说过的话都追加进 trial.log；超过 512 KB 就重开一个，免得越积越大。
try { New-Item -ItemType Directory -Force -Path $script:Base | Out-Null } catch { }
try { if ((Test-Path $script:TrialLog) -and ((Get-Item $script:TrialLog).Length -gt 512KB)) { Remove-Item $script:TrialLog -Force } } catch { }
Write-LogLine ("=== 开始 " + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + " ===")

function Get-NodeMajor([string]$exe) {
  try {
    $v = Get-NativeText { & $exe -v }
    if ($v -match '^v(\d+)\.') { return [int]$Matches[1] }
  } catch { }
  return 0
}

function Find-SystemNode {
  if ($env:ORBLOOP_TRIAL_FORCE_PORTABLE -eq '1') { return $null }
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
  if ($env:ORBLOOP_TRIAL_NODE_URL) { $urls = @($env:ORBLOOP_TRIAL_NODE_URL) }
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
    $code = Invoke-NativeLog { & $script:NpmCmd view orbloop version --registry=$reg } (Join-Path $script:Base 'view.log')
    if ($code -ne 0) { return $null }
    $out = Get-Content -Path (Join-Path $script:Base 'view.log') -Raw -ErrorAction SilentlyContinue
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
function Read-TrialKey {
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
  Write-Note "第一次使用需要一把 DeepSeek 访问密钥（API key，sk- 开头），没有它进不了聊天界面。"
  Write-Note "我现在打开申请页面；你已经有 key 的话，把浏览器关掉就行："
  Write-Note "  https://platform.deepseek.com/api_keys"
  if ($env:ORBLOOP_TRIAL_NO_BROWSER -ne '1') {
    try { Start-Process 'https://platform.deepseek.com/api_keys' } catch { Write-Note "浏览器没有自动打开，请手动复制上面的网址。" }
  }
  $key = ''
  $inputRedirected = $false
  try { $inputRedirected = [Console]::IsInputRedirected } catch { $inputRedirected = $false }
  if ($inputRedirected) {
    # Piped/non-interactive launch (tests, scripts): read one line instead of a
    # secure console prompt, which would wait forever without a real console.
    try { $line = [Console]::In.ReadLine(); if ($line) { $key = ($line -replace '\s', '').Trim() } } catch { }
  } else {
    $sec = $null
    try { $sec = Read-Host -AsSecureString "把复制的 key 粘贴到这里，按回车（输入不会显示）" } catch { $sec = $null }
    if ($sec) {
      $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
      try { $key = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    }
    $key = ($key -replace '\s', '').Trim()
  }
  if (-not $key) {
    Write-Bad "我没收到 key，现在还不能开始。"
    Write-Note "创建并复制 key 后，重新双击 Start-Orbloop 即可（key 是调模型用的，没有它进不了聊天界面）。"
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
  Write-Ok "key 存好了：$envFile（只存在这台电脑上；只在调模型时发给 DeepSeek）"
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
  if ($env:ORBLOOP_TRIAL_NPM_REGISTRY) { $registries = @($env:ORBLOOP_TRIAL_NPM_REGISTRY) }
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
  if (-not $env:ORBLOOP_TRIAL_NPM_REGISTRY) {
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

  $key = Read-TrialKey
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
  Invoke-NativeRun { & $shim }
  $code = $script:LastNativeExit
  Write-Host ""
  if ($code -eq 0) { Write-Ok "OrbLoop 已退出。" }
  else { Write-Bad "OrbLoop 退出码 $code。日志在 $script:TrialLog，发给发你这个包的人。" }
  $script:ExitCode = $code
  Write-Note "本次记录在：$script:TrialLog"
}

$script:ExitCode = 0
try {
  # Call Main as a statement (not `$rc = Main`): native CLI output must flow
  # to this process's stdout, not be captured into the return value.
  Main
  exit $script:ExitCode
} catch {
  Write-Host ""
  Write-Bad "出错了：$($_.Exception.Message)"
  Write-Note "窗口关掉也不怕，上面这些已经写进日志：$script:TrialLog"
  Write-Note "把那个日志文件发给发你这个包的人就行。"
  if (Test-Path $script:InstallLog) { Write-Note "安装日志：$script:InstallLog" }
  exit 1
}

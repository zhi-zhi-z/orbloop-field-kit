# Orbloop trial feedback collector (Windows PowerShell 5.1+)
# Packs logs + environment facts into a zip on the Desktop for the person who
# handed out the trial package. Never reads or copies the key itself.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
  [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
  $OutputEncoding = [System.Text.Encoding]::UTF8
} catch { }

function Write-Step([string]$text) { Write-Host ""; Write-Host ">> $text" -ForegroundColor Cyan }
function Write-Ok([string]$text) { Write-Host "   [OK] $text" -ForegroundColor Green }
function Write-Note([string]$text) { Write-Host "   $text" -ForegroundColor Gray }
function Write-Bad([string]$text) { Write-Host "   [!!] $text" -ForegroundColor Red }

$script:Base = if ($env:ORBLOOP_TRIAL_HOME) { $env:ORBLOOP_TRIAL_HOME } else { Join-Path $env:LOCALAPPDATA 'OrbloopTrial' }
$script:Workspace = if ($env:ORBLOOP_TRIAL_WORKSPACE) { $env:ORBLOOP_TRIAL_WORKSPACE } else { Join-Path $env:USERPROFILE 'OrbloopTrial' }
$script:OutDir = if ($env:ORBLOOP_TRIAL_FEEDBACK_DIR) { $env:ORBLOOP_TRIAL_FEEDBACK_DIR } else { [Environment]::GetFolderPath('Desktop') }
$script:MaxFileBytes = 300 * 1024
$script:MaxFileLines = 200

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

# --- 脱敏兜底：打包前对被收集的文本文件过一遍 -------------------------------
# 1) 家目录前缀归一化：各种写法的家目录统一换成 <home>，只保留后面的相对路径，
#    这样日志里的绝对路径不会把对方电脑上的用户名带出去。
$script:HomePrefixPatterns = @(
  '\\\\\?\\[A-Za-z]:[\\/][Uu]sers[\\/][^\\/\s]+'   # \\?\C:\Users\name
  '[A-Za-z]:[\\/][Uu]sers[\\/][^\\/\s]+'           # C:\Users\name、c:/users/name
  '/mnt/[A-Za-z]/[Uu]sers/[^/\s]+'                 # /mnt/c/Users/name
  '/[A-Za-z]/[Uu]sers/[^/\s]+'                     # /c/Users/name
  '%USERPROFILE%'                                  # %USERPROFILE%
  '~(?=[\\/\s]|$)'                                 # ~ 后面跟分隔符或结尾
)
# 2) 疑似凭据：命中任何一个就把整个文件排除出包（先排除，宁可不给，也不漏）。
$script:CredentialPatterns = @(
  @{ Pattern = 'sk-[A-Za-z0-9_-]{16,}'; IgnoreCase = $false }
  @{ Pattern = 'ghp_[A-Za-z0-9]{10,}'; IgnoreCase = $false }
  @{ Pattern = 'github_pat_[A-Za-z0-9_]{10,}'; IgnoreCase = $false }
  @{ Pattern = 'xox[bap]-[A-Za-z0-9-]{10,}'; IgnoreCase = $false }
  @{ Pattern = 'AKIA[0-9A-Z]{16}'; IgnoreCase = $false }
  @{ Pattern = 'Authorization:[ \t]*[^ \t\r\n]'; IgnoreCase = $true }   # 后面跟了非空值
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

# 就地处理 $dir 下已收集的文本文件：命中凭据的删掉并返回文件名；其余的归一化后按原编码写回。
function Invoke-SanitizeStaged([string]$dir) {
  $excluded = @()
  $files = Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Extension -eq '.log' -or $_.Extension -eq '.jsonl' -or $_.Extension -eq '.txt' }
  foreach ($f in $files) {
    try {
      $read = Read-TextWithEncoding $f.FullName
      $text = $read.Text
      foreach ($p in $script:HomePrefixPatterns) {
        $text = [System.Text.RegularExpressions.Regex]::Replace($text, $p, '<home>', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
      }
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

function Test-UnderNodeDirs([string]$path, [string]$base) {
  $norm = $path.Replace('/', '\').ToLower()
  $nodeDir = (Join-Path $base 'node').Replace('/', '\').ToLower()
  $prefixDir = (Join-Path $base 'prefix').Replace('/', '\').ToLower()
  if ($norm.StartsWith($nodeDir + '\') -or $norm.StartsWith($prefixDir + '\')) { return $true }
  return $false
}

function Main {
  if (-not (Test-Path $script:Base) -and -not (Test-Path $script:Workspace)) {
    Write-Step "第 1 步 / 2：看看有没有可打包的东西"
    Write-Bad "这台电脑上还没有跑过 Start-Orbloop。"
    Write-Note "直接把出错的那个黑色窗口整张截图发回去，说明白你点了什么、看到什么。"
    Write-Note "这台电脑上还没有日志可打包，所以不用发这个包。"
    $script:ExitCode = 1
    return
  }

  Write-Step "第 1 步 / 2：收集信息"
  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
  $tmpDir = Join-Path $script:Base "feedback-$stamp"
  if (Test-Path $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null

  $envFile = Join-Path $script:Workspace '.env'
  $info = @()
  $info += "收集时间：$((Get-Date).ToString('yyyy-MM-dd HH:mm:ss'))"
  $info += "操作系统：$([Environment]::OSVersion.VersionString)"
  $pver = $PSVersionTable.PSVersion.ToString()
  $info += "PowerShell：$pver"
  $info += "数据目录：$($script:Base)（存在：$(Test-Path $script:Base)）"
  $info += "工作区：$($script:Workspace)（存在：$(Test-Path $script:Workspace)）"
  $info += "Node：$(Get-NodeVersion $script:Base)"
  $info += "orbloop 版本：$(Get-OrbloopVersion $script:Base)"
  $info += "key 状态：$(Get-KeyState $envFile)"
  $info += ""
  $info += "注意：发之前先自己看一眼，不想给的内容先删掉；里面有对话日志，包里不会专门收集你的 key。"

  $copied = @()
  $installLog = Join-Path $script:Base 'install.log'
  if (Test-Path $installLog) { if (Add-LogFile $installLog 'install.log' $tmpDir) { $copied += 'install.log' } }

  $roots = @(@{ Label = 'data'; Path = $script:Base }, @{ Label = 'workspace'; Path = $script:Workspace })
  foreach ($r in $roots) {
    if (-not (Test-Path $r.Path)) { continue }
    $files = Get-ChildItem -LiteralPath $r.Path -Recurse -File -ErrorAction SilentlyContinue |
      Where-Object { $_.Extension -eq '.log' -or $_.Extension -eq '.jsonl' }
    foreach ($f in $files) {
      if (Test-UnderNodeDirs $f.FullName $script:Base) { continue }
      if ($f.FullName -eq $installLog) { continue }
      if ($f.FullName.StartsWith($tmpDir)) { continue }
      if ($f.Name -eq '.env') { continue }
      $safe = ($f.FullName.Substring($r.Path.Length).TrimStart('\') -replace '\\', '_')
      $name = "$($r.Label)_$safe"
      if (Add-LogFile $f.FullName $name $tmpDir) { $copied += $name }
    }
  }

  # 打包前先过一遍脱敏：归一化家目录；命中疑似凭据的文件整份排除，并在 信息.txt 里写明。
  # 对试用人的说法一律用日常口语，不提“凭据/脱敏”，也不用红字——免得像是打包失败。
  $excluded = Invoke-SanitizeStaged $tmpDir
  foreach ($n in $excluded) {
    $copied = @($copied | Where-Object { $_ -ne $n })
    $info += "说明：文件 $n 里面有像是密码/密钥的内容，为了安全没有放进这个包；其它内容都正常打包了，你不用做任何事。"
  }
  if ($excluded.Count -gt 0) {
    $which = if ($excluded.Count -eq 1) { '有一个文件' } else { "有 $($excluded.Count) 个文件" }
    # 变量后面不能直接跟汉字（会被当成变量名的一部分），这里用拼接。
    Write-Note ($which + '里含有像是密码/密钥的内容，为安全起见没有放进反馈包（其它内容都已正常打包，你不需要做任何事）')
  }

  if ($copied.Count -eq 0) {
    Write-Note "没有找到 *.log / *.jsonl；包里只有信息.txt。"
  } else {
    Write-Ok "已收集 $($copied.Count) 个文件：$($copied -join ', ')"
  }

  $utf8 = New-Object System.Text.UTF8Encoding($false)
  # 信息.txt 是这之后才写的，所以这里自己再归一化一遍（它里面也带了数据目录/工作区的绝对路径）。
  $infoText = ($info -join "`n") + "`n"
  foreach ($p in $script:HomePrefixPatterns) {
    $infoText = [System.Text.RegularExpressions.Regex]::Replace($infoText, $p, '<home>', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
  }
  [System.IO.File]::WriteAllText((Join-Path $tmpDir '信息.txt'), $infoText, $utf8)

  Write-Step "第 2 步 / 2：打包"
  if (-not (Test-Path $script:OutDir)) { New-Item -ItemType Directory -Force -Path $script:OutDir | Out-Null }
  $zip = Join-Path $script:OutDir "orbloop反馈-$stamp.zip"
  if (Test-Path $zip) { Remove-Item -LiteralPath $zip -Force }
  Compress-Archive -Path (Join-Path $tmpDir '*') -DestinationPath $zip -Force
  Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue

  $size = (Get-Item -LiteralPath $zip).Length
  # 变量后面不能直接跟汉字（会被当成变量名的一部分），这里用字符串拼接。
  if (-not $env:ORBLOOP_TRIAL_FEEDBACK_DIR) {
    Write-Note '这个 zip 就在你电脑的桌面上（桌面挪到别的盘也一样是桌面）；桌面上找不到，就照下面这行的完整路径去翻：'
  }
  Write-Ok "打包完成：$zip（$size 字节）"
  Write-Host ""
  Write-Host "============================================================" -ForegroundColor Cyan
  Write-Host " 把这个 zip 原样发给你这个包的人，附上三句说明："
  Write-Host "   1. 你点了什么（哪个 .bat）"
  Write-Host "   2. 你看到什么（红字原话或截图；闪退来不及截的不用补，运行记录 trial.log 已经收进包里了）"
  Write-Host "   3. 你本来想让它干什么"
  Write-Host " 发之前先自己看一眼，不想给的内容先删掉：里面有对话日志，包里不会专门收集你的 key。"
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
  Write-Note "也可以把整个黑色窗口截图发回去；运行记录在：$(Join-Path $script:Base 'trial.log')"
  exit 1
}

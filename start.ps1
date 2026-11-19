# pdf2onenote —— 启动器（Windows）
#
# 这个脚本干四件事：
#   1. 找一个「真的能跑」的 Python（被系统策略拦掉的会自动跳过）
#   2. 准备 .venv：跑不起来就重建（智能应用控制拦过旧的 venv python，重建就好）
#   3. 缺依赖就装（第一次要联网，1-3 分钟）
#   4. 启动本地服务 / 或跑切分导入
#
# 手动运行：powershell -NoProfile -ExecutionPolicy Bypass -File start.ps1 -Mode web

param(
    [ValidateSet('web', 'install', 'all')]
    [string]$Mode = 'web',
    [string]$Pdf = '',
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Rest
)

$ErrorActionPreference = 'Continue'
try { chcp 65001 | Out-Null } catch { }
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root
$pkg = 'pdf2onenote'

function Say([string]$m) { Write-Host $m }
function Warn([string]$m) { Write-Host $m -ForegroundColor Yellow }

# ---------- 被系统策略拦住时的说明 ----------
function Show-BlockedHelp {
    Say ''
    Warn '✗ 系统拦住了 python.exe（Windows 智能应用控制 / Device Guard）'
    Say ''
    Say '  这台机器开着「智能应用控制」，它只放行有签名的程序；项目里的 .venv'
    Say '  是从某个旧版 Python 复制出来的，被判定为不可信，就跑不起来了。'
    Say ''
    Say '  办法一（推荐）：装官方 Python，签名版不会被拦'
    Say '      https://www.python.org/downloads/windows/'
    Say '      安装时勾选 Add python.exe to PATH，装完重新双击 web.bat'
    Say ''
    Say '  办法二：关闭智能应用控制'
    Say '      Windows 安全中心 → 应用和浏览器控制 → 智能应用控制 → 设置 → 关闭'
    Say '      注意：关掉之后不能自己再打开（除非重置系统），想清楚再关'
    Say ''
}

# ---------- 判断某个 python 能不能真的执行 ----------
function Test-Python([string]$exe) {
    if (-not $exe -or -not (Test-Path $exe)) { return $false }
    try {
        $o = & $exe -c "print('pyrun-ok')" 2>&1
        return (($o -join ' ') -match 'pyrun-ok')
    } catch { return $false }
}

function Find-BasePython {
    $list = New-Object System.Collections.Generic.List[string]

    # 1) python.org 的 py 启动器
    if (Get-Command py -ErrorAction SilentlyContinue) {
        try {
            $real = & py -3 -c "import sys;print(sys.executable)" 2>&1
            $p = ($real -join '').Trim()
            if ($p -and (Test-Path $p)) { $list.Add($p) }
        } catch { }
    }
    # 2) PATH 上的 python / python3
    foreach ($cmd in @('python', 'python3')) {
        $c = Get-Command $cmd -ErrorAction SilentlyContinue
        if ($c -and $c.Source) { $list.Add($c.Source) }
    }
    # 3) 常见安装目录
    foreach ($g in @("$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe",
                     "C:\Program Files\Python3*\python.exe",
                     "C:\Program Files (x86)\Python3*\python.exe")) {
        Get-ChildItem $g -ErrorAction SilentlyContinue | ForEach-Object { $list.Add($_.FullName) }
    }
    # 4) uv 管的基础 Python（自带 pip，能跑就用它）
    Get-ChildItem "$env:APPDATA\uv\python\cpython-*-windows-*\python.exe" -ErrorAction SilentlyContinue |
        ForEach-Object { $list.Add($_.FullName) }

    foreach ($c in ($list | Select-Object -Unique)) {
        if (Test-Python $c) { return $c }
    }
    return $null
}

# ---------- 装依赖（外部管理的 Python 会拒绝装包，加 --break-system-packages 重试一次）----------
function Ensure-Deps([string]$py, [string]$req, [switch]$WithOcr) {
    $probe = $null
    try { $probe = & $py -c "import pymupdf, pypdf; print('deps-ok')" 2>&1 } catch { }
    if (-not (($probe -join ' ') -match 'deps-ok')) {
        Say '[2/3] 安装依赖（第一次要联网，1-3 分钟）…'
        & $py -m pip install --disable-pip-version-check -q -r $req 2>&1 | ForEach-Object { Say "      $_" }
        try { $probe = & $py -c "import pymupdf, pypdf; print('deps-ok')" 2>&1 } catch { }
        if (-not (($probe -join ' ') -match 'deps-ok')) {
            & $py -m pip install --disable-pip-version-check -q --user --break-system-packages -r $req 2>&1 |
                ForEach-Object { Say "      $_" }
            try { $probe = & $py -c "import pymupdf, pypdf; print('deps-ok')" 2>&1 } catch { }
        }
    }
    if (-not (($probe -join ' ') -match 'deps-ok')) { return $false }

    if ($WithOcr) {
        $ocr = Join-Path $root 'requirements-ocr.txt'
        if (Test-Path $ocr) {
            Say '[2/3] 安装可选 OCR 依赖（扫描件用，约 100MB）…'
            & $py -m pip install --disable-pip-version-check -q -r $ocr 2>&1 | ForEach-Object { Say "      $_" }
            try { $probe = & $py -c "import rapidocr_onnxruntime; print('ocr-ok')" 2>&1 } catch { }
            if (-not (($probe -join ' ') -match 'ocr-ok')) {
                & $py -m pip install --disable-pip-version-check -q --user --break-system-packages -r $ocr 2>&1 |
                    ForEach-Object { Say "      $_" }
            }
        }
    }
    return $true
}

# ---------- 1. 找一个能跑的 Python ----------
$basePy = Find-BasePython
if (-not $basePy) {
    Show-BlockedHelp
    Say '✗ 没找到任何可用的 Python（这台机器上只有 Microsoft Store 的占位程序）。'
    Say ''
    exit 1
}
Say "[1/3] 使用的 Python：$basePy"

# ---------- 2. 准备 .venv ----------
$venv = Join-Path $root '.venv'
$venvPy = Join-Path $venv 'Scripts\python.exe'
$runPy = $null

if (Test-Path $venvPy) {
    if (Test-Python $venvPy) {
        $runPy = $venvPy
        Say '[1/3] 复用已有 .venv'
    } else {
        Say '[1/3] 现有 .venv 跑不起来（多半被系统策略拦了），正在重建…'
        Remove-Item $venv -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if (-not $runPy) {
    if (-not (Test-Path $venv)) {
        Say '[1/3] 第一次运行：创建 .venv（1-2 分钟）…'
        & $basePy -m venv $venv 2>&1 | ForEach-Object { Say "      $_" }
    }
    if (Test-Python $venvPy) {
        $runPy = $venvPy
    } else {
        Warn '  这个系统不让 .venv 里的 python.exe 运行，改为直接用基础 Python。'
        $runPy = $basePy
    }
}

# ---------- 3. 依赖 ----------
$req = Join-Path $root 'requirements.txt'
$withOcr = ($Mode -eq 'install')
if (-not (Ensure-Deps $runPy $req -WithOcr:$withOcr)) {
    Warn '✗ 依赖没装上。检查网络（或换镜像源）后重新双击。'
    Say ''
    exit 1
}

if ($Mode -eq 'install') {
    Say '[3/3] 全部就绪。现在可以双击 web.bat 开图形界面，或把 PDF 拖到 run.bat 上。'
    Say ''
    exit 0
}

# ---------- 4. 干活 ----------
if ($Mode -eq 'all') {
    if (-not $Pdf) {
        Say '把 PDF 拖到 run.bat 上，或者：'
        Say '    python -m pdf2onenote all 书.pdf'
        exit 1
    }
    $pdfPath = (Resolve-Path $Pdf).Path
    $out = [System.IO.Path]::Combine([System.IO.Path]::GetDirectoryName($pdfPath),
                                     [System.IO.Path]::GetFileNameWithoutExtension($pdfPath) + '_chapters')
    Say '[3/3] 切分 + 导入 OneNote…'
    & $runPy -m $pkg all $pdfPath --level 1 --out $out @Rest
} else {
    Say '[3/3] 正在启动本地服务，浏览器会自动打开 http://127.0.0.1:8765'
    Say '      用完后关掉这个窗口（或按 Ctrl+C）就会停止服务。'
    Say ''
    & $runPy -m $pkg web @Rest
}
$code = $LASTEXITCODE
Say ''
if ($code -ne 0) {
    Say "[!] 退出，代码 $code"
    if (-not (Test-Python $runPy)) { Show-BlockedHelp }
}
Say '服务已停止。'
exit $code

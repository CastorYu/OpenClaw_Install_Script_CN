# OpenClaw Installer for Windows (China Network Optimized)
# Usage: powershell -c "irm https://openclaw.ai/install.ps1 | iex"

param(
    [string]$Tag = "latest",
    [ValidateSet("npm", "git")]
    [string]$InstallMethod = "npm",
    [string]$GitDir,
    [switch]$NoOnboard,
    [switch]$NoGitUpdate,
    [switch]$DryRun,
    
    # China network optimization parameters
    [switch]$UseChinaMirror = $true,
    [string]$HttpProxy,
    [string]$HttpsProxy,
    [string]$NpmRegistry,
    [string]$GithubProxy = "https://gh-proxy.com",
    [switch]$NoProxy
)

$ErrorActionPreference = "Stop"

Write-Host ""
Write-Host "  OpenClaw Installer (China Network Optimized)" -ForegroundColor Cyan
Write-Host ""

# Check if running in PowerShell
if ($PSVersionTable.PSVersion.Major -lt 5) {
    Write-Host "Error: PowerShell 5+ required" -ForegroundColor Red
    exit 1
}

Write-Host "[OK] Windows detected" -ForegroundColor Green

# ============================================================
# China Network Optimization Configuration
# ============================================================

$ChinaMirrors = @{
    NpmRegistry = "https://registry.npmmirror.com"
    NodejsDownload = "https://npmmirror.com/mirrors/node"
    GithubProxy = "https://gh-proxy.com"
    GitForWindows = "https://mirrors.huaweicloud.com/git-for-windows"
    WingetDownload = "https://mirrors.huaweicloud.com/winget"
}

function Initialize-ChinaOptimization {
    if ($NoProxy) {
        Write-Host "[i] Proxy disabled, using direct connection" -ForegroundColor Gray
        $script:UseChinaMirror = $false
        return
    }

    # Set proxy environment variables
    if (-not [string]::IsNullOrWhiteSpace($HttpProxy)) {
        $env:HTTP_PROXY = $HttpProxy
        Write-Host "[OK] HTTP proxy set: $HttpProxy" -ForegroundColor Green
    }
    
    if (-not [string]::IsNullOrWhiteSpace($HttpsProxy)) {
        $env:HTTPS_PROXY = $HttpsProxy
        Write-Host "[OK] HTTPS proxy set: $HttpsProxy" -ForegroundColor Green
    }

    # Configure npm to use China mirror
    if ($UseChinaMirror) {
        $npmRegistryToUse = if (-not [string]::IsNullOrWhiteSpace($NpmRegistry)) { 
            $NpmRegistry 
        } else { 
            $ChinaMirrors.NpmRegistry 
        }
        
        Write-Host "[OK] Using npm mirror: $npmRegistryToUse" -ForegroundColor Green
        
        try {
            $npmPath = Get-Command npm -ErrorAction SilentlyContinue
            if ($npmPath) {
                & npm config set registry $npmRegistryToUse 2>$null
                & npm config set puppeteer_download_host "https://npmmirror.com/mirrors" 2>$null
                & npm config set chromedriver_cdnurl "https://npmmirror.com/mirrors/chromedriver" 2>$null
                & npm config set electron_mirror "https://npmmirror.com/mirrors/electron/" 2>$null
                & npm config set sass_binary_site "https://npmmirror.com/mirrors/node-sass/" 2>$null
                & npm config set python_mirror "https://npmmirror.com/mirrors/python/" 2>$null
                & npm config set node_sqlite3_binary_host_mirror "https://npmmirror.com/mirrors/sqlite3/" 2>$null
            }
        } catch {
            Write-Host "[!] npm mirror configuration failed, using default" -ForegroundColor Yellow
        }

        # Configure pnpm mirror
        try {
            $pnpmPath = Get-Command pnpm -ErrorAction SilentlyContinue
            if ($pnpmPath) {
                & pnpm config set registry $npmRegistryToUse 2>$null
            }
        } catch {
            # pnpm may not be installed
        }

        # Configure Git proxy
        $gitPath = Get-Command git -ErrorAction SilentlyContinue
        if ($gitPath) {
            if (-not [string]::IsNullOrWhiteSpace($env:HTTPS_PROXY)) {
                & git config --global http.proxy $env:HTTPS_PROXY 2>$null
                & git config --global https.proxy $env:HTTPS_PROXY 2>$null
                Write-Host "[OK] Git proxy configured" -ForegroundColor Green
            }
        }
    }
}

function Get-GitHubProxyUrl {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Url
    )

    if (-not $UseChinaMirror) {
        return $Url
    }

    if ($Url -match "gh-proxy\.com|ghproxy\.com|mirror\.ghproxy\.com") {
        return $Url
    }

    $proxyUrl = $GithubProxy
    if ([string]::IsNullOrWhiteSpace($proxyUrl)) {
        $proxyUrl = $ChinaMirrors.GithubProxy
    }

    return "$proxyUrl/$Url"
}

function Get-NpmRegistry {
    if (-not [string]::IsNullOrWhiteSpace($NpmRegistry)) {
        return $NpmRegistry
    }
    if ($UseChinaMirror) {
        return $ChinaMirrors.NpmRegistry
    }
    return "https://registry.npmjs.org"
}

# ============================================================
# Dependency Installation Functions
# ============================================================

function Install-Winget {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Host "[OK] winget already available" -ForegroundColor Green
        return $true
    }

    Write-Host "[*] Installing winget..." -ForegroundColor Yellow

    # Try to install via Microsoft Store
    try {
        # Check if App Installer is installed
        $appInstaller = Get-AppxPackage -Name "Microsoft.DesktopAppInstaller" -ErrorAction SilentlyContinue
        if (-not $appInstaller) {
            Write-Host "  Downloading App Installer from Microsoft Store..." -ForegroundColor Gray
            
            # Use ms-store URI to open Microsoft Store
            Start-Process "ms-windows-store://pdp/?productid=9NBLGGH4NNS1"
            
            Write-Host "[!] Please complete the App Installer installation from Microsoft Store and re-run this script." -ForegroundColor Yellow
            Write-Host "    Or install manually from: https://aka.ms/getwinget" -ForegroundColor Cyan
            return $false
        }
    } catch {
        Write-Host "[!] Could not install winget automatically" -ForegroundColor Yellow
        return $false
    }

    return (Get-Command winget -ErrorAction SilentlyContinue) -ne $null
}

function Install-Chocolatey {
    if (Get-Command choco -ErrorAction SilentlyContinue) {
        Write-Host "[OK] Chocolatey already available" -ForegroundColor Green
        return $true
    }

    Write-Host "[*] Installing Chocolatey..." -ForegroundColor Yellow

    try {
        # Use China mirror for Chocolatey install script if enabled
        $chocoInstallUrl = if ($UseChinaMirror) {
            "https://chocolatey.org/install.ps1"
        } else {
            "https://community.chocolatey.org/install.ps1"
        }

        # Set execution policy for this process
        Set-ExecutionPolicy Bypass -Scope Process -Force
        
        # Download and run Chocolatey installer
        $installScript = Invoke-RestMethod -Uri $chocoInstallUrl -UseBasicParsing
        Invoke-Expression ($installScript)

        # Refresh PATH
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
        
        if (Get-Command choco -ErrorAction SilentlyContinue) {
            Write-Host "[OK] Chocolatey installed successfully" -ForegroundColor Green
            return $true
        }
    } catch {
        Write-Host "[!] Chocolatey installation failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }

    return $false
}

function Install-Scoop {
    if (Get-Command scoop -ErrorAction SilentlyContinue) {
        Write-Host "[OK] Scoop already available" -ForegroundColor Green
        return $true
    }

    Write-Host "[*] Installing Scoop..." -ForegroundColor Yellow

    try {
        # Set execution policy
        Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
        
        # Install Scoop
        $scoopInstallUrl = if ($UseChinaMirror) {
            "https://gitee.com/scoop-installer/scoop/raw/master/bin/install.ps1"
        } else {
            "https://get.scoop.sh"
        }

        Invoke-Expression (Invoke-RestMethod -Uri $scoopInstallUrl -UseBasicParsing)

        # Refresh PATH
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path","User")

        if (Get-Command scoop -ErrorAction SilentlyContinue) {
            Write-Host "[OK] Scoop installed successfully" -ForegroundColor Green
            return $true
        }
    } catch {
        Write-Host "[!] Scoop installation failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }

    return $false
}

function Get-PackageManager {
    # Check existing package managers
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Write-Host "[OK] Found winget" -ForegroundColor Green
        return "winget"
    }
    if (Get-Command choco -ErrorAction SilentlyContinue) {
        Write-Host "[OK] Found Chocolatey" -ForegroundColor Green
        return "choco"
    }
    if (Get-Command scoop -ErrorAction SilentlyContinue) {
        Write-Host "[OK] Found Scoop" -ForegroundColor Green
        return "scoop"
    }

    Write-Host "[*] No package manager found, attempting to install one..." -ForegroundColor Yellow

    # Try to install winget first (recommended for Windows)
    if (Install-Winget) {
        return "winget"
    }

    # Try Chocolatey as fallback
    if (Install-Chocolatey) {
        return "choco"
    }

    # Try Scoop as last resort
    if (Install-Scoop) {
        return "scoop"
    }

    return $null
}

# ============================================================
# Core Installation Functions
# ============================================================

if (-not $PSBoundParameters.ContainsKey("InstallMethod")) {
    if (-not [string]::IsNullOrWhiteSpace($env:OPENCLAW_INSTALL_METHOD)) {
        $InstallMethod = $env:OPENCLAW_INSTALL_METHOD
    }
}
if (-not $PSBoundParameters.ContainsKey("GitDir")) {
    if (-not [string]::IsNullOrWhiteSpace($env:OPENCLAW_GIT_DIR)) {
        $GitDir = $env:OPENCLAW_GIT_DIR
    }
}
if (-not $PSBoundParameters.ContainsKey("NoOnboard")) {
    if ($env:OPENCLAW_NO_ONBOARD -eq "1") {
        $NoOnboard = $true
    }
}
if (-not $PSBoundParameters.ContainsKey("NoGitUpdate")) {
    if ($env:OPENCLAW_GIT_UPDATE -eq "0") {
        $NoGitUpdate = $true
    }
}
if (-not $PSBoundParameters.ContainsKey("DryRun")) {
    if ($env:OPENCLAW_DRY_RUN -eq "1") {
        $DryRun = $true
    }
}

if ([string]::IsNullOrWhiteSpace($GitDir)) {
    $userHome = [Environment]::GetFolderPath("UserProfile")
    $GitDir = (Join-Path $userHome "openclaw")
}

function Check-Node {
    try {
        $nodeVersion = (node -v 2>$null)
        if ($nodeVersion) {
            $version = [int]($nodeVersion -replace 'v(\d+)\..*', '$1')
            if ($version -ge 22) {
                Write-Host "[OK] Node.js $nodeVersion found" -ForegroundColor Green
                return $true
            } else {
                Write-Host "[!] Node.js $nodeVersion found, but v22+ required" -ForegroundColor Yellow
                return $false
            }
        }
    } catch {
        Write-Host "[!] Node.js not found" -ForegroundColor Yellow
        return $false
    }
    return $false
}

function Install-Node {
    Write-Host "[*] Installing Node.js..." -ForegroundColor Yellow

    # Get available package manager
    $pkgManager = Get-PackageManager

    switch ($pkgManager) {
        "winget" {
            Write-Host "  Using winget..." -ForegroundColor Gray
            winget install OpenJS.NodeJS.LTS --source winget --accept-package-agreements --accept-source-agreements
            
            $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
            if (Check-Node) {
                Write-Host "[OK] Node.js installed via winget" -ForegroundColor Green
                return
            }
            Write-Host "[!] winget completed, but Node.js is still unavailable in this shell" -ForegroundColor Yellow
            Write-Host "Restart PowerShell and re-run the installer if Node.js was installed successfully." -ForegroundColor Yellow
            exit 1
        }
        "choco" {
            Write-Host "  Using Chocolatey..." -ForegroundColor Gray
            choco install nodejs-lts -y
            
            $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
            if (Check-Node) {
                Write-Host "[OK] Node.js installed via Chocolatey" -ForegroundColor Green
                return
            }
        }
        "scoop" {
            Write-Host "  Using Scoop..." -ForegroundColor Gray
            scoop install nodejs-lts
            
            $env:Path = [System.Environment]::GetEnvironmentVariable("Path","User")
            if (Check-Node) {
                Write-Host "[OK] Node.js installed via Scoop" -ForegroundColor Green
                return
            }
        }
    }

    # Manual download fallback with China mirror
    Write-Host "[*] Attempting direct download..." -ForegroundColor Yellow
    
    try {
        # Get latest LTS version info
        $nodeVersionUrl = if ($UseChinaMirror) {
            "$($ChinaMirrors.NodejsDownload)/latest-v22.x/SHASUMS256.txt"
        } else {
            "https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt"
        }
        
        $shaSums = Invoke-RestMethod -Uri $nodeVersionUrl -UseBasicParsing
        $windowsZip = ($shaSums -split "`n" | Where-Object { $_ -match "win-x64\.zip" } | Select-Object -First 1)
        
        if ($windowsZip) {
            $fileName = ($windowsZip -split "\s+")[-1].Trim()
            $downloadUrl = if ($UseChinaMirror) {
                "$($ChinaMirrors.NodejsDownload)/latest-v22.x/$fileName"
            } else {
                "https://nodejs.org/dist/latest-v22.x/$fileName"
            }
            
            Write-Host "  Downloading from: $downloadUrl" -ForegroundColor Gray
            
            $tmpZip = Join-Path $env:TEMP $fileName
            $installDir = Join-Path $env:LOCALAPPDATA "Nodejs"
            
            # Download with proxy support
            $webClient = New-Object System.Net.WebClient
            if (-not [string]::IsNullOrWhiteSpace($env:HTTPS_PROXY)) {
                $proxy = New-Object System.Net.WebProxy($env:HTTPS_PROXY, $true)
                $webClient.Proxy = $proxy
            }
            $webClient.DownloadFile($downloadUrl, $tmpZip)
            
            # Extract
            if (Test-Path $installDir) {
                Remove-Item -Recurse -Force $installDir
            }
            New-Item -ItemType Directory -Force -Path $installDir | Out-Null
            Expand-Archive -Path $tmpZip -DestinationPath $installDir -Force
            
            # Find extracted directory
            $extractedDir = Get-ChildItem -Path $installDir -Directory | Select-Object -First 1
            if ($extractedDir) {
                $nodeDir = $extractedDir.FullName
                # Add to PATH
                $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
                $newPath = "$nodeDir;$userPath"
                [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
                $env:Path = "$nodeDir;$env:Path"
            }
            
            Remove-Item -Force $tmpZip
            
            if (Check-Node) {
                Write-Host "[OK] Node.js installed successfully" -ForegroundColor Green
                return
            }
        }
    } catch {
        Write-Host "[!] Direct download failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }

    Write-Host ""
    Write-Host "Error: Could not install Node.js automatically" -ForegroundColor Red
    Write-Host ""
    Write-Host "Please install Node.js 22+ manually:" -ForegroundColor Yellow
    if ($UseChinaMirror) {
        Write-Host "  Mirror: $($ChinaMirrors.NodejsDownload)" -ForegroundColor Cyan
    }
    Write-Host "  Official: https://nodejs.org/en/download/" -ForegroundColor Cyan
    exit 1
}

function Check-ExistingOpenClaw {
    if (Get-OpenClawCommandPath) {
        Write-Host "[*] Existing OpenClaw installation detected" -ForegroundColor Yellow
        return $true
    }
    return $false
}

function Check-Git {
    try {
        $null = Get-Command git -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Install-Git {
    Write-Host "[*] Installing Git..." -ForegroundColor Yellow

    $pkgManager = Get-PackageManager

    switch ($pkgManager) {
        "winget" {
            Write-Host "  Using winget..." -ForegroundColor Gray
            winget install Git.Git --source winget --accept-package-agreements --accept-source-agreements
            
            $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
            if (Check-Git) {
                Write-Host "[OK] Git installed via winget" -ForegroundColor Green
                return $true
            }
        }
        "choco" {
            Write-Host "  Using Chocolatey..." -ForegroundColor Gray
            choco install git -y
            
            $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
            if (Check-Git) {
                Write-Host "[OK] Git installed via Chocolatey" -ForegroundColor Green
                return $true
            }
        }
        "scoop" {
            Write-Host "  Using Scoop..." -ForegroundColor Gray
            scoop install git
            
            $env:Path = [System.Environment]::GetEnvironmentVariable("Path","User")
            if (Check-Git) {
                Write-Host "[OK] Git installed via Scoop" -ForegroundColor Green
                return $true
            }
        }
    }

    # Try portable Git
    try {
        Install-PortableGit
        if (Check-Git) {
            return $true
        }
    } catch {
        Write-Host "[!] Portable Git installation failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }

    Write-Host ""
    Write-Host "Error: Could not install Git automatically" -ForegroundColor Red
    Write-Host "Please install Git manually:" -ForegroundColor Yellow
    if ($UseChinaMirror) {
        Write-Host "  Mirror: $($ChinaMirrors.GitForWindows)" -ForegroundColor Cyan
    }
    Write-Host "  Official: https://git-scm.com/download/win" -ForegroundColor Cyan
    exit 1
}

function Add-ToProcessPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$PathEntry
    )

    if ([string]::IsNullOrWhiteSpace($PathEntry)) {
        return
    }

    $currentEntries = @($env:Path -split ";" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($currentEntries | Where-Object { $_ -ieq $PathEntry }) {
        return
    }

    $env:Path = "$PathEntry;$env:Path"
}

function Get-PortableGitRoot {
    $base = Join-Path $env:LOCALAPPDATA "OpenClaw\deps"
    return (Join-Path $base "portable-git")
}

function Get-PortableGitCommandPath {
    $root = Get-PortableGitRoot
    foreach ($candidate in @(
        (Join-Path $root "mingw64\bin\git.exe"),
        (Join-Path $root "cmd\git.exe"),
        (Join-Path $root "bin\git.exe"),
        (Join-Path $root "git.exe")
    )) {
        if (Test-Path $candidate) {
            return $candidate
        }
    }
    return $null
}

function Use-PortableGitIfPresent {
    $gitExe = Get-PortableGitCommandPath
    if (-not $gitExe) {
        return $false
    }

    $portableRoot = Get-PortableGitRoot
    foreach ($pathEntry in @(
        (Join-Path $portableRoot "mingw64\bin"),
        (Join-Path $portableRoot "usr\bin"),
        (Split-Path -Parent $gitExe)
    )) {
        if (Test-Path $pathEntry) {
            Add-ToProcessPath $pathEntry
        }
    }
    if (Check-Git) {
        return $true
    }
    return $false
}

function Resolve-PortableGitDownload {
    # Try China mirror first if enabled
    if ($UseChinaMirror) {
        try {
            $mirrorUrl = "$($ChinaMirrors.GitForWindows)/"
            Write-Host "  Checking Huawei Cloud mirror for Git..." -ForegroundColor Gray
            
            $indexPage = Invoke-RestMethod -Uri $mirrorUrl -UseBasicParsing
            $versions = [regex]::Matches($indexPage, 'href="([^"]*MinGit-[^"]*-64-bit\.zip)"') | 
                ForEach-Object { $_.Groups[1].Value } |
                Where-Object { $_ -notmatch 'busybox' } |
                Sort-Object -Descending |
                Select-Object -First 1
            
            if ($versions) {
                return @{
                    Tag = "mirror"
                    Name = $versions
                    Url = "$($ChinaMirrors.GitForWindows)/$versions"
                }
            }
        } catch {
            Write-Host "[!] Huawei mirror unavailable, trying GitHub proxy..." -ForegroundColor Yellow
        }
    }

    # GitHub API with proxy
    $releaseApi = "https://api.github.com/repos/git-for-windows/git/releases/latest"
    $headers = @{
        "User-Agent" = "openclaw-installer"
        "Accept" = "application/vnd.github+json"
    }
    
    try {
        $release = Invoke-RestMethod -Uri $releaseApi -Headers $headers
    } catch {
        if ($UseChinaMirror) {
            Write-Host "  Using GitHub proxy for API..." -ForegroundColor Gray
            $proxyApiUrl = Get-GitHubProxyUrl -Url $releaseApi
            $release = Invoke-RestMethod -Uri $proxyApiUrl -Headers $headers
        } else {
            throw
        }
    }
    
    if (-not $release -or -not $release.assets) {
        throw "Could not resolve latest git-for-windows release metadata."
    }

    $asset = $release.assets |
        Where-Object { $_.name -match '^MinGit-.*-64-bit\.zip$' -and $_.name -notmatch 'busybox' } |
        Select-Object -First 1

    if (-not $asset) {
        throw "Could not find a MinGit zip asset in the latest git-for-windows release."
    }

    $downloadUrl = $asset.browser_download_url
    if ($UseChinaMirror) {
        $downloadUrl = Get-GitHubProxyUrl -Url $downloadUrl
    }

    return @{
        Tag = $release.tag_name
        Name = $asset.name
        Url = $downloadUrl
    }
}

function Install-PortableGit {
    if (Use-PortableGitIfPresent) {
        $portableVersion = (& git --version 2>$null)
        if ($portableVersion) {
            Write-Host "[OK] User-local Git already available: $portableVersion" -ForegroundColor Green
        }
        return
    }

    Write-Host "[*] Bootstrapping user-local portable Git..." -ForegroundColor Yellow

    $download = Resolve-PortableGitDownload
    $portableRoot = Get-PortableGitRoot
    $portableParent = Split-Path -Parent $portableRoot
    $tmpZip = Join-Path $env:TEMP $download.Name
    $tmpExtract = Join-Path $env:TEMP ("openclaw-portable-git-" + [guid]::NewGuid().ToString("N"))

    New-Item -ItemType Directory -Force -Path $portableParent | Out-Null
    if (Test-Path $portableRoot) {
        Remove-Item -Recurse -Force $portableRoot
    }
    if (Test-Path $tmpExtract) {
        Remove-Item -Recurse -Force $tmpExtract
    }
    New-Item -ItemType Directory -Force -Path $tmpExtract | Out-Null

    try {
        Write-Host "  Downloading $($download.Tag) from $($download.Url)..." -ForegroundColor Gray
        
        $webClient = New-Object System.Net.WebClient
        if (-not [string]::IsNullOrWhiteSpace($env:HTTPS_PROXY)) {
            $proxy = New-Object System.Net.WebProxy($env:HTTPS_PROXY, $true)
            $webClient.Proxy = $proxy
        }
        $webClient.DownloadFile($download.Url, $tmpZip)
        
        Expand-Archive -Path $tmpZip -DestinationPath $tmpExtract -Force
        Move-Item -Path (Join-Path $tmpExtract "*") -Destination $portableRoot -Force
    } finally {
        if (Test-Path $tmpZip) {
            Remove-Item -Force $tmpZip
        }
        if (Test-Path $tmpExtract) {
            Remove-Item -Recurse -Force $tmpExtract
        }
    }

    if (-not (Use-PortableGitIfPresent)) {
        throw "Portable Git bootstrap completed, but git is still unavailable."
    }

    $portableVersion = (& git --version 2>$null)
    Write-Host "[OK] User-local Git ready: $portableVersion" -ForegroundColor Green
}

function Ensure-Git {
    if (Check-Git) { return }
    if (Use-PortableGitIfPresent) { return }
    
    # Try to install Git via package manager
    Install-Git
}

function Get-OpenClawCommandPath {
    $openclawCmd = Get-Command openclaw.cmd -ErrorAction SilentlyContinue
    if ($openclawCmd -and $openclawCmd.Source) {
        return $openclawCmd.Source
    }

    $openclaw = Get-Command openclaw -ErrorAction SilentlyContinue
    if ($openclaw -and $openclaw.Source) {
        return $openclaw.Source
    }

    return $null
}

function Invoke-OpenClawCommand {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Arguments
    )

    $commandPath = Get-OpenClawCommandPath
    if (-not $commandPath) {
        throw "openclaw command not found on PATH."
    }

    & $commandPath @Arguments
}

function Resolve-CommandPath {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Candidates
    )

    foreach ($candidate in $Candidates) {
        $command = Get-Command $candidate -ErrorAction SilentlyContinue
        if ($command -and $command.Source) {
            return $command.Source
        }
    }

    return $null
}

function Get-NpmCommandPath {
    $path = Resolve-CommandPath -Candidates @("npm.cmd", "npm.exe", "npm")
    if (-not $path) {
        throw "npm not found on PATH."
    }
    return $path
}

function Get-CorepackCommandPath {
    return (Resolve-CommandPath -Candidates @("corepack.cmd", "corepack.exe", "corepack"))
}

function Get-PnpmCommandPath {
    return (Resolve-CommandPath -Candidates @("pnpm.cmd", "pnpm.exe", "pnpm"))
}

function Get-NpmGlobalBinCandidates {
    param(
        [string]$NpmPrefix
    )

    $candidates = @()
    if (-not [string]::IsNullOrWhiteSpace($NpmPrefix)) {
        $candidates += $NpmPrefix
        $candidates += (Join-Path $NpmPrefix "bin")
    }
    if (-not [string]::IsNullOrWhiteSpace($env:APPDATA)) {
        $candidates += (Join-Path $env:APPDATA "npm")
    }

    return $candidates | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
}

function Ensure-OpenClawOnPath {
    if (Get-OpenClawCommandPath) {
        return $true
    }

    $npmPrefix = $null
    try {
        $npmPrefix = (& (Get-NpmCommandPath) config get prefix 2>$null).Trim()
    } catch {
        $npmPrefix = $null
    }

    $npmBins = Get-NpmGlobalBinCandidates -NpmPrefix $npmPrefix
    foreach ($npmBin in $npmBins) {
        if (-not (Test-Path (Join-Path $npmBin "openclaw.cmd"))) {
            continue
        }

        $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
        if (-not ($userPath -split ";" | Where-Object { $_ -ieq $npmBin })) {
            [Environment]::SetEnvironmentVariable("Path", "$userPath;$npmBin", "User")
            $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
            Write-Host "[!] Added $npmBin to user PATH (restart terminal if command not found)" -ForegroundColor Yellow
        }
        return $true
    }

    Write-Host "[!] openclaw is not on PATH yet." -ForegroundColor Yellow
    Write-Host "Restart PowerShell or add the npm global install folder to PATH." -ForegroundColor Yellow
    if ($npmBins.Count -gt 0) {
        Write-Host "Expected path (one of):" -ForegroundColor Gray
        foreach ($npmBin in $npmBins) {
            Write-Host "  $npmBin" -ForegroundColor Cyan
        }
    } else {
        Write-Host "Hint: run \"npm config get prefix\" to find your npm global path." -ForegroundColor Gray
    }
    return $false
}

function Ensure-Pnpm {
    if (Get-PnpmCommandPath) {
        return
    }
    $corepackCommand = Get-CorepackCommandPath
    if ($corepackCommand) {
        try {
            & $corepackCommand enable | Out-Null
            & $corepackCommand prepare pnpm@latest --activate | Out-Null
            if (Get-PnpmCommandPath) {
                Write-Host "[OK] pnpm installed via corepack" -ForegroundColor Green
                return
            }
        } catch {
            # fallthrough to npm install
        }
    }
    Write-Host "[*] Installing pnpm..." -ForegroundColor Yellow
    $prevScriptShell = $env:NPM_CONFIG_SCRIPT_SHELL
    $env:NPM_CONFIG_SCRIPT_SHELL = "cmd.exe"
    try {
        $npmRegistry = Get-NpmRegistry
        & (Get-NpmCommandPath) install -g pnpm --registry $npmRegistry
    } finally {
        $env:NPM_CONFIG_SCRIPT_SHELL = $prevScriptShell
    }
    Write-Host "[OK] pnpm installed" -ForegroundColor Green
}

function Install-OpenClaw {
    if ([string]::IsNullOrWhiteSpace($Tag)) {
        $Tag = "latest"
    }
    Ensure-Git

    $packageName = "openclaw"
    if ($Tag -eq "beta" -or $Tag -match "^beta\.") {
        $packageName = "openclaw"
    }
    Write-Host "[*] Installing OpenClaw ($packageName@$Tag)..." -ForegroundColor Yellow
    
    $prevLogLevel = $env:NPM_CONFIG_LOGLEVEL
    $prevUpdateNotifier = $env:NPM_CONFIG_UPDATE_NOTIFIER
    $prevFund = $env:NPM_CONFIG_FUND
    $prevAudit = $env:NPM_CONFIG_AUDIT
    $prevScriptShell = $env:NPM_CONFIG_SCRIPT_SHELL
    $prevNodeLlamaSkipDownload = $env:NODE_LLAMA_CPP_SKIP_DOWNLOAD
    $env:NPM_CONFIG_LOGLEVEL = "error"
    $env:NPM_CONFIG_UPDATE_NOTIFIER = "false"
    $env:NPM_CONFIG_FUND = "false"
    $env:NPM_CONFIG_AUDIT = "false"
    $env:NPM_CONFIG_SCRIPT_SHELL = "cmd.exe"
    $env:NODE_LLAMA_CPP_SKIP_DOWNLOAD = "1"
    
    try {
        $npmRegistry = Get-NpmRegistry
        Write-Host "  Using npm registry: $npmRegistry" -ForegroundColor Gray
        
        $npmOutput = & (Get-NpmCommandPath) install -g "$packageName@$Tag" --registry $npmRegistry 2>&1
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[!] npm install failed" -ForegroundColor Red
            if ($npmOutput -match "spawn git" -or $npmOutput -match "ENOENT.*git") {
                Write-Host "Error: git is missing from PATH." -ForegroundColor Red
                Write-Host "Install Git for Windows, then reopen PowerShell and retry:" -ForegroundColor Yellow
                Write-Host "  https://git-scm.com/download/win" -ForegroundColor Cyan
            } else {
                Write-Host "Re-run with verbose output to see the full error:" -ForegroundColor Yellow
                Write-Host '  powershell -c "irm https://openclaw.ai/install.ps1 | iex"' -ForegroundColor Cyan
            }
            $npmOutput | ForEach-Object { Write-Host $_ }
            exit 1
        }
    } finally {
        $env:NPM_CONFIG_LOGLEVEL = $prevLogLevel
        $env:NPM_CONFIG_UPDATE_NOTIFIER = $prevUpdateNotifier
        $env:NPM_CONFIG_FUND = $prevFund
        $env:NPM_CONFIG_AUDIT = $prevAudit
        $env:NPM_CONFIG_SCRIPT_SHELL = $prevScriptShell
        $env:NODE_LLAMA_CPP_SKIP_DOWNLOAD = $prevNodeLlamaSkipDownload
    }
    Write-Host "[OK] OpenClaw installed" -ForegroundColor Green
}

function Install-OpenClawFromGit {
    param(
        [string]$RepoDir,
        [switch]$SkipUpdate
    )
    Ensure-Git
    Ensure-Pnpm

    $repoUrl = "https://github.com/openclaw/openclaw.git"
    
    # Use GitHub mirror for cloning in China
    $cloneUrl = $repoUrl
    if ($UseChinaMirror) {
        $cloneUrl = "https://gitclone.com/github.com/openclaw/openclaw.git"
        Write-Host "[*] Using GitHub mirror for clone..." -ForegroundColor Yellow
    }
    
    Write-Host "[*] Installing OpenClaw from GitHub..." -ForegroundColor Yellow

    if (-not (Test-Path $RepoDir)) {
        & git clone $cloneUrl $RepoDir
        if ($LASTEXITCODE -ne 0 -and $UseChinaMirror) {
            Write-Host "[!] Mirror clone failed, trying original URL..." -ForegroundColor Yellow
            & git clone $repoUrl $RepoDir
        }
    }

    if (-not $SkipUpdate) {
        if (-not (git -C $RepoDir status --porcelain 2>$null)) {
            git -C $RepoDir pull --rebase 2>$null
        } else {
            Write-Host "[!] Repo is dirty; skipping git pull" -ForegroundColor Yellow
        }
    } else {
        Write-Host "[!] Git update disabled; skipping git pull" -ForegroundColor Yellow
    }

    Remove-LegacySubmodule -RepoDir $RepoDir

    $prevPnpmScriptShell = $env:NPM_CONFIG_SCRIPT_SHELL
    $pnpmCommand = Get-PnpmCommandPath
    if (-not $pnpmCommand) {
        throw "pnpm not found after installation."
    }
    $env:NPM_CONFIG_SCRIPT_SHELL = "cmd.exe"
    try {
        $npmRegistry = Get-NpmRegistry
        $env:NPM_CONFIG_REGISTRY = $npmRegistry
        
        & $pnpmCommand -C $RepoDir install
        if (-not (& $pnpmCommand -C $RepoDir ui:build)) {
            Write-Host "[!] UI build failed; continuing (CLI may still work)" -ForegroundColor Yellow
        }
        & $pnpmCommand -C $RepoDir build
    } finally {
        $env:NPM_CONFIG_SCRIPT_SHELL = $prevPnpmScriptShell
        $env:NPM_CONFIG_REGISTRY = $null
    }

    $binDir = Join-Path $env:USERPROFILE ".local\\bin"
    if (-not (Test-Path $binDir)) {
        New-Item -ItemType Directory -Force -Path $binDir | Out-Null
    }
    $cmdPath = Join-Path $binDir "openclaw.cmd"
    $cmdContents = "@echo off`r`nnode ""$RepoDir\\dist\\entry.js"" %*`r`n"
    Set-Content -Path $cmdPath -Value $cmdContents -NoNewline

    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    if (-not ($userPath -split ";" | Where-Object { $_ -ieq $binDir })) {
        [Environment]::SetEnvironmentVariable("Path", "$userPath;$binDir", "User")
        $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
        Write-Host "[!] Added $binDir to user PATH (restart terminal if command not found)" -ForegroundColor Yellow
    }

    Write-Host "[OK] OpenClaw wrapper installed to $cmdPath" -ForegroundColor Green
    Write-Host "[i] This checkout uses pnpm. For deps, run: pnpm install (avoid npm install in the repo)." -ForegroundColor Gray
}

function Run-Doctor {
    Write-Host "[*] Running doctor to migrate settings..." -ForegroundColor Yellow
    try {
        Invoke-OpenClawCommand doctor --non-interactive
    } catch {
        # Ignore errors from doctor
    }
    Write-Host "[OK] Migration complete" -ForegroundColor Green
}

function Test-GatewayServiceLoaded {
    try {
        $statusJson = (Invoke-OpenClawCommand daemon status --json 2>$null)
        if ([string]::IsNullOrWhiteSpace($statusJson)) {
            return $false
        }
        $parsed = $statusJson | ConvertFrom-Json
        if ($parsed -and $parsed.service -and $parsed.service.loaded) {
            return $true
        }
    } catch {
        return $false
    }
    return $false
}

function Refresh-GatewayServiceIfLoaded {
    if (-not (Get-OpenClawCommandPath)) {
        return
    }
    if (-not (Test-GatewayServiceLoaded)) {
        return
    }

    Write-Host "[*] Refreshing loaded gateway service..." -ForegroundColor Yellow
    try {
        Invoke-OpenClawCommand gateway install --force | Out-Null
    } catch {
        Write-Host "[!] Gateway service refresh failed; continuing." -ForegroundColor Yellow
        return
    }

    try {
        Invoke-OpenClawCommand gateway restart | Out-Null
        Invoke-OpenClawCommand gateway status --json | Out-Null
        Write-Host "[OK] Gateway service refreshed" -ForegroundColor Green
    } catch {
        Write-Host "[!] Gateway service restart failed; continuing." -ForegroundColor Yellow
    }
}

function Get-LegacyRepoDir {
    if (-not [string]::IsNullOrWhiteSpace($env:OPENCLAW_GIT_DIR)) {
        return $env:OPENCLAW_GIT_DIR
    }
    $userHome = [Environment]::GetFolderPath("UserProfile")
    return (Join-Path $userHome "openclaw")
}

function Remove-LegacySubmodule {
    param(
        [string]$RepoDir
    )
    if ([string]::IsNullOrWhiteSpace($RepoDir)) {
        $RepoDir = Get-LegacyRepoDir
    }
    $legacyDir = Join-Path $RepoDir "Peekaboo"
    if (Test-Path $legacyDir) {
        Write-Host "[!] Removing legacy submodule checkout: $legacyDir" -ForegroundColor Yellow
        Remove-Item -Recurse -Force $legacyDir
    }
}

# Main installation flow
function Main {
    # Initialize China network optimization
    Initialize-ChinaOptimization

    if ($InstallMethod -ne "npm" -and $InstallMethod -ne "git") {
        Write-Host "Error: invalid -InstallMethod (use npm or git)." -ForegroundColor Red
        exit 2
    }

    if ($DryRun) {
        Write-Host "[OK] Dry run" -ForegroundColor Green
        Write-Host "[OK] Install method: $InstallMethod" -ForegroundColor Green
        Write-Host "[OK] Use China Mirror: $UseChinaMirror" -ForegroundColor Green
        if ($UseChinaMirror) {
            Write-Host "[OK] NPM Registry: $(Get-NpmRegistry)" -ForegroundColor Green
            Write-Host "[OK] GitHub Proxy: $GithubProxy" -ForegroundColor Green
        }
        if ($InstallMethod -eq "git") {
            Write-Host "[OK] Git dir: $GitDir" -ForegroundColor Green
            if ($NoGitUpdate) {
                Write-Host "[OK] Git update: disabled" -ForegroundColor Green
            } else {
                Write-Host "[OK] Git update: enabled" -ForegroundColor Green
            }
        }
        if ($NoOnboard) {
            Write-Host "[OK] Onboard: skipped" -ForegroundColor Green
        }
        return
    }

    Remove-LegacySubmodule -RepoDir $RepoDir

    # Check for existing installation
    $isUpgrade = Check-ExistingOpenClaw

    # Step 1: Node.js
    if (-not (Check-Node)) {
        Install-Node

        # Verify installation
        if (-not (Check-Node)) {
            Write-Host ""
            Write-Host "Error: Node.js installation may require a terminal restart" -ForegroundColor Red
            Write-Host "Please close this terminal, open a new one, and run this installer again." -ForegroundColor Yellow
            exit 1
        }
    }

    $finalGitDir = $null

    # Step 2: OpenClaw
    if ($InstallMethod -eq "git") {
        $finalGitDir = $GitDir
        Install-OpenClawFromGit -RepoDir $GitDir -SkipUpdate:$NoGitUpdate
    } else {
        Install-OpenClaw
    }

    if (-not (Ensure-OpenClawOnPath)) {
        Write-Host "Install completed, but OpenClaw is not on PATH yet." -ForegroundColor Yellow
        Write-Host "Open a new terminal, then run: openclaw doctor" -ForegroundColor Cyan
        return
    }

    Refresh-GatewayServiceIfLoaded

    # Step 3: Run doctor for migrations if upgrading or git install
    if ($isUpgrade -or $InstallMethod -eq "git") {
        Run-Doctor
    }

    $installedVersion = $null
    try {
        $installedVersion = (Invoke-OpenClawCommand --version 2>$null).Trim()
    } catch {
        $installedVersion = $null
    }
    if (-not $installedVersion) {
        try {
            $npmList = & (Get-NpmCommandPath) list -g --depth 0 --json 2>$null | ConvertFrom-Json
            if ($npmList -and $npmList.dependencies -and $npmList.dependencies.openclaw -and $npmList.dependencies.openclaw.version) {
                $installedVersion = $npmList.dependencies.openclaw.version
            }
        } catch {
            $installedVersion = $null
        }
    }

    Write-Host ""
    if ($installedVersion) {
        Write-Host "OpenClaw installed successfully ($installedVersion)!" -ForegroundColor Green
    } else {
        Write-Host "OpenClaw installed successfully!" -ForegroundColor Green
    }
    Write-Host ""
    if ($isUpgrade) {
        $updateMessages = @(
            "Leveled up! New skills unlocked. You're welcome.",
            "Fresh code, same lobster. Miss me?",
            "Back and better. Did you even notice I was gone?",
            "Update complete. I learned some new tricks while I was out.",
            "Upgraded! Now with 23% more sass.",
            "I've evolved. Try to keep up.",
            "New version, who dis? Oh right, still me but shinier.",
            "Patched, polished, and ready to pinch. Let's go.",
            "The lobster has molted. Harder shell, sharper claws.",
            "Update done! Check the changelog or just trust me, it's good.",
            "Reborn from the boiling waters of npm. Stronger now.",
            "I went away and came back smarter. You should try it sometime.",
            "Update complete. The bugs feared me, so they left.",
            "New version installed. Old version sends its regards.",
            "Firmware fresh. Brain wrinkles: increased.",
            "I've seen things you wouldn't believe. Anyway, I'm updated.",
            "Back online. The changelog is long but our friendship is longer.",
            "Upgraded! Peter fixed stuff. Blame him if it breaks.",
            "Molting complete. Please don't look at my soft shell phase.",
            "Version bump! Same chaos energy, fewer crashes (probably)."
        )
        Write-Host (Get-Random -InputObject $updateMessages) -ForegroundColor Gray
        Write-Host ""
    } else {
        $completionMessages = @(
            "Ahh nice, I like it here. Got any snacks?",
            "Home sweet home. Don't worry, I won't rearrange the furniture.",
            "I'm in. Let's cause some responsible chaos.",
            "Installation complete. Your productivity is about to get weird.",
            "Settled in. Time to automate your life whether you're ready or not.",
            "Cozy. I've already read your calendar. We need to talk.",
            "Finally unpacked. Now point me at your problems.",
            "cracks claws Alright, what are we building?",
            "The lobster has landed. Your terminal will never be the same.",
            "All done! I promise to only judge your code a little bit."
        )
        Write-Host (Get-Random -InputObject $completionMessages) -ForegroundColor Gray
        Write-Host ""
    }

    if ($InstallMethod -eq "git") {
        Write-Host "Source checkout: $finalGitDir" -ForegroundColor Cyan
        Write-Host "Wrapper: $env:USERPROFILE\\.local\\bin\\openclaw.cmd" -ForegroundColor Cyan
        Write-Host ""
    }

    if ($isUpgrade) {
        Write-Host "Upgrade complete. Run " -NoNewline
        Write-Host "openclaw doctor" -ForegroundColor Cyan -NoNewline
        Write-Host " to check for additional migrations."
    } else {
        if ($NoOnboard) {
            Write-Host "Skipping onboard (requested). Run " -NoNewline
            Write-Host "openclaw onboard" -ForegroundColor Cyan -NoNewline
            Write-Host " later."
        } else {
            Write-Host "Starting setup..." -ForegroundColor Cyan
            Write-Host ""
            Invoke-OpenClawCommand onboard
        }
    }
}

Main

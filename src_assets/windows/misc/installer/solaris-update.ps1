[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$InstallDir = 'C:\Program Files\Solaris',
    [Parameter(Mandatory = $false)]
    [string]$Repo = 'shad0w77-code/solaris',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Execute o atualizador como Administrador.'
}

$InstallDir = $InstallDir.TrimEnd('\')
$versionFile = Join-Path $InstallDir 'version.txt'
$localVersion = if (Test-Path $versionFile) { (Get-Content $versionFile -Raw).Trim() } else { 'v1.0' }

Write-Host "=====================================================" -ForegroundColor DarkYellow
Write-Host "   Atualizador do Solaris ($Repo)" -ForegroundColor Yellow
Write-Host "=====================================================" -ForegroundColor DarkYellow
Write-Host "Versao instalada: $localVersion"
Write-Host "Verificando atualizacoes no GitHub..."

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$headers = @{ 'User-Agent' = 'Solaris-Updater' }
$release = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers $headers -TimeoutSec 20

$remoteTag = "$($release.tag_name)".Trim()
if ([string]::IsNullOrWhiteSpace($remoteTag)) {
    throw 'Nao foi possivel identificar a ultima versao no GitHub.'
}
Write-Host "Ultima versao   : $remoteTag"

if (-not $Force -and ($localVersion.TrimStart('v') -eq $remoteTag.TrimStart('v'))) {
    Write-Host ""
    Write-Host "O Solaris ja esta na versao mais recente ($remoteTag)!" -ForegroundColor Green
    exit 0
}

$zipAsset = $release.assets | Where-Object { $_.name -match '^Solaris-.*-Windows-x64\.zip$' } | Select-Object -First 1
if (-not $zipAsset) {
    throw "Nenhum pacote Windows x64 encontrado na release $remoteTag."
}
$sumAsset = $release.assets | Where-Object { $_.name -eq 'SHA256SUMS.txt' } | Select-Object -First 1

Write-Host ""
Write-Host "Nova versao disponivel: $remoteTag ($($zipAsset.name))" -ForegroundColor Cyan
if ($release.body) {
    Write-Host ""
    Write-Host $release.body
    Write-Host ""
}

$tmpDir = Join-Path $env:TEMP ('solaris_update_' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
try {
    $zipPath = Join-Path $tmpDir $zipAsset.name
    Write-Host "Baixando $($zipAsset.name)..."
    Invoke-WebRequest -Uri $zipAsset.browser_download_url -Headers $headers -OutFile $zipPath -UseBasicParsing

    if ($sumAsset) {
        $sumPath = Join-Path $tmpDir 'SHA256SUMS.txt'
        Invoke-WebRequest -Uri $sumAsset.browser_download_url -Headers $headers -OutFile $sumPath -UseBasicParsing
        $expectedLine = Get-Content $sumPath | Where-Object { $_ -match [regex]::Escape($zipAsset.name) } | Select-Object -First 1
        if ($expectedLine) {
            $expectedHash = ($expectedLine.Trim() -split '\s+')[0].ToLowerInvariant()
            $actualHash = (Get-FileHash $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($actualHash -ne $expectedHash) {
                throw "SHA-256 invalido! Esperado: $expectedHash | Obtido: $actualHash"
            }
            Write-Host "Integridade SHA-256 verificada com sucesso." -ForegroundColor Green
        }
    }

    $extractDir = Join-Path $tmpDir 'extract'
    Expand-Archive -Path $zipPath -DestinationPath $extractDir -Force
    $payloadDir = $extractDir
    if (-not (Test-Path (Join-Path $payloadDir 'Solaris.exe'))) {
        $nested = Get-ChildItem $extractDir -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'Solaris.exe') } | Select-Object -First 1
        if (-not $nested) {
            throw 'Solaris.exe nao encontrado dentro do pacote baixado.'
        }
        $payloadDir = $nested.FullName
    }

    Write-Host "Parando SolarisService para atualizar..."
    try { Stop-Service SolarisService -Force -ErrorAction SilentlyContinue } catch {}
    Get-Process Solaris, solaris-net-helper, solaris-display-helper, solaris-wgc-capture -ErrorAction SilentlyContinue |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 2

    Write-Host "Aplicando arquivos em $InstallDir (preservando config\)..."
    $rootFiles = @('Solaris.exe', 'solaris.ico', 'LICENSE', 'README.md', 'zlib1.dll', 'nvngx_truehdr.dll', 'vibeshine_truehdr.dll', 'Instalar-Solaris.bat', 'Atualizar-Solaris.bat')
    foreach ($rf in $rootFiles) {
        $srcFile = Join-Path $payloadDir $rf
        if (Test-Path $srcFile) {
            Copy-Item -Path $srcFile -Destination (Join-Path $InstallDir $rf) -Force
        }
    }

    $dirs = @('assets', 'drivers', 'licenses', 'plugins', 'scripts', 'tools')
    foreach ($d in $dirs) {
        $srcSub = Join-Path $payloadDir $d
        if (Test-Path $srcSub) {
            $dstSub = Join-Path $InstallDir $d
            New-Item -ItemType Directory -Force -Path $dstSub | Out-Null
            Copy-Item -Path (Join-Path $srcSub '*') -Destination $dstSub -Recurse -Force
        }
    }

    [System.IO.File]::WriteAllText($versionFile, $remoteTag, [System.Text.UTF8Encoding]::new($false))

    Write-Host "Reiniciando SolarisService..."
    try { Start-Service SolarisService -ErrorAction SilentlyContinue } catch {}
    Start-Sleep -Seconds 3

    $svc = Get-Service SolarisService -ErrorAction SilentlyContinue
    Write-Host ""
    Write-Host "Solaris atualizado para $remoteTag! Servico: $($svc.Status)" -ForegroundColor Green
} finally {
    Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
}

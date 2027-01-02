[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$SourceDir = '',
    [Parameter(Mandatory = $false)]
    [string]$InstallDir = 'C:\Program Files\Solaris',
    [switch]$SkipDrivers,
    [switch]$SkipRtss,
    [switch]$Silent
)

$ErrorActionPreference = 'Stop'
$SolarisVersion = 'v1.1'
$RtssUrl = 'https://ftpmirror.infania.net/sites/guru3d/afterburner/%5BGuru3D%5D-RTSSSetup737Build28314.zip'
$RtssSha256 = '9b084a8cb3e53ec1a673894d0b66e22b16c9fd8785636b020b2d422f3f2a820e'

function Write-Step {
    param([string]$Message)
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

# Verify Administrator privileges
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Este instalador precisa ser executado como Administrador.'
}

if ([string]::IsNullOrWhiteSpace($SourceDir)) {
    $SourceDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
}
$SourceDir = (Resolve-Path $SourceDir).Path.TrimEnd('\')
$InstallDir = $InstallDir.TrimEnd('\')

if (-not (Test-Path (Join-Path $SourceDir 'Solaris.exe'))) {
    throw "Solaris.exe nao encontrado em: $SourceDir"
}

Write-Host "=====================================================" -ForegroundColor DarkYellow
Write-Host "   Solaris $SolarisVersion - Instalacao Completa Zero Delay" -ForegroundColor Yellow
Write-Host "=====================================================" -ForegroundColor DarkYellow
Write-Host "Origem : $SourceDir"
Write-Host "Destino: $InstallDir"

# 1) Stop existing service / processes
Write-Step 'Parando servico e processos ativos do Solaris/RTSS...'
try {
    $svc = Get-Service SolarisService -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -ne 'Stopped') {
        Stop-Service SolarisService -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }
} catch {}
Get-Process Solaris, solaris-net-helper, solaris-display-helper, solaris-wgc-capture, RTSS, RTSS64, EncoderServer, EncoderServer64 -ErrorAction SilentlyContinue |
    Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1

# 2) Copy files cleanly (never overwrite existing config\)
$sameDir = ($SourceDir.ToLowerInvariant() -eq $InstallDir.ToLowerInvariant())
if (-not $sameDir) {
    Write-Step "Copiando arquivos do Solaris para $InstallDir..."
    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null

    $rootFiles = @('Solaris.exe', 'solaris.ico', 'LICENSE', 'README.md', 'zlib1.dll', 'nvngx_truehdr.dll', 'vibeshine_truehdr.dll', 'Instalar-Solaris.bat', 'Atualizar-Solaris.bat')
    foreach ($rf in $rootFiles) {
        $srcFile = Join-Path $SourceDir $rf
        if (Test-Path $srcFile) {
            Copy-Item -Path $srcFile -Destination (Join-Path $InstallDir $rf) -Force
        }
    }

    $dirs = @('assets', 'drivers', 'licenses', 'plugins', 'scripts', 'tools')
    foreach ($d in $dirs) {
        $srcSub = Join-Path $SourceDir $d
        if (Test-Path $srcSub) {
            $dstSub = Join-Path $InstallDir $d
            New-Item -ItemType Directory -Force -Path $dstSub | Out-Null
            Copy-Item -Path (Join-Path $srcSub '*') -Destination $dstSub -Recurse -Force
        }
    }

    # Migrate config only if destination config does not exist yet
    $srcConf = Join-Path $SourceDir 'config'
    $dstConf = Join-Path $InstallDir 'config'
    if ((Test-Path $srcConf) -and -not (Test-Path (Join-Path $dstConf 'solaris.conf'))) {
        Write-Host 'Migrando configuracao existente da pasta de origem...'
        New-Item -ItemType Directory -Force -Path $dstConf | Out-Null
        Copy-Item -Path (Join-Path $srcConf '*') -Destination $dstConf -Recurse -Force
    }
}

New-Item -ItemType Directory -Force -Path (Join-Path $InstallDir 'config') | Out-Null
[System.IO.File]::WriteAllText((Join-Path $InstallDir 'version.txt'), $SolarisVersion, [System.Text.UTF8Encoding]::new($false))

# 3) Install bundled drivers (SudoVDA Virtual Display + VHF DualSense Gamepad)
$rebootNeeded = $false
if (-not $SkipDrivers) {
    $sudovda = Join-Path $InstallDir 'drivers\sudovda\install.ps1'
    if (Test-Path $sudovda) {
        Write-Step 'Instalando driver de Tela Virtual (SudoVDA)...'
        try {
            $out = & $sudovda 2>&1 | Out-String
            Write-Host $out.Trim()
            if ($out -match 'reboot is required|reinici') {
                $rebootNeeded = $true
            }
        } catch {
            Write-Warning "Falha ao instalar SudoVDA: $_"
        }
    }

    $vhfInf = Join-Path $InstallDir 'drivers\vhf-gamepad\driver\VibeshineVhfGamepad.inf'
    $vhfScript = Join-Path $InstallDir 'drivers\vhf-gamepad\install.ps1'
    $vhfLock = Join-Path $InstallDir 'drivers\vhf-gamepad\release-lock.json'
    if ((Test-Path $vhfScript) -and (Test-Path $vhfInf)) {
        Write-Step 'Instalando driver DualSense nativo (VHF Gamepad)...'
        try {
            $thumb = ''
            if (Test-Path $vhfLock) {
                $lockObj = Get-Content $vhfLock -Raw | ConvertFrom-Json
                if ($lockObj.catalog_signer_thumbprint) {
                    $thumb = "$($lockObj.catalog_signer_thumbprint)".Trim()
                }
            }
            if ($thumb) {
                & $vhfScript -AllowLocalTestCertificate 1 -AllowLocalGamepadCertificateTrust 1 -ConsentCertificateThumbprint $thumb
            } else {
                & $vhfScript
            }
        } catch {
            Write-Warning "Falha ao instalar driver VHF DualSense: $_"
        }
    } else {
        Write-Warning 'Driver VHF DualSense completo nao encontrado neste pacote; seguindo com gamepad = auto.'
    }
}

# 4) Install/Configure RTSS 7.3.7 (no OSD, Limit=0 outside streaming, no Windows autostart)
$rtssDir = @(
    'C:\Program Files (x86)\RivaTuner Statistics Server',
    'C:\Program Files\RivaTuner Statistics Server'
) | Where-Object { Test-Path (Join-Path $_ 'RTSS.exe') } | Select-Object -First 1

if (-not $SkipRtss -and -not $rtssDir) {
    Write-Step 'Baixando e instalando RivaTuner Statistics Server 7.3.7 (somente limitador, sem OSD)...'
    $tmpDir = Join-Path $env:TEMP ('solaris_rtss_' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null
    try {
        $zip = Join-Path $tmpDir 'RTSSSetup737Build28314.zip'
        & curl.exe -fSL --retry 2 -A 'Mozilla/5.0' "$RtssUrl" -o "$zip"
        if ($LASTEXITCODE -ne 0) {
            throw 'Falha ao baixar RTSS 7.3.7.'
        }
        $actualHash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($actualHash -ne $RtssSha256) {
            throw "SHA-256 invalido para RTSS 7.3.7: $actualHash"
        }
        Expand-Archive -Path $zip -DestinationPath $tmpDir -Force
        $exe = Join-Path $tmpDir 'RTSSSetup737.exe'
        if (-not (Test-Path $exe)) {
            $exe = Get-ChildItem $tmpDir -Filter '*.exe' | Select-Object -First 1 -ExpandProperty FullName
        }
        $proc = Start-Process -FilePath $exe -ArgumentList '/S' -Wait -PassThru
        if ($proc.ExitCode -ne 0) {
            throw "Instalador do RTSS retornou codigo $($proc.ExitCode)"
        }
        Start-Sleep -Seconds 2
    } catch {
        Write-Warning "Nao foi possivel instalar RTSS automaticamente: $_"
    } finally {
        Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    $rtssDir = @(
        'C:\Program Files (x86)\RivaTuner Statistics Server',
        'C:\Program Files\RivaTuner Statistics Server'
    ) | Where-Object { Test-Path (Join-Path $_ 'RTSS.exe') } | Select-Object -First 1
}

if ($rtssDir) {
    Write-Step 'Configurando RTSS sem overlay (EnableOSD=0, ShowOwnStatistics=0, Limit=0 fora do stream)...'
    Get-Process RTSS, RTSS64, EncoderServer, EncoderServer64 -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    $globalProf = Join-Path $rtssDir 'Profiles\Global'
    New-Item -ItemType Directory -Force -Path (Split-Path $globalProf) | Out-Null
    if (Test-Path $globalProf) {
        $text = Get-Content $globalProf -Raw
        foreach ($pair in @(@('EnableOSD', '0'), @('ShowOwnStatistics', '0'), @('EnableStat', '0'))) {
            $k = $pair[0]
            $v = $pair[1]
            if ($text -match "(?m)^$k\s*=") {
                $text = $text -replace "(?m)^$k\s*=.*", "$k=$v"
            } elseif ($text -match '(?m)^\[OSD\]') {
                $text = $text -replace '(?m)^\[OSD\]\r?\n', "[OSD]`r`n$k=$v`r`n"
            } else {
                $text = $text.TrimEnd() + "`r`n`r`n[OSD]`r`n$k=$v`r`n"
            }
        }
        if ($text -match '(?m)^Limit\s*=') {
            $text = $text -replace '(?m)^Limit\s*=.*', 'Limit=0'
        }
        [System.IO.File]::WriteAllText($globalProf, $text, [System.Text.UTF8Encoding]::new($false))
    } else {
        $content = @(
            '[OSD]'
            'EnableOSD=0'
            'ShowOwnStatistics=0'
            'EnableStat=0'
            '[Framerate]'
            'Limit=0'
            'LimitDenominator=1'
            'SyncLimiter=1'
            ''
        ) -join "`r`n"
        [System.IO.File]::WriteAllText($globalProf, $content, [System.Text.UTF8Encoding]::new($false))
    }

    foreach ($rp in @('HKCU:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run')) {
        if (Test-Path $rp) {
            (Get-ItemProperty $rp).PSObject.Properties |
                Where-Object { $_.Name -notlike 'PS*' -and ($_.Name -match 'RTSS|RivaTuner' -or "$($_.Value)" -match 'RTSS\.exe') } |
                ForEach-Object { Remove-ItemProperty -Path $rp -Name $_.Name -ErrorAction SilentlyContinue }
        }
    }
}

# 5) Write zero-delay solaris.conf (preserving existing user keys)
Write-Step 'Aplicando configuracao zero delay no solaris.conf...'
$confPath = Join-Path $InstallDir 'config\solaris.conf'
if (Test-Path $confPath) {
    Copy-Item $confPath "$confPath.bak" -Force
}

$gpus = (Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name) -join ' '
$hasAmd = $gpus -match 'AMD|Radeon'
$hasVhfInf = Test-Path (Join-Path $InstallDir 'drivers\vhf-gamepad\driver\VibeshineVhfGamepad.inf')

$cfg = [ordered]@{
    'locale' = 'pt_BR'
    'remote_monitor_mute_audio' = 'true'
    'origin_web_ui_allowed' = 'lan'
    'system_tray' = 'disabled'
    'wgc_direct_encoder_input' = 'true'
    'frame_limiter_auto_virtual_framegen' = 'vrr'
    'frame_limiter_enable' = if ($rtssDir) { 'true' } else { 'false' }
    'frame_limiter_provider' = 'rtss'
    'frame_limiter_fps_limit' = '0'
    'rtss_frame_limit_type' = 'front edge sync'
    'gamepad' = if ($hasVhfInf) { 'vhf' } else { 'auto' }
}

if ($hasAmd) {
    $cfg['amd_quality'] = 'balanced'
    $cfg['amd_usage'] = 'ultralowlatency'
    $cfg['amd_preanalysis'] = 'false'
    $cfg['amd_lowlatency_mode'] = 'enabled'
    $cfg['amd_input_queue_size'] = '1'
    $cfg['amd_av1_latency_mode'] = 'lowest'
}

$lines = [System.Collections.Generic.List[string]]::new()
if (Test-Path $confPath) {
    foreach ($l in (Get-Content $confPath)) {
        $skip = $false
        foreach ($k in $cfg.Keys) {
            if ($l -match "^\s*$([regex]::Escape($k))\s*=") {
                $skip = $true
                break
            }
        }
        if (-not $skip) {
            $lines.Add($l)
        }
    }
}
while ($lines.Count -gt 0 -and [string]::IsNullOrWhiteSpace($lines[$lines.Count - 1])) {
    $lines.RemoveAt($lines.Count - 1)
}
if ($lines.Count -gt 0) {
    $lines.Add('')
}
foreach ($k in $cfg.Keys) {
    $lines.Add("$k = $($cfg[$k])")
}
[System.IO.File]::WriteAllLines($confPath, $lines, [System.Text.UTF8Encoding]::new($false))

# 6) Firewall + SolarisService + Autostart
Write-Step 'Configurando Firewall e servico SolarisService (em segundo plano)...'
$scriptsDir = Join-Path $InstallDir 'scripts'
$fwBat = Join-Path $scriptsDir 'add-firewall-rule.bat'
$svcBat = Join-Path $scriptsDir 'install-service.bat'
$autoBat = Join-Path $scriptsDir 'autostart-service.bat'
if (Test-Path $fwBat) { cmd /c "`"$fwBat`"" | Out-Null }
if (Test-Path $svcBat) { cmd /c "`"$svcBat`"" | Out-Null }
if (Test-Path $autoBat) { cmd /c "`"$autoBat`"" | Out-Null }

try {
    Restart-Service SolarisService -Force -ErrorAction SilentlyContinue
} catch {
    Start-Service SolarisService -ErrorAction SilentlyContinue
}
Start-Sleep -Seconds 3

# 6b) Register and start the orange Solaris tray icon helper (solaris-net-helper.exe)
$trayExe = Join-Path $InstallDir 'tools\solaris-net-helper.exe'
if (Test-Path $trayExe) {
    Write-Step 'Ativando icone do Solaris na barra de tarefas...'
    try {
        Set-ItemProperty -Path 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Solaris' -Value "`"$trayExe`""
        Start-Process -FilePath $trayExe -WorkingDirectory $InstallDir
    } catch {
        Write-Warning "Nao foi possivel iniciar o icone na barra de tarefas: $_"
    }
}

# 7) Create Desktop and Start Menu shortcuts
Write-Step 'Criando atalhos do Solaris...'
try {
    $desktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
    $startMenu = Join-Path ([Environment]::GetFolderPath('CommonPrograms')) 'Solaris'
    New-Item -ItemType Directory -Force -Path $startMenu | Out-Null

    $urlContent = @(
        '[InternetShortcut]'
        'URL=https://localhost:47990/'
        "IconFile=$(Join-Path $InstallDir 'solaris.ico')"
        'IconIndex=0'
        ''
    ) -join "`r`n"
    [System.IO.File]::WriteAllText((Join-Path $desktop 'Solaris (WebUI).url'), $urlContent, [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText((Join-Path $startMenu 'Solaris (WebUI).url'), $urlContent, [System.Text.UTF8Encoding]::new($false))

    $ws = New-Object -ComObject WScript.Shell
    $updLnk = $ws.CreateShortcut((Join-Path $startMenu 'Atualizar Solaris.lnk'))
    $updLnk.TargetPath = Join-Path $InstallDir 'Atualizar-Solaris.bat'
    $updLnk.WorkingDirectory = $InstallDir
    $updLnk.IconLocation = Join-Path $InstallDir 'solaris.ico'
    $updLnk.Save()
} catch {
    Write-Warning "Nao foi possivel criar atalhos: $_"
}

$svcInfo = Get-Service SolarisService -ErrorAction SilentlyContinue
Write-Host ""
Write-Host "=====================================================" -ForegroundColor Green
Write-Host "   Solaris $SolarisVersion instalado com sucesso!" -ForegroundColor Green
Write-Host "=====================================================" -ForegroundColor Green
Write-Host "Pasta       : $InstallDir"
Write-Host "Servico     : SolarisService ($($svcInfo.Status) / $($svcInfo.StartType))"
Write-Host "Painel Web  : https://localhost:47990/"
Write-Host "Atualizador : $InstallDir\Atualizar-Solaris.bat"
if ($hasAmd) {
    Write-Host "Perfil GPU  : AMD AMF ultra baixa latencia + VRR 1000 Hz + WGC direto" -ForegroundColor Cyan
}
if ($rtssDir) {
    Write-Host "RTSS        : Configurado sem OSD (trava automatica por client)" -ForegroundColor Cyan
}
if ($rebootNeeded) {
    Write-Host ""
    Write-Host "[ATENCAO] Reinicie este PC para finalizar a instalacao da Tela Virtual (SudoVDA)." -ForegroundColor Yellow
}

<#
.SYNOPSIS
    Pós-instalação do Windows (winget + Chocolatey + tweaks), e aplicação dos dotfiles, sem perguntas.

.DESCRIPTION
    Rode num PowerShell NORMAL (sem admin). O script tem duas fases:
      1. Admin: abre uma segunda janela elevada (um único UAC) para o que é instalado na máquina.
      2. Usuário: continua sem elevação para apps que recusam admin (ex.: Spotify), Scoop, Git e dotfiles.

.PARAMETER InstallWsl
    Habilita o WSL2 e instala o Arch Linux (wsl --install archlinux).
    Depois, dentro do Arch: ./install.sh --profile wsl

.PARAMETER SkipTweaks
    Não aplica os ajustes de sistema (extensões, tema escuro, busca, Photo Viewer).

.PARAMETER SkipUpgrade
    Não roda 'winget upgrade --all' no final.

.EXAMPLE
    .\post-install.ps1 -InstallWsl
#>
[CmdletBinding()]
param(
    [switch]$InstallWsl,
    [switch]$SkipTweaks,
    [switch]$SkipUpgrade,
    [string]$GitUserName,
    [string]$GitUserEmail,
    [string]$DotfilesPath = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'dotfiles'),
    [string]$DotfilesRepoUrl = 'https://github.com/tomas-barros1/dotfiles',
    [string[]]$PowerShellModules = @('PSReadLine', 'PSFzf', 'CompletionPredictor'),

    # Uso interno: o próprio script se reabre elevado com estes parâmetros
    [switch]$AdminPhase,
    [string]$FailureFile
)

$logFile = "$env:USERPROFILE\postinstall_log.txt"
$script:Failed = New-Object System.Collections.Generic.List[string]

# Códigos do winget que significam "nada a fazer" (já instalado / sem atualização)
# e -1978334967 (instalado, mas pede reinício)
$WingetOkCodes = @(0, -1978335189, -1978335135, -1978334967)
# Códigos do choco: 0 = ok; 1641 e 3010 = ok, mas pede reinício
$ChocoOkCodes = @(0, 1641, 3010)

function Log {
    param([string]$msg)
    $time = Get-Date -Format "HH:mm:ss"
    Write-Host "$time - $msg"
    Add-Content -Path $logFile -Value "$time - $msg" -Encoding UTF8
}

function Add-Failure {
    param([string]$item)
    $script:Failed.Add($item)
}

function Install-Winget {
    param(
        [Parameter(Mandatory)][string]$Id,
        [ValidateSet('user', 'machine')][string]$Scope
    )
    Log "Instalando (winget): $Id"
    $wingetArgs = @('install', '--id', $Id, '-e', '--source', 'winget',
        '--accept-source-agreements', '--accept-package-agreements')
    if ($Scope) { $wingetArgs += @('--scope', $Scope) }
    winget @wingetArgs
    if ($WingetOkCodes -notcontains $LASTEXITCODE) {
        Log "FALHOU (winget $Id): código $LASTEXITCODE"
        Add-Failure "winget:$Id"
    }
}

function Install-Choco {
    param([Parameter(Mandatory)][string]$Id)
    if (-not (Get-Command choco -ErrorAction SilentlyContinue)) {
        Log "FALHOU (choco $Id): Chocolatey indisponível"
        Add-Failure "choco:$Id"
        return
    }
    Log "Instalando (choco): $Id"
    choco install $Id -y
    if ($ChocoOkCodes -notcontains $LASTEXITCODE) {
        Log "FALHOU (choco $Id): código $LASTEXITCODE"
        Add-Failure "choco:$Id"
    }
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Refresh-Env {
    $machine = [System.Environment]::GetEnvironmentVariable("Path", "Machine")
    $user    = [System.Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path = "$machine;$user"
}

function Ensure-Winget {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Log "winget já instalado: $(winget --version)"
        return
    }

    Log "winget não encontrado. Instalando dependências e o pacote..."

    try {
        $tmp = "$env:TEMP\winget-install"
        New-Item -ItemType Directory -Path $tmp -Force | Out-Null

        $vclibsUrl   = "https://aka.ms/Microsoft.VCLibs.x64.14.00.Desktop.appx"
        $xamlAppxUrl = "https://github.com/microsoft/microsoft-ui-xaml/releases/download/v2.8.6/Microsoft.UI.Xaml.2.8.x64.appx"

        Invoke-WebRequest -Uri $vclibsUrl -OutFile "$tmp\vclibs.appx" -UseBasicParsing -ErrorAction Stop
        Invoke-WebRequest -Uri $xamlAppxUrl -OutFile "$tmp\xaml.appx" -UseBasicParsing -ErrorAction Stop

        $releases = Invoke-RestMethod -Uri "https://api.github.com/repos/microsoft/winget-cli/releases/latest" -ErrorAction Stop
        $msixUrl  = ($releases.assets | Where-Object { $_.name -like "*.msixbundle" }).browser_download_url
        if (-not $msixUrl) { throw "Não encontrei o .msixbundle no release do winget." }

        $msixPath = "$tmp\winget.msixbundle"
        Invoke-WebRequest -Uri $msixUrl -OutFile $msixPath -UseBasicParsing -ErrorAction Stop

        Add-AppxPackage -Path "$tmp\vclibs.appx" -ErrorAction Stop
        Add-AppxPackage -Path "$tmp\xaml.appx" -ErrorAction Stop
        Add-AppxPackage -Path $msixPath -ErrorAction Stop

        Refresh-Env

        if (Get-Command winget -ErrorAction SilentlyContinue) {
            Log "winget instalado com sucesso: $(winget --version)"
        } else {
            Log "AVISO: winget instalado mas não reconhecido nesta sessão. Reabra o PowerShell e rode de novo."
            exit 1
        }
    }
    catch {
        Log "ERRO ao instalar winget: $($_.Exception.Message)"
        exit 1
    }
}

function Ensure-Scoop {
    if (Get-Command scoop -ErrorAction SilentlyContinue) {
        Log "Scoop já instalado: $(scoop --version)"
        return
    }

    Log "Scoop não encontrado. Instalando..."

    try {
        # Com -ExecutionPolicy Bypass na sessão, o cmdlet grava o valor mas acusa erro de precedência
        try { Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force -ErrorAction Stop } catch { }
        Invoke-Expression (Invoke-RestMethod -Uri 'https://get.scoop.sh' -UseBasicParsing)

        Refresh-Env

        if (Get-Command scoop -ErrorAction SilentlyContinue) {
            Log "Scoop instalado com sucesso: $(scoop --version)"
        } else {
            Log "AVISO: scoop instalado mas não reconhecido nesta sessão."
            Add-Failure "scoop:indisponivel"
        }
    }
    catch {
        Log "ERRO ao instalar Scoop: $($_.Exception.Message)"
        Add-Failure "scoop:instalacao"
    }
}

function Ensure-Choco {
    if (Get-Command choco -ErrorAction SilentlyContinue) {
        Log "Chocolatey já instalado: $(choco --version)"
        return
    }

    Log "Chocolatey não encontrado. Instalando..."

    try {
        Set-ExecutionPolicy Bypass -Scope Process -Force
        [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor 3072
        Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))

        Refresh-Env

        if (Get-Command choco -ErrorAction SilentlyContinue) {
            Log "Chocolatey instalado com sucesso: $(choco --version)"
        } else {
            Log "AVISO: choco instalado mas não reconhecido nesta sessão."
            Add-Failure "choco:indisponivel"
        }
    }
    catch {
        Log "ERRO ao instalar Chocolatey: $($_.Exception.Message)"
        Add-Failure "choco:instalacao"
    }
}

function Set-RegValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$Value,
        [string]$Type = 'DWord'
    )
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type $Type
}

function Restore-PhotoViewer {
    Log "Restaurando Windows Photo Viewer..."

    $regFile = Join-Path $PSScriptRoot "Restore_Windows_Photo_Viewer_CURRENT_USER.reg"

    if (Test-Path $regFile) {
        # reg.exe não pede elevação (o regedit pede); o arquivo só mexe em HKCU
        reg.exe import $regFile 2>$null
        if ($LASTEXITCODE -eq 0) {
            Log "Windows Photo Viewer restaurado. Associe as extensões em 'Aplicativos padrão' se necessário."
        } else {
            Log "FALHOU ao importar o .reg do Photo Viewer: código $LASTEXITCODE"
            Add-Failure "tweaks:photo-viewer"
        }
    } else {
        Log "AVISO: arquivo .reg não encontrado em $regFile. Pulando restauração do Photo Viewer."
    }
}

function Set-SystemTweaks {
    Log "Aplicando ajustes do sistema (usuário atual)..."
    try {
        $advanced = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
        Set-RegValue $advanced "HideFileExt" 0      # mostrar extensões
        Set-RegValue $advanced "Hidden" 1           # mostrar arquivos ocultos

        $theme = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"
        Set-RegValue $theme "AppsUseLightTheme" 0   # tema escuro (apps)
        Set-RegValue $theme "SystemUsesLightTheme" 0 # tema escuro (sistema)

        Log "Ajustes aplicados. Faça logoff/login (ou reinicie o Explorer) para ver tudo."
    }
    catch {
        Log "ERRO nos ajustes do sistema: $($_.Exception.Message)"
        Add-Failure "tweaks"
    }

    Restore-PhotoViewer
}

# HKCU\Software\Policies só aceita escrita de administradores
function Disable-WebSearch {
    try {
        Set-RegValue "HKCU:\Software\Policies\Microsoft\Windows\Explorer" "DisableSearchBoxSuggestions" 1
        Log "Sugestões da web (Bing) desativadas na busca do menu Iniciar."
    }
    catch {
        Log "ERRO ao desativar sugestões da web: $($_.Exception.Message)"
        Add-Failure "tweaks:busca"
    }
}

function Install-WslArch {
    Log "Habilitando WSL2..."
    wsl --install --no-distribution
    if ($LASTEXITCODE -ne 0) {
        Log "AVISO: wsl --install retornou $LASTEXITCODE (pode exigir reinício do Windows)."
        Add-Failure "wsl:install"
    }

    Log "Instalando o Arch Linux no WSL..."
    wsl --install archlinux --no-launch
    if ($LASTEXITCODE -ne 0) {
        Log "AVISO: não foi possível instalar o Arch agora. Reinicie o Windows e rode: wsl --install archlinux"
        Add-Failure "wsl:archlinux"
    }
}

# Nome e email ficam em ~/.gitconfig.local (incluído pelo .gitconfig dos dotfiles).
# Roda antes de copiar os dotfiles, para preservar a identidade que já existe.
function Configure-Git {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) { return } # falha registrada em Configure-Dotfiles

    $identityFile = "$env:USERPROFILE\.gitconfig.local"
    foreach ($option in @(@('user.name', $GitUserName), @('user.email', $GitUserEmail))) {
        $key, $value = $option
        $saved = git config --file $identityFile --get $key
        if (-not $value -and -not $saved) { $value = git config --global --get $key }
        if ($value) {
            git config --file $identityFile $key $value
            if ($LASTEXITCODE -ne 0) {
                Log "ERRO ao configurar $key"
                Add-Failure "git:config"
            }
        } elseif (-not $saved) {
            Log "AVISO: $key do Git não definido. Rode: git config --file `"$identityFile`" $key `"...`""
        }
    }
}

# Copia um arquivo, ou o conteúdo de uma pasta, para o destino. Só mexe no que mudou,
# guarda o arquivo anterior como .bak.<data> e não apaga o que existe só no destino.
function Copy-Config {
    param(
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string]$Target
    )
    if (-not (Test-Path -LiteralPath $Source)) {
        Log "AVISO: não existe nos dotfiles: $Source"
        Add-Failure "dotfiles:$(Split-Path $Source -Leaf)"
        return
    }

    try {
        $root = Get-Item -LiteralPath $Source -Force
        $files = if ($root.PSIsContainer) { Get-ChildItem -LiteralPath $root.FullName -Recurse -File -Force } else { $root }
        $changed = 0
        foreach ($file in $files) {
            $dest = if ($root.PSIsContainer) { Join-Path $Target $file.FullName.Substring($root.FullName.Length + 1) } else { $Target }
            if (Test-Path -LiteralPath $dest) {
                if ((Get-FileHash -LiteralPath $dest).Hash -eq (Get-FileHash -LiteralPath $file.FullName).Hash) { continue }
                Copy-Item -LiteralPath $dest -Destination "$dest.bak.$(Get-Date -Format 'yyyyMMddHHmmss')" -Force -ErrorAction Stop
            }
            New-Item -ItemType Directory -Path (Split-Path $dest) -Force -ErrorAction Stop | Out-Null
            Copy-Item -LiteralPath $file.FullName -Destination $dest -Force -ErrorAction Stop
            $changed++
        }
        Log "  OK: $Target ($changed arquivo(s) copiado(s))"
    }
    catch {
        Log "ERRO ao copiar para ${Target}: $($_.Exception.Message)"
        Add-Failure "dotfiles:$(Split-Path $Source -Leaf)"
    }
}

function Configure-Dotfiles {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Log "FALHOU: git não encontrado no PATH. Dotfiles não aplicados."
        Add-Failure "dotfiles:git"
        return
    }

    if (Test-Path (Join-Path $DotfilesPath '.git')) {
        Log "Atualizando dotfiles em $DotfilesPath..."
        git -C $DotfilesPath pull --ff-only
        if ($LASTEXITCODE -ne 0) {
            Log "AVISO: git pull falhou; usando a versão local dos dotfiles."
            Add-Failure "dotfiles:pull"
        }
    } else {
        Log "Clonando $DotfilesRepoUrl em $DotfilesPath..."
        git clone $DotfilesRepoUrl $DotfilesPath
        if ($LASTEXITCODE -ne 0) {
            Log "FALHOU ao clonar dotfiles: código $LASTEXITCODE"
            Add-Failure "dotfiles:clone"
            return
        }
    }

    Log "Copiando configurações para os caminhos do Windows..."

    # O perfil do PowerShell 7 fica em Documentos, que pode estar redirecionado (ex.: OneDrive)
    $psProfile = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'
    $packages = Join-Path $env:LOCALAPPDATA 'Packages'

    $map = @(
        @('power-shell7\Microsoft.PowerShell_profile.ps1', $psProfile),
        @('git\.gitconfig', "$env:USERPROFILE\.gitconfig"),
        @('starship\.config\starship.toml', "$env:USERPROFILE\.config\starship.toml"),
        @('lazygit\.config\lazygit', "$env:LOCALAPPDATA\lazygit"),
        @('opencode\.config\opencode', "$env:USERPROFILE\.config\opencode"),
        @('agents\.agents', "$env:USERPROFILE\.agents"),
        @('astro-nvim\.config\nvim', "$env:LOCALAPPDATA\nvim"),
        @('zed\.config\zed', "$env:APPDATA\Zed"),
        @('windows-terminal.json', "$packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json")
    )
    # O Terminal estável vem com o Windows 11: usa a mesma config se existir
    $stableTerminal = "$packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe"
    if (Test-Path $stableTerminal) {
        $map += , @('windows-terminal.json', "$stableTerminal\LocalState\settings.json")
    }

    foreach ($entry in $map) {
        Copy-Config -Source (Join-Path $DotfilesPath $entry[0]) -Target $entry[1]
    }
}

function Install-ScoopApps {
    if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) { return } # falha já registrada em Ensure-Scoop

    scoop bucket add versions
    scoop bucket add akitaonrails https://github.com/akitaonrails/scoop-bucket

    $scoopRoot = if ($env:SCOOP) { $env:SCOOP } else { "$env:USERPROFILE\scoop" }
    foreach ($app in @('scoop-search', 'versions/odin-nightly', 'akitaonrails/ai-memory')) {
        Log "Instalando (scoop): $app"
        scoop install $app
        # O código de saída do scoop não é confiável; confere se o app existe
        if (-not (Test-Path "$scoopRoot\apps\$(Split-Path $app -Leaf)\current")) {
            Log "FALHOU (scoop $app)"
            Add-Failure "scoop:$app"
        }
    }
}

# Só a família "JetBrainsMono Nerd Font" (o pacote do Chocolatey instala 96 variações)
function Install-JetBrainsNerdFont {
    $fontsDir = Join-Path $env:WINDIR 'Fonts'
    if (Test-Path "$fontsDir\JetBrainsMonoNerdFont-Regular.ttf") {
        Log "JetBrainsMono Nerd Font já instalada"
        return
    }

    Log "Instalando JetBrainsMono Nerd Font..."
    $tmp = Join-Path $env:TEMP "jetbrains-nf-$PID"
    try {
        $ProgressPreference = 'SilentlyContinue' # sem isso o download no 5.1 fica muito lento
        New-Item -ItemType Directory -Path $tmp -Force | Out-Null
        Invoke-WebRequest -Uri 'https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip' `
            -OutFile "$tmp\font.zip" -UseBasicParsing -ErrorAction Stop
        Expand-Archive -Path "$tmp\font.zip" -DestinationPath "$tmp\ttf" -Force -ErrorAction Stop

        $fonts = @(Get-ChildItem "$tmp\ttf" -Filter 'JetBrainsMonoNerdFont-*.ttf' -Recurse)
        if ($fonts.Count -eq 0) { throw "nenhuma fonte encontrada no zip" }
        foreach ($font in $fonts) {
            Copy-Item $font.FullName -Destination $fontsDir -Force -ErrorAction Stop
            Set-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts' `
                -Name "$($font.BaseName) (TrueType)" -Value $font.Name -ErrorAction Stop
        }
        Log "JetBrainsMono Nerd Font: $($fonts.Count) arquivos (disponível após novo login)"
    }
    catch {
        Log "ERRO ao instalar JetBrainsMono Nerd Font: $($_.Exception.Message)"
        Add-Failure "fonte:jetbrains-nerd"
    }
    finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Install-PowerShellModule {
    param([string[]]$Modules)

    if ($Modules.Count -eq 0) {
        Log "Nenhum módulo do PowerShell informado. Pulando."
        return
    }

    Log "Instalando módulos do PowerShell 7..."

    # Este script roda no Windows PowerShell 5.1, que instalaria os módulos na pasta dele, não na do 7
    if (-not (Get-Command pwsh -ErrorAction SilentlyContinue)) {
        Log "FALHOU: pwsh (PowerShell 7) não encontrado. Pulando módulos."
        Add-Failure "psmodule:pwsh"
        return
    }

    foreach ($mod in $Modules) {
        Log "  Instalando módulo: $mod"
        $name = $mod -replace "'", "''"
        pwsh -NoProfile -Command "Install-PSResource -Name '$name' -Scope CurrentUser -TrustRepository -ErrorAction Stop"
        if ($LASTEXITCODE -eq 0) {
            Log "  OK: $mod"
        } else {
            Log "  FALHOU ao instalar ${mod}: código $LASTEXITCODE"
            Add-Failure "psmodule:$mod"
        }
    }
}

# ================================
# FASE 1: ADMIN (instaladores de máquina)
# ================================
function Invoke-AdminPhase {
    # DEV
    Install-Winget "Git.Git" -Scope machine
    Install-Winget "Microsoft.VisualStudio.Community"
    Install-Winget "Docker.DockerDesktop"
    Install-Winget "Neovim.Neovim"
    Install-Winget "OpenJS.NodeJS.LTS"
    Install-Winget "GoLang.Go"
    Install-Winget "Python.Launcher"
    Install-Winget "GitHub.Copilot"
    Install-Winget "Microsoft.PowerToys" -Scope machine

    # UTIL
    Install-Winget "SumatraPDF.SumatraPDF" -Scope machine
    Install-Winget "dotPDN.PaintDotNet"
    Install-Winget "qBittorrent.qBittorrent"
    Install-Winget "7zip.7zip"
    Install-Winget "VideoLAN.VLC"
    Install-Winget "Notepad++.Notepad++"
    Install-Winget "RevoUninstaller.RevoUninstaller"

    # APPS
    Install-Winget "Valve.Steam"
    Install-Winget "Guru3D.Afterburner"
    Install-Winget "Guru3D.RTSS"

    # VISUAL C++ REDISTRIBUTABLES (2005 até 2015-2022)
    Install-Winget "Microsoft.VCRedist.2005.x86"
    Install-Winget "Microsoft.VCRedist.2005.x64"
    Install-Winget "Microsoft.VCRedist.2008.x86"
    Install-Winget "Microsoft.VCRedist.2008.x64"
    Install-Winget "Microsoft.VCRedist.2010.x86"
    Install-Winget "Microsoft.VCRedist.2010.x64"
    Install-Winget "Microsoft.VCRedist.2012.x86"
    Install-Winget "Microsoft.VCRedist.2012.x64"
    Install-Winget "Microsoft.VCRedist.2013.x86"
    Install-Winget "Microsoft.VCRedist.2013.x64"
    Install-Winget "Microsoft.VCRedist.2015+.x86"
    Install-Winget "Microsoft.VCRedist.2015+.x64"

    # FONTES
    Ensure-Choco
    Install-Choco "nerd-fonts-CascadiaCode"
    Install-JetBrainsNerdFont

    if (-not $SkipTweaks) { Disable-WebSearch }
    if ($InstallWsl) { Install-WslArch }

    if (-not $SkipUpgrade) {
        Log "Atualizando pacotes de máquina..."
        winget upgrade --all --scope machine --accept-source-agreements --accept-package-agreements
    }
}

# ================================
# FASE 2: USUÁRIO (sem elevação)
# ================================
function Invoke-UserPhase {
    # DEV
    Install-Winget "Yaak.app"
    Install-Winget "Rustlang.Rustup"
    Install-Winget "Python.Python.3.14" -Scope user
    Install-Winget "Gyan.FFmpeg"
    Install-Winget "DenoLand.Deno"
    Install-Winget "zig.zig"
    Install-Winget "Google.PlatformTools"
    Install-Winget "Microsoft.VisualStudioCode" -Scope user
    Install-Winget "ZedIndustries.Zed"

    # IA
    Install-Winget "Anthropic.Claude"
    Install-Winget "Anomaly.OpenCode"
    Install-Winget "EarendilWorks.pi"
    Install-Winget "rtk-ai.rtk"

    # TERMINAL / SHELL
    Install-Winget "Microsoft.WindowsTerminal.Preview"
    Install-Winget "Microsoft.PowerShell"
    Install-Winget "Starship.Starship" -Scope user
    Install-Winget "junegunn.fzf" -Scope user
    Install-Winget "ajeetdsouza.zoxide"
    Install-Winget "sharkdp.bat"
    Install-Winget "dandavison.delta"
    Install-Winget "BurntSushi.ripgrep.MSVC"
    Install-Winget "sharkdp.fd"
    Install-Winget "eza-community.eza"
    Install-Winget "JesseDuffield.lazygit"
    Install-Winget "JesseDuffield.Lazydocker"
    Install-Winget "Hanselman.WingetTUI"

    # UTIL / APPS (o Spotify recusa instalação como admin)
    Install-Winget "flux.flux"
    Install-Winget "cjpais.Handy" -Scope user
    Install-Winget "yt-dlp.yt-dlp"
    Install-Winget "Spotify.Spotify"
    Install-Winget "crmne.Spotifast"
    Install-Winget "ppy.osu"
    Install-Winget "ImputNet.Helium" -Scope user
    Install-Winget "Microsoft.VCLibs.14"
    Install-Winget "Microsoft.VCLibs.Desktop.14"

    # CONFIGURAÇÃO
    Refresh-Env
    Ensure-Scoop
    Install-ScoopApps
    Configure-Git
    Configure-Dotfiles
    Install-PowerShellModule -Modules $PowerShellModules

    if (-not $SkipTweaks) { Set-SystemTweaks }

    if (-not $SkipUpgrade) {
        Log "Atualizando pacotes do usuário..."
        winget upgrade --all --scope user --accept-source-agreements --accept-package-agreements
    }
}

# Abre a fase admin numa janela elevada, espera terminar e recolhe as falhas dela
function Start-AdminPhase {
    $resultFile = Join-Path $env:TEMP "post-install-falhas-$PID.txt"
    $argLine = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -AdminPhase -FailureFile `"$resultFile`""
    if ($InstallWsl) { $argLine += ' -InstallWsl' }
    if ($SkipTweaks) { $argLine += ' -SkipTweaks' }
    if ($SkipUpgrade) { $argLine += ' -SkipUpgrade' }

    Log "Abrindo a fase de administrador em outra janela (aceite o UAC)..."
    try {
        $proc = Start-Process powershell.exe -Verb RunAs -ArgumentList $argLine -PassThru -ErrorAction Stop
        # Não usar -Wait: ele também espera apps que os instaladores deixam abertos
        $proc.WaitForExit()
    }
    catch {
        Log "FALHOU: fase de administrador não iniciou ($($_.Exception.Message))"
        Add-Failure "admin:nao-iniciou"
        return
    }

    if (Test-Path $resultFile) {
        Get-Content $resultFile -Encoding UTF8 | Where-Object { $_ } | ForEach-Object { Add-Failure $_ }
        Remove-Item $resultFile -Force
    } else {
        Log "FALHOU: a janela de administrador fechou antes de terminar."
        Add-Failure "admin:interrompida"
    }
    Refresh-Env
}

# ================================
# INÍCIO
# ================================
if ($AdminPhase) {
    if (-not (Test-Admin)) {
        Write-Host "-AdminPhase é de uso interno e precisa de elevação." -ForegroundColor Red
        exit 1
    }
    Log "=== FASE ADMIN ==="
    Invoke-AdminPhase
    Set-Content -Path $FailureFile -Value $script:Failed -Encoding UTF8
    exit 0
}

if (Test-Admin) {
    Write-Host "Rode num PowerShell normal, SEM admin. O script pede elevação sozinho quando precisa (apps como o Spotify recusam instalar elevados)." -ForegroundColor Red
    exit 1
}

Log "=== INICIANDO SETUP ==="
Ensure-Winget
Start-AdminPhase
Log "=== FASE USUÁRIO ==="
Invoke-UserPhase

if ($script:Failed.Count -gt 0) {
    Log "=== FINALIZADO COM FALHAS ($($script:Failed.Count)) ==="
    foreach ($item in $script:Failed) { Log "  - $item" }
} else {
    Log "=== FINALIZADO SEM FALHAS ==="
}
Write-Host "Acabou! Log em: $logFile"

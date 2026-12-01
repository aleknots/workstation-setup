#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Installs PowerShell 7 with the DevOps/SRE tools, the oh-my-posh theme and the profile.

.DESCRIPTION
    PowerShell-only part of the windows-11 setup: no Windows features, WSL, Docker
    Desktop, apps or debloat. It can be started from the Windows PowerShell 5.1 that
    ships with Windows; in that case it installs PowerShell 7 x64 and relaunches itself
    there to continue.

    - PowerShell 7, Windows Terminal and the terminal tools (fzf, zoxide, eza, bat...)
    - The DevOps/SRE and Kubernetes CLIs of the windows-11 setup, plus kubeseal and
      Argo Rollouts from GitHub Releases
    - oh-my-posh, the MesloLGM Nerd Font and the pixelrobots-az-custom theme
    - PowerShell modules, global git settings and Windows Terminal (default profile + font)
    - The profile in %USERPROFILE%\.config\powershell (local folder, outside OneDrive)

.PARAMETER Prompt
    Native (default): the profile draws the prompt itself, with the same look as the
    theme and about 0.5 s faster per prompt. OhMyPosh: oh-my-posh draws the prompt with
    the theme. The choice is stored in profile.local.ps1.

.PARAMETER UpgradeAll
    At the end, also updates every application with `winget upgrade --all`.

.PARAMETER SkipProfile
    Does not deploy the profile and the theme.

.PARAMETER RemoveX86
    Removes the 32-bit PowerShell 7, if present.

.EXAMPLE
    # In a Windows PowerShell (or PowerShell 7) opened as Administrator, in the script folder:
    powershell -ExecutionPolicy Bypass -File .\setup-powershell.ps1
    powershell -ExecutionPolicy Bypass -File .\setup-powershell.ps1 -Prompt OhMyPosh

.NOTES
    Microsoft.PowerShell_profile.ps1 and pixelrobots-az-custom.omp.json must be in the
    same folder.

    Script developed by Aleon Chagas
#>
[CmdletBinding()]
param(
    [ValidateSet('Native', 'OhMyPosh')]
    [string]$Prompt = 'Native',
    [switch]$UpgradeAll,
    [switch]$SkipProfile,
    [switch]$RemoveX86
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# Hosts that capture the output instead of being a real console (PowerShell ISE, some
# remote tools) show raw color codes, garble accented characters and cannot answer the
# prompts. In that case reopen the script in a real console window. With the input
# redirected too (scheduler, pipeline) it keeps running here, non-interactively.
# This block must be compatible with Windows PowerShell 5.1.
if ([Environment]::UserInteractive -and [Console]::IsOutputRedirected -and -not [Console]::IsInputRedirected) {
    $relaunch = @('-NoExit', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    foreach ($param in $PSBoundParameters.GetEnumerator()) {
        if ($param.Value -is [switch]) {
            if ($param.Value.IsPresent) { $relaunch += "-$($param.Key)" }
        }
        else {
            $relaunch += "-$($param.Key)", $param.Value
        }
    }
    Write-Host 'Este terminal (ex.: PowerShell ISE) captura a saida do script. O setup continua em uma nova janela do PowerShell.'
    Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList $relaunch
    exit 0
}

# =============================================================================
#  Phase 1 (Windows PowerShell 5.1): installs PowerShell 7 and relaunches this script in it
#  Everything in this block must be compatible with 5.1.
# =============================================================================

if ($PSVersionTable.PSVersion.Major -lt 7) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    # Without this the Windows PowerShell 5.1 console garbles accented characters in messages
    try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
    # In a 32-bit Windows PowerShell, $env:ProgramFiles points to "Program Files (x86)"
    $programFiles = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
    $pwsh = Join-Path $programFiles 'PowerShell\7\pwsh.exe'

    Write-Host "`n==> Instalando o PowerShell 7 (x64)" -ForegroundColor Cyan
    $wingetCode = $null
    if (-not (Test-Path $pwsh) -and (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
        & winget install --id Microsoft.PowerShell --exact --source winget --architecture x64 --silent --scope machine `
            --accept-package-agreements --accept-source-agreements --disable-interactivity | Out-Null
        $wingetCode = '0x{0:X8}' -f $LASTEXITCODE
    }
    # winget may report "already installed" (0x8A150061) because of the Microsoft Store
    # PowerShell, which is not in Program Files; in that case, or on error, install the official MSI.
    if (-not (Test-Path $pwsh)) {
        $reason = if ($wingetCode) { "winget retornou $wingetCode" } else { 'winget indisponivel' }
        Write-Host "  $reason e o pwsh.exe nao esta em Program Files; baixando o MSI oficial do GitHub..." -ForegroundColor Yellow
        try {
            # The "latest release" may have no MSI: from PowerShell 7.7 on only MSIX is shipped, and
            # the MSI remains only in the 7.6 (LTS) line. So look for the newest stable release
            # that still has the x64 MSI. Small pages: Windows PowerShell 5.1 cannot parse
            # very large JSON responses.
            $asset = $null
            $seen = @()
            foreach ($page in 1..8) {
                $releases = Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/PowerShell/PowerShell/releases?per_page=5&page=$page"
                if ($releases -is [string]) { $releases = $releases | ConvertFrom-Json }
                foreach ($release in @($releases)) {
                    if ($release.draft -or $release.prerelease) { continue }
                    $seen += $release.tag_name
                    $asset = $release.assets | Where-Object { $_.name -match '^PowerShell-.*-win-x64\.msi$' } | Select-Object -First 1
                    if ($asset) { break }
                }
                if ($asset) { break }
            }
            if (-not $asset) { throw "MSI x64 nao encontrado nas releases estaveis do PowerShell (vistas: $($seen -join ', '))." }
            $msi = Join-Path $env:TEMP $asset.name
            Write-Host ("  Baixando {0} ({1:N0} MB)..." -f $asset.name, ($asset.size / 1MB))
            # WebClient is much faster than Invoke-WebRequest on Windows PowerShell 5.1
            (New-Object Net.WebClient).DownloadFile($asset.browser_download_url, $msi)
            Write-Host '  Instalando o MSI (leva 1 a 2 minutos, sem janela)...'
            $msiArgs = "/i `"$msi`" /qn ADD_PATH=1 ENABLE_PSREMOTING=0 REGISTER_MANIFEST=1 USE_MU=1 ENABLE_MU=1"
            $process = Start-Process msiexec.exe -ArgumentList $msiArgs -Wait -PassThru
            # 1618: another installation in progress (e.g. Windows Update)
            if ($process.ExitCode -eq 1618) { throw 'outra instalacao esta em andamento (Windows Update?); espere ela terminar e rode de novo' }
            Remove-Item $msi -Force -ErrorAction SilentlyContinue
            # 3010: installed, reboot required
            if ($process.ExitCode -notin 0, 3010) { throw "msiexec retornou $($process.ExitCode)" }
        }
        catch {
            Write-Host "  [!!] MSI: $($_.Exception.Message)" -ForegroundColor Yellow
            Write-Host '  Instale o PowerShell 7 x64 manualmente (https://aka.ms/powershell-release?tag=lts) e rode o setup de novo.' -ForegroundColor Yellow
        }
    }
    if (-not (Test-Path $pwsh)) {
        # Last resort: another PowerShell 7 on the PATH (e.g. the Microsoft Store one),
        # preferably the 64-bit one
        $found = @(Get-Command pwsh.exe -All -ErrorAction SilentlyContinue) |
            Sort-Object { $_.Source -match 'x86' } | Select-Object -First 1
        if (-not $found) { throw 'O PowerShell 7 nao foi instalado. Veja as mensagens acima.' }
        $pwsh = $found.Source
        Write-Host "  [!!] Usando o PowerShell 7 encontrado no PATH: $pwsh" -ForegroundColor Yellow
    }
    Write-Host "  [OK] PowerShell $(& $pwsh -NoProfile -NoLogo -Command '$PSVersionTable.PSVersion.ToString()')" -ForegroundColor Green

    $x86 = Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'PowerShell 7*x86*' }
    foreach ($entry in $x86) {
        if ($RemoveX86) {
            Start-Process msiexec.exe -ArgumentList "/x $($entry.PSChildName) /qn" -Wait
            Write-Host "  [OK] $($entry.DisplayName) removido" -ForegroundColor Green
        }
        else {
            Write-Host "  [!!] $($entry.DisplayName) esta instalado; rode com -RemoveX86 para remove-lo" -ForegroundColor Yellow
        }
    }

    # Downloaded files or files from a share are blocked under RemoteSigned
    Get-ChildItem -Path $PSScriptRoot -File | Unblock-File

    Write-Host "`n==> Continuando o setup no PowerShell 7" -ForegroundColor Cyan
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    foreach ($param in $PSBoundParameters.GetEnumerator()) {
        if ($param.Value -is [switch]) {
            if ($param.Value.IsPresent) { $arguments += "-$($param.Key)" }
        }
        else {
            $arguments += "-$($param.Key)", $param.Value
        }
    }
    & $pwsh @arguments
    exit $LASTEXITCODE
}

# =============================================================================
#  Phase 2 (PowerShell 7): setup
# =============================================================================

if ($PSVersionTable.PSVersion.Major -eq 7 -and $PSVersionTable.PSVersion.Minor -lt 4) {
    throw "Este script precisa do PowerShell 7.4 ou superior (atual: $($PSVersionTable.PSVersion))."
}
[Console]::OutputEncoding = [Text.UTF8Encoding]::new()

# =============================================================================
#  Configuration
# =============================================================================

$OsInfo = Get-CimInstance Win32_OperatingSystem

# Same packages as the windows-11 setup (DevOps, terminal and Kubernetes groups). To skip
# an app, comment its line with a leading #; to install it again, remove the #.
# "Id@version" installs a fixed version and runs winget pin.
$WingetPackages = [ordered]@{
    'Terminal e shell' = @(
        'Microsoft.PowerShell'
        'Microsoft.WindowsTerminal'
        'GitHub.cli'
        'Neovim.Neovim'
        'junegunn.fzf'
        'ajeetdsouza.zoxide'
        'eza-community.eza'
        'BurntSushi.ripgrep.MSVC'
        'sharkdp.fd'
        'sharkdp.bat'
        'dandavison.delta'
        'jqlang.jq'
        'MikeFarah.yq'
        'JanDeDobbeleer.OhMyPosh'                # prompt theme and the Nerd Font
    )
    'Kubernetes' = @(
        'Kubernetes.kubectl'
        'ahmetb.kubectx'
        'ahmetb.kubens'
        'stern.stern'
        'Headlamp.Headlamp'                      # GUI; uses the same kubeconfig
    )
    'DevOps / SRE' = @(
       # 'Anysphere.Cursor'                       # cursoride
       # 'Hashicorp.Vagrant'                      # vagrant
       # 'Microsoft.AzureCLI'                     # azure-cli
       # 'Microsoft.Azure.StorageExplorer'        # microsoftazurestorageexplorer
       # 'SlackTechnologies.Slack'                # slack
       # 'Microsoft.Teams'                        # microsoft-teams-new-bootstrapper
        'Microsoft.VisualStudioCode'             # vscode
        'Google.Antigravity'                     # antigravity
        'Anthropic.ClaudeCode'                   # claude-code
        'Anthropic.Claude'                       # claude (app desktop)
        'Git.Git'                                # git
        'Hashicorp.Terraform'                    # terraform
        # 'Amazon.AWSCLI'                          # awscli
        'argoproj.argocd'                        # argocd-cli
        'Derailed.k9s'                           # k9s
        'Helm.Helm'                              # kubernetes-helm
        #'Bruno.Bruno'                            # bruno (API client)
        #'Microsoft.Azure.Kubelogin'              # login to AKS clusters
        #'Google.CloudSDK'                        # gcloud
        # azurepowershell: it is the Az module, in the $PSModules list
    )
}

$GitHubTools = @(
    @{ Name = 'kubeseal'; Repo = 'bitnami-labs/sealed-secrets'; Asset = '^kubeseal-.*-windows-amd64\.tar\.gz$'; Exe = 'kubeseal.exe' }
    @{ Name = 'kubectl-argo-rollouts'; Repo = 'argoproj/argo-rollouts'; Asset = '^kubectl-argo-rollouts-windows-amd64$' }
)
$GitHubToolsDir = Join-Path $env:ProgramFiles 'DevTools\bin'

$PSModules = @(
    @{ Name = 'PSReadLine' }
    @{ Name = 'Terminal-Icons' }
    @{ Name = 'PSFzf' }
    @{ Name = 'CompletionPredictor' }
    @{ Name = 'Az'; Note = 'é grande, pode levar alguns minutos' }     # azurepowershell
)

$GitGlobalConfig = [ordered]@{
    'init.defaultBranch'     = 'main'
    'pull.rebase'            = 'true'
    'push.autoSetupRemote'   = 'true'
    'fetch.prune'            = 'true'
    'core.longpaths'         = 'true'
    'core.pager'             = 'delta'
    'interactive.diffFilter' = 'delta --color-only'
    'delta.navigate'         = 'true'
    'merge.conflictStyle'    = 'zdiff3'
}

$FontFace          = 'MesloLGM Nerd Font'
$PwshProfileGuid   = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'   # Windows Terminal PowerShell 7 profile
$ProfileFiles      = @('Microsoft.PowerShell_profile.ps1')
$ThemeFiles        = @('pixelrobots-az-custom.omp.json')
# Local folder for the profile and personal scripts. The default PowerShell folder is in
# Documents, which OneDrive usually redirects; this one stays on the local disk only.
$LocalProfileDir   = Join-Path $env:USERPROFILE '.config\powershell'

# winget codes that mean "already installed / nothing to update"
$WingetNoop = @(
    0x8A150061   # APPINSTALLER_CLI_ERROR_PACKAGE_ALREADY_INSTALLED
    0x8A15002B   # APPINSTALLER_CLI_ERROR_UPDATE_NOT_APPLICABLE
)
# Maximum time for each winget install. Some installers (game launchers) open the app
# and never finish; past the limit, the installer is killed and the setup moves on.
$WingetInstallTimeoutMinutes = 20
$WingetTimedOut = -1
$Stamp  = Get-Date -Format 'yyyyMMdd-HHmmss'
$LogDir = Join-Path $env:TEMP "setup-powershell-$Stamp"
$null   = New-Item -ItemType Directory -Path $LogDir -Force
$WingetLog = Join-Path $LogDir 'winget.log'

# =============================================================================
#  UI
# =============================================================================

$Ui = @{
    Accent = $PSStyle.Foreground.FromRgb(0x00, 0x8A, 0xD7)
    Ok     = $PSStyle.Foreground.BrightGreen
    Warn   = $PSStyle.Foreground.BrightYellow
    Fail   = $PSStyle.Foreground.BrightRed
    Dim    = $PSStyle.Foreground.BrightBlack
    Bold   = $PSStyle.Bold
    Reset  = $PSStyle.Reset
}

$script:Results       = [Collections.Generic.List[object]]::new()
$script:Failures      = [Collections.Generic.List[string]]::new()
$script:RebootNeeded  = $false
$script:StepIndex     = 0
$script:StepTitle     = ''
$script:StepWarnings  = 0
$script:StepFailures  = 0

function Write-Banner {
    $lines = @(
        "$($Ui.Bold)PowerShell 7 · SRE/DevOps$($Ui.Reset)$($Ui.Accent)"
        "$($OsInfo.Caption) · build $($OsInfo.BuildNumber) · pwsh $($PSVersionTable.PSVersion)"
        "Prompt $(if ($Prompt -eq 'OhMyPosh') { 'oh-my-posh' } else { 'nativo' }) · tema pixelrobots-az-custom"
        "Usuário $env:USERNAME · logs em $LogDir"
    )
    $width = ($lines | ForEach-Object { ($_ -replace '\e\[[0-9;]*m').Length } | Measure-Object -Maximum).Maximum + 4
    Write-Host ''
    Write-Host "$($Ui.Accent)╭$('─' * $width)╮"
    foreach ($line in $lines) {
        $pad = $width - 2 - ($line -replace '\e\[[0-9;]*m').Length
        Write-Host "│  $line$(' ' * $pad)│"
    }
    Write-Host "╰$('─' * $width)╯$($Ui.Reset)"
}

function Write-Item {
    param(
        [Parameter(Mandatory)][ValidateSet('Ok', 'Skip', 'Warn', 'Fail', 'Info')][string]$Kind,
        [Parameter(Mandatory)][string]$Text,
        [string]$Detail
    )
    # Symbols with no emoji variant: they are 1 column wide in the classic console too
    $icon, $color = switch ($Kind) {
        'Ok'   { '✓', $Ui.Ok }
        'Skip' { '•', $Ui.Dim }
        'Warn' { '▲', $Ui.Warn }
        'Fail' { '✗', $Ui.Fail }
        'Info' { '›', $Ui.Accent }
    }
    if ($Kind -eq 'Warn') { $script:StepWarnings++ }
    if ($Kind -eq 'Fail') {
        $script:StepFailures++
        $script:Failures.Add("$($script:StepTitle): $Text$(if ($Detail) { " ($Detail)" })")
    }
    $suffix = if ($Detail) { " $($Ui.Dim)$Detail$($Ui.Reset)" } else { '' }
    Write-Host "  $color$icon$($Ui.Reset) $Text$suffix"
}

function Write-Group([string]$Title) {
    Write-Host "  $($Ui.Dim)── $Title$($Ui.Reset)"
}

function Invoke-Step {
    param([hashtable]$Step, [int]$Total)

    $script:StepIndex++
    $script:StepTitle = $Step.Title
    $script:StepWarnings = 0
    $script:StepFailures = 0
    $counter = '{0:D2}/{1:D2}' -f $script:StepIndex, $Total

    if ($Step.Skip) {
        Write-Host "`n$($Ui.Dim)[$counter] $($Step.Title) · pulado$($Ui.Reset)"
        $script:Results.Add([pscustomobject]@{ Etapa = $Step.Title; Status = 'Pulado'; Tempo = '-' })
        return $true
    }

    Write-Host "`n$($Ui.Accent)$($Ui.Bold)[$counter]$($Ui.Reset) $($Ui.Bold)$($Step.Title)$($Ui.Reset)"
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $ok = $true
    try {
        $null = & $Step.Action
        $status = if ($script:StepFailures) { 'Parcial' } elseif ($script:StepWarnings) { 'Aviso' } else { 'OK' }
    }
    catch {
        Write-Item Fail $_.Exception.Message
        $status = 'Falha'
        $ok = $false
    }
    $script:Results.Add([pscustomobject]@{
        Etapa  = $Step.Title
        Status = $status
        Tempo  = '{0:mm\:ss}' -f $timer.Elapsed
    })
    return $ok
}

function Write-Summary([TimeSpan]$Elapsed) {
    $colors = @{ OK = $Ui.Ok; Aviso = $Ui.Warn; Parcial = $Ui.Warn; Falha = $Ui.Fail; Pulado = $Ui.Dim }

    Write-Host "`n$($Ui.Accent)$('─' * 64)$($Ui.Reset)"
    Write-Host ("$($Ui.Bold)Resumo$($Ui.Reset) $($Ui.Dim)· {0:mm\:ss} no total$($Ui.Reset)" -f $Elapsed)
    foreach ($r in $script:Results) {
        Write-Host ('  {0}{1,-8}{2} {3,-44} {4}{5}{2}' -f $colors[$r.Status], $r.Status, $Ui.Reset, $r.Etapa, $Ui.Dim, $r.Tempo)
    }

    if ($script:Failures.Count) {
        Write-Host "`n$($Ui.Fail)$($Ui.Bold)Itens com falha$($Ui.Reset)"
        $script:Failures | ForEach-Object { Write-Host "  $($Ui.Fail)✗$($Ui.Reset) $_" }
        Write-Host "  $($Ui.Dim)Detalhes do winget: $WingetLog$($Ui.Reset)"
    }

    Write-Host "`n$($Ui.Bold)Próximos passos$($Ui.Reset)"
    if ($script:RebootNeeded) {
        Write-Host "  $($Ui.Warn)▲$($Ui.Reset) Há uma reinicialização pendente do Windows."
    }
    Write-Host "  $($Ui.Accent)›$($Ui.Reset) Abra uma nova aba do Windows Terminal (PowerShell 7 é o padrão, com a Nerd Font)."
    Write-Host "  $($Ui.Accent)›$($Ui.Reset) Ajustes pessoais: $($Ui.Dim)profile.local.ps1$($Ui.Reset) em $($Ui.Dim)$LocalProfileDir$($Ui.Reset)$(if ($SkipProfile) { ' (perfil não implantado: -SkipProfile)' })."
    Write-Host "  $($Ui.Accent)›$($Ui.Reset) Logins: gh auth login · az login · aws configure sso · gcloud init"
    Write-Host "`n$($Ui.Dim)Script desenvolvido por Aleon Chagas$($Ui.Reset)`n"
}

# =============================================================================
#  Utilities
# =============================================================================

function Test-Cmd([string]$Name) {
    [bool](Get-Command $Name -CommandType Application -ErrorAction Ignore)
}

function Update-SessionPath {
    $env:Path = @(
        [Environment]::GetEnvironmentVariable('Path', 'Machine')
        [Environment]::GetEnvironmentVariable('Path', 'User')
    ) -join ';'
}

function Test-PendingReboot {
    $keys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    )
    ($keys | Where-Object { Test-Path $_ }).Count -gt 0
}

function Invoke-Winget {
    param([Parameter(Mandatory)][string[]]$Arguments, [int]$TimeoutMinutes = 0)
    $Arguments += '--accept-source-agreements', '--disable-interactivity'
    if ($TimeoutMinutes -le 0) {
        $output = & winget @Arguments 2>&1
        $exitCode = $LASTEXITCODE
    }
    else {
        $outFile = Join-Path $LogDir 'winget-current.out'
        $process = Start-Process winget.exe -ArgumentList $Arguments -NoNewWindow -PassThru `
            -RedirectStandardOutput $outFile -RedirectStandardError "$outFile.err"
        $null = $process.Handle   # without this ExitCode may come back empty
        if ($process.WaitForExit($TimeoutMinutes * 60000)) {
            $exitCode = $process.ExitCode
        }
        else {
            # Kills winget and the installer it started
            try { $process.Kill($true) } catch { }
            $exitCode = $WingetTimedOut
        }
        $output = Get-Content $outFile, "$outFile.err" -ErrorAction Ignore
        Remove-Item $outFile, "$outFile.err" -Force -ErrorAction Ignore
    }
    "`n### winget $($Arguments -join ' ') => $exitCode`n$($output -join "`n")" |
        Out-File -FilePath $WingetLog -Append -Encoding utf8
    $exitCode
}

function Install-WingetPackage([string]$Spec) {
    $id, $version = $Spec -split '@', 2
    if ((Invoke-Winget 'list', '--id', $id, '--exact') -eq 0) {
        Write-Item Skip $id 'já instalado'
        return
    }
    $arguments = @('install', '--id', $id, '--exact', '--source', 'winget', '--silent', '--accept-package-agreements')
    if ($version) { $arguments += '--version', $version }
    $code = Invoke-Winget $arguments -TimeoutMinutes $WingetInstallTimeoutMinutes
    if ($code -eq $WingetTimedOut) {
        Write-Item Fail $id "passou de $WingetInstallTimeoutMinutes min e foi encerrado; instale manualmente ou rode o setup de novo"
    }
    elseif ($code -eq 0) {
        if ($version) {
            $null = Invoke-Winget 'pin', 'add', '--id', $id, '--exact', '--version', $version
            Write-Item Ok $id "instalado na $version (fixado)"
        }
        else { Write-Item Ok $id 'instalado' }
    }
    elseif ($code -in $WingetNoop) { Write-Item Skip $id 'já instalado' }
    else { Write-Item Fail $id ('winget retornou 0x{0:X8}' -f $code) }
}

# =============================================================================
#  Steps
# =============================================================================

function Step-Prerequisites {
    $build = [int]$OsInfo.BuildNumber
    if ($build -ge 22000) { Write-Item Ok ($OsInfo.Caption -replace '^Microsoft ', '') "build $build" }
    else { Write-Item Warn 'Windows anterior ao 11' "build $build; o script foi feito para o Windows 11" }

    Write-Item Ok 'PowerShell' "$($PSVersionTable.PSVersion)"

    if (-not (Test-Cmd winget)) {
        throw 'winget não encontrado. Instale o "App Installer" pela Microsoft Store e rode de novo.'
    }
    Write-Item Ok 'winget' (winget --version)

    if (Test-PendingReboot) {
        $script:RebootNeeded = $true
        Write-Item Warn 'Reinicialização pendente' 'o setup continua; reinicie ao final'
    }

    if ((Get-ExecutionPolicy -Scope CurrentUser) -eq 'RemoteSigned') {
        Write-Item Skip 'ExecutionPolicy RemoteSigned' 'já configurada'
    }
    else {
        try {
            Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
            Write-Item Ok 'ExecutionPolicy RemoteSigned' 'escopo CurrentUser'
        }
        catch {
            Write-Item Warn 'ExecutionPolicy não alterada' $_.Exception.Message
        }
    }

    # For a user who has never used PSResourceGet, PSResourceRepository.xml does not exist
    # yet and Set-PSResourceRepository fails; Get-PSResourceRepository creates it.
    try {
        $null = Get-PSResourceRepository -Name PSGallery
        Set-PSResourceRepository -Name PSGallery -Trusted
        Write-Item Ok 'PSGallery marcada como confiável'
    }
    catch {
        Write-Item Warn 'PSGallery não marcada como confiável' 'os módulos são instalados com -TrustRepository'
    }
}

function Step-CliTools {
    foreach ($group in $WingetPackages.GetEnumerator()) {
        if (-not $group.Value) { continue }
        Write-Group $group.Key
        foreach ($id in $group.Value) { Install-WingetPackage $id }
    }
    Update-SessionPath
}

function Step-GitHubTools {
    $null = New-Item -ItemType Directory -Path $GitHubToolsDir -Force
    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    if (($machinePath -split ';') -notcontains $GitHubToolsDir) {
        [Environment]::SetEnvironmentVariable('Path', "$machinePath;$GitHubToolsDir", 'Machine')
        Write-Item Ok 'PATH' "$GitHubToolsDir adicionado"
    }

    foreach ($tool in $GitHubTools) {
        $target = Join-Path $GitHubToolsDir "$($tool.Name).exe"
        # The installed tag is stored next to the binary; it only downloads again when a new version is out
        $versionFile = "$target.version"
        try {
            $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$($tool.Repo)/releases/latest" -Headers @{ Accept = 'application/vnd.github+json' }
            if ((Test-Path $target) -and (Test-Path $versionFile) -and (Get-Content $versionFile -Raw).Trim() -eq $release.tag_name) {
                Write-Item Skip $tool.Name "$($release.tag_name) já instalado"
                continue
            }
            $asset = $release.assets | Where-Object name -match $tool.Asset | Select-Object -First 1
            if (-not $asset) { throw "nenhum asset de $($release.tag_name) casa com '$($tool.Asset)'" }

            # Extracts/downloads straight into the destination: moving a freshly created .exe fails while
            # the antivirus is still scanning it
            if ($asset.name -like '*.tar.gz') {
                $download = Join-Path $env:TEMP $asset.name
                Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $download -ErrorAction Stop
                tar -xzf $download -C $GitHubToolsDir $tool.Exe
                $tarExit = $LASTEXITCODE
                Remove-Item $download -Force -ErrorAction Ignore
                if ($tarExit) { throw "tar retornou $tarExit" }
            }
            else {
                Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $target -ErrorAction Stop
            }
            if (-not (Test-Path $target)) { throw "$target não foi criado" }
            Set-Content -Path $versionFile -Value $release.tag_name -ErrorAction Stop
            Write-Item Ok $tool.Name "$($release.tag_name) instalado"
        }
        catch {
            # Already installed: without GitHub access, keep the current version
            if (Test-Path $target) {
                $installed = if (Test-Path $versionFile) { (Get-Content $versionFile -Raw).Trim() } else { 'versão instalada' }
                Write-Item Warn $tool.Name "mantido $installed; não foi possível verificar versão nova ($($_.Exception.Message))"
            }
            else { Write-Item Fail $tool.Name $_.Exception.Message }
        }
    }
    Update-SessionPath
}

function Step-GitConfig {
    if (-not (Test-Cmd git)) {
        Write-Item Warn 'Configuração do git' 'git não encontrado no PATH'
        return
    }
    foreach ($entry in $GitGlobalConfig.GetEnumerator()) {
        if ((git config --global --get $entry.Key) -eq $entry.Value) { continue }
        git config --global $entry.Key $entry.Value
    }
    Write-Item Ok 'Configuração global do git' 'main, rebase no pull, delta, caminhos longos'
}

function Step-NerdFont {
    $fontKeys = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts',
                'HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'
    $installed = $fontKeys | Where-Object { Test-Path $_ } |
        ForEach-Object { (Get-ItemProperty $_).PSObject.Properties.Name } |
        Where-Object { $_ -like "$FontFace*" }
    if ($installed) {
        Write-Item Skip $FontFace 'já instalada'
        return
    }
    if (-not (Test-Cmd oh-my-posh)) {
        Write-Item Warn $FontFace 'pulada: o oh-my-posh (JanDeDobbeleer.OhMyPosh) não está instalado'
        return
    }

    $null = & oh-my-posh font install meslo 2>&1
    if ($LASTEXITCODE -eq 0) { Write-Item Ok $FontFace 'instalada via oh-my-posh' }
    else { Write-Item Fail $FontFace "oh-my-posh retornou $LASTEXITCODE" }
}

function Step-PSModules {
    # AllUsers scope: modules go to Program Files. The CurrentUser scope writes to
    # Documents\PowerShell\Modules, which OneDrive usually syncs.
    foreach ($module in $PSModules) {
        $old = Get-InstalledPSResource -Name $module.Name -Scope CurrentUser -ErrorAction Ignore | Select-Object -First 1
        if ($old) {
            Write-Item Warn $module.Name "há uma cópia antiga em Documentos, que tem prioridade; remova com: Uninstall-PSResource $($module.Name) -Scope CurrentUser"
        }
        $installed = Get-InstalledPSResource -Name $module.Name -Scope AllUsers -ErrorAction Ignore |
            Sort-Object Version -Descending | Select-Object -First 1
        if ($installed) {
            Write-Item Skip $module.Name "$($installed.Version) já instalado"
            continue
        }
        if ($module.Note) { Write-Item Info $module.Name $module.Note }
        try {
            Install-PSResource -Name $module.Name -Scope AllUsers -TrustRepository -AcceptLicense -Quiet
            Write-Item Ok $module.Name 'instalado'
        }
        catch {
            Write-Item Fail $module.Name $_.Exception.Message
        }
    }
}

function Step-WindowsTerminal {
    $settingsPath = @(
        "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
        "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1

    if (-not $settingsPath) {
        Write-Item Warn 'settings.json não encontrado' 'abra o Windows Terminal uma vez e rode o setup de novo'
        return
    }

    $settings = Get-Content $settingsPath -Raw | ConvertFrom-Json -AsHashtable
    $changes = @()

    if ($settings.defaultProfile -ne $PwshProfileGuid) {
        $settings.defaultProfile = $PwshProfileGuid
        $changes += 'perfil padrão: PowerShell 7'
    }

    if ($settings.profiles -isnot [Collections.IDictionary]) {
        Write-Item Warn 'Formato antigo do settings.json' 'fonte não alterada'
    }
    else {
        if (-not $settings.profiles.defaults) { $settings.profiles.defaults = [ordered]@{} }
        $defaults = $settings.profiles.defaults
        if (-not $defaults.font) { $defaults.font = [ordered]@{} }
        if ($defaults.font.face -ne $FontFace) {
            $defaults.font.face = $FontFace
            $changes += "fonte: $FontFace"
        }
    }

    if (-not $changes) {
        Write-Item Skip 'Windows Terminal' 'já configurado'
        return
    }
    Copy-Item $settingsPath "$settingsPath.bak-$Stamp"
    $settings | ConvertTo-Json -Depth 64 | Set-Content -Path $settingsPath -Encoding utf8
    foreach ($change in $changes) { Write-Item Ok $change }
    Write-Item Info 'Backup do settings.json' "$settingsPath.bak-$Stamp"
}

function Step-Profile {
    $profileDir = $LocalProfileDir
    $null = New-Item -ItemType Directory -Path $profileDir -Force
    # Personal scripts used by the profile (e.g. aleonx.ps1)
    $null = New-Item -ItemType Directory -Path (Join-Path $profileDir 'scripts') -Force

    foreach ($file in $ProfileFiles) {
        $source = Join-Path $PSScriptRoot $file
        $target = Join-Path $profileDir $file
        if (-not (Test-Path $source)) {
            Write-Item Fail $file 'não encontrado ao lado do script'
            continue
        }
        if ((Test-Path $target) -and (Get-FileHash $source).Hash -eq (Get-FileHash $target).Hash) {
            Write-Item Skip $file 'já atualizado'
            continue
        }
        $detail = 'implantado'
        if (Test-Path $target) {
            Copy-Item $target "$target.bak-$Stamp"
            $detail = "atualizado; backup em $(Split-Path -Leaf $target).bak-$Stamp"
        }
        Copy-Item $source $target -Force
        # The copy carries the "downloaded from the internet" mark; under RemoteSigned the profile would not load
        Unblock-File -Path $target
        Write-Item Ok $file $detail
    }

    # oh-my-posh theme with the same look as the native prompt
    $themeDir = Join-Path $profileDir 'themes'
    $null = New-Item -ItemType Directory -Path $themeDir -Force
    foreach ($theme in $ThemeFiles) {
        $source = Join-Path $PSScriptRoot $theme
        $target = Join-Path $themeDir $theme
        if (-not (Test-Path $source)) {
            Write-Item Fail $theme 'não encontrado ao lado do script'
            continue
        }
        if ((Test-Path $target) -and (Get-FileHash $source).Hash -eq (Get-FileHash $target).Hash) {
            Write-Item Skip $theme 'tema já atualizado'
            continue
        }
        Copy-Item $source $target -Force
        Unblock-File -Path $target
        Write-Item Ok $theme "tema em $themeDir"
    }

    # Profile deployed by earlier versions of the setup in Documents (OneDrive): the
    # profile.local.ps1 is copied to the local folder and the old profile is renamed,
    # so it does not load twice.
    $oldProfile = $PROFILE.CurrentUserCurrentHost
    $oldDir = Split-Path -Parent $oldProfile
    $localProfile = Join-Path $profileDir 'profile.local.ps1'
    $oldLocal = Join-Path $oldDir 'profile.local.ps1'
    $marker = '# setup-windows.ps1: carrega o perfil local do usuário'
    if (-not (Test-Path $localProfile) -and (Test-Path $oldLocal)) {
        Copy-Item $oldLocal $localProfile
        Write-Item Ok 'profile.local.ps1' "copiado de $oldDir"
    }
    if ((Test-Path $oldProfile) -and "$(Get-Content $oldProfile -Raw)".Contains($marker)) {
        # It is just the loader (PowerShell installed via MSIX): leave it in place
    }
    elseif (Test-Path $oldProfile) {
        if ((Get-Content $oldProfile -TotalCount 5) -match 'setup-windows\.ps1') {
            Move-Item $oldProfile "$oldProfile.bak-$Stamp"
            Write-Item Ok 'Perfil antigo em Documentos' "renomeado para $(Split-Path -Leaf $oldProfile).bak-$Stamp"
        }
        else {
            Write-Item Warn 'Há outro perfil em Documentos' "$oldProfile não é deste setup e continua sendo carregado"
        }
    }

    if (-not (Test-Path $localProfile)) {
        @(
            '# Customizações locais: o setup nunca sobrescreve este arquivo.'
        ) | Set-Content -Path $localProfile -Encoding utf8
        Write-Item Ok 'profile.local.ps1' 'criado para customizações pessoais'
    }

    # -Prompt OhMyPosh: the prompt is drawn by oh-my-posh with the theme above. The
    # choice is stored in profile.local.ps1, which the setup never overwrites.
    $engineLine = "`$PromptEngine = 'oh-my-posh'"
    $usesOmp = "$(Get-Content $localProfile -Raw)" -match "(?m)^\s*\`$PromptEngine\s*=\s*'oh-my-posh'"
    if ($Prompt -eq 'OhMyPosh' -and -not $usesOmp) {
        Add-Content -Path $localProfile -Value @('', '# Prompt drawn by oh-my-posh (setup-powershell.ps1 -Prompt OhMyPosh)', $engineLine) -Encoding utf8
        Write-Item Ok 'Prompt' 'oh-my-posh com o tema pixelrobots-az-custom'
    }
    elseif ($usesOmp) {
        Write-Item Skip 'Prompt' 'oh-my-posh (definido no profile.local.ps1)'
    }
    else {
        Write-Item Ok 'Prompt' "nativo, com o visual do tema; para usar o oh-my-posh: -Prompt OhMyPosh"
    }

    # PowerShell only looks for the user profile in Documents. The "all users" profile
    # lives in the PowerShell folder (Program Files) and here it only loads the local
    # profile of whoever opened the terminal.
    $loader = Join-Path $PSHOME 'Microsoft.PowerShell_profile.ps1'
    $loaderLines = @(
        $marker
        '$__userProfile = Join-Path $env:USERPROFILE ''.config\powershell\Microsoft.PowerShell_profile.ps1'''
        'if (Test-Path -LiteralPath $__userProfile) { . $__userProfile }'
    )
    try {
        $loaderExists = Test-Path $loader
        if ($loaderExists -and "$(Get-Content $loader -Raw)".Contains($marker)) {
            Write-Item Skip 'Carregador do perfil' 'já configurado'
        }
        else {
            # A profile that already exists there is kept; the loader is appended at the end
            if ($loaderExists) { $loaderLines = @('') + $loaderLines }
            Add-Content -Path $loader -Value $loaderLines -Encoding utf8
            Write-Item Ok 'Carregador do perfil' $loader
        }
    }
    catch {
        # PowerShell installed via MSIX or the Microsoft Store: its folder is read-only.
        # The loader (three lines) goes to the default profile, in Documents; the real
        # profile stays in the local folder.
        try {
            if ((Test-Path $oldProfile) -and "$(Get-Content $oldProfile -Raw)".Contains($marker)) {
                Write-Item Skip 'Carregador do perfil' 'já configurado'
            }
            else {
                $null = New-Item -ItemType Directory -Path $oldDir -Force
                Add-Content -Path $oldProfile -Value $loaderLines -Encoding utf8
                Write-Item Warn 'Carregador do perfil' "a pasta do PowerShell é somente leitura; gravado em $oldProfile (só as três linhas do carregador)"
            }
        }
        catch {
            Write-Item Fail 'Carregador do perfil' "não foi possível gravar ($($_.Exception.Message)); sem ele o perfil local não é carregado"
        }
    }
    Write-Item Info 'Pasta do perfil' $profileDir
}

function Step-UpgradeAll {
    $code = Invoke-Winget 'upgrade', '--all', '--include-unknown', '--silent', '--accept-package-agreements'
    if ($code -eq 0 -or $code -in $WingetNoop) { Write-Item Ok 'Aplicativos atualizados' }
    else { Write-Item Warn 'winget upgrade --all' ('retornou 0x{0:X8}; veja o log' -f $code) }
}

# =============================================================================
#  Execution
# =============================================================================

$Steps = @(
    @{ Title = 'Pré-requisitos';                       Action = { Step-Prerequisites }; Critical = $true }
    @{ Title = 'Ferramentas e CLIs (winget)';          Action = { Step-CliTools } }
    @{ Title = 'CLIs do Kubernetes (GitHub Releases)'; Action = { Step-GitHubTools } }
    @{ Title = 'Configuração do git';                  Action = { Step-GitConfig } }
    @{ Title = 'Fonte Nerd Font';                      Action = { Step-NerdFont } }
    @{ Title = 'Módulos do PowerShell';                Action = { Step-PSModules } }
    @{ Title = 'Windows Terminal';                     Action = { Step-WindowsTerminal } }
    @{ Title = 'Perfil e tema';                        Action = { Step-Profile }; Skip = $SkipProfile.IsPresent }
    @{ Title = 'Atualizar aplicativos (winget)';       Action = { Step-UpgradeAll }; Skip = -not $UpgradeAll }
)

$null = Start-Transcript -Path (Join-Path $LogDir 'setup.log')
$totalTimer = [Diagnostics.Stopwatch]::StartNew()
try {
    Write-Banner
    foreach ($step in $Steps) {
        $ok = Invoke-Step -Step $step -Total $Steps.Count
        if (-not $ok -and $step.Critical) {
            Write-Host "`n$($Ui.Fail)Etapa obrigatória falhou; setup interrompido.$($Ui.Reset)"
            break
        }
    }
    Write-Summary $totalTimer.Elapsed
}
finally {
    $null = Stop-Transcript
}

exit [int]($script:Results.Status -contains 'Falha')

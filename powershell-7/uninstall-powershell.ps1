<#
.SYNOPSIS
    Remove o PowerShell 7 e tudo o que está instalado nele (módulos, scripts, perfil e
    caches). Com -IncludeTools, também desfaz o resto do setup-powershell.ps1.

.DESCRIPTION
    Para quem passa a usar as ferramentas só no WSL. Roda no Windows PowerShell 5.1 (que
    faz parte do Windows e não é removido); se for iniciado no PowerShell 7, ele se
    reabre no 5.1, porque não dá para desinstalar o pwsh de dentro dele mesmo.

    Por padrão (só o PowerShell 7):
      1. Backup do perfil (zip em %USERPROFILE%)
      2. Windows Terminal: perfil padrão passa a ser o WSL (com backup do settings.json)
      3. Carregador do perfil em $PSHOME
      4. Todos os módulos e scripts instalados no PowerShell 7 (Program Files e Documentos)
      5. Pastas do perfil e caches do PowerShell 7
      6. PowerShell 7 x64 e x86 (MSI, winget, Microsoft Store e o neoPackage da TI) e as
         pastas dele em Program Files

    Com -IncludeTools, também:
      - Configuração global do git: desfaz só as chaves que ainda têm o valor do setup
      - kubeseal e kubectl-argo-rollouts (Program Files\DevTools\bin) e a entrada no PATH
      - Pacotes do winget (CLIs, Kubernetes, DevOps, Git for Windows) e caches deles
      - Git distribuído pela TI (neoPackage)
      - Recursos do Windows: PowerShell ISE e PowerShell 2.0
      Atenção: sem o Git for Windows, o Claude Code no Windows perde o Git Bash, e o git
      do WSL perde o Git Credential Manager do Windows.

    O Windows PowerShell 5.1 e os módulos dele (Pester, PackageManagement, PowerShellGet,
    PSReadLine 2.0) fazem parte do Windows e ficam.

.PARAMETER IncludeTools
    Também remove as ferramentas e configurações do setup que não ficam dentro do
    PowerShell 7 (lista acima).

.PARAMETER IncludeApps
    Com -IncludeTools: também remove Windows Terminal, VS Code, Antigravity, Claude e
    Claude Code, que ficam por padrão porque são usados junto com o WSL.

.PARAMETER RemoveFont
    Também remove a MesloLGM Nerd Font. Por padrão ela fica: o prompt do WSL é desenhado
    pelo Windows Terminal e precisa de uma Nerd Font.

.PARAMETER KeepCorporate
    Não remove os pacotes distribuídos pela TI (neoPackage do PowerShell e do Git) nem o
    PowerShell 7 x86. Sem este parâmetro eles são removidos, mas a distribuição de
    software da empresa pode reinstalá-los.

.PARAMETER KeepUserFiles
    Não apaga as pastas do perfil e os caches (o backup é feito mesmo assim).

.PARAMETER Force
    Não pede confirmação.

.PARAMETER WhatIf
    Só mostra o que seria removido; não altera nada e não precisa de administrador.

.EXAMPLE
    # Simulação (não altera nada):
    powershell -ExecutionPolicy Bypass -File .\uninstall-powershell.ps1 -WhatIf

    # Em um Windows PowerShell aberto como Administrador (só o PowerShell 7):
    powershell -ExecutionPolicy Bypass -File .\uninstall-powershell.ps1
    # Também as ferramentas, o Git e os apps:
    powershell -ExecutionPolicy Bypass -File .\uninstall-powershell.ps1 -IncludeTools -IncludeApps -RemoveFont

.NOTES
    Rode com a sua própria conta elevada (UAC). Se a elevação usar outra conta de
    administrador, o winget e as pastas do perfil (%USERPROFILE%, %LOCALAPPDATA%) passam a
    ser os dessa outra conta, e os pacotes instalados no escopo do usuário não são achados.

    Script desenvolvido por Aleon Chagas
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [switch]$IncludeTools,
    [switch]$IncludeApps,
    [switch]$RemoveFont,
    [switch]$KeepCorporate,
    [switch]$KeepUserFiles,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# The script itself decides what to skip in a dry run; the cmdlets inside must not see -WhatIf.
$DryRun = [bool]$WhatIfPreference
$WhatIfPreference = $false

# =============================================================================
#  Runs in the 64-bit Windows PowerShell 5.1
#  PowerShell 7 cannot uninstall itself, and a 32-bit process sees "Program Files (x86)"
#  and the 32-bit registry. Everything below must be compatible with 5.1.
# =============================================================================

$needs51 = $PSVersionTable.PSVersion.Major -ge 6
$needs64 = [Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess
if ($needs51 -or $needs64) {
    $system = if ([Environment]::Is64BitProcess) { 'System32' } else { 'Sysnative' }
    $ps51 = Join-Path $env:SystemRoot "$system\WindowsPowerShell\v1.0\powershell.exe"
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    foreach ($param in $PSBoundParameters.GetEnumerator()) {
        if ($param.Value -is [switch]) {
            if ($param.Value.IsPresent) { $arguments += "-$($param.Key)" }
        }
        else { $arguments += "-$($param.Key)", $param.Value }
    }
    if ($DryRun -and -not $PSBoundParameters.ContainsKey('WhatIf')) { $arguments += '-WhatIf' }
    Write-Host 'Reabrindo no Windows PowerShell 5.1 (64 bits)...' -ForegroundColor Cyan
    & $ps51 @arguments
    exit $LASTEXITCODE
}

try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

# =============================================================================
#  Configuration (mirror of setup-powershell.ps1)
# =============================================================================

# Same packages as $WingetPackages in setup-powershell.ps1 (only the uncommented ones).
# Removed in the reverse order of installation. Microsoft.PowerShell is handled last.
$WingetPackages = @(
    'Helm.Helm'
    'Derailed.k9s'
    'argoproj.argocd'
    'Hashicorp.Terraform'
    'Headlamp.Headlamp'
    'stern.stern'
    'ahmetb.kubens'
    'ahmetb.kubectx'
    'Kubernetes.kubectl'
    'JanDeDobbeleer.OhMyPosh'
    'MikeFarah.yq'
    'jqlang.jq'
    'dandavison.delta'
    'sharkdp.bat'
    'sharkdp.fd'
    'BurntSushi.ripgrep.MSVC'
    'eza-community.eza'
    'ajeetdsouza.zoxide'
    'junegunn.fzf'
    'Neovim.Neovim'
    'GitHub.cli'
    # Not in the setup (installed by hand or by the windows-11 setup); the tools live in WSL now
    'FluxCD.Flux'
    'Kubernetes.kind'
    'Microsoft.Azure.Kubelogin'
    'Hashicorp.Vagrant'
    'Git.Git'
)

# Packages deployed by the company software distribution (DisplayName patterns in
# Programs and Features). Removed unless -KeepCorporate.
$CorporateGitPatterns        = @('neoPackage Git *')
$CorporatePowerShellPatterns = @('neoPackage Microsoft PowerShell*')

# Windows components of PowerShell that can be removed (Windows PowerShell 5.1 cannot)
$WindowsCapabilityPatterns = @('Microsoft.Windows.PowerShell.ISE*')
$WindowsFeaturePatterns    = @('MicrosoftWindowsPowerShellV2*')

# Kept unless -IncludeApps: they are used together with WSL
$AppsKeptByDefault = [ordered]@{
    'Anthropic.Claude'           = 'app desktop do Claude'
    'Anthropic.ClaudeCode'       = 'Claude Code no Windows'
    'Google.Antigravity'         = 'IDE; abre projetos no WSL'
    'Microsoft.VisualStudioCode' = 'extensão WSL abre projetos no WSL'
    'Microsoft.WindowsTerminal'  = 'terminal do WSL'
}

$GitHubToolFiles = @('kubeseal.exe', 'kubeseal.exe.version', 'kubectl-argo-rollouts.exe', 'kubectl-argo-rollouts.exe.version')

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

$ProgramFiles64      = if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
$Pwsh64Dir           = Join-Path $ProgramFiles64 'PowerShell'
$Pwsh64Home          = Join-Path $Pwsh64Dir '7'
$Pwsh86Dir           = Join-Path ${env:ProgramFiles(x86)} 'PowerShell'
$GitHubToolsDir      = Join-Path $ProgramFiles64 'DevTools\bin'
$FontPattern         = 'MesloLGM*Nerd Font*'
$SetupFontFace       = 'MesloLGM Nerd Font'
$FallbackFontFace    = 'Cascadia Mono'
$PwshProfileGuid     = '{574e775e-4f2a-5b96-ac1e-a2962a402336}'
$WinPSProfileGuid    = '{61c54bbd-c2c6-5271-96e7-009a87ff44bf}'
$LoaderMarker        = '# setup-windows.ps1: carrega o perfil local do usuário'
$LocalProfileDir     = Join-Path $env:USERPROFILE '.config\powershell'
$DocumentsProfileDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell'
# Where modules and scripts installed in PowerShell 7 live (AllUsers and CurrentUser
# scopes of Install-Module / Install-PSResource / Install-Script). The built-in modules
# are in $PSHOME\Modules and go away with the uninstall.
$PwshContentDirs = @(
    (Join-Path $Pwsh64Dir 'Modules')
    (Join-Path $Pwsh64Dir 'Scripts')
    (Join-Path $Pwsh86Dir 'Modules')
    (Join-Path $Pwsh86Dir 'Scripts')
    (Join-Path $DocumentsProfileDir 'Modules')
    (Join-Path $DocumentsProfileDir 'Scripts')
)
$PwshCacheDirs = @(
    (Join-Path $env:LOCALAPPDATA 'Microsoft\PowerShell')   # module analysis and startup caches
    (Join-Path $env:LOCALAPPDATA 'PSResourceGet')          # PSGallery marked as trusted
    (Join-Path $env:LOCALAPPDATA 'pwsh-completions')       # kubectl/helm/gh completion cache of the profile
)
# Only with -IncludeTools: data of the tools, not of PowerShell 7
$ToolCacheDirs = @(
    (Join-Path $env:LOCALAPPDATA 'oh-my-posh')
    (Join-Path $env:LOCALAPPDATA 'zoxide')
)

$WingetTimeoutMinutes = 20
$WingetTimedOut = -1
$Stamp     = Get-Date -Format 'yyyyMMdd-HHmmss'
$LogDir    = Join-Path $env:TEMP "uninstall-powershell-$Stamp"
$WingetLog = Join-Path $LogDir 'winget.log'
$BackupZip = Join-Path $env:USERPROFILE "powershell-backup-$Stamp.zip"
$null = New-Item -ItemType Directory -Path $LogDir -Force

# =============================================================================
#  UI
# =============================================================================

$script:Results  = New-Object System.Collections.Generic.List[object]
$script:Failures = New-Object System.Collections.Generic.List[string]
$script:StepTitle = ''
$script:StepWarnings = 0
$script:StepFailures = 0

function Write-Item {
    param(
        [Parameter(Mandatory)][ValidateSet('Ok', 'Skip', 'Warn', 'Fail', 'Info', 'Plan')][string]$Kind,
        [Parameter(Mandatory)][string]$Text,
        [string]$Detail
    )
    $icon, $color = switch ($Kind) {
        'Ok'   { '[OK]', 'Green' }
        'Skip' { '[--]', 'DarkGray' }
        'Warn' { '[!!]', 'Yellow' }
        'Fail' { '[XX]', 'Red' }
        'Info' { '[ >]', 'Cyan' }
        'Plan' { '[..]', 'Magenta' }
    }
    if ($Kind -eq 'Warn') { $script:StepWarnings++ }
    if ($Kind -eq 'Fail') {
        $script:StepFailures++
        $script:Failures.Add("$($script:StepTitle): $Text$(if ($Detail) { " ($Detail)" })")
    }
    Write-Host "  $icon " -ForegroundColor $color -NoNewline
    Write-Host $Text -NoNewline
    if ($Detail) { Write-Host " $Detail" -ForegroundColor DarkGray } else { Write-Host '' }
}

# Runs $Action, or only reports it in a dry run
function Invoke-Change {
    param([Parameter(Mandatory)][string]$Text, [string]$Detail, [Parameter(Mandatory)][scriptblock]$Action)
    if ($DryRun) {
        Write-Item Plan $Text $Detail
        return $true
    }
    try {
        & $Action
        Write-Item Ok $Text $Detail
        return $true
    }
    catch {
        Write-Item Fail $Text $_.Exception.Message
        return $false
    }
}

function Invoke-Step {
    param([hashtable]$Step, [int]$Index, [int]$Total)
    $script:StepTitle = $Step.Title
    $script:StepWarnings = 0
    $script:StepFailures = 0
    $counter = '{0:D2}/{1:D2}' -f $Index, $Total
    if ($Step.Skip) {
        Write-Host "`n[$counter] $($Step.Title) - pulado ($($Step.Skip))" -ForegroundColor DarkGray
        $script:Results.Add([pscustomobject]@{ Etapa = $Step.Title; Status = 'Pulado' })
        return
    }
    Write-Host "`n[$counter] $($Step.Title)" -ForegroundColor Cyan
    try {
        $null = & $Step.Action
        $status = if ($script:StepFailures) { 'Parcial' } elseif ($script:StepWarnings) { 'Aviso' } else { 'OK' }
    }
    catch {
        Write-Item Fail $_.Exception.Message
        $status = 'Falha'
    }
    $script:Results.Add([pscustomobject]@{ Etapa = $Step.Title; Status = $status })
}

# =============================================================================
#  Utilities
# =============================================================================

function Test-Admin {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Winget {
    param([Parameter(Mandatory)][string[]]$Arguments, [int]$TimeoutMinutes = 0)
    $Arguments += '--accept-source-agreements', '--disable-interactivity'
    $outFile = Join-Path $LogDir 'winget-current.out'
    $process = Start-Process winget.exe -ArgumentList $Arguments -NoNewWindow -PassThru `
        -RedirectStandardOutput $outFile -RedirectStandardError "$outFile.err"
    $null = $process.Handle   # without this ExitCode may come back empty
    $timeout = if ($TimeoutMinutes -gt 0) { $TimeoutMinutes * 60000 } else { -1 }
    if ($process.WaitForExit($timeout)) { $exitCode = $process.ExitCode }
    else {
        try { $process.Kill() } catch { }
        $exitCode = $WingetTimedOut
    }
    $output = Get-Content $outFile, "$outFile.err" -ErrorAction SilentlyContinue
    Remove-Item $outFile, "$outFile.err" -Force -ErrorAction SilentlyContinue
    "`n### winget $($Arguments -join ' ') => $exitCode`n$($output -join "`n")" |
        Out-File -FilePath $WingetLog -Append -Encoding utf8
    $exitCode
}

function Test-WingetInstalled([string]$Id) {
    (Invoke-Winget 'list', '--id', $Id, '--exact') -eq 0
}

# Machine PATH without expanding %variables% (Environment.SetEnvironmentVariable would
# write them back expanded)
function Remove-FromMachinePath([string]$Dir) {
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    $raw = (Get-Item $key).GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    $entries = $raw -split ';' | Where-Object { $_ }
    $kept = $entries | Where-Object { [Environment]::ExpandEnvironmentVariables($_).TrimEnd('\') -ne $Dir.TrimEnd('\') }
    if (@($kept).Count -eq @($entries).Count) { return $false }
    Set-ItemProperty -Path $key -Name Path -Value ($kept -join ';') -Type ExpandString
    # Tells Explorer and new processes that the environment changed
    [Environment]::SetEnvironmentVariable('UNINSTALL_POWERSHELL_TMP', '1', 'Machine')
    [Environment]::SetEnvironmentVariable('UNINSTALL_POWERSHELL_TMP', $null, 'Machine')
    $true
}

function Remove-DirIfEmpty([string]$Dir) {
    if ((Test-Path $Dir) -and -not (Get-ChildItem $Dir -Recurse -Force -File -ErrorAction SilentlyContinue)) {
        Remove-Item $Dir -Recurse -Force
        return $true
    }
    $false
}

function Get-UninstallEntries([string]$Like) {
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $keys -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like $Like -and $_.UninstallString } |
        Sort-Object PSChildName -Unique
}

function Invoke-UninstallEntry($Entry) {
    if ($Entry.UninstallString -match 'DeployNxtApplication') {
        # neoPackage (company software distribution): its own uninstaller, as registered
        if ($Entry.UninstallString -notmatch '^\s*"([^"]+)"\s*(.*)$') { throw "comando de desinstalação inesperado: $($Entry.UninstallString)" }
        $process = Start-Process -FilePath $Matches[1] -ArgumentList $Matches[2] -Wait -PassThru
    }
    elseif ($Entry.UninstallString -match 'msiexec' -or $Entry.WindowsInstaller -eq 1) {
        $process = Start-Process msiexec.exe -ArgumentList "/x $($Entry.PSChildName) /qn /norestart" -Wait -PassThru
    }
    else {
        # Burn bundle (e.g. PowerShell-7.x-win-x64.exe /uninstall)
        $command = if ($Entry.QuietUninstallString) { $Entry.QuietUninstallString } else { "$($Entry.UninstallString) /quiet /norestart" }
        if ($command -notmatch '^\s*"([^"]+)"\s*(.*)$' -and $command -notmatch '^\s*(\S+)\s*(.*)$') { throw "comando de desinstalação inesperado: $command" }
        $process = Start-Process -FilePath $Matches[1] -ArgumentList $Matches[2] -Wait -PassThru
    }
    # 3010: removed, reboot required
    if ($process.ExitCode -notin 0, 3010) { throw "o desinstalador retornou $($process.ExitCode)" }
}

# =============================================================================
#  Steps
# =============================================================================

function Step-Backup {
    $sources = @($LocalProfileDir, $DocumentsProfileDir) | Where-Object { Test-Path $_ }
    if (-not $sources) {
        Write-Item Skip 'Nenhuma pasta de perfil encontrada'
        return
    }
    # Modules are not backed up: they come back with Install-PSResource
    $files = foreach ($source in $sources) {
        Get-ChildItem $source -Recurse -File -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '\\Modules\\' } |
            ForEach-Object { [pscustomobject]@{ Path = $_.FullName; Entry = (Split-Path $source -Leaf) + '-' + (Split-Path (Split-Path $source) -Leaf) + $_.FullName.Substring($source.Length) } }
    }
    if (-not $files) {
        Write-Item Skip 'As pastas de perfil não têm arquivos além de módulos'
        return
    }
    $null = Invoke-Change "Backup de $(@($files).Count) arquivos" $BackupZip {
        Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::Open($BackupZip, 'Create')
        try {
            foreach ($file in $files) {
                $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $file.Path, $file.Entry.TrimStart('\').Replace('\', '/'))
            }
        }
        finally { $zip.Dispose() }
    }
}

function Step-GitConfig {
    $git = Get-Command git.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $git) {
        Write-Item Skip 'git não encontrado no PATH'
        return
    }
    $removed = 0
    foreach ($entry in $GitGlobalConfig.GetEnumerator()) {
        $current = & $git.Source config --global --get $entry.Key
        if ($current -ne $entry.Value) { continue }
        $ok = Invoke-Change "git config --global --unset $($entry.Key)" "era $($entry.Value)" {
            & $git.Source config --global --unset $entry.Key
            if ($LASTEXITCODE) { throw "git retornou $LASTEXITCODE" }
        }
        if ($ok) { $removed++ }
    }
    if (-not $removed) { Write-Item Skip 'Nenhuma chave do setup na configuração global do git' }
}

function Step-WindowsTerminal {
    $settingsPath = @(
        "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
        "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
    ) | Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $settingsPath) {
        Write-Item Skip 'settings.json do Windows Terminal não encontrado'
        return
    }

    # Text replacements keep the comments and the formatting of settings.json
    $text = [IO.File]::ReadAllText($settingsPath)
    $newText = $text
    $changes = @()

    $defaultPattern = '("defaultProfile"\s*:\s*")' + [regex]::Escape($PwshProfileGuid) + '"'
    if ($newText -match $defaultPattern) {
        $target = $WinPSProfileGuid
        $targetName = 'Windows PowerShell'
        try {
            # Windows PowerShell 5.1 does not read JSON with comments
            $json = ($text -replace '(?m)^\s*//.*$', '') | ConvertFrom-Json
            $wsl = @($json.profiles.list) | Where-Object { $_.source -in 'Microsoft.WSL', 'Windows.Terminal.Wsl' -and -not $_.hidden } | Select-Object -First 1
            if ($wsl) { $target = $wsl.guid; $targetName = $wsl.name }
        }
        catch {
            Write-Item Warn 'Não foi possível ler os perfis do settings.json' 'o padrão passa a ser o Windows PowerShell'
        }
        $newText = [regex]::Replace($newText, $defaultPattern, '${1}' + $target + '"')
        $changes += "perfil padrão: $targetName"
    }
    else {
        Write-Item Skip 'Perfil padrão' 'não é o PowerShell 7'
    }

    if ($RemoveFont) {
        $fontPattern = '("face"\s*:\s*")' + [regex]::Escape($SetupFontFace) + '"'
        if ($newText -match $fontPattern) {
            $newText = [regex]::Replace($newText, $fontPattern, '${1}' + $FallbackFontFace + '"')
            $changes += "fonte: $FallbackFontFace"
        }
    }

    if (-not $changes) { return }
    $null = Invoke-Change ($changes -join ' · ') "backup em settings.json.bak-$Stamp" {
        Copy-Item $settingsPath "$settingsPath.bak-$Stamp"
        [IO.File]::WriteAllText($settingsPath, $newText, (New-Object Text.UTF8Encoding $false))
    }
}

function Step-ProfileLoader {
    $loader = Join-Path $Pwsh64Home 'Microsoft.PowerShell_profile.ps1'
    if (-not (Test-Path $loader) -or -not ([IO.File]::ReadAllText($loader)).Contains($LoaderMarker)) {
        Write-Item Skip 'Carregador do perfil' 'não encontrado'
        return
    }
    $null = Invoke-Change 'Carregador do perfil removido' $loader {
        $lines = Get-Content $loader -Encoding UTF8
        $start = [array]::IndexOf($lines, $LoaderMarker)
        # The loader is the marker plus the two lines after it (and the blank line before it, if appended)
        $from = if ($start -gt 0 -and -not $lines[$start - 1].Trim()) { $start - 1 } else { $start }
        $rest = @($lines | Select-Object -First $from) + @($lines | Select-Object -Skip ($start + 3))
        if (($rest -join '').Trim()) { Set-Content -Path $loader -Value $rest -Encoding UTF8 }
        else { Remove-Item $loader -Force }
    }
}

# Every module and script installed in PowerShell 7, whatever installed it
function Step-PSModules {
    $found = 0
    foreach ($root in $PwshContentDirs) {
        if (-not (Test-Path $root)) { continue }
        foreach ($item in Get-ChildItem $root -Force) {
            $found++
            $null = Invoke-Change $item.Name $root { Remove-Item $item.FullName -Recurse -Force }
        }
        if (-not $DryRun -and (Test-Path $root)) { $null = Remove-DirIfEmpty $root }
    }
    if (-not $found) { Write-Item Skip 'Nenhum módulo ou script instalado no PowerShell 7' }
}

function Step-GitHubTools {
    $found = 0
    foreach ($name in $GitHubToolFiles) {
        $file = Join-Path $GitHubToolsDir $name
        if (-not (Test-Path $file)) { continue }
        $found++
        $null = Invoke-Change $name $GitHubToolsDir { Remove-Item $file -Force }
    }
    if (-not $found) { Write-Item Skip 'kubeseal e kubectl-argo-rollouts' 'não encontrados' }

    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    $inPath = @(([Environment]::ExpandEnvironmentVariables((Get-Item $key).GetValue('Path', '', 'DoNotExpandEnvironmentNames'))) -split ';' |
        Where-Object { $_.TrimEnd('\') -eq $GitHubToolsDir }).Count -gt 0
    if (-not (Test-Path $GitHubToolsDir) -and -not $inPath) { return }

    # In a dry run the tool files are still there: they do not count as "other files"
    $others = Get-ChildItem $GitHubToolsDir -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin $GitHubToolFiles }
    if ($others) {
        Write-Item Warn "$GitHubToolsDir tem outros arquivos" 'a pasta e a entrada no PATH foram mantidas'
        return
    }
    $null = Invoke-Change 'Pasta DevTools e entrada no PATH da máquina' $GitHubToolsDir {
        $null = Remove-FromMachinePath $GitHubToolsDir
        if (Test-Path $GitHubToolsDir) { Remove-Item $GitHubToolsDir -Recurse -Force }
        $null = Remove-DirIfEmpty (Split-Path $GitHubToolsDir)
    }
}

function Step-WingetPackages {
    $ids = @($WingetPackages)
    if ($IncludeApps) { $ids += @($AppsKeptByDefault.Keys) }
    foreach ($id in $ids) {
        if (-not $script:Installed[$id]) {
            Write-Item Skip $id 'não instalado'
            continue
        }
        $null = Invoke-Change $id 'removido' {
            $null = Invoke-Winget 'pin', 'remove', '--id', $id, '--exact'
            $code = Invoke-Winget 'uninstall', '--id', $id, '--exact', '--silent', '--force' -TimeoutMinutes $WingetTimeoutMinutes
            if ($code -eq $WingetTimedOut) { throw "passou de $WingetTimeoutMinutes min e foi encerrado" }
            if ($code -ne 0) { throw ('winget retornou 0x{0:X8}; veja {1}' -f $code, $WingetLog) }
        }
    }
    if (-not $IncludeApps) {
        foreach ($app in $AppsKeptByDefault.GetEnumerator()) {
            if ($script:Installed[$app.Key]) { Write-Item Info "$($app.Key) mantido" $app.Value }
        }
    }
}

function Step-Font {
    $found = 0
    foreach ($key in 'HKCU:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts', 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts') {
        if (-not (Test-Path $key)) { continue }
        $values = (Get-ItemProperty $key).PSObject.Properties | Where-Object { $_.Name -like $FontPattern }
        foreach ($value in $values) {
            $found++
            $file = $value.Value
            if ($file -notmatch '\\') { $file = Join-Path $env:SystemRoot "Fonts\$file" }
            $null = Invoke-Change ($value.Name -replace ' \(TrueType\)$') (Split-Path $file -Leaf) {
                Remove-ItemProperty -Path $key -Name $value.Name
                if (Test-Path $file) {
                    try { Remove-Item $file -Force }
                    catch { Write-Item Warn (Split-Path $file -Leaf) 'em uso; apague depois de reiniciar' }
                }
            }
        }
    }
    if (-not $found) { Write-Item Skip $SetupFontFace 'não instalada' }
}

function Step-UserFiles {
    $found = 0
    $dirs = @($LocalProfileDir, $DocumentsProfileDir) + $PwshCacheDirs
    if ($IncludeTools) { $dirs += $ToolCacheDirs }
    foreach ($dir in $dirs) {
        if (-not (Test-Path $dir)) { continue }
        $found++
        $null = Invoke-Change $dir 'apagada' { Remove-Item $dir -Recurse -Force }
    }
    if (-not $found) { Write-Item Skip 'Nenhuma pasta de perfil ou cache encontrada' }
}

# Uninstalls every Programs and Features entry matching the patterns (registry uninstaller)
function Remove-UninstallEntries([string[]]$Patterns) {
    $found = 0
    foreach ($pattern in $Patterns) {
        foreach ($entry in @(Get-UninstallEntries $pattern)) {
            $found++
            # Removing one package may have removed another (neoPackage → MSI)
            if (-not $DryRun -and -not (Get-UninstallEntries $entry.DisplayName)) { continue }
            $null = Invoke-Change $entry.DisplayName $entry.DisplayVersion { Invoke-UninstallEntry $entry }
        }
    }
    $found
}

function Step-CorporateGit {
    if (-not (Remove-UninstallEntries $CorporateGitPatterns)) { Write-Item Skip 'Nenhum neoPackage do Git' }
}

function Step-WindowsFeatures {
    if (-not (Test-Admin)) {
        # Get-WindowsCapability and Get-WindowsOptionalFeature need elevation
        Write-Item Plan 'PowerShell ISE e PowerShell 2.0' 'verificados na execução como Administrador'
        return
    }
    $found = 0
    foreach ($capability in Get-WindowsCapability -Online | Where-Object { $_.State -eq 'Installed' }) {
        if (-not @($WindowsCapabilityPatterns | Where-Object { $capability.Name -like $_ }).Count) { continue }
        $found++
        $null = Invoke-Change $capability.Name 'recurso opcional' { $null = Remove-WindowsCapability -Online -Name $capability.Name }
    }
    foreach ($feature in Get-WindowsOptionalFeature -Online | Where-Object { $_.State -eq 'Enabled' }) {
        if (-not @($WindowsFeaturePatterns | Where-Object { $feature.FeatureName -like $_ }).Count) { continue }
        $found++
        $null = Invoke-Change $feature.FeatureName 'desativado' { $null = Disable-WindowsOptionalFeature -Online -FeatureName $feature.FeatureName -NoRestart }
    }
    if (-not $found) { Write-Item Skip 'PowerShell ISE e PowerShell 2.0' 'não instalados' }
}

function Step-PowerShell7 {
    # x64 from winget/MSI: winget first (it also clears its own records)
    $x64 = @(Get-UninstallEntries 'PowerShell 7*x64*')
    if ($x64) {
        $null = Invoke-Change 'PowerShell 7 x64' $x64[0].DisplayVersion {
            $code = if ($script:Installed['Microsoft.PowerShell']) {
                Invoke-Winget 'uninstall', '--id', 'Microsoft.PowerShell', '--exact', '--silent', '--force' -TimeoutMinutes $WingetTimeoutMinutes
            } else { 1 }
            if ($code -ne 0) { foreach ($entry in $x64) { if (Get-UninstallEntries $entry.DisplayName) { Invoke-UninstallEntry $entry } } }
        }
    }
    else { Write-Item Skip 'PowerShell 7 x64' 'não instalado' }

    # x86 and the neoPackage that deploys it: the neoPackage first, then any MSI left over
    if ($KeepCorporate) {
        if (Get-UninstallEntries 'PowerShell 7*x86*') { Write-Item Info 'PowerShell 7 x86 mantido' '-KeepCorporate' }
    }
    elseif (-not (Remove-UninstallEntries (@($CorporatePowerShellPatterns) + 'PowerShell 7*x86*'))) {
        Write-Item Skip 'PowerShell 7 x86' 'não instalado'
    }

    # PowerShell 7 from the Microsoft Store (MSIX), for the current user
    $appx = @(Get-AppxPackage -Name 'Microsoft.PowerShell*' -ErrorAction SilentlyContinue)
    foreach ($package in $appx) {
        $null = Invoke-Change "$($package.Name) (Microsoft Store)" "$($package.Version)" { Remove-AppxPackage -Package $package.PackageFullName }
    }

    # What is left in Program Files (profile loader, logs, files the installer did not
    # create). The x86 folder stays with -KeepCorporate.
    $dirs = @($Pwsh64Dir)
    if (-not $KeepCorporate) { $dirs += $Pwsh86Dir }
    foreach ($dir in $dirs) {
        if (-not (Test-Path $dir)) { continue }
        if (-not $DryRun -and (Test-Path (Join-Path $dir '7\pwsh.exe'))) {
            Write-Item Warn 'Pasta mantida' "$dir (o pwsh.exe ainda está lá; a desinstalação não terminou)"
            continue
        }
        $null = Invoke-Change 'Pasta restante apagada' $dir { Remove-Item $dir -Recurse -Force }
    }
}

# =============================================================================
#  Plan and confirmation
# =============================================================================

Write-Host ''
Write-Host "== Desinstalar o PowerShell 7$(if ($IncludeTools) { ' e as ferramentas do setup' }) ==" -ForegroundColor Cyan
Write-Host "   Usuário $env:USERNAME · logs em $LogDir$(if ($DryRun) { ' · SIMULAÇÃO (-WhatIf)' })" -ForegroundColor DarkGray

if (-not $DryRun -and -not (Test-Admin)) {
    Write-Host "`nAbra o Windows PowerShell como Administrador (ou rode com -WhatIf para só simular)." -ForegroundColor Red
    exit 1
}
if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
    Write-Host "`nwinget não encontrado. Instale o 'App Installer' pela Microsoft Store e rode de novo." -ForegroundColor Red
    exit 1
}

Write-Host "`nVerificando o que está instalado (winget)..." -ForegroundColor DarkGray
$script:Installed = @{}
$checkIds = @('Microsoft.PowerShell')
if ($IncludeTools) { $checkIds += @($WingetPackages) + @($AppsKeptByDefault.Keys) }
foreach ($id in $checkIds) { $script:Installed[$id] = Test-WingetInstalled $id }

$pwshEntries = @(Get-UninstallEntries 'PowerShell 7*' | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" })
$corporatePwsh = @($CorporatePowerShellPatterns | ForEach-Object { Get-UninstallEntries $_ } | ForEach-Object { $_.DisplayName })
$corporateGit = @($CorporateGitPatterns | ForEach-Object { Get-UninstallEntries $_ } | ForEach-Object { $_.DisplayName })
$contentCount = @($PwshContentDirs | Where-Object { Test-Path $_ } | ForEach-Object { Get-ChildItem $_ -Force }).Count

Write-Host "`nSerá removido:" -ForegroundColor Yellow
Write-Host "  - PowerShell 7: $(if ($pwshEntries) { $pwshEntries -join ', ' } else { 'nenhuma instalação encontrada' })"
if (-not $KeepCorporate -and $corporatePwsh) { Write-Host "  - Pacote da TI: $($corporatePwsh -join ', ') (a distribuição da empresa pode reinstalá-lo)" }
Write-Host "  - $contentCount módulos e scripts instalados no PowerShell 7, o carregador do perfil e as pastas em Program Files"
if (-not $KeepUserFiles) { Write-Host "  - Pastas do perfil e caches do PowerShell 7 (backup antes em $BackupZip)" }
Write-Host '  - Perfil padrão do Windows Terminal, se for o PowerShell 7 (passa a ser o WSL)'
if ($IncludeTools) {
    $toRemove = @($WingetPackages | Where-Object { $script:Installed[$_] })
    if ($IncludeApps) { $toRemove += @($AppsKeptByDefault.Keys | Where-Object { $script:Installed[$_] }) }
    Write-Host "  - $($toRemove.Count) pacotes do winget: $($toRemove -join ', ')"
    Write-Host '  - kubeseal/argo-rollouts, chaves do setup no git global, PowerShell ISE e PowerShell 2.0'
    if (-not $KeepCorporate -and $corporateGit) { Write-Host "  - Pacote da TI: $($corporateGit -join ', ')" }
}
if ($RemoveFont) { Write-Host "  - Fonte $SetupFontFace" }
Write-Host "`nFica:" -ForegroundColor Green
Write-Host '  - Windows PowerShell 5.1 e os módulos dele (fazem parte do Windows)'
if (-not $IncludeTools) { Write-Host '  - CLIs do winget, Git, ISE e configurações do git (-IncludeTools para remover)' }
elseif (-not $IncludeApps) { Write-Host "  - $(@($AppsKeptByDefault.Keys | Where-Object { $script:Installed[$_] }) -join ', ') (use -IncludeApps para remover)" }
if (-not $RemoveFont) { Write-Host "  - Fonte $SetupFontFace (usada pelo prompt do WSL; -RemoveFont para remover)" }
if ($KeepCorporate) { Write-Host '  - Pacotes da TI e PowerShell 7 x86 (-KeepCorporate)' }
if ($IncludeTools -and ($script:Installed['Git.Git'] -or ($corporateGit -and -not $KeepCorporate))) {
    Write-Host "`nAtenção:" -ForegroundColor Red
    Write-Host '  - Sem o Git for Windows, o Claude Code no Windows perde o Git Bash e o git do WSL perde'
    Write-Host '    o Git Credential Manager do Windows. Rode este script fora do Claude Code.'
}

if (-not $DryRun -and -not $Force) {
    Write-Host ''
    $answer = Read-Host 'Digite S para continuar'
    if ($answer -notmatch '^[sSyY]') {
        Write-Host 'Cancelado; nada foi alterado.' -ForegroundColor Yellow
        exit 0
    }
}

# =============================================================================
#  Execution
# =============================================================================

$noTools = if (-not $IncludeTools) { 'use -IncludeTools' }
$Steps = @(
    @{ Title = 'Backup do perfil';                 Action = { Step-Backup } }
    @{ Title = 'Configuração global do git';       Action = { Step-GitConfig };        Skip = $noTools }
    @{ Title = 'Windows Terminal';                 Action = { Step-WindowsTerminal } }
    @{ Title = 'Carregador do perfil';             Action = { Step-ProfileLoader } }
    @{ Title = 'Módulos e scripts do PowerShell 7'; Action = { Step-PSModules } }
    @{ Title = 'CLIs do GitHub Releases';          Action = { Step-GitHubTools };      Skip = $noTools }
    @{ Title = 'Pacotes do winget';                Action = { Step-WingetPackages };   Skip = $noTools }
    @{ Title = 'Git da TI (neoPackage)';           Action = { Step-CorporateGit };     Skip = $(if ($noTools) { $noTools } elseif ($KeepCorporate) { '-KeepCorporate' }) }
    @{ Title = 'Recursos do Windows (ISE, v2)';    Action = { Step-WindowsFeatures };  Skip = $noTools }
    @{ Title = 'Fonte Nerd Font';                  Action = { Step-Font };      Skip = $(if (-not $RemoveFont) { 'use -RemoveFont' }) }
    @{ Title = 'Pastas do perfil e caches';        Action = { Step-UserFiles }; Skip = $(if ($KeepUserFiles) { '-KeepUserFiles' }) }
    @{ Title = 'PowerShell 7';                     Action = { Step-PowerShell7 } }
)

if (-not $DryRun) { $null = Start-Transcript -Path (Join-Path $LogDir 'uninstall.log') }
try {
    for ($i = 0; $i -lt $Steps.Count; $i++) { Invoke-Step -Step $Steps[$i] -Index ($i + 1) -Total $Steps.Count }

    $colors = @{ OK = 'Green'; Aviso = 'Yellow'; Parcial = 'Yellow'; Falha = 'Red'; Pulado = 'DarkGray' }
    Write-Host "`n== Resumo$(if ($DryRun) { ' da simulação' }) ==" -ForegroundColor Cyan
    foreach ($r in $script:Results) {
        Write-Host ('  {0,-8}' -f $r.Status) -ForegroundColor $colors[$r.Status] -NoNewline
        Write-Host " $($r.Etapa)"
    }
    if ($script:Failures.Count) {
        Write-Host "`nItens com falha" -ForegroundColor Red
        $script:Failures | ForEach-Object { Write-Host "  [XX] $_" -ForegroundColor Red }
        Write-Host "  Detalhes do winget: $WingetLog" -ForegroundColor DarkGray
    }
    if ($DryRun) {
        Write-Host "`nNada foi alterado. Rode sem -WhatIf, como Administrador, para remover." -ForegroundColor Yellow
    }
    else {
        Write-Host "`nPróximos passos" -ForegroundColor Cyan
        Write-Host '  - Feche e reabra o Windows Terminal (o perfil padrão agora é o WSL).'
        if (Test-Path $BackupZip) { Write-Host "  - Backup do perfil: $BackupZip" }
        Write-Host '  - Uma reinicialização limpa o PATH dos processos já abertos.'
    }
    Write-Host "`nScript desenvolvido por Aleon Chagas`n" -ForegroundColor DarkGray
}
finally {
    if (-not $DryRun) { $null = Stop-Transcript }
}

exit [int](@($script:Results | Where-Object { $_.Status -eq 'Falha' }).Count -gt 0)

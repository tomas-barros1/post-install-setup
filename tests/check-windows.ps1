$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot '../windows/post-install.ps1'
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$errors)
if ($errors.Count) { throw ($errors -join "`n") }

if ($ast.Extent.Text -match 'Read-Host') { throw 'The installer must not prompt' }

# Load only Copy-Config, never the installation steps.
foreach ($statement in $ast.EndBlock.Statements) {
    if ($statement -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $statement.Name -eq 'Copy-Config') {
        . ([scriptblock]::Create($statement.Extent.Text))
    }
}
function Log { Write-Verbose $args[0] }
function Add-Failure { $script:failure = $args[0] }

$tmp = Join-Path ([IO.Path]::GetTempPath()) "check-windows-$PID"
try {
    $null = New-Item -ItemType Directory -Force "$tmp/src/sub", "$tmp/dst"
    Set-Content "$tmp/src/same.txt" 'same'; Set-Content "$tmp/dst/same.txt" 'same'
    Set-Content "$tmp/src/sub/new.txt" 'new'
    Set-Content "$tmp/src/changed.txt" 'repo'; Set-Content "$tmp/dst/changed.txt" 'local'
    Set-Content "$tmp/dst/only-local.txt" 'keep'
    foreach ($run in 1, 2) { Copy-Config -Source "$tmp/src" -Target "$tmp/dst" }
    if ($script:failure) { throw "Copy-Config failed: $script:failure" }
    if ((Get-Content "$tmp/dst/changed.txt") -ne 'repo') { throw 'Changed file was not updated' }
    if ((Get-Content "$tmp/dst/sub/new.txt") -ne 'new') { throw 'Nested file was not copied' }
    if (-not (Test-Path "$tmp/dst/only-local.txt")) { throw 'Local-only file was removed' }
    $backups = @(Get-ChildItem "$tmp/dst" -Filter '*.bak.*' -Recurse)
    if ($backups.Count -ne 1 -or (Get-Content $backups[0].FullName) -ne 'local') { throw 'Expected exactly one backup' }
    Copy-Config -Source "$tmp/missing" -Target "$tmp/dst"
    if ($script:failure -ne 'dotfiles:missing') { throw 'Missing source was ignored' }
}
finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

# Every package must stay in the phase whose elevation its installer accepts.
$phases = @{}
foreach ($statement in $ast.EndBlock.Statements) {
    if ($statement -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
        $phases[$statement.Name] = $statement.Extent.Text
    }
}
if ($phases['Invoke-AdminPhase'] -match 'Spotify') { throw 'Spotify refuses to install elevated' }
if ($phases['Invoke-UserPhase'] -match 'VCRedist|Install-Choco') { throw 'Machine installers belong to the admin phase' }

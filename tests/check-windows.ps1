$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot '../windows/post-install.ps1'
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$errors)
if ($errors.Count) { throw ($errors -join "`n") }

# Load only the Git functions, never the elevated installation steps.
foreach ($statement in $ast.EndBlock.Statements) {
    if ($statement -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $statement.Name -in 'Read-DefaultedValue', 'Configure-Git') {
        . ([scriptblock]::Create($statement.Extent.Text))
    }
}

function Read-Host { return '' }
function Log { Write-Verbose $args[0] }
function Add-Failure { $script:failure = $args[0] }
function git {
    $script:LASTEXITCODE = 0
    if ($args[2] -eq '--get') { return 'existing' }
    if ($args[2] -eq $script:failKey) { $script:LASTEXITCODE = 1 }
}

foreach ($failKey in 'interactive.diffFilter', '') {
    $script:failure = $null
    Configure-Git
    if ($failKey -and $script:failure -ne 'git:config') { throw 'Git configuration error was ignored' }
    if (!$failKey -and $script:failure) { throw 'Valid Git configuration failed' }
}

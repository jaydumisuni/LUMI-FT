$ErrorActionPreference = "Stop"
$Repo = Split-Path -Parent $MyInvocation.MyCommand.Path
$Bin = Join-Path $env:USERPROFILE "bin"
New-Item -ItemType Directory -Force -Path $Bin | Out-Null
Copy-Item (Join-Path $Repo "ttg_transfer.py") (Join-Path $Bin "ttg_transfer.py") -Force
$cmd = '@echo off' + [Environment]::NewLine + 'python "%USERPROFILE%\bin\ttg_transfer.py" %*'
Set-Content -Path (Join-Path $Bin "ttg-send.cmd") -Value $cmd -Encoding ASCII
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
$Entries = @($UserPath -split ';' | Where-Object { $_ })
if ($Entries -notcontains $Bin) { [Environment]::SetEnvironmentVariable("Path", (($Entries + $Bin) -join ';'), "User") }
Write-Host "Installed ttg-send to $Bin"

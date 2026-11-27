param([string]$HydraPath = "$PSScriptRoot/../../HydraLuau")
$ErrorActionPreference = "Stop"
$source = (Resolve-Path "$HydraPath/src/Hydra").Path
$target = "$PSScriptRoot/../vendor/Hydra"
$revision = git -C $HydraPath rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw "HydraLuau git revision unavailable" }
New-Item -ItemType Directory -Force $target | Out-Null
Get-ChildItem $target -Filter *.luau -Recurse | Remove-Item
Copy-Item "$source/*" $target -Recurse -Force
Set-Content "$PSScriptRoot/../vendor/HYDRA_REVISION.txt" $revision

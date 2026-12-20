# Runs every offline test with the repo path as argument. Needs LuaJIT (or Lua 5.1) on the PATH, or give it with -Lua.
# ASCII only (Windows PowerShell 5.1).
param([string]$Lua = "luajit")
$repo = Split-Path -Parent $PSScriptRoot
$failed = 0
foreach ($t in Get-ChildItem (Join-Path $PSScriptRoot "*_test.lua")) {
    $out = & $Lua $t.FullName $repo 2>&1 | Out-String
    if ($LASTEXITCODE -eq 0) {
        Write-Host ("ok    " + $t.Name)
    } else {
        $failed++
        Write-Host ("FAIL  " + $t.Name) -ForegroundColor Red
        Write-Host $out
    }
}
if ($failed -gt 0) { Write-Host ("$failed test file(s) failed") -ForegroundColor Red; exit 1 }
Write-Host "all tests ok"

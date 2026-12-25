# The driver's punch, studio page: the game's mirror (small and wide) + four sides, man and woman -> export/acting/punch.html
#   powershell -NoProfile -File tools/punch_studio.ps1      (~1 min)
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
Set-Location (Split-Path $PSScriptRoot)
function Start-Shots([string[]]$sets) {
    $runs = foreach ($s in $sets) { Start-Process $g -ArgumentList $s -PassThru -WindowStyle Hidden }
    foreach ($r in $runs) { if (-not $r.WaitForExit(120000)) { $r.Kill(); Write-Output "timed out: $($r.Id)" } }
}
$tool = "--path . --resolution 640x360 --script res://tools/render_punch.gd"
Start-Shots @(foreach ($who in "m", "f") { foreach ($size in "small", "wide") {
    "--fixed-fps 30 $tool -- --new-game --auto-traits --mirror=$size --only=$who" } })
Start-Shots @("$tool -- --only=m", "$tool -- --only=f")
python tools/make_punch_page.py

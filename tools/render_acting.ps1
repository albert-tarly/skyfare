# Renders one passenger type's acting for review (scripts/acting_demo.gd, docs/passenger_acting_plan.md):
#   powershell -File tools/render_acting.ps1 [-Type WORKER] [-Lang en] [-Frames 7200] [-Suffix _v2] [-Parts IDLE] [-Sex m|f]
# (-Parts: only these demo parts, comma-separated (BOARD, IDLE, TALK1, ..., NONE = just the pickup and the
#  drop-off cut-ins): a quick check of one thing)
# (the demo quits by itself after the drop-off; -Frames is only the upper limit)
# -> export/acting/<type>_<lang>.avi + .mp4 (1600x900, 30 fps, with sound): the pickup cut-in, every line
# of theirs, the idle actions and a bump seen from a camera in the cab (the mirror inset shows the
# player's view), then the drop-off cut-in.
param([string]$Type = "WORKER", [string]$Lang = "en", [int]$Frames = 7200, [string]$Suffix = "", [string]$Parts = "", [string]$Sex = "")
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$dir = Join-Path (Get-Location) "export\acting"
New-Item -ItemType Directory -Force $dir | Out-Null
$out = Join-Path $dir ("{0}_{1}{2}.avi" -f $Type.ToLower(), $Lang, $Suffix)
& $g --path . --write-movie $out --fixed-fps 30 --quit-after $Frames -- --new-game --auto-traits --test-fare "--pax-acting=$Type" "--lang=$Lang" $(if ($Parts) { "--acting-parts=$Parts" }) $(if ($Sex) { "--pax-sex=$Sex" }) 2>&1 |
    Select-String -Pattern "\[acting\]|SCRIPT ERROR|ERROR:"
Write-Host "done: $out"
& powershell -NoProfile -File (Join-Path $PSScriptRoot "avi_to_mp4.ps1") $out

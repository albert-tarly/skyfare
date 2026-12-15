# Joint sliders on a seated passenger's pose: the cab, the idle frozen at a moment, a slider per arm/hand
# joint turn (both arms) + camera; "Copy values" -> lines to paste back to Claude.
#   powershell -NoProfile -File tools/acting_joints.ps1 -Type VIP -Idle glove [-At 0.5] [-Sex f] [-Model 7]
param([string]$Type = "VIP", [string]$Idle = "glove", [double]$At = 0.5, [string]$Sex = "f", [int]$Model = -1)
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path $PSScriptRoot -Parent
$a = @("--path", $root, "--", "--new-game", "--auto-traits", "--test-fare", "--pax-acting=$Type", "--acting-still=$Idle",
	"--acting-at=$At", "--acting-joints", "--lang=en", "--pax-sex=$Sex")
if ($Model -ge 0) { $a += "--pax-model=$Model" }
& $g @a

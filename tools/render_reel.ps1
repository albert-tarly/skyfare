# Renders a vertical 1080x1920 reel with sound, then converts it to .mp4 (tools/avi_to_mp4.ps1):
#   powershell -File tools/render_reel.ps1 [-Out out.avi]          ~1 min gameplay reel (scripts/reel.gd),
#                                                                    default export/reel/skyfare_reel.avi
#   powershell -File tools/render_reel.ps1 -Chase [-Out out.avi]   1-minute rage + police chase reel (scripts/chase_reel.gd),
#                                                                    default export/reel/skyfare_chase_reel.avi
#   powershell -File tools/render_reel.ps1 -Voices [-Out out.avi]  Ukrainian voiced ride reel (scripts/voices_reel.gd):
#                                                                    smog climb, idle line, couple pickup, talk, drop-off
#   powershell -File tools/render_reel.ps1 -Update [-Out out.avi]  0.7.1 promo (scripts/update_reel.gd): logo, random
#                                                                    drivers, Navi, 45-degree turns, sea dive, couple
# A temporary override.cfg sets the portrait window size (--resolution is ignored; borderless, or
# Windows squeezes a window taller than the screen); it is removed afterwards.
param([string]$Out = "", [switch]$Chase, [switch]$Voices, [switch]$Update)
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$name = if ($Update) { "skyfare_update_0.7.1.avi" } elseif ($Voices) { "skyfare_voices_reel.avi" } elseif ($Chase) { "skyfare_chase_reel.avi" } else { "skyfare_reel.avi" }
if (-not $Out) { $Out = Join-Path (Get-Location) "export\reel\$name" }
New-Item -ItemType Directory -Force (Split-Path $Out) | Out-Null
$cfg = Join-Path (Get-Location) "override.cfg"
$text = "[display]`n`nwindow/size/viewport_width=1080`nwindow/size/viewport_height=1920`nwindow/size/borderless=true`n"
[IO.File]::WriteAllText($cfg, $text)
$flags = if ($Update) { @("--reel-update", "--lang=en") } elseif ($Voices) { @("--new-game", "--auto-traits", "--reel-voices", "--lang=uk") } elseif ($Chase) { @("--new-game", "--auto-traits", "--reel-chase", "--lang=en") } else { @("--reel", "--lang=en") }
$frames = if ($Update) { 2400 } elseif ($Voices) { 3000 } elseif ($Chase) { 2100 } else { 4000 }
try {
    & $g --path . --write-movie $Out --fixed-fps 30 --quit-after $frames -- @flags 2>&1 |
        Select-String -Pattern "\[reel\]|\[police\]|SCRIPT ERROR|ERROR:"
} finally {
    Remove-Item $cfg -ErrorAction SilentlyContinue
}
Write-Host "done: $Out"
# Also an .mp4 next to it (H.264 + AAC, the encoder built into Windows) for sharing.
& powershell -NoProfile -File (Join-Path $PSScriptRoot "avi_to_mp4.ps1") $Out

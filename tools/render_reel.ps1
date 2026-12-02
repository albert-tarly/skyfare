# Renders the ~1 minute gameplay reel (scripts/reel.gd) as a vertical 1080x1920 video with sound:
#   powershell -File tools/render_reel.ps1 [out.avi]        (default export/reel/skyfare_reel.avi)
# A temporary override.cfg sets the portrait window size (--resolution is ignored; borderless, or
# Windows squeezes a window taller than the screen); it is removed afterwards.
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$out = if ($args.Count -gt 0) { $args[0] } else { Join-Path (Get-Location) "export\reel\skyfare_reel.avi" }
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
$cfg = Join-Path (Get-Location) "override.cfg"
$text = "[display]`n`nwindow/size/viewport_width=1080`nwindow/size/viewport_height=1920`nwindow/size/borderless=true`n"
[IO.File]::WriteAllText($cfg, $text)
try {
    & $g --path . --write-movie $out --fixed-fps 30 --quit-after 4000 -- --reel --lang=en 2>&1 |
        Select-String -Pattern "\[reel\]|SCRIPT ERROR|ERROR:"
} finally {
    Remove-Item $cfg -ErrorAction SilentlyContinue
}
Write-Host "done: $out"

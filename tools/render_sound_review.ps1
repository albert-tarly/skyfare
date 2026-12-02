# Renders one short video (with sound) per sound case into export/sound_review/ for review.
# Usage (from the project folder):  powershell -File tools/render_sound_review.ps1 [case ...]
# Each clip is a scripted scene (scripts/sound_demo.gd) with a caption naming the sound you hear.
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$cases = [ordered]@{
    "01_engine" = "engine 1300"; "02_thrusters" = "thrusters 1300"; "03_impacts" = "impacts 1300"
    "04_scrape" = "scrape 1300"; "05_alarm" = "alarm 1300"; "06_fuel" = "fuel 1300"; "07_crash" = "crash 1300"
    "08_sonar" = "sonar 700"; "09_smog" = "smog 700"; "10_lanes" = "lanes 1300"; "11_crown" = "crown 2000"
    "12_phone" = "phone 1300"; "13_doors" = "doors 1300"; "14_garage" = "garage -"; "15_ui" = "ui 1300"
}
$out = Join-Path (Get-Location) "export\sound_review"
New-Item -ItemType Directory -Force $out | Out-Null
foreach ($name in $cases.Keys) {
    $which, $y = $cases[$name] -split " "
    if ($args.Count -gt 0 -and -not ($args -contains $which)) { continue }
    $user = @("--new-game", "--sound-demo=$which")
    if ($y -ne "-") { $user += "--spawn-y=$y" }
    Write-Host "rendering $name ..."
    & $g --path . --write-movie "$out\$name.avi" --fixed-fps 30 --resolution 960x540 --quit-after 1200 -- @user 2>&1 |
        Select-String -Pattern "SCRIPT ERROR|ERROR:" | Select-Object -First 5
}
Write-Host "done: $out"

# Cab stills of one passenger type, male and female body side by side (the hand-posing check).
# powershell -NoProfile -File tools/acting_stills.ps1 [-Type WORKER] [-Still window|talk|thumb] [-Shot 4]
#   -> export/acting/stills_<type>.png: columns = male / female body, rows = the last three STILL_SHOTS
#      from -Shot on (acting_demo.gd; with -Shot 4 that is 6 both arms, 7 the lid from the front, 8 from above).
# Prints the "[acting]" debug lines (body model, knee hand slid back N/20 = out of reach).
param([string]$Type = "WORKER", [string]$Still = "window", [int]$Shot = 4)
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path $PSScriptRoot -Parent
$tmp = Join-Path $env:TEMP "skyfare_stills"
$jobs = foreach ($sex in "m", "f") {
	Start-Job {
		param($g, $root, $tmp, $Type, $Still, $Shot, $sex)
		$d = Join-Path $tmp $sex
		Remove-Item -Recurse -Force $d -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $d | Out-Null
		Set-Location $root
		& $g --path . --write-movie "$d\f.png" --fixed-fps 10 --quit-after 900 -- --new-game --auto-traits --test-fare `
			"--pax-acting=$Type" "--acting-still=$Still" "--acting-shots=$Shot" --lang=en "--pax-sex=$sex" 2>&1 |
			Select-String "SCRIPT ERROR|\[acting\]" | Select-Object -First 5
		$n = (Get-ChildItem $d -Filter *.png).Count
		ffmpeg -loglevel error -y -i ("$d\f{0:D8}.png" -f ($n-25)) -i ("$d\f{0:D8}.png" -f ($n-15)) -i ("$d\f{0:D8}.png" -f ($n-5)) `
			-filter_complex "[0]scale=800:450[a];[1]scale=800:450[b];[2]scale=800:450[c];[a][b][c]vstack=3" "$d\s.png"
	} -ArgumentList $g, $root, $tmp, $Type, $Still, $Shot, $sex
}
Wait-Job $jobs | Receive-Job
$out = Join-Path $root ("export\acting\stills_{0}.png" -f $Type.ToLower())
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
ffmpeg -loglevel error -y -i "$tmp\m\s.png" -i "$tmp\f\s.png" -filter_complex hstack $out
Write-Output $out

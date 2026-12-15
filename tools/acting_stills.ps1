# Cab stills of one passenger type, male and female body side by side (the hand-posing check).
# powershell -NoProfile -File tools/acting_stills.ps1 [-Type WORKER] [-Still window|talk|thumb] [-Shot 4]
#   -> export/acting/stills_<type>.png: columns = male / female body, rows = the last three STILL_SHOTS
#      from -Shot on (acting_demo.gd; with -Shot 4 that is 6 both arms, 7 the lid from the front, 8 from above).
#   -Pick 0,6,9: those STILL_SHOTS instead, one row each (-Shot must not be above the first).
# Prints the "[acting]" debug lines (body model, knee hand slid back N/20 = out of reach).
#   -ModelM 2 -ModelF 7: force those body models (Models.PEOPLE index; else the type's random pick).
#   -At 0.5: an idle (-Still sip, watch...) held at that share of its length (else it stays at its start).
param([string]$Type = "WORKER", [string]$Still = "window", [int]$Shot = 4, [string]$Pick = "", [string]$At = "-1", [int]$ModelM = -1, [int]$ModelF = -1)
$LAST = 13   # the last STILL_SHOTS index (acting_demo.gd)
$picks = if ($Pick) { @($Pick -split "," | ForEach-Object { [int]$_ }) } else { @(($LAST - 2), ($LAST - 1), $LAST) }
if ($Pick -and $picks[0] -lt $Shot) { $Shot = ($picks | Measure-Object -Minimum).Minimum }
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path $PSScriptRoot -Parent
$tmp = Join-Path $env:TEMP "skyfare_stills"
$jobs = foreach ($sex in "m", "f") {
	Start-Job {
		param($g, $root, $tmp, $Type, $Still, $Shot, $sex, $picks, $LAST, $At, $model)
		$d = Join-Path $tmp $sex
		Remove-Item -Recurse -Force $d -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $d | Out-Null
		Set-Location $root
		& $g --path . --write-movie "$d\f.png" --fixed-fps 10 --quit-after 900 -- --new-game --auto-traits --test-fare `
			"--pax-acting=$Type" "--acting-still=$Still" "--acting-shots=$Shot" "--acting-at=$At" --lang=en "--pax-sex=$sex" "--pax-model=$model" 2>&1 |
			Select-String "SCRIPT ERROR|\[acting\]" | Select-Object -First 5
		$n = (Get-ChildItem $d -Filter *.png).Count
		$ins = @(); $f = ""; $v = ""; $i = 0
		foreach ($k in $picks) {
			$ins += "-i"; $ins += ("$d\f{0:D8}.png" -f ($n - 5 - 10 * ($LAST - $k)))
			$f += "[$i]scale=800:450[v$i];"; $v += "[v$i]"; $i++
		}
		ffmpeg -loglevel error -y @ins -filter_complex ($f + $v + "vstack=$i") "$d\s.png"
	} -ArgumentList $g, $root, $tmp, $Type, $Still, $Shot, $sex, $picks, $LAST, $At, $(if ($sex -eq "m") { $ModelM } else { $ModelF })
}
Wait-Job $jobs | Receive-Job
$out = Join-Path $root ("export\acting\stills_{0}{1}.png" -f $Type.ToLower(), $(if ($Still -ne "window") { "_$Still" } else { "" }))
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
ffmpeg -loglevel error -y -i "$tmp\m\s.png" -i "$tmp\f\s.png" -filter_complex hstack $out
Write-Output $out

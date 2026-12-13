# Photos of one acting pose per option, both bodies in parallel (picker pages for the owner).
# powershell -NoProfile -File tools/acting_photos.ps1 [-Type WORKER] [-Mode neck|tune] [-Out export/hand_neck]
#   -> <Out>/<m|f>_<option>_<shot>.png, one per "[tune] frame N <name> <option> <shot>" line the demo prints.
#   neck = --acting-neck (each PaxActing.NECK_STYLES entry from STILL_SHOTS 0/9/10; add temporary entries to compare),
#   tune = --acting-tune (acting_demo.gd `_tune` rows: offsets in cm). The first entry is a warm-up the next
#   shot of the same name overwrites (the hand is still on its way from the knee). ~3 min.
param([string]$Type = "WORKER", [string]$Mode = "neck", [string]$Out = "export/hand_neck")
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path $PSScriptRoot -Parent
$outDir = Join-Path $root $Out
New-Item -ItemType Directory -Force $outDir | Out-Null
$jobs = foreach ($sex in "m", "f") {
	Start-Job {
		param($g, $root, $outDir, $Type, $Mode, $sex)
		$d = Join-Path $env:TEMP "skyfare_photos_$sex"
		Remove-Item -Recurse -Force $d -ErrorAction SilentlyContinue; New-Item -ItemType Directory $d | Out-Null
		Set-Location $root
		$log = & $g --path . --write-movie "$d\f.png" --fixed-fps 10 --quit-after 1400 -- --new-game --auto-traits --test-fare `
			"--pax-acting=$Type" "--acting-$Mode" --lang=en "--pax-sex=$sex" 2>&1
		foreach ($l in $log) {
			if ("$l" -match '\[tune\] frame (\d+) (\w+) (-?\d+) (\d+)') {
				$src = "$d\f{0:D8}.png" -f [int]$matches[1]
				if (Test-Path $src) { Copy-Item $src "$outDir\${sex}_$($matches[3])_$($matches[4]).png" } else { "missing $src" }
			}
		}
		$log | Select-String "SCRIPT ERROR" | Select-Object -First 5
	} -ArgumentList $g, $root, $outDir, $Type, $Mode, $sex
}
Wait-Job $jobs | Receive-Job
(Get-ChildItem $outDir -Filter *.png).Count

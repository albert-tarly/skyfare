# Makes the trial takes listed in tools/voice_trials.txt (variants of single takes: other tags, settings,
# spellings) into export/voice_trials/<lang>_<id>/<n>/, and builds export/voice_trials.html where the owner
# picks one per take (or keeps the one in the game). The page writes "lang/id = n" lines to paste back;
# then copy that variant into assets/audio/voice and make its settings the line's own in make_voices.ps1.
#
#   powershell -File tools/voice_trials.ps1                 # every take in the file
#   powershell -File tools/voice_trials.ps1 -Only uk/home_tv_5_m
#   powershell -File tools/voice_trials.ps1 -PageOnly       # just rebuild the page
param([string[]]$Only = @(), [switch]$PageOnly)
$ErrorActionPreference = "Stop"
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$root = Split-Path -Parent $PSScriptRoot
$outRoot = Join-Path $root "export/voice_trials"
function Esc([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }

# Parse the trials: take -> list of @{ label; params }
$takes = [ordered]@{}
foreach ($l in (Get-Content -Path (Join-Path $PSScriptRoot "voice_trials.txt") -Encoding UTF8)) {
    if ($l.Trim() -eq "" -or $l.TrimStart().StartsWith("#")) { continue }
    $p = $l -split "\|", 3
    if ($p.Count -lt 3) { continue }
    $take = $p[0].Trim()
    $params = @{}
    foreach ($a in ($p[2] -split " ~ ")) {
        $a = $a.Trim()
        if ($a -eq "") { continue }
        if ($a -match "^(\w+)=(.*)$") {
            $name = $Matches[1]; $value = $Matches[2]
            if ($name -eq "Tags" -and $value -ne "" -and -not $value.EndsWith(" ")) { $value += " " }
            if ($name -eq "After" -and $value -ne "" -and -not $value.StartsWith(" ")) { $value = " " + $value }
            if ($name -eq "Stability") { $value = [double]$value }
            $params[$name] = $value
        } else {
            $params[$a] = $true
        }
    }
    if (-not $takes.Contains($take)) { $takes[$take] = New-Object System.Collections.ArrayList }
    [void]$takes[$take].Add(@{ label = $p[1].Trim(); params = $params })
}

$csv = Import-Csv -Path (Join-Path $root "i18n/strings.csv") -Encoding UTF8
$byKey = @{}
foreach ($row in $csv) { $byKey[$row.keys] = $row }
function KeyOf([string]$id) {
    if ($id -match '^home_tv_news_(\d+)$') { return "HOME_TV_NEWS_$($Matches[1])" }
    if ($id -match '^home_([a-z]+)_(\d+)_[mf]$') { return "HOME_SAY_$($Matches[1].ToUpper())_$($Matches[2])" }
    if ($id -match '^driver_rage_(\d+)_[mf]$') { return "DRIVER_RAGE_$($Matches[1])" }
    if ($id -match '^cop_rights_(\d+)$') { return "CUT_RIGHTS_$($Matches[1])" }
    if ($id -eq "cop_smog") { return "CUT_COP_SMOG" }
    if ($id -eq "cop_lost") { return "CUT_COP_LOST" }
    return ""
}

if (-not $PageOnly) {
    foreach ($take in $takes.Keys) {
        if ($Only.Count -gt 0 -and -not ($Only -contains $take)) { continue }
        $lang, $id = $take -split "/", 2
        $n = 0
        foreach ($v in $takes[$take]) {
            $n++
            $dir = Join-Path $outRoot "$($lang)_$id/$n"
            $args2 = @{ Force = $true; Langs = @($lang); Only = @($id); OutDir = $dir }
            foreach ($k in $v.params.Keys) { $args2[$k] = $v.params[$k] }
            $made = & (Join-Path $PSScriptRoot "make_voices.ps1") @args2 | Where-Object { $_ -like "made*" }
            "$take #$n ($($v.label)): $made"
        }
    }
}

# The pick page.
$t = (Get-Date).Ticks
$sb = New-Object System.Text.StringBuilder
foreach ($take in $takes.Keys) {
    $lang, $id = $take -split "/", 2
    $key = KeyOf $id
    $cap = if ($key -and $byKey[$key]) { $byKey[$key].$lang } else { "" }
    $name = $take.Replace("/", "_")
    [void]$sb.Append("<div class='take'><h3>$(Esc $take)</h3><div class='cap'>$(Esc $cap)</div><table>")
    [void]$sb.Append("<tr><td><label><input type='radio' name='$name' value='0' checked> keep the one in the game</label></td>" +
        "<td><audio controls preload='none' src='../assets/audio/voice/$lang/$id.mp3?v=$t'></audio></td></tr>")
    $n = 0
    foreach ($v in $takes[$take]) {
        $n++
        [void]$sb.Append("<tr><td><label><input type='radio' name='$name' value='$n'> $n. $(Esc $v.label)</label></td>" +
            "<td><audio controls preload='none' src='voice_trials/$($lang)_$id/$n/$lang/$id.mp3?v=$t'></audio></td></tr>")
    }
    [void]$sb.Append("</table></div>")
}
$html = @"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Skyfare voice trials</title>
<style>
body { font: 14px system-ui, sans-serif; background: #15161a; color: #ddd; margin: 20px; padding-bottom: 150px; }
.take { border-bottom: 1px solid #333; padding: 6px 0 12px; } h3 { color: #fc6; margin: 8px 0 2px; }
.cap { color: #aaa; margin-bottom: 6px; } td { padding: 3px 10px 3px 0; } audio { width: 260px; height: 30px; }
label { cursor: pointer; }
#out { position: fixed; left: 0; right: 0; bottom: 0; background: #222; padding: 10px 20px; border-top: 2px solid #f90; }
textarea { width: 100%; height: 70px; background: #111; color: #fc6; font: 13px monospace; }
</style></head><body>
<h1>Voice trials: pick the best take for each line</h1>
<p>For each line: the take in the game now, then the variants. Pick one (or keep the game's), press Copy, paste it into the chat.</p>
$($sb.ToString())
<div id="out"><button onclick="copyOut()">Copy</button><textarea id="res" readonly></textarea></div>
<script>
const KEY = "skyfare_voice_trials";
const saved = JSON.parse(localStorage.getItem(KEY) || "{}");
document.querySelectorAll("input[type=radio]").forEach(r => { if (saved[r.name] === r.value) r.checked = true; r.onchange = update; });
function update() {
  const st = {}; const lines = [];
  document.querySelectorAll("input[type=radio]:checked").forEach(r => { st[r.name] = r.value; lines.push(r.name.replace("_", "/") + " = " + r.value); });
  localStorage.setItem(KEY, JSON.stringify(st));
  document.getElementById("res").value = lines.join("\n");
}
document.querySelectorAll("audio").forEach(a => a.onplay = () => document.querySelectorAll("audio").forEach(o => { if (o !== a) o.pause(); }));
function copyOut() { const t = document.getElementById("res"); t.select(); navigator.clipboard.writeText(t.value); }
update();
</script></body></html>
"@
$out = Join-Path $root "export/voice_trials.html"
[IO.File]::WriteAllText($out, $html, (New-Object System.Text.UTF8Encoding($false)))
"Wrote $out"

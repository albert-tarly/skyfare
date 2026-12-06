# Builds export/voice_review.html: every recorded voice line (assets/audio/voice/<lang>/*), its caption,
# a player per language and a "redo" tick. Ticks are kept in the browser; the page writes the
# make_voices.ps1 commands for the ticked takes (copy them into the chat).
#
#   powershell -File tools/make_voice_review.ps1                 # every line
#   powershell -File tools/make_voice_review.ps1 -Filter home_   # only ids starting with home_
param([string]$Filter = "")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$langs = @("en", "uk", "ru")

$csv = Import-Csv -Path (Join-Path $root "i18n/strings.csv") -Encoding UTF8
$byKey = @{}
foreach ($row in $csv) { $byKey[$row.keys] = $row }

# The CSV key a clip id speaks (same pairs as make_voices.ps1).
function KeyOf([string]$id) {
    if ($id -match '^home_tv_news_(\d+)$') { return "HOME_TV_NEWS_$($Matches[1])" }
    if ($id -match '^home_([a-z]+)_(\d+)_[mf]$') { return "HOME_SAY_$($Matches[1].ToUpper())_$($Matches[2])" }
    if ($id -match '^driver_rage_(\d+)_[mf]$') { return "DRIVER_RAGE_$($Matches[1])" }
    if ($id -match '^cop_rights_(\d+)$') { return "CUT_RIGHTS_$($Matches[1])" }
    if ($id -eq "cop_smog") { return "CUT_COP_SMOG" }
    if ($id -eq "cop_lost") { return "CUT_COP_LOST" }
    return ""
}
function Who([string]$id) {
    if ($id -match '_m$') { return "male driver" }
    if ($id -match '_f$') { return "female driver" }
    if ($id -like "home_tv_news_*") { return "TV anchor" }
    if ($id -like "cop_*") { return "police" }
    return ""
}
function Esc([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }

$ids = [ordered]@{}
foreach ($lang in $langs) {
    $dir = Join-Path $root "assets/audio/voice/$lang"
    if (-not (Test-Path $dir)) { continue }
    Get-ChildItem $dir -File | Where-Object { $_.Extension -in ".mp3", ".ogg" } | Sort-Object Name | ForEach-Object {
        $id = $_.BaseName
        if ($Filter -and -not $id.StartsWith($Filter)) { return }
        if (-not $ids.Contains($id)) { $ids[$id] = @{} }
        $ids[$id][$lang] = @{ src = "../assets/audio/voice/$lang/$($_.Name)?v=$($_.LastWriteTime.Ticks)"; made = $_.LastWriteTime }   # ?v= = a new take gets a new link (browsers keep old audio otherwise)
    }
}

$rows = New-Object System.Text.StringBuilder
foreach ($id in $ids.Keys) {
    $key = KeyOf $id
    $row = if ($key) { $byKey[$key] } else { $null }
    [void]$rows.Append("<tr><td class='id'><b>$(Esc $id)</b><br><span class='who'>$(Esc (Who $id))</span></td>")
    foreach ($lang in $langs) {
        $text = if ($row) { $row.$lang } else { "" }
        $take = $ids[$id][$lang]
        $src = if ($take) { $take.src } else { "" }
        $made = if ($take) { $take.made.ToString("dd.MM HH:mm") } else { "" }
        if ($src) {
            [void]$rows.Append("<td><div class='cap'>$(Esc $text)</div><audio controls preload='none' src='$src'></audio>" +
                "<label><input type='checkbox' data-take='$lang/$id'> redo</label> <span class='who'>recorded $made</span></td>")
        } else {
            [void]$rows.Append("<td class='none'>no take</td>")
        }
    }
    [void]$rows.Append("</tr>`n")
}

$html = @"
<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Skyfare voice review</title>
<style>
body { font: 14px system-ui, sans-serif; background: #15161a; color: #ddd; margin: 20px; }
h1 { font-size: 20px; } p { color: #aaa; }
table { border-collapse: collapse; width: 100%; }
td { border-bottom: 1px solid #333; padding: 8px; vertical-align: top; width: 30%; }
td.id { width: 10%; } .who { color: #888; font-size: 12px; }
.cap { margin-bottom: 4px; } audio { width: 100%; height: 32px; }
label { color: #f90; cursor: pointer; } tr.bad { background: #3a2410; } .none { color: #666; }
#out { position: sticky; bottom: 0; background: #222; padding: 10px; border-top: 2px solid #f90; }
textarea { width: 100%; height: 90px; background: #111; color: #fc6; font: 13px monospace; }
button { margin-right: 8px; }
</style></head><body>
<h1>Skyfare voice review ($($ids.Count) lines)</h1>
<p>Play each take and tick <b>redo</b> on the bad ones (odd accent, cut off, wrong tone). Ticks are kept in this browser.
Then press Copy and paste the text into the chat with what is wrong.</p>
<table>
<tr><th></th><th>English</th><th>Ukrainian</th><th>Russian</th></tr>
$($rows.ToString())
</table>
<div id="out"><button onclick="copyOut()">Copy</button><button onclick="clearAll()">Clear ticks</button>
<span id="count"></span><textarea id="cmd" readonly></textarea></div>
<script>
const KEY = "skyfare_voice_redo";
const saved = new Set(JSON.parse(localStorage.getItem(KEY) || "[]"));
const boxes = [...document.querySelectorAll("input[data-take]")];
function update() {
  const ticked = boxes.filter(b => b.checked).map(b => b.dataset.take);
  localStorage.setItem(KEY, JSON.stringify(ticked));
  boxes.forEach(b => b.closest("tr").classList.toggle("bad", [...b.closest("tr").querySelectorAll("input")].some(x => x.checked)));
  const byLang = {};
  ticked.forEach(t => { const [l, id] = t.split("/"); (byLang[l] = byLang[l] || []).push(id); });
  document.getElementById("cmd").value = Object.keys(byLang).map(l =>
    "powershell -File tools/make_voices.ps1 -Force -Langs " + l + " -Only " + byLang[l].join(",")).join("\n");
  document.getElementById("count").textContent = ticked.length + " take(s) to redo";
}
boxes.forEach(b => { b.checked = saved.has(b.dataset.take); b.onchange = update; });
// One take at a time.
document.querySelectorAll("audio").forEach(a => a.onplay = () => document.querySelectorAll("audio").forEach(o => { if (o !== a) o.pause(); }));
function copyOut() { const t = document.getElementById("cmd"); t.select(); navigator.clipboard.writeText(t.value); }
function clearAll() { boxes.forEach(b => b.checked = false); update(); }
update();
</script></body></html>
"@
$outDir = Join-Path $root "export"
New-Item -ItemType Directory -Force $outDir | Out-Null
$out = Join-Path $outDir "voice_review.html"
[IO.File]::WriteAllText($out, $html, (New-Object System.Text.UTF8Encoding($false)))
"Wrote $out ($($ids.Count) lines). Open it in a browser."

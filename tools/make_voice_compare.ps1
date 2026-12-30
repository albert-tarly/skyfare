# Builds export/voice_compare.html: the takes in a trial folder (make_voices.ps1 -OutDir <folder>) next to
# the current game takes (assets/audio/voice), per language, with an "old / new" pick per take.
#
#   powershell -File tools/make_voice_compare.ps1 -New export/voice_ab/partier_drunk_v2 [-Label "drunk v2"]
#   several trials side by side (one pick among old + each): -New dirA,dirB -Names v3a,v3b
# Takes shown = those in any trial folder (a decided take is moved/deleted from all of them = "settled").
param([Parameter(Mandatory = $true)][string[]]$New, [string]$OldName = "old", [string[]]$Names = @(), [string]$Label = "new", [string]$Filter = "", [string]$Out = "export/voice_compare.html", [string]$Hints = "")   # -Out: another page in export/
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$langs = @("en", "uk", "ru")
$New = @($New | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$Names = @($Names | ForEach-Object { $_ -split "," } | Where-Object { $_ })
if ($Names.Count -lt $New.Count) { $Names = $(if ($New.Count -eq 1) { @("new") } else { 1..$New.Count | ForEach-Object { "new$_" } }) }
$dirs = @($New | ForEach-Object { if ([IO.Path]::IsPathRooted($_)) { $_ } else { Join-Path $root $_ } })
$newDir = $dirs[0]
$csv = Import-Csv -Path (Join-Path $root "i18n/strings.csv") -Encoding UTF8
$byKey = @{}
foreach ($row in $csv) { $byKey[$row.keys] = $row }
function KeyOf([string]$id) {
    if ($id -match '^cop_rights_(\d)$') { return "CUT_RIGHTS_$($Matches[1])" }
    if ($id -match '^(driver_rage_\d+)_[mf]$|^(home_tv_news_\d)$') { return "$($Matches[1])$($Matches[2])".ToUpper() }
    if ($id -match '^(self_.+)_[mf]$') { return $Matches[1].ToUpper() }
    if ($id -like "pax_couple_*") { return $(if ($byKey[$id.ToUpper()]) { $id.ToUpper() } else { $id.ToUpper() -replace "_(MM|FF)$", "" }) }
    if ($id -match '^((news|ad|jingle|open|close)_(crown|palace)|scan_police)_\d+$') { return $id.ToUpper() }   # the radio's announcers
    if ($id -match '^(pax_.+)_[mf]$') { return $Matches[1].ToUpper() }
    return ""
}
# -Hints <file>: a line under a caption, "lang/id | what the candidates are" per line (UTF-8)
$hint = @{}
if ($Hints) { foreach ($l in Get-Content (Join-Path $root $Hints) -Encoding UTF8) { $q = $l -split " \| ", 2; if ($q.Count -eq 2) { $hint[$q[0].Trim()] = $q[1].Trim() } } }
function Esc([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }
function Rel([string]$p) { "../" + $p.Substring($root.Length + 1).Replace("\", "/") + "?v=" + (Get-Item $p).LastWriteTime.Ticks }

$ids = @(Get-ChildItem @($dirs | ForEach-Object { $d = $_; $langs | ForEach-Object { Join-Path $d $_ } }) -Filter *.mp3 -ErrorAction SilentlyContinue |
    ForEach-Object BaseName | Where-Object { -not $Filter -or $_.StartsWith($Filter) } | Sort-Object -Unique)
$rows = New-Object System.Text.StringBuilder
foreach ($id in $ids) {
    $row = $byKey[(KeyOf $id)]
    $who = if ($id -match '^scan_') { "police, scanner" } elseif ($id -match '^pax_couple_') { $(if ($id -match '_mm$|_p2$') { "second voice" } else { "first voice" }) + $(if ($id -match '_mm$') { ", two men" } elseif ($id -match '_ff$') { ", two women" }) } elseif ($id -match '^pax_') { $(if ($id -match '_f$') { "female" } else { "male" }) } elseif ($id -match '_crown_\d') { "Diamond Station" } elseif ($id -match '_palace_\d') { "Rich FM" } elseif ($id -match '_f$') { "female" } else { "male" }
    [void]$rows.Append("<tr><td class='id'><b>$(Esc $id)</b><br><span class='who'>$who</span></td>")
    foreach ($lang in $langs) {
        $text = if ($row) { $row.$lang } else { "" }
        $forms = $text -split "\|"
        if ($forms.Count -gt 1) { $text = $(if ($id -match '_f$') { $forms[1] } else { $forms[0] }) }
        $old = Join-Path $root "assets/audio/voice/$lang/$id.mp3"
        $nw = Join-Path $newDir "$lang/$id.mp3"
        if (-not @($dirs | Where-Object { Test-Path (Join-Path $_ "$lang/$id.mp3") }).Count) { [void]$rows.Append("<td class='done'>settled</td>"); continue }   # no trial take left = already decided
        [void]$rows.Append("<td><div class='cap'>$(Esc $text)</div>$(if ($hint["$lang/$id"]) { "<div class='who'>$(Esc $hint["$lang/$id"])</div>" })")
        $cands = @(, @($OldName, $old))
        for ($i = 0; $i -lt $dirs.Count; $i++) { $cands += , @($Names[$i], (Join-Path $dirs[$i] "$lang/$id.mp3")) }
        foreach ($p in $cands) {
            if (Test-Path $p[1]) {
                [void]$rows.Append("<div class='take'><label><input type='radio' name='$lang/$id' value='$(Esc $p[0])'> $(Esc $p[0])</label>" +
                    "<audio controls preload='none' src='$(Rel $p[1])'></audio></div>")
            }
        }
        [void]$rows.Append("<div class='take'><label class='nei'><input type='radio' name='$lang/$id' value='neither'> neither</label></div>")   # an explicit pick: a radio can't be unticked
        [void]$rows.Append("<input class='note' data-take='$lang/$id' placeholder='what is wrong?'></td>")
    }
    [void]$rows.Append("</tr>`n")
}
$html = @"
<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Skyfare voice compare</title>
<style>
body { font: 14px system-ui, sans-serif; background: #15161a; color: #ddd; margin: 20px; }
h1 { font-size: 20px; } p { color: #aaa; }
table { border-collapse: collapse; width: 100%; }
td { border-bottom: 1px solid #333; padding: 8px; vertical-align: top; width: 30%; }
td.id { width: 10%; } .who { color: #888; font-size: 12px; } .cap { margin-bottom: 4px; }
.take { display: flex; align-items: center; gap: 6px; margin: 2px 0; } .take label { width: 66px; white-space: nowrap; color: #f90; cursor: pointer; } .take label.nei { width: auto; color: #999; }
.quick { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 4px; } .quick button { font: 12px system-ui, sans-serif; padding: 5px 9px; border-radius: 12px; border: 1px solid #555; background: #222; color: #bbb; cursor: pointer; } .quick button.on { background: #f90; color: #111; border-color: #f90; }
.note { width: 100%; box-sizing: border-box; margin-top: 4px; background: #111; color: #fc6; border: 1px solid #444; padding: 4px; }
td.done { color: #555; font-size: 12px; }
audio { flex: 1; height: 30px; min-width: 0; }
#out { position: sticky; bottom: 0; background: #222; padding: 10px; border-top: 2px solid #f90; }
textarea { width: 100%; height: 80px; background: #111; color: #fc6; font: 13px monospace; }
@media (max-width: 900px) { tr, td { display: block; width: auto !important; } }
</style></head><body>
<h1>Skyfare voice compare: old vs $(Esc $Label) ($($ids.Count) takes)</h1>
<p><b>old</b> = what is in the game now, <b>$(Esc ($Names -join " / "))</b> = the trial take(s). Pick the best one per take (or leave it blank and say what is wrong),
then press Copy and paste the text into the chat. Picks are kept in this browser.</p>
<table><tr><th></th><th>English</th><th>Ukrainian</th><th>Russian</th></tr>
$($rows.ToString())
</table>
<div id="out"><button onclick="copyOut()">Copy</button> <span id="count"></span><textarea id="res" readonly></textarea></div>
<script>
const KEY = "skyfare_voice_compare_$(Esc $Label)";
const store = (() => { try { localStorage.getItem(KEY); return localStorage } catch { return null } })();
const saved = JSON.parse((store && store.getItem(KEY)) || "{}");
const radios = [...document.querySelectorAll("input[type=radio]")];
const notes = [...document.querySelectorAll("input.note")];
radios.forEach(r => { r.checked = saved[r.name] === r.value; r.onchange = update; });
notes.forEach(n => { n.value = saved["note:" + n.dataset.take] || ""; n.oninput = update; });
// Quick comments: a click adds the words to the note, another click takes them out.
const QUICK = ["fade 70ms", "cuts off too early", "cut off the silence", "cut off the breath", "denoise", "redo myself"];
const words = n => n.value.split(",").map(w => w.trim()).filter(w => w);
function chips(n) { [...n.previousElementSibling.children].forEach(b => b.classList.toggle("on", words(n).includes(b.textContent))); }
notes.forEach(n => {
  const row = document.createElement("div");
  row.className = "quick";
  QUICK.forEach(q => {
    const b = document.createElement("button");
    b.type = "button"; b.textContent = q;
    b.onclick = () => { const w = words(n); n.value = (w.includes(q) ? w.filter(x => x !== q) : [...w, q]).join(", "); update(); chips(n); };
    row.append(b);
  });
  n.before(row);
  n.addEventListener("input", () => chips(n));
  chips(n);
});
function update() {
  const picks = {}, said = {};
  radios.filter(r => r.checked).forEach(r => picks[r.name] = r.value);
  notes.filter(n => n.value.trim()).forEach(n => said[n.dataset.take] = n.value.trim());
  const keep = Object.assign({}, picks);
  Object.keys(said).forEach(k => keep["note:" + k] = said[k]);
  if (store) store.setItem(KEY, JSON.stringify(keep));
  const tally = {};
  Object.values(picks).forEach(v => tally[v] = (tally[v] || 0) + 1);
  const sum = Object.keys(tally).map(v => tally[v] + " " + v).join(", ") || "nothing picked";
  document.getElementById("count").textContent = sum + "; " + Object.keys(said).length + " comment(s)";
  const takes = [...new Set([...Object.keys(picks), ...Object.keys(said)])].sort();
  document.getElementById("res").value = "$(Esc $Label) compare: " + sum + "\n" +
    takes.map(k => k + " = " + (picks[k] || "neither") + (said[k] ? "  # " + said[k] : "")).join("\n");
}
document.querySelectorAll("audio").forEach(a => a.onplay = () => document.querySelectorAll("audio").forEach(o => { if (o !== a) o.pause(); }));
function copyOut() { const t = document.getElementById("res"); t.select(); navigator.clipboard.writeText(t.value); }
update();
</script></body></html>
"@
$out = Join-Path $root $Out
[IO.File]::WriteAllText($out, $html, (New-Object System.Text.UTF8Encoding($false)))
"Wrote $out ($($ids.Count) takes). Open it in a browser."

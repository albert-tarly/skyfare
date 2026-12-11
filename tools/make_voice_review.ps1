# Builds export/voice_review.html: every recorded voice line (assets/audio/voice/<lang>/*), its caption,
# a player per language and a "redo" tick. Ticks are kept in the browser; the page writes the
# make_voices.ps1 commands for the ticked takes (copy them into the chat).
#
#   powershell -File tools/make_voice_review.ps1                 # every line
#   powershell -File tools/make_voice_review.ps1 -Filter home_   # only ids starting with home_ (a regex: "pax_couple_.*_(mm|ff)$|.*_same_")
param([string]$Filter = "", [string]$Out = "")   # -Out export/review/exec.html: another page than export/voice_review.html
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
    if ($id -match '^self_(.+)_(\d+)_[mf]$') { return "SELF_$($Matches[1].ToUpper())_$($Matches[2])" }
    if ($id -like "pax_couple_*") {   # same-sex pairs: their own row <KEY>_MM/_FF if any, else the base row
        if ($byKey.Contains($id.ToUpper())) { return $id.ToUpper() }
        return ($id -replace '_(mm|ff)$', '').ToUpper()
    }
    if ($id -match '^(pax_.+)_[mf]$') { return $Matches[1].ToUpper() }
    return ""
}
# The take's gender ("male|female" captions show that form): the last _m/_f, the couple's _p2 = her.
function FormOf([string]$id) {
    if ($id -like "pax_couple_*") {
        if ($id -match '_mm$') { return "m" }; if ($id -match '_ff$') { return "f" }
        if ($id -match '_p2$') { return "f" } else { return "m" }
    }
    if ($id -match '_f$') { return "f" } else { return "m" }
}
function Who([string]$id) {
    if ($id -match '^pax_([a-z]+)_') {
        $type = $Matches[1]
        if ($id -match '_d_[mf]$') { return "$type - " + $(if ($id -match '_f$') { "female driver" } else { "male driver" }) }
        if ($type -eq "couple") {
            if ($id -match '_mm$') { return "two men - " + $(if ($id -match '_p2_mm$') { "second man (her lines)" } else { "him" }) }
            if ($id -match '_ff$') { return "two women - " + $(if ($id -match '_p2_ff$') { "her" } else { "second woman (his lines)" }) }
            return "couple - " + $(if ($id -match '_p2$') { "her" } else { "him" })
        }
        if ($id -match '_same_[mf]$') { return "$type - " + $(if ($id -match '_f$') { "woman with a wife" } else { "man with a husband" }) }
        return "$type - " + $(if ($id -match '_f$') { "female passenger" } else { "male passenger" })
    }
    if ($id -like "self_*") { return "self-talk - " + $(if ($id -match '_f$') { "female driver" } else { "male driver" }) }
    if ($id -match '_m$') { return "male driver" }
    if ($id -match '_f$') { return "female driver" }
    if ($id -like "home_tv_news_*") { return "TV anchor" }
    if ($id -like "cop_*") { return "police" }
    return ""
}
function Esc([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }

# Pages one folder deeper (export/review/) need ../../ to reach assets.
$rel = if ($Out -and ($Out -replace "\\", "/") -match "^export/[^/]+/") { "../.." } else { ".." }
$ids = [ordered]@{}
foreach ($lang in $langs) {
    $dir = Join-Path $root "assets/audio/voice/$lang"
    if (-not (Test-Path $dir)) { continue }
    Get-ChildItem $dir -File | Where-Object { $_.Extension -in ".mp3", ".ogg" } | Sort-Object Name | ForEach-Object {
        $id = $_.BaseName
        if ($Filter -and -not ($id -match "^($Filter)")) { return }   # a prefix, or a regex ("a|b", ".*_mm$")
        if (-not $ids.Contains($id)) { $ids[$id] = @{} }
        $ids[$id][$lang] = @{ src = "$rel/assets/audio/voice/$lang/$($_.Name)?v=$($_.LastWriteTime.Ticks)"; made = $_.LastWriteTime }   # ?v= = a new take gets a new link (browsers keep old audio otherwise)
    }
}

$rows = New-Object System.Text.StringBuilder
foreach ($id in $ids.Keys) {
    $key = KeyOf $id
    $row = if ($key) { $byKey[$key] } else { $null }
    [void]$rows.Append("<tr><td class='id'><b>$(Esc $id)</b><br><span class='who'>$(Esc (Who $id))</span></td>")
    foreach ($lang in $langs) {
        $text = if ($row) { $row.$lang } else { "" }
        $forms = $text -split "\|"
        if ($forms.Count -gt 1) { $text = $(if ((FormOf $id) -eq "f") { $forms[1] } else { $forms[0] }) }
        $take = $ids[$id][$lang]
        $src = if ($take) { $take.src } else { "" }
        $made = if ($take) { $take.made.ToString("dd.MM HH:mm") } else { "" }
        if ($src) {
            [void]$rows.Append("<td><div class='cap'>$(Esc $text)</div><audio controls preload='none' src='$src'></audio>" +
                "<label><input type='checkbox' data-take='$lang/$id'> redo</label> <span class='who'>recorded $made</span>" +
                "<input class='note' data-note='$lang/$id' placeholder='what is wrong?'></td>")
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
button { margin-right: 8px; } td.playing { outline: 2px solid #4af; background: #1d2a3a; }
.note { width: 100%; box-sizing: border-box; margin-top: 4px; background: #111; color: #fc6; border: 1px solid #444; padding: 4px; }
</style></head><body>
<h1>Skyfare voice review ($($ids.Count) lines)</h1>
<p>Play each take and tick <b>redo</b> on the bad ones, with a word on what is wrong (typing a comment ticks it). Ticks and comments are kept in this browser.
Then press Copy and paste the text into the chat with what is wrong.</p>
<table>
<tr><th></th><th>English</th><th>Ukrainian</th><th>Russian</th></tr>
$($rows.ToString())
</table>
<div id="out"><button onclick="playAll()">&#9654; Play all</button><button onclick="stopAll()">&#9632; Stop</button>
<select id="lang"><option value="all">all languages</option><option value="en">English</option><option value="uk">Ukrainian</option><option value="ru">Russian</option></select>
<label><input type="checkbox" id="auto" checked> auto-play next</label> &nbsp;
<button onclick="copyOut()">Copy</button><button onclick="clearAll()">Clear ticks</button>
<span id="count"></span><textarea id="cmd" readonly></textarea></div>
<script>
const KEY = "skyfare_voice_redo$Filter";
const store = (() => { try { localStorage.getItem(KEY); return localStorage } catch { return null } })();
let saved = JSON.parse((store && store.getItem(KEY)) || "{}");
if (Array.isArray(saved)) saved = { ticks: saved, notes: {} };
saved.ticks = new Set(saved.ticks || []); saved.notes = saved.notes || {};
const boxes = [...document.querySelectorAll("input[type=checkbox][data-take]")];
const notes = [...document.querySelectorAll("input.note")];
function update() {
  const ticked = boxes.filter(b => b.checked).map(b => b.dataset.take);
  const said = {};
  notes.filter(n => n.value.trim()).forEach(n => said[n.dataset.note] = n.value.trim());
  if (store) store.setItem(KEY, JSON.stringify({ ticks: ticked, notes: said }));
  boxes.forEach(b => b.closest("tr").classList.toggle("bad", [...b.closest("tr").querySelectorAll("input[type=checkbox]")].some(x => x.checked)));
  document.getElementById("cmd").value = "$(if ($Filter) { $Filter } else { 'all' }) review: " + ticked.length + " to redo\n" +
    ticked.sort().map(t => t + (said[t] ? "  # " + said[t] : "")).join("\n");
  document.getElementById("count").textContent = ticked.length + " take(s) to redo";
}
boxes.forEach(b => { b.checked = saved.ticks.has(b.dataset.take); b.onchange = update; });
notes.forEach(n => { n.value = saved.notes[n.dataset.note] || ""; n.oninput = () => {
  const b = boxes.find(x => x.dataset.take === n.dataset.note); if (b && n.value.trim()) b.checked = true; update(); }; });
// One take at a time; with auto-play on, the next take (in the chosen languages, row by row) starts when one ends.
const auds = [...document.querySelectorAll("audio")];
const LANG_COL = { en: 1, uk: 2, ru: 3 };
function inPlay(a) { const l = document.getElementById("lang").value; return l === "all" || a.closest("td").cellIndex === LANG_COL[l]; }
auds.forEach(a => {
  a.onplay = () => { auds.forEach(o => { if (o !== a) o.pause(); });
    document.querySelectorAll("td.playing").forEach(t => t.classList.remove("playing"));
    a.closest("td").classList.add("playing"); a.closest("tr").scrollIntoView({ block: "center", behavior: "smooth" }); };
  a.onended = () => { if (!document.getElementById("auto").checked) return;
    const next = auds.slice(auds.indexOf(a) + 1).find(inPlay);
    if (next) setTimeout(() => next.play(), 700); };
});
function playAll() { const first = auds.find(inPlay); if (first) first.play(); }
function stopAll() { auds.forEach(a => a.pause()); }
function copyOut() { const t = document.getElementById("cmd"); t.select(); navigator.clipboard.writeText(t.value); }
function clearAll() { boxes.forEach(b => b.checked = false); notes.forEach(n => n.value = ""); update(); }
update();
</script></body></html>
"@
$outDir = Join-Path $root "export"
New-Item -ItemType Directory -Force $outDir | Out-Null
$out = if ($Out) { if ([IO.Path]::IsPathRooted($Out)) { $Out } else { Join-Path $root $Out } } else { Join-Path $outDir "voice_review.html" }
New-Item -ItemType Directory -Force (Split-Path $out) | Out-Null
[IO.File]::WriteAllText($out, $html, (New-Object System.Text.UTF8Encoding($false)))
"Wrote $out ($($ids.Count) lines). Open it in a browser."

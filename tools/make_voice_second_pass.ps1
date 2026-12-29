# One page for the owner's second pass over every retry batch (tools/redo_takes.ps1 -Name <group>): per group a
# section, per take old (the game take) / a / b with a pick and a comment, one Copy for everything.
# Auto-play: plays old, a, b of each take in turn, row by row (optionally one language only).
#
#   powershell -File tools/make_voice_second_pass.ps1                       # every <group>_a folder in export/voice_ab
#   powershell -File tools/make_voice_second_pass.ps1 -Groups exec,tourist  # only these
# Output lines: "group lang/id = old|a|b|neither  # comment". A take decided later (trials moved/deleted) drops off.
param([string[]]$Groups = @(), [string]$Out = "export/voice_second_pass.html", [string]$Title = "second pass")
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$ab = Join-Path $root "export/voice_ab"
$langs = @("en", "uk", "ru")
$Groups = @($Groups | ForEach-Object { $_ -split "," } | Where-Object { $_ })
if (-not $Groups.Count) { $Groups = @(Get-ChildItem $ab -Directory | Where-Object { $_.Name -match '^(.+)_a$' -and (Test-Path (Join-Path $ab "$($Matches[1])_b")) } | ForEach-Object { $_.Name -replace '_a$', '' }) }
$TITLES = @{ exec = "The Exec"; tourist = "The Tourist"; tourist_uk_f = "The Tourist: new uk female voice (Marlena), all her lines"
    vip = "Crown Resident"; shady = "The Shady Client"; couple = "Arguing Couple"; elder = "The Old-Timer"; android = "The Android"
    partier = "The Partier (new text)"; streamer = "The Streamer"; streamer_uk_m = "The Streamer: new uk male voice (AniVoxTaler), all his lines"
    worker = "Night-Shift Worker"; self = "Driver self-talk"
    pass3 = "Third pass: stress (a = stress mark, b = hyphenated spelling), emphasis, acting, smog spelling back to normal"
    pass4 = "Fourth pass: what the third pass left open"
    pass5 = "Fifth pass: your spellings; Shady ru board_2_m = the game take + its last question made separately and joined on"
    pause = "Shorter pause (a = the game take with the long pause halved, nothing re-recorded)" }
$csv = Import-Csv -Path (Join-Path $root "i18n/strings.csv") -Encoding UTF8
$byKey = @{}
foreach ($row in $csv) { $byKey[$row.keys] = $row }
function KeyOf([string]$id) {
    if ($id -match '^self_(.+)_(\d+)_[mf]$') { return "SELF_$($Matches[1].ToUpper())_$($Matches[2])" }
    if ($id -like "pax_couple_*") { return $id.ToUpper() }
    if ($id -match '^(pax_.+)_[mf]$') { return $Matches[1].ToUpper() }
    return ""
}
function Esc([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }
function Rel([string]$p) { "../" + $p.Substring($root.Length + 1).Replace("\", "/") + "?v=" + (Get-Item $p).LastWriteTime.Ticks }

$body = New-Object System.Text.StringBuilder
$nav = New-Object System.Text.StringBuilder
$total = 0
foreach ($g in $Groups) {
    $dirs = @(@("a", "b") | ForEach-Object { , @($_, (Join-Path $ab "$($g)_$_")) } | Where-Object { Test-Path $_[1] })
    if (-not $dirs.Count) { continue }
    $ids = @(Get-ChildItem @($dirs | ForEach-Object { $d = $_[1]; $langs | ForEach-Object { Join-Path $d $_ } }) -Filter *.mp3 -ErrorAction SilentlyContinue |
        ForEach-Object BaseName | Sort-Object -Unique)
    $cells = 0
    $rows = New-Object System.Text.StringBuilder
    foreach ($id in $ids) {
        $row = $byKey[(KeyOf $id)]
        $who = if ($id -match '_d_[mf]$') { "driver reply" } elseif ($id -match '_f$') { "female" } else { "male" }
        [void]$rows.Append("<tr><td class='id'><b>$(Esc $id)</b><br><span class='who'>$who</span></td>")
        foreach ($lang in $langs) {
            if (-not @($dirs | Where-Object { Test-Path (Join-Path $_[1] "$lang/$id.mp3") }).Count) { [void]$rows.Append("<td class='done'></td>"); continue }
            $text = if ($row) { $row.$lang } else { "" }
            $forms = $text -split "\|"
            if ($forms.Count -gt 1) { $text = $(if ($id -match '_f$') { $forms[1] } else { $forms[0] }) }
            $take = "$g $lang/$id"
            [void]$rows.Append("<td data-lang='$lang'><div class='cap'>$(Esc $text)</div>")
            $cands = @(, @("old", (Join-Path $root "assets/audio/voice/$lang/$id.mp3"))) + @($dirs | ForEach-Object { , @($_[0], (Join-Path $_[1] "$lang/$id.mp3")) })
            foreach ($p in $cands) {
                if (Test-Path $p[1]) {
                    [void]$rows.Append("<div class='take'><label><input type='radio' name='$(Esc $take)' value='$($p[0])'> $($p[0])</label>" +
                        "<audio controls preload='none' src='$(Rel $p[1])'></audio></div>")
                }
            }
            [void]$rows.Append("<div class='take'><label class='nei'><input type='radio' name='$(Esc $take)' value='neither'> neither</label></div>")   # explicit: a radio can't be unticked
            [void]$rows.Append("<input class='note' data-take='$(Esc $take)' placeholder='what is wrong?'></td>")
            $cells++
        }
        [void]$rows.Append("</tr>`n")
    }
    if (-not $cells) { continue }
    $total += $cells
    $title = if ($TITLES[$g]) { $TITLES[$g] } else { $g }
    [void]$nav.Append("<a href='#g_$g'>$(Esc $title) ($cells)</a> ")
    [void]$body.Append("<h2 id='g_$g'>$(Esc $title) <span class='who'>$g, $cells takes</span></h2>`n<table><tr><th></th><th>English</th><th>Ukrainian</th><th>Russian</th></tr>`n$($rows.ToString())</table>`n")
}
$html = @"
<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Skyfare voices: $(Esc $Title)</title>
<style>
body { font: 14px system-ui, sans-serif; background: #15161a; color: #ddd; margin: 20px; }
h1 { font-size: 20px; } h2 { font-size: 17px; margin-top: 28px; color: #fc6; } p { color: #aaa; }
#nav a { color: #8cf; margin-right: 10px; white-space: nowrap; }
table { border-collapse: collapse; width: 100%; }
td { border-bottom: 1px solid #333; padding: 8px; vertical-align: top; width: 30%; }
td.id { width: 10%; } .who { color: #888; font-size: 12px; font-weight: normal; } .cap { margin-bottom: 4px; }
.take { display: flex; align-items: center; gap: 6px; margin: 2px 0; } .take label { width: 48px; color: #f90; cursor: pointer; } .take label.nei { width: auto; color: #999; }
.quick { display: flex; flex-wrap: wrap; gap: 6px; margin-top: 4px; } .quick button { font: 12px system-ui, sans-serif; padding: 5px 9px; border-radius: 12px; border: 1px solid #555; background: #222; color: #bbb; cursor: pointer; } .quick button.on { background: #f90; color: #111; border-color: #f90; }
.note { width: 100%; box-sizing: border-box; margin-top: 4px; background: #111; color: #fc6; border: 1px solid #444; padding: 4px; }
td.picked { background: #17261a; } .take.playing { outline: 2px solid #4af; background: #1d2a3a; }
audio { flex: 1; height: 30px; min-width: 0; }
#out { position: sticky; bottom: 0; background: #222; padding: 10px; border-top: 2px solid #f90; }
#out button, #out select { margin-right: 6px; }
textarea { width: 100%; height: 80px; background: #111; color: #fc6; font: 13px monospace; }
@media (max-width: 900px) { tr, td { display: block; width: auto !important; } }
</style></head><body>
<h1>Skyfare voices: $(Esc $Title) ($total takes)</h1>
<p><b>old</b> = what is in the game now, <b>a</b> / <b>b</b> = two new takes made from your first-pass comments. Pick the best one per take
(or leave it blank and say what is wrong). Picks and comments are kept in this browser; Copy gives everything at once.</p>
<div id="nav">$($nav.ToString())</div>
$($body.ToString())
<div id="out"><button onclick="playAll()">&#9654; Play all</button><button onclick="stopAll()">&#9632; Stop</button>
<select id="lang"><option value="all">all languages</option><option value="en">English</option><option value="uk">Ukrainian</option><option value="ru">Russian</option></select>
<label><input type="checkbox" id="auto" checked> auto-play next</label>
<label><input type="checkbox" id="skip"> skip picked</label> &nbsp;
<button onclick="copyOut()">Copy</button> <span id="count"></span><textarea id="res" readonly></textarea></div>
<script>
const KEY = "skyfare_$([IO.Path]::GetFileNameWithoutExtension($Out))";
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
  document.querySelectorAll("td[data-lang]").forEach(td => td.classList.toggle("picked", !!td.querySelector("input[type=radio]:checked")));
  const tally = {};
  Object.values(picks).forEach(v => tally[v] = (tally[v] || 0) + 1);
  const sum = Object.keys(tally).map(v => tally[v] + " " + v).join(", ") || "nothing picked";
  document.getElementById("count").textContent = Object.keys(picks).length + " of $total picked (" + sum + "); " + Object.keys(said).length + " comment(s)";
  const takes = [...new Set([...Object.keys(picks), ...Object.keys(said)])].sort();
  document.getElementById("res").value = "$(Esc $Title): " + Object.keys(picks).length + " of $total picked (" + sum + ")\n" +
    takes.map(k => k + " = " + (picks[k] || "neither") + (said[k] ? "  # " + said[k] : "")).join("\n");
}
// Auto-play: old, a, b of a take, then the next take; one audio at a time.
const auds = [...document.querySelectorAll("audio")];
function inPlay(a) {
  const td = a.closest("td"), l = document.getElementById("lang").value;
  if (l !== "all" && td.dataset.lang !== l) return false;
  return !(document.getElementById("skip").checked && td.querySelector("input[type=radio]:checked"));
}
auds.forEach(a => {
  a.onplay = () => { auds.forEach(o => { if (o !== a) o.pause(); });
    document.querySelectorAll(".take.playing").forEach(t => t.classList.remove("playing"));
    a.closest(".take").classList.add("playing"); a.closest("tr").scrollIntoView({ block: "center", behavior: "smooth" }); };
  a.onended = () => { if (!document.getElementById("auto").checked) return;
    const next = auds.slice(auds.indexOf(a) + 1).find(inPlay);
    if (next) setTimeout(() => next.play(), next.closest("td") === a.closest("td") ? 400 : 1000); };
});
function playAll() { const first = auds.find(inPlay); if (first) first.play(); }
function stopAll() { auds.forEach(a => a.pause()); }
function copyOut() { const t = document.getElementById("res"); t.select(); navigator.clipboard.writeText(t.value); }
update();
</script></body></html>
"@
$outPath = Join-Path $root $Out
[IO.File]::WriteAllText($outPath, $html, (New-Object System.Text.UTF8Encoding($false)))
"Wrote $outPath ($total takes in $($Groups.Count) groups). Open it in a browser."

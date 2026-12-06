# Finds native voices in the ElevenLabs Voice Library and builds export/voice_pick.html: each candidate's
# preview and a role picker (male driver, female driver, TV anchor, patrol driver, rights reader). The page
# writes the picks as lines to paste into the chat; tools/make_voices.ps1 then uses them for that language.
#
#   powershell -File tools/find_voices.ps1                    # uk + ru, the 14 most-used of each gender
#   powershell -File tools/find_voices.ps1 -Langs uk -Count 20
#
# Only reads the library: nothing is added to the account here.
param([string[]]$Langs = @("uk", "ru"), [int]$Count = 14)
$ErrorActionPreference = "Stop"
$Langs = @($Langs | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$root = Split-Path -Parent $PSScriptRoot
$key = $env:ELEVENLABS_API_KEY
if (-not $key) { $key = [Environment]::GetEnvironmentVariable("ELEVENLABS_API_KEY", "User") }
if (-not $key) { throw "Set ELEVENLABS_API_KEY first." }
function Esc([string]$s) { [System.Net.WebUtility]::HtmlEncode($s) }

$roles = @(@("", "-"), @("driver_m", "male driver"), @("driver_f", "female driver"), @("anchor", "TV anchor"),
    @("cop_driver", "patrol driver (tired, gruff)"), @("cop_reader", "rights reader (sarcastic)"))
$opts = ($roles | ForEach-Object { "<option value='$($_[0])'>$($_[1])</option>" }) -join ""
$names = @{ uk = "Ukrainian"; ru = "Russian" }

$sb = New-Object System.Text.StringBuilder
foreach ($lang in $Langs) {
    [void]$sb.Append("<h2>$($names[$lang])</h2>")
    foreach ($gender in @("male", "female")) {
        $url = "https://api.elevenlabs.io/v1/shared-voices?page_size=$Count&language=$lang&gender=$gender&sort=cloned_by_count"
        $r = Invoke-RestMethod -Uri $url -Headers @{ "xi-api-key" = $key }
        [void]$sb.Append("<h3>$gender</h3><table>")
        foreach ($v in $r.voices) {
            $about = "$($v.age) · $($v.accent) · $($v.descriptive) · $($v.use_case) · used by $($v.cloned_by_count)"
            $desc = if ($v.description) { $v.description } else { "" }
            if ($desc.Length -gt 220) { $desc = $desc.Substring(0, 220) + "..." }
            $id = "$lang|$($v.public_owner_id)|$($v.voice_id)|$($v.name)"
            [void]$sb.Append("<tr><td class='n'><b>$(Esc $v.name)</b><br><span class='d'>$(Esc $about)</span><br><span class='d2'>$(Esc $desc)</span></td>" +
                "<td><audio controls preload='none' src='$(Esc $v.preview_url)'></audio></td>" +
                "<td><select data-id='$(Esc $id)'>$opts</select></td></tr>")
        }
        [void]$sb.Append("</table>")
    }
}

$html = @"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>Skyfare: pick native voices</title>
<style>
body { font: 14px system-ui, sans-serif; background: #15161a; color: #ddd; margin: 20px; padding-bottom: 160px; }
h2 { color: #fc6; } td { border-bottom: 1px solid #333; padding: 8px; vertical-align: top; }
td.n { width: 55%; } .d { color: #999; font-size: 12px; } .d2 { color: #777; font-size: 12px; }
audio { width: 260px; height: 32px; } select { background: #222; color: #fc6; padding: 4px; }
#out { position: fixed; left: 0; right: 0; bottom: 0; background: #222; padding: 10px 20px; border-top: 2px solid #f90; }
textarea { width: 100%; height: 80px; background: #111; color: #fc6; font: 13px monospace; }
</style></head><body>
<h1>Native voices for the game</h1>
<p>Play the previews and give each role one voice per language: male driver, female driver, TV anchor, and the two
police officers (the tired patrol driver in the smog, the one reading your rights). Then press Copy and paste it into the chat.</p>
$($sb.ToString())
<div id="out"><button onclick="copyOut()">Copy</button> <span id="miss"></span><textarea id="res" readonly></textarea></div>
<script>
const sels = [...document.querySelectorAll("select")];
const KEY = "skyfare_voice_pick";
const saved = JSON.parse(localStorage.getItem(KEY) || "{}");
sels.forEach(s => { s.value = saved[s.dataset.id] || ""; s.onchange = update; });
function update() {
  const st = {}; const lines = []; const have = {};
  sels.forEach(s => { if (s.value) { st[s.dataset.id] = s.value; const [lang, owner, id, name] = s.dataset.id.split("|");
    lines.push(lang + " " + s.value + " = " + owner + "/" + id + "  # " + name); have[lang + " " + s.value] = 1; } });
  localStorage.setItem(KEY, JSON.stringify(st));
  document.getElementById("res").value = lines.sort().join("\n");
  const need = []; ["$($Langs -join '","')"].forEach(l => ["driver_m","driver_f","anchor","cop_driver","cop_reader"].forEach(r => { if (!have[l + " " + r]) need.push(l + " " + r); }));
  document.getElementById("miss").textContent = need.length ? "still to pick: " + need.join(", ") : "all roles picked";
}
document.querySelectorAll("audio").forEach(a => a.onplay = () => document.querySelectorAll("audio").forEach(o => { if (o !== a) o.pause(); }));
function copyOut() { const t = document.getElementById("res"); t.select(); navigator.clipboard.writeText(t.value); }
update();
</script></body></html>
"@
New-Item -ItemType Directory -Force (Join-Path $root "export") | Out-Null
$out = Join-Path $root "export/voice_pick.html"
[IO.File]::WriteAllText($out, $html, (New-Object System.Text.UTF8Encoding($false)))
"Wrote $out"

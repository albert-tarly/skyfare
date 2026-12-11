# Finds voice candidates for the 20 passenger roles (10 types x male/female; the couple is one man + one woman)
# and builds export/pax_voice_pick.html: per role a short brief and the type's boarding line, then per language
# a few candidates with their preview and a pick button. The page writes the picks as lines to paste into the chat
# ("en pax_exec_m = owner/voice_id  # name"); make_voices.ps1 then uses them.
#
#   powershell -File tools/find_pax_voices.ps1                  # en + uk + ru, 6 candidates per role and language
#   powershell -File tools/find_pax_voices.ps1 -Langs uk -Count 8
#   powershell -File tools/find_pax_voices.ps1 -Only pax_elder_f@uk,pax_elder_f@ru -Count 12
#       a second round for roles where nothing fit: only those role@lang pairs, skipping every voice the first
#       page showed for them -> export/pax_voice_pick_more.html
#
# Only reads (Voice Library search + the account's own voices): nothing is added to the account here.
# English premade voices are offered first where they fit: they don't use a voice slot on the account.
# Voices already picked (tools/pax_voices.txt) are never offered again.
# -AgeOnly: only voices of the role's age (no any-age fallback), natives first even if shown before, then
#   non-native voices of that age that have a verified preview in the language (marked NOT NATIVE on the page).
#   For roles where the age matters more than the accent (owner, 2026-12-08: really old voices for the elders).
# -Out: page path (default export/pax_voice_pick.html, or _more.html with -Only).
param([string[]]$Langs = @("en", "uk", "ru"), [int]$Count = 6, [string[]]$Only = @(), [switch]$AgeOnly, [string]$Out = "")
$ErrorActionPreference = "Stop"
$Langs = @($Langs | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
if ($Only.Count) { $Langs = @($Only | ForEach-Object { ($_ -split "@")[1] } | Select-Object -Unique) }
$root = Split-Path -Parent $PSScriptRoot
$key = $env:ELEVENLABS_API_KEY
if (-not $key) { $key = [Environment]::GetEnvironmentVariable("ELEVENLABS_API_KEY", "User") }
if (-not $key) { throw "Set ELEVENLABS_API_KEY first." }
$H = @{ "xi-api-key" = $key }

# Voices the game already uses (drivers, cops, anchor in every language): never offered again.
$used = @{}
foreach ($m in [regex]::Matches((Get-Content (Join-Path $PSScriptRoot "make_voices.ps1") -Raw), '"([A-Za-z0-9]{20})"')) { $used[$m.Groups[1].Value] = 1 }
$picks = Join-Path $PSScriptRoot "pax_voices.txt"
if (Test-Path $picks) { foreach ($m in [regex]::Matches((Get-Content $picks -Raw), '/([A-Za-z0-9]{20})\b')) { $used[$m.Groups[1].Value] = 1 } }
# Second round: what the first page already showed for a role+language is skipped for that pair.
$shown = @{}
$first = Join-Path $root "export/pax_voice_pick.html"
if ($Only.Count -and (Test-Path $first)) {
    $m = [regex]::Match((Get-Content $first -Raw -Encoding UTF8), 'const D = (\{.*?\});\r?\n')
    if ($m.Success) {
        $old = $m.Groups[1].Value.Replace("<\/", "</") | ConvertFrom-Json
        foreach ($r in $old.roles) { foreach ($p in $r.langs.PSObject.Properties) {
            foreach ($c in $p.Value) { $shown["$($r.id)@$($p.Name)|" + ($c.id -split "/")[1]] = 1 } } }
    }
}

# role, gender, age for the library filter ("" = any), search words tried in order, brief, sample line key
$ROLES = @(
    @("pax_exec_m",     "male",   "middle_aged", @("confident", "professional", "corporate"), "The Exec: crisp, impatient, used to giving orders, 35-50.", "PAX_EXEC_BOARD_1"),
    @("pax_exec_f",     "female", "middle_aged", @("confident", "professional", "corporate"), "The Exec: crisp, impatient, used to giving orders, 35-50.", "PAX_EXEC_BOARD_1"),
    @("pax_tourist_m",  "male",   "young",       @("cheerful", "enthusiastic", "upbeat"),     "The Tourist: excited, friendly, a bit naive, 20-35.", "PAX_TOURIST_BOARD_1"),
    @("pax_tourist_f",  "female", "young",       @("cheerful", "enthusiastic", "upbeat"),     "The Tourist: excited, friendly, a bit naive, 20-35.", "PAX_TOURIST_BOARD_1"),
    @("pax_vip_m",      "male",   "middle_aged", @("posh", "elegant", "sophisticated"),       "Crown Resident: soft, slow, condescending old money.", "PAX_VIP_BOARD_2"),
    @("pax_vip_f",      "female", "middle_aged", @("posh", "elegant", "sophisticated"),       "Crown Resident: soft, slow, condescending old money.", "PAX_VIP_BOARD_2"),
    @("pax_partier_m",  "male",   "young",       @("playful", "energetic", "fun"),            "The Partier: loud, slurry, happy-drunk, 20-30 (v3 will add the slur).", "PAX_PARTIER_BOARD_1"),
    @("pax_partier_f",  "female", "young",       @("playful", "energetic", "fun"),            "The Partier: loud, slurry, happy-drunk, 20-30 (v3 will add the slur).", "PAX_PARTIER_BOARD_1"),
    @("pax_shady_m",    "male",   "middle_aged", @("raspy", "gritty", "deep"),                "The Shady Client: low, quiet, tense, a little menacing.", "PAX_SHADY_BOARD_1"),
    @("pax_shady_f",    "female", "middle_aged", @("raspy", "husky", "deep"),                 "The Shady Client: low, quiet, tense, a little menacing.", "PAX_SHADY_BOARD_1"),
    @("pax_couple_m",   "male",   "middle_aged", @("calm", "dry", "conversational"),          "Arguing Couple, him: tired of arguing, dry, defensive.", "PAX_COUPLE_BOARD_1_A"),
    @("pax_couple_f",   "female", "middle_aged", @("expressive", "dramatic", "emotional"),    "Arguing Couple, her: sharp, sarcastic, hurt.", "PAX_COUPLE_BOARD_1_B_P2"),
    @("pax_couple_m2",  "male",   "middle_aged", @("expressive", "sarcastic", "emotional"),   "Two-men couple, the second man (says her lines): sharp, sarcastic, hurt; must sound clearly unlike Eric/the couple man.", "PAX_COUPLE_BOARD_1_B_P2"),
    @("pax_couple_f2",  "female", "middle_aged", @("calm", "dry", "conversational"),          "Two-women couple, the second woman (says his lines): tired of arguing, dry, defensive; clearly unlike the couple woman.", "PAX_COUPLE_BOARD_1_A"),
    @("pax_elder_m",    "male",   "old",         @("grandfather", "elderly", "wise", "old man", "grandpa", "old", "aged", "senior", "shaky", "raspy"),         "The Old-Timer: warm, slow, a bit shaky, 75-90.", "PAX_ELDER_BOARD_2"),
    @("pax_elder_f",    "female", "old",         @("grandmother", "elderly", "wise", "granny", "old", "aged", "senior", "babushka", "babusya", "mature"), "The Old-Timer: warm, slow, a bit shaky, 75-90.", "PAX_ELDER_BOARD_2"),
    @("pax_android_m",  "male",   "",            @("robot", "robotic", "ai"),                 "The Android: even, precise, polite, slightly uncanny.", "PAX_ANDROID_BOARD_1"),
    @("pax_android_f",  "female", "",            @("robot", "robotic", "ai", "synthetic", "assistant", "monotone", "digital", "neutral", "computer"),                "The Android: even, precise, polite, slightly uncanny.", "PAX_ANDROID_BOARD_1"),
    @("pax_streamer_m", "male",   "young",       @("streamer", "youtuber", "energetic", "blogger", "hyped", "lively", "excited", "teen"),      "The Streamer: bubbly, loud, talks to the camera, 18-28.", "PAX_STREAMER_BOARD_1"),
    @("pax_streamer_f", "female", "young",       @("streamer", "bubbly", "energetic"),        "The Streamer: bubbly, loud, talks to the camera, 18-28.", "PAX_STREAMER_BOARD_1"),
    @("pax_worker_m",   "male",   "middle_aged", @("tired", "husky", "raspy"),                "Night-Shift Worker: worn out, flat, dry humour, 35-55.", "PAX_WORKER_BOARD_2"),
    @("pax_worker_f",   "female", "middle_aged", @("tired", "husky", "raspy", "flat", "grounded", "calm", "monotone", "low", "deep", "neutral"),                "Night-Shift Worker: worn out, flat, dry humour, 35-55.", "PAX_WORKER_BOARD_2")
)

# Sample lines from the CSV in every language (read as UTF-8 data; this script itself has no Cyrillic).
$csv = Import-Csv -Path (Join-Path $root "i18n/strings.csv") -Encoding UTF8
$rows = @{}; foreach ($row in $csv) { $rows[$row.keys] = $row }
function Sample([string]$k, [string]$lang, [string]$gender) {
    $forms = ($rows[$k].$lang) -split "\|"   # "male|female" cells: the role's own form
    if ($gender -eq "female" -and $forms.Count -gt 1) { return $forms[1] } else { return $forms[0] }
}

# English premades on the account (no voice slot needed)
$premade = @()
if ($Langs -contains "en") {
    $acc = Invoke-RestMethod -Uri "https://api.elevenlabs.io/v1/voices" -Headers $H
    $premade = @($acc.voices | Where-Object { $_.category -eq "premade" -and -not $used[$_.voice_id] })
}

function Lib([string]$lang, [string]$gender, [string]$age, [string]$search, [int]$n) {
    $u = "https://api.elevenlabs.io/v1/shared-voices?page_size=$n&language=$lang&gender=$gender&sort=cloned_by_count"
    if ($age) { $u += "&age=$age" }
    if ($search) { $u += "&search=" + [uri]::EscapeDataString($search) }
    # read the bytes as UTF-8 (Invoke-RestMethod in PowerShell 5.1 garbles dashes and Cyrillic in names)
    try { $resp = Invoke-WebRequest -Uri $u -Headers $H -UseBasicParsing
          return @(([Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray()) | ConvertFrom-Json).voices) }
    catch { Write-Warning "search failed: $u"; return @() }
}

$data = @()
$offered = @{}
foreach ($r in $ROLES) {
    $role = @{ id = $r[0]; brief = $r[4]; line = @{}; langs = @{} }
    $roleLangs = @($Langs | Where-Object { -not $Only.Count -or $Only -contains "$($r[0])@$_" })
    if (-not $roleLangs.Count) { continue }
    foreach ($lang in $roleLangs) { $role.line[$lang] = Sample $r[5] $lang $r[1] }
    foreach ($lang in $roleLangs) {
        $pick = [ordered]@{}
        if ($lang -eq "en") {
            $ageWord = $r[2] -replace "_", " "
            foreach ($v in $premade) {
                if ($pick.Count -ge 2) { break }
                if ([int]$offered[$v.voice_id] -ge 2) { continue }   # each premade under two roles at most
                if ($v.labels.gender -ne $r[1]) { continue }
                if ($r[2] -and $v.labels.age -and ($v.labels.age -replace "_", " ") -ne $ageWord) { continue }
                $offered[$v.voice_id] = 1 + [int]$offered[$v.voice_id]
                $pick[$v.voice_id] = @{ id = "premade/$($v.voice_id)"; name = $v.name; prev = $v.preview_url; slot = $false
                    about = "premade, no slot - $($v.labels.age) - $($v.labels.accent) - $($v.labels.description)" ; desc = "" }
            }
        }
        # each search word with the role's age, then the age alone, then (few natives of that age) any age
        $tries = @($r[3] | ForEach-Object { , @($_, $r[2]) }) + @(, @("", $r[2])) + @(, @("", ""))
        if ($AgeOnly) { $tries = @(, @("", $r[2])) + @($r[3] | ForEach-Object { , @($_, $r[2]) }) }
        $passes = if ($AgeOnly) { @("native", "other") } else { @("native") }
        foreach ($pass in $passes) {
        foreach ($t in $tries) {
            if ($pick.Count -ge $Count) { break }
            $s = $t[0]
            foreach ($v in (Lib $lang $r[1] $t[1] $s ($Count * 5))) {
                if ($pick.Count -ge $Count) { break }
                if ($used[$v.voice_id] -or $pick.Contains($v.voice_id)) { continue }
                if (-not $AgeOnly -and $shown["$($r[0])@$lang|$($v.voice_id)"]) { continue }
                # native speakers only (owner: odd accents otherwise): the voice's own language, not "can also speak it"
                $native = -not $v.language -or $v.language -eq $lang
                if (($pass -eq "native") -ne $native) { continue }
                $vl = @($v.verified_languages | Where-Object { $_.language -eq $lang -and $_.preview_url }) | Select-Object -First 1
                if (-not $native -and -not $vl) { continue }
                $prev = if ($vl) { $vl.preview_url } else { $v.preview_url }
                $d = if ($v.description) { $v.description } else { "" }
                if ($d.Length -gt 180) { $d = $d.Substring(0, 180) + "..." }
                $pick[$v.voice_id] = @{ id = "$($v.public_owner_id)/$($v.voice_id)"; name = $v.name; prev = $prev; slot = $true
                    about = $(if (-not $native) { "NOT NATIVE ($($v.language) voice) - " } else { "" }) + "$($v.age) - $($v.accent) - $($v.descriptive) - used by $($v.cloned_by_count)" + $(if ($s) { " - matched '$s'" } else { "" }); desc = $d }
            }
        }
        }
        # the same voice may turn up for several roles: that's fine, the page warns if one is picked twice
        $role.langs[$lang] = @($pick.Values)
        Write-Host ("{0,-15} {1}: {2} candidates" -f $r[0], $lang, $pick.Count)
    }
    $data += $role
}

$json = (@{ roles = $data; langs = $Langs; more = [bool]$Only.Count } | ConvertTo-Json -Depth 8 -Compress).Replace("</", "<\/")
$tpl = Get-Content (Join-Path $PSScriptRoot "pax_voice_pick_template.html") -Raw -Encoding UTF8
New-Item -ItemType Directory -Force (Join-Path $root "export") | Out-Null
$out = if ($Out) { Join-Path $root $Out } else { Join-Path $root $(if ($Only.Count) { "export/pax_voice_pick_more.html" } else { "export/pax_voice_pick.html" }) }
[IO.File]::WriteAllText($out, $tpl.Replace("/*DATA*/null", $json), (New-Object System.Text.UTF8Encoding($false)))
"Wrote $out"

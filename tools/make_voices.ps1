# Generates the spoken lines with ElevenLabs text-to-speech into assets/audio/voice/<en|uk|ru>/<line>.mp3.
# The text is the caption from i18n/strings.csv, so voice and subtitle always match.
#
# Needs your API key in the environment variable ELEVENLABS_API_KEY (set it once yourself, e.g.
#   [Environment]::SetEnvironmentVariable("ELEVENLABS_API_KEY", "<your key>", "User")
# then open a new terminal). The key is never written to any file.
#
#   powershell -File tools/make_voices.ps1                 # every line, every language (skips existing files)
#   powershell -File tools/make_voices.ps1 -Force          # regenerate everything
#   powershell -File tools/make_voices.ps1 -Only cop_smog  # one line
#   powershell -File tools/make_voices.ps1 -List           # show the voices your account can use
#
# Commercial use of the output needs a paid ElevenLabs plan (see LICENSES.md).
param(
    [string[]]$Only = @(),
    [string[]]$Langs = @("en", "uk", "ru"),
    [switch]$Force,
    [switch]$List,
    [switch]$DryRun,  # print the text each clip would be spoken from; calls nothing
    # Trials (A/B takes into another folder; the game's takes stay as they are):
    [string]$OutDir = "",          # write <OutDir>/<lang>/<id>.mp3 instead of assets/audio/voice
    [string]$LangTag = "",         # v3 language tag: native ("[native Ukrainian speaker]"), accent ("[Ukrainian accent]"), none; "" = per language ($LANG_TAG_MODE)
    [switch]$WithStress,           # add the stress marks of tools/voice_stress.txt (off: in the owner's A/B test they made takes worse)
    [string]$Model = "",           # force a model (eleven_v3 / eleven_multilingual_v2: v2 drops the [tags])
    [string]$Tags = "-",           # replace the line's leading tags ("" = none; "-" = the line's own)
    [double]$Stability = -1,       # force v3 stability (0 creative / 0.5 natural / 1 robust)
    [string]$After = "-",          # replace what is said after the text ("" = nothing; "-" = the line's own)
    [switch]$NoForced,             # skip the "uk!"-style forced entries of tools/voice_stress.txt
    [string]$Swap = ""             # spoken-only replacements "from>to;from2>to2" (trials: other spellings)
)
$ErrorActionPreference = "Stop"
# "-Langs uk,ru" arrives as one string through powershell -File: split it.
$Langs = @($Langs | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$root = Split-Path -Parent $PSScriptRoot

$key = $env:ELEVENLABS_API_KEY
if (-not $key) { $key = [Environment]::GetEnvironmentVariable("ELEVENLABS_API_KEY", "User") }
if (-not $key) { throw "Set ELEVENLABS_API_KEY first (see the top of this script)." }
$headers = @{ "xi-api-key" = $key; "Accept" = "audio/mpeg" }

if ($List) {
    $v = Invoke-RestMethod -Uri "https://api.elevenlabs.io/v1/voices" -Headers @{ "xi-api-key" = $key }
    $v.voices | ForEach-Object { "{0}  {1}  ({2})" -f $_.voice_id, $_.name, (($_.labels.PSObject.Properties | ForEach-Object { $_.Value }) -join ", ") }
    exit 0
}

# Who says what. Voice ids are ElevenLabs premade voices; swap them for any id from -List.
$COP_DRIVER = "pNInz6obpgDQGcFmaJgB"   # gruff, tired patrol driver (smog + lost-them lines)
$COP_READER = "VR6AewLTigWG4xSOukaG"   # the one reading you your rights
# Optional per line: model = "eleven_v3" (acts out [tags] in the text: [sighs], [frustrated], ...;
# stability must be 0.0 creative / 0.5 natural / 1.0 robust), tags = put in front of the caption text,
# cue = @{ "<text>" = "<text with a [tag]>" } inserted mid-line (every language), after = appended, fix = per language
# spoken-only changes (stress marks). The subtitle never sees tags, cues or fixes.
# Windows PowerShell reads this file as ANSI, so Cyrillic words are spelled as character codes.
function Cyr([int[]]$codes) { -join ($codes | ForEach-Object { [char]$_ }) }
$STRESS = [string][char]0x0301   # combining acute accent: stress on the vowel before it
$VYRAKHUYE = Cyr 0x432, 0x438, 0x440, 0x430, 0x445, 0x443, 0x454   # uk "vyrakhuye"
$lines = [ordered]@{
    # Owner: tired and disappointed, not aggressive (uk/ru made with these; the approved en take was
    # made earlier with "[sighs heavily] [frustrated] " at stability 0.0, so don't -Force it).
    "cop_smog"     = @{ key = "CUT_COP_SMOG"; voice = $COP_DRIVER; style = 0.45; model = "eleven_v3"; stability = 0.5
                        tags = "[tired] [disappointed sigh] "; cue = @{ ". " = ". [resigned, quietly] " }
                        after = " [exhales]" }   # v3 clipped the last word (ru); a breath after it takes the cut,
                        # then the breath is trimmed off (find the silence before it first; these cuts fit the current takes):
                        # python tools/trim_mp3.py assets/audio/voice/uk/cop_smog.mp3 3.7 ; ru 3.6
    "cop_lost"     = @{ key = "CUT_COP_LOST"; voice = $COP_DRIVER; style = 0.35; model = "eleven_v3"; stability = 0.0
                        tags = "[frustrated] [annoyed sigh] "; cue = @{ ". " = ". [bitter, through gritted teeth] " } }
    "cop_rights_1" = @{ key = "CUT_RIGHTS_1"; voice = $COP_READER; style = 0.2; model = "eleven_v3"; stability = 0.0
                        tags = "[sarcastic] [slow, menacing] " }
    "cop_rights_2" = @{ key = "CUT_RIGHTS_2"; voice = $COP_READER; style = 0.3; model = "eleven_v3"; stability = 0.0
                        tags = "[mocking, sarcastic] "
                        # uk "vyrakhuye": stress on the first syllable (vy'rakhuye)
                        fix = @{ uk = @{ $VYRAKHUYE = $VYRAKHUYE.Insert(2, $STRESS) } } }
    "cop_rights_3" = @{ key = "CUT_RIGHTS_3"; voice = $COP_READER; style = 0.35; model = "eleven_v3"; stability = 0.0
                        tags = "[condescending] "; cue = @{ "..." = "[long pause] [menacing, sarcastic] ..." } }
}

# The driver raging to himself / herself (Needs: rage 70+): DRIVER_RAGE_1..10, each in a male (_m) and
# a female (_f) voice for the driver's look. Owner: proper rage and frustration, broken up by arrghs
# and screams here and there; {ARGH} becomes a spoken "AAARGH" in the clip's language.
$DRIVER_M = "N2lVS1w4EtoT3dr4eOWO"   # Callum: husky
$DRIVER_F = "FGY2WhTYpPnrIDTdsKH5"   # Laura: sassy
$ELLIPSIS = [string][char]0x2026
$rage = @(
    @{ tags = "[furious] {ARGH} " },
    @{ tags = "[frustrated, shouting] "; cue = @{ ". " = ". [screams] {ARGH} " } },
    @{ tags = "[angry, mocking] "; after = " [frustrated scream]" },
    @{ tags = "[through gritted teeth] "; after = " [screams] {ARGH}" },
    @{ tags = "[furious] "; after = " [growls] {ARGH}" },
    @{ tags = "[angry, forcing a calm voice]"; cue = @{ "$ELLIPSIS " = "$ELLIPSIS [frustrated scream] " } },
    @{ tags = "[seething] "; after = " [screams] {ARGH}" },
    @{ tags = "[shouting] {ARGH} [furious] " },
    @{ tags = "[sarcastic, angry] "; after = " [screams]" },
    @{ tags = "[muttering through gritted teeth] "; after = " [growls] {ARGH}" }
)
for ($i = 0; $i -lt $rage.Count; $i++) {
    foreach ($g in @(@("m", $DRIVER_M), @("f", $DRIVER_F))) {
        $spec = @{ key = "DRIVER_RAGE_$($i + 1)"; voice = $g[1]; style = 0.5; model = "eleven_v3"; stability = 0.0 }
        foreach ($k in $rage[$i].Keys) { $spec[$k] = $rage[$i][$k] }
        $lines["driver_rage_$($i + 1)_$($g[0])"] = $spec
    }
}
# Home (home.gd): the driver talking to themself in the room (HOME_SAY_<GROUP>_<n>, male _m / female _f
# take), and the TV news (HOME_TV_NEWS_<n>, one anchor) the driver answers with HOME_SAY_TV_<n>.
$HOME_SAY = [ordered]@{
    ENTER  = @{ n = 5; tags = "[tired, wry] " }
    TEA    = @{ n = 4; tags = "[sighs] [wry, quiet] " }
    FRIDGE = @{ n = 5; tags = "[sarcastic] " }
    BED    = @{ n = 3; tags = "[yawning, sleepy] " }
    DOOR   = @{ n = 3; tags = "[sighs] [resigned] " }
    TV     = @{ n = 5; tags = "[dry, sarcastic] " }
}
foreach ($grp in $HOME_SAY.Keys) {
    for ($i = 1; $i -le $HOME_SAY[$grp].n; $i++) {
        foreach ($g in @(@("m", $DRIVER_M), @("f", $DRIVER_F))) {
            $lines["home_$($grp.ToLower())_$($i)_$($g[0])"] = @{ key = "HOME_SAY_$($grp)_$i"; voice = $g[1]; style = 0.4
                model = "eleven_v3"; stability = 0.5; tags = $HOME_SAY[$grp].tags }
        }
    }
}
$ANCHOR = "onwK4e9ZLuTAKqWW03F9"   # Daniel: news presenter
for ($i = 1; $i -le 5; $i++) {
    $lines["home_tv_news_$i"] = @{ key = "HOME_TV_NEWS_$i"; voice = $ANCHOR; style = 0.3; model = "eleven_v3"; stability = 0.5
        tags = "[news anchor, upbeat, fast] " }   # "Hailr" is said as in tools/voice_stress.txt
}
# Always say which language a take is in (owner: some takes had an odd accent): the API's language_code,
# plus for eleven_v3 (it can drift into an accent anyway) a native-speaker tag in front of the text.
$LANG_TAG = @{ en = "[native English speaker] "; uk = "[native Ukrainian speaker] "; ru = "[native Russian speaker] " }
$ACCENT_TAG = @{ en = "[American accent] "; uk = "[Ukrainian accent] "; ru = "[Russian accent] " }   # the tag form ElevenLabs documents
# Which tag each language gets by default: owner's A/B test 2026-12-06: uk sounded most native with the
# native-speaker tag (no stress marks), ru with no tag at all (language_code only).
$LANG_TAG_MODE = @{ en = "native"; uk = "native"; ru = "none" }
$ARGH = @{ en = "AAARGH!"; uk = (Cyr 0x410, 0x410, 0x410, 0x440, 0x433, 0x445, 0x21); ru = (Cyr 0x410, 0x410, 0x410, 0x440, 0x433, 0x445, 0x21) }
# Per-take settings that won the owner's trials (tools/voice_trials.ps1, 2026-12-07): id -> lang -> any of
# langtag (native/accent/none), tags, after, stability, model, swap ("from>to;..."). They beat the defaults
# for that take only (Russian accent with the native tag, a cut-off ending, no yawn, robotic tone, stress).
$SMOG_SOFT = (Cyr 0x441, 0x43C, 0x43E, 0x433) + ">" + (Cyr 0x441, 0x43C, 0x43E, 0x445)   # uk "smog>smokh"
$OVER = @{
    "driver_rage_1_m"  = @{ uk = @{ langtag = "accent" } }
    "driver_rage_1_f"  = @{ uk = @{ langtag = "accent" } }
    "driver_rage_10_m" = @{ uk = @{ langtag = "accent" } }
    "home_fridge_1_m"  = @{ uk = @{ langtag = "accent" } }
    "driver_rage_9_f"  = @{ uk = @{ after = " [screams] {ARGH}" }; ru = @{ after = " [screams] {ARGH}" } }
    "driver_rage_9_m"  = @{ uk = @{ after = " [screams] {ARGH}" } }
    "home_bed_3_f"     = @{ ru = @{ tags = "[yawns] [sleepy] " } }
    "home_bed_3_m"     = @{ uk = @{ tags = "[yawns loudly] [very sleepy] " }; ru = @{ tags = "[yawns] [sleepy] " } }
    "home_tea_3_f"     = @{ ru = @{ after = " [exhales]" } }
    "home_tv_4_m"      = @{ uk = @{ tags = "[sarcastic, with exaggerated politeness] " } }
    "home_tv_5_m"      = @{ uk = @{ langtag = "accent" } }
    # Round 2: UA door 2 got new words ("Nikhto za mene orendu ne splatyt'", the CSV caption now);
    # UA tea 4: "smog" written "smokh" so the Ukrainian h comes out soft, not a hard g (IPA gave "shmog").
    "home_door_2_f"    = @{ uk = @{ langtag = "accent" } }
    "home_door_2_m"    = @{ uk = @{ langtag = "accent" } }
    "home_tea_4_f"     = @{ uk = @{ langtag = "accent"; swap = $SMOG_SOFT } }
    "home_tea_4_m"     = @{ uk = @{ langtag = "accent"; swap = $SMOG_SOFT } }
}

# Native voices per language (owner's picks from tools/find_voices.ps1, 2026-12-07; added to the account's
# library): a role's English voice is swapped for these when the clip's language has one. Languages not
# listed (en) keep the English premade voices above.
$ROLE_OF = @{ $DRIVER_M = "driver_m"; $DRIVER_F = "driver_f"; $ANCHOR = "anchor"; $COP_DRIVER = "cop_driver"; $COP_READER = "cop_reader" }
$LANG_VOICES = @{
    uk = @{
        driver_m   = "GVRiwBELe0czFUAJj0nX"   # Anton - Friendly and Warm Storyteller
        driver_f   = "yMBZR4SLoc24wOJLWAB2"   # Solomiya Vitlitska - Podcast Pro
        anchor     = "9Sj8ugvpK1DmcAXyvi3a"   # Alex Nekrasov - Confident and Clear
        cop_driver = "B31Kx7rXmNnYqp1QWHR2"   # Volodymyr - Light and Captivating
        cop_reader = "NJGiMgVHtXSA1XYSuNKl"   # Dmytro - Nasal, Muted and Muffled
    }
    ru = @{
        driver_m   = "0BcDz9UPwL3MpsnTeUlO"   # Denis - Pleasant, Engaging and Friendly
        driver_f   = "YjESejviApN7SHrbfnA2"   # Nastya
        anchor     = "3EuKHIEZbSzrHGNmdYsx"   # Nikolay - Confident, Clear and Engaging
        cop_driver = "hU3rD0Yk7DoiYULTX1pD"   # Dmitry - Energetic and Confident
        cop_reader = "XuEV9VY3VUASYgJVNBh0"   # Sergey - Rich, Engaging and Captivating
    }
}
function VoiceFor([string]$english, [string]$lang) {
    $role = $ROLE_OF[$english]
    if ($role -and $LANG_VOICES[$lang] -and $LANG_VOICES[$lang][$role]) { return $LANG_VOICES[$lang][$role] }
    return $english
}
# Spoken-only word fixes and stress marks (tools/voice_stress.txt: lang | word | say it as, "+" = stress).
$SAY_AS = @()
foreach ($l in (Get-Content -Path (Join-Path $PSScriptRoot "voice_stress.txt") -Encoding UTF8)) {
    if ($l.Trim() -eq "" -or $l.TrimStart().StartsWith("#")) { continue }
    $p = $l.Split("|") | ForEach-Object { $_.Trim() }
    if ($p.Count -lt 3) { continue }
    # "uk!" = always applied with its stress (single words the owner found stressed wrong), even without -WithStress
    $SAY_AS += @{ lang = $p[0].TrimEnd("!"); force = $p[0].EndsWith("!"); word = $p[1]; say = $p[2].Replace("+", $STRESS) }
}
$csv = Import-Csv -Path (Join-Path $root "i18n/strings.csv") -Encoding UTF8
$byKey = @{}
foreach ($row in $csv) { $byKey[$row.keys] = $row }

$made = 0
foreach ($id in $lines.Keys) {
    if ($Only.Count -gt 0 -and -not ($Only -contains $id)) { continue }
    $spec = $lines[$id]
    $row = $byKey[$spec.key]
    if (-not $row) { throw "No CSV row $($spec.key)" }
    foreach ($lang in $Langs) {
        $dir = if ($OutDir) { Join-Path $OutDir $lang } else { Join-Path $root "assets/audio/voice/$lang" }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $out = Join-Path $dir "$id.mp3"
        if ((Test-Path $out) -and -not $Force) { "skip $lang/$id (exists)"; continue }
        # The caption without its quote marks.
        $text = ($row.$lang).Trim().Trim('"', [char]0x201C, [char]0x201D, [char]0x00AB, [char]0x00BB).Trim()
        $spoken = $text
        if ($spec.cue) { foreach ($k in $spec.cue.Keys) { $spoken = $spoken.Replace($k, $spec.cue[$k]) } }
        if ($spec.fix -and $spec.fix[$lang]) { foreach ($k in $spec.fix[$lang].Keys) { $spoken = $spoken.Replace($k, $spec.fix[$lang][$k]) } }
        $o = if ($OVER[$id]) { $OVER[$id][$lang] } else { $null }   # this take's own settings (owner's trial picks)
        $swaps = $Swap
        if ($o -and $o.swap) { $swaps = "$swaps;$($o.swap)" }
        foreach ($pair in ($swaps -split ";" | Where-Object { $_ -match ">" })) {
            $ft = $pair -split ">", 2
            $spoken = $spoken -creplace "(?<!\w)$([regex]::Escape($ft[0]))(?!\w)", $ft[1].Replace("+", $STRESS)
        }
        foreach ($s in $SAY_AS) {
            if ($s.force -and $NoForced) { continue }
            $say = if ($WithStress -or $s.force) { $s.say } else { $s.say.Replace($STRESS, "") }
            if ($s.lang -eq "*" -or $s.lang -eq $lang) { $spoken = $spoken -creplace "(?<!\w)$([regex]::Escape($s.word))(?!\w)", $say }
        }
        $model = if ($Model) { $Model } elseif ($o -and $o.model) { $o.model } elseif ($spec.model) { $spec.model } else { "eleven_multilingual_v2" }
        if ($model -eq "eleven_v3") {
            $settings = @{ stability = $(if ($Stability -ge 0) { $Stability } elseif ($o -and $o.Contains("stability")) { [double]$o.stability } else { [double]$spec.stability }); similarity_boost = 0.8 }
        } else {
            $settings = @{ stability = 0.45; similarity_boost = 0.8; style = $spec.style; use_speaker_boost = $true }
        }
        $lead = if ($Tags -ne "-") { $Tags } elseif ($o -and $o.tags) { $o.tags } else { $spec.tags }
        $tail = if ($After -ne "-") { $After } elseif ($o -and $o.Contains("after")) { $o.after } else { $spec.after }
        $full = "$lead$spoken$tail".Replace("{ARGH}", $ARGH[$lang])
        if ($model -eq "eleven_v3") {
            $mode = if ($LangTag) { $LangTag } elseif ($o -and $o.langtag) { $o.langtag } else { $LANG_TAG_MODE[$lang] }
            if ($mode -eq "native") { $full = $LANG_TAG[$lang] + $full }
            elseif ($mode -eq "accent") { $full = $ACCENT_TAG[$lang] + $full }
        } else {
            $full = ($full -replace "\[[^\]]*\]\s*", "").Trim()   # v2 would read the [tags] out loud
        }
        $body = @{
            text = $full
            model_id = $model
            language_code = $lang   # say which language it is: guessed, uk "vy" came out "vi", ru "khrena" as "khrena" with an E
            voice_settings = $settings
        } | ConvertTo-Json -Compress
        $voice = VoiceFor $spec.voice $lang
        if ($DryRun) { "$lang/$id [$model, $voice]: $full"; continue }
        $url = "https://api.elevenlabs.io/v1/text-to-speech/$($voice)?output_format=mp3_44100_128"
        Invoke-WebRequest -Uri $url -Method Post -Headers $headers -ContentType "application/json; charset=utf-8" `
            -Body ([Text.Encoding]::UTF8.GetBytes($body)) -OutFile $out -UseBasicParsing
        "made $lang/$id ($((Get-Item $out).Length) bytes)"
        $made++
    }
}
"$made clip(s) generated. Run Godot with --import once so the game picks them up."

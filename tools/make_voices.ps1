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
    [switch]$DryRun   # print the text each clip would be spoken from; calls nothing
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
$ARGH = @{ en = "AAARGH!"; uk = (Cyr 0x410, 0x410, 0x410, 0x440, 0x433, 0x445, 0x21); ru = (Cyr 0x410, 0x410, 0x410, 0x440, 0x433, 0x445, 0x21) }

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
        $dir = Join-Path $root "assets/audio/voice/$lang"
        New-Item -ItemType Directory -Force $dir | Out-Null
        $out = Join-Path $dir "$id.mp3"
        if ((Test-Path $out) -and -not $Force) { "skip $lang/$id (exists)"; continue }
        # The caption without its quote marks.
        $text = ($row.$lang).Trim().Trim('"', [char]0x201C, [char]0x201D, [char]0x00AB, [char]0x00BB).Trim()
        $spoken = $text
        if ($spec.cue) { foreach ($k in $spec.cue.Keys) { $spoken = $spoken.Replace($k, $spec.cue[$k]) } }
        if ($spec.fix -and $spec.fix[$lang]) { foreach ($k in $spec.fix[$lang].Keys) { $spoken = $spoken.Replace($k, $spec.fix[$lang][$k]) } }
        $model = if ($spec.model) { $spec.model } else { "eleven_multilingual_v2" }
        if ($model -eq "eleven_v3") {
            $settings = @{ stability = [double]$spec.stability; similarity_boost = 0.8 }
        } else {
            $settings = @{ stability = 0.45; similarity_boost = 0.8; style = $spec.style; use_speaker_boost = $true }
        }
        $full = "$($spec.tags)$spoken$($spec.after)".Replace("{ARGH}", $ARGH[$lang])
        $body = @{
            text = $full
            model_id = $model
            language_code = $lang   # say which language it is: guessed, uk "vy" came out "vi", ru "khrena" as "khrena" with an E
            voice_settings = $settings
        } | ConvertTo-Json -Compress
        if ($DryRun) { "$lang/$id [$model]: $full"; continue }
        $url = "https://api.elevenlabs.io/v1/text-to-speech/$($spec.voice)?output_format=mp3_44100_128"
        Invoke-WebRequest -Uri $url -Method Post -Headers $headers -ContentType "application/json; charset=utf-8" `
            -Body ([Text.Encoding]::UTF8.GetBytes($body)) -OutFile $out -UseBasicParsing
        "made $lang/$id ($((Get-Item $out).Length) bytes)"
        $made++
    }
}
"$made clip(s) generated. Run Godot with --import once so the game picks them up."

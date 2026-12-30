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
    # Megaphone (played on the Megaphone bus): a patrol finds the driver napping in a lane (sir / ma'am by
    # the driver's look), and the start of every ordinary stop.
    "cop_nap_m"     = @{ key = "COP_NAP_M"; voice = $COP_DRIVER; style = 0.4; model = "eleven_v3"; stability = 0.5
                         tags = "[loud, shouting to wake someone up] "; cue = @{ "? " = "? [stern, annoyed] " } }
    "cop_nap_f"     = @{ key = "COP_NAP_F"; voice = $COP_DRIVER; style = 0.4; model = "eleven_v3"; stability = 0.5
                         tags = "[loud, shouting to wake someone up] "; cue = @{ "? " = "? [stern, annoyed] " } }
    "cop_pull_over" = @{ key = "COP_PULL_OVER"; voice = $COP_DRIVER; style = 0.4; model = "eleven_v3"; stability = 0.5
                         tags = "[stern, commanding, shouting into a megaphone] " }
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
        tags = "[news anchor, upbeat, fast] " }   # "Farewell" is said as in tools/voice_stress.txt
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
$POLICE_UK = (Cyr 0x43F, 0x43E, 0x43B, 0x456, 0x446, 0x456, 0x44F) + "?"   # uk "politsiya?" -> "...?!"
$KOPY_UK = (Cyr 0x41A, 0x43E, 0x43F, 0x438) + ">" + (Cyr 0x41A, 0x41E, 0x43F, 0x438)   # uk "Kopy": stress on the o
$LELE_UK = (Cyr 0x41E, 0x439, 0x20, 0x43B, 0x435, 0x43B, 0x435) + ">" + (Cyr 0x41E, 0x439, 0x2C, 0x20, 0x43B, 0x44D, 0x2B, 0x43B, 0x44D)   # uk "Oy lele": stress on the first e
$SMOG_SOFT = (Cyr 0x441, 0x43C, 0x43E, 0x433) + ">" + (Cyr 0x441, 0x43C, 0x43E, 0x445)   # uk "smog>smokh"
$TSIU_UK = (Cyr 0x446, 0x44E) + ">" + (Cyr 0x446, 0x44C, 0x443)   # uk "tsiu" (this) said with a hard ts: spelled with a soft sign
# Takes the owner made by hand in the ElevenLabs site (lang/id): never overwritten in assets, not even with -Force.
# Trials into another -OutDir still run.
$HAND = @("uk/pax_shady_board_2_m",   # owner by hand 2026-12-30 (stress in the first word)
    "en/driver_yawn_m", "en/driver_yawn_f", "uk/driver_yawn_m", "uk/driver_yawn_f", "ru/driver_yawn_m", "ru/driver_yawn_f",   # yawns by hand (2026-12-24)
    "uk/pax_couple_talk2_4_d_m", "uk/pax_streamer_talk1_4_d_m", "uk/pax_tourist_talk1_6_d_m", "ru/pax_exec_talk2_1_m",
    "uk/self_fuel_2_m", "uk/self_fuel_2_f", "uk/self_idle_5_m", "uk/self_idle_5_f",
    "uk/pax_partier_talk2_5_m", "uk/pax_partier_talk2_5_f", "ru/pax_partier_talk2_5_m", "ru/pax_partier_talk2_5_f",   # retching by hand (2026-12-11)
    "uk/pax_exec_talk1_2_d_m",   # owner by hand 2026-12-29 (weight on "den")
    "uk/pax_exec_talk1_2_d_f",   # owner by hand 2026-12-12 (accent; tools/redo/exec_uk_f*.txt)
    "uk/pax_android_board_3_b_d_f", "uk/pax_android_board_3_b_d_m", "uk/pax_tourist_board_1_b_d_m",   # by hand 2026-12-18 (tools/redo/board_redo3.txt)
    "uk/pax_tourist_talk3_2_d_f", "uk/pax_tourist_talk3_2_d_m", "uk/pax_tourist_talk3_4_d_f", "uk/pax_tourist_talk3_4_d_m",   # by hand 2026-12-29 (a real soft g in "smog")
    "ru/pax_partier_bad_3_f",   # by hand 2026-12-25, breath cut off the end
    # Joined from pieces 2026-12-25: first sentence + the recorded hiccup (hiccup_m/_f) + second sentence; raw takes in export/voice_ab/settled/police
    "en/pax_partier_police_1_m", "ru/pax_partier_police_1_m", "uk/pax_partier_police_1_m", "uk/pax_partier_police_1_f")
# Farewell (the ride app, was Hailr; owner 2026-12-28): how the name and the soft Ukrainian g are spelled for the voice.
$FAREWELL_UK = "Farewell>$(Cyr 0x424, 0x44d, 0x440, 0x432, 0x435, 0x43b)"
$SKARHU_UK = "$(Cyr 0x421, 0x43a, 0x430, 0x440, 0x433, 0x443)>$(Cyr 0x421, 0x43a, 0x430)+$(Cyr 0x440, 0x445, 0x433, 0x443)"
$OVER = @{
    # Bump lines, "minus vibe", the engine that does not hum (owner's picks, 2026-12-29). ru self_bump_1_m: denoised afterwards (voice_round.py, strong).
    "self_bump_1_f" = @{ en = @{ tags = "[wincing] [apologetic] "; after = " [short pause]" }; ru = @{ tags = "[embarrassed] [quick] "; after = " [short pause]" }; uk = @{ tags = "[embarrassed] [quick] "; after = " [short pause]" } }
    "self_bump_1_m" = @{ en = @{ tags = "[embarrassed] [quick] "; after = " [short pause]" }; ru = @{ tags = "[embarrassed] [quick] "; after = " [short pause]" }; uk = @{ tags = "[startled] "; after = " [short pause]" } }
    "self_bump_2_f" = @{ en = @{ tags = "[indignant] [loud] "; after = " [short pause]" }; ru = @{ tags = "[startled] [angry] "; after = " [short pause]" }; uk = @{ tags = "[furious] [snarling] "; after = " [short pause]"; stability = 0.0 } }
    "self_bump_2_m" = @{ en = @{ tags = "[startled] [angry] "; after = " [short pause]" }; ru = @{ tags = "[startled] [angry] "; after = " [short pause]" }; uk = @{ tags = "[indignant] [loud] "; after = " [short pause]" } }
    "self_bump_3_f" = @{ en = @{ tags = "[sarcastic] [shouting] "; after = " [short pause]" }; ru = @{ tags = "[sarcastic] [shouting] "; after = " [short pause]" }; uk = @{ tags = "[sarcastic] [shouting] "; after = " [short pause]" } }
    "self_bump_3_m" = @{ en = @{ tags = "[sarcastic] [shouting] "; after = " [short pause]" }; ru = @{ tags = "[sarcastic] [shouting] "; after = " [short pause]" }; uk = @{ tags = "[sarcastic] [shouting] "; after = " [short pause]" } }
    "pax_streamer_talk1_5_f" = @{ ru = @{ tags = "[confused] [laughing] [talking to a camera] "; after = " [short pause]" }; uk = @{ tags = "[confused] [laughing] [talking to a camera] "; after = " [short pause]" } }
    "pax_streamer_talk1_5_m" = @{ ru = @{ tags = "[laughing] [puzzled] "; after = " [short pause]" }; uk = @{ tags = "[bubbly] [loud] [talking to a camera] "; after = " [short pause]" } }
    "pax_tourist_talk2_4_d_f" = @{ en = @{ tags = "[deadpan] "; after = " [short pause]" }; ru = @{ tags = "[wry] [shrugging] "; after = " [short pause]" }; uk = @{ tags = "[wry] [shrugging] "; after = " [short pause]" } }
    "pax_tourist_talk2_4_d_m" = @{ en = @{ tags = "[deadpan] "; after = " [short pause]" } }
    # "Every day is busy" (2026-12-28). ru: denoised (ffmpeg highpass=f=70,afftdn=nr=12:nf=-25). "Turn left" (talk1_3_b_*) = cut out of the older, longer takes: do not regenerate.
    "pax_exec_talk1_3_m" = @{ uk = @{ tags = "[sarcastic] [amused] [smug] [businesslike] " } }
    # The Farewell takes: "[exhales]" keeps the last word whole; the breath was then cut off with a 70-100 ms fade.
    "cop_rights_2" = @{ en = @{ after = " [exhales]" }; uk = @{ after = " [exhales]"; tags = "[mocking, calm] " } }
    "driver_rage_7_f" = @{ en = @{ after = " [growls angrily] {ARGH}" }; uk = @{ after = " [angry shout] {ARGH}"; stability = 0.5; swap = $FAREWELL_UK }
                            ru = @{ tags = "[furious, speaking clearly] "; after = " [growls furiously] [angry shout] {ARGH}"; stability = 0.5 } }
    "driver_rage_7_m" = @{ en = @{ after = " [growls angrily] {ARGH}" }; uk = @{ after = " [growls angrily] {ARGH}"; swap = $FAREWELL_UK } }
    "pax_tourist_talk3_5_m" = @{ uk = @{ langtag = "accent"; stability = 1.0 } }
    "pax_tourist_talk5_4_d_f" = @{ en = @{ after = " [pause]" } }
    "self_idle_1_m" = @{ en = @{ after = " [exhales]"; stability = 0.5 } }
    "pax_exec_board_3_m" = @{ en = @{ after = " [exhales]"; stability = 1.0 } }   # ru: denoised (ffmpeg afftdn nr=20)
    "pax_exec_board_3_f" = @{ ru = @{ after = " [exhales]"; stability = 1.0 } }
    "pax_android_bad_2_f" = @{ uk = @{ after = " [exhales]"; swap = $SKARHU_UK }; ru = @{ after = " [exhales]"; stability = 0.5 } }
    "pax_android_bad_2_m" = @{ uk = @{ after = " [exhales]"; swap = $SKARHU_UK }; ru = @{ after = " [exhales]"; stability = 0.5 } }
    "pax_couple_talk1_7_d_m" = @{ uk = @{ langtag = "accent" } }   # soft Ukrainian "h" (+ a 70 ms fade by hand, en and ru too)
    "driver_rage_1_m"  = @{ uk = @{ langtag = "accent" } }
    "driver_rage_1_f"  = @{ uk = @{ langtag = "accent" } }
    "driver_rage_10_m" = @{ uk = @{ langtag = "accent" } }
    "home_fridge_1_m"  = @{ uk = @{ langtag = "accent" } }
    "self_idle_2_f"    = @{ en = @{ model = "eleven_multilingual_v2" } }   # v3 clipped the "p" of "lamp" every time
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
    # Round 3 (2026-12-07): EN nap line cut off at the end -> a breath after it takes the cut (trimmed off
    # after: python tools/trim_mp3.py assets/audio/voice/en/cop_nap_f.mp3 5.6); UA weather sounded Russian -> the accent tag and the soft "smokh", like tea 4.
    "cop_nap_f"        = @{ en = @{ after = " [exhales]" } }
    # The second splash line (2026-12-10) is a startled "careful now", not the shivering of WATER_1.
    "self_water_2_m"   = @{ en = @{ tags = "[startled] [wary] " }; uk = @{ tags = "[startled] [wary] " }; ru = @{ tags = "[startled] [wary] " } }
    "self_water_2_f"   = @{ en = @{ tags = "[startled] [wary] " }; uk = @{ tags = "[startled] [wary] " }; ru = @{ tags = "[startled] [wary] " } }
    # Police / tip lines (2026-12-24, plans tools/redo/police_*.txt): a breath after takes the cut (+ a 70 ms fade after:
    # tools/denoise.py --fade-only; most of the first takes got that fade too, owner's picks).
    "pax_couple_police_1_p2_mm" = @{ en = @{ after = " [exhales]"; swap = "police?>police?!" }; uk = @{ after = " [exhales]"; swap = "$POLICE_UK>$POLICE_UK!" } }
    # Driver's answers and retakes from the Ukrainian dialogue page (owner's picks, 2026-12-29)
    "pax_partier_board_1_e_d_f" = @{ en = @{ tags = "[muttering to self] [ironic] " }; ru = @{ tags = "[muttering to self] [ironic] " }; uk = @{ tags = "[muttering to self] [ironic] " } }
    "pax_partier_board_1_e_d_m" = @{ en = @{ tags = "[muttering to self] [ironic] " }; ru = @{ tags = "[laughing] [ironic] " }; uk = @{ tags = "[sighs] [amused] " } }
    "pax_tourist_board_2_e_d_f" = @{ en = @{ tags = "[scoffs] [annoyed] " }; ru = @{ tags = "[sarcastic] [dry] " }; uk = @{ tags = "[sarcastic] [dry] " } }
    "pax_tourist_board_2_e_d_m" = @{ en = @{ tags = "[scoffs] [annoyed] " }; ru = @{ tags = "[scoffs] [annoyed] " }; uk = @{ tags = "[scoffs] [annoyed] " } }
    "pax_partier_board_1_e_d_she_f" = @{ ru = @{ tags = "[sighs] [amused] " }; uk = @{ tags = "[wry] [casual] " } }   # (en = the same take as without _she)
    "pax_partier_board_1_e_d_she_m" = @{ ru = @{ tags = "[impressed] [playful] " }; uk = @{ tags = "[very ironic] [amused] " } }
    "pax_exec_talk1_4_d_m" = @{ uk = @{ tags = "[irritated] [raising voice] "; swap = (Cyr 0x43A, 0x430, 0x436, 0x435, 0x20, 0x2014, 0x20, 0x43F, 0x440, 0x44F, 0x43C, 0x43E) + ">" + (Cyr 0x43A, 0x430, 0x436, 0x435, 0x20, 0x43F, 0x440, 0x44F, 0x43C, 0x43E) } }   # no pause at the dash
    "pax_exec_talk2_2_d_m" = @{ uk = @{ tags = "[wry] [conversational] " } }
    "pax_partier_talk1_2_d_m" = @{ uk = @{ tags = "[conversational] [slightly annoyed] " } }
    "pax_vip_board_1_m" = @{ uk = @{ swap = (Cyr 0x41E, 0x431, 0x435, 0x440, 0x435, 0x436, 0x43D, 0x43E) + ">" + (Cyr 0x41E, 0x431, 0x435, 0x440, 0x415, 0x436, 0x43D, 0x43E) } }
    "pax_shady_police_3_f" = @{ en = @{ tags = "[whispering] [tense] " }; ru = @{ tags = "[whispering] [tense] " }; uk = @{ tags = "[cold] [threatening] [quiet] " } }   # owner's picks, 2026-12-29
    "pax_shady_police_3_m" = @{ en = @{ tags = "[whispering] [tense] " }; ru = @{ tags = "[whispering] [tense] " }; uk = @{ tags = "[cold] [threatening] [quiet] " } }   # owner's picks, 2026-12-29
    "pax_shady_police_2_m" = @{ uk = @{ after = " [exhales]"; swap = $KOPY_UK }; en = @{ after = " [exhales]" } }
    "pax_exec_police_1_f" = @{ en = @{ after = " [exhales]" } }
    "pax_exec_talk2_4_d_m" = @{ en = @{ after = " [exhales]" } }
    "self_tip_good_5_she_m" = @{ en = @{ after = " [exhales]" } }
    "pax_elder_police_1_f" = @{ ru = @{ after = " [exhales]" } }
    "self_tip_good_5_they_m" = @{ ru = @{ after = " [exhales]" }; uk = @{ after = " [exhales]" } }
    "pax_android_police_1_f" = @{ uk = @{ after = " [exhales]" } }
    "pax_vip_police_1_m" = @{ en = @{ after = " ... [exhales slowly]" } }
    "self_tip_good_3_f" = @{ en = @{ after = " ... [exhales slowly]" } }
    # Round 3: these four end in a breath that is cut off afterwards, in the silence before it (ffmpeg atrim + afade).
    "pax_couple_police_1_p2" = @{ en = @{ after = " [exhales]"; swap = "What now, police?>What now? POLICE?!" } }
    "pax_streamer_police_1_m" = @{ en = @{ after = " ... [exhales slowly]" }; uk = @{ after = " [exhales]" } }
    "pax_worker_police_1_f" = @{ en = @{ after = " [exhales]" }; ru = @{ after = " [exhales]" }; uk = @{ after = " ... [exhales slowly]" } }
    "pax_elder_police_1_m" = @{ en = @{ after = " ... [exhales slowly]"; swap = "police?>police?!" }; uk = @{ after = " [exhales]"; swap = "$LELE_UK;$POLICE_UK>$POLICE_UK!" } }
    "home_tv_news_5"   = @{ uk = @{ langtag = "accent"; swap = $SMOG_SOFT } }
    "pax_partier_radio_mp3_1_m" = @{ uk = @{ swap = $TSIU_UK } }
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

# ---------------------------------------------------------------------------------------------------------
# Passengers (PAX_*) and driver self-talk (SELF_*): docs/voice_scripts_decisions.md has the key rules.
# Speaker from the key: _D = the driver (male _m / female _f take), _P2 = the couple's woman, the couple's
# other lines = the man, any other PAX key = the passenger in both voices of its type (take _m / _f).
# A CSV cell "male|female" is split by the take's gender ("form"). Passenger voices per language come from
# tools/pax_voices.txt (owner's picks); library voices are added to the account the first time they're used.
# Ids: lower-case key + _m/_f, e.g. pax_partier_board_1_f, pax_exec_talk1_2_d_m, self_crown_1_m.
$PAX_PICKS = @{}
foreach ($l in (Get-Content -Path (Join-Path $PSScriptRoot "pax_voices.txt") -Encoding UTF8)) {
    if ($l -match '^(en|uk|ru)\s+(pax_\w+)\s*=\s*(\S+)\s*(#\s*(.*))?$') {
        if (-not $PAX_PICKS[$Matches[2]]) { $PAX_PICKS[$Matches[2]] = @{} }
        $PAX_PICKS[$Matches[2]][$Matches[1]] = @{ ref = $Matches[3]; name = "$($Matches[5])".Trim() }
    }
}
# Acting per type (v3 tags in front of the text; the subtitle never sees them) and per part of the ride.
# Partier lessons (2026-12-07): one short [tag] per idea (comma lists + the English native tag gave stray words at the
# start), no language tag in English passenger lines ($PAX_LANGTAG; a type's own langtag wins).
$PAX_LANGTAG = @{ en = "none" }
$PAX_ACT = @{
    EXEC     = @{ tags = "[brisk] [impatient] [businesslike] " }
    TOURIST  = @{ tags = "[excited] [cheerful] [wide-eyed] " }
    VIP      = @{ tags = "[slow] [posh] [softly condescending] " }
    # v1 (2026-12-07, "not drunk enough"): tags "[drunk, slurring, giggly] " only.
    # v2: heavier tags + a hiccup after the first sentence + "..." between sentences + a giggle at the end
    #     (58 takes kept; the long tag list + the native tag gave English takes stray words at the start: "nom", "not").
    # v3: short tags, no language tag in English, the accent tag in Ukrainian (Russian-sounding starts in v2).
    PARTIER  = @{ tags = "[very drunk] [slurring] "; stability = 0.0; langtag = @{ en = "none"; uk = "accent" }
                  mid = "[hiccups]"; drawl = $true; after = " [giggles drunkenly]" }
    SHADY    = @{ tags = "[low voice] [tense] [almost whispering] " }
    COUPLE   = @{ tags = "[irritated] [defensive] "; tags2 = "[sarcastic] [hurt] " }
    ELDER    = @{ tags = "[elderly voice] [slow] [warm] [slightly shaky] " }
    ANDROID  = @{ tags = "[flat] [robotic] [precise] [emotionless] " }
    STREAMER = @{ tags = "[bubbly] [loud] [talking to a camera] " }
    WORKER   = @{ tags = "[exhausted] [flat] [deadpan] " }
}
$PART_ACT = @{ ROUGH = "[startled] "; BAD = "[annoyed] "; GOOD = "" ; POLICE = ""; BOARD = ""; TALK1 = ""; TALK2 = "" }
# Lines about the police (part POLICE): their own acting, in place of the type's tags where those would fight it
$POLICE_ACT = @{
    SHADY = "[panicked] [loud whisper] "; STREAMER = "[thrilled] [talking to a camera] "; EXEC = "[indignant] [impatient] "
    VIP = "[posh] [disgusted] "; WORKER = "[exhausted] [deadpan] "; ELDER = "[elderly voice] [worried] [warm] "
    TOURIST = "[thrilled] [wide-eyed] "
}
$DRIVER_REPLY = "[dry] [deadpan] [tired cab driver] "
# Replies the driver mutters to themself, not to the rider (owner, 2026-12-18: "quietly to themselves")
$DRIVER_ASIDE = "[muttering to self] [quietly] [dry] "
$ASIDE_KEYS = @("PAX_ANDROID_BOARD_1_B_D", "PAX_ANDROID_BOARD_2_B_D", "PAX_ANDROID_BOARD_3_B_D", "PAX_WORKER_BOARD_3_B_D")
$SELF_ACT = @{
    CROWN = "[ironic] [muttering to self] "; SUBURBS = "[wistful] [dreamy] "; BEACH = "[dreamy] [quiet] "
    STORM = "[nervous] "; SMOG_IN = "[bracing] [muttering to self] "; SMOG_DEEP = "[uneasy] [quiet] "
    SMOG_OUT = "[relieved] "; IDLE = "[bored] [impatient] "; CRUISE = "[bored] [musing] "; NIGHT = "[tired] [wry] "
    DAWN = "[sighs] [resigned] "; GARAGE = "[sighs] [resigned] "; DEPOT = "[bitter] [muttering] "; FUEL = "[worried] "
    HUNGRY = "[groaning] [hungry] "; TIRED = "[very sleepy] [yawning] "; SCRAPE = "[wincing] "; BUMP = "[startled] "; NEAR_CRASH = "[startled] "
    WATER = "[shivering] [wry] "
    FLEE = "[panicked] [shouting] [fast] "; HIDE = "[whispering] [nervous] "
    LOST_COPS = "[relieved] [out of breath] "; TIP_GOOD = "[delighted] "; TIP_NONE = "[sarcastic] "; MONEY = "[proud] [wry] "
}
# Lines that play another line's takes (Passengers.SHARED_TAKES in scripts/passengers.gd): no takes of their own.
$SHARED = @{}
$inShared = $false
foreach ($l in (Get-Content -Path (Join-Path $root "scripts/passengers.gd"))) {
    if ($l -match '^const SHARED_TAKES') { $inShared = $true; continue }
    if (-not $inShared) { continue }
    if ($l -match '^\}') { break }
    foreach ($m in [regex]::Matches($l, '"(PAX_\w+)":')) { $SHARED[$m.Groups[1].Value] = 1 }
}
$CSV_KEYS = @{}
foreach ($row in (Import-Csv -Path (Join-Path $root "i18n/strings.csv") -Encoding UTF8)) { $CSV_KEYS[$row.keys] = 1 }
foreach ($row in (Import-Csv -Path (Join-Path $root "i18n/strings.csv") -Encoding UTF8)) {
    $k = $row.keys
    if ($k -match '^PAX_COUPLE_.*_(FF|MM)$') { continue }   # same-sex couple word changes: made with their base row
    if ($SHARED.Contains($k)) { continue }   # plays another line's takes
    if ($k -match '^SELF_(.+)_\d+(_SHE|_THEY)?$') {   # (_SHE / _THEY: who just got out, self_talk.gd)
        foreach ($g in @(@("m", $DRIVER_M), @("f", $DRIVER_F))) {
            $lines["$($k.ToLower())_$($g[0])"] = @{ key = $k; voice = $g[1]; form = $g[0]; style = 0.4; model = "eleven_v3"
                stability = 0.5; tags = $SELF_ACT[$Matches[1]] }
        }
        continue
    }
    if ($k -notmatch '^PAX_([A-Z]+)_([A-Z]+\d?)_') { continue }
    $type = $Matches[1]; $part = $Matches[2]; $act = $PAX_ACT[$type]
    $st = if ($act.Contains("stability")) { $act.stability } else { 0.5 }
    if ($k -match '_D(_HE|_SHE)?$') {   # _HE = the reply when the rider's partner is a husband, _SHE = about a woman rider (Passengers.line)
        foreach ($g in @(@("m", $DRIVER_M), @("f", $DRIVER_F))) {
            $lines["$($k.ToLower())_$($g[0])"] = @{ key = $k; voice = $g[1]; form = $g[0]; style = 0.4; model = "eleven_v3"
                stability = 0.5; tags = $(if ($ASIDE_KEYS -contains $k) { $DRIVER_ASIDE } else { $DRIVER_REPLY }) }
        }
    } elseif ($type -eq "COUPLE") {
        $her = $k -match '_P2$'
        $role = if ($her) { "pax_couple_f" } else { "pax_couple_m" }
        $lines[$k.ToLower()] = @{ key = $k; voices = $PAX_PICKS[$role]; role = $role; form = $(if ($her) { "f" } else { "m" })
            style = 0.4; model = "eleven_v3"; stability = $st; langtag = $PAX_LANGTAG; tags = $PART_ACT[$part] + $(if ($her) { $act.tags2 } else { $act.tags }) }
        # Same-sex couples (Passengers.line, docs/diversity_draft.md): two men = her lines by a second man
        # (pax_couple_m2), two women = his lines by a second woman (pax_couple_f2); a <KEY>_MM / <KEY>_FF row gives
        # the pair's own words (uk/ru endings) and its own take even for the speaker who stays the same.
        foreach ($pair in @("mm", "ff")) {
            $own = $CSV_KEYS.Contains("$($k)_$($pair.ToUpper())")
            $other = ($pair -eq "mm" -and $her) -or ($pair -eq "ff" -and -not $her)
            if (-not ($own -or $other)) { continue }
            $g = if ($pair -eq "mm") { "m" } else { "f" }
            $r2 = if ($other) { "pax_couple_$($g)2" } else { $role }
            $lines["$($k.ToLower())_$pair"] = @{ key = $(if ($own) { "$($k)_$($pair.ToUpper())" } else { $k }); voices = $PAX_PICKS[$r2]
                role = $r2; form = $g; style = 0.4; model = "eleven_v3"; stability = $st; langtag = $PAX_LANGTAG
                tags = $PART_ACT[$part] + $(if ($her) { $act.tags2 } else { $act.tags }) }
        }
    } else {
        foreach ($g in @("m", "f")) {
            $role = "pax_$($type.ToLower())_$g"
            $lines["$($k.ToLower())_$g"] = @{ key = $k; voices = $PAX_PICKS[$role]; role = $role; form = $g; style = 0.4
                model = "eleven_v3"; stability = $st
                tags = $(if ($part -eq "POLICE" -and $POLICE_ACT[$type]) { $POLICE_ACT[$type] } else { $PART_ACT[$part] + $act.tags })
                mid = $act.mid; drawl = $act.drawl; langtag = $(if ($act.langtag) { $act.langtag } else { $PAX_LANGTAG }); after = $(if ($part -in "ROUGH", "BAD") { "" } else { $act.after }) }
        }
    }
}
# A picked voice as the account knows it: premades as they are, library voices added once (named
# "Skyfare <role> <lang>") and found by that name on later runs. Needs the key's voices_write permission.
$ACCOUNT = $null
function PaxVoice([hashtable]$pick, [string]$role, [string]$lang) {
    if (-not $pick) { throw "No voice picked for $role in $lang (tools/pax_voices.txt)" }
    $owner, $id = $pick.ref -split "/", 2
    if ($owner -eq "premade") { return $id }
    $name = "Skyfare $role $lang"
    if ($null -eq $script:ACCOUNT) { $script:ACCOUNT = @((Invoke-RestMethod -Uri "https://api.elevenlabs.io/v1/voices" -Headers @{ "xi-api-key" = $key }).voices) }
    # Found by id (an added library voice keeps its id); a re-picked role gets the new voice's first name in its name.
    $have = $script:ACCOUNT | Where-Object { $_.voice_id -eq $id } | Select-Object -First 1
    if ($have) { return $have.voice_id }
    if ($script:ACCOUNT | Where-Object { $_.name -eq $name }) { $name = "$name $(($pick.name -split '\s')[0])" }
    if ($DryRun) { return "$id (would be added as '$name')" }
    $r = Invoke-RestMethod -Uri "https://api.elevenlabs.io/v1/voices/add/$owner/$id" -Method Post -Headers @{ "xi-api-key" = $key } `
        -ContentType "application/json" -Body (@{ new_name = $name } | ConvertTo-Json -Compress)
    Write-Host "added voice '$name' ($($pick.name)) to the account"
    $script:ACCOUNT += @{ name = $name; voice_id = $r.voice_id }
    return $r.voice_id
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
    # -Only takes ids or wildcards ("pax_partier_*")
    if ($Only.Count -gt 0 -and -not @($Only | Where-Object { $id -like $_ }).Count) { continue }
    $spec = $lines[$id]
    $row = $byKey[$spec.key]
    if (-not $row) { throw "No CSV row $($spec.key)" }
    foreach ($lang in $Langs) {
        $dir = if ($OutDir) { Join-Path $OutDir $lang } else { Join-Path $root "assets/audio/voice/$lang" }
        New-Item -ItemType Directory -Force $dir | Out-Null
        $out = Join-Path $dir "$id.mp3"
        if ((Test-Path $out) -and -not $Force) { "skip $lang/$id (exists)"; continue }
        if (-not $OutDir -and $HAND -contains "$lang/$id" -and (Test-Path $out)) { "skip $lang/$id (made by hand)"; continue }
        # The caption without its quote marks.
        $text = ($row.$lang).Trim().Trim('"', [char]0x201C, [char]0x201D, [char]0x00AB, [char]0x00BB).Trim()
        # "male|female" cells (Plural.gender): the take's own form
        $forms = $text -split "\|"
        $text = $(if ($spec.form -eq "f" -and $forms.Count -gt 1) { $forms[1] } else { $forms[0] }).Trim()
        $spoken = $text
        # Drunk delivery (spoken only, subtitles stay clean): a tag after the first sentence, "..." between sentences.
        if ($spec.mid) { $spoken = ([regex]'([.!?])\s+(?=\S)').Replace($spoken, "`$1 $($spec.mid) ", 1) }
        if ($spec.drawl) { $spoken = $spoken -replace '(?<!\.)\.\s+(?=[^\s\[])', '... ' }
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
        $lead = if ($Tags -ne "-") { $(if ($Tags) { $Tags.TrimEnd() + " " } else { "" }) } elseif ($o -and $o.tags) { $o.tags } else { $spec.tags }
        $tail = if ($After -ne "-") { $After } elseif ($o -and $o.Contains("after")) { $o.after } else { $spec.after }
        $full = "$lead$spoken$tail".Replace("{ARGH}", $ARGH[$lang])
        if ($model -eq "eleven_v3") {
            $mode = if ($LangTag) { $LangTag } elseif ($o -and $o.langtag) { $o.langtag } elseif ($spec.langtag -and $spec.langtag[$lang]) { $spec.langtag[$lang] } else { $LANG_TAG_MODE[$lang] }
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
        $voice = if ($spec.role) { PaxVoice $spec.voices[$lang] $spec.role $lang } else { VoiceFor $spec.voice $lang }
        if ($DryRun) { "$lang/$id [$model, $voice, stability $($settings.stability)]: $full"; continue }
        $url = "https://api.elevenlabs.io/v1/text-to-speech/$($voice)?output_format=mp3_44100_128"
        Invoke-WebRequest -Uri $url -Method Post -Headers $headers -ContentType "application/json; charset=utf-8" `
            -Body ([Text.Encoding]::UTF8.GetBytes($body)) -OutFile $out -UseBasicParsing
        "made $lang/$id ($((Get-Item $out).Length) bytes)"
        $made++
    }
}
"$made clip(s) generated. Run Godot with --import once so the game picks them up."

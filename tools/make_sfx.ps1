# Generates sound effects with ElevenLabs (sound generation) into assets/audio/el/<id>.mp3, played in
# the game as Sfx names "el/<id>". Same key as make_voices.ps1 (User env var ELEVENLABS_API_KEY).
#
#   powershell -File tools/make_sfx.ps1                 # every effect (skips existing files)
#   powershell -File tools/make_sfx.ps1 -Only breath -Force
#
# Commercial use of the output needs a paid ElevenLabs plan (see LICENSES.md).
param(
    [string[]]$Only = @(),
    [switch]$Force,
    [string]$OutDir = ""          # trials: another folder (e.g. export/voice_ab/retch_a), assets untouched
)
$ErrorActionPreference = "Stop"
$Only = @($Only | ForEach-Object { $_ -split "," } | Where-Object { $_ })
$root = Split-Path -Parent $PSScriptRoot

$key = $env:ELEVENLABS_API_KEY
if (-not $key) { $key = [Environment]::GetEnvironmentVariable("ELEVENLABS_API_KEY", "User") }
if (-not $key) { throw "Set ELEVENLABS_API_KEY first (see make_voices.ps1)." }

# id = prompt, seconds (0.5-30), influence (0..1: how literally the prompt is followed).
$effects = [ordered]@{
    # The title logo loses contact for a moment (menu.gd _neon_stutter, blink timed to the two ticks).
    # Owner's pick "tick_b" from tools/sfx_trials/neon_buzz.txt (2026-12-10), raised +9 dB with ffmpeg after.
    "neon_buzz"       = @{ prompt = "A neon tube flickering: three quick soft electrical ticks and a faint buzz cutting in and out. Subtle, recorded from a few metres away, no music."
                           seconds = 1.2; influence = 0.8 }
    # The taxi's hull smacks into the sea and bounces out (car_audio.gd, Car.splashed).
    # Springing off a lawn and off a hedge or bush (owner's picks lawn_a, bush_d, 2027-01-01; levelled to -20 dB by hand after)
    "soft_lawn"       = @{ prompt = "A heavy soft object lands gently on thick grass: one soft muffled thump and a short swish of grass. Realistic, close, dry, no voices, no music, no metal."
                           seconds = 0.9; influence = 0.6 }
    "soft_bush"       = @{ prompt = "Soft thick rustle of dense green foliage shaken once, no branches breaking, gentle. Realistic, close, dry, no voices, no music."
                           seconds = 1.2; influence = 0.5 }
    "water_splash"    = @{ prompt = "A small car-sized object slapping hard into calm sea water at speed: one big heavy splash with spray, then water droplets raining back down for a moment. Outdoors, close, no music, no voices, no engine."
                           seconds = 1.6; influence = 0.6 }
    # The driver's room (home.gd): the sliding door to the garage stairs and the walk out to it.
    "home_door_open"  = @{ prompt = "A sci-fi apartment sliding door opening: a short pneumatic hiss and a smooth metal door gliding sideways on its rail, ending with a soft clunk. Indoors, close, dry, no music, no voices."
                           seconds = 1.3; influence = 0.6 }
    "home_door_close" = @{ prompt = "A sci-fi apartment sliding door closing: a smooth metal door gliding sideways on its rail, a short pneumatic hiss and a soft thud as it shuts. Indoors, close, dry, no music, no voices."
                           seconds = 1.3; influence = 0.6 }
    "home_steps"      = @{ prompt = "Four unhurried footsteps of one person in sneakers walking across a small room with a hard plastic floor, realistic, close microphone, dry, no music, no voices, no background noise."
                           seconds = 1.8; influence = 0.7 }
    # The stops' building door (cutscenes.gd _gate_sounds) and the drunk's head on its post (owner's picks, 2026-12-29; levelled to -3 dB).
    "stop_door_open" = @{ prompt = "A heavy sci-fi metal door sliding open fast on its rail: a short hiss of air, a low smooth whoosh, a muted clunk at the end. Close, dry, no music, no voices."
                           seconds = 1.0; influence = 0.6 }
    "stop_door_close" = @{ prompt = "A quiet glass shop door sliding shut automatically: a light electric motor whirr and rubber seals meeting softly. Realistic recording, close, no music, no voices."
                           seconds = 1.0; influence = 0.5 }
    "head_knock" = @{ prompt = "One dull soft thud: a person's forehead bumping into a painted metal door frame, light and comical, not painful. Close, dry, single hit, no voice, no music."
                           seconds = 0.6; influence = 0.7 }
    # The driver calming down (hold V): quick deep breaths, the inhale and the exhale as separate
    # clips of the same length so both halves take the same time (owner: quick; the one-take
    # version's inhale sounded like a pump; clips that start at full volume sound cut off).
    "breath_in"  = @{ prompt = "A single natural human inhale: a man takes one deep breath in through his nose, soft and airy, realistic, it starts softly from silence, swells, then fades out. Only the inhale. Close microphone, dry, no music, no background noise, no mechanical sounds."
                      seconds = 1.2; influence = 0.8 }
    "breath_out" = @{ prompt = "A single natural human exhale: a man breathes out through his mouth, a soft relieved deep breath out, realistic, it starts softly from silence, swells, then fades out. Only the exhale. Close microphone, dry, no music, no background noise."
                      seconds = 1.2; influence = 0.8 }
    # The same for a female driver (needs.gd picks _f by the driver's look).
    "breath_in_f"  = @{ prompt = "A single natural human inhale: a woman takes one deep breath in through her nose, soft and airy, realistic, it starts softly from silence, swells, then fades out. Only the inhale. Close microphone, dry, no music, no background noise, no mechanical sounds."
                      seconds = 1.2; influence = 0.8 }
    "breath_out_f" = @{ prompt = "A single natural human exhale: a woman breathes out through her mouth, a soft relieved deep breath out, realistic, it starts softly from silence, swells, then fades out. Only the exhale. Close microphone, dry, no music, no background noise."
                      seconds = 1.2; influence = 0.8 }
    # Trial (2026-12-11): the drunk Partier retching before "It's too late for promises" (uk/ru takes,
    # where v3's [retching] tag made no sound). Spliced in front of the voice line, kept in export/voice_ab/retch_*.
    "retch_m" = @{ prompt = "A drunk man suddenly retching and gagging twice, a wet heaving vomiting sound, realistic, close microphone inside a small car, dry, no music, no words."
                   seconds = 1.6; influence = 0.7 }
    "retch_f" = @{ prompt = "A drunk woman suddenly retching and gagging twice, a wet heaving vomiting sound, realistic, close microphone inside a small car, dry, no music, no words."
                   seconds = 1.6; influence = 0.7 }
}

$dir = if ($OutDir) { Join-Path $root $OutDir } else { Join-Path $root "assets/audio/el" }
New-Item -ItemType Directory -Force $dir | Out-Null
$made = 0
foreach ($id in $effects.Keys) {
    if ($Only.Count -gt 0 -and -not ($Only -contains $id)) { continue }
    $out = Join-Path $dir "$id.mp3"
    if ((Test-Path $out) -and -not $Force) { "skip $id (exists)"; continue }
    $e = $effects[$id]
    $body = @{ text = $e.prompt; duration_seconds = $e.seconds; prompt_influence = $e.influence } | ConvertTo-Json -Compress
    Invoke-WebRequest -Uri "https://api.elevenlabs.io/v1/sound-generation?output_format=mp3_44100_128" -Method Post `
        -Headers @{ "xi-api-key" = $key; "Accept" = "audio/mpeg" } -ContentType "application/json; charset=utf-8" `
        -Body ([Text.Encoding]::UTF8.GetBytes($body)) -OutFile $out -UseBasicParsing
    "made $id ($((Get-Item $out).Length) bytes)"
    $made++
}
"$made effect(s) generated. Run Godot with --import once so the game picks them up."

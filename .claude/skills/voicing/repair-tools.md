# Repairs and checks (ffmpeg is installed since 2026-12-08)

Every result goes on a page first (SKILL.md). After anything lands in assets: loudness, lip sync, `--import`.

- **Loudness**: `python tools/voice_loudness.py` (EBU R128 per take -> `assets/audio/voice/gain.txt`, dB per take added by Sfx.voice on top of VOICE_GAIN;
  target = median of all takes, gain capped by the take's true peak; MP3s untouched; gain.txt is in the export include_filter).
- **Lip sync**: `python tools/make_lipsync.py` -> assets/audio/voice/mouth.txt (in the export include_filter too).
- **Fades, silence, breath, noise for a list of picks**: `voice_round.py apply` (SKILL.md). One take: `python tools/denoise.py <in.mp3> <out.mp3> [--strong] [--fade 0.07]`, or `--fade-only <in.mp3> <out.mp3>`.
- **Takes that stop while still loud (cut off)**: `python tools/find_cutoffs.py --fade` (tail vs speech level -> export/cutoffs.tsv, 0.15 s fade + 0.2 s silence
  copies in export/voice_ab/fade), `python tools/make_fade_review.py` -> export/voice_fade_review.html (old / faded / redo, worst first),
  then `python tools/find_cutoffs.py --apply <FADE lines>` (originals in export/voice_ab/fade_orig).
- **A tick after the last word** (too quiet for find_cutoffs): `python tools/find_end_clicks.py --copies` -> export/voice_ab/click_a, page via
  make_voice_compare.ps1 (command in the script header); its cut is wrong after t/k/p (use `--soft` = 70 ms fade there).
- A 5 ms tick after real silence that find_end_clicks rates inaudible: `python tools/find_silent_ticks.py` -> export/voice_ab/tick_cut.
- tools/cut_breath.py cut real words: don't use it unreviewed. Loudness alone can't find where words end; look at voicing too, or read the levels.
- **Cut a tail without re-encoding**: `python tools/trim_mp3.py <file.mp3> <seconds>` (cut inside a silence).
- **Halve the longest pause inside a take**: `python tools/cut_pause.py <file.mp3> [--keep 0.3] [--index N] [--show]`.
- **Join a start to a separately made ending**: `python tools/join_mp3.py <head.mp3> <cut_s> <tail.mp3> <out.mp3>` (make the ending alone with a swap that removes the start).

---
name: voicing
description: Everything about spoken lines in Skyfare (ElevenLabs takes for passengers, the driver, police and TV, in English, Ukrainian and Russian). Covers making new takes, listening pages and rounds of the owner's picks, what the owner's comments mean ("fade 70ms", "cuts off too early", "redo myself"...), pronunciation tricks, voices, repairs (silence, breath, clicks, noise), loudness and lip sync. Use when the owner pastes picks ("uk/pax_... = b  # fade 70ms"), says takes are in Downloads, asks for new or changed lines to be voiced, or says something sounds wrong, and before running make_voices.ps1, voice_round.py or any tools/*voice* script or touching assets/audio/voice.
---

# Voicing

Read this page first, then only the file the task needs.

| The task | File |
|---|---|
| New lines, new role or language, voices, tags, settings, what is voiced so far | [making-takes.md](making-takes.md) |
| A word said wrong, an accent, a stress | [pronunciation.md](pronunciation.md) |
| Clicks, breaths, cut-off ends, pauses, joining, checking many takes at once | [repair-tools.md](repair-tools.md) |

## Rules that always hold

- Never type the owner's key (it is in the User env var ELEVENLABS_API_KEY). On a permission error from the API: stop, ask the owner to add the permission.
- Never change a take in assets unreviewed, not even when the owner's note names the fix ("70ms", "denoise"): make it, show it on a page, wait for the pick.
- Links to pages: this PC's Wi-Fi address, never localhost (CLAUDE.md, "Working with the owner").
- Every listening page has the quick comment buttons under each take (`QUICK` in make_voice_compare.ps1 and make_voice_second_pass.ps1). A new page tool needs
  them too; a comment the owner keeps typing = one more button.
- Every new take ends in measured silence before the owner hears it (`tools/clean_end.py`, making-takes.md "Clean endings"; owner, 2026-12-29: "much better how clean").
- You can't hear the takes: say so, and say what was chosen by measurement.
- Subtitles stay clean: spoken spellings go into tools/voice_stress.txt or a swap, never into the CSV.

## A round, step by step

A round = `export/voice_ab/<round>/<column>/<lang>/<id>.mp3` + `hints.txt` (a line under a caption). Columns: a, b, c... = takes, fixed / fixed2 = repaired
copies, mine = the owner's own.

1. Save the pasted lines (`lang/id = pick  # comment`) to a file. Go by the lines, not by the counts in the header.
2. `python tools/voice_round.py apply <picks.txt> --cols <cols.txt> --out <round> [--cuts <cuts.txt>]` (`column = folder` per line in cols; `lang/id | seconds | fade` in cuts):
   clean picks go into the game, commented ones become repaired copies, the rest is listed: new takes, or the owner redoes them.
   Takes not on the owner's list yet (no pick, no comment) must be carried over by hand: copy them into the new round.
3. New takes: `... takes <plan.txt> --out <round>_new [--dry]` (4 at once; `langs | ids | column | tags | swaps | after | stability | model | langtag`),
   then `... best <round>_new <round>` = of six or more plain takes per line, the three that end most cleanly.
4. `... page <round> --title "<label>"` -> export/voice_compare_<round>.html. A new label per round: the picks are kept in the browser under it.
   Check that every audio file answers, then give the link.
5. For what went into the game, always all of: `python tools/voice_loudness.py`, `python tools/make_lipsync.py` (~1 min each), Godot `--import`, the script
   error check. Replaced an older take: back it up first (`export/voice_ab/<name>_orig`). New dialogue: rebuild `make_dialogue_review.py`.
6. All settled: settings of a winning retake into `$OVER` in make_voices.ps1, the owner's own takes into `$HAND`, the row out of docs/playtest_notes.md.

## What the owner's comments mean

| Comment | What to do |
|---|---|
| fade 70ms | afade over the last 70 ms + 0.15 s of silence. Faded already: 150 ms, from the take before the first fade |
| cut off the silence | both ends: 60 ms left in front, 130 ms behind ("after" / "at the start" = that end only). A click after the silence goes with it |
| cut off the breath | cut where the words end, short fade. Read the 40 ms levels (`levels()` in voice_round.py): a breath can be as loud as speech. When it runs into the last word, offer two cuts |
| denoise | tools/denoise.py, strong and gentle side by side (both have won) |
| cuts off too early | new takes through `clean_end.best`. By hand: six per line, keep the three cleanest ends. `[pause]` after the text ends cleanly; `[exhales]` saves the word but leaves a breath to cut |
| redo myself | the owner makes it on the ElevenLabs site: make no more takes of it, give prompts (below) |
| neither, no comment | new takes; the third time in a row with the same trouble: treat it as "redo myself" |
| unnatural, livelier, more ironic... | three takes with a different acting tag each |
| old # note | a diagnosis: what the candidate broke |
| neither # note | try again, gentler |

"neither # fade 70ms" = fade every take that was on offer. A pick with a fix always goes back on the page next to its repaired copy.

## "Redo myself"

1. `lang/id | swaps | tags | note` per line in a list (2-3 different wordings per take), `python tools/voice_round.py prompts <list.txt> --out <round>`
   -> export/voice_prompts_<round>.html: voice, model, stability, language, file name and prompts with a Copy button. Check the prompts for spellings
   voice_stress.txt puts in by itself ("смог" -> "смох"; a "+" after the vowel avoids it).
2. The files come into `export/voice_ab/<round>_mine/<lang>/<id>.mp3`, or lie in the owner's Downloads as "ElevenLabs_<UTC time>_<voice>_...mp3" (copy, don't move).
   The name tells the voice, not the line: match them by sound (levels, `showspectrumpic` in ffmpeg: hisses, bursts, number of vowels), not by the order made.
3. `... mine <round>` puts them on the page as "mine"; add a trimmed copy as "fixed" (the site leaves silence at the end). Picked = into the game and into `$HAND`.

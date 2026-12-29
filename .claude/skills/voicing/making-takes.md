# Making takes

`powershell -File tools/make_voices.ps1 [-Only cop_smog] [-Langs uk,ru] [-Force]` -> assets/audio/voice/<lang>/<id>.mp3 (text = the CSV caption, per-line voice /
model / emotion tags in the script; run Godot `--import` after). `-Only` takes wildcards (`"pax_partier_*"`), `-DryRun` prints model, voice, stability and text and calls nothing.

- **Trials go to another folder**: `-OutDir export/voice_ab/<variant> -LangTag native|accent|none [-WithStress] [-Model eleven_multilingual_v2] [-Tags ..] [-Swap "from>to;.."] [-After " [pause]"] [-Stability 0|0.5|1]`.
- **Always pass the language** (owner: odd accents otherwise): `language_code` in the request, plus the per-language v3 tag from the owner's A/B test
  (2026-12-06, `$LANG_TAG_MODE`): en/uk = native-speaker tag in front of the text, ru = no tag (it sounded more native without).
- make_voices.ps1 is read as ANSI by Windows PowerShell: no Cyrillic in it (use `Cyr 0x...`); Cyrillic goes in the .txt files.
- New lines before voicing: `python tools/make_lines_review.py [regex ...]` -> `export/lines_review.html` (edit EN/UK/RU per row, tick fine; output `KEY | lang | text` / `OK KEY`).

## Clean endings (2026-12-29, the owner liked the result: do it for every new take)

v3 often stops the file inside the last word's tail; a fade can't bring the tail back. What worked, in this order (`tools/clean_end.py`):
1. A pause tag after the text: ` [short pause]`; if the end is still cut, ` [pause]`. By turns, up to 6 tries. The same request can fail once and work the next time.
2. Measure instead of trusting the tag: at least 0.16 s of quiet (28 dB under the peak) behind the last word, else take it again. Short exclamations fail most.
3. Then trim: 0.45 s left behind the last word, the last 0.2 s faded, so that a long pause doesn't stretch the scene.
4. The noise floor is measured too, only comparable between takes with a pause: Bella about -80 dB under the peak, some library voices -45 (heard as noise).
   The number is a hint, not a verdict: the owner heard noise in a voice (Viktoriia) that measured fairly clean. Prefer a clean voice to denoising.
`python tools/clean_end.py <files>` prints it for any takes ("<-- CUT OFF"); in a script `clean_end.best(make, path)`. Used by make_trailer_voice.py;
`voice_round.py takes <plan> --out <round> --clean` does it for a round (one take per plan line).
make_voices.ps1 alone doesn't use it: run it over its takes and redo the marked ones.

- Choosing a voice: the same lines by 3-4 voices side by side, one pick for all, comments only where a take is wrong. A premade voice (Bella) can win over natives.
- "livelier" / "robotic": 3-5 takes, each with a different acting tag ([excited, beaming], [playful, laughing], [sleepy, tender]...), not the same tag again.

## Trailer narrator

`python tools/make_trailer_voice.py uk_daryna ru_bella` -> export/trailer/narrator/<lang>_<voice>/nar_<n>.mp3 (texts, spoken spellings and tags in the script; delete a take to redo it).
Owner's picks: en Bella, uk Daryna (2026-12-29), ru Bella (2026-12-29). Bella ru takes picked: line 3 [playful, laughing], line 6 [calm] (kept in ru_bella; "livelier" = playful, "robotic" = calm won over the tender tags). Line 6: "Ви незамінні!" / "Вы незаменимы!" (owner's wording).

## What is voiced

- cop_smog (v3, frustrated), cop_lost, cop_rights_1-3, cop_nap_m/_f + cop_pull_over (Megaphone bus: patrol finds you napping / every ordinary stop).
- driver_rage_1-10_m/_f (male/female driver by look; {ARGH} in a spec = a spoken "AAARGH" per language).
- home_<group>_<n>_m/_f (room lines: enter/tea/fridge/bed/door/tv, counts in home.gd SAY_LINES) + home_tv_news_1-5 (anchor, played on the "Tv" bus).
- Every PAX_* / SELF_* row: ids = lower-case key + _m/_f; acting tags per type in `$PAX_ACT`, per self-talk moment in `$SELF_ACT`; "male|female" cells split per take.
  Scripts, key and speaker conventions, decisions: `docs/voice_scripts_decisions.md`. Same-sex couples / partner lines draft: docs/diversity_draft.md.

## Voices

- en = English premade voices (Callum, Laura, Daniel, cops); uk/ru = native Voice Library voices the owner picked
  (2026-12-07, `$LANG_VOICES` in make_voices.ps1, added to the account as "Skyfare UK/RU ..."; the key has voices_write).
- New role or language: `powershell -File tools/find_voices.ps1 [-Langs uk]` -> `export/voice_pick.html` (previews + role picker) -> owner pastes picks.
- Passengers (20 roles `pax_<type>_m/_f`, couple = one man + one woman): `powershell -File tools/find_pax_voices.ps1`
  -> `export/pax_voice_pick.html` (per role: brief + sample line, per language native-only candidates, en premades first = no voice slot).
  Picks live in tools/pax_voices.txt; library voices are added to the account as "Skyfare <role> <lang>" on first use.

## Lists in make_voices.ps1

- `$OVER` = a take's own settings, per language (the winner of a trial), so a later run makes it the same way.
- `$HAND` = takes the owner made by hand on the ElevenLabs site: never overwritten, not even with -Force; add any new one there.

## A take that stays wrong

List variants in `tools/voice_trials.txt` (tags, lang tag, stability, model, spelling swaps), `powershell -File tools/voice_trials.ps1` -> `export/voice_trials.html`
(owner picks one per take) -> copy the winner into assets and its settings into `$OVER`.

## Pages besides the rounds

- One group: `powershell -File tools/make_voice_review.ps1 [-Filter pax_partier]` -> `export/voice_review.html` (play each take, tick the bad ones, copy the `-Only` list).
- By hand: `powershell -File tools/make_voice_compare.ps1 -New dirA,dirB -Names a,b -Label <name> [-Hints <file>] -Out export/voice_compare_<name>.html`: old + each candidate + "neither" + a comment
  per take; picks kept in localStorage. Takes shown = those still in the folders: settled ones drop off once their files are moved aside.
- Many batches on one page: plan `tools/redo/<name>.txt` (`langs | ids | tags | langtag | swaps | swaps for take b`), `powershell -File tools/redo_takes.ps1 -Plan ... -Name <name>`
  -> export/voice_ab/<name>_a,_b; `powershell -File tools/make_voice_second_pass.ps1 -Groups a,b -Out export/<page>.html -Title "<pass>"`
  (old/a/b + comment per take, auto-play; output lines `group lang/id = pick  # comment`).
- Dialogue sequences (pauses + retakes): `python tools/make_dialogue_review.py` -> `export/dialogue_review.html` (per language/genders,
  drag the pause after a line, tick redo); `GAP <lang> <take> <s>` lines go into `assets/audio/voice/gaps.txt` (RideTalk `_gap_after`).
- Partier voiced as the test type (2026-12-07); "drunk v2" (hiccup, drawl, giggle: `mid`/`drawl`/`after` in `$PAX_ACT`) is in export/voice_ab/partier_drunk_v2.

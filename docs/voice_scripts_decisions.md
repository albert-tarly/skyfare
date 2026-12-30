# Passenger dialogues and driver self-talk: decisions

Owner review of [voice_scripts_review.html](voice_scripts_review.html) (draft 1), 2026-12-07. All 283 lines kept as written
(200 passenger dialogue lines, 83 self-talk lines), all 10 passenger types included. Also in the Notion decision log.

## Decisions

| Topic | Decision |
|---|---|
| Passenger voices | Two voices per type (male + female), picked by the passenger's look |
| Driver voice | Same male/female driver voices as the rage lines and breathing (Callum / Laura in EN, the native UK/RU picks) |
| Talk per ride | Boarding line + one conversation (after ~20 s of flight) + rough-ride reactions (at most every 20 s) + goodbye (good or bad ride) |
| Subtitles | Strip under the rear-view mirror, coloured by speaker (passenger blue, 2nd passenger violet, driver yellow) |
| Behaviour | Full, in one go: patience/tip rules per type **and** their events (see below) |
| Arguing couple | Kept; the "pick a side" answer (TALK2_3_D / TALK2_4_D) plays at random until the payment-denial dialogue system adds real 1/2 choices |
| Self-talk frequency | Empty cab only, at most once per 2 min; area lines once per visit, not again for 10 min; never over rage outbursts, police or a passenger |
| Self-talk vs rage | Rage 70+: the rage outbursts take over, calm self-talk stops |
| Translations | Kept lines translated, owner proofreads UK/RU before any voice is made |
| Owner note | `SELF_LOST_COPS_1` ("And they say the smog is bad for you") only after losing the police **in the smog** |

## Behaviour per type (from the review page, approved)

| Type | Key | Rules and events |
|---|---|---|
| The Exec | EXEC | Patience drains 1.5× faster; tip grows with speed; a detour costs a star |
| The Tourist | TOURIST | Pays more for longer rides; patience drains slowly; likes the smog |
| Crown Resident | VIP | Tips only for smoothness: bumps cut the tip hard, a perfect ride pays ×2 |
| The Partier | PARTIER | Night only; changes destination once mid-ride; may throw up on rough flying (cleaning fee); sometimes doesn't pay, sometimes pays triple |
| The Shady Client | SHADY | Big cash; asks to lose a "tail" car (bonus); a patrol seeing you with them aboard adds heat |
| The Arguing Couple | COUPLE | Patience drains whatever you do; the choice changes the tip (later, see above) |
| The Old-Timer | ELDER | Pays little; a gentle ride gives +0.1 rating; patience drains very slowly; hard bumps hurt the rating double |
| The Android | ANDROID | Doesn't care about speed or bumps; pays in vouchers worth a bit less than cash; hook for story arc A |
| The Streamer | STREAMER | Rating swings both ways (stunt/near-miss +, crash −−); asks for dares |
| The Night-Shift Worker | WORKER | Pays the exact fare, rarely tips, never complains about bumps; a calm ride lowers your rage a little |

## Text conventions (i18n/strings.csv)

- `PAX_<TYPE>_<PART>_<n>[_A|_B][_D|_P2][_TO_M|_TO_F]`. PART = BOARD, TALK1, TALK2, ROUGH, GOOD, BAD, POLICE (2026-12-24: the patrol wants the taxi).
  A beat of several lines (the couple) uses `_A`, `_B` in order.
- Speaker from the key: no suffix = the passenger, `_D` = the driver, `_P2` = the second passenger.
- Arguing couple: the first passenger is the **man**, `_P2` the **woman** (fixed pair, so their UK/RU forms fit each other).
- A cell `male text|female text` = gender forms (`Plural.gender`), whole sentences on both sides.
  Passenger keys: the passenger's gender. `_D` and `SELF_` keys: the driver's gender.
- `_TO_M` / `_TO_F`: a passenger line that depends on the **driver's** gender (bro / sis, young man / young lady).
- `SELF_<MOMENT>_<n>` for self-talk: CROWN, SUBURBS, BEACH, STORM, SMOG_IN, SMOG_DEEP, SMOG_OUT, IDLE, CRUISE, NIGHT,
  DAWN, GARAGE, DEPOT, FUEL, HUNGRY, TIRED, SCRAPE (into what stands still; line 3 "Sorry, wall." only to a wall), BUMP (into another car; owner, 2026-12-29), NEAR_CRASH, LOST_COPS, TIP_GOOD, TIP_NONE, MONEY.
- English changes after the review: `PAX_ELDER_GOOD_2` got a male form ("my late wife") next to "my late husband";
  in proofreading (2026-12-07) the owner rewrote `PAX_ANDROID_TALK2_5`, `PAX_ANDROID_ROUGH_2`, `PAX_STREAMER_GOOD_1`
  ("Can't look too easy to please" instead of "I have a brand to protect"), `SELF_CROWN_1`, `SELF_SUBURBS_6`.
- The Android and the Streamer speak in either voice, so their gendered UK/RU lines carry both forms
  (`PAX_ANDROID_TALK2_5` молився|молилася, `PAX_STREAMER_GOOD_1` невибагливим|невибагливою).

## Order of work

1. ~~Scripts approved~~ (2026-12-07)
2. ~~UK/RU translations written and proofread~~ (2026-12-07; 19 lines reworded by the owner, the rest approved)
3. ~~Passenger voices picked~~ (2026-12-07, all 60 in `tools/pax_voices.txt`: 13 English premades, 47 library voices to add to the account)
   → make_voices.ps1 gets the PAX/SELF lines (gender forms split by `|`)
   - Partier test (2026-12-07): v1 ("[drunk, slurring, giggly]") was "not drunk enough". v2 = heavier tags + a hiccup
     after the first sentence + "..." drawl + a drunken giggle at the end (`mid`/`drawl`/`after` in `$PAX_ACT`, now the default).
     Owner's old/new pick (export/voice_ab/partier_drunk_v2_picks.txt): 58 v2 takes moved into the game, `uk/pax_partier_bad_1_f`
     keeps v1 (don't regenerate it). The other 37 takes (most Ukrainian male lines, Ukrainian rough/talk lines, some English and
     two Russian ones) were good in neither version: they stay in export/voice_ab/partier_drunk_v2 (still on
     export/voice_compare.html) until the owner says what's wrong with them.
   - Round 2 (owner's comments): 3 more v2 takes kept (uk good_2_f, rough_1_f, talk1_1_to_m_f). Problems heard:
     English takes start with stray sounds ("nom", "not", "ne", "elen"); many takes "not drunk at all" (nearly every
     Ukrainian male take: voice Ivo); Ukrainian male starts sound Russian (owner: try the accent tag); "ahs" instead of a
     hiccup in Ukrainian; ru "Водитель-ль" sounds unnatural (say "Водителлль"); uk "смог" needs the soft Ukrainian г;
     uk "глибоко" stressed wrong.
     v3 prompt: short tags `[very drunk] [slurring]`, no language tag in English, `[Ukrainian accent]` in Ukrainian;
     tools/voice_stress.txt: uk смог/Смог -> смох/Смох (every Ukrainian take from now on), uk! глибоко -> глибо́ко,
     ru Водитель-ль -> Водителлль. Two v3 takes per open line (export/voice_ab/partier_drunk_v3a, _v3b), compared on
     export/voice_compare.html against the game's take. If Ivo still isn't drunk, pick another Ukrainian partier voice.
   - Round 3: 29 v3b takes kept (every English and Russian line now settled). Not drunk at all, neither kept: 5 Ivo takes
     (uk talk1_1_to_f_m, talk1_1_to_m_m, talk1_5_m, talk2_1_m, talk2_5_m). Kept but to improve: uk board_3_m (not drunk enough,
     stress on "їде"), talk1_3_m (not drunk enough), talk2_3_f/m (the forced stress mark on "глибоко" is ignored by v3).
     v4 for those 9: a = `[extremely drunk] [slurring heavily]`, no language tag, "ГлибОко"/"ЇДЕ" in capitals;
     b = same + `[mumbling]`, accent tag, drawn-out "Глибо-о-око", "ЇДЕ". New Ukrainian candidates for pax_partier_m in
     export/pax_voice_pick_more.html in case Ivo can't play drunk.
   - Round 4: owner swapped the Ukrainian drunk man to **Adrian H.** (tools/pax_voices.txt, added to the account as
     "Skyfare pax_partier_m uk Adrian"; Ivo stays on the account, unused). All 16 of his lines redone in two versions:
     adrian_a = the v3 prompt, adrian_b = the v4a prompt (both with "ГлибОко"/"ЇДЕ"). uk talk2_3_f keeps its v4a/v4b retry.
   - Round 5: Adrian kept for 15 lines (13 adrian_b = `-Tags "[extremely drunk] [slurring heavily] " -LangTag none`,
     good_2_m and talk2_5_m adrian_a). Owner: the stress is гл**И**боко (not глибо́ко): voice_stress.txt now says
     "ГлИбоко"/"глИбоко" (spelling, no stress mark). Retries (fix_a / fix_b, same b prompt) for: board_1_m (came out "водідю":
     "Водіюууу" / "Водію-уууу"), board_3_m (too much stress on їде, no pause, just curious: a `[curious]` / `[puzzled, wondering]`
     tag before the last sentence, no capitals), talk1_3_m ("гей гей" too quiet: `[loudly, calling out] Гей! Гей!` /
     `[shouting to get attention] Гей! ГЕЙ!`), talk2_3_m/f ("ГлИбоко" / "Гли-и-ибоко").
   - Round 6: all 5 fix_a kept. **Partier done in every language** except uk talk2_3_m: stress right now, but Adrian says a hard
     г (should be the soft Ukrainian г). Trying spellings "ХлИбоко", "ГхлИбоко", "Г'лИбоко" (export/voice_ab/partier_g_h1..3).
   - Round 7: "ГхлИбоко" won (in the game; now in voice_stress.txt for every Ukrainian take), but "Ого" came out with a
     hard г. Trying "Огхо" / "Охо" / "О-гхо" on top (export/voice_ab/partier_g_o1..3).
   - Round 8: "О-гхо" sounds closest (delivery and intonation), but that take stressed глибоко wrong again: the stress
     varies from take to take. Three fresh takes with the same spelling (export/voice_ab/partier_ogo_1..3).
   - **Partier finished (2026-12-07)**: take 1 kept; "О-гхо" added to voice_stress.txt. Lessons for the other types:
     Ukrainian г needs "гх" spellings, stress is fixed by spelling (capital vowel) not by stress marks, and stability 0.0
     varies stress per take, so a few rolls per stubborn line are normal.
   - **All types voiced (2026-12-07)**, then reviewed per type (export/review/<type>.html, now with auto-play). Retries:
     tools/redo/<type>.txt -> tools/redo_takes.ps1 (two takes a/b per flagged line). Text changes from the reviews:
     Exec BOARD_3, Tourist BOARD_1/GOOD_1, Elder TALK2_4_D, Android TALK2_2_D ("А що таке «сон»?") + ru TALK2_4_D,
     Streamer TALK2_4_D ("Гей, в чаті! Які чайові залишимо?"), Worker BOARD_3 ("Я і є чайові"), Partier ROUGH_2 ("А от машина
     постраждала"). New voices: uk pax_tourist_f = Marlena (Torri sounded overdriven), uk pax_streamer_m = AniVoxTaler
     (younger, livelier). Elders keep their voices (owner, 2026-12-08: few old native uk/ru voices exist in the library).
   - **Second pass (2026-12-08)**, one page for every retry (tools/make_voice_second_pass.ps1): 143 picks moved into the game,
     23 open. Lessons: "смогху"/"смогхом" came out "смохху" (dropped: "смогу"/"смогом" are fine as written; "смох" for
     "смог" stays), "СкАргху" -> "скарху" (now "СкАргу"), "ОптимАльний" -> "оптімальний" (dropped); capital-vowel stress
     did NOT fix поверх, платить/заплатить, заплатите, узнаете, ненавидить: third pass tries a = stress mark, b = "пО-верх"
     style hyphenation (redo_takes.ps1 plan column 6 = take b's own swaps). Long pauses can be shortened without re-recording:
     tools/cut_pause.py (no ffmpeg needed). Third pass: export/voice_third_pass.html (tools/redo/pass3.txt).
   - **Third pass (2026-12-08)**: 21 picks in the game, 12 open -> fourth pass (tools/redo/pass4.txt,
     export/voice_fourth_pass.html). The stress mark worked where capitals didn't (платить, some поверх);
     "полетИте" came out "політите" (dropped). Pauses cut in the game takes with cut_pause.py: ru exec talk1_3_f to 25 %,
     _m to 20 %, uk vip board_3_f "за ... тишею" to 30 %. Owner's emphasis spelling: "А та — ВЛАДЕЕТ / ВОЛОДІЄ банками".
   - **Fourth pass**: 3 picks, 9 open -> fifth pass (tools/redo/pass5.txt, export/voice_fifth_pass.html) with the owner's
     sound-spellings: "ВЛАДЕЕЕТ", "ВОЛОДІІЄ", "сэбэ", "заплатыть", "ПООверх"; soft г tried as "смоhгу" / "смоɣу" (IPA, with the
     accent tag). A line whose ending needs its own delivery: generate the ending alone (swap the start away) and join it
     after the game take's start with tools/join_mp3.py (ru shady board_2_m "Нормально умеешь?").
4. ~~Build: passenger types + events, dialogue player + subtitle strip, self-talk triggers~~ (2026-12-08:
   scripts/passengers.gd, ride_talk.gd, self_talk.gd, rules in fares.gd; see CLAUDE.md). First versions of two events:
   the Shady "tail" = stay in the smog or over 200 km/h (160 until 2026-12-30) for 8 s (no chasing car yet); Streamer dares = hit 180 km/h or
   drop 28 floors within 15 s. Every line the game can pick has a take in all three languages (2,922 checked).

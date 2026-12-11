# Diversity draft (owner review before voicing), 2026-12-09

## 1. Couples: man + woman, two men, two women

The couple ride picks its pair: man + woman (as now), two men or two women. Speaker 1 ("P") and speaker 2
("P2") keep their lines; only the voices and a few Ukrainian/Russian word forms change.

**Two men.** P2's lines (13 of them) get a second male voice. No text changes: every P2 line already speaks to a man,
and none of P2's own verbs carry a gender.

**Two women.** P1's lines (14) get a second female voice, and six lines change form:

| Line | EN (same for every pair) | UK, two women | RU, two women |
|---|---|---|---|
| BOARD_1_B_P2 | You tell the driver. You always know best. | Сама скажи. Ти ж завжди знаєш краще. | Сама скажи. Ты же всегда знаешь лучше. |
| TALK1_1_P2 | You forgot. | Ти забула. | Ты забыла. |
| TALK1_2 | I didn't forget. I'm celebrating it on the inside. | Я не забула. Я святкую в душі. | Я не забыла. Я праздную в душе. |
| ROUGH_1_B | Yes. I arranged the crash. | Так. Я замовила аварію. | Да. Я заказала аварию. |
| ROUGH_2_B_P2 | Hold your own hand. | Сама себе тримай. | Сама себя держи. |
| GOOD_1_B_P2 | That means thanks for not listening. | Вона хотіла сказати: дякуємо, що не слухали. | Она хотела сказать: спасибо, что не слушали. |

How often (owner, 2026-12-10): man + woman 80 %, two men 10 %, two women 10 % (Economy.PAX_COUPLE_MM / _FF). Built; texts approved in English, uk/ru on export/lines_review.html.

## 2. Passengers who talk about their partner

Each rider has a partner in the background. About 1 in 5 men has a husband and 1 in 5 women has a wife; the rest
have a wife or husband as now. Lines that mention the partner get both versions. One line has a partner today
(Elder GOOD_2, "my late wife / husband"); five new lines bring the partner into other types.

| Type, part | Man with a wife / woman with a husband | Man with a husband / woman with a wife |
|---|---|---|
| ELDER GOOD (exists) | You fly like my late wife / husband. Like nobody's watching. Thank you, dear. | You fly like my late husband / wife. ... |
| WORKER BOARD (new) | Home, please. My wife / husband works nights too: we say hello and goodnight at the same door. | My husband / wife works nights too: ... |
| TOURIST BOARD (new) | My husband / wife stayed at the hotel. Says the smog is "not on the itinerary". | My wife / husband stayed at the hotel. ... |
| EXEC BAD (new) | My wife / husband will hear about this. She's / He's a lawyer. | My husband / wife will hear about this. He's / She's a lawyer. |
| PARTIER GOOD (new) | Don't tell my girlfriend / boyfriend I was sick. Actually, tell her / him. She'll / He'll laugh. | Don't tell my boyfriend / girlfriend ... |
| ELDER TALK (new) | Fifty-two years with my wife / husband. Every one of them by taxi. We never could park. | Fifty-two years with my husband / wife. ... |

UK and RU versions will be written the same way once the English is approved (both forms in each cell).

## 3. Voices needed (ElevenLabs)

- A second male couple voice (EN/UK/RU) and a second female couple voice (EN/UK/RU): picked on
  `tools/find_pax_voices.ps1` -> `export/pax_voice_pick.html` like the other roles.
- New takes: 13 P2 lines x 3 languages (two men), 14 P1 lines x 3 (two women), the 6 changed lines' partners,
  and the six partner lines x 2 versions x 2 genders x 3 languages.

## 4. Looks (done in code, waiting for the per-type picks)

Every character model now takes 7 skin tones (fair to deep brown) and 6 hair colours (own, black, dark brown,
grey, blond, auburn). Riders pick one at random within their type's choice; the driver picks in the new-career menu.
Per-type choices: `export/look_picker.html` (paste the result lines back).

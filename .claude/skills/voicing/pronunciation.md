# Pronunciation

- Spoken spellings (Farewell -> "Фервел" in uk, "Фэрвел" in ru) live in `tools/voice_stress.txt` (`lang | word | say+it`), whole words, case-sensitive, never in the CSV.
- **Stress**: write the stressed vowel as a capital ("двигУне", "отО", "отЕ"). NO stress marks ("+") by default: they made takes worse; `-WithStress` adds them,
  `uk!` as the language forces them for one word. A word the owner heard stressed wrong = a row in voice_stress.txt, so it stays right in later lines.
- **Weight on a word**: the whole word in capitals ("СВІТИТЬСЯ").
- Russian/Ukrainian "э": spell it with э when a word comes out soft ("морэ").
- **Ukrainian soft "г" at a word's end ("смог")** comes out as "х", and the owner wants a real г. The row "смог -> смох" in voice_stress.txt is an older choice:
  avoid it with a swap ("смо+г"). "смо+гг" got one take right; safer is a wording with a vowel after it ("смогу"). «Смог.» and «Теж смог.» alone
  were rejected in three rounds; the owner made those four on the site themselves (2026-12-29, in `$HAND`).
- "смогу" / "смогом" stay as written: "смогху" came out as "смохху". "глибоко" = "гхлИбоко". IPA (/.../) was worse.
- Bad accent in general: try, in this order, stability 1, `-LangTag accent`, model eleven_multilingual_v2 (it ignores [tags]).

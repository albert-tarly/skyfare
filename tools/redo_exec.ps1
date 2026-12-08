# Owner's Exec review (2026-12-07): retries into export/voice_ab/exec_a and exec_b (two takes each), then a compare page.
# Each group = one acting change; -Tags replaces the line's own tags, -Swap = spoken-only spellings.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$groups = @(
    @{ langs = "en"; only = "pax_exec_talk1_5_f,pax_exec_talk2_5_f"; tags = "[sarcastic] [frustrated] [impatient] " }
    @{ langs = "uk"; only = "pax_exec_talk1_5_f,pax_exec_talk1_5_m,pax_exec_talk2_5_f,pax_exec_talk2_5_m"; tags = "[sarcastic] [frustrated] [impatient] " }
    @{ langs = "ru,uk"; only = "pax_exec_rough_1_f"; tags = "[startled] [sarcastic] [cutting] " }
    @{ langs = "ru"; only = "pax_exec_board_1_f"; tags = "[lively] [demanding] [impatient] " }
    @{ langs = "uk"; only = "pax_exec_board_1_f,pax_exec_board_1_m"; tags = "[demanding] [commanding] [impatient] " }
    @{ langs = "ru"; only = "pax_exec_board_2_f" }
    @{ langs = "ru,uk"; only = "pax_exec_board_3_f,pax_exec_board_3_m" }
    @{ langs = "ru,uk"; only = "pax_exec_good_1_f"; tags = "[friendly] [warm] [a little slower] " }
    @{ langs = "uk"; only = "pax_exec_good_1_m"; tags = "[dry] [curt] [businesslike] " }
    @{ langs = "ru"; only = "pax_exec_rough_2_f"; tags = "[startled] [angry] [aggressive] " }
    @{ langs = "uk"; only = "pax_exec_rough_2_f"; tags = "[startled] [strict] [stern] " }
    @{ langs = "ru"; only = "pax_exec_talk1_3_f,pax_exec_talk1_3_m"; swap = "Cyr:ru_left" }
    @{ langs = "uk"; only = "pax_exec_talk1_3_f,pax_exec_talk1_3_m"; swap = "Cyr:uk_left" }
    @{ langs = "uk"; only = "pax_exec_bad_2_f"; langtag = "accent" }
)
# Cyrillic swaps live in redo_exec.txt (this file is read as ANSI): key | from>to
$sw = @{}
foreach ($l in Get-Content (Join-Path $PSScriptRoot "redo_exec.txt") -Encoding UTF8) { if ($l -match '^(\w+)\s*\|\s*(.+)$') { $sw[$Matches[1]] = $Matches[2].Trim() } }
foreach ($v in "a", "b") {
    foreach ($g in $groups) {
        $a = @("-File", (Join-Path $PSScriptRoot "make_voices.ps1"), "-Langs", $g.langs, "-Only", $g.only, "-OutDir", "export/voice_ab/exec_$v")
        if ($g.tags) { $a += @("-Tags", $g.tags) }
        if ($g.langtag) { $a += @("-LangTag", $g.langtag) }
        if ($g.swap) { $a += @("-Swap", $sw[$g.swap.Substring(4)]) }
        & powershell @a | Where-Object { $_ -match "^made|rror" }
    }
}
& powershell -File (Join-Path $PSScriptRoot "make_voice_compare.ps1") -New "export/voice_ab/exec_a,export/voice_ab/exec_b" -Names "a,b" -Label "exec redo" -Out "export/voice_compare_exec.html"

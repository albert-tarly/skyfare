# Retries after an owner review: two takes per line into export/voice_ab/<name>_a and _b, then export/voice_compare_<name>.html.
# The plan is a UTF-8 text file (Cyrillic allowed there, not here: Windows PowerShell reads .ps1 as ANSI), one group per line:
#   langs | ids (comma list, wildcards ok) | tags (replace the line's own; empty = keep) | langtag (native/accent/none; empty = keep) | swaps (from>to;...) [| swaps for take b] [| after]
# A 6th column gives take b its own swaps (a and b try two spellings); "+" in a swap = the stress mark.
# A 7th column replaces what is said after the text, e.g. " [exhales]": v3 often clips the last word, a breath after it
# takes the cut; then a soft fade over the very end (tools/cut_breath.py often cut real words: see its warning).
# Within one take letter a take already made is skipped, so put specific groups before wide ones.
#
#   powershell -File tools/redo_takes.ps1 -Plan tools/redo/tourist.txt -Name tourist
param([Parameter(Mandatory = $true)][string]$Plan, [Parameter(Mandatory = $true)][string]$Name, [int]$Takes = 2)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$planPath = if ([IO.Path]::IsPathRooted($Plan)) { $Plan } else { Join-Path $root $Plan }
$groups = @()
foreach ($l in Get-Content $planPath -Encoding UTF8) {
    if ($l.Trim() -eq "" -or $l.TrimStart().StartsWith("#")) { continue }
    $p = @($l.Split("|") | ForEach-Object { $_.Trim() })
    while ($p.Count -lt 7) { $p += "" }
    $groups += @{ langs = $p[0]; only = $p[1]; tags = $p[2]; langtag = $p[3]; swap = $p[4]; swapb = $p[5]; after = $p[6] }
}
$letters = @("a", "b", "c", "d")[0..($Takes - 1)]
foreach ($v in $letters) {
    foreach ($g in $groups) {
        $a = @("-File", (Join-Path $PSScriptRoot "make_voices.ps1"), "-Langs", $g.langs, "-Only", $g.only, "-OutDir", "export/voice_ab/$($Name)_$v")
        if ($g.tags) { $a += @("-Tags", $g.tags) }
        if ($g.langtag) { $a += @("-LangTag", $g.langtag) }
        $sw = if ($v -ne "a" -and $g.swapb) { $g.swapb } else { $g.swap }
        if ($sw) { $a += @("-Swap", $sw) }
        if ($g.after) { $a += @("-After", " " + $g.after) }
        & powershell @a | Where-Object { $_ -match "^made|rror" }
    }
}
$dirs = ($letters | ForEach-Object { "export/voice_ab/$($Name)_$_" }) -join ","
& powershell -File (Join-Path $PSScriptRoot "make_voice_compare.ps1") -New $dirs -Names ($letters -join ",") -Label "$Name redo" -Out "export/voice_compare_$Name.html"

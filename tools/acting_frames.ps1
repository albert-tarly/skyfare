# Frame-by-frame review of one passenger idle: male and female body, one or more cameras, the idle
# played once in real time (2 s resting before it, 1.5 s after), every frame at -Fps.
# powershell -NoProfile -File tools/acting_frames.ps1 -Type EXEC -Idle call [-Shots 2,12] [-Len 7] [-Fps 10]
#   -Parts "BOARD,TALK1": instead of an idle, the demo's parts (acting_demo.gd) from the pickup cut-in to the
#   end of the getting out, each frame labelled with the line playing (or "cut-in") -> export/acting/frames_<type>_lines.html.
#   -> export/acting/frames_<type>_<idle>.html (+ its frames folder): all views side by side in step,
#      slider / arrow keys / play, a comment per frame, Copy -> "t=1.3s #13: comment" lines for the chat.
# Shots = STILL_SHOTS indexes in acting_demo.gd (2 head close-up, 9 front, 12 straight on, 13 from behind).
#   -Sex m: one body only (page name gets _m); -Res 960x540: the game window while filming; -Size 640:360 -Q 6: the page's
#   jpgs (small: one full ride is ~1000 frames a view). The raw frames are deleted after each view.
param([string]$Type = "EXEC", [string]$Idle = "call", [string]$Shots = "2,12", [string]$Len = "7", [int]$Fps = 10, [string]$Parts = "",
	[string]$Sex = "m,f", [string]$Res = "", [string]$Size = "960:540", [int]$Q = 3)
$g = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
$root = Split-Path $PSScriptRoot -Parent
$tmp = Join-Path $env:TEMP "skyfare_frames"
$name = "frames_{0}_{1}" -f $Type.ToLower(), $(if ($Parts) { "lines" } else { $Idle })
if ($Sex -notmatch ",") { $name += "_$Sex" }
$resArgs = @(); if ($Res) { $resArgs = @("--resolution", $Res) }
$outDir = Join-Path $root "export\acting\$name"
Remove-Item -Recurse -Force $outDir -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $outDir | Out-Null
$views = @()
foreach ($shot in ($Shots -split ",")) { foreach ($sex in ($Sex -split ",")) { $views += "${sex}_$shot" } }
$jobs = foreach ($v in $views) {
	Start-Job {
		param($g, $root, $tmp, $Type, $Idle, $Len, $Fps, $v, $outDir, $Parts, $resArgs, $Size, $Q)
		$sex, $shot = $v -split "_"
		$d = Join-Path $tmp $v
		Remove-Item -Recurse -Force $d -ErrorAction SilentlyContinue; New-Item -ItemType Directory -Force $d | Out-Null
		Set-Location $root
		if ($Parts) {
			$log = & $g --path . @resArgs --write-movie "$d\f.png" --fixed-fps $Fps --quit-after 20000 -- --new-game --auto-traits --test-fare `
				"--pax-acting=$Type" "--acting-parts=$Parts" "--acting-cam=$shot" --lang=en "--pax-sex=$sex" --pax-seed=3 2>&1
		} else {
			$log = & $g --path . --write-movie "$d\f.png" --fixed-fps $Fps --quit-after 3000 -- --new-game --auto-traits --test-fare `
				"--pax-acting=$Type" "--acting-frames=$Idle" "--acting-frames-len=$Len" "--acting-shots=$shot" --lang=en "--pax-sex=$sex" 2>&1
		}
		$start = -1; $end = 0; $labels = @()
		foreach ($l in $log) {
			if ("$l" -match "\[frames\] start (\d+)") { $start = [int]$Matches[1] }
			if ("$l" -match "\[frames\] end (\d+)") { $end = [int]$Matches[1] }
			if ("$l" -match "\[frames\] label (\d+) ?(.*)$") {
				if ($start -lt 0) { $start = [int]$Matches[1] }
				$labels += ,@([int]$Matches[1], $Matches[2].Trim())
			}
			if ("$l" -match "SCRIPT ERROR") { Write-Output "$v $l" }
		}
		$first = if ($Parts) { [Math]::Max(0, $start) } else { [Math]::Max(0, $start - 2 * $Fps) }   # (an idle: the 2 s resting before it)
		$lab = ($labels | ForEach-Object { "[{0},`"{1}`"]" -f ($_[0] - $first), $_[1] }) -join ","
		Set-Content -Path (Join-Path $outDir "$v.labels") -Value "[$lab]" -Encoding ascii
		$o = Join-Path $outDir $v
		New-Item -ItemType Directory -Force $o | Out-Null
		$k = 0
		for ($i = $first; $i -le $end; $i++) {
			$src = "$d\f{0:D8}.png" -f $i
			if (Test-Path $src) {
				ffmpeg -loglevel error -y -i $src -vf "scale=$Size" -q:v $Q ("$o\{0:D4}.jpg" -f $k)
				$k++
			}
		}
		Remove-Item -Recurse -Force $d -ErrorAction SilentlyContinue   # (raw frames: GBs)
		Write-Output "$v frames $k (idle from #$($start - $first))"
	} -ArgumentList $g, $root, $tmp, $Type, $Idle, $Len, $Fps, $v, $outDir, $Parts, $resArgs, $Size, $Q
}
$res = Wait-Job $jobs | Receive-Job
$res
$n = 99999; $idleAt = 0
foreach ($r in $res) {   # (an array of pairs got flattened by the pipeline: parse line by line)
	if ("$r" -match "frames (\d+) \(idle from #(\d+)\)") { $n = [Math]::Min($n, [int]$Matches[1]); $idleAt = [int]$Matches[2] }
}
$viewsJs = ($views | ForEach-Object { "`"$_`"" }) -join ","
$labelsJs = "{" + (($views | ForEach-Object { "`"$_`":" + (Get-Content (Join-Path $outDir "$_.labels") -Raw).Trim() }) -join ",") + "}"
$html = @"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>$Type $Idle - frames</title>
<style>
body{background:#16161c;color:#ddd;font:14px system-ui,sans-serif;margin:12px}
#grid{display:grid;grid-template-columns:repeat(2,1fr);gap:6px}
#grid figure{margin:0;position:relative}#grid img{width:100%;display:block;border-radius:4px}
#grid figcaption{position:absolute;left:8px;top:6px;background:#000a;padding:2px 6px;border-radius:3px;font-size:12px}
#bar{display:flex;gap:10px;align-items:center;margin:10px 0;position:sticky;top:0;background:#16161c;padding:6px 0;z-index:2}
#slider{flex:1}button{background:#333;color:#eee;border:1px solid #555;border-radius:4px;padding:5px 10px;cursor:pointer}
#t{min-width:170px;font-variant-numeric:tabular-nums}#note{width:100%;box-sizing:border-box;background:#222;color:#eee;border:1px solid #555;padding:6px;border-radius:4px}
#marks span{display:inline-block;width:6px;height:10px;margin-right:1px;background:#333;cursor:pointer}#marks span.c{background:#e8b03a}#marks span.on{outline:1px solid #fff}
#out{width:100%;height:90px;background:#111;color:#ccc;border:1px solid #444;margin-top:6px}
</style></head><body>
<div id="bar"><button id="prev">&#9664;</button><button id="play">Play</button><button id="next">&#9654;</button>
<input id="slider" type="range" min="0" max="$($n - 1)" value="0"><span id="t"></span>
<label><input type="checkbox" id="slow"> slow</label></div>
<div id="marks"></div>
<input id="note" placeholder="Comment on this frame (saved as you type)">
<div id="grid"></div>
<p><button id="copy">Copy comments</button> <span id="copied"></span></p><textarea id="out" readonly></textarea>
<p style="color:#888">Arrow keys step one frame (Shift = 5), Space plays. Views: m/f = male/female body, number = camera.
The idle starts at frame #$idleAt (before it: 2 s sitting).</p>
<script>
const N=$n, FPS=$Fps, IDLE=$idleAt, VIEWS=[$viewsJs], KEY="frames_$name", LABELS=$labelsJs;
function what(v,k){let w="";for(const [f,l] of (LABELS[v]||[]))if(f<=k)w=l;return w;}
let store=null;try{store=window.localStorage;}catch(e){}
const notes=JSON.parse((store&&store.getItem(KEY))||"{}");
const grid=document.getElementById("grid"), s=document.getElementById("slider"), note=document.getElementById("note");
const imgs=VIEWS.map(v=>{const f=document.createElement("figure");const i=document.createElement("img");const c=document.createElement("figcaption");
 c.textContent=(v[0]=="m"?"male":"female")+" - camera "+v.split("_")[1];f.append(i,c);grid.append(f);return [v,i];});
for(let k=0;k<N;k++){const m=document.createElement("span");m.title="#"+k;m.onclick=()=>go(k);document.getElementById("marks").append(m);}
// preload
for(let k=0;k<N;k++)for(const [v] of imgs){const p=new Image();p.src="$name/"+v+"/"+String(k).padStart(4,"0")+".jpg";}
function lab(k){const t=((k-IDLE)/FPS).toFixed(1);const w=what(VIEWS[0],k);return "#"+k+"  t="+(k<IDLE?"":"+")+t+"s"+(k<IDLE?" (before)":"")+(w?"  "+w:"");}
function go(k){k=Math.max(0,Math.min(N-1,k));s.value=k;for(const [v,i] of imgs){i.src="$name/"+v+"/"+String(k).padStart(4,"0")+".jpg";i.nextSibling.textContent=(v[0]=="m"?"male":"female")+" - camera "+v.split("_")[1]+(what(v,k)?" - "+what(v,k):"");}
 document.getElementById("t").textContent=lab(k);note.value=notes[k]||"";
 document.querySelectorAll("#marks span").forEach((m,j)=>{m.className=(notes[j]?"c":"")+(j==k?" on":"");});}
function cur(){return +s.value;}
s.oninput=()=>go(cur());document.getElementById("prev").onclick=()=>go(cur()-1);document.getElementById("next").onclick=()=>go(cur()+1);
note.oninput=()=>{if(note.value.trim())notes[cur()]=note.value;else delete notes[cur()];if(store)store.setItem(KEY,JSON.stringify(notes));go(cur());};
let timer=null;const play=document.getElementById("play");
play.onclick=()=>{if(timer){clearInterval(timer);timer=null;play.textContent="Play";return;}
 play.textContent="Pause";timer=setInterval(()=>{if(cur()>=N-1)go(0);else go(cur()+1);},1000/FPS*(document.getElementById("slow").checked?4:1));};
document.addEventListener("keydown",e=>{if(e.target==note)return;const st=e.shiftKey?5:1;
 if(e.key=="ArrowRight"){go(cur()+st);e.preventDefault();}if(e.key=="ArrowLeft"){go(cur()-st);e.preventDefault();}if(e.key==" "){play.click();e.preventDefault();}});
document.getElementById("copy").onclick=()=>{const t=Object.keys(notes).map(Number).sort((a,b)=>a-b).map(k=>lab(k)+": "+notes[k]).join("\n");
 document.getElementById("out").value=t;navigator.clipboard.writeText(t).then(()=>document.getElementById("copied").textContent="copied");};
go(0);
</script></body></html>
"@
$page = Join-Path $root "export\acting\$name.html"
[IO.File]::WriteAllText($page, $html, (New-Object Text.UTF8Encoding $false))
Write-Output $page

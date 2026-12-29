"""Page to pick the neon signs' fonts from tools/sign_fonts.gd's photos -> export/sign_fonts.html (Copy -> `sign fonts | ...`)."""
FONTS = [("now_plain", "Plain (in the game now)", 1), ("now_fancy", "Slanted (in the game now)", 1), ("Lobster", "Lobster: bold sign script", 0),
         ("Pacifico", "Pacifico: soft brush script", 0), ("Comfortaa", "Comfortaa: round, like bent tubes", 0),
         ("Unbounded", "Unbounded: wide, futuristic", 0), ("PressStart2P", "Press Start 2P: arcade pixels", 0),
         ("PoiretOne", "Poiret One: thin art deco", 0)]
html = """<!DOCTYPE html><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Sign fonts</title>
<style>body{background:#14121a;color:#eee;font:17px sans-serif;margin:12px;max-width:1100px}img{width:100%;border-radius:6px}
label{display:block;margin:22px 0 6px;font-size:20px}input{width:22px;height:22px;vertical-align:middle}
button{font-size:19px;padding:10px 24px;margin:20px 0}textarea{width:100%;height:60px}</style>
<h1>Sign fonts</h1><p>Tick every font you want on the city's signs, then Copy.</p>"""
for key, name, on in FONTS:
    html += f'<label><input type="checkbox" value="{key}"{" checked" if on else ""}> {name}</label><img src="font_trial/{key}.jpg">'
html += """<br><button onclick="go()">Copy</button><textarea id="o"></textarea><script>
function go(){const o=document.getElementById('o');o.value='sign fonts | '+[...document.querySelectorAll('input:checked')].map(x=>x.value).join(', ');
o.select();document.execCommand('copy');navigator.clipboard&&navigator.clipboard.writeText(o.value)}</script>"""
open("export/sign_fonts.html", "w", encoding="utf-8").write(html)

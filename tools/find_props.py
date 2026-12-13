"""Search Poly Pizza for prop candidates: python tools/find_props.py <per query> "<query>" ... > scan.jsonl (one JSON line per model: id, name, author, licence, glb). Then tools/fetch_props.py."""
import re, sys, time, json, urllib.request, urllib.parse
H={'User-Agent':'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'}
def get(u):
    for i in range(3):
        try:
            return urllib.request.urlopen(urllib.request.Request(u,headers=H),timeout=30).read().decode('utf-8','replace')
        except Exception as e:
            time.sleep(5)
    return ''
out=[]
qs=sys.argv[2:]; n=int(sys.argv[1])
for q in qs:
    s=get('https://poly.pizza/search/'+urllib.parse.quote(q)); time.sleep(1.5)
    ids=list(dict.fromkeys(re.findall(r'href="/m/([^"]+)"',s)))[:n]
    for i in ids:
        t=get('https://poly.pizza/m/'+i); time.sleep(1.5)
        title=(re.search(r'<title[^>]*>(.*?)</title>',t) or [None,''])[1]
        lic='CC0' if 'Public Domain' in t or 'CC0' in t else ('CC-BY' if 'Creative Commons Attribution' in t else '?')
        g=re.search(r'static\.poly\.pizza/([0-9a-f-]+)\.glb',t)
        m=re.match(r'(.*?) - Free 3D Model By (.*?) - Poly Pizza',title)
        rec={'q':q,'id':i,'name':m[1] if m else title,'author':m[2] if m else '','lic':lic,'glb':g[1] if g else ''}
        out.append(rec); print(json.dumps(rec),flush=True)

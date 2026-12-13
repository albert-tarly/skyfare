"""Downloads the chosen candidates (CATS) into export/prop_candidates/<cat>__<id>.glb + list.json: python tools/fetch_props.py export/prop_candidates (reads scan.jsonl/scan2.jsonl from find_props.py in the current folder). Then render_props.gd and make_prop_picker.py."""
import json, sys, urllib.request, os, time
recs={}
for f in ['scan.jsonl','scan2.jsonl']:
    for l in open(f): r=json.loads(l); recs[r['id']]=r
extra={ # from the first browser scan
 'cKZ9BZNK1JE':('Briefcase','Poly by Google','CC-BY','100ca500-49c7-4fd5-bd2e-28003c26ba5f'),
 '8j8-b-RqJ76':('Briefcase','jeremy','CC-BY','995b3b32-52fb-45a5-9304-48f83f0fbbad'),
 '9Gf_88C9rxF':('Briefcase','Jarlan Perez','CC-BY','9134ff0c-f6f8-4939-90d7-d28390d9e542'),
 '7Y-V-rdyvi6':('Briefcase','Poly by Google','CC-BY','1090b4df-14ac-4ef0-989b-01e25f624bf5'),
 '7DsKpns9FM':('Suit Case','smallbigsquare','CC0','185b3169-8d50-4419-80ca-eab21d769a25'),
 '8-L4ibtXS8d':('Coffee cup','Poly by Google','CC-BY','5cbc850c-b066-4676-b1d2-1f757e875698'),
}
for k,(n,a,l,g) in extra.items(): recs[k]={'id':k,'name':n,'author':a,'lic':l,'glb':g}
CATS={
 'briefcase':['cKZ9BZNK1JE','8j8-b-RqJ76','9Gf_88C9rxF','7Y-V-rdyvi6','7DsKpns9FM'],
 'coffee_cup':['fIuM_PW5prV','2zk0pGhndM4','8-L4ibtXS8d','5BsSeOfjZd8','aSF8ANEIsX'],
 'duffel':['rysPhwuIP4','Wq1JPPqHZS','VRfAODZ0Xk','axTuG36RXnN'],
 'toolbox':['20JcnkCnbAc','6tNIeYHCQ0-','bNqhcgTSc_E','3ImQcIK0Gp'],
 'walking_stick':['91iXx7Bqnrq'],
 'camera':['0nfSsetwy0Z','eAoNPV5bfmK','4A3SYVh_smq','dp6b5ILj6At','AYBr4bMYvS'],
 'backpack':['vF7TuXCPDH','2g9Jm7kvIU','uRRsiIZKHG','5UQVd1Agl11','cJFKpOZzl8s','ems9KHrB_4x'],
 'handbag':['2dTPEuZyLyJ','Wq1JPPqHZS','ehg2hPUQ1uc'],
 'sunglasses':['dCm3NXrMtSr','jfVp7cW8E5','0Wsi-ygmiIX','LYEp20yfFh','yYdsPoULg1','1TJPsi4VIT'],
 'selfie_stick':['afItoGCR6WR'],
 'phone':['k2kgBepoMU','1L9oJAw6nY2','3oGDGMrc6rm','7Rxn_Tha3xN'],
}
out=sys.argv[1]; os.makedirs(out,exist_ok=True); lst=[]
for cat,ids in CATS.items():
    for i in ids:
        r=recs[i]; fid=cat+'__'+i; p=os.path.join(out,fid+'.glb')
        if not os.path.exists(p):
            d=urllib.request.urlopen(urllib.request.Request('https://static.poly.pizza/%s.glb'%r['glb'],headers={'User-Agent':'Mozilla/5.0'}),timeout=60).read()
            open(p,'wb').write(d); time.sleep(0.5)
        lst.append({'file':fid,'cat':cat,'id':i,'name':r['name'].replace('&amp;','&').replace('&#x27;',"'"),'author':r['author'],'lic':r['lic'],'url':'https://poly.pizza/m/'+i,'bytes':os.path.getsize(p)})
json.dump(lst,open(os.path.join(out,'list.json'),'w'),indent=1)
print(len(lst), sum(x['bytes'] for x in lst)//1024,'KB')

import json,os,sys,re,base64,urllib.request
from concurrent.futures import ThreadPoolExecutor
from stitch_api import call,KEY
ROOT=os.path.expanduser('~/development/tts-app/docs/superpowers/designs/stitch')
spec=json.load(open(f'{ROOT}/screens.json'))
state_f=f'{ROOT}/projects.json'
state=json.load(open(state_f)) if os.path.exists(state_f) else {}
MD=("Native Apple platform UI, iOS 26 / macOS 26 Liquid Glass. Reproduce SwiftUI system components, not web components: "
    "large titles, inset grouped lists, glass tab bar and glass round buttons, bordered-prominent buttons in system blue #007AFF, "
    "SF Symbols. No avatars, logos, accounts or extra controls. Copy exactly what the prompt quotes.")
def text(r): return json.loads(r['result']['content'][0]['text'])
def ensure(g):
    if g['key'] in state: return state[g['key']]
    p=text(call('create_project',{'title':g['title']}))['name'].split('/')[1]
    ds=text(call('create_design_system',{'projectId':p,'designSystem':{'displayName':g['title'],'theme':{
        'colorMode':'LIGHT','headlineFont':'INTER','bodyFont':'INTER','labelFont':'INTER','roundness':'ROUND_TWELVE',
        'customColor':'#007AFF','colorVariant':'NEUTRAL','designMd':MD}}}))['name']
    state[g['key']]={'project':p,'designSystem':ds,'screens':{}}
    json.dump(state,open(state_f,'w'),indent=2); return state[g['key']]
def fetch(url):
    d=urllib.request.urlopen(urllib.request.Request(url,headers={'X-Goog-Api-Key':KEY}),timeout=120).read()
    try: return json.loads(d)['dataString']
    except Exception: return d
def run(job):
    g,s,info=job
    if s['id'] in info['screens']: return s['id'],'cached'
    sh=spec['shared']
    prompt='\n\n'.join(x for x in [sh[g['device']],sh['books'],g.get('intro',''),g.get('chrome',''),f"Screen {s['id']} — {s['name']}. {s['prompt']}"] if x)
    try:
        r=call('generate_screen_from_text',{'projectId':info['project'],'designSystem':info['designSystem'],
            'deviceType':'MOBILE' if g['device']=='ios' else 'DESKTOP','modelId':'GEMINI_3_8_FLASH','prompt':prompt},timeout=1500)
        sc=text(r)['outputComponents'][0]['design']['screens'][0]
    except Exception as e: return s['id'],f'FAIL {str(e)[:200]}'
    import time
    for _ in range(12):
        if 'htmlCode' in sc and 'screenshot' in sc: break
        time.sleep(20); sid=sc.get('id') or sc['name'].split('/')[-1]; sc=text(call('get_screen',{'name':f"projects/{info['project']}/screens/{sid}"})); sc['id']=sid
    d=f"{ROOT}/{g['key']}"; os.makedirs(d,exist_ok=True)
    slug=re.sub(r'[^a-z0-9]+','-',s['name'].lower().encode('ascii','ignore').decode()).strip('-')
    png=fetch(sc['screenshot']['downloadUrl']); open(f"{d}/{s['id']}-{slug}.png",'wb').write(base64.b64decode(png) if isinstance(png,str) else png)
    html=fetch(sc['htmlCode']['downloadUrl']); open(f"{d}/{s['id']}-{slug}.html",'w').write(html if isinstance(html,str) else html.decode())
    info['screens'][s['id']]={'screen':sc['id'],'file':f"{g['key']}/{s['id']}-{slug}.png"}
    json.dump(state,open(state_f,'w'),indent=2)
    return s['id'],'ok'
only=set(sys.argv[1:])
jobs=[]
for g in spec['groups']:
    info=ensure(g)
    jobs+=[(g,s,info) for s in g['screens'] if not only or s['id'] in only]
print(len(jobs),'screens',flush=True)
with ThreadPoolExecutor(6) as ex:
    for i,st in ex.map(run,jobs): print(i,st,flush=True)

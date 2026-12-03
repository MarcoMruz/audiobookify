import base64,io,json,re,sys
import stitch_api as st
from PIL import Image

def html_for(png_path, title):
    im=Image.open(png_path).convert('RGB'); w,h=im.size
    buf=io.BytesIO(); im.save(buf,'JPEG',quality=88)
    data=base64.b64encode(buf.getvalue()).decode()
    return f'''<!DOCTYPE html><html><head><meta charset="utf-8"><title>{title}</title>
<style>html,body{{margin:0;background:#fff}}img{{display:block;width:100%;height:auto}}</style></head>
<body><img alt="{title}" src="data:image/jpeg;base64,{data}"></body></html>'''

def find_screen(obj):
    s=json.dumps(obj)
    m=re.search(r'projects/\d+/screens/[0-9a-f]+', s)
    return m.group(0) if m else None

def put(project, png, title, device):
    r=st.call('generate_screen_from_text',{"projectId":project,"prompt":f"A plain white placeholder screen titled '{title}'. Nothing else.","deviceType":device,"modelId":"GEMINI_3_5_FLASH_LITE"})
    name=find_screen(r)
    if not name:
        raise SystemExit("no screen in "+json.dumps(r)[:800])
    png64=base64.b64encode(open(png,'rb').read()).decode()
    html64=base64.b64encode(html_for(png,title).encode()).decode()
    u=st.call('update_screen',{"name":name,"screenshotBase64":png64,"htmlCodeBase64":html64,"updateMask":["screenshot","html_code"]})
    if 'error' in u: raise SystemExit("update failed "+json.dumps(u)[:800])
    return name

if __name__=="__main__":
    print(put(sys.argv[1],sys.argv[2],sys.argv[3],sys.argv[4]))

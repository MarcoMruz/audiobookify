"""Upload the editable HTML designs next to the screenshots in the 'current' Stitch projects."""
import base64, importlib, json, os, sys
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'stitch'))
import st
from upload import find_screen

V4 = json.load(open(os.path.join(os.path.dirname(__file__), '..', 'stitch-v4.json')))
MODULES = {'ios-current': ['ios_screens_all', 'screens_book', 'screens_player', 'screens_lists'], 'mac-current': ['screens_mac']}
DEVICE = {'ios-current': 'MOBILE', 'mac-current': 'DESKTOP'}


def put(project, sid, title, html, png, device):
    r = st.call('generate_screen_from_text', {"projectId": project, "prompt": f"A plain white placeholder screen titled '{sid}e {title} (editable)'. Nothing else.",
                                              "deviceType": device, "modelId": "GEMINI_3_5_FLASH_LITE"})
    name = find_screen(r)
    if not name:
        raise RuntimeError('no screen: ' + json.dumps(r)[:300])
    u = st.call('update_screen', {"name": name, "screenshotBase64": base64.b64encode(open(png, 'rb').read()).decode(),
                                  "htmlCodeBase64": base64.b64encode(html.encode()).decode(), "updateMask": ["screenshot", "html_code"]})
    if 'error' in u:
        raise RuntimeError('update failed: ' + json.dumps(u)[:300])
    return name


def main(only=None):
    out = {}
    for key, modules in MODULES.items():
        project = V4[key]['project']
        screens = [s for m in modules for s in importlib.import_module(m).SCREENS]
        screens = [s for s in screens if not only or s[0] in only]

        def one(s):
            sid, title, html = s
            for _ in range(3):
                try:
                    return sid, put(project, sid, title.split(' ', 1)[-1] if title.startswith(sid) else title, html, f'out/{sid}.png', DEVICE[key])
                except Exception as e:
                    err = e
            return sid, f'FAILED {err}'
        with ThreadPoolExecutor(4) as ex:
            out.update(dict(ex.map(one, screens)))
        print(key, sum('FAILED' not in v for k, v in out.items()), flush=True)
    json.dump(out, open('editable-screens.json', 'w'), indent=1)


if __name__ == '__main__':
    main(sys.argv[1:])

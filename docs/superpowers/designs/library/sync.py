"""Push the built screens to Stitch, in place: each screen keeps its Stitch id, so a library change updates every screen.

    python build.py && python sync.py              upload screens whose HTML changed since the last sync
    python sync.py --all                           upload every built screen
    python sync.py C01 L01                         only these
    python sync.py --design-system                 also publish DESIGN.md (from tokens.py) as the Stitch design system

The API key is read from ~/.claude.json (the stitch MCP server entry); it never goes into the repo.
stitch-screens.json maps screen id -> Stitch screen and the hash of what was uploaded.
"""
import base64, hashlib, json, os, re, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build, tokens

STATE = os.path.join(HERE, 'stitch-screens.json')
DEVICE = {'ios': 'MOBILE', 'mac': 'DESKTOP'}
SCREEN_NAME_REGEX = re.compile(r'projects/\d+/screens/[0-9a-f]+')


def call(name, args):
    key = json.load(open(os.path.expanduser('~/.claude.json')))['mcpServers']['stitch']['headers']['X-Goog-Api-Key']
    body = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call', 'params': {'name': name, 'arguments': args}}).encode()
    req = urllib.request.Request('https://stitch.googleapis.com/mcp', data=body, headers={
        'X-Goog-Api-Key': key, 'Content-Type': 'application/json', 'Accept': 'application/json, text/event-stream'})
    result = json.load(urllib.request.urlopen(req, timeout=900))
    if 'error' in result or result.get('result', {}).get('isError'):
        raise RuntimeError(f'{name}: {json.dumps(result)[:300]}')
    return result


def project_for(sid, state):
    prefix = next((p for p in sorted(state['projects'], key=len, reverse=True) if sid.startswith(p)), None)
    if prefix is None:
        raise KeyError(f'{sid}: no Stitch project for this id prefix in stitch-screens.json')
    return state['projects'][prefix]


def create(project, sid, title, device):
    r = call('generate_screen_from_text', {'projectId': project, 'deviceType': device, 'modelId': 'GEMINI_3_5_FLASH_LITE',
                                           'prompt': f"A plain white placeholder screen titled '{sid}e {title} (editable)'. Nothing else."})
    return SCREEN_NAME_REGEX.search(json.dumps(r)).group(0)


def push(screen, state):
    """Upload exactly what build.py rendered: out/<id>.html with its out/<id>.png."""
    _, sid, title, _, _ = screen
    html = open(os.path.join(build.OUT, sid + '.html')).read()
    digest = hashlib.sha256(html.encode()).hexdigest()[:16]
    known = state['screens'].get(sid, {})
    if known.get('hash') == digest and '--all' not in sys.argv:
        return sid, known, 'unchanged'
    device = DEVICE['mac' if 'class="mac' in html else 'ios']
    name = known.get('screen') or create(project_for(sid, state), sid, title, device)
    png = open(os.path.join(build.OUT, sid + '.png'), 'rb').read()
    call('update_screen', {'name': name, 'screenshotBase64': base64.b64encode(png).decode(),
                           'htmlCodeBase64': base64.b64encode(html.encode()).decode(), 'updateMask': ['screenshot', 'html_code']})
    return sid, {'screen': name, 'hash': digest}, 'updated' if known else 'created'


def publish_design_system(project):
    md = base64.b64encode(tokens.design_md().encode()).decode()
    up = json.dumps(call('upload_design_md', {'projectId': project, 'designMdBase64': md}))
    instance = json.loads(json.loads(up)['result']['content'][0]['text'])
    print('design system:', json.dumps(call('create_design_system_from_design_md', {
        'projectId': project, 'selectedScreenInstance': {'id': instance['id'], 'sourceScreen': instance['sourceScreen']}}))[:200])


def main():
    state = json.load(open(STATE))
    only = {a for a in sys.argv[1:] if not a.startswith('--')}
    todo = [s for s in build.screens(only) if os.path.exists(os.path.join(build.OUT, s[1] + '.png'))]
    def one(screen):
        try:
            return push(screen, state)
        except Exception as e:
            return screen[1], None, f'FAILED {e}'

    failed = 0
    with ThreadPoolExecutor(4) as ex:
        for sid, entry, what in ex.map(one, todo):
            print(f'{sid:6} {what}')
            if entry:
                state['screens'][sid] = entry
                json.dump(state, open(STATE, 'w'), indent=1, sort_keys=True)  # keep new ids even if a later screen fails
            failed += entry is None
    if failed:
        sys.exit(f'{failed} screen(s) failed')
    if '--design-system' in sys.argv:
        publish_design_system(state['projects']['L'])


if __name__ == '__main__':
    main()

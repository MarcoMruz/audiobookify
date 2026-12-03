"""Build every screen from the library: write HTML, render PNG, compare with the real screenshot.

    python build.py            all screens
    python build.py C03 MN02   only these

Fails if a screen file styles anything itself (colours, fonts, radii, shadows belong in the library).
"""
import glob, importlib, os, re, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from core import ASSETS

CHROME = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
MODULES = ['screens.current_ios', 'screens.current_mac', 'screens.new_ios', 'screens.new_mac', 'screens.gallery']
OUT = os.path.join(HERE, 'out')
PAGE_SIZE_REGEX = re.compile(r'html,body\{width:(\d+)px;height:(\d+)px')
MAC_BODY_REGEX = re.compile(r'<body class="mac\b')
# Visual values a screen file must not set: colours and typography/shape properties.
STYLE_LEAK_REGEX = re.compile(r'#[0-9a-fA-F]{3,8}\b|rgba?\(|hsla?\(|gradient\(|font|line-height|letter-spacing|opacity|border(?:-[a-z]+)?\s*:|box-shadow|'
                              r'background|color\s*:|radius\s*=|<style|style=|--[a-z-]+\s*:')
# Component CSS takes colours, type and weights from tokens; only rgba() in shadows/glass stays literal.
CSS_LEAK_REGEX = re.compile(r'#[0-9a-fA-F]{3,8}\b|font-size:\s*[\d.]|font-weight:\s*\d')


def lint(module):
    """Screen files hold layout and content only."""
    path = os.path.join(HERE, *module.split('.')) + '.py'
    bad = [f'{os.path.basename(path)}:{n}: {line.strip()[:90]}' for n, line in enumerate(open(path), 1)
           if STYLE_LEAK_REGEX.search(line)]
    return bad


def size_of(html):
    """Page size and device scale: Mac screens at 2x, iPhone at 3x, like the captures."""
    w, h = map(int, PAGE_SIZE_REGEX.search(html).groups())
    return w, h, 2 if MAC_BODY_REGEX.search(html) else 3


def render(sid, html):
    hp, pp = os.path.join(OUT, sid + '.html'), os.path.join(OUT, sid + '.png')
    open(hp, 'w').write(html)
    w, h, scale = size_of(html)
    for attempt in range(3):  # headless Chrome aborts now and then under load
        with tempfile.TemporaryDirectory() as profile:  # parallel Chromes crash when they share a profile
            done = subprocess.run([CHROME, '--headless=new', '--hide-scrollbars', '--disable-gpu', f'--user-data-dir={profile}',
                                   f'--force-device-scale-factor={scale}', f'--window-size={w},{h}', f'--screenshot={pp}',
                                   'file://' + hp], capture_output=True)
        if done.returncode == 0:
            return pp
    raise RuntimeError(f'Chrome could not render {sid}: {done.stderr.decode()[-500:]}')


def difference(a_path, b_path):
    """Mean absolute difference (0–255) and share of pixels off by more than 32, at the real image's size."""
    a = Image.open(a_path).convert('RGB')
    b = Image.open(b_path).convert('RGB').resize(a.size)
    d = ImageChops.difference(a, b).convert('L')
    hist = d.histogram()
    total = a.size[0] * a.size[1]
    return sum(i * n for i, n in enumerate(hist)) / total, sum(hist[33:]) / total * 100


def side_by_side(real, made, out):
    a, b = Image.open(real).convert('RGB'), Image.open(made).convert('RGB')
    b = b.resize(a.size)
    s = Image.new('RGB', (a.width * 2 + 20, a.height), 'white')
    s.paste(a, (0, 0))
    s.paste(b, (a.width + 20, 0))
    s.thumbnail((1400, 1400))
    s.save(out, quality=85)


def screens(only=()):
    found = []
    for m in MODULES:
        if not os.path.exists(os.path.join(HERE, *m.split('.')) + '.py'):
            continue
        found += [(m, *s) for s in importlib.import_module(m).SCREENS if not only or s[0] in only]
    return found


def main(only):
    os.makedirs(OUT, exist_ok=True)
    problems = [p for m in MODULES if os.path.exists(os.path.join(HERE, *m.split('.')) + '.py') for p in lint(m)]
    problems += [f'{os.path.basename(f)}:{n}: {line.strip()[:90]}' for f in sorted(glob.glob(os.path.join(HERE, 'css', '*.css')))
                 for n, line in enumerate(open(f), 1) if CSS_LEAK_REGEX.search(line)]
    if problems:
        print('Screens must not style themselves; move these into the library:\n  ' + '\n  '.join(problems))
        sys.exit(1)
    todo = screens(only)
    with ThreadPoolExecutor(3) as ex:
        pngs = list(ex.map(lambda s: render(s[1], s[3]), todo))
    for (module, sid, title, html, real), png in zip(todo, pngs):
        row = f'{sid:6} {title[:34]:34}'
        if real and os.path.exists(os.path.join(ASSETS, real)):
            real_path = os.path.join(ASSETS, real)
            side_by_side(real_path, png, os.path.join(OUT, sid + '-cmp.jpg'))
            mean, share = difference(real_path, png)
            row += f'  vs real {mean:5.1f} / {share:4.1f}%'
        base = os.path.join(ASSETS, 'baseline', sid + '.png')
        if os.path.exists(base):
            mean, share = difference(base, png)
            row += f'  vs baseline {mean:5.1f} / {share:4.1f}%'
        print(row)


if __name__ == '__main__':
    main(set(sys.argv[1:]))

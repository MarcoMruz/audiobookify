"""Shared building blocks: assets, SF Symbols, book covers, positioning, text and the page shell."""
import base64, functools, glob, io, os, re
from PIL import Image
import tokens

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, '.assets')
SYMBOL_CLASS_REGEX = re.compile(r'\bsym-([\w-]+)')
TOKEN_NAME_REGEX = re.compile(r'^(ios|mac)-[a-z0-9-]+$')


@functools.cache
def _symbols():
    return {os.path.basename(p)[:-4]: p for p in glob.glob(os.path.join(ASSETS, 'sym', '*.png'))}


@functools.cache
def _symbol_png(key):
    return open(_symbols()[key], 'rb').read()


def symbol_key(name):
    """'chevron.right' -> the rendered file, which may carry a weight suffix ('chevron.right-semibold').
    When a symbol exists in several weights, name the weight ('chevron.down-semibold')."""
    syms = _symbols()
    if name in syms:
        return name
    weights = [k for k in syms if k.startswith(name + '-')]
    if len(weights) != 1:
        raise KeyError(f'SF Symbol {name!r}: ' + (f'name the weight, one of {sorted(weights)}' if weights
                                                   else 'not rendered; add it to symbols.txt and run symtool'))
    return weights[0]


def _css_id(key):
    return key.replace('.', '_')


def symbol_ink(name):
    """(png width, png height, ink box) of a symbol, for placing it by its drawn shape."""
    img = Image.open(io.BytesIO(_symbol_png(symbol_key(name))))
    return img.width, img.height, img.getchannel('A').getbbox()


def tone(name):
    if name is None:
        return ''
    if not TOKEN_NAME_REGEX.match(name) or name not in tokens.COLORS:
        raise ValueError(f'unknown colour token: {name}')
    return f' tone-{name}'


def sf(name, size, tone_name=None, cls='', style=''):
    """SF Symbol (real macOS glyph) as a recolourable mask. size = point height; colour = a token or inherited."""
    w, h, _ = symbol_ink(name)
    return (f'<span class="sf sym-{_css_id(symbol_key(name))}{tone(tone_name)}{" " + cls if cls else ""}" data-symbol="{name}" '
            f'style="width:{size * w / h:.1f}px;height:{size}px;{style}"></span>')


def icon_at(name, cx, cy, height, tone_name=None):
    """SF Symbol whose drawn shape (not its padding) is `height` tall and centred on (cx, cy)."""
    w, h, (l, t, r, b) = symbol_ink(name)
    size = height * h / (b - t)
    scale = size / h
    return sf(name, round(size, 2), tone_name, style=f'position:absolute;left:{cx - (l + r) / 2 * scale:.2f}px;'
                                                    f'top:{cy - (t + b) / 2 * scale:.2f}px')


def box(left=None, top=None, width=None, height=None, right=None, bottom=None):
    """Inline geometry only. Screens may position components; every visual value lives in the CSS."""
    parts = dict(left=left, top=top, width=width, height=height, right=right, bottom=bottom)
    return ''.join(f'{k}:{v}px;' for k, v in parts.items() if v is not None)


def at(x, y, inner, cls='', **geo):
    return f'<div class="abs{" " + cls if cls else ""}" style="{box(x, y, **geo)}">{inner}</div>'


def text(x, y, style, content, tone_name=None, align='left', width=None, cls=''):
    """A line of text. style = a TYPE token; y = top of the line box (iOS) or of the ascender (mac-*).
    align='center': x is the centre; align='right': x is the inset from the page's right edge."""
    if style not in tokens.TYPE:
        raise ValueError(f'unknown text style: {style}')
    classes = f'abs t-{style}{tone(tone_name)}{" asc" if style.startswith("mac-") else ""}{" " + cls if cls else ""}'
    if align == 'center':
        width = width or 600
        return f'<div class="{classes} center" style="{box(x - width / 2, y, width)}">{content}</div>'
    if align == 'right':
        return f'<div class="{classes} right" style="{box(top=y, right=x)}">{content}</div>'
    return f'<div class="{classes}" style="{box(x, y, width)}">{content}</div>'


# Books seen in the real library; tint = the placeholder CoverArt draws for coverless books,
# backdrop = the colours CoverBackdrop takes from the cover.
BOOKS = {
    'pokrok': dict(title='Pokrok bez povolenia', author='Unknown', tint='#b5a36e'),
    'ako': dict(title='Ako sa rozhodujeme', author='Jonah Lehrer', tint=None,
                backdrop='linear-gradient(#f7eee7,#fff)', edge='244,234,227'),
    'mastering': dict(title='Mastering API Architecture', author='James Gough, Daniel Bryant, and Matthew Auburn', tint='#5fb46c'),
    'audiobook': dict(title='Audiobook', author='Unknown', tint='#b9786c'),
    'audiobook2': dict(title='Audiobook', author='Unknown', tint='#b77a70'),
    'poznamky': dict(title='Poznámky z ciest', author='Marco Mruz', tint='#b4a46c'),
}


# Colours taken from covers: a shelf's CoverBackdrop and its glass back button; author avatars.
SHELVES = {'Other': dict(gradient='linear-gradient(160deg,#94584f 0%,#7d5540 45%,#61511c 100%)', back='rgba(240,200,186,.9)')}
AUTHORS = {
    'James Gough, Daniel Bryant, and Matthew Auburn': ('JA', '#5789b2', '#4a4a8b'),
    'Jonah Lehrer': ('JL', '#9cb250', '#54893b'),
    'Marco Mruz': ('MM', '#4a9fa8', '#2f5789'),
}


# Books of the reading prototype (ProtoBooks); tint = CoverArt's placeholder, measured from the screenshots.
BOOKS.update({
    'quiet': dict(title='Tiché návyky', author='Jana Kováčová', tint='#52a37d',
                  backdrop='linear-gradient(#7abf9e 0,#d7eae0 300px,#fff 437px)', edge='122,191,158'),
    'deep': dict(title='Hlboká práca', author='Cal Newport', tint='#844ea2'),
    'map': dict(title='Mapa a krajina', author='Marek Horváth', tint='#588ca6',
                backdrop='linear-gradient(#7eabc0 0,#f4f8fb 400px,#fff 437px)'),
    'sapiens': dict(title='Sapiens', author='Yuval Noah Harari', tint='#a24d9a'),
    'prince': dict(title='Malý princ', author='Antoine de Saint-Exupéry', tint='#8f4da2'),
    'atomic': dict(title='Atómové návyky', author='James Clear', tint='#a1604a'),
})
# Glass back buttons pick up the colour behind them.
SHELVES.update({
    'streak': dict(back='rgba(255,200,160,.9)'),
    'quiet': dict(back='rgba(200,245,222,.9)'),
    'habits': dict(back='rgba(170,230,190,.9)'),
    'map': dict(back='rgba(200,235,250,.9)'),
})


@functools.cache
def _cover_uri():
    return 'data:image/jpeg;base64,' + base64.b64encode(open(os.path.join(ASSETS, 'cover.jpg'), 'rb').read()).decode()


def cover(key, size, radius=None, shadow=True):
    """CoverArt: the real cover, or the tinted placeholder with the title in New York.
    Radius defaults to 5% of the size (css/base.css); components pass the radius their view uses."""
    book = BOOKS[key]
    cls = 'cover' + (' shadow' if shadow else '')
    geo = f'--size:{size}px;' + (f'--radius:{radius}px;' if radius is not None else '')
    if book['tint'] is None:
        return f'<img class="{cls}" data-component="CoverArt" alt="{book["title"]}" src="{_cover_uri()}" style="{geo}">'
    return f'<div class="{cls} cover-placeholder" data-component="CoverArt" style="{geo}--tint:{book["tint"]}">{book["title"]}</div>'


def stylesheet(platform):
    # base, the platform's core components, then its feature components (css/ios-reading.css, ...)
    files = ['base.css', f'{platform}.css'] + sorted(os.path.basename(p) for p in glob.glob(os.path.join(HERE, 'css', f'{platform}-*.css')))
    css = [tokens.css()] + [open(os.path.join(HERE, 'css', f)).read() for f in files]
    return '\n'.join(css)


def _symbol_css(body):
    keys = sorted(set(SYMBOL_CLASS_REGEX.findall(body)))
    by_id = {_css_id(k): k for k in _symbols()}
    return ''.join(f'.sym-{i}{{--mask:url(data:image/png;base64,{base64.b64encode(_symbol_png(by_id[i])).decode()})}}'
                   for i in keys if i in by_id)


def page(title, body, platform='ios', width=402, height=874, bg='bg'):
    """A self-contained HTML document: the library stylesheet, the symbols used, then the screen."""
    return (f'<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width={width}">'
            f'<title>{title}</title><style>{stylesheet(platform)}{_symbol_css(body)}'
            f'html,body{{width:{width}px;height:{height}px}}</style></head>'
            f'<body class="{platform} page-{bg}">{body}</body></html>')


GALLERY_LABEL = 24


def gallery_item(name, swiftui, height, markup, dx=0, dy=0, width=None):
    """One labelled cell of the component gallery; dx/dy shift a component placed in screen coordinates into view."""
    return (f'<div class="g-item" style="{box(width=width, height=height + GALLERY_LABEL)}">'
            f'<div class="g-label"><b>{name}</b> · {swiftui}</div>'
            f'<div class="g-stage" style="{box(-dx, GALLERY_LABEL - dy)}">{markup}</div></div>')


def gallery_page(title, items, platform, width):
    body = f'<div class="g-head">{title}</div>' + ''.join(gallery_item(*it[:4], *it[4:6]) for it in items)
    return page(title, body, platform, width, 60 + sum(it[2] + GALLERY_LABEL for it in items))

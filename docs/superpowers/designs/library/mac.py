"""macOS 26 components for the Audiobooks window. Looks come only from css/mac.css and tokens.py.

Coordinates are window points, measured from the screenshots (pixels / 2). Text y = top of the ascender.
"""
import base64, functools, os
from core import ASSETS, at, box, page, sf, text

W, H = 1158, 712


def comp(name, cls, inner, style=''):
    return f'<div class="{cls}" data-component="{name}"{f" style={chr(34)}{style}{chr(34)}" if style else ""}>{inner}</div>'


def T(x, y, style, content, tone=None, align='left'):
    """Text on the window: right-aligned text takes its right edge as x."""
    return text(W - x if align == 'right' else x, y, f'mac-{style}', content, tone and f'mac-{tone}', align)


def glyph(x, y, symbol, size, tone=None):
    return at(x, y, sf(symbol, size, tone and f'mac-{tone}'), cls='glyph')


# Sidebar content of the real library
FAVOURITES = [('book', 'Audiobook', 'Listened to · 1 hour 20 min'), ('folder', 'Audiobook', '3 chapters · 1 hour 24 min'),
              ('book', 'Poznámky z ciest', '1 minute')]
MY_BOOKS = [('Ako sa rozhodujeme', '8 chapters · 8 hours 52 min'), ('Mastering API Architecture', '188 chapters · 9 hours 5 min'),
            ('Pokrok bez povolenia', '17 chapters · under a minute')]
CHAPTERS = ['58 minutes', '59 minutes', '1 hour 19 min', '1 hour 23 min', '1 hour 14 min', '1 hour', '50 minutes', '1 hour 8 min']


def sidebar_row(top, kind, title, caption, expanded=False, selected=False):
    """LibrarySidebar row: disclosure, book/folder glyph, title and caption. top = title ascender."""
    out = f'<div class="row-selection soft" style="{box(8, top - 9, 352, 43)}"></div>' if selected else ''
    out += glyph(25, top + 10.3, 'chevron.down-semibold', 6.5, 'caption') if expanded else glyph(27.3, top + 7.6, 'chevron.right', 10, 'caption')
    if kind == 'book':
        out += glyph(43, top + 5.5, 'book.closed.fill', 15, 'caption')
        tx = 66
    else:
        out += glyph(43, top + 6.2, 'folder.fill', 13, 'caption')
        tx = 69.5
    return comp('SidebarRow', 'sidebar-row', out + T(tx, top, 'body', title) + T(tx, top + 17.5, 'caption', caption, 'caption'))


def sidebar_chapter_row(top, n, caption, selected=False):
    out = f'<div class="row-selection strong" style="{box(18, top - 8.5, 332, 41)}"></div>' if selected else ''
    out += f'<div class="abs t-mac-small right tone-mac-caption" style="{box(29, top + 5.6, 24.5)}">{n}</div>'
    out += T(64.5, top, 'body', f'{n}.', 'label') + T(64.5, top + 17, 'caption', caption, 'caption')
    return comp('SidebarChapterRow', f'chapter-row-mac{" selected" if selected else ""}', out)


def sidebar(expanded=True, book_selected=False, chapter_selected=None, scroller=True):
    s = glyph(30.2, 61, 'plus.circle.fill', 15, 'label') + T(55, 63, 'body-medium', 'Make an audiobook')
    s += T(23, 102, 'section', 'Favourites', 'section')
    s += ''.join(sidebar_row(125 + i * 42.75, *f) for i, f in enumerate(FAVOURITES))
    s += T(23, 263, 'section', 'My audiobooks', 'section')
    if expanded:
        s += sidebar_row(286, 'folder', *MY_BOOKS[0], expanded=True, selected=book_selected)
        s += ''.join(sidebar_chapter_row(328.5 + i * 41, i + 1, c, chapter_selected == i) for i, c in enumerate(CHAPTERS))
        s += sidebar_row(657, 'folder', *MY_BOOKS[1]) + sidebar_row(699, 'folder', *MY_BOOKS[2])
    else:
        s += ''.join(sidebar_row(286 + i * 43, 'folder', *b) for i, b in enumerate(MY_BOOKS))
    bar = comp('Scroller', 'scroller', '<div class="track"></div><div class="thumb"></div>') if scroller else ''
    return comp('Sidebar', 'sidebar', f'<div class="content">{s}</div><div class="fade"></div>{bar}')


def window_chrome(title='Audiobooks'):
    return (comp('TrafficLights', 'traffic-lights', '<div class="traffic-light close"></div><div class="traffic-light min"></div>'
                 '<div class="traffic-light zoom"></div>')
            + glyph(343, 17, 'sidebar.left', 17.5, 'toolbar-glyph') + '<div class="toolbar-hairline"></div>'
            + T(397.5, 19.5, 'window-title', title, 'toolbar-glyph'))


@functools.cache
def _app_icon():
    return 'data:image/png;base64,' + base64.b64encode(open(os.path.join(ASSETS, 'appicon.png'), 'rb').read()).decode()


def now_playing_bar(playing=False):
    s = '<div class="now-playing"></div>'
    glyphs = (glyph(476.5, 663.3, 'gobackward.15', 18) + glyph(513, 664, 'pause.fill' if playing else 'play.fill', 16)
              + glyph(546.5, 663.3, 'goforward.15', 18))
    s += f'<div class="now-playing-glyphs{" playing" if playing else ""}">{glyphs}</div>'
    s += glyph(1044, 665.5, 'speaker.wave.3.fill', 14.5, 'secondary')
    if playing:
        s += (T(775.3, 653.5, 'callout-bold', 'Ako sa rozhodujeme', 'now-playing-title', 'center')
              + T(775.3, 668.5, 'small', 'Jonah Lehrer · 1.', 'secondary', 'center')
              + T(578, 684.5, 'mini', '0:04', 'secondary') + '<div class="now-playing-track"></div><div class="now-playing-head"></div>'
              + T(1000.5, 684.5, 'mini', '-57:33', 'secondary', 'right')
              + glyph(985.5, 663.6, 'ellipsis', 4.6, 'secondary') + glyph(1017, 667.5, 'list.bullet', 9.5, 'secondary'))
    else:
        s += f'<img class="app-icon" alt="Audiobookify" src="{_app_icon()}" style="{box(792, 660.5, 23, 23)}">'
    return comp('NowPlayingBar', 'now-playing-bar', s)


def window(detail, playing=False, **side):
    return comp('Window', 'win', sidebar(**side) + window_chrome() + detail + now_playing_bar(playing))


def button(label, x, y, width, off=False, capsule=False):
    cls = 'mac-button' + (' off' if off else '') + (' capsule' if capsule else '')
    return comp('Button', cls, label, box(x, y, width))


def transport_button(symbol, x, y):
    return comp('TransportButton', 'mac-button transport', sf(symbol, 10), box(x, y, 43))


def prominent_button(label, x, y, width, icon=None, regular=False):
    """borderedProminent: large capsule, or regular size (the default action in a panel)."""
    cls = 'mac-prominent regular' if regular else 'mac-prominent'
    return comp('ProminentButton', cls, (sf(icon, 12) if icon else '') + f'<span>{label}</span>', box(x, y, width))


def popup(label, x, y, width):
    return comp('PopUpButton', 'mac-popup', f'{label}<span class="chev">{sf("chevron.up.chevron.down-medium", 11.5)}</span>', box(x, y, width))


def segmented(options, selected, x, y, width, seg_x, on_x, on_width):
    segs = ''.join(f'<div class="seg{" selected" if i == selected else ""}" style="{box(sx)}">{o}</div>'
                   for i, (o, sx) in enumerate(zip(options, seg_x)))
    return comp('SegmentedControl', 'mac-segmented', f'<div class="on" style="{box(on_x, width=on_width)}"></div>{segs}', box(x, y, width))


def link(symbol, symbol_size, x, y, label, text_x, glyph_dy=-0.5):
    return comp('LinkButton', 'mac-link', glyph(x, y + glyph_dy, symbol, symbol_size) + T(text_x, y, 'callout', label, 'link'))


def share_buttons(y, off=False):
    """Send to my phone / Add to Apple Books / Show me where it is."""
    return (button('Send to my phone', 544.5, y, 134, off) + button('Add to Apple Books', 690.5, y, 143.5, off)
            + button('Show me where it is', 846, y, 145))


def mark_links(y, star_x, star_text_x, mark_x, mark_text_x, mark_label):
    return (link('star', 13.5, star_x, y, 'Add to favourites', star_text_x, glyph_dy=-1)
            + link('checkmark.circle', 13, mark_x, y, mark_label, mark_text_x))


def progress_bar(x, y, width, value):
    return comp('ProgressBar', 'mac-progress', f'<div class="fill" style="{box(width=value)}"></div>', box(x, y, width))


def slider(x, y, width, value):
    return comp('Slider', 'mac-slider', f'<div class="track" style="{box(x, y, width)}"></div>'
                f'<div class="fill" style="{box(x, y, value)}"></div><div class="knob" style="{box(x + 1, y - 4)}"></div>')


def divider(x, y, width):
    return comp('Divider', 'mac-divider', '', box(x, y, width))


def checklist(rows, x, y, width):
    """Chapter checklist box (two visible rows)."""
    out = ''
    for i, (title, detail) in enumerate(rows):
        top = 6 + 30 * i
        out += (f'<div class="mac-checkbox" style="{box(10, top)}">{sf("checkmark-bold", 9.5)}</div>'
                f'<div class="title" style="{box(top=round(top - 0.4, 1))}">{title}</div>'
                f'<div class="detail" style="{box(top=round(top + 1.2, 1))}">{detail}</div>')
    return comp('ChecklistBox', 'mac-checklist', out + '<div class="sep"></div><div class="track"></div><div class="thumb"></div>',
                box(x, y, width))


def drop_zone(x, y, width, height):
    return comp('DropZone', 'drop-zone', f'<svg class="abs" style="left:0;top:0;overflow:visible" width="{W}" height="{H}">'
                f'<rect x="{x}" y="{y}" width="{width}" height="{height}"/></svg>')


def mac_page(title, body):
    return page(title, body, 'mac', W, H)


__all__ = [n for n in dir() if not n.startswith('_')] + ['at', 'sf']

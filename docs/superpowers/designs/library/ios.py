"""iOS 26 components. Each returns markup; looks come only from css/ios.css and tokens.py.

Arguments are content and position. A screen never passes a colour, font or radius.
"""
from core import AUTHORS, BOOKS, SHELVES, at, box, cover, icon_at, page, sf

# Book forms of the reading tracker; tiles show the symbol for every form but paper.
FORMS = {'Paper': 'book.closed', 'E-book': 'ipad', 'Audiobook': 'headphones'}
TABS = [('All', 'books.vertical.fill'), ('Not finished', 'clock.fill'), ('Listened to', 'checkmark.circle.fill'), ('Favourites', 'heart.fill')]
# With the reading tracker: Reading replaces Listened to (finished books become a shelf on All).
READING_TABS = [('All', 'books.vertical.fill'), ('Reading', 'book.fill'), ('Not finished', 'clock.fill'), ('Favourites', 'heart.fill')]


def comp(name, cls, inner, style='', tag='div'):
    return f'<{tag} class="{cls}" data-component="{name}"{f" style={chr(34)}{style}{chr(34)}" if style else ""}>{inner}</{tag}>'


def status_bar(light=False):
    return comp('StatusBar', 'status light' if light else 'status',
                f'<span class="time">09:41</span><span class="right">{sf("cellularbars", 14)}{sf("wifi", 14)}'
                f'<span class="battery">{sf("battery.100percent.bolt", 15)}</span></span>')


def large_title(title, y=119):
    return comp('LargeTitle', 'large-title', title, box(top=y))


def search_field(placeholder='Title or author'):
    return comp('SearchField', 'search', f'{sf("magnifyingglass", 19)}<span>{placeholder}</span>')


def search_dock(query=None):
    field = (f'<span class="query">{query}</span>{sf("xmark.circle.fill", 18, "ios-glyph-dimmed")}' if query
             else '<span class="placeholder">Title or author</span>')
    return comp('SearchDock', 'search-dock',
                f'<div class="fade"></div><div class="field">{sf("magnifyingglass", 19)}{field}</div>'
                f'<div class="close">{sf("xmark", 18)}</div><div class="keyboard"></div>')


def prominent_button(label, x, y, width, icon=None, form=False):
    inner = (sf(icon, 22) if icon else '') + f'<span>{label}</span>'
    return comp('ProminentButton', 'btn-prominent form' if form else 'btn-prominent', inner, box(x, y, width))


def plain_button(label, x, y, width):
    return comp('PlainButton', 'btn-plain', label, box(x, y, width))


def shelf_header(title, x=20, y=345):
    return comp('ShelfHeader', 'shelf-head', f'{title} {sf("chevron.right", 17)}', box(x, y))


def book_tile(key, form=None, progress=''):
    """BookTile: cover, title, author. With the reading tracker: the form symbol before the author and the progress."""
    b = BOOKS[key]
    icon = sf(FORMS[form], 15) if form and form != 'Paper' else ''
    author = f'<div class="a form">{icon}<span>{b["author"]}</span></div>' if form else f'<div class="a">{b["author"]}</div>'
    done = f'<div class="done">{progress}</div>' if progress else ''
    return comp('BookTile', 'book-tile', f'{cover(key, 140)}<div class="t">{b["title"]}</div>{author}{done}')


def shelf_row(items, x=20, y=392):
    """items: book keys, or (key, form, progress) tuples."""
    tiles = ''.join(book_tile(*i) if isinstance(i, tuple) else book_tile(i) for i in items)
    return comp('ShelfRow', 'shelf-row', tiles, box(x, y, right=-200))


def shelf_card(key, x, y, progress, finished=False):
    badge = '<div class="badge">LISTENED TO</div>' if finished else ''
    return comp('ShelfBookCard', 'shelf-card', f'{cover(key, 153, radius=10)}{badge}<div class="pct">{progress}</div>'
                f'<span class="more">{sf("ellipsis", 6.7, style="vertical-align:top")}</span>', box(x, y))


def shelf_banner(title, subtitle):
    """CoverBackdrop header; its colours come from the shelf's covers."""
    return comp('ShelfBanner', 'shelf-banner', f'<div class="h1">{title}</div><div class="sub">{subtitle}</div>',
                f'background:{SHELVES[title]["gradient"]}')


def backdrop(shelf):
    """The colour a glass button picks up: a shelf banner's, or the grouped page background ('grouped')."""
    if shelf == 'grouped':
        return '--backdrop:var(--ios-glass-back-grouped)'
    return f'--backdrop:{SHELVES[shelf]["back"]}' if shelf else ''


def back_button(shelf=None):
    """Glass back button; over a shelf banner the glass picks up the banner's colour."""
    return comp('BackButton', 'back', sf('chevron.left', 22.5), backdrop(shelf))


def book_backdrop(key):
    """CoverBackdrop behind a book page: the cover's own colours."""
    return comp('CoverBackdrop', 'book-backdrop', '', f'background:{BOOKS[key]["backdrop"]}')


def scroll_edge_top(key):
    return comp('ScrollEdge', 'edge-top', '', f'--edge:{BOOKS[key]["edge"]}')


def scroll_edge_bottom():
    return comp('ScrollEdge', 'edge-bottom', '')


def book_header(key, y, meta, link='Other', link_symbol='tag', digits=False):
    """Title, author, meta line and the genre (or reading-status) link under the cover; y = title top."""
    b = BOOKS[key]
    return comp('BookHeader', 'book-header',
                f'<div class="title" style="{box(top=y)}">{b["title"]}</div>'
                f'<div class="author" style="{box(top=y + 29.8)}">{b["author"]}</div>'
                f'<div class="meta{" digits" if digits else ""}" style="{box(top=y + 51.4)}">{meta}</div>'
                f'<div class="genre-link" style="{box(21, y + 75.2)}">{sf(link_symbol, 16.5)}<span>{link}</span></div>')


def action_circle(symbol, size, x, y):
    return comp('ActionCircle', 'action-circle', sf(symbol, size), box(x, y))


def play_circle(x, y, symbol='play.fill', size=21.2):
    """glassProminent circle: play on an audiobook, add on a paper book."""
    nudge = 'margin-left:1.3px' if symbol == 'play.fill' else ''
    return comp('PlayCircle', 'play-circle', sf(symbol, size, style=nudge), box(x, y))


def section_title(title, x, y, large=False):
    return comp('SectionTitle', 'section-title large' if large else 'section-title', title, box(x, y))


def chapter_list(durations, y, playing=None, prefix='Listened to · '):
    rows = ''.join(
        comp('ChapterRow', 'chapter-row', f'<span class="n">{i + 1}</span><span class="t">{i + 1}.</span>'
             f'<span class="d">{sf("speaker.wave.2.fill", 15.2) if playing == i else ""}<span>{prefix}{d}</span></span>')
        for i, d in enumerate(durations))
    return comp('ChapterList', 'chapter-list', rows, box(top=y))


def tab_bar(selected=0, tone='', tabs=TABS):
    """tone: '' (on light content), 'muted' (pushed screen), 'dimmed' (under a menu)."""
    items = ''.join(f'<div class="tab{" on" if i == selected else ""}">{sf(icon, 24)}<span>{label}</span></div>'
                    for i, (label, icon) in enumerate(tabs))
    return (comp('TabBar', f'tabbar {tone}'.strip(), items)
            + comp('SearchTab', 'tab-search', sf('magnifyingglass', 24)))


def mini_player(title='1.', subtitle='Ako sa rozhodujeme'):
    return comp('MiniPlayer', 'accessory', f'<div><div class="t">{title}</div><div class="s">{subtitle}</div></div>'
                f'<span class="control">{sf("pause.fill", 21.2)}</span>')


def group(inner, y, height=None, cls=''):
    return comp('InsetGroup', f'group {cls}'.strip(), inner, box(top=y, height=height))


def list_row(title, subtitle):
    return comp('ListRow', 'list-row', f'<div class="title">{title}</div><div class="sub">{subtitle}</div>'
                f'<span class="chev">{sf("chevron.right", 14.5)}</span>')


def empty_row(title, subtitle):
    return comp('EmptyRow', 'empty-row', f'<div class="title">{title}</div><div class="sub">{subtitle}</div>')


def form_row(title, value, kind='link'):
    """kind: 'link' (NavigationLink chevron) or 'menu' (Picker up-down chevron)."""
    glyph = sf('chevron.right', 14.5) if kind == 'link' else sf('chevron.up.chevron.down', 15)
    return comp('FormRow', 'form-row', f'<span class="title">{title}</span><span class="value">{value}'
                f'<span class="accessory-glyph kind-{kind}">{glyph}</span></span>')


def form_header(title, subtitle):
    return comp('FormHeader', 'form-header', f'<div class="title">{title}</div><div class="sub">{subtitle}</div>')


def form_footer(note, y):
    return comp('FormFooter', 'form-footer', note, box(top=y))


def voice_row(title, lines, chosen, height):
    subs = ''.join(f'<div class="s">{s}</div>' for s in lines)
    check = sf('checkmark', 18, style='margin-top:-.5px') if chosen else ''
    return comp('VoiceRow', 'voice-row', f'<div class="t">{title}</div>{subs}<div class="icons">{check}{sf("play.circle", 25)}</div>',
                box(height=height))


def alert(message, button, y, height):
    return comp('Alert', 'alert', f'<div class="msg">{message}</div><div class="ok">{button}</div>', box(top=y, height=height))


def skeleton(x, y, w, h, kind='line'):
    """kind: 'title', 'tile' or 'line' (radius per kind in css/ios.css)."""
    return comp('Skeleton', f'skeleton {kind}', '', box(x, y, w, h))


def hero_cover(key, x, y):
    """The large CoverArt at the top of a book page."""
    return at(x, y, cover(key, 250, radius=12))


def author_row(name, detail, y):
    initials, a, b = AUTHORS[name]
    return comp('AuthorRow', 'author-row', f'<div class="avatar" style="--from:{a};--to:{b}">{initials}</div>'
                f'<div><div class="t">{name}</div><div class="s">{detail}</div></div>', box(top=y))


def book_row(key, detail, y, detail_width=None):
    b = BOOKS[key]
    return comp('BookRow', 'book-row', f'<div class="frame">{cover(key, 72, radius=4)}</div>'
                f'<div><div class="t">{b["title"]}</div><div class="a">{b["author"]}</div>'
                f'<div class="d" style="{box(width=detail_width)}">{detail}</div></div>', box(top=y))


def player_button(x, y, symbol, height):
    return f'<div class="player-button" data-component="PlayerButton" style="{box(x, y)}"></div>' + icon_at(symbol, x + 17.5, y + 17.75, height, 'ios-white')


def player_sheet(key='ako', chapter='1.', elapsed='0:13', remaining='-29:46', thumb=25.5, menu=''):
    b = BOOKS[key]
    sheet = (
        '<div class="grabber"></div>'
        + '<div class="player-button" style="left:29.5px;top:12.5px"></div>' + icon_at('xmark', 46.8, 30.2, 13, 'ios-white')
        + ('' if menu else '<div class="player-button" style="left:337.5px;top:12.5px"></div>' + icon_at('list.bullet', 355, 30.3, 12, 'ios-white'))
        + f'<div class="player-cover">{cover(key, 300, radius=13, shadow=False)}</div>'
        + f'<div class="player-text book">{b["title"]}</div><div class="player-text chapter">{chapter}</div>'
        + f'<div class="player-text author">{b["author"]}</div>'
        + comp('Scrubber', 'scrubber', f'<div class="track"></div><div class="fill" style="{box(width=round(thumb - 14.5, 1))}"></div>'
               f'<div class="thumb" style="{box(thumb)}"></div><div class="time" style="left:25px">{elapsed}</div>'
               f'<div class="time" style="right:25px">{remaining}</div>')
        + icon_at('gobackward.15', 102.7, 670.3, 30.7, 'ios-white')
        + '<div class="player-play"></div>' + icon_at('pause.fill', 201, 670.2, 25.7, 'ios-label')
        + icon_at('goforward.15', 299.3, 670.3, 30.7, 'ios-white')
        + '<div class="player-speed">1×</div>'
        + '<div class="player-button" style="left:84.5px;top:730.5px"></div>' + icon_at('heart', 102.2, 748, 15.3, 'ios-white')
        + '<div class="player-button" style="left:142.8px;top:730.5px"></div>' + icon_at('square.and.arrow.up', 160.3, 748.7, 18.7, 'ios-white')
        + '<div class="player-button" style="left:337.5px;top:730.5px"></div>' + icon_at('ellipsis', 355, 748.2, 3, 'ios-white'))
    return '<div class="player-backdrop"></div>' + status_bar() + comp('PlayerSheet', 'player-sheet', sheet + menu)


def menu(items, x, y, width, height, kind=''):
    """Glass menu. items: ('row', centre y, symbol, glyph height, label, bold[, trailing symbol, height]) or ('sep', top)."""
    out = ''
    for it in items:
        if it[0] == 'sep':
            out += f'<div class="sep" style="{box(top=it[1])}"></div>'
            continue
        _, cy, symbol, h, label, bold, *trail = it
        out += icon_at(symbol, 35.85, cy, h, 'ios-label') + f'<div class="label{" bold" if bold else ""}" style="{box(top=round(cy - 12, 2))}">{label}</div>'
        if trail:
            out += icon_at(trail[0], 219.3, cy - 0.3, trail[1], 'ios-label')
    return comp('Menu', f'menu {kind}'.strip(), out, box(x, y, width, height))


def chapter_menu(count, x, y, width, height):
    items = ''.join(f'<div class="item" style="{box(top=9 + i * 42)}">{i + 1}.</div>' for i in range(count))
    return comp('Menu', 'menu chapters', icon_at('speaker.wave.2', 35.3, 30.8, 14.7, 'ios-label') + items, box(x, y, width, height))


def dim():
    return comp('MenuDim', 'dim', '')


def lifted_tile(key, x, y):
    b = BOOKS[key]
    return comp('LiftedTile', 'lifted', f'{cover(key, 158)}<div class="t">{b["title"]}</div><div class="a">{b["author"]}</div>', box(x, y))


def menu_ghost(y):
    return comp('MenuGhost', 'menu-ghost', '', box(top=y))


def ios_page(title, body, bg='bg', small=False):
    """bg: 'bg' (white), 'grouped' or 'scrim'. small = the 390x844 sheet captures."""
    return page(title, body, 'ios', *((390, 844) if small else (402, 874)), bg=bg)


__all__ = [n for n in dir() if not n.startswith('_')] + ['at', 'BOOKS']

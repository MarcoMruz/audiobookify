"""macOS components of the reading tracker (ReadingPrototype-Mac). Looks come only from css/mac-reading.css.

Coordinates are window points measured from the prototype screenshots. Text y = top of the ascender.
"""
from core import at, box, icon_at, page, text
from mac import T, button, comp, divider, mac_page, now_playing_bar, progress_bar, prominent_button, window_chrome

# Drawn height of each sidebar symbol, so every glyph is placed by its ink centre.
SYMBOL_HEIGHT = {'sun.max': 14, 'number': 12.5, 'chart.bar': 12, 'book.closed.fill': 14, 'ipad': 14.5,
                 'headphones': 13.5, 'folder.fill': 12}


def RT(x, y, style, content, align='left', width=None):
    """Text in a reading-tracker style that tokens.py lacks yet (css .rt-*). align='center': x is the centre."""
    if align == 'center':
        width = width or 600
        return f'<div class="abs rt-{style} center" style="{box(x - width / 2, y, width)}">{content}</div>'
    return f'<div class="abs rt-{style}" style="{box(x, y, width)}">{content}</div>'


# Sidebar (MacReadingPrototype.sidebar)

def streak_badge(count, y):
    """Label("12", systemImage: "flame.fill") at the trailing edge of the Today row. y = digit top."""
    return comp('StreakBadge', 'streak-badge', icon_at('flame.fill', 336, y + 3, 11) + T(360.5, y, 'caption', count, align='right'))


def sidebar_label_row(top, symbol, title, selected=False, trailing=''):
    """Label row of the Reading section. top = title ascender."""
    sel = f'<div class="row-selection strong" style="{box(17, top - 11, 350, 32)}"></div>' if selected else ''
    return comp('SidebarLabelRow', f'reading-row{" selected" if selected else ""}',
                sel + icon_at(symbol, 37.2, top + 5.3, SYMBOL_HEIGHT[symbol]) + T(54, top, 'body', title) + trailing)


def sidebar_book_row(top, symbol, title, caption, text_x=50, glyph_x=32, selected=None):
    """bookRow / audiobook row: glyph, title and caption. selected = 'active' (blue) or 'inactive' (grey)."""
    cls = {'active': 'strong', 'inactive': 'inactive'}.get(selected)
    sel = f'<div class="row-selection {cls}" style="{box(17, top - 9, 350, 43)}"></div>' if cls else ''
    return comp('SidebarBookRow', f'reading-row{" selected" if selected == "active" else ""}',
                sel + icon_at(symbol, glyph_x, top + 12.6, SYMBOL_HEIGHT[symbol])
                + T(text_x, top, 'body', title) + T(text_x, top + 17, 'caption', caption, 'caption'))


READING_NOW = [('book.closed.fill', 'Tiché návyky', 'Paper · page 142 of 310'), ('ipad', 'Hlboká práca', 'E-book · 30%'),
               ('headphones', 'Ako sa rozhodujeme', 'Audiobook · chapter 7 of 12')]
MY_AUDIOBOOKS = [('folder.fill', 'Ako sa rozhodujeme', '8 chapters · 8 hours 52 min'),
                 ('folder.fill', 'Mastering API Architecture', '188 chapters · 9 hours 5 min'),
                 ('book.closed.fill', 'Audiobook', '1 hour 20 min'), ('folder.fill', 'Audiobook', '3 chapters · 1 hour 24 min')]


def reading_sidebar(selected='Today', inactive=None):
    """selected / inactive = the title of the highlighted row (inactive: grey, the window's focus is elsewhere)."""
    def state(title):
        return 'active' if title == selected else 'inactive' if title == inactive else None

    s = icon_at('plus.circle.fill', 37.25, 68.25, 13.5) + T(54, 63, 'body-medium', 'Make an audiobook')
    s += T(22, 102, 'section', 'Reading', 'section')
    s += sidebar_label_row(127, 'sun.max', 'Today', selected == 'Today', streak_badge('12', 128.5))
    s += sidebar_label_row(159, 'number', 'Topics', selected == 'Topics')
    s += sidebar_label_row(191, 'chart.bar', 'Your year', selected == 'Your year')
    s += T(22, 230, 'section', 'Reading now', 'section')
    s += ''.join(sidebar_book_row(253 + i * 43, sym, t, c, selected=state(t)) for i, (sym, t, c) in enumerate(READING_NOW))
    s += T(22, 391, 'section', 'Finished', 'section')
    s += sidebar_book_row(414, 'headphones', 'Mapa a krajina', 'Audiobook · 12 passages', selected=state('Mapa a krajina'))
    s += T(22, 466, 'section', 'My audiobooks', 'section')
    s += ''.join(sidebar_book_row(489 + i * 43, sym, t, c, *((50.5, 32.75) if sym == 'folder.fill' else (47, 31)))
                 for i, (sym, t, c) in enumerate(MY_AUDIOBOOKS))
    return comp('Sidebar', 'sidebar', f'<div class="content">{s}</div><div class="fade"></div>')


def reading_window(detail, bar_offset=0, **side):
    """bar_offset: the now-playing bar sits lower when the detail content overflows."""
    bar = at(0, bar_offset, now_playing_bar()) if bar_offset else now_playing_bar()
    return comp('Window', 'win', reading_sidebar(**side) + window_chrome() + detail + bar)


# Detail views (MacToday, MacPaperBook, MacTook, MacTopic)

def hero_symbol(symbol, cx, cy, height, tint='secondary'):
    """The large light-weight symbol heading a page (flame for the streak, book for a paper book)."""
    return comp('HeroSymbol', f'hero-symbol {tint}', icon_at(symbol, cx, cy, height))


def week_streak(x, y, done, today):
    """Seven day circles (M T W T F S S); the first `done` are filled, `today` is ringed. (x, y) = first circle's corner."""
    days = ''
    for i, d in enumerate('MTWTFSS'):
        state = 'done' if i < done else 'today' if i == today else ''
        mark = icon_at('checkmark-bold', 14, 14, 8.5) if i < done else ''
        days += (f'<div class="day-circle {state}" style="{box(i * 42, 0)}">{mark}</div>'
                 + T(i * 42 + 14, 36.5, 'caption', d, 'secondary', 'center'))
    return comp('WeekStreak', 'week-streak', days, box(x, y))


def group_box(x, y, width, height, inner):
    """GroupBox: inner content is positioned relative to the box."""
    return comp('GroupBox', 'mac-groupbox', inner, box(x, y, width, height))


def green_progress(x, y, width, value):
    """ProgressView(...).tint(.green)"""
    return f'<div class="tint-green">{progress_bar(x, y, width, value)}</div>'


def passage(x, y, width, height, quote, source, text_y=11, source_y=31.5, cls='body'):
    """A saved passage: the quote in New York and where it came from."""
    return group_box(x, y, width, height,
                     RT(9, text_y, f'serif-{cls}', quote, width=width - 18) + T(9, source_y, 'caption', source, 'secondary'))


def body_link(symbol, cx, cy, height, x, y, label):
    """LinkButton at body size (.buttonStyle(.link) in a plain HStack); the symbol is placed by its ink centre."""
    return comp('LinkButton', 'mac-link', icon_at(symbol, cx, cy, height) + T(x, y, 'body', label, 'link'))


def menu_button(label, symbol, x, y, width):
    """Menu with a .button style: symbol, label and a chevron."""
    inner = icon_at(symbol, 18.75, 11.5, 14) + T(29, 7, 'body', label) + icon_at('chevron.down-bold', 99.75, 12.25, 4.5)
    return comp('Menu', 'reading-menu', inner, box(x, y, width))


def text_editor(x, y, width, height, content):
    """TextEditor in a rounded bordered field, with its scroll indicator."""
    inner = RT(13, 10, 'serif-body', content, width=width - 42) + '<div class="indicator"></div>'
    return comp('TextEditor', 'reading-editor', inner, box(x, y, width, height))


# Menu bar panel (MacMenuBarPanel)

PANEL_W, PANEL_H = 320, 252  # the screenshot: the 300pt panel with a 10pt margin


def PT(x, y, style, content, tone=None, align='left'):
    """Text on the menu bar panel (panel coordinates); right-aligned text takes its right edge as x."""
    return text(PANEL_W - 20 - x if align == 'right' else x, y, f'mac-{style}', content, tone and f'mac-{tone}', align)


def text_field(x, y, width, value='', focused=False):
    sel = f'<span class="selected-text">{value}</span>' if value else ''
    return comp('TextField', f'reading-field{" focused" if focused else ""}', sel, box(x, y, width))


def menu_bar_panel(inner):
    return comp('MenuBarPanel', 'menu-bar-panel', inner)


def menu_bar_page(title, body):
    return page(title, body, 'mac', PANEL_W, PANEL_H)

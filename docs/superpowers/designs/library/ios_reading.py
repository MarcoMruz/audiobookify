"""Reading tracker components (iOS). Looks come only from css/ios-reading.css; arguments are content and position.

data-component = the SwiftUI view in prototype/ReadingPrototype-iOS.swift.txt, or the system control it uses.
"""
import base64, functools, io, os
from PIL import Image
from core import ASSETS, BOOKS, SHELVES, box, cover, icon_at, sf
from ios import FORMS, backdrop, comp

DAYS = 'MTWTFSS'


def toolbar_button(content, x, y, width=44, height=44, dark=False, shelf=None):
    """Glass button (.glass): a symbol (circle) or a label (capsule); over a backdrop the glass takes its colour."""
    tint = backdrop(shelf)
    return comp('ToolbarButton', 'toolbar-btn dark' if dark else 'toolbar-btn', content, box(x, y, width, height) + tint)


def streak_button(days, x, y, width):
    return toolbar_button(f'{sf("flame.fill", 24, cls="flame")}<span class="num">{days}</span>', x, y, width)


def inline_title(title, y):
    return comp('NavigationTitle', 'inline-title', title, box(top=y))


def sheet(grouped=False, grabber=False):
    """Sheet (.presentationDetents([.large])) over the dimmed app; content is placed in page coordinates."""
    return comp('Sheet', 'sheet grouped' if grouped else 'sheet', '<div class="grabber"></div>' if grabber else '')


def card(inner, y, height=None, x=20, width=362):
    """Rounded secondary-background card used by the custom (non-List) pages."""
    return comp('RoundedCard', 'card', inner, box(x, y, width, height))


def current_book_row(key, form, progress, line):
    b = BOOKS[key]
    return comp('CurrentBookRow', 'current-row',
                f'{cover(key, 62, radius=3)}<div class="info"><div class="t">{b["title"]}</div>'
                f'<div class="form">{sf(FORMS[form], 17)}<span>{form}</span></div>'
                f'<div class="progress"><div style="width:{progress:.0%}"></div></div>'
                f'<div class="line">{line}</div></div>')


def week_strip(done, today):
    days = ''.join(f'<div class="day{" done" if i < done else ""}{" today" if i == today else ""}">'
                   f'<span class="dot">{sf("checkmark-bold", 13) if i < done else ""}</span><span>{d}</span></div>'
                   for i, d in enumerate(DAYS))
    return comp('WeekStrip', 'week-strip', days)


def value_row(title, value='', icon=None, chevron=False, sub=None, height=None,
              placeholder=False, entry=False, icon_size=20, inline=False):
    """LabeledContent / NavigationLink row: optional leading symbol, trailing value and chevron.
    inline = the symbol sits in an HStack beside the title instead of a Label's icon column."""
    lead = f'<span class="icon">{sf(icon, icon_size)}</span>' if icon else ''
    text = f'<div class="t">{title}</div>' + (f'<div class="s">{sub}</div>' if sub else '')
    chev = f'<span class="chev">{sf("chevron.right", 14)}</span>' if chevron else ''
    flags = {'has-icon': icon, 'placeholder': placeholder, 'entry': entry, 'inline': inline}
    cls = ' '.join(['value-row'] + [k for k, on in flags.items() if on])
    return comp('LabeledContent', cls, f'{lead}<div class="text">{text}</div><span class="v">{value}</span>{chev}',
                box(height=height))


def nav_link(title, symbol, y):
    """PaperBookView's NavigationLink to TookView: a primary label row with a chevron."""
    return comp('NavigationLink', 'nav-link', f'{sf(symbol, 22)}<span>{title}</span><span class="chev">{sf("chevron.right", 13)}</span>',
                box(top=y))


def prompt(content, y, kind='title'):
    """Centred sheet copy; kind: 'title' (title2 semibold) or 'note' (callout secondary). Wrap with <br>."""
    return comp('SheetPrompt', f'prompt {kind}', content, box(top=y))


def scroll_edge_dim():
    return comp('ScrollEdge', 'edge-dim', '')


def cover_row(keys, x, y, size):
    return comp('CoverRow', 'cover-row', ''.join(cover(k, size, radius=3) for k in keys), box(x, y))


def section_header(title, y):
    return comp('SectionHeader', 'section-header', title, box(top=y))


def segmented(labels, selected, y):
    segs = ''.join(f'<span class="seg{" on" if i == selected else ""}">{t}</span>' for i, t in enumerate(labels))
    return comp('SegmentedPicker', 'segmented', segs, box(top=y))


def banner(title, subtitle, kind, height, y, symbol=None):
    """Gradient header of StreakView and TopicPage; y = title top, the symbol sits above it."""
    icon = icon_at(symbol, 201, y - 33.4, 46.7) if symbol else ''
    return comp('BannerHeader', f'banner {kind}', f'{icon}<div class="h1" style="{box(top=y)}">{title}</div>'
                f'<div class="sub" style="{box(top=y + 48.3)}">{subtitle}</div>', box(height=height))


def month_calendar(title, y, height, weeks, read=(), spare=(), today=None):
    """weeks: rows of day numbers (None = empty cell); an empty list is the blank first row the prototype draws."""
    def cell(d):
        if d is None:
            return '<span class="d"></span>'
        state = ' spare' if d in spare else ' read' if d in read else ' today' if d == today else ' past' if today and d < today else ''
        return f'<span class="d{state}">{d}</span>'
    rows = ''.join(''.join(cell(d) for d in row) if row else '<span class="blank"></span>' for row in weeks)
    grid = ''.join(f'<span class="h">{d}</span>' for d in DAYS) + rows
    return card(comp('MonthCalendar', 'month',
                     f'<div class="head"><span class="title">{title}</span>{sf("chevron.left", 19, cls="prev")}{sf("chevron.right", 19, cls="next")}</div>'
                     f'<div class="grid">{grid}</div>'), y, height)


def count_title(title, count, x, y):
    return comp('CountTitle', 'count-title', f'{title}<span>{count}</span>', box(x, y))


def passage(text, source):
    return comp('PassageRow', 'passage', f'<div class="q">{text}</div><div class="src">{source}</div>')


def passage_field(text):
    """SavePassageView's serif TextField."""
    return comp('PassageField', 'passage field', f'<div class="q">{text}</div>')


def passage_list(passages, y, loose=False):
    """loose = TookView's spacing between the passage and its page."""
    return comp('PassageList', 'passage-list loose' if loose else 'passage-list', ''.join(passage(*p) for p in passages), box(top=y))


def chips(labels, x, y):
    """Topic buttons (.bordered capsules) and the add circle."""
    inner = ''.join(f'<span class="chip">{t}</span>' for t in labels) + f'<span class="chip add">{sf("plus", 17)}</span>'
    return comp('TopicChips', 'chips', inner, box(x, y))


def bordered_button(label, x, y, symbol=None):
    """.buttonStyle(.bordered).controlSize(.large)."""
    icon = sf(symbol, 22) if symbol else ''
    return comp('BorderedButton', 'btn-bordered large', f'{icon}<span>{label}</span>', box(x, y))


def book_summary_row(key, detail):
    """Cover, headline title and a secondary line (LogReadingSheet's book section)."""
    b = BOOKS[key]
    return comp('BookSummaryRow', 'summary-row', f'{cover(key, 44, radius=2)}<div><div class="t">{b["title"]}</div>'
                f'<div class="s">{detail}</div></div>')


def track_row(key, form):
    """AddBookSheet: a book already in Audiobookify with its Track button."""
    b = BOOKS[key]
    return comp('TrackRow', 'track-row', f'{cover(key, 44, radius=2)}<div class="text"><div class="t">{b["title"]}</div>'
                f'<div class="s">{sf(FORMS[form], 19)}<span>{form}</span></div></div><span class="btn-bordered">Track</span>')


def took_header(key, y):
    b = BOOKS[key]
    return comp('TookHeader', 'took-header', f'{cover(key, 64, radius=3)}<div><div class="t">{b["title"]}</div>'
                f'<div class="a">{b["author"]}</div></div>', box(top=y))


def text_card(title, content, y):
    """TookView.card: a headline over serif text on a rounded card."""
    return comp('TookCard', 'text-card', f'<div class="h">{title}</div><div class="body">{content}</div>', box(top=y))


def text_area(placeholder, y, height):
    return comp('TextField', 'text-area', placeholder, box(top=y, height=height))


def bar_chart(values, labels, x, y, width, height):
    peak = max(values)
    bars = ''.join(f'<div class="col"><div class="bar" style="{box(height=round(v / peak * (height - 28), 1))}"></div>'
                   f'<span>{t}</span></div>' for v, t in zip(values, labels))
    return comp('Chart', 'bar-chart', bars, box(x, y, width, height))


def capture_page(lines, x, y, width, page_no, selected=(), rotate=0):
    """The photographed page; selected = indexes of highlighted lines (first and last get handles)."""
    rows = ''.join(f'<div class="l{" sel" if i in selected else ""}{" first" if selected and i == selected[0] else ""}'
                   f'{" last" if selected and i == selected[-1] else ""}{"" if t else " blank"}">{t}</div>' for i, t in enumerate(lines))
    return comp('CapturePage', 'capture-page', f'<div class="no">{page_no}</div>{rows}',
                box(x, y, width) + (f'transform:rotate({rotate}deg)' if rotate else ''))


def scan_corners(x, y, width, height, rotate=0):
    return comp('ScanCorners', 'scan-corners', '<i></i><i></i><i></i><i></i>',
                box(x, y, width, height) + (f'transform:rotate({rotate}deg)' if rotate else ''))


def capture_label(text, x, y, width=None, title=False):
    """Dark glass capsule label (.glassEffect(.regular, in: .capsule)); title = the semibold one in the top bar."""
    return comp('GlassLabel', 'glass-label title' if title else 'glass-label', text, box(x, y, width))


def shutter(x, y):
    return comp('ShutterButton', 'shutter', '', box(x, y))


def selection_bar(label, action, y):
    return comp('SelectionBar', 'selection-bar', f'<span>{label}</span><span class="next">{action}</span>', box(top=y))


@functools.cache
def _data_uri(path, fmt):
    img = Image.open(os.path.join(ASSETS, path)).convert('RGB')
    buf = io.BytesIO()
    img.save(buf, fmt, quality=88)
    return f'data:image/{fmt.lower()};base64,' + base64.b64encode(buf.getvalue()).decode()


def home_screen():
    """The system home screen the reminder lands on: the simulator's wallpaper and icons, as captured."""
    return comp('HomeScreen', 'home-screen', f'<img alt="" src="{_data_uri("proto/proto-R05.png", "JPEG")}">')


def notification(title, body, when, y):
    return comp('NotificationBanner', 'notification',
                f'<img class="app" alt="" src="{_data_uri("appicon.png", "PNG")}"><div class="t">{title}</div><div class="b">{body}</div>'
                f'<span class="when">{when}</span>', box(top=y))

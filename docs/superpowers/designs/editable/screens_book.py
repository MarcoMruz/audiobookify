"""Editable HTML for the shelf and book-page iPhone screens (C02-C05)."""
import os
from kit import *
from render import render, pair

GREY = 'rgba(60,60,67,.6)'

SHELF_CSS = '''
.shelf-header{position:absolute;left:0;top:0;width:402px;height:259px;background:linear-gradient(160deg,#94584f 0%,#7d5540 45%,#61511c 100%)}
.shelf-header .h1{position:absolute;left:0;right:0;top:155px;text-align:center;color:#fff;font-size:34px;font-weight:700;line-height:41px;letter-spacing:.01em}
.shelf-header .sub{position:absolute;left:0;right:0;top:203.2px;text-align:center;color:rgba(255,255,255,.88);font-size:15px;line-height:20px;letter-spacing:0}
.back{position:absolute;z-index:50;left:16px;top:62px;width:44px;height:44px;border-radius:50%;display:flex;align-items:center;justify-content:center;
  box-shadow:0 2px 10px rgba(0,0,0,.10),inset 0 0 0 .5px rgba(255,255,255,.7)}
.back .sf{margin-left:-0.6px}
.bcard{position:absolute;width:174px;height:209px;border-radius:24px;background:#fff;box-shadow:0 2px 12px rgba(0,0,0,.05)}
.bcard .cover{position:absolute;left:10px;top:10px}
.bcard .pct{position:absolute;left:10px;top:174.3px;font-size:13px;font-weight:600;line-height:20px;color:#34c759;letter-spacing:0}
.bcard .more{position:absolute;right:23.6px;top:181.6px;line-height:0}
.badge{position:absolute;left:18px;top:18px;height:20px;padding:0 6px;border-radius:6px;background:#fff;font-size:11px;font-weight:600;
  line-height:20px;letter-spacing:.04em;color:#000}
.edge-bottom{position:absolute;left:0;right:0;bottom:0;height:120px;background:linear-gradient(rgba(242,242,247,0),rgba(242,242,247,.8))}
.grey-search .tab-search .sf{background:#6d6d72!important}
'''


def shelf_card(key, x, y, pct, listened=False):
    badge = '<div class="badge">LISTENED TO</div>' if listened else ''
    return (f'<div class="bcard" style="left:{x}px;top:{y}px">{cover(key, 153, radius=10, shadow=True)}{badge}'
            f'<div class="pct">{pct}</div><span class="more">{sf("ellipsis", 6.7, "#89898d", "vertical-align:top")}</span></div>')


def shelf():
    cards = [('pokrok', '0%', False), ('ako', '100%', True), ('mastering', '0%', False), ('audiobook', '0%', False),
             ('audiobook2', '0%', False), ('poznamky', '0%', False)]
    grid = ''.join(shelf_card(k, 20 if i % 2 == 0 else 209, 279 + 225 * (i // 2), p, l) for i, (k, p, l) in enumerate(cards))
    body = ('<div class="shelf-header"><div class="h1">Other</div><div class="sub">6 audiobooks · 20 hours 42 min</div></div>'
            + grid + status() +
            f'<div class="back" style="background:rgba(240,200,186,.9)">{sf("chevron.left", 22.5, "#1c1c1e")}</div>'
            '<div class="edge-bottom"></div><div class="grey-search">' + tabbar(0, grey=True) + '</div>')
    return page('C02 Shelf', body, bg='#f2f2f7', css_extra=SHELF_CSS)


BOOK_CSS = '''
.scroll{position:absolute;left:0;right:0;height:1200px}
.backdrop{position:absolute;left:0;right:0;top:0;height:437px;background:linear-gradient(#f7eee7,#fff)}
.book-cover{position:absolute;left:76px;top:124px}
.book-title{position:absolute;left:20px;top:391.1px;font-size:22px;font-weight:700;line-height:27px;letter-spacing:0}
.book-author{position:absolute;left:20px;top:420.9px;font-size:15px;line-height:20px;letter-spacing:0}
.book-meta{position:absolute;left:20px;top:442.5px;font-size:13px;line-height:18px;color:'''+GREY+''';letter-spacing:0}
.genre{position:absolute;left:21px;top:466.3px;display:flex;align-items:center;gap:7.4px;color:'''+BLUE+''';font-size:13.1px;font-weight:500;line-height:20px;letter-spacing:0}
.round{position:absolute;top:514px;width:36px;height:36px;border-radius:50%;background:#fdfdfd;display:flex;align-items:center;justify-content:center;
  box-shadow:0 3px 12px rgba(0,0,0,.07)}
.play{position:absolute;left:319px;top:503px;width:58px;height:58px}
.chap-head{position:absolute;left:20px;top:577.9px;font-size:17px;font-weight:600;line-height:22px;letter-spacing:-.01em}
.chapters{position:absolute;left:20px;right:20px;top:605.2px}
.chap{position:relative;height:44.6px;display:flex;align-items:center;font-size:17px;letter-spacing:-.01em}
.chap+.chap{border-top:.33px solid #c6c6c8}
.chap .n{width:20px;margin-right:14px;text-align:right;color:'''+GREY+'''}
.chap .d{margin-left:auto;color:'''+GREY+''';font-size:16px;letter-spacing:-.02em;display:flex;align-items:center;gap:13.8px}
.edge{position:absolute;left:0;right:0;top:0;height:120px;z-index:40;
  background:linear-gradient(rgba(244,234,227,.88) 0,rgba(244,234,227,.75) 75px,rgba(244,234,227,0) 120px)}
.accessory{bottom:91px;padding:0 28.9px 0 15.6px}
.accessory .s{font-size:13px;line-height:16px;letter-spacing:-.025em;margin-top:2px}
.accessory .sf{width:19.1px!important;height:21.2px!important}
'''

CHAPTERS = ['58 minutes', '59 minutes', '1 hour 19 min', '1 hour 23 min', '1 hour 14 min', '1 hour', '50 minutes', '1 hour 8 min']


def chapter(i, length, playing):
    speaker = sf('speaker.wave.2.fill', 15.2, BLUE) if playing else ''
    return (f'<div class="chap"><span class="n">{i}</span><span class="t">{i}.</span>'
            f'<span class="d">{speaker}<span>Listened to · {length}</span></span></div>')


def book(playing=False, scroll=0):
    actions = [('heart', 17.9, '#000'), ('checkmark.circle.fill', 19.5, '#000'), ('square.and.arrow.up', 22.4, '#000'),
               ('ellipsis', 6.6, '#000')]
    buttons = ''.join(f'<div class="round" style="left:{25 + 58 * i}px">{sf(n, s, c)}</div>' for i, (n, s, c) in enumerate(actions))
    rows = ''.join(chapter(i + 1, l, playing and i == 0) for i, l in enumerate(CHAPTERS))
    content = (f'<div class="backdrop"></div><div class="scroll" style="top:{-scroll}px">'
               f'<div class="book-cover">{cover("ako", 250, radius=12)}</div>'
               '<div class="book-title">Ako sa rozhodujeme</div><div class="book-author">Jonah Lehrer</div>'
               '<div class="book-meta">Listened to · 8 chapters · 8 hours 52 min</div>'
               f'<div class="genre">{sf("tag", 16.5, BLUE)}<span>Other</span></div>'
               f'{buttons}<div class="glass-prominent play">{sf("play.fill", 21.2, "#fff", "margin-left:1.3px")}</div>'
               f'<div class="chap-head">Chapters</div><div class="chapters">{rows}</div></div>')
    edge = '<div class="edge"></div>' if scroll else ''
    body = (content + edge + status() +
            f'<div class="back" style="background:rgba(255,251,246,.92)">{sf("chevron.left", 22.5, "#1c1c1e")}</div>'
            + (accessory() if playing else '') + f'<div class="{"" if playing else "grey-search"}">{tabbar(0, grey=not playing)}</div>')
    return body


def book_page(title, **kw):
    return page(title, book(**kw), css_extra=SHELF_CSS + BOOK_CSS)


SCREENS = [
    ('C02', 'Shelf', shelf()),
    ('C03', 'Book page', book_page('C03 Book page')),
    ('C04', 'Book page — playing', book_page('C04 Book page — playing', playing=True)),
    ('C05', 'Book page — chapters', book_page('C05 Book page — chapters', playing=True, scroll=251.3)),
]
REAL = {'C02': '02-shelf', 'C03': '03-book', 'C04': '04-book-playing', 'C05': '05-book-scrolled'}

if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    for sid, _, html in SCREENS:
        out = os.path.join(here, 'out', sid)
        open(out + '.html', 'w').write(html)
        render(out + '.html', out + '.png')
        pair(os.path.join(here, '..', 'shots', REAL[sid] + '.png'), out + '.png', out + '-cmp.jpg')

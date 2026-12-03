"""Editable HTML for list, search, make, setup and loading screens. SCREENS = [(id, title, html), ...]."""
import os, sys
from kit import *

GREY = '#7f7f7f'
CHEVRON = '#c4c4c7'

LIST_CSS = '''
.large-title{top:117px}
.search{background:#dedee5;color:#797987}
.list{letter-spacing:0;position:absolute;left:16px;right:16px;top:228px}
.list .row{height:70.33px;min-height:0;padding:0 16px;display:block}
.accessory{bottom:92px;padding:0 18px 0 16px}.accessory>span{margin-right:10.5px}.accessory .s{color:#717173;margin-top:1.5px}
.tab.on{background:none;position:relative}.tab.on:before{content:"";position:absolute;top:0;bottom:0;left:-10px;right:-10px;border-radius:27px;background:rgba(0,0,0,.07);z-index:-1}
.tab.on:last-child:before{right:-2px}
.list .row+.row:before{left:17px;right:16px;background:#e8e8e8;height:1px}
.list .title{font-size:17px;font-weight:600;line-height:22px;padding-top:14px}
.list .sub{font-size:15px;line-height:20px;color:'''+GREY+''';padding-top:0}
.list .chev{position:absolute;right:18px;top:29.7px;display:flex}
'''


def chevron(color=CHEVRON, size=14.5):
    return sf('chevron.right', size, color)


def list_screen(title, tab, rows):
    items = ''.join(f'<div class="row"><div class="title">{t}</div><div class="sub">{s}</div>'
                    f'<span class="chev">{chevron()}</span></div>' for t, s in rows)
    return page(title, status() + f'<div class="large-title">{title}</div>'
                f'<div class="search">{sf("magnifyingglass", 19, "#000")}<span>Title or author</span></div>'
                f'<div class="group list">{items}</div>' + accessory() + tabbar(tab),
                bg='#f2f2f7', css_extra=LIST_CSS)


def favourites():
    body = (status() + '<div class="large-title">Favourites</div>'
            f'<div class="search">{sf("magnifyingglass", 19, "#000")}<span>Title or author</span></div>'
            '<div class="group list"><div class="row" style="height:96.7px">'
            '<div class="title" style="font-weight:400">No favourites yet.</div>'
            '<div class="sub" style="font-size:17px;line-height:22px;padding:2px 0 0">Tap Add to favourites on an audiobook to keep it here.</div>'
            '</div></div>' + accessory() + tabbar(3))
    return page('Favourites', body, bg='#f2f2f7', css_extra=LIST_CSS)


SEARCH_CSS = '''
.sec{position:absolute;left:20px;font-size:20px;font-weight:700;line-height:28px;letter-spacing:0}
.hit{letter-spacing:0;position:absolute;left:20px;right:20px;display:flex;align-items:center;gap:16px}
.avatar{width:60px;height:60px;border-radius:50%;flex:none;color:#fff;font-size:20px;font-weight:600;display:flex;align-items:center;justify-content:center}
.hit .t{font-size:17px;font-weight:600;line-height:22px}
.hit .s{font-size:15px;line-height:20px;color:#8a8a8e;margin-top:.5px}
.book{letter-spacing:0;position:absolute;left:20px;right:20px;display:flex;align-items:flex-start;gap:16px}
.book .frame{width:92px;height:92px;border-radius:16px;background:#f2f2f7;flex:none;display:flex;align-items:center;justify-content:center}
.book .t{font-size:17px;font-weight:600;line-height:22px;margin-top:5px}
.book .a{font-size:15px;line-height:20px;color:#8a8a8e;margin-top:2px}
.book .d{font-size:13px;line-height:18px;color:#8a8a8e;margin-top:2px}
.dock{position:absolute;left:0;right:0;top:462px;height:69px;background:linear-gradient(rgba(255,255,255,0),rgba(247,247,247,.7) 30%,rgba(247,247,247,.6))}
.sfield{position:absolute;left:8px;width:331px;top:483px;height:48px;border-radius:24px;background:#fff;display:flex;align-items:center;gap:8px;
  padding:0 14px 0 15px;font-size:17px;box-shadow:0 1px 6px rgba(0,0,0,.05)}
.sfield .ph{color:#8a8a8e}
.sclose{position:absolute;left:347px;top:483px;width:48px;height:48px;border-radius:50%;background:#fff;display:flex;align-items:center;justify-content:center;
  box-shadow:0 1px 6px rgba(0,0,0,.05)}
.below{position:absolute;left:0;right:0;top:531px;bottom:0;background:#fff}
'''

AUTHORS = [
    ('JA', '#5789b2', '#4a4a8b', 'James Gough, Daniel Bryant, and Matthew Auburn', '1 audiobook · 9 hours 5 min'),
    ('JL', '#9cb250', '#54893b', 'Jonah Lehrer', '1 audiobook · 8 hours 52 min'),
    ('MM', '#4a9fa8', '#2f5789', 'Marco Mruz', '1 audiobook · 1 minute'),
]


def search_dock(query=None):
    text = (f'<span style="flex:1">{query}</span>{sf("xmark.circle.fill", 18, "#8a8a8e")}' if query
            else '<span class="ph">Title or author</span>')
    return ('<div class="dock"></div>'
            f'<div class="sfield">{sf("magnifyingglass", 19, "#000")}{text}</div>'
            f'<div class="sclose">{sf("xmark", 18, "#000")}</div><div class="below"></div>')


def book_hit(top, key, title, author, detail, detail_width=''):
    return (f'<div class="book" style="top:{top}px"><div class="frame">{cover(key, 72, radius=4)}</div>'
            f'<div><div class="t">{title}</div><div class="a">{author}</div>'
            f'<div class="d" style="{detail_width}">{detail}</div></div></div>')


def search_empty():
    tops = (125, 202, 279)
    hits = ''.join(f'<div class="hit" style="top:{top}px;height:66px"><div class="avatar" style="background:linear-gradient(160deg,{a},{b})">{i}</div>'
                   f'<div><div class="t">{n}</div><div class="s">{s}</div></div></div>'
                   for top, (i, a, b, n, s) in zip(tops, AUTHORS))
    body = (status() + '<div class="sec" style="top:83.7px">Authors</div>' + hits +
            '<div class="sec" style="top:369.7px">Audiobooks</div>' +
            book_hit(412, 'pokrok', 'Pokrok bez povolenia', 'Unknown', '17 chapters · under a minute') +
            book_hit(518, 'ako', 'Ako sa rozhodujeme', 'Jonah Lehrer', '') + search_dock())
    return page('Search', body, css_extra=SEARCH_CSS)


def search_results():
    body = (status() + '<div class="sec" style="top:83.7px">Audiobooks</div>' +
            book_hit(126, 'ako', 'Ako sa rozhodujeme', 'Jonah Lehrer', 'Listened to · 8 chapters · 8 hours 52 min', 'width:210px') +
            search_dock('ako'))
    return page('Search results', body, css_extra=SEARCH_CSS)


FORM_CSS = '''
html,body{width:390px;height:844px}
.form{position:absolute;left:16px;right:16px}
.form .row{height:52px;min-height:0;padding:0 17px}
.form .row+.row:before{left:17px;right:16px;background:#e8e8e8;height:1px}
.form .title{font-size:17px}
.form .value{color:#8a8a8e;gap:7px}
.foot{position:absolute;left:33px;right:30px;font-size:13px;line-height:16px;color:#85858a}
'''


def confirm():
    rows = [('What to read', 'All 2', 'chevron.right'), ('This book is in', 'English', 'chevron.up.chevron.down'),
            ('Voice', 'Quick', 'chevron.right'), ('Reading speed', 'Normal', 'chevron.up.chevron.down'),
            ('Save as', 'One file per chapter', 'chevron.up.chevron.down')]
    icon = {'chevron.right': lambda: sf('chevron.right', 14.5, CHEVRON),
            'chevron.up.chevron.down': lambda: sf('chevron.up.chevron.down', 15, '#8a8a8e')}
    items = ''.join(f'<div class="row"><span class="title">{t}</span><span class="value">{v}'
                    f'<span style="width:13px;display:flex;justify-content:center;{"margin-left:9px" if i == "chevron.right" else ""}">{icon[i]()}</span></span></div>'
                    for t, v, i in rows)
    body = ('<div class="group form" style="top:97px;height:80.7px;padding:14px 17px 0">'
            '<div style="font-size:22px;font-weight:700;line-height:28px">Ukážka novej verzie</div>'
            '<div style="font-size:17px;line-height:22px;color:#7f7f7f;margin-top:2px">Audiobookify</div></div>'
            f'<div class="group form" style="top:212.7px">{items}</div>'
            '<div class="foot" style="top:480px">One audio file for each chapter you chose. Works on any phone or music player.</div>'
            '<div class="group form" style="top:536px;height:132.3px">'
            '<div class="btn-prominent" style="position:absolute;left:16px;right:16px;top:15px;height:50.3px;background:#3b86f7;font-size:17px">Make the audiobook</div>'
            '<div style="position:absolute;left:99px;right:16px;top:79.3px;height:1px;background:#e8e8e8"></div>'
            '<div style="position:absolute;left:0;right:0;top:95.3px;text-align:center;font-size:17px;line-height:22px;color:#3b86f7">Choose a different book</div></div>')
    return page('Make — confirm', body, bg='#f2f2f7', width=390, height=844, css_extra=FORM_CSS)


VOICE_CSS = FORM_CSS + '''
.form .voice{display:block;padding:18px 17px 0;position:relative}
.voice .t{font-size:17px;font-weight:600;line-height:22px}
.voice .s{font-size:15px;line-height:20px;color:#7f7f7f;margin-top:2px;padding-right:45px;letter-spacing:0}
.voice .s+.s{margin-top:2px}
.voice .icons{position:absolute;right:17px;top:19.2px;display:flex;gap:9px;align-items:flex-start}
'''


def voices():
    data = [('Natural', ['Sounds like a person reading.', 'This book: less than a minute · ready around 8:28'], False, 121.3),
            ('Quick', ['Clear, a little machine-like.', 'This book: less than a minute · ready around 8:28'], True, 122.4),
            ('Expressive', ['The most lively reading, and the slowest.'], False, 81.3)]
    rows = ''.join(f'<div class="row voice" style="height:{h}px"><div class="t">{t}</div>'
                   + ''.join(f'<div class="s">{s}</div>' for s in subs) +
                   '<div class="icons">' + (sf('checkmark', 18, '#3b86f7', 'margin-top:-.5px') if on else '') +
                   sf('play.circle', 25, '#3b86f7') + '</div></div>'
                   for t, subs, on, h in data)
    body = ('<div class="large-title" style="top:118px">Choose a voice</div>'
            f'<div class="group form" style="top:168px">{rows}</div>'
            '<div class="foot" style="top:501px">Made on your Mac</div>')
    return page('Make — choose a voice', body, bg='#f2f2f7', width=390, height=844, css_extra=VOICE_CSS)


SETUP_CSS = '''
.alert{position:absolute;left:41.3px;width:318.7px;top:366px;height:169px;border-radius:40px;background:#eeefef;
  box-shadow:0 10px 40px rgba(0,0,0,.10),inset 0 0 0 1px rgba(255,255,255,.7)}
.alert .msg{position:absolute;left:29.7px;width:214px;letter-spacing:0;top:20px;font-size:17px;line-height:22px}
.alert .ok{position:absolute;left:15.7px;right:15.7px;top:106px;height:48px;border-radius:24px;background:#d4d4d4;
  display:flex;align-items:center;justify-content:center;font-size:17px;font-weight:500}
'''


def setup():
    body = (status() + '<div class="alert"><div class="msg">iCloud Drive is off, so your audiobooks are kept on this iPhone only.</div>'
            '<div class="ok">All right</div></div>')
    return page('Setup', body, bg='#cccccc', css_extra=SETUP_CSS)


LOAD_CSS = '''
html,body{width:390px;height:844px}
.sk{position:absolute;background:linear-gradient(90deg,#e4e4e6,#e7e7e8 60%,#e4e4e6);border-radius:4px}
'''


def loading():
    blocks = []
    for top in (62, 310):
        blocks.append((20, top, 130, 24, 5))
        for x in (20, 174, 328):
            blocks += [(x, top + 36, 140, 140, 8), (x, top + 184, 110, 13, 4), (x, top + 205, 70, 11, 4)]
    body = ''.join(f'<div class="sk" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;border-radius:{r}px"></div>'
                   for x, y, w, h, r in blocks)
    return page('Loading', body, width=390, height=844, css_extra=LOAD_CSS)


SCREENS = [
    ('C09', 'Not finished tab', list_screen('Not finished', 1, [
        ('Pokrok bez povolenia', '17 chapters · under a minute'),
        ('Mastering API Architecture', '188 chapters · 9 hours 5 min'),
        ('Audiobook', '1 hour 20 min'),
        ('Audiobook', '3 chapters · 1 hour 24 min'),
        ('Poznámky z ciest', '1 minute')])),
    ('C10', 'Listened to tab', list_screen('Listened to', 2, [
        ('Ako sa rozhodujeme', 'Listened to · 8 chapters · 8 hours 52 min')])),
    ('C11', 'Favourites tab', favourites()),
    ('C14', 'Search', search_empty()),
    ('C15', 'Search results', search_results()),
    ('C16', 'Make — confirm', confirm()),
    ('C17', 'Make — choose a voice', voices()),
    ('C18', 'Setup', setup()),
    ('C19', 'Loading', loading()),
]

REAL = {'C09': '08-tab-not-finished', 'C10': '08-tab-listened-to', 'C11': '08-tab-favourites', 'C14': '10-search-empty',
        'C15': '11-search-results', 'C16': '12-confirm', 'C17': '14-voices', 'C18': '00-setup', 'C19': '16-loading'}
SMALL = {'C16', 'C17', 'C19'}

if __name__ == '__main__':
    from render import render, pair
    want = set(sys.argv[1:])
    for sid, title, html in SCREENS:
        if want and sid not in want:
            continue
        h = f'out/{sid}.html'
        open(h, 'w').write(html)
        size = (390, 844) if sid in SMALL else (402, 874)
        render(h, f'out/{sid}.png', *size)
        pair(f'../shots/{REAL[sid]}.png', f'out/{sid}.png', f'out/{sid}-cmp.jpg')
        print(sid)

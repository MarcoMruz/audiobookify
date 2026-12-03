"""macOS Audiobooks window screens rebuilt as editable HTML, measured from ../macshots (pixels/2 = points)."""
import base64, os, sys
from kit import sf, page

HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 1158, 712
BLUE = '#167afb'
LINK = '#1268d6'
APP_ICON = 'data:image/png;base64,' + base64.b64encode(open(os.path.join(HERE, 'appicon.png'), 'rb').read()).decode()

MAC_CSS = '''
html,body{background:transparent}
body{letter-spacing:0;font-family:-apple-system,"SF Pro Text",system-ui,sans-serif}
.win{position:absolute;left:0;top:0;width:1158px;height:712px;border-radius:26px;background:#fff;overflow:hidden}
.abs{position:absolute;white-space:nowrap;line-height:1.2}
.light{position:absolute;top:19px;width:14px;height:14px;border-radius:50%;box-shadow:inset 0 0 0 .5px rgba(0,0,0,.12)}
.panel{position:absolute;left:8px;top:8px;width:368px;height:696px;border-radius:18px;background:#fafafa;overflow:hidden;
  box-shadow:0 0 24px rgba(0,0,0,.09),inset 0 0 0 .5px #fff}
.panel .fade{position:absolute;left:0;right:0;top:0;height:50px;background:linear-gradient(#fafafa,rgba(250,250,250,.85))}
.hair{position:absolute;left:376px;right:0;top:51px;height:1px;background:#e6e6e6}
.track{position:absolute;left:355px;top:47px;width:11px;height:636px;border-radius:6px;background:#eeeeed}
.thumb{position:absolute;left:355px;top:47px;width:11px;height:601px;border-radius:6px;background:#777}
.sel{position:absolute;border-radius:7px}
.bar{position:absolute;left:457.5px;top:646px;width:620px;height:54.5px;border-radius:28px;background:#ededed;
  box-shadow:0 0 0 .5px #dcdcdc,0 4px 16px rgba(0,0,0,.05)}
.pill{position:absolute;height:24px;border-radius:6px;background:#ececec;display:flex;align-items:center;justify-content:center;
  font-size:13.2px;color:#242424;white-space:nowrap}
.pill.off{background:#f5f5f5;color:#b6b6b6}
.list{position:absolute;left:409px;top:186.5px;width:717px;height:44px;border-radius:7px;background:#f4f4f4;overflow:hidden}
.check{position:absolute;width:15px;height:15px;border-radius:4px;background:#167afb;display:flex;align-items:center;justify-content:center}
.seg{position:absolute;height:24px;border-radius:6px;background:#ececec}
.seg .on{position:absolute;top:0;height:24px;border-radius:6px;background:#167afb}
.prominent{position:absolute;border-radius:999px;background:#167afb;color:#fff;display:flex;align-items:center;justify-content:center;
  gap:8px;font-size:13.2px;font-weight:500;white-space:nowrap}
'''


def T(x, top, size, text, weight=400, color='#000', align='left', width=None, extra=''):
    """Text whose ascender top sits at `top` (pt), measured from the screenshot."""
    t = top - 0.19 * size
    if align == 'center':
        return (f'<div class="abs" style="left:{x - 300}px;width:600px;top:{t:.2f}px;font-size:{size}px;font-weight:{weight};'
                f'color:{color};text-align:center;{extra}">{text}</div>')
    if align == 'right':
        return (f'<div class="abs" style="right:{W - x}px;top:{t:.2f}px;font-size:{size}px;font-weight:{weight};color:{color};'
                f'text-align:right;{extra}">{text}</div>')
    return f'<div class="abs" style="left:{x}px;top:{t:.2f}px;font-size:{size}px;font-weight:{weight};color:{color};{extra}">{text}</div>'


def at(x, y, inner):
    return f'<div class="abs" style="left:{x}px;top:{y}px;line-height:0">{inner}</div>'


GREY = '#6e6e6e'
CAP = '#6e6e6e'

# (kind, title, caption) as shown in the sidebar
FAVOURITES = [('book', 'Audiobook', 'Listened to · 1 hour 20 min'),
              ('folder', 'Audiobook', '3 chapters · 1 hour 24 min'),
              ('book', 'Poznámky z ciest', '1 minute')]
CHAPTERS = ['58 minutes', '59 minutes', '1 hour 19 min', '1 hour 23 min', '1 hour 14 min', '1 hour', '50 minutes', '1 hour 8 min']


def side_row(top, kind, title, caption, expanded=False, selected=None):
    """top = ascender top of the title."""
    out = ''
    if selected == 'soft':
        out += f'<div class="sel" style="left:8px;top:{top - 9}px;width:352px;height:43px;border-radius:0;background:#d7e5f9"></div>'
    if expanded:
        out += at(25, top + 10.3, sf('chevron.down', 6.5, GREY))
    else:
        out += at(27.3, top + 7.6, sf('chevron.right', 10, GREY))
    if kind == 'book':
        out += at(43, top + 5.5, sf('book.closed.fill', 15, GREY))
        tx = 66
    else:
        out += at(43, top + 6.2, sf('folder.fill', 13, GREY))
        tx = 69.5
    out += T(tx, top, 13.2, title) + T(tx, top + 17.5, 10.2, caption, color=CAP)
    return out


def chapter_row(top, n, caption, selected=False):
    out = ''
    fg, cap = ('#fff', '#fff') if selected else ('#000', CAP)
    if selected:
        out += f'<div class="sel" style="left:18px;top:{top - 8.5}px;width:332px;height:41px;background:#0d65dd"></div>'
    out += f'<div class="abs" style="left:29px;width:24.5px;text-align:right;top:{top + 8 - 2.4:.2f}px;font-size:11px;color:{cap}">{n}</div>'
    out += T(64.5, top, 13.2, f'{n}.', color=fg) + T(64.5, top + 17, 10.2, caption, color=cap)
    return out


def sidebar(expanded=True, book_sel=None, chapter_sel=None, scroller=True):
    """The inset sidebar panel. book_sel='soft' highlights the open book; chapter_sel=index of the blue chapter."""
    s = '<div class="panel">'
    # contents are positioned in window coordinates, so offset by the panel origin
    s += '<div style="position:absolute;left:-8px;top:-8px;width:1158px;height:712px">'
    s += at(30.2, 61, sf('plus.circle.fill', 15, '#000'))
    s += T(55, 63, 13.2, 'Make an audiobook', weight=500)
    s += T(23, 102, 11, 'Favourites', weight=600, color='#b4b4b4')
    for i, (k, t, c) in enumerate(FAVOURITES):
        s += side_row(125 + i * 42.75, k, t, c)
    s += T(23, 263, 11, 'My audiobooks', weight=600, color='#b4b4b4')
    if expanded:
        s += side_row(286, 'folder', 'Ako sa rozhodujeme', '8 chapters · 8 hours 52 min', expanded=True, selected=book_sel)
        for i, cap in enumerate(CHAPTERS):
            s += chapter_row(328.5 + i * 41, i + 1, cap, selected=(chapter_sel == i))
        s += side_row(657, 'folder', 'Mastering API Architecture', '188 chapters · 9 hours 5 min')
        s += side_row(699, 'folder', 'Pokrok bez povolenia', '17 chapters · under a minute')
    else:
        for i, (t, c) in enumerate([('Ako sa rozhodujeme', '8 chapters · 8 hours 52 min'),
                                    ('Mastering API Architecture', '188 chapters · 9 hours 5 min'),
                                    ('Pokrok bez povolenia', '17 chapters · under a minute')]):
            s += side_row(286 + i * 43, 'folder', t, c)
    s += '</div>'
    s += '<div class="fade"></div>'
    if scroller:
        s += '<div class="track"></div><div class="thumb"></div>'
    s += '</div>'
    return s


def chrome():
    lights = ''.join(f'<div class="light" style="left:{x}px;background:{c}"></div>'
                     for x, c in [(19, '#f46961'), (42, '#f6c930'), (65, '#58c361')])
    s = lights + at(343, 17, sf('sidebar.left', 17.5, '#4b4b4b'))
    s += '<div class="hair"></div>'
    s += T(397.5, 19.5, 15, 'Audiobooks', weight=700, color='#4b4b4b')
    return s


def bar(playing=False):
    dim = '#808080' if playing else '#b5b5b5'
    s = '<div class="bar"></div>'
    s += at(476.5, 663.3, sf('gobackward.15', 18, dim))
    s += at(513, 664, sf('pause.fill' if playing else 'play.fill', 16, dim))
    s += at(546.5, 663.3, sf('goforward.15', 18, dim))
    s += at(1044, 665.5, sf('speaker.wave.3.fill', 14.5, '#7f7f7f'))
    if playing:
        s += T(775.3, 653.5, 12.2, 'Ako sa rozhodujeme', weight=600, color='#464646', align='center')
        s += T(775.3, 668.5, 11.2, 'Jonah Lehrer · 1.', color='#808080', align='center')
        s += T(578, 684.5, 9.2, '0:04', color='#808080')
        s += '<div class="abs" style="left:604px;top:688px;width:370.5px;height:1.5px;background:#e4e4e4"></div>'
        s += f'<div class="abs" style="left:604px;top:686px;width:1px;height:5px;background:{BLUE}"></div>'
        s += T(1000.5, 684.5, 9.3, '-57:33', color='#808080', align='right')
        s += at(985.5, 663.6, sf('ellipsis', 4.6, '#808080'))
        s += at(1017, 667.5, sf('list.bullet', 9.5, '#808080'))
    else:
        s += f'<img class="abs" alt="Audiobookify" src="{APP_ICON}" style="left:792px;top:660.5px;width:23px;height:23px;border-radius:5.5px;box-shadow:0 1px 4px rgba(0,0,0,.12)">'
    return s


def window(detail, **side):
    return f'<div class="win">{sidebar(**side)}{chrome()}{detail}</div>'


def drop_zone():
    s = ('<svg class="abs" style="left:0;top:0;overflow:visible" width="1158" height="712">'
         '<rect x="406" y="81" width="723.5" height="528" rx="12" fill="none" stroke="#d3d3d3" stroke-width="2" stroke-dasharray="9.5 6.5" /></svg>')
    s += at(740, 256.5, sf('book.closed', 62, '#808080'))
    s += T(767.5, 344, 17, 'Drop a book here', weight=600, color='#262626', align='center')
    s += T(767.5, 372.5, 12.1, 'An ebook, a PDF, or a text file. It will be read aloud and saved so you can listen to it.',
           color='#808080', align='center')
    s += '<div class="pill" style="left:703px;top:407px;width:129px;height:28px;border-radius:14px;font-size:13.2px">Choose a book…</div>'
    return s + bar()


def mc01():
    return window(drop_zone())


def pill(left, top, width, text, off=False, height=23.5):
    return f'<div class="pill{" off" if off else ""}" style="left:{left}px;top:{top}px;width:{width}px;height:{height}px">{text}</div>'


def share_pills(top, off=False):
    """Send / Add to Apple Books / Show me where it is; `top` = pill top."""
    return (pill(544.5, top, 134, 'Send to my phone', off) + pill(690.5, top, 143.5, 'Add to Apple Books', off)
            + pill(846, top, 145, 'Show me where it is'))


def link_row(top, star_x, text_x, mark_x, mark_text_x, mark_text):
    return (at(star_x, top - 1, sf('star', 13.5, LINK)) + T(text_x, top, 12.1, 'Add to favourites', color=LINK)
            + at(mark_x, top - 0.5, sf('checkmark.circle', 13, LINK)) + T(mark_text_x, top, 12.1, mark_text, color=LINK))


def mc02():
    d = at(737.5, 190.5, sf('folder', 46, '#808080'))
    d += T(767.5, 262.5, 17, 'Ako sa rozhodujeme', weight=600, color='#272727', align='center')
    d += T(767.5, 290.5, 12.2, 'Jonah Lehrer', color='#808080', align='center')
    d += T(767.5, 312.5, 12.2, '8 chapters · 8 hours 52 min', color='#808080', align='center')
    d += T(648.5, 349.5, 13, 'Downloading', color='#272727')
    d += ('<div class="abs" style="left:647.5px;top:369px;width:240px;height:7px;border-radius:4px;background:#f0f0f0;box-shadow:inset 0 0 0 .5px rgba(0,0,0,.07)">'
          f'<div style="width:227px;height:7px;border-radius:4px;background:{BLUE}"></div></div>')
    d += share_pills(404.5, off=True)
    d += link_row(451.5, 634.5, 657.5, 772.5, 795, 'Mark as listened to')
    d += T(767.5, 490, 10.1, 'A folder with one file for each chapter.', color='#808080', align='center')
    return window(d + bar(), book_sel='soft')


def back_link():
    return at(433.5, 111, sf('chevron.left', 11, LINK)) + T(450, 110.5, 12.1, 'Whole audiobook', color=LINK)


def chapter_head(top):
    """Waveform icon, chapter title and captions; `top` = waveform top."""
    return (at(742.5, top - 2.5, sf('waveform', 50.5, '#808080'))
            + T(767.5, top + 74.8, 17, '1.', weight=600, color='#272727', align='center')
            + T(767.5, top + 103, 12.2, 'Chapter 1 of 8', color='#808080', align='center')
            + T(767.5, top + 125, 12.2, '58 minutes', color='#808080', align='center'))


def mc03():
    d = back_link() + chapter_head(213)
    d += (f'<div class="prominent" style="left:673.5px;top:372px;width:188px;height:28px">'
          f'{sf("play.fill", 12, "#fff")}<span>Play this chapter</span></div>')
    d += share_pills(422)
    d += link_row(469, 599, 622, 737.5, 759.5, 'Mark this chapter as listened to')
    d += T(767.5, 507.5, 10.1, 'From “Ako sa rozhodujeme”.', color='#808080', align='center')
    return window(d + bar(), chapter_sel=0)


def mc04():
    d = back_link() + chapter_head(188.5)
    d += f'<div class="pill" style="left:637.5px;top:349px;width:43px;height:25px;border-radius:12.5px;background:#efefef">{sf("backward.end.fill", 10, "#1a1a1a")}</div>'
    d += (f'<div class="prominent" style="left:698.5px;top:347.5px;width:138px;height:28px">'
          f'{sf("pause.fill", 12, "#fff")}<span>Pause</span></div>')
    d += f'<div class="pill" style="left:854.5px;top:349px;width:43px;height:25px;border-radius:12.5px;background:#efefef">{sf("forward.end.fill", 10, "#1a1a1a")}</div>'
    d += '<div class="abs" style="left:607.5px;top:390.5px;width:319px;height:6px;border-radius:3px;background:#e6e6e6"></div>'
    d += '<div class="abs" style="left:607.5px;top:390.5px;width:2px;height:6px;border-radius:3px 0 0 3px;background:#1471e7"></div>'
    d += ('<div class="abs" style="left:608.5px;top:386.5px;width:20px;height:14px;border-radius:7px;background:#fff;'
          'box-shadow:0 .5px 2px rgba(0,0,0,.25),0 0 0 .5px rgba(0,0,0,.06)"></div>')
    d += T(767.5, 414, 10.2, '0:04 of 57:37', color='#808080', align='center')
    d += share_pills(446.5)
    d += link_row(493.5, 599, 622, 737.5, 759.5, 'Mark this chapter as listened to')
    d += T(767.5, 532, 10.1, 'From “Ako sa rozhodujeme”.', color='#808080', align='center')
    return window(d + bar(playing=True), chapter_sel=0)


def chapter_list_row(top, title):
    return (f'<div class="check" style="left:10px;top:{top}px">{sf("checkmark-bold", 9.5, "#fff")}</div>'
            + f'<div class="abs" style="left:31px;top:{top - 0.4:.1f}px;font-size:13.3px;color:#1a1a1a">{title}</div>'
            + f'<div class="abs" style="right:28px;top:{top + 1.2:.1f}px;font-size:10.6px;color:#7a7a7a">13 minutes</div>')


def popup(left, top, width, text):
    return (f'<div class="pill" style="left:{left}px;top:{top}px;width:{width}px;height:22.5px;justify-content:flex-start;'
            f'padding-left:12px;font-size:13.2px">{text}<span style="position:absolute;right:9px;top:5.5px;line-height:0">'
            f'{sf("chevron.up.chevron.down-medium", 11.5, "#333")}</span></div>')


def mc05():
    d = T(409.5, 86.5, 17, "Alice's Adventures in Wonderland", weight=600, color='#272727')
    d += T(410, 113.5, 12.1, 'Lewis Carroll', color='#808080')
    d += '<div class="abs" style="left:409px;top:143.5px;width:717px;height:1px;background:#e3e3e3"></div>'
    d += T(409.5, 165.5, 13.2, 'What to read', weight=700, color='#272727')
    d += T(1085.5, 165.5, 13.2, 'All', color='#7fb0f0', align='right') + T(1125.5, 165.5, 13.2, 'None', color=LINK, align='right')
    d += ('<div class="list">' + chapter_list_row(6, 'CHAPTER I. Down the Rabbit-Hole')
          + '<div class="abs" style="left:0;top:28.5px;width:700px;height:1px;background:#dcdcdc"></div>'
          + chapter_list_row(36, 'CHAPTER II. The Pool of Tears')
          + '<div class="abs" style="left:703px;top:3px;width:11px;height:38px;border-radius:6px;background:#ebebeb"></div>'
          + '<div class="abs" style="left:703px;top:3px;width:11px;height:19px;border-radius:6px;background:#777"></div></div>')
    d += T(409.5, 241, 10.1, '12 chapters chosen · roughly 2 hours 45 min of listening', color='#808080')
    d += '<div class="abs" style="left:409px;top:269.5px;width:717px;height:1px;background:#e3e3e3"></div>'
    d += T(409.5, 296, 13, 'This book is in', color='#272727') + popup(504, 289.5, 91.5, 'English')
    d += T(409.5, 321, 10.1, "Change this if it doesn't sound right.", color='#808080')
    d += T(409.5, 355, 13, 'Reading speed', color='#272727')
    d += ('<div class="seg" style="left:507px;top:347.5px;width:195px">'
          '<div class="on" style="left:66px;width:64px"></div>'
          '<div class="abs" style="left:12px;top:4.6px;font-size:13.2px;color:#242424">Slower</div>'
          '<div class="abs" style="left:76.5px;top:4.6px;font-size:13.2px;color:#fff">Normal</div>'
          '<div class="abs" style="left:144.5px;top:4.6px;font-size:13.2px;color:#242424">Faster</div></div>')
    d += T(409.5, 390.5, 13, 'Voice', color='#272727') + T(451, 390.5, 13.2, 'Natural ›', color=LINK)
    d += T(409.5, 427, 13, 'Save as', color='#272727') + popup(464, 419.5, 168, 'One file per chapter')
    d += T(409.5, 452, 10.1, 'One audio file for each chapter you chose. Works on any phone or music player.', color='#808080')
    d += pill(409, 580, 170.5, 'Choose a different book', height=23.5)
    d += '<div class="prominent" style="left:975.5px;top:578px;width:150.5px;height:28px">Make the audiobook</div>'
    return window(d + bar(), expanded=False, scroller=False)


SCREENS = [
    ('MC01', 'Library and drop zone', page('MC01 Library and drop zone', mc01(), 'transparent', W, H, MAC_CSS)),
    ('MC02', 'Audiobook page', page('MC02 Audiobook page', mc02(), 'transparent', W, H, MAC_CSS)),
    ('MC03', 'Chapter page', page('MC03 Chapter page', mc03(), 'transparent', W, H, MAC_CSS)),
    ('MC04', 'Playing', page('MC04 Playing', mc04(), 'transparent', W, H, MAC_CSS)),
    ('MC05', 'Book ready to make', page('MC05 Book ready to make', mc05(), 'transparent', W, H, MAC_CSS)),
]

REAL = {'MC01': 'm01-drop.png', 'MC02': 'm02-book.png', 'MC03': 'm03-chapter.png', 'MC04': 'm04-playing.png', 'MC05': 'm05-book-ready.png'}

if __name__ == '__main__':
    from render import render, pair
    only = sys.argv[1:]
    os.makedirs(os.path.join(HERE, 'out'), exist_ok=True)
    for sid, title, html in SCREENS:
        if only and sid not in only:
            continue
        hp, pp = os.path.join(HERE, 'out', sid + '.html'), os.path.join(HERE, 'out', sid + '.png')
        open(hp, 'w').write(html)
        render(hp, pp, W, H, 2)
        pair(os.path.join(HERE, '..', 'macshots', REAL[sid]), pp, os.path.join(HERE, 'out', sid + '-cmp.jpg'))
        print(sid, 'ok')

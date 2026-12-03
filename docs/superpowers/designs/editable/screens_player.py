"""Editable HTML for the player sheet, the playing front page and the book context menus."""
import base64, io, os
from PIL import Image
from kit import *
from ios_screens import front
from render import render, pair

HERE = os.path.dirname(os.path.abspath(__file__))
SHOTS = os.path.join(HERE, '..', 'shots')


def glyph(name, cx, cy, h, color, key=None):
    """An SF Symbol placed so its drawn shape (not the PNG padding) is h points tall and centred on (cx, cy)."""
    key = key or (name if name in SYM else next(k for k in SYM if k.startswith(name + '-')))
    img = Image.open(io.BytesIO(base64.b64decode(SYM[key])))
    l, t, r, b = img.getchannel('A').getbbox()
    size = h * img.height / (b - t)
    scale = size / img.height
    left = cx - (l + r) / 2 * scale
    top = cy - (t + b) / 2 * scale
    return sf(name, round(size, 2), color, f'position:absolute;left:{left:.2f}px;top:{top:.2f}px')


PLAYER_CSS = '''
.backdrop{position:absolute;inset:0;background:linear-gradient(#c6bfba 0,#c6bfba 130px,#91918f 780px)}
.sheet{position:absolute;left:0;right:0;top:62px;bottom:0;border-radius:40px 40px 62px 62px;overflow:hidden;background:
  radial-gradient(ellipse 330px 120px at 200px 478px,rgba(138,121,105,.92),rgba(140,125,110,.7) 45%,rgba(150,140,130,0) 100%),
  linear-gradient(#a3a2a0 0,#a09d9b 100px,#9e9996 400px,#a19a92 560px,#a29e99 640px,#a3a29e 720px,#a3a3a1 812px)}
.grabber{position:absolute;left:183px;top:5px;width:36px;height:5px;border-radius:3px;background:rgba(60,60,60,.55)}
.pbtn{position:absolute;width:35px;height:35px;border-radius:50%;background:#616160}
.player-cover{position:absolute;left:51px;top:106px;box-shadow:0 6px 36px rgba(50,40,35,.16)}
.ptext{position:absolute;left:25px;color:rgba(255,255,255,.55);white-space:nowrap}
.track{position:absolute;left:24.5px;width:353.5px;top:572px;height:6px;border-radius:3px;background:rgba(255,255,255,.12)}
.fill{position:absolute;left:24.5px;top:572px;height:6px;border-radius:3px;background:#fff}
.thumb{position:absolute;top:563.5px;height:23.5px;border-radius:12px;background:#fff}
.ptime{position:absolute;top:595px;font-size:13px;line-height:16px;color:rgba(255,255,255,.55);font-variant-numeric:tabular-nums}
.play{position:absolute;left:163px;top:632px;width:76px;height:76px;border-radius:50%;background:#fff}
.speed{position:absolute;left:25px;top:733.5px;width:41.5px;height:28.5px;border-radius:14.25px;background:#616160;color:#fff;
  font-size:15px;font-weight:600;display:flex;align-items:center;justify-content:center}
'''


def player(elapsed='0:13', remaining='-29:46', thumb_left=25.5, menu=''):
    """Full-screen player sheet; sheet-relative coordinates are screen y minus 62."""
    sheet = (
        '<div class="grabber"></div>'
        '<div class="pbtn" style="left:29.5px;top:12.5px"></div>' + glyph('xmark', 46.8, 30.2, 13, '#fff')
        + ('' if menu else '<div class="pbtn" style="left:337.5px;top:12.5px"></div>' + glyph('list.bullet', 355, 30.3, 12, '#fff')) +
        f'<div class="player-cover">{cover("ako", 300, radius=13, shadow=False)}</div>'
        '<div class="ptext" style="top:465px;font-size:15px;line-height:18px">Ako sa rozhodujeme</div>'
        '<div class="ptext" style="top:487px;font-size:22px;line-height:26px;font-weight:700;color:#fff">1.</div>'
        '<div class="ptext" style="top:517px;font-size:17px;line-height:20px">Jonah Lehrer</div>'
        '<div class="track"></div>'
        f'<div class="fill" style="width:{thumb_left - 24.5 + 10:.1f}px"></div>'
        f'<div class="thumb" style="left:{thumb_left}px;width:38.5px"></div>'
        f'<div class="ptime" style="left:25px">{elapsed}</div>'
        f'<div class="ptime" style="right:25px">{remaining}</div>'
        + glyph('gobackward.15', 102.7, 670.3, 30.7, '#fff') +
        '<div class="play"></div>' + glyph('pause.fill', 201, 670.2, 25.7, '#000') +
        glyph('goforward.15', 299.3, 670.3, 30.7, '#fff') +
        '<div class="speed">1×</div>'
        '<div class="pbtn" style="left:84.5px;top:730.5px"></div>' + glyph('heart', 102.2, 748, 15.3, '#fff') +
        '<div class="pbtn" style="left:142.8px;top:730.5px"></div>' + glyph('square.and.arrow.up', 160.3, 748.7, 18.7, '#fff') +
        '<div class="pbtn" style="left:337.5px;top:730.5px"></div>' + glyph('ellipsis', 355, 748.2, 3, '#fff'))
    return '<div class="backdrop"></div>' + status() + f'<div class="sheet">{sheet}{menu}</div>'


def screen_player():
    t = 'C06 Player'
    return 'C06', t, page(t, player(), css_extra=PLAYER_CSS)


CHAPTER_CSS = '''
.chapters{position:absolute;left:123.5px;top:12.5px;width:249px;height:355px;border-radius:34px;padding:0;
  background:rgba(255,252,250,.72);backdrop-filter:blur(9px) saturate(1.8);-webkit-backdrop-filter:blur(9px) saturate(1.8);
  box-shadow:0 10px 40px rgba(0,0,0,.12),inset 0 0 0 .5px rgba(255,255,255,.7)}
.chapters .item{position:absolute;left:60px;height:42px;display:flex;align-items:center;font-size:17px;color:#000;padding:0}
'''


def chapters_menu():
    items = ''.join(f'<div class="item" style="top:{9 + i * 42}px">{i + 1}.</div>' for i in range(8))
    return f'<div class="menu chapters">{glyph("speaker.wave.2", 35.3, 30.8, 14.7, "#000")}{items}</div>'


def screen_player_chapters():
    t = 'C07 Player — chapters menu'
    return 'C07', t, page(t, player('1:15', '-28:44', 36, chapters_menu()), css_extra=PLAYER_CSS + CHAPTER_CSS)


ACCESSORY_CSS = '''
.accessory{bottom:90px;height:50px;padding:0 0 0 16px}
.accessory .t{margin-top:-1px}
.accessory .s{font-size:12.3px;margin-top:1.2px}
.accessory .sf{height:21.2px!important;width:19.1px!important;margin-right:28.6px}
'''


def screen_all_playing():
    t = 'C08 All — while playing'
    return 'C08', t, page(t, front(playing=True), css_extra=ACCESSORY_CSS)


MENU_CSS = ACCESSORY_CSS + '''
.dim{z-index:60;background:rgba(24,24,42,.212);backdrop-filter:none;-webkit-backdrop-filter:none}
.lifted,.ghost,.ctx{z-index:70}
.lifted{position:absolute;left:165px;top:379.3px;width:158px;background:#cecfd2}
.lifted .t{font-size:16.9px;font-weight:600;line-height:22.6px;margin-top:6.8px}
.lifted .a{font-size:14.7px;line-height:20.3px;color:rgba(60,60,67,.6);margin-top:2.3px;padding-left:3px}
.ctx{left:73px;width:250px;padding:0;border-radius:28px;backdrop-filter:none;-webkit-backdrop-filter:none;
  box-shadow:0 10px 36px rgba(0,0,0,.14),inset 0 0 0 .5px rgba(255,255,255,.9)}
.ctx .label{position:absolute;left:60px;font-size:17px;line-height:22px;color:#000;white-space:nowrap}
.ctx .sep{position:absolute;left:24px;width:202px;height:1px;background:rgba(120,160,195,.28)}
.ghost{position:absolute;left:81px;width:240px;top:300px;height:62px;border-radius:30px;background:#e2e3e6;
  box-shadow:0 8px 30px rgba(0,0,0,.10)}
'''


def lifted_card():
    return (f'<div class="lifted">{cover("ako", 158)}<div class="t">Ako sa<br>rozhodujeme</div>'
            '<div class="a">Jonah Lehrer</div></div>')


def book_menu():
    bg = ('linear-gradient(#a5ddff 0,#bee0ff 8px,#b6dfff 22px,#9bd7ff 33px,#9dd8ff 45px,#a5daff 49px,#b7dfff 53px,'
          '#d2e7fd 57px,#e1ecf8 61px,#e8eef5 69px,#eaedf2 85px,#ecedf0 104px)')
    return (lifted_card() +
            f'<div class="menu ctx" style="top:259.5px;height:104px;background:{bg}">'
            + glyph('heart', 35.85, 31.7, 15, '#000') + '<div class="label" style="top:19.5px">Add to favourites</div>'
            + glyph('tag', 35.85, 73.65, 18.3, '#000') + '<div class="label" style="top:61.4px">Genre</div>'
            + glyph('chevron.right', 219.7, 73, 10.3, '#000') + '</div>')


def genre_menu():
    bg = ('linear-gradient(#dcf5ff 0,#a3d9ff 5px,#a3d9ff 29px,#b2e1ff 33px,#c5ebff 37px,#d2f1ff 41px,#d9f3ff 49px,'
          '#d1eeff 65px,#d5f2ff 77px,#def4ff 85px,#e9f6ff 93px,#eef6fd 101px,#f0f6fb 117px,#edf5fc 123px)')
    return (lifted_card() + '<div class="ghost"></div>' +
            f'<div class="menu ctx" style="top:227px;height:123px;border-radius:36px;background:{bg}">'
            + glyph('tag', 35.8, 32.2, 19, '#000') + '<div class="label" style="top:20px;font-weight:600">Genre</div>'
            + glyph('chevron.down', 218.85, 32, 6, '#000') + '<div class="sep" style="top:62.5px"></div>'
            + glyph('plus', 35.85, 93.85, 13.7, '#000') + '<div class="label" style="top:82px">New genre…</div></div>')


def screen_book_menu():
    t = 'C12 Book context menu'
    return 'C12', t, page(t, front(playing=True, menu=book_menu()), css_extra=MENU_CSS)


def screen_genre_menu():
    t = 'C13 Genre menu'
    return 'C13', t, page(t, front(playing=True, menu=genre_menu()), css_extra=MENU_CSS)


SCREENS = [screen_player(), screen_player_chapters(), screen_all_playing(), screen_book_menu(), screen_genre_menu()]

REAL = {'C06': '06-player.png', 'C07': '06b-player-chapters.png', 'C08': '07-all-playing.png',
        'C12': '09-book-menu.png', 'C13': '09b-genre-menu.png'}

if __name__ == '__main__':
    import sys
    only = set(sys.argv[1:])
    for sid, title, html in SCREENS:
        if only and sid not in only:
            continue
        base = os.path.join(HERE, 'out', sid)
        open(base + '.html', 'w').write(html)
        render(base + '.html', base + '.png')
        pair(os.path.join(SHOTS, REAL[sid]), base + '.png', base + '-cmp.jpg')
        print('done', sid)

"""iOS 26 / macOS component kit for editable Stitch designs, measured from real screenshots."""
import base64, glob, os

HERE = os.path.dirname(os.path.abspath(__file__))
SYM = {os.path.basename(p)[:-4]: base64.b64encode(open(p, 'rb').read()).decode()
       for p in glob.glob(os.path.join(HERE, 'sym', '*.png'))}
COVER_FILE = glob.glob(os.path.expanduser(
    '~/Library/Developer/CoreSimulator/Devices/323FB553-755D-4F3F-92B1-1CD10786A025/data/Containers/Data/Application/*/Documents/Ako sa rozhodujeme/cover.jpg'))[0]
COVER = 'data:image/jpeg;base64,' + base64.b64encode(open(COVER_FILE, 'rb').read()).decode()

BLUE = '#0088ff'


def sf(name, size, color='currentColor', style=''):
    """An SF Symbol, rendered by macOS, drawn as a recolourable mask. size = point height."""
    key = name if name in SYM else next(k for k in SYM if k.startswith(name + '-'))
    from PIL import Image
    import io
    w, h = Image.open(io.BytesIO(base64.b64decode(SYM[key]))).size
    width = size * w / h
    return (f'<span class="sf" data-symbol="{name}" style="width:{width:.1f}px;height:{size}px;background:{color};'
            f'-webkit-mask-image:url(data:image/png;base64,{SYM[key]});mask-image:url(data:image/png;base64,{SYM[key]});{style}"></span>')


# Books seen in the real library; tint = the placeholder colour CoverArt draws for coverless books.
BOOKS = {
    'pokrok': ('Pokrok bez povolenia', 'Unknown', '#b5a36e'),
    'ako': ('Ako sa rozhodujeme', 'Jonah Lehrer', None),
    'mastering': ('Mastering API Architecture', 'James Gough, Daniel Bryant, and Matthew Auburn', '#5fb46c'),
    'audiobook': ('Audiobook', 'Unknown', '#b9786c'),
    'audiobook2': ('Audiobook', 'Unknown', '#b77a70'),
    'poznamky': ('Poznámky z ciest', 'Marco Mruz', '#b4a46c'),
}


def cover(key, size, radius=None, shadow=True):
    title, _, tint = BOOKS[key]
    r = radius if radius is not None else size * 0.05
    sh = f'box-shadow:0 {size*0.03:.1f}px {size*0.06*2:.1f}px rgba(0,0,0,.25);' if shadow else ''
    if tint is None:
        return f'<img class="cover" alt="{title}" src="{COVER}" style="width:{size}px;height:{size}px;border-radius:{r:.1f}px;{sh}">'
    return (f'<div class="cover tile" style="width:{size}px;height:{size}px;border-radius:{r:.1f}px;{sh}'
            f'background:linear-gradient(135deg,{tint}f2,{tint}99);font-size:{size*0.1:.1f}px;padding:{size*0.1:.1f}px">{title}</div>')


CSS = '''
*{box-sizing:border-box;margin:0;padding:0}
html,body{width:402px;height:874px;overflow:hidden}
body{font-family:-apple-system,"SF Pro Text","SF Pro",Inter,system-ui,sans-serif;color:#000;background:#fff;
  -webkit-font-smoothing:antialiased;position:relative;letter-spacing:-.01em}
.sf{display:inline-block;flex:none;-webkit-mask-size:contain;mask-size:contain;-webkit-mask-repeat:no-repeat;mask-repeat:no-repeat;
  -webkit-mask-position:center;mask-position:center;vertical-align:middle}
.secondary{color:rgba(60,60,67,.6)}
/* status bar */
.status{position:absolute;top:0;left:0;right:0;height:54px;z-index:50;display:flex;align-items:center;justify-content:space-between;padding:10px 34px 0 52px}
.status .time{font-size:17px;font-weight:600;letter-spacing:-.02em}
.status .right{display:flex;gap:6px;align-items:center}
.status.light{color:#fff}
/* large title + search */
.large-title{position:absolute;left:16px;top:119px;font-size:34px;font-weight:700;letter-spacing:.01em;line-height:41px}
.search{position:absolute;left:16px;right:16px;top:169px;height:44px;border-radius:22px;background:#ececec;display:flex;align-items:center;
  gap:7px;padding:0 13px;font-size:17px;color:rgba(60,60,67,.6)}
/* buttons */
.btn-prominent{background:'''+BLUE+''';color:#fff;border-radius:999px;display:flex;align-items:center;justify-content:center;gap:8px;
  font-size:20px;font-weight:600}
.glass-circle{width:44px;height:44px;border-radius:50%;background:rgba(255,255,255,.72);box-shadow:0 2px 10px rgba(0,0,0,.10),inset 0 0 0 .5px rgba(255,255,255,.8);
  display:flex;align-items:center;justify-content:center;backdrop-filter:blur(12px)}
.glass-prominent{width:58px;height:58px;border-radius:50%;background:'''+BLUE+''';display:flex;align-items:center;justify-content:center;
  box-shadow:0 4px 14px rgba(0,136,255,.35),inset 0 0 0 1px rgba(255,255,255,.35)}
/* shelves */
.shelf-head{display:flex;align-items:center;gap:6px;font-size:22px;font-weight:700;letter-spacing:-.01em}
.shelf-row{display:flex;gap:14px;overflow:hidden}
.card{width:140px;flex:none}
.card .t{font-size:15px;font-weight:600;line-height:20px;margin-top:6px;letter-spacing:0}
.card .a{font-size:13px;line-height:18px;color:rgba(60,60,67,.6);white-space:nowrap;overflow:hidden;margin-top:2px}
.cover{display:block;object-fit:cover;flex:none}
.tile{color:#fff;font-family:ui-serif,"New York",Georgia,serif;font-weight:700;display:flex;align-items:center;justify-content:center;
  text-align:center;line-height:1.15}
/* tab bar */
.tabbar{position:absolute;left:21px;bottom:22px;width:290px;height:62px;border-radius:31px;background:rgba(255,255,255,.82);
  box-shadow:0 6px 24px rgba(0,0,0,.12),inset 0 0 0 .5px rgba(0,0,0,.06);display:flex;align-items:center;padding:0 4px;backdrop-filter:blur(20px)}
.tab{flex:1;height:54px;border-radius:27px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;
  font-size:10px;font-weight:500;letter-spacing:0}
.tab.on{background:rgba(0,0,0,.07);color:'''+BLUE+'''}
.tab-search{position:absolute;right:22px;bottom:22px;width:62px;height:62px;border-radius:50%;background:rgba(255,255,255,.82);
  box-shadow:0 6px 24px rgba(0,0,0,.12),inset 0 0 0 .5px rgba(0,0,0,.06);display:flex;align-items:center;justify-content:center}
.accessory{position:absolute;left:21px;right:21px;bottom:94px;height:48px;border-radius:24px;background:rgba(255,255,255,.86);
  box-shadow:0 6px 24px rgba(0,0,0,.10),inset 0 0 0 .5px rgba(0,0,0,.05);display:flex;align-items:center;padding:0 18px;backdrop-filter:blur(20px)}
.accessory .t{font-size:15px;font-weight:600;line-height:18px}
.accessory .s{font-size:12px;color:rgba(60,60,67,.6);line-height:15px}
/* grouped lists */
.grouped{background:#f2f2f7}
.group{background:#fff;border-radius:26px;overflow:hidden}
.row{display:flex;align-items:center;min-height:52px;padding:10px 16px;position:relative}
.row+.row:before{content:"";position:absolute;top:0;left:16px;right:0;height:.5px;background:rgba(60,60,67,.29)}
.row .title{font-size:17px;line-height:22px}
.row .sub{font-size:15px;line-height:20px;color:rgba(60,60,67,.6)}
.row .value{margin-left:auto;font-size:17px;color:rgba(60,60,67,.6);display:flex;align-items:center;gap:6px}
.footer{font-size:13px;line-height:18px;color:rgba(60,60,67,.6);padding:7px 20px 0}
/* menus */
.menu{position:absolute;border-radius:26px;background:rgba(240,246,255,.78);backdrop-filter:blur(30px);box-shadow:0 12px 40px rgba(0,0,0,.18),inset 0 0 0 .5px rgba(255,255,255,.9);
  padding:6px 0;font-size:17px}
.menu .item{display:flex;align-items:center;gap:12px;height:44px;padding:0 20px}
.dim{position:absolute;inset:0;background:rgba(0,0,0,.18);backdrop-filter:blur(2px)}
'''


def status(light=False):
    c = '#fff' if light else '#000'
    return (f'<div class="status{" light" if light else ""}"><span class="time">09:41</span><span class="right">'
            f'{sf("cellularbars", 14, c)}{sf("wifi", 14, c)}{sf("battery.100percent.bolt", 15, "#34c759")}</span></div>')


TABS = [('All', 'books.vertical.fill'), ('Not finished', 'clock.fill'), ('Listened to', 'checkmark.circle.fill'), ('Favourites', 'heart.fill')]


def tabbar(selected=0, dimmed=False, grey=False):
    other = '#8e8e93' if dimmed else ('#6d6d72' if grey else '#000')
    items = ''.join(f'<div class="tab{" on" if i == selected else ""}">{sf(icon, 24, BLUE if i == selected else other)}'
                    f'<span>{label}</span></div>' for i, (label, icon) in enumerate(TABS))
    return f'<div class="tabbar">{items}</div><div class="tab-search">{sf("magnifyingglass", 24, other)}</div>'


def accessory(title='1.', sub='Ako sa rozhodujeme'):
    return (f'<div class="accessory"><div><div class="t">{title}</div><div class="s">{sub}</div></div>'
            f'<span style="margin-left:auto">{sf("pause.fill", 20, BLUE)}</span></div>')


def page(title, body, bg='#fff', width=402, height=874, css_extra=''):
    return (f'<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width={width}">'
            f'<title>{title}</title><style>{CSS}{css_extra}html,body{{width:{width}px;height:{height}px}}body{{background:{bg}}}</style></head>'
            f'<body>{body}</body></html>')

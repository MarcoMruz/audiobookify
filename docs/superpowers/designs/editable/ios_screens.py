"""Editable HTML for the current iPhone screens. Each function returns (title, html)."""
from kit import *


def front(playing=False, menu=None, grey=True):
    shelf = ''.join(f'<div class="card">{cover(k, 140)}<div class="t">{BOOKS[k][0]}</div><div class="a">{BOOKS[k][1]}</div></div>'
                    for k in ('pokrok', 'ako', 'mastering'))
    body = (status() +
            '<div class="large-title">Audiobooks</div>'
            f'<div class="search">{sf("magnifyingglass", 19, "#1c1c1e")}<span>Title or author</span></div>'
            f'<div class="btn-prominent" style="position:absolute;left:20px;right:20px;top:240px;height:74px">'
            f'{sf("plus.circle.fill", 22, "#fff")}<span>Make an audiobook</span></div>'
            f'<div class="shelf-head" style="position:absolute;left:20px;top:345px">Other {sf("chevron.right", 17, "rgba(60,60,67,.6)")}</div>'
            f'<div class="shelf-row" style="position:absolute;left:20px;top:392px;right:-200px">{shelf}</div>')
    if playing:
        body += accessory()
    if menu:
        body += '<div class="dim"></div>' + menu
    body += tabbar(0, dimmed=bool(menu), grey=grey)
    return body


def screen_all():
    return 'C01 All — front page', page('C01 All — front page', front())

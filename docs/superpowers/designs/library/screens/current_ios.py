"""The current iPhone app (C01–C19), composed from the component library. Layout and content only."""
from ios import *

SHELF = ('pokrok', 'ako', 'mastering')
CHAPTERS = ['58 minutes', '59 minutes', '1 hour 19 min', '1 hour 23 min', '1 hour 14 min', '1 hour', '50 minutes', '1 hour 8 min']


def front(playing=False, overlay=''):
    body = (status_bar() + large_title('Audiobooks') + search_field()
            + prominent_button('Make an audiobook', 20, 240, 362, icon='plus.circle.fill')
            + shelf_header('Other') + shelf_row(SHELF))
    if playing:
        body += mini_player()
    if overlay:
        body += dim() + overlay
    return body + tab_bar(0, 'dimmed' if overlay else 'muted')


def shelf():
    cards = [('pokrok', '0%', False), ('ako', '100%', True), ('mastering', '0%', False), ('audiobook', '0%', False),
             ('audiobook2', '0%', False), ('poznamky', '0%', False)]
    grid = ''.join(shelf_card(k, 20 if i % 2 == 0 else 209, 279 + 225 * (i // 2), p, f) for i, (k, p, f) in enumerate(cards))
    return (shelf_banner('Other', '6 audiobooks · 20 hours 42 min')
            + grid + status_bar() + back_button('Other') + scroll_edge_bottom() + tab_bar(0, 'muted'))


def book(playing=False, scroll=0):
    actions = [('heart', 17.9), ('checkmark.circle.fill', 19.5), ('square.and.arrow.up', 22.4), ('ellipsis', 6.6)]
    content = (hero_cover('ako', 76, 124)
               + book_header('ako', 391.1, 'Listened to · 8 chapters · 8 hours 52 min')
               + ''.join(action_circle(n, s, 25 + 58 * i, 514) for i, (n, s) in enumerate(actions))
               + play_circle(319, 503) + section_title('Chapters', 20, 577.9)
               + chapter_list(CHAPTERS, 605.2, playing=0 if playing else None))
    body = (book_backdrop('ako')
            + at(0, -scroll, content, right=0, height=1200)
            + (scroll_edge_top('ako') if scroll else '')
            + status_bar() + back_button())
    return body + (mini_player() + tab_bar(0) if playing else tab_bar(0, 'muted'))


def book_menu():
    return (lifted_tile('ako', 165, 379.3)
            + menu([('row', 31.7, 'heart', 15, 'Add to favourites', False),
                    ('row', 73.65, 'tag', 18.3, 'Genre', False, 'chevron.right', 10.3)], 73, 259.5, 250, 104, 'tint-book'))


def genre_menu():
    return (lifted_tile('ako', 165, 379.3) + menu_ghost(300)
            + menu([('row', 32.2, 'tag', 19, 'Genre', True, 'chevron.down-semibold', 6), ('sep', 62.5),
                    ('row', 93.85, 'plus', 13.7, 'New genre…', False)], 73, 227, 250, 123, 'tint-genre'))


def list_screen(title, tab, rows):
    return (status_bar() + large_title(title) + search_field()
            + group(''.join(list_row(t, s) for t, s in rows), 228) + mini_player() + tab_bar(tab))


def favourites():
    return (status_bar() + large_title('Favourites') + search_field()
            + group(empty_row('No favourites yet.', 'Tap Add to favourites on an audiobook to keep it here.'), 228)
            + mini_player() + tab_bar(3))


AUTHOR_ROWS = [('James Gough, Daniel Bryant, and Matthew Auburn', '1 audiobook · 9 hours 5 min'),
           ('Jonah Lehrer', '1 audiobook · 8 hours 52 min'), ('Marco Mruz', '1 audiobook · 1 minute')]


def search_empty():
    return (status_bar() + section_title('Authors', 20, 83.7, large=True)
            + ''.join(author_row(n, d, y) for y, (n, d) in zip((125, 202, 279), AUTHOR_ROWS))
            + section_title('Audiobooks', 20, 369.7, large=True)
            + book_row('pokrok', '17 chapters · under a minute', 412) + book_row('ako', '', 518) + search_dock())


def search_results():
    return (status_bar() + section_title('Audiobooks', 20, 83.7, large=True)
            + book_row('ako', 'Listened to · 8 chapters · 8 hours 52 min', 126, detail_width=210) + search_dock('ako'))


def confirm():
    rows = [('What to read', 'All 2', 'link'), ('This book is in', 'English', 'menu'), ('Voice', 'Quick', 'link'),
            ('Reading speed', 'Normal', 'menu'), ('Save as', 'One file per chapter', 'menu')]
    return (group(form_header('Ukážka novej verzie', 'Audiobookify'), 97, 80.7)
            + group(''.join(form_row(*r) for r in rows), 212.7)
            + form_footer('One audio file for each chapter you chose. Works on any phone or music player.', 480)
            + group(prominent_button('Make the audiobook', 16, 15, 326, form=True)
                    + at(99, 79.3, '', cls='divider', height=1, right=16)
                    + plain_button('Choose a different book', 0, 95.3, 358), 536, 132.3))


def voices():
    data = [('Natural', ['Sounds like a person reading.', 'This book: less than a minute · ready around 8:28'], False, 121.3),
            ('Quick', ['Clear, a little machine-like.', 'This book: less than a minute · ready around 8:28'], True, 122.4),
            ('Expressive', ['The most lively reading, and the slowest.'], False, 81.3)]
    return (large_title('Choose a voice', 118) + group(''.join(voice_row(*d) for d in data), 168)
            + form_footer('Made on your Mac', 501))


def setup():
    return status_bar() + alert('iCloud Drive is off, so your audiobooks are kept on this iPhone only.', 'All right', 366, 169)


def loading():
    blocks = []
    for top in (62, 310):
        blocks.append((20, top, 130, 24, 'title'))
        for x in (20, 174, 328):
            blocks += [(x, top + 36, 140, 140, 'tile'), (x, top + 184, 110, 13, 'line'), (x, top + 205, 70, 11, 'line')]
    return ''.join(skeleton(*b) for b in blocks)


LISTS = {
    'Not finished': [('Pokrok bez povolenia', '17 chapters · under a minute'), ('Mastering API Architecture', '188 chapters · 9 hours 5 min'),
                     ('Audiobook', '1 hour 20 min'), ('Audiobook', '3 chapters · 1 hour 24 min'), ('Poznámky z ciest', '1 minute')],
    'Listened to': [('Ako sa rozhodujeme', 'Listened to · 8 chapters · 8 hours 52 min')],
}

# id, title, html, real screenshot it reproduces
SCREENS = [
    ('C01', 'All — front page', ios_page('C01 All — front page', front()), 'shots/01-all.png'),
    ('C02', 'Shelf', ios_page('C02 Shelf', shelf(), 'grouped'), 'shots/02-shelf.png'),
    ('C03', 'Book page', ios_page('C03 Book page', book()), 'shots/03-book.png'),
    ('C04', 'Book page — playing', ios_page('C04 Book page — playing', book(playing=True)), 'shots/04-book-playing.png'),
    ('C05', 'Book page — chapters', ios_page('C05 Book page — chapters', book(True, 251.3)), 'shots/05-book-scrolled.png'),
    ('C06', 'Player', ios_page('C06 Player', player_sheet()), 'shots/06-player.png'),
    ('C07', 'Player — chapters menu', ios_page('C07 Player — chapters menu', player_sheet(
        elapsed='1:15', remaining='-28:44', thumb=36, menu=chapter_menu(8, 123.5, 12.5, 249, 355))), 'shots/06b-player-chapters.png'),
    ('C08', 'All — while playing', ios_page('C08 All — while playing', front(playing=True)), 'shots/07-all-playing.png'),
    ('C09', 'Not finished tab', ios_page('C09 Not finished', list_screen('Not finished', 1, LISTS['Not finished']), 'grouped'),
     'shots/08-tab-not-finished.png'),
    ('C10', 'Listened to tab', ios_page('C10 Listened to', list_screen('Listened to', 2, LISTS['Listened to']), 'grouped'),
     'shots/08-tab-listened-to.png'),
    ('C11', 'Favourites tab', ios_page('C11 Favourites', favourites(), 'grouped'), 'shots/08-tab-favourites.png'),
    ('C12', 'Book context menu', ios_page('C12 Book context menu', front(True, book_menu())), 'shots/09-book-menu.png'),
    ('C13', 'Genre menu', ios_page('C13 Genre menu', front(True, genre_menu())), 'shots/09b-genre-menu.png'),
    ('C14', 'Search', ios_page('C14 Search', search_empty()), 'shots/10-search-empty.png'),
    ('C15', 'Search results', ios_page('C15 Search results', search_results()), 'shots/11-search-results.png'),
    ('C16', 'Make — confirm', ios_page('C16 Make — confirm', confirm(), 'grouped', small=True), 'shots/12-confirm.png'),
    ('C17', 'Make — choose a voice', ios_page('C17 Make — choose a voice', voices(), 'grouped', small=True), 'shots/14-voices.png'),
    ('C18', 'Setup', ios_page('C18 Setup', setup(), 'scrim'), 'shots/00-setup.png'),
    ('C19', 'Loading', ios_page('C19 Loading', loading(), small=True), 'shots/16-loading.png'),
]

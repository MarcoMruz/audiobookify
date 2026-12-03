"""The iPhone reading tracker prototype (N01–N17), composed from the component library. Layout and content only."""
from ios import *
from ios_reading import *
from core import icon_at, text


def tabs(selected):
    return tab_bar(selected, tabs=READING_TABS)


def today():
    more = [('Topics', '6', 'number'), ('Your year', '17 books', 'chart.bar'), ('Passages', '48', 'text.quote')]
    return (status_bar() + streak_button(12, 254, 62, 76) + toolbar_button(sf('plus', 20), 342, 62)
            + large_title('Reading')
            + prominent_button('Continue reading', 20, 180, 362, icon='book.fill')
            + section_title('Now reading', 20, 280.5)
            + card(current_book_row('quiet', 'Paper', 0.46, 'Page 142 of 310 · about 4 hours left')
                   + current_book_row('ako', 'Audiobook', 0.62, 'Chapter 7 of 12 · 2 h 10 min left'), 311.5, 181.3)
            + shelf_header('This week', 20, 521.6)
            + card(week_strip(3, 3), 557.5, 80)
            + text(20, 645, 'ios-footnote', 'Read 5 minutes today to keep 12 days going.', 'ios-secondary')
            + card(''.join(value_row(t, v, icon=i, chevron=True, height=49) for t, v, i in more), 690.5)
            + tabs(1))


def streak():
    weeks = [[], list(range(7, 14)), list(range(14, 21)), list(range(21, 28)), [28, 29, 30, 31, None, None, None]]
    rows = [('Spare days', '1 of 2'), ('A day counts from', '5 minutes'), ('Reminders', 'After dinner')]
    return (banner('12 days in a row', 'Longest 31 · 148 days in all', 'streak', 319.3, 215.7, 'flame.fill')
            + month_calendar('December 2026', 339.3, 277.4, weeks, read=(7, 8, 10), spare=(9,), today=11)
            + card(''.join(value_row(t, v) for t, v in rows), 640.7)
            + status_bar() + back_button('streak') + tabs(1))


def close(symbol='xmark'):
    return toolbar_button(sf(symbol, 21), 16, 78)


def log_reading():
    rows = (value_row('Read up to page', '156', entry=True) + value_row('Or minutes', '20', entry=True)
            + value_row('Day', 'Today'))
    return (sheet(grouped=True) + status_bar() + close() + inline_title('Log reading', 89)
            + group(book_summary_row('quiet', 'Page 142 of 310'), 167, 74)
            + segmented(['Timer', 'Pages or minutes'], 1, 286.7)
            + group(rows, 363.4)
            + prominent_button('Save', 16, 554, 370))


def reminder():
    sentence = ('After <span class="tint">dinner</span> I read for <span class="tint">5 minutes</span>,<br>'
                'around <span class="tint">8:00 PM</span>.')
    return (sheet(grabber=True) + status_bar() + icon_at('bell.fill', 201, 316.5, 57.6, 'ios-accent')
            + prompt(sentence, 368) + prompt('Tap the blue words to change them. At most two<br>reminders a day, none once you have read.', 442.5, 'note')
            + prominent_button('Turn on reminders', 24, 701.7, 354) + plain_button('Not now', 0, 794.7, 402))


def notice():
    return (home_screen()
            + notification('After dinner, 5 minutes', 'Tiché návyky is waiting on page 142. 12 days in a row.', 'now', 58.6))


def front():
    return (status_bar() + large_title('Audiobooks') + search_field()
            + prominent_button('Make an audiobook', 20, 240, 362, icon='plus.circle.fill')
            + shelf_header('Reading now') + shelf_row([('quiet', 'Paper', '46%'), ('ako', 'Audiobook', '62%'), ('deep', 'E-book', '30%')], 20, 392)
            + shelf_header('Want to read', 20, 659.4) + shelf_row([(k, 'Paper', '') for k in ('sapiens', 'prince', 'atomic')], 20, 706)
            + scroll_edge_dim() + tabs(0))


PASSAGES = [('Skutočná zmena nevzniká z veľkých rozhodnutí, ale z drobných krokov, ktoré si takmer nevšimneme.', 'Page 48'),
            ('Keď sa rozhodujeme pod tlakom, mozog siaha po tom, čo pozná, nie po tom, čo je správne.', 'Page 97')]


def paper_book(scroll=0):
    actions = [('heart', 17.9), ('camera', 17), ('square.and.arrow.up', 22.4), ('ellipsis', 6.6)]
    content = (hero_cover('quiet', 76, 123)
               + book_header('quiet', 393.3, 'Paper · page 142 of 310 · 46%', 'Reading', 'bookmark', digits=True)
               + ''.join(action_circle(n, s, 22 + 58 * i, 518) for i, (n, s) in enumerate(actions))
               + play_circle(319, 506, 'plus', 24)
               + count_title('Passages', 12, 20, 583) + passage_list(PASSAGES, 610)
               + section_title('Topics', 20, 828) + chips(['Habits', 'Psychology'], 20, 858)
               + nav_link('What I took from it', 'text.book.closed', 911.7))
    return (book_backdrop('quiet') + at(0, -scroll, content, right=0, height=1200)
            + (scroll_edge_top('quiet') if scroll else '') + status_bar() + back_button('quiet') + tabs(0))


def add_book():
    ways = [('Scan the barcode', 'barcode.viewfinder', 'On the back of a paper book'),
            ('Search by title', 'magnifyingglass', 'Finds the cover and page count'),
            ('Enter it yourself', 'square.and.pencil', 'With a photo of the cover')]
    return (sheet(grouped=True) + status_bar() + close() + inline_title('Add a book', 89)
            + group(''.join(value_row(t, icon=i, sub=d, chevron=True, height=67.4, icon_size=23) for t, i, d in ways), 167.8)
            + section_header('Already in Audiobookify', 397.7)
            + group(track_row('ako', 'Audiobook') + track_row('map', 'Audiobook'), 429.8))


PAGE = ['Väčšina ľudí verí, že ich život zmení jedno', 'veľké rozhodnutie. Lenže keď sa pozrieme',
        'spätne, vidíme niečo iné. Skutočná zmena', 'nevzniká z veľkých rozhodnutí, ale z drob-',
        'ných krokov, ktoré si takmer nevšimneme.', 'Ráno, keď si namiesto telefónu otvoríme',
        'knihu. Večer, keď vypneme obrazovku o pol', 'hodiny skôr. Žiadny z týchto krokov sám',
        'osebe nič neznamená. Spolu však tvoria', 'smer, ktorým sa náš deň uberá.', '',
        'Návyk je teda menej o vôli a viac o tom,', 'čo urobíme ľahkým. Ak je kniha na stole',
        'a telefón v inej izbe, rozhodnutie je už', 'spravené za nás.']


def camera():
    return (status_bar(light=True) + capture_page(PAGE, 24, 242, 354, 142, rotate=-2)
            + scan_corners(10, 228.3, 382, 445.4, rotate=-2)
            + toolbar_button(sf('xmark', 16), 25, 66, 36, 36, dark=True) + capture_label('Tiché návyky', 138.7, 65, title=True)
            + capture_label('Fit the whole page', 122, 693.5) + toolbar_button('Type instead', 20, 777, 121, 34, dark=True)
            + shutter(163, 756))


def lines():
    return (status_bar(light=True) + capture_page(PAGE, 24, 242, 354, 142, selected=(2, 3, 4))
            + toolbar_button(sf('chevron.left', 16), 25, 66, 36, 36, dark=True)
            + capture_label('Drag over the lines you want', 84.7, 65, title=True)
            + selection_bar('3 lines', 'Next', 782))


def save_passage():
    rows = value_row('Book', 'Tiché návyky') + value_row('Page', '142') + value_row('Why it matters to me', placeholder=True)
    return (status_bar() + back_button('grouped') + inline_title('New passage', 73)
            + group(passage_field(PASSAGES[0][0]), 151.8, 94.4)
            + form_footer('Check the text against the page. Letters with accents<br>are the usual mistakes.', 255)
            + group(rows, 310.8) + section_header('Topics', 493)
            + group(chips(['Habits', 'Psychology'], 16, 14), 524.8, 62.8)
            + prominent_button('Save passage', 16, 623.3, 370))


def topics():
    data = [('Habits', 3, 18), ('Psychology', 2, 11), ('Decisions', 1, 7), ('Work', 2, 6), ('Travel', 1, 4), ('History', 1, 2)]
    return (status_bar() + back_button('grouped') + large_title('Topics')
            + group(''.join(value_row(n, f'{b} books · {p}', icon='number', chevron=True, inline=True) for n, b, p in data), 168.4)
            + form_footer("Topics are on books and on passages. Tap a passage's<br>topic to add one.", 487)
            + tabs(1))


TOPIC_PASSAGES = [('Skutočná zmena nevzniká z veľkých rozhodnutí, ale z drobných krokov, ktoré si takmer nevšimneme.', 'Tiché návyky · p. 48'),
                  ('Keď sa rozhodujeme pod tlakom, mozog siaha po tom, čo pozná, nie po tom, čo je správne.', 'Ako sa rozhodujeme · chapter 3'),
                  ('Pozornosť je jediná mena, ktorú míňame bez toho, aby sme ju videli.', 'Hlboká práca · p. 112')]


def topic_page():
    cards = ''.join(card(passage(*p), y) for p, y in zip(TOPIC_PASSAGES, (386.7, 518.7, 650.7)))
    return (banner('Habits', '3 books · 18 passages', 'topic', 258.7, 155) + cover_row(['quiet', 'ako', 'deep'], 20, 274.7, 96)
            + cards + status_bar() + back_button('habits') + tabs(1))


def took():
    return (book_backdrop('map') + status_bar() + back_button('map') + inline_title('What I took from it', 73)
            + toolbar_button('Edit', 323, 62, 63, shelf='map') + took_header('map', 123)
            + text_card('In three sentences', 'Mapa nie je krajina, a čím lepšie mapa vyzerá, tým ľahšie na to zabudneme. '
                        'Rozhodnutia robím podľa mapy, ktorú som si nakreslil pred rokmi. Raz za čas ju treba prejsť pešo.', 206.7)
            + text_card('What changed for me', 'Pred každým väčším rozhodnutím si teraz píšem, čo by ma presvedčilo, že sa mýlim.', 395.3)
            + count_title('Passages', 12, 20, 518.2)
            + passage_list([('„Najnebezpečnejšia mapa je tá, o ktorej nevieme, že ju máme.“', 'Page 31')], 534, loose=True)
            + bordered_button('Export as text', 20, 635, 'square.and.arrow.up') + tabs(0))


def look_back():
    return (sheet() + status_bar() + close() + at(131, 144, cover('map', 140))
            + prompt('What do you remember from Mapa<br>a krajina?', 302.7)
            + text_area('Write what comes to mind', 377.3, 114.4)
            + prominent_button('Show 3 passages', 24, 512.7, 354))


def year():
    forms = [('Paper', '9', 'book.closed'), ('E-book', '3', 'ipad'), ('Audiobook', '5', 'headphones')]
    summary = (text(16, 21.3, 'ios-large-title', '17 books') + text(16, 66, 'ios-body', 'finished in 2026', 'ios-secondary')
               + bar_chart([1, 2, 1, 2, 1, 1, 2, 3, 1, 2, 1, 0], 'JFMAMJJASOND', 16, 91.9, 338, 150))
    return (status_bar() + back_button('grouped') + large_title('Your year')
            + segmented(['Week', 'Year'], 1, 179) + group(summary, 255.8, 265.4)
            + section_header('By form', 548) + group(''.join(value_row(t, v, icon=i, icon_size=26) for t, v, i in forms), 580.4)
            + group(value_row('Time reading', '212 hours', icon='clock', icon_size=26) + value_row('Longest streak', '31 days', icon='flame.fill', icon_size=26), 770)
            + tabs(1))


def page_(sid, title, body, bg='bg'):
    return sid, title, ios_page(f'{sid} {title}', body, bg)


# id, title, html, real screenshot it reproduces
SCREENS = [
    (*page_('N01', 'Reading tab — today', today()), 'proto/proto-R01.png'),
    (*page_('N02', 'Streak', streak(), 'grouped'), 'proto/proto-R02.png'),
    (*page_('N03', 'Log reading', log_reading(), 'scrim'), 'proto/proto-R03.png'),
    (*page_('N04', 'Reminder set-up', reminder(), 'scrim'), 'proto/proto-R04.png'),
    (*page_('N05', 'Reminder notification', notice()), 'proto/proto-R05.png'),
    (*page_('N06', 'All — books in every form', front()), 'proto/proto-R06.png'),
    (*page_('N07', 'Paper book page', paper_book()), 'proto/proto-R07.png'),
    (*page_('N08', 'Paper book — passages and topics', paper_book(189)), 'proto/proto-R07b.png'),
    (*page_('N09', 'Add a book', add_book(), 'scrim'), 'proto/proto-R08.png'),
    (*page_('N10', 'Photograph a page', camera(), 'black'), 'proto/proto-R09.png'),
    (*page_('N11', 'Choose the lines', lines(), 'black'), 'proto/proto-R10.png'),
    (*page_('N12', 'Save the passage', save_passage(), 'grouped'), 'proto/proto-R11.png'),
    (*page_('N13', 'Topics', topics(), 'grouped'), 'proto/proto-R12.png'),
    (*page_('N14', 'Topic page', topic_page(), 'grouped'), 'proto/proto-R13.png'),
    (*page_('N15', 'What I took from it', took()), 'proto/proto-R14.png'),
    (*page_('N16', 'Look back', look_back(), 'scrim'), 'proto/proto-R15.png'),
    (*page_('N17', 'Your year', year(), 'grouped'), 'proto/proto-R16.png'),
]

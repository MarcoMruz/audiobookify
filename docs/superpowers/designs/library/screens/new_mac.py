"""The reading tracker on the Mac (MN01–MN05), composed from the component library. Layout and content only."""
from mac_reading import *


def today():
    card = (icon_at('book.closed.fill', 24.5, 40.5, 18) + T(50.5, 14, 'body-bold', 'Tiché návyky')
            + T(50.5, 33.5, 'callout', 'Paper · page 142 of 310 · about 4 hours left', 'secondary') + green_progress(50.5, 56, 358, 164.5))
    d = (hero_symbol('flame.fill-light', 767.5, 184.5, 48, 'orange') + RT(767.5, 237.5, 'title2', '12 days in a row', 'center')
         + T(767.5, 265, 'callout', 'Longest 31 · 148 days in all', 'secondary', 'center')
         + week_streak(627.5, 299, done=3, today=3) + group_box(558, 368, 420, 81, card)
         + prominent_button('Log reading', 634.5, 471, 121.5, icon='plus') + button('Save a passage…', 768, 471, 132.5, capsule=True)
         + T(767.5, 523.5, 'caption', 'Read 5 minutes today to keep the streak. A reminder comes after dinner.', 'secondary', 'center'))
    return reading_window(d, selected='Today')


def paper_book():
    d = (hero_symbol('book.closed-light', 767.75, 135.5, 48) + RT(767.5, 188, 'title2', 'Tiché návyky', 'center')
         + T(767.5, 215.5, 'callout', 'Jana Kováčová', 'secondary', 'center')
         + T(767.5, 238, 'callout', 'Paper · page 142 of 310 · 46%', 'secondary', 'center') + progress_bar(617.5, 278, 300, 138)
         + prominent_button('Log reading', 558.5, 314, 121.5, icon='plus') + button('Save a passage…', 692, 314, 132.5, capsule=True)
         + button('What I took from it', 836.5, 314, 140.5, capsule=True)
         + body_link('star', 643, 375.75, 13.5, 659.5, 370.5, 'Add to favourites') + menu_button('Reading', 'bookmark', 787, 364, 113)
         + T(508.5, 413.5, 'body-bold', 'Passages · 12', 'heading')
         + passage(508, 436, 519, 51, 'Skutočná zmena nevzniká z veľkých rozhodnutí, ale z drobných krokov, ktoré si takmer nevšimneme.',
                   'Page 48', cls='line')
         + passage(508, 497, 519, 51, 'Návyk je menej o vôli a viac o tom, čo urobíme ľahkým.', 'Page 142', cls='line')
         + T(767.5, 572.5, 'caption', 'Topics: Habits, Psychology', 'secondary', 'center'))
    return reading_window(d, bar_offset=3, selected='Tiché návyky')


TOOK_PASSAGES = ['„Najnebezpečnejšia mapa je tá, o ktorej nevieme, že ju máme.“',
                 '„Krajina sa mení pomalšie, než si myslíme, a mapy rýchlejšie.“',
                 '„Kto nikdy nezablúdil, nikdy nenakreslil lepšiu mapu.“']


def took():
    d = (RT(405, 91, 'title2', 'Mapa a krajina') + T(405, 123, 'callout', 'Marek Horváth · Audiobook · finished 28 November', 'secondary')
         + T(405, 158.5, 'body-bold', 'In three sentences', 'heading')
         + text_editor(405, 183.5, 461, 126, 'Mapa nie je krajina, a čím lepšie mapa vyzerá, tým ľahšie na to zabudneme. '
                       'Rozhodnutia robím podľa mapy, ktorú som si nakreslil pred rokmi. Raz za čas ju treba prejsť pešo.')
         + T(405, 324.5, 'body-bold', 'What changed for me', 'heading')
         + text_editor(405, 349.5, 461, 86, 'Pred každým väčším rozhodnutím si teraz píšem, čo by ma presvedčilo, že sa mýlim.')
         + button('Export as text…', 405, 447.5, 118) + T(865, 455.5, 'caption', 'Saved', 'secondary', 'right')
         + T(890, 91.5, 'body-bold', 'Passages · 12', 'heading')
         + ''.join(passage(890, 114 + i * 57.5, 240, 47.5, q, '', text_y=10.5, cls='callout') for i, q in enumerate(TOOK_PASSAGES))
         + T(890.5, 289, 'caption', 'Drag a passage into your notes to quote it.', 'secondary'))
    return reading_window(d, selected=None, inactive='Mapa a krajina')


TOPIC_PASSAGES = [('Skutočná zmena nevzniká z veľkých rozhodnutí, ale z drobných krokov, ktoré si takmer nevšimneme.',
                   'Tiché návyky · page 48', 67),
                  ('Keď sa rozhodujeme pod tlakom, mozog siaha po tom, čo pozná, nie po tom, čo je\u00a0správne.',
                   'Ako sa rozhodujeme · chapter 3', 67),
                  ('Pozornosť je jediná mena, ktorú míňame bez toho, aby sme ju videli.', 'Hlboká práca · page 112', 51)]


def topic():
    d = RT(488.5, 91, 'title2', 'Habits') + T(488, 125.5, 'callout', '3 books · 18 passages', 'secondary')
    top = 151.5
    for quote, source, height in TOPIC_PASSAGES:
        d += passage(487.5, top, 560, height, quote, source, source_y=height - 20)
        top += height + 14
    return reading_window(d, selected='Topics')


def menu_bar():
    p = (icon_at('flame.fill', 20.75, 22.25, 14.5) + PT(36, 17, 'body-bold', '12 days in a row')
         + PT(285, 18.5, 'caption', 'Not read today', 'secondary', 'right')
         + icon_at('book.closed.fill', 23, 58, 18, 'mac-secondary') + PT(42.5, 45, 'body', 'Tiché návyky')
         + PT(42.5, 62.5, 'caption', 'Paper · page 142', 'secondary')
         + PT(112.5, 92, 'body', 'Read up to page', align='right') + text_field(120, 84, 167, '156', focused=True)
         + PT(112, 124, 'body', 'or minutes', align='right') + text_field(120, 116, 167)
         + prominent_button('Log', 239.5, 153, 46.5, regular=True) + divider(14, 189, 272) + PT(14.5, 205, 'body', 'Open Audiobookify'))
    return menu_bar_panel(p)


SCREENS = [
    ('MN01', 'Today', mac_page('MN01 Today', today()), 'proto/proto-M01.png'),
    ('MN02', 'Paper book', mac_page('MN02 Paper book', paper_book()), 'proto/proto-M02.png'),
    ('MN03', 'What I took from it', mac_page('MN03 What I took from it', took()), 'proto/proto-M03.png'),
    ('MN04', 'Menu bar panel', menu_bar_page('MN04 Menu bar panel', menu_bar()), 'proto/proto-M04.png'),
    ('MN05', 'Topic', mac_page('MN05 Topic', topic()), 'proto/proto-M05.png'),
]

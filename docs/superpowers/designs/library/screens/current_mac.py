"""The current Mac app (MC01–MC05), composed from the component library. Layout and content only."""
from mac import *


def library_drop():
    return window(drop_zone(406, 81, 723.5, 528) + glyph(740, 256.5, 'book.closed', 62, 'secondary')
                  + T(767.5, 344, 'title', 'Drop a book here', 'heading', 'center')
                  + T(767.5, 372.5, 'callout', 'An ebook, a PDF, or a text file. It will be read aloud and saved so you can listen to it.',
                      'secondary', 'center')
                  + button('Choose a book…', 703, 407, 129, capsule=True))


def audiobook_page():
    d = (glyph(737.5, 190.5, 'folder', 46, 'secondary') + T(767.5, 262.5, 'title', 'Ako sa rozhodujeme', 'heading', 'center')
         + T(767.5, 290.5, 'callout', 'Jonah Lehrer', 'secondary', 'center')
         + T(767.5, 312.5, 'callout', '8 chapters · 8 hours 52 min', 'secondary', 'center')
         + T(648.5, 349.5, 'body', 'Downloading', 'heading') + progress_bar(647.5, 369, 240, 227)
         + share_buttons(404.5, off=True) + mark_links(451.5, 634.5, 657.5, 772.5, 795, 'Mark as listened to')
         + T(767.5, 490, 'caption', 'A folder with one file for each chapter.', 'secondary', 'center'))
    return window(d, book_selected=True)


def back_link():
    return link('chevron.left', 11, 433.5, 110.5, 'Whole audiobook', 450)


def chapter_head(top):
    return (glyph(742.5, top - 2.5, 'waveform', 50.5, 'secondary') + T(767.5, top + 74.8, 'title', '1.', 'heading', 'center')
            + T(767.5, top + 103, 'callout', 'Chapter 1 of 8', 'secondary', 'center')
            + T(767.5, top + 125, 'callout', '58 minutes', 'secondary', 'center'))


def chapter_page():
    d = (back_link() + chapter_head(213) + prominent_button('Play this chapter', 673.5, 372, 188, icon='play.fill')
         + share_buttons(422) + mark_links(469, 599, 622, 737.5, 759.5, 'Mark this chapter as listened to')
         + T(767.5, 507.5, 'caption', 'From “Ako sa rozhodujeme”.', 'secondary', 'center'))
    return window(d, chapter_selected=0)


def playing():
    d = (back_link() + chapter_head(188.5) + transport_button('backward.end.fill', 637.5, 349)
         + prominent_button('Pause', 698.5, 347.5, 138, icon='pause.fill') + transport_button('forward.end.fill', 854.5, 349)
         + slider(607.5, 390.5, 319, 2) + T(767.5, 414, 'caption', '0:04 of 57:37', 'secondary', 'center')
         + share_buttons(446.5) + mark_links(493.5, 599, 622, 737.5, 759.5, 'Mark this chapter as listened to')
         + T(767.5, 532, 'caption', 'From “Ako sa rozhodujeme”.', 'secondary', 'center'))
    return window(d, playing=True, chapter_selected=0)


def book_ready():
    d = (T(409.5, 86.5, 'title', "Alice's Adventures in Wonderland", 'heading') + T(410, 113.5, 'callout', 'Lewis Carroll', 'secondary')
         + divider(409, 143.5, 717) + T(409.5, 165.5, 'body-bold', 'What to read', 'heading')
         + T(1085.5, 165.5, 'body', 'All', 'link-disabled', 'right') + T(1125.5, 165.5, 'body', 'None', 'link', 'right')
         + checklist([('CHAPTER I. Down the Rabbit-Hole', '13 minutes'), ('CHAPTER II. The Pool of Tears', '13 minutes')], 409, 186.5, 717)
         + T(409.5, 241, 'caption', '12 chapters chosen · roughly 2 hours 45 min of listening', 'secondary')
         + divider(409, 269.5, 717)
         + T(409.5, 296, 'body', 'This book is in', 'heading') + popup('English', 504, 289.5, 91.5)
         + T(409.5, 321, 'caption', "Change this if it doesn't sound right.", 'secondary')
         + T(409.5, 355, 'body', 'Reading speed', 'heading')
         + segmented(['Slower', 'Normal', 'Faster'], 1, 507, 347.5, 195, (12, 76.5, 144.5), 66, 64)
         + T(409.5, 390.5, 'body', 'Voice', 'heading') + T(451, 390.5, 'body', 'Natural ›', 'link')
         + T(409.5, 427, 'body', 'Save as', 'heading') + popup('One file per chapter', 464, 419.5, 168)
         + T(409.5, 452, 'caption', 'One audio file for each chapter you chose. Works on any phone or music player.', 'secondary')
         + button('Choose a different book', 409, 580, 170.5) + prominent_button('Make the audiobook', 975.5, 578, 150.5))
    return window(d, expanded=False, scroller=False)


SCREENS = [
    ('MC01', 'Library and drop zone', mac_page('MC01 Library and drop zone', library_drop()), 'macshots/m01-drop.png'),
    ('MC02', 'Audiobook page', mac_page('MC02 Audiobook page', audiobook_page()), 'macshots/m02-book.png'),
    ('MC03', 'Chapter page', mac_page('MC03 Chapter page', chapter_page()), 'macshots/m03-chapter.png'),
    ('MC04', 'Playing', mac_page('MC04 Playing', playing()), 'macshots/m04-playing.png'),
    ('MC05', 'Book ready to make', mac_page('MC05 Book ready to make', book_ready()), 'macshots/m05-book-ready.png'),
]

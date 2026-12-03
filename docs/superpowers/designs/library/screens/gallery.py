"""Component gallery: every library component, named with its SwiftUI counterpart. Rebuilt from the same CSS as the screens."""
import ios as I
import mac as M
from core import gallery_item, gallery_page

IOS_ITEMS = [
    ('StatusBar', 'system', 54, I.status_bar()),
    ('LargeTitle', '.navigationTitle (large)', 50, I.large_title('Audiobooks', 0)),
    ('SearchField', '.searchable', 54, I.search_field(), 0, 165),
    ('ProminentButton', '.buttonStyle(.glassProminent)', 84, I.prominent_button('Make an audiobook', 20, 4, 362, icon='plus.circle.fill')),
    ('ProminentButton.form', '.borderedProminent in Form', 60, I.prominent_button('Make the audiobook', 20, 4, 362, form=True)),
    ('ShelfHeader', 'ShelfHeader', 36, I.shelf_header('Other', 20, 2)),
    ('ShelfRow / BookTile', 'ShelfRow, BookTile, CoverArt', 210, I.shelf_row(('pokrok', 'ako', 'mastering'), 20, 4)),
    ('ShelfBookCard', 'ShelfBookCard', 220, I.shelf_card('ako', 20, 4, '100%', True) + I.shelf_card('pokrok', 209, 4, '0%')),
    ('BackButton · ActionCircle · PlayCircle', 'glass / glassProminent', 70,
     I.back_button() + I.action_circle('heart', 17.9, 80, 4) + I.action_circle('square.and.arrow.up', 22.4, 130, 4)
     + I.play_circle(190, 0), 0, -4),
    ('BookHeader', 'BookPage header', 110, I.book_header('ako', 4, 'Listened to · 8 chapters · 8 hours 52 min')),
    ('SectionTitle · ChapterList', 'Section, ChapterRow', 170,
     I.section_title('Chapters', 20, 2) + I.chapter_list(['58 minutes', '59 minutes', '1 hour 19 min'], 30, playing=0)),
    ('InsetGroup · ListRow', 'List(.insetGrouped), NavigationLink', 160,
     I.group(I.list_row('Pokrok bez povolenia', '17 chapters · under a minute') + I.list_row('Audiobook', '1 hour 20 min'), 4)),
    ('FormHeader · FormRow · FormFooter', 'Form, LabeledContent, Picker', 236,
     I.group(I.form_header('Ukážka novej verzie', 'Audiobookify'), 4, 80.7)
     + I.group(I.form_row('Voice', 'Quick') + I.form_row('Reading speed', 'Normal', 'menu'), 96)
     + I.form_footer('One audio file for each chapter you chose.', 206)),
    ('VoiceRow', 'VoiceChoiceRow', 135, I.group(I.voice_row('Quick', ['Clear, a little machine-like.'], True, 100), 4)),
    ('AuthorRow · BookRow', 'search results', 190,
     I.author_row('Jonah Lehrer', '1 audiobook · 8 hours 52 min', 4) + I.book_row('ako', 'Listened to · 8 chapters', 80)),
    ('Alert', '.alert', 180, I.alert('iCloud Drive is off, so your audiobooks are kept on this iPhone only.', 'All right', 4, 169)),
    ('Menu', '.contextMenu / Menu', 140, I.menu([('row', 31.7, 'heart', 15, 'Add to favourites', False),
                                               ('row', 73.65, 'tag', 18.3, 'Genre', False, 'chevron.right', 10.3)], 76, 10, 250, 104)),
    ('Skeleton', 'redacted placeholder', 60, I.skeleton(20, 4, 140, 24, 5) + I.skeleton(180, 4, 110, 13, 4)),
    ('MiniPlayer', '.tabViewBottomAccessory', 70, I.mini_player()),
    ('TabBar · SearchTab', 'TabView + Tab(role: .search)', 90, I.tab_bar(0), 0, 874 - 22 - 62 - 92),
    ('TabBar (reading tracker)', 'TabView with Reading tab', 90, I.tab_bar(1, tabs=I.READING_TABS), 0, 874 - 22 - 62 - 92),
    ('SearchDock', 'search tab field', 90, I.search_dock('ako'), 0, 462 - 4),
]

MAC_ITEMS = [
    ('Window chrome', 'window toolbar', 46, M.window_chrome(), 0, 4, 1158),
    ('Sidebar rows', 'LibrarySidebar, DisclosureGroup', 160,
     M.sidebar_row(30, 'folder', 'Ako sa rozhodujeme', '8 chapters · 8 hours 52 min', expanded=True, selected=True)
     + M.sidebar_chapter_row(72, 1, '58 minutes', selected=True) + M.sidebar_chapter_row(113, 2, '59 minutes'), 0, 10, 380),
    ('Button · ProminentButton · TransportButton', '.bordered / .borderedProminent', 60,
     M.button('Send to my phone', 20, 14, 134) + M.button('Add to Apple Books', 166, 14, 143.5, off=True)
     + M.prominent_button('Play this chapter', 330, 12, 188, icon='play.fill') + M.transport_button('backward.end.fill', 540, 13), 0, 0, 1158),
    ('PopUpButton · SegmentedControl', 'Picker(.menu) / Picker(.segmented)', 50,
     M.popup('English', 20, 14, 91.5) + M.segmented(['Slower', 'Normal', 'Faster'], 1, 140, 13, 195, (12, 76.5, 144.5), 66, 64), 0, 0, 1158),
    ('LinkButton', '.buttonStyle(.link)', 40, M.mark_links(20, 20, 43, 160, 182.5, 'Mark as listened to'), 0, 0, 1158),
    ('ProgressBar · Slider', 'ProgressView / Slider', 40, M.progress_bar(20, 14, 240, 160) + M.slider(300, 14, 319, 120), 0, 0, 1158),
    ('ChecklistBox', 'List with Toggle(.checkbox)', 64,
     M.checklist([('CHAPTER I. Down the Rabbit-Hole', '13 minutes'), ('CHAPTER II. The Pool of Tears', '13 minutes')], 20, 6, 717), 0, 0, 1158),
    ('NowPlayingBar', 'NowPlayingBar', 70, M.now_playing_bar(True), 437, 640, 1158),
]


SCREENS = [
    ('L01', 'iPhone components', gallery_page('iPhone components', IOS_ITEMS, 'ios', 402), None),
    ('L02', 'Mac components', gallery_page('Mac components', MAC_ITEMS, 'mac', 1158), None),
]

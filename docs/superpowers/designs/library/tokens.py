"""Design tokens: the one place for colours, type, radii, shadows and sizes.

Every value was measured from the real app screenshots. The CSS variables, the tone classes,
the text-style classes and DESIGN.md are all generated from this file.
"""

COLORS = {
    # iOS
    'ios-accent': '#0088ff',
    'ios-accent-form': '#3b86f7',
    'ios-label': '#000000',
    'ios-label-strong': '#1c1c1e',
    'ios-secondary': 'rgba(60,60,67,.6)',
    'ios-glyph-muted': '#6d6d72',
    'ios-glyph-dimmed': '#8e8e93',
    'ios-glyph-tertiary': '#89898d',
    'ios-chevron': '#c4c4c7',
    'ios-separator': '#c6c6c8',
    'ios-separator-inset': '#e8e8e8',
    'ios-green': '#34c759',
    'ios-white': '#ffffff',
    'ios-black': '#000000',
    'cover-shadow': 'rgba(0,0,0,.25)',
    'ios-glass-back-grouped': 'rgba(255,255,255,.92)',
    'ios-bg': '#ffffff',
    'ios-bg-grouped': '#f2f2f7',
    'ios-search-fill': '#ececec',
    'ios-search-fill-grouped': '#dedee5',
    'ios-search-text-grouped': '#797987',
    'ios-alert-bg': '#eeefef',
    'ios-alert-button': '#d4d4d4',
    'ios-scrim': '#cccccc',
    'ios-skeleton': '#e4e4e6',
    'ios-player-control': '#616160',
    'ios-player-text': 'rgba(255,255,255,.55)',
    'ios-menu-dim': 'rgba(24,24,42,.212)',
    'ios-lifted-card': '#cecfd2',
    # macOS
    'mac-accent': '#167afb',
    'mac-link': '#1268d6',
    'mac-link-disabled': '#7fb0f0',
    'mac-selection': '#0d65dd',
    'mac-selection-soft': '#d7e5f9',
    'mac-label': '#000000',
    'mac-heading': '#272727',
    'mac-secondary': '#808080',
    'mac-now-playing-title': '#464646',
    'mac-caption': '#6e6e6e',
    'mac-section': '#b4b4b4',
    'mac-toolbar-glyph': '#4b4b4b',
    'mac-control': '#ececec',
    'mac-control-text': '#242424',
    'mac-control-off': '#f5f5f5',
    'mac-control-off-text': '#b6b6b6',
    'mac-control-glyph': '#1a1a1a',
    'mac-transport': '#efefef',
    'mac-hairline': '#e6e6e6',
    'mac-divider': '#e3e3e3',
    'mac-sidebar': '#fafafa',
    'mac-window': '#ffffff',
    'mac-bar': '#ededed',
    'mac-bar-dim': '#b5b5b5',
    'mac-list-bg': '#f4f4f4',
    'mac-dashed': '#d3d3d3',
    'mac-white': '#ffffff',
    'mac-light-close': '#f46961',
    'mac-light-min': '#f6c930',
    'mac-light-zoom': '#58c361',
    'ios-action-fill': '#fdfdfd',
    'ios-skeleton-highlight': '#e7e7e8',
    'ios-menu-ghost': '#e2e3e6',
    'ios-menu-glass': 'rgba(240,246,255,.78)',
    'ios-glass-strong': 'rgba(255,255,255,.86)',
    'mac-scroller-track': '#eeeeed',
    'mac-scroller-thumb': '#777777',
    'mac-separator': '#dcdcdc',
    'mac-track': '#e6e6e6',
    'mac-progress-track': '#f0f0f0',
    'mac-slider-fill': '#1471e7',
    'mac-popup-glyph': '#333333',
    # reading tracker
    'ios-orange': '#ff8d28',
    'ios-fill-tertiary': '#e3e3e9',
    'ios-progress-track': '#dadae0',
    'ios-bordered-fill': '#e9e9eb',
    'ios-paper': '#f5f0e3',
    'ios-highlight': 'rgba(230,200,0,.5)',
    'ios-glass-dark': '#131313',
    'mac-orange': '#f79336',
    'mac-badge': '#f38322',
    'mac-badge-selected': '#7c3914',
    'mac-green': '#58c361',
    'mac-selection-inactive': '#dcdcdc',
    'mac-groupbox': '#f7f7f7',
    'mac-editor-border': '#e3e3e3',
    'mac-panel': '#edecee',
    'mac-panel-label': '#474748',
    'mac-panel-secondary': '#6e6d6f',
    'mac-field-border': '#e0dfe1',
    'mac-focus-ring': '#7facef',
    'mac-text-selection': '#b6d6fd',
    'mac-panel-divider': '#d4d3d5',
}

# name: (size px, line-height px, weight, letter-spacing)
TYPE = {
    'ios-large-title': (34, 41, 700, '.01em'),
    'ios-title2': (22, 28, 700, '0'),
    'ios-title2-semibold': (22, 28, 600, '0'),
    'ios-title3': (20, 28, 700, '0'),
    'ios-title3-semibold': (20, 25, 600, '0'),
    'ios-headline': (17, 22, 600, '-.01em'),
    'ios-body': (17, 22, 400, '-.01em'),
    'ios-body-medium': (17, 22, 500, '-.01em'),
    'ios-callout': (16, 21, 400, '0'),
    'ios-subheadline': (15, 20, 400, '0'),
    'ios-subheadline-bold': (15, 20, 600, '0'),
    'ios-footnote': (13, 18, 400, '0'),
    'ios-footnote-bold': (13, 20, 600, '0'),
    'ios-footnote-medium': (13, 18, 500, '0'),
    'ios-caption': (12, 16, 400, '0'),
    'ios-caption2': (11, 13, 400, '0'),
    'ios-caption-bold': (11, 20, 600, '.04em'),
    'ios-tab': (10, 12, 500, '0'),
    'mac-title': (17, 20.4, 600, '0'),
    'mac-title-medium': (17, 20.4, 500, '0'),
    'mac-window-title': (15, 18, 700, '0'),
    'mac-body': (13.2, 15.8, 400, '0'),
    'mac-body-medium': (13.2, 15.8, 500, '0'),
    'mac-body-bold': (13.2, 15.8, 700, '0'),
    'mac-callout': (12.2, 14.6, 400, '0'),
    'mac-callout-bold': (12.2, 14.6, 600, '0'),
    'mac-serif-body': (13.1, 16, 400, '0'),
    'mac-section': (11, 13.2, 600, '0'),
    'mac-small': (11.2, 13.4, 400, '0'),
    'mac-caption': (10.2, 12.2, 400, '0'),
    'mac-mini': (9.2, 11, 400, '0'),
}

SIZES = {
    'ios-radius-card': '24px',
    'ios-radius-group': '26px',
    'ios-radius-menu': '28px',
    'ios-radius-alert': '40px',
    'ios-tabbar-height': '62px',
    'ios-tabbar-width': '290px',
    'ios-tabbar-inset': '21px',
    'ios-tabbar-bottom': '22px',
    'ios-accessory-bottom': '91px',
    'ios-accessory-height': '48px',
    'ios-search-height': '44px',
    'ios-action-circle': '36px',
    'ios-back-circle': '44px',
    'ios-play-circle': '58px',
    'ios-row-height': '70.33px',
    'ios-form-row-height': '52px',
    'ios-shadow-glass': '0 6px 24px rgba(0,0,0,.12),inset 0 0 0 .5px rgba(0,0,0,.06)',
    'ios-shadow-card': '0 2px 12px rgba(0,0,0,.05)',
    'ios-shadow-action': '0 3px 12px rgba(0,0,0,.07)',
    'ios-shadow-menu': '0 10px 36px rgba(0,0,0,.14),inset 0 0 0 .5px rgba(255,255,255,.9)',
    'ios-glass': 'rgba(255,255,255,.82)',
    'mac-radius-window': '26px',
    'mac-radius-sidebar': '18px',
    'mac-radius-control': '6px',
    'mac-radius-row': '7px',
    'mac-sidebar-inset': '8px',
    'mac-sidebar-width': '368px',
    'ios-player-backdrop': 'linear-gradient(#c6bfba 0,#c6bfba 130px,#91918f 780px)',
    'ios-player-sheet': 'radial-gradient(ellipse 330px 120px at 200px 478px,rgba(138,121,105,.92),rgba(140,125,110,.7) 45%,rgba(150,140,130,0) 100%), linear-gradient(#a3a2a0 0,#a09d9b 100px,#9e9996 400px,#a19a92 560px,#a29e99 640px,#a3a29e 720px,#a3a3a1 812px)',
    'ios-menu-tint-book': 'linear-gradient(#a5ddff 0,#bee0ff 8px,#b6dfff 22px,#9bd7ff 33px,#9dd8ff 45px,#a5daff 49px,#b7dfff 53px,#d2e7fd 57px, #e1ecf8 61px,#e8eef5 69px,#eaedf2 85px,#ecedf0 104px)',
    'ios-menu-tint-genre': 'linear-gradient(#dcf5ff 0,#a3d9ff 5px,#a3d9ff 29px,#b2e1ff 33px,#c5ebff 37px,#d2f1ff 41px, #d9f3ff 49px,#d1eeff 65px,#d5f2ff 77px,#def4ff 85px,#e9f6ff 93px,#eef6fd 101px,#f0f6fb 117px,#edf5fc 123px)',
    'ios-shadow-alert': '0 10px 40px rgba(0,0,0,.10),inset 0 0 0 1px rgba(255,255,255,.7)',
    'ios-shadow-accessory': '0 6px 24px rgba(0,0,0,.10),inset 0 0 0 .5px rgba(0,0,0,.05)',
    'ios-shadow-field': '0 1px 6px rgba(0,0,0,.05)',
    'ios-shadow-back': '0 2px 10px rgba(0,0,0,.10),inset 0 0 0 .5px rgba(255,255,255,.7)',
    'weight-regular': '400',
    'weight-semibold': '600',
    'weight-bold': '700',
    'font-serif-display': 'ui-serif,"New York",Georgia,serif',
    'mac-shadow-sidebar': '0 0 24px rgba(0,0,0,.09),inset 0 0 0 .5px #fff',
    # reading tracker
    'ios-serif': '"New York Text",ui-serif,Georgia,serif',
    'ios-streak': 'linear-gradient(to bottom right,#b6622a,#762618)',
    'ios-topic': 'linear-gradient(to bottom right,#46915c,#1e6357)',
    'mac-radius-groupbox': '10px',
    'mac-radius-editor': '8px',
    'mac-serif': 'ui-serif,"New York","NewYorkLocal",Georgia,serif',
}

FONT = '-apple-system,"SF Pro Text","SF Pro",Inter,system-ui,sans-serif'


def css():
    lines = [f'--{k}:{v};' for k, v in {**COLORS, **SIZES}.items()]
    lines += [f'--{k}-size:{s}px;--{k}-weight:{w};--{k}-tracking:{ls};' for k, (s, lh, w, ls) in TYPE.items()]
    lines += [f'--font:{FONT};']
    root = ':root{' + ''.join(lines) + '}'
    tones = ''.join(f'.tone-{k}{{color:var(--{k})}}' for k in COLORS)
    types = ''.join(f'.t-{k}{{font-size:var(--{k}-size);line-height:{lh}px;font-weight:var(--{k}-weight);'
                    f'letter-spacing:var(--{k}-tracking)}}' for k, (s, lh, w, ls) in TYPE.items())
    # mac text is placed by the top of its ascender, which sits .19em below the line-box top
    ascender = ''.join(f'.asc.t-{k}{{margin-top:calc(var(--{k}-size) * -.19)}}' for k in TYPE if k.startswith('mac-'))
    return root + tones + types + ascender


def design_md():
    """DESIGN.md for Stitch's design system, generated from the same tokens."""
    def table(rows):
        return '\n'.join(f'| `{a}` | {b} |' for a, b in rows)
    return f'''# Audiobookify design system

Native iOS 26 (Liquid Glass) and macOS 26 SwiftUI app. Values measured from the running app.
Font: SF Pro ({FONT}). Icons: SF Symbols only. English UI, plain words.

## Colours
| Token | Value |
|---|---|
{table(COLORS.items())}

## Type
| Style | size / line / weight |
|---|---|
{table((k, f'{s}px / {lh}px / {w}') for k, (s, lh, w, _) in TYPE.items())}

## Shape and elevation
| Token | Value |
|---|---|
{table(SIZES.items())}

## Rules
- Glass chrome: floating tab bar (4 tabs + separate search circle), mini player above it, glass circles for back/actions.
- Large title + search field at the top of root screens; grouped inset lists on `ios-bg-grouped`.
- Primary action: one prominent blue capsule per screen.
- macOS: inset rounded sidebar, centred detail column, capsule now-playing bar at the bottom.
'''

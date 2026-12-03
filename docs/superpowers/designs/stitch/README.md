# Stitch designs — source of truth

**Every screen here is a real screenshot**: the current apps running, or the new screens built as SwiftUI prototypes from the apps' own components and run in the simulator / on the Mac. Nothing is AI-drawn. Plans and code follow these screens.

- Decided 2026-12-03: the reading tracker is **part of Audiobookify**. iPhone gets a "Reading" tab; the bar fits four tabs plus search (a fifth pushes it into "More" and hides search), so "Listened to" becomes a "Finished" shelf on All. Mac gets a "Reading" sidebar section and a menu bar panel.
- Current = what the code draws today. If code and screen disagree, recapture.
- New = proposal until Marco approves; then binding. To change a new screen: edit the prototype source, rerun, re-upload (`tools/capture.md`).
- English UI, like `Wording.swift`. Slovak is the books' language.
- **Every screen also exists as an editable design** (`<id>e …(editable)`, next to its screenshot), built from one component library: `../library/` (tokens, components, screens; checked side by side against the screenshot). The screenshot stays the reference.
- **Change designs in the library, not in Stitch**: edit a token or component, then `python build.py && python sync.py`; every screen using it updates in place (same Stitch ids). Edits made in Stitch are overwritten by the next sync. Component gallery: https://stitch.withgoogle.com/projects/13861125570273559284
- Earlier Stitch projects (v2 drawn without the code, v3 AI-drawn from the code) are superseded; do not build from them.

## Audiobookify iPhone — current (simulator screenshots)

Stitch: https://stitch.withgoogle.com/projects/6110453214360779561

Real app in the iPhone 17 simulator (iOS 26), XCUITest screenshots. C16, C17, C19 are the app's own `ScreenSnapshots` renders (no status bar).

| Id | Screen | Stitch screen | Capture | Editable design |
|---|---|---|---|---|
| C01 | All — front page | `35d79d468d244cf0a878b640f76ea6fa` | `01-all.png` | `92925976cf8748608d95a2e704352d34` |
| C02 | Shelf | `b0db8a5187aa4771bc03e94c3ec145d0` | `02-shelf.png` | `4690c291782a4a7789571aacab6bd82c` |
| C03 | Book page | `85f62a7472374933a5c8b6d9000aa916` | `03-book.png` | `27d9ce168bfb49718f84c7ec4aa1daa9` |
| C04 | Book page — playing | `9cf65f8ec11f41aeb0740e637ff40290` | `04-book-playing.png` | `06868cca63414d39a820828ab7b841e3` |
| C05 | Book page — chapters | `9bc60353d56147a6ac1db4f52967a612` | `05-book-scrolled.png` | `20c274b9bbb346e497ed293db369e30e` |
| C06 | Player | `aa6f623953434a4cab642aa14082db9c` | `06-player.png` | `cb04826bec0340559d80cd217982fe40` |
| C07 | Player — chapters menu | `6a627ad3af774c5eb92001529865ad06` | `06b-player-chapters.png` | `434860aecf1d4e0190d30e649ffeecca` |
| C08 | All — while playing | `556312e1368349c3a52d6433da3d7893` | `07-all-playing.png` | `865bd9561ae84c5484255e81ac796e31` |
| C09 | Not finished tab | `0306f61881e3440ba24b704c2acf3255` | `08-tab-not-finished.png` | `9e39e48668864cf6a54a68fcd6a11799` |
| C10 | Listened to tab | `cd234c9228404a12b486d744a88eb309` | `08-tab-listened-to.png` | `7c5eb46bd36e44978d399929ae817209` |
| C11 | Favourites tab | `4046128c9acb41e2ba72f1f82d76aed8` | `08-tab-favourites.png` | `6a905622ab1746b8bea4a05387bb9613` |
| C12 | Book context menu | `cd1bbdaf9545459b9f8e07fe9354e435` | `09-book-menu.png` | `0220e59bdb8d4301bfa841f933c475de` |
| C13 | Genre menu | `60e1efb5b46c4d34a00cd3cf567b2fcf` | `09b-genre-menu.png` | `7f2e2885076a420098e28133f59559b6` |
| C14 | Search | `8783dcf0d9864f939f97b0e21a78202a` | `10-search-empty.png` | `2198db356752435aa9687870d68ad2f1` |
| C15 | Search results | `91ecf40d60e74d909c9ac3a0c9975387` | `11-search-results.png` | `77018c78a0d14a659f2060bc258e722e` |
| C16 | Make — confirm | `d33e1b45667441779c990796444eaadb` | `12-confirm.png` | `15798b6909a94d3c853892b20664b917` |
| C17 | Make — choose a voice | `ed515a10403f4d9a958ef6c6bd775af1` | `14-voices.png` | `cd7430a3b6104c39b9c771d411d6996e` |
| C18 | Setup | `02b05f93b7ea488b8ee548ef235d0670` | `00-setup.png` | `1bc8657de713483a8a3929a4be6ed147` |
| C19 | Loading | `2e921eebdfa34b2fb14411dd5e40f87b` | `16-loading.png` | `7c105e3f88b54817843eac53a796fd2b` |

## Audiobookify iPhone — reading tracker (SwiftUI prototype)

Stitch: https://stitch.withgoogle.com/projects/669905091017754282

SwiftUI prototype built from the app's own components (`CoverArt`, `CoverBackdrop`, `ShelfBookCard`, glass buttons, `TabView` with search role), run in the simulator and screenshotted. Source: `../prototype/ReadingPrototype-iOS.swift.txt`. N05 is a real local notification.

| Id | Screen | Stitch screen | Capture | Editable design |
|---|---|---|---|---|
| N01 | Reading tab — today | `d5a12e1c04b64691a2202bcd5b5e6cec` | `proto-R01.png` | `674922fa0d8b4ec1a13266639c6f1f7a` |
| N02 | Streak | `933b0916cafe43d191bcdc25a5f09a77` | `proto-R02.png` | `dd47efea9e2140eea31e367fef62fbd3` |
| N03 | Log reading | `a00469e6c91d49bd9c91fb9196091a0e` | `proto-R03.png` | `7fbc88b9d9fc4aa2ae49097fdc1e3760` |
| N04 | Reminder set-up | `7e2a8aeb143b4e5185a1016b999ce9bc` | `proto-R04.png` | `a8cac4c4db874e329e1513cd79d2699e` |
| N05 | Reminder notification | `8b53abe92ebb4baca0a465e03e6d05bd` | `proto-R05.png` | `93ab08e5545244f4a29b3bb417a54552` |
| N06 | All — books in every form | `a0d00b30a8ee47d590ad5f956a975973` | `proto-R06.png` | `96da1e2d530e4506a0caa8ca99223acf` |
| N07 | Paper book page | `c4487c5542ec40febdc7c4c57d3679ef` | `proto-R07.png` | `d22fa553f063471399f7863e17e14bb7` |
| N08 | Paper book — passages and topics | `99d1b876186042ab9ef6e254dbb3e615` | `proto-R07b.png` | `d4df55cab5ce4ae2895525e3c5929d83` |
| N09 | Add a book | `5cfde8d5f3d44aa58bc199aec9ca8ff5` | `proto-R08.png` | `30e85789692344959cf14e09c3da7510` |
| N10 | Photograph a page | `fd4fa838d11348188f48d2c87d7b93f3` | `proto-R09.png` | `4e1049818fe7456bb3212d26bcb775d6` |
| N11 | Choose the lines | `9fd6310030e44533bf908f3b74f99123` | `proto-R10.png` | `7e90fc76ac414c8483dd0569c2a9fb54` |
| N12 | Save the passage | `c4593a48af5144cfa27b8a69b8914446` | `proto-R11.png` | `db6f5d0202d24ed18dc6712a369771af` |
| N13 | Topics | `19810368870f43b5b87c2ac877517657` | `proto-R12.png` | `845f398dab614346bd921f996553a600` |
| N14 | Topic page | `c9ef053091514b31b5e00a250609504b` | `proto-R13.png` | `ab90be319c4e42d2a26e5a9af57d48b9` |
| N15 | What I took from it | `a118dc8d9aaa4e4cb730d2967f1527f8` | `proto-R14.png` | `9474ebf1b92d4ee5864ba34647c5a909` |
| N16 | Look back | `9ab5eb8e99cf4d708eae9218dfd75e90` | `proto-R15.png` | `edd3904765e64434801ccc8f341e5fc9` |
| N17 | Your year | `e1ea30b5eaf2467781744ec4370481b2` | `proto-R16.png` | `000baf17ac234487b3257869d4f998ca` |

## Audiobookify Mac — current (app screenshots)

Stitch: https://stitch.withgoogle.com/projects/15877329651509232843

Real Mac app (this branch, debug build), window screenshots with the real iCloud library.

| Id | Screen | Stitch screen | Capture | Editable design |
|---|---|---|---|---|
| MC01 | Library and drop zone | `d435b65f842e47489b9c193e49075fb3` | `m01-drop.png` | `d3eeb7783253406585b6e2b04d94cdf6` |
| MC02 | Audiobook page | `f26265a16a8747e8b1c5b30efbef050e` | `m02-book.png` | `4d0f1adca9d94093b9f1d41f23a709a7` |
| MC03 | Chapter page | `3c9a697eb433402fa094c4333a0e7a89` | `m03-chapter.png` | `17ff885d71e74404a6ff4926b76e5290` |
| MC04 | Playing | `90dec75e72f6469da1b4a89a0d43df2f` | `m04-playing.png` | `39792c34169b445ebbf5d016f46ac955` |
| MC05 | Book ready to make | `099068ce020841179a3f9ec8939e9bd1` | `m05-book-ready.png` | `a58b42612ec14dfdaa6e45bb71429f00` |

## Audiobookify Mac — reading tracker (SwiftUI prototype)

Stitch: https://stitch.withgoogle.com/projects/11864097484225129962

SwiftUI prototype inside the real Mac app window (real sidebar style, real `NowPlayingBar`). Source: `../prototype/ReadingPrototype-Mac.swift.txt`. MN04 is the menu bar panel's content in a window: the status item itself was hidden by a full menu bar.

| Id | Screen | Stitch screen | Capture | Editable design |
|---|---|---|---|---|
| MN01 | Today | `0a278e2cb58049e49be80e0f52cdea46` | `proto-M01.png` | `f39a71dfe3d84ab9b69aae3335cdc856` |
| MN02 | Paper book | `4b085006d65d4405a586c9fc26a5b101` | `proto-M02.png` | `d3a576737cd848b4a1853ef899ab65d1` |
| MN03 | What I took from it | `8866f62bf99f4ff39fd3e609cd6c5e8d` | `proto-M03.png` | `aab449b5414442b6a2de844a55d959cb` |
| MN04 | Menu bar panel | `a5ecec97198545578aae69df8c334487` | `proto-M04.png` | `472a1ab67d1a46bf9990f280513f2bd5` |
| MN05 | Topic | `90dfc25348a84f98bfdf72704c00a00a` | `proto-M05.png` | `903f0100b2364143b0a72c50656d3fd2` |

# iOS Milestone 4 results: iCloud

## Done here (2026-09-29)

- **Team signing.** Team `TBW9DM524F` ("Marco Mruz", individual) now has:
  - app id `com.marcomruz.audiobookify` with iCloud container `iCloud.com.marcomruz.audiobookify`;
  - iOS and Mac team provisioning profiles;
  - this Mac ("MacBook Pro (2)") registered.
- **The Mac's move.** First signed launch moved `~/Music/Audiobookify` (3 books, 79 MB) into `~/Library/Mobile Documents/iCloud~com~marcomruz~audiobookify/Documents`:
  - identical to the backup at `~/Music/Audiobookify-backup-2026-09-29` (`diff -rq`);
  - names composed;
  - `brctl` reports the container "caught-up";
  - the move sentence was shown once (flag set).
- **Release.**
  - `packaging/build-release.sh` signs with "Apple Development: Marco Mruz", with both iCloud keys and the embedded profile.
  - `codesign --verify --deep --strict` passes.
  - The bundled converter converts under the hardened runtime.
  - Not notarised, so it runs only on Macs registered to the team.
- **Tests:** kit 203, iPhone app 47, Python 449, Mac checks all passed.

Not seen here: the Mac window (no screen-recording permission), and sync between two devices.

## To be checked on her devices

1. **Register her Mac.**
   - On her Mac, open System Information and copy the *Provisioning UDID* (Apple silicon) or *Hardware UUID*.
   - Add it at developer.apple.com › Devices, or let Xcode add it when building on her Mac.
   - Then run `packaging/build-release.sh`, so the profile includes her Mac.
2. **Sign in.** Both devices on her Apple ID, with iCloud Drive on (Settings › [name] › iCloud › iCloud Drive).
3. **The move.** Install the Mac app from `dist/Audiobookify.dmg`. Expected: "Your audiobooks are now in iCloud Drive, in the Audiobookify folder." once, and the books in Finder › iCloud Drive › Audiobookify.
4. **iPhone → Mac.** Make a short book on the iPhone. Expected: it appears on the Mac within about a minute, without any action.
5. **Mac → iPhone.** Make a book on the Mac. Expected: it appears on the iPhone as *In iCloud*. Play downloads it with progress; play again once it is here.
6. **Marks.** Favourite a book on the iPhone, and mark a chapter as listened to on the Mac. Expected: both show on both devices.
7. **Where I stopped.** Listen 2 minutes on the iPhone and pause. Open the same book on the Mac. Expected: "Continue" starts about 2 s before that place.
8. **Remove download.** Long-press a book, then *Remove download*. Expected: still listed as *In iCloud*; the space is freed.
9. **Offline.** Make a book in airplane mode on the iPhone, then turn networking back on. Expected: it appears on the Mac.
10. **Without iCloud.** Sign out of iCloud Drive on a spare device, or turn it off. Expected: "iCloud Drive is off, so your audiobooks are kept on this iPhone only." once, and books made there stay on the device.

| Check | Result |
|---|---|
| 3–10 | not yet checked |

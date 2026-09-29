# iOS Milestone 3 results: the iPhone app with a local library

## Checked here (simulator, iPhone 17e, iOS 26)

- First run fetched the Slovak voice: 63,201,294 bytes, the same as the Mac's copy.
- Library, confirm, book and player screens match the plan's layout. Screenshots came from the running app (library, confirm) and from `ScreenSnapshots` (book, player).
- A real book (`ukazka.md`) was opened, made with the real Slovak voice, and listed, in 6.7 s (`RealConversionTests`).
- Player (`PhonePlayerTests`, real audio):
  - a place is kept on pause and restored 2 s early by "Continue";
  - it is forgotten at the end of the book;
  - a missing file is a plain problem.
- Test counts: kit 168, iPhone app 29, Python 449, Mac app all passed.

Not checked here: tapping through the screens, because no tool here can tap the simulator.

## To be checked on the phone (iPhone 16 Pro Max)

1. Open `ios/Audiobookify/Audiobookify.xcodeproj` (run `xcodegen generate` in `ios/Audiobookify` first), select the iPhone, set the Team under Signing, and run.
2. **First run.** "Getting the Slovak voice ready" should show megabytes, over Wi-Fi.
3. **A Slovak book.** AirDrop `samples/slovak_classic.pdf` to the phone, open it in Audiobookify, and make it with the defaults. Note:
   - the minutes it takes;
   - that the screen stays on;
   - whether the phone gets warm.
4. **An English book.** Make `samples/alice.epub`. "Getting the voice ready" should appear first. Note whether the app is ended during a long sentence; this is the Milestone 2 memory question. If it is, note which chapter.
5. **Listening.** Play, then:
   - lock the phone, and use the Lock Screen controls and headphones;
   - pause, close the app from the app switcher, reopen it, and tap "Continue".
6. **Edge cases:**
   - **First run without a connection.** Turn on airplane mode, open the app, and wait for the plain message. Turn Wi-Fi on and tap "Try again". Then turn Wi-Fi off in the middle of the download. Expected: a plain message both times, and "Try again" works once there is a connection. The screen stays on while the voice downloads.
   - **A second book while one is being made.** Open another book and make it. Expected: the first keeps its progress, and the second says "Next to be made".
   - **Lock or leave mid-conversion.** Press the side button or go Home for a minute, then come back. Expected: the conversion continues where it was. It must not restart or fail. It does not run while locked; that comes in Milestone 5.
   - **Opening a book from Mail.** Open a book attached to an email with Audiobookify. Expected: no "Inbox" folder appears in Files › On My iPhone › Audiobookify.
   - **Problems over a sheet.** On the confirm screen, choose English with no connection and tap "Make the audiobook". Expected: the plain message shows over the confirm screen.
7. **Send back:**
   - minutes per book;
   - the peak memory from Xcode's memory gauge during the English book;
   - anything that looked wrong or confusing.

| | Result |
|---|---|
| Minutes, Slovak PDF | not yet measured |
| Minutes, Alice | not yet measured |
| Peak memory, Alice | not yet measured |
| Lock Screen, headphones, Continue | not yet checked |

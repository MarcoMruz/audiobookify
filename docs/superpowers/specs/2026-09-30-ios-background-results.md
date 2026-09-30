# Background conversion: results on Marco's iPhone (16 Pro Max), 2026-09-30

Measured with the app's `background` log over `devicectl --console`, on the book "Mastering API Architecture".

| Check | Result |
|---|---|
| Task accepted by iOS | Yes, "task running" within 20 ms of the request. No extra background mode needed. |
| Before the progress fixes | iOS ended the task about 60 s after the app left the screen, every time: progress stood still for 30–40 s. |
| After 1,000,000 units + 5 s heartbeat (`8f2caf0`, `0c4052d`) | 8 min in the background, not ended; real progress 0.48 % → 1.49 %. |
| Background speed | About 0.15 %/min against about 0.9 %/min in the app, so about 6× slower. Thermal 0–1, Low Power off. |
| Resume after the app is killed (`3430133`) | 1.9 % before the kill, 2.8 % one minute after the relaunch: carries on, no restart. |

Still to check by hand:
- the ready notice tap plays the book;
- the Lock Screen bar looks right;
- the paused notice after a stop from the system UI.

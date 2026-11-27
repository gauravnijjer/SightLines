SightLines, offline version
© Gaurav Singh Nijjer 2026 · gauravnijjer.com

Everything SightLines needs is inside this folder. It never connects to the internet.

TO START ON A MAC
For the wall, use "Start SightLines on the wall (Mac).command": full screen, camera allowed
automatically, and it reopens by itself if closed. To test in a normal Chrome window, use
"Start SightLines (Mac).command".
1. Double-click a Start file.
   The first time, macOS may block it because it was downloaded. If so:
   - On older macOS: right-click the file, choose Open, then Open again.
   - On newer macOS: open System Settings > Privacy & Security, scroll down,
     and click "Open Anyway" next to the SightLines message. Then double-click again.
   You only need to do this once per computer.
2. Chrome opens SightLines. Allow the camera when asked.
3. Keep the small Terminal window open while it runs. Closing it stops SightLines.

WHAT IS NEW (27 November)
- Views in rotation: on the phone, Views > "in the rotation". Tap a view to leave it out of auto rotate.
  Detection (W) is left out to begin with.
- The footer text can be changed (phone > Footer > text > set), and placed in any top or bottom corner
  or the middle of either edge.
- 132 new whole sentences for brightness only, listed in SENTENCES.txt, chosen by what the brightness
  shows: one person or many, a crowd, movement or stillness, staying long, near or far.

PHONE REMOTE
Control everything from a phone: views, auto rotate, look, colour, words (size, place, timing),
the footer (left, middle or right, its size), camera framing (zoom and move the picture), data,
every panel setting, and the wall and Mac themselves (reload, restart, shut down).
- The Mac and the phone only need to be on the same Wi-Fi or router. No internet is needed.
- The Start files print the phone link in the Terminal window. You can also show it on the wall
  with a QR code: panel (S) > Phone remote > "show link and QR on the wall", or "link on wall"
  on the phone. Turn it off again once your phone has the link.
- The PIN is in REMOTE-PIN.txt in this folder (2026 to begin with). Change the number, save the
  file, and the new PIN works at once.
- Settings changed on the phone or in the panel are saved in saved-settings.json in this folder,
  so the wall comes back the same after a restart, in any browser.
- If macOS asks whether python3 or ruby may accept incoming network connections, click Allow.

THE MAC BEHIND THE WALL: STARTING BY ITSELF (do this once)
1. Keep this folder where it will stay. If you move it later, redo step 3.
2. Copy your current look across: double-click "Start SightLines (Mac).command" once, wait for
   the wall to appear, then close the Terminal window. (Your settings so far live in your everyday
   Chrome; this saves them into the folder, where the wall will find them.)
3. Open the "Mac autostart" folder and double-click "Turn on autostart.command"
   (the first time: right-click > Open, or "Open Anyway" in Privacy & Security).
   If the Mac asks whether Terminal may control System Events, click OK.
4. In System Settings:
   - Users & Groups > Automatically log in as: your user. Keep your password.
     If it is greyed out, turn FileVault off in Privacy & Security first.
   - Energy: turn on "Start up automatically after a power failure" and
     "Prevent automatic sleeping when the display is off".
   - Lock Screen: screen saver, display off and "require password" set to Never.
   - Notifications: Do Not Disturb on. Software Update: automatic updates off for the festival.
   - Optional, for an easy link: General > Sharing > Local hostname: sightlines.
     The phone link then becomes http://sightlines.local:8765/remote
5. Connect the Mac to the router, by cable if it reaches (steadiest), or join its Wi-Fi once.
6. Restart the Mac. SightLines should come up full screen on the wall by itself.
7. On your phone, join the router's Wi-Fi, open the link, enter the PIN. Try "shut down Mac" once
   while you are there: the first time, the Mac may ask on screen to allow it.

SAFARI OR CHROME ON THE WALL
The wall opens in Safari. To use Chrome instead, open WALL-BROWSER.txt, change safari to chrome,
save, and restart the Mac (or "restart wall" on the phone).
Safari needs three things allowed once, on the Mac behind the wall:
- The camera: when Safari asks, click Allow. Then Safari > Settings > Websites > Camera:
  set localhost to Allow, so it never asks again.
- Full screen: System Settings > Privacy & Security > Accessibility: turn Terminal on.
- When macOS asks to let Terminal control Safari or System Events: click OK.
If tracking cannot run in the Mac's version of Safari, SightLines says so in the status line (S)
and carries on with brightness. Chrome is the fallback in that case.

On the wall, SightLines runs full screen (in Chrome, a separate copy from your everyday Chrome).
If it is closed or crashes it opens again a few seconds later. To really stop it, double-click
"Stop SightLines (Mac).command", or "stop wall" on the phone. "Turn off autostart.command" stops it
starting at login.

PEOPLE ONLY
The pose model outlines each body it finds. With "show only people" on (H, or the panel's Look
section) the views draw only those outlines, so furniture, walls and other objects disappear.
If tracking is off, the difference from the empty room is used instead (press B to relearn it).

ROOM BEHIND PEOPLE
With people only on, some views (pixels, hex, dots, binary, dither, ascii to begin with) keep the room
on the wall as a still picture, and only the body changes. The panel section "Room behind people"
sets how bright the room is and which views show it.

PEOPLE TRACKING
SightLines finds people with the MediaPipe pose model, which runs on this computer.
The small PEOPLE count in the top right comes from it. If the model cannot start,
SightLines carries on using brightness only, the same as before.
If tracking misbehaves on a laptop, open the panel (S) and tick "use CPU, not GPU".

CORNER PINNING
If the projector is not square to the wall, press M. Four circles appear on the corners.
Drag each one onto the matching corner of the wall. Click a circle and use the arrow keys
for fine moves. Press M again to finish. The corners are remembered.
"reset corners" in the panel puts them back.

DAILY RECORD
At closing time (21:00 unless changed in the panel) SightLines saves the day's record as a
spreadsheet file, sightlines-YYYY-MM-DD.csv, into the Downloads folder. It opens in Excel,
Numbers or Google Sheets. Chrome may ask once to allow automatic downloads: choose Allow.
If the laptop was off at closing time, the day is saved the next time SightLines starts.
"export today now" in the panel saves it at any moment.

SENTENCES THAT FOLLOW MOVEMENT
With people tracking on, the machine reads 135 different things from the body and says them as
they happen. READINGS.txt lists every one, with its sentences. It reads:
- the room: someone walking past without stopping, stopping in front of it, arriving, leaving
- the body, arms and head: a wave, arms crossed, hands on hips, a hand rising into view, a tilt
- groups: "I see three of you standing", two people looking at each other, standing the same way
- the visit so far: standing closer than when they arrived, growing still, a hand that has not moved
With several people there, readings about one person begin "Closest to me". When no one is
there it waits, and says so, at a slower pace.
This version tracks the body only. The face and hand models have been removed.

CROWDS
The pose model follows a few people well and loses people in a crowd. Past 10 people, or when half
of the picture is covered by people, SightLines switches to brightness on its own and says so
("I see so many of you. I can no longer tell you apart."). It keeps counting in the background and
goes back to tracking once the crowd has thinned for five seconds. The limits are in the panel
under People tracking. The "picture covered" measure compares with the empty room, so press B with
nobody in front of the camera when you set up.

INVERSE
N, or "inverse: black on white" in the panel's Look section, turns the whole wall to black visuals
on white, words and data included.

AT THE VENUE
- Press F for fullscreen and S for the settings panel.
- Press B once with nobody in front of the camera.
- A soft light on the area where people stand helps the people tracking.

KEYS
1 to 0 and Q to P          the 20 views
S  settings panel          A  auto rotate on or off
C  colour mode             L  words on or off
D  data on or off          K  people tracking
F  fullscreen              B  relearn the empty room
M  corner pinning (drag the four corners, arrow keys nudge, Shift for bigger steps)
H  people only: the views show only people, the rest of the room goes dark
N  inverse: black on white
G  show what it sees: the points it finds on each body, L and R at the wrists,
   and the readings that are on right now. For testing; press G again to hide it.
With the panel open, drag the words or the data box on the wall to move them,
or drag one of their corner squares to resize them.
Instruction words and pop-up messages are hidden on the wall. Tick "show instruction words"
in the panel (Look) if you want them while setting up.

Keep the folder together. The lib folder holds the engine, the body model, p5.js and the font.

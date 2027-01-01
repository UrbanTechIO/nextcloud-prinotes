# Changelog

All notable changes to PriNotes are documented here.

## [1.2.15] – 2027-01-01

Nextcloud app only (server). The Android app stays at 1.2.13.

### Fixed
- A note could be given a tag that belongs to another user, by sending that tag's number, which then showed the other user's tag name and colour. Notes now only take and show their owner's tags.

## [1.2.14] – 2027-01-01

Nextcloud app only (web and server). The Android app stays at 1.2.13.

### Fixed
- **Users who are not Nextcloud administrators could not use To-Do, notebooks, tags, reminders, settings or sharing** ([#7](https://github.com/UrbanTechIO/nextcloud-prinotes/issues/7)). The server refused them with error 403: a new to-do or notebook did not appear, or was gone after a reload. Notes worked. Nextcloud did not read the permission written on one line in those parts of the app. This affected the web app, and the Android app when signed in as such a user. Updating the Nextcloud app is enough.

Thanks to @Loogosh for the clear report and analysis.

## [1.2.13] – 2026-12-18

Android app only. The Nextcloud app stays at 1.2.9.

### Fixed
- **The screen showed only half of the app until it was closed and opened again.** After leaving PriNotes while the keyboard was open (for example pressing Home or switching apps), the lists, the missed tasks card and the + button could stay squeezed into the top half of the screen, as if the keyboard were still there. The app now takes the screen's real size again as soon as it is back in front. It also applies to the small window of the Money widget.

## [1.2.12] – 2026-12-15

Android app only. The Nextcloud app stays at 1.2.9.

### Changed
- **The round check on a task with steps.** When a task has two or more unfinished steps, tapping its circle no longer finishes the whole task. It opens the steps inside the task card, each with its own circle, so you tick them one by one. Tapping the circle again closes the steps.
  - Ticking the last step finishes the whole task.
  - With one unfinished step left, the circle works like on any task: it finishes the task and ticks that step.
  - Tapping the circle of a finished task puts it back among the unfinished tasks, and its steps stay ticked. Unticking a step of a finished task does the same.
  - This works the same in the missed tasks card (its steps open inside that card) and in the task details, where the check shows a short hint while steps are open.
  - On the home-screen To-Do widget, the check on a task with several unfinished steps opens PriNotes on that task with its steps open, instead of finishing it.
  - Tasks without steps, the *mark finished* button for several selected tasks, and the Done button on a reminder notification work as before.

## [1.2.11] – 2026-12-10

Android app only. The Nextcloud app stays at 1.2.9.

### Fixed
- **Servers with a self-signed certificate, or one from your own authority, could not be connected** ([#1](https://github.com/UrbanTechIO/nextcloud-prinotes/issues/1)), even with the certificate installed on the phone. The app now shows the certificate and its SHA-256 fingerprint and asks *Trust this certificate?* Only that one certificate is accepted, only for that server. If the certificate is renewed, enter the app password again (Settings, Account, *Update app password*) to trust the new one.
- A space or new line pasted along with the app password no longer makes the connection fail.

### Added
- A show/hide button on the app password fields.

### Changed
- When connecting fails, the app says why: untrusted certificate, wrong username or password, PriNotes not found at the address, server name not found, server unreachable, no answer in time, or too many attempts. Before, every failure showed the same message.

## [1.2.10] – 2026-12-03

Android app only. The Nextcloud app stays at 1.2.9.

### Added
- **Guided tour.** The first time you open a page, the screen dims except for one button at a time, and a bubble explains it (Skip tour, dots, Next). Each tour shows once. It covers:
  - **Notes:** new note, opening and selecting notes, the missed tasks card, side menu, search, grid or list, sync, and the ⋮ menu.
  - **Editor:** title, write or draw, formatting, adding to a note, tags, saving and note options.
  - **Attach:** picture, camera, voice note, scanning text, Money block.
  - **Drawing:** pen, eraser, colour, undo and clear.
  - **Money block:** name and currency, Speak, Take or Add, the balance, and a tip about the Money widget.
  - **To-Do:** new task, finishing and starring, task details, finished tasks, lists and sync, with a tip about the To-Do widget.
  - **Task details:** steps, due date, reminder, repeat, category and note.
  - **Settings:** the five tabs.
- People updating from an earlier version only get the tours for newer parts (attach, drawing, Money block, task details, Settings, missed tasks card).
- **Settings, About, Replay app tour** shows all the tips again.

### Changed
- The Settings tabs share the screen width, so all five are always in view (About could sit off the edge before).

## [1.2.9] – 2026-12-03

Web app and Android app. Needs the Nextcloud app update for Money blocks on the web.

### Added
- **Money block.** Attach, then Money, adds a small cash book to a note: a name, a currency and a starting amount. Take money out or add money in, each line with a description and a date. The block shows the balance, the last five lines and *Show all*. Lines can be edited or deleted. Note cards show the block's name and balance. Works on Android and on the web; the app does all the sums.
- **Speak to a Money block (Android).** The mic on the block lets you say a line, for example "I took 245 dollars for fuel". The phone's own AI (Gemini Nano, on phones that have it) turns it into a line; you always check it before it is saved, and the amount is compared with the words you said. English only, works offline once the model is on the phone. The first use downloads the model, with a progress bar.
- **Money widget (Android).** A slim one-row home-screen widget for one Money block: name and balance (can be hidden), a mic and a +. The mic and + open a small window over the home screen, so you can add a line without opening PriNotes or typing the PIN. Tapping the name opens the note (with the PIN). Blocks in locked, hidden or trashed notes are never offered.
- **Missed tasks card (Android).** Tasks whose due date has passed show as one glowing card at the top of the Notes and To-Do pages. Swipe it for the next one; dots show how many there are. The circle finishes the task, a tap on the card opens it. It can be switched off in Settings, Tasks.
- **New backgrounds (Android).** Midnight, Lavender, Coffee, Dot grid, Glowing dots, Bokeh, Blue bokeh, Rain on glass and City lights. Settings shows one short row; *See all* opens a gallery in groups (Colour, Pattern, Lights, Your photo) where a tap tries the background straight away.

### Changed
- **Settings are in tabs:** Account, Security, Tasks, Look and About.
- **Glass cards look frosted on every background.** Notes and tasks blur what is behind them (one shared blur, so lists stay smooth), have a light frosted veil, and take a dark shade of the chosen background or photo. Notes with their own colour keep it.
- The card and header sliders are now *transparency*: 0% is solid, higher shows more of the background.
- The whole strip on the left of a task, top to bottom, ticks it off, not only the small circle.

### Fixed
- *All tasks* showed only tasks finished in the last week. It now shows every finished task from all categories.
- In Liquid Glass the cards never became solid, whatever the slider said.
- A note left open in the app no longer overwrites a line added from the Money widget in the meantime.

## [1.2.8] – 2026-11-23

Web app and Android app. Needs the Nextcloud app update (new recording storage and a changed reminder setting).

### Added
- **Voice notes.** Attach, then Voice, records a voice note and puts it in the note at the cursor. Add as many as you like, between your text.
  - The recorder shows live sound waves while you speak, with Pause, Cancel and Add to note. It stops by itself after 30 minutes.
  - In the note a recording is a player: play and pause, its sound waves with the played part coloured (tap or drag the waves to jump), a name you can change (tap it), its length, and a remove button. Only one plays at a time.
  - **Hold a recording and drag it** up or down to move it between lines (Android and web). On the web a line shows where it will land.
  - Works offline: recordings are kept on the phone and upload when there is a connection. Recordings made elsewhere download on their own, or with the Download button.
  - The audio is stored as files in your own Nextcloud Files, in `PriNotes/voice`. A daily job removes recordings no note uses any more (only ones older than two days).
  - **Web:** the same players, and a microphone button on the toolbar records in the browser.
  - Recordings made before the sound waves existed show a flat row of bars.
- **Scan text with the camera (Android).** Attach, then Scan, turns the bottom half of the screen into a camera.
  - **Live:** point at printed text and each new line floats up into the note. A line is added only after it was read the same way three times in a row, and only text inside the frame is read.
  - **Snap:** take one photo, check or edit the text it found, then Insert. The photo is not kept.
  - Reads Latin text only (no Arabic). Works offline.

### Changed
- **To-Do reminders come from PriNotes only.** The extra Nextcloud notification is now off unless you turn it on (Settings, Reminders, *Also notify through Nextcloud*). Other Nextcloud notifications are not affected. The server setting was renamed (`todo_nextcloud_reminders`), so an old saved choice no longer counts.
- A reminder set on the web or on another phone now gets its alarm on the phone right after the next sync, not up to 15 minutes later.
- Pictures from the camera and gallery are shrunk to at most 1600 pixels when added, so notes stay small and quick.
- The side menu in Frosted Glass is lighter to draw, so it opens smoother.

### Fixed
- Portrait pictures were stretched into a wide frame. They keep their own shape now.
- Pictures: the resize handles and the red delete button only worked on their inner half, and touching a picture opened the keyboard. Both work properly now, and a selected picture stays selected until you tap outside.
- Pictures were slow to appear because the full photo was decoded again on every touch.
- The side menu could lag right after opening the app.
- Web: playing a recording failed with "Could not play" because Nextcloud blocks sound from temporary browser addresses. It now plays straight from the server.

## [1.2.7] – 2026-11-19

Web app and Android app.

### Added
- **Trash count.** The number of notes in the trash is shown next to Trash in the web side menu, and as a badge on the Trash icon in the Android sidebars (Notes and To-Do). Nothing is shown when the trash is empty. It updates when you trash, restore or permanently delete a note.

## [1.2.6] – 2026-11-19

Web app and Android app. The Nextcloud app (store) version moves from 1.2.3 to 1.2.6 and now also carries the reminder switch from 1.2.5.

### Added
- **Web: drawing with real lines.** The ✎ button on the editor toolbar now draws freehand on the page, with pen, eraser, colour, size, Undo, Clear and Done. Drawings are saved as the same lines the phone saves, so a drawing made on either side opens and edits on the other. Before, the web drew a picture that was pasted into the note.
- **Web: drawings from the phone are shown.** They were hidden by the editor and were wiped when a note was saved on the web. They now show, scroll with the text, and survive saving.
- **Web: font size and text style pickers** match the phone: sizes 12, 15, 18, 22 and 28, labelled boxes in the same height as the other toolbar buttons, and the theme's colours.
- **Android: the pen starts white on a dark theme** (and black on a light one) instead of always black.
- The note records the page width the drawing was made on (`strokesWidth`), so the web can place the drawing correctly.

### Changed
- Ink that cannot be seen on the page's own colours (white on a light page, black on a dark one) is shown in the page's text colour on the web. The saved colour is not changed.
- Web: the pen starts in the page's text colour, so a stroke is visible on the dark and the light theme.

### Fixed
- Text sizes written on the phone ("28") did nothing in the web, and sizes set on the web ("28px") did not show on the phone. Both apps now read and write the same form.
- Server: the "Also notify through Nextcloud" switch from the Android app (1.2.5) now takes effect.

## [1.2.5] – 2026-11-17

Android app. The Nextcloud app (web) store version stays at 1.2.3; the reminder switch below needs a matching Nextcloud app update, which comes with the next web release.

### Added
- **Update check.** PriNotes looks for a newer release on GitHub each time it starts, and offers it with the release notes. Settings → Updates → **Check for updates** does the same on demand. Tap **Download and install** and Android's installer takes it from there (Android asks once to allow PriNotes to install apps). "Later" is remembered for that version.
- **New sidebars** for notes and To-Do: a Notes / To-Do switch at the top, Today / Important / Planned / All tasks as tiles with counts, categories as plain one-line rows (sub-categories fold under their parent), tags as chips, and a bottom bar with Archive, Trash, Settings and Lock. Long-press a category, notebook or tag for Edit, Add sub-category or Delete. The width follows the screen (80%, between 272 and 320 dp), and on short screens the bottom bar scrolls with the list.
- **Reminders from PriNotes only.** Settings → Reminders → *Also notify through Nextcloud*. To-Do reminders always come from PriNotes itself; turn the switch off to stop the extra notification in the Nextcloud app (takes effect once the Nextcloud app is updated).

### Changed
- Tapping a reminder notification opens the To-Do page on that task's category.

### Fixed
- Tapping a task in the home-screen widget opened the notes list instead of To-Do, especially when the app was locked. It now opens the To-Do page on the task's category, also after unlocking with a fingerprint or PIN.

## [1.2.4] – 2026-11-15

Android app only. The Nextcloud app (web) stays at 1.2.3.

### Added
- **Backgrounds for the glass themes:** seven built-in backgrounds and "Add photo" for your own picture (Settings → Appearance → Background).
- **Widget transparency:** a "Background opacity" slider in the To-Do widget settings (tap the widget title).
- **To-Do remembers the last list.** Tapping To-Do opens the list you left it on, also after closing the app.
- A 📝 mark on a task that has a note, next to its due date and reminder.
- The phone vibrates when you select the first note.
- The sidebar now follows the theme: the same frosted pane as the header in Frosted Glass, a floating glass panel in Liquid Glass, with a see-through account header.

### Changed
- The plus button in Frosted Glass looks exactly like the header and follows the same opacity slider.
- Note cards in landscape are no longer huge: they are at most 240 wide, so landscape shows more columns.
- Settings shows the real app version.
- Glass themes use much less memory: note and To-Do cards no longer run a blur each (about 600 MB of graphics memory before, against 284 MB in Classic). Android had been closing the app in the background for low memory.

### Fixed
- Leaving a note with the phone's back button or gesture did not save it.
- Back with notes selected closed the app instead of clearing the selection.
- "Move to trash" in a note's menu did nothing: the confirmation never appeared, and on short screens the row was cut off. The menu now scrolls.
- The header sat under the status bar on phones that show one (issue #4). The app now checks whether the status bar is visible: header below it when shown, at the top when hidden.
- The Classic theme header was not at the top on phones that hide the status bar.
- Opening Settings or going back drew the old and new screen on top of each other in the glass themes.
- The sidebar menus could not scroll in landscape.

## [1.2.3] – 2026-11-07

### Added
- **Undo and Redo** buttons in the note editor (web and Android). They step through typing, deleting, formatting and added or removed images. Android keeps 100 steps and the web 200; edits typed within about half a second merge into one step.
- **Save on an interval instead of on every edit.** A note is saved at most 60 seconds after its first unsaved change, and right away when you leave the editor, the app goes to the background, or the browser tab is hidden or closed. The editor shows "Unsaved" or "Saved", and has a Save now button (Ctrl+S on the web).
- A note that ends up identical to its last saved version (for example text typed and then undone) is not rewritten, so its modified time and its place in the list do not change.

- **Android: Theme setting** with Classic (default), Frosted Glass and Liquid Glass. The glass themes apply to notes, To-Do, the side menus and Settings, with sliders for header and card opacity.
- **Android: backgrounds for the glass themes.** Seven built-in backgrounds (Aurora, Sunset, Forest, Ocean, Rose, Ember, Graphite) and "Add photo" to use your own picture.
- Android: the search bar is now an icon in the header that slides open over the other icons.
- Android: new app icon.

### Changed
- Android: Settings now shows the real app version.

### Fixed
- Android: opening Settings or going back drew the old and new screen on top of each other for a moment in the glass themes.
- Android: the release build could crash at start-up (reminder boot receiver, minified build).
- Sync: when the server could not read To-Do data, `/api/sync/pull` returned an empty category list, which made the Android app delete all its local categories. It now returns `null` ("unknown") and clients keep what they have.
- Sync: a task added to a category that was created offline was filed under Inbox. The push now carries the new category's `clientId` and the server maps it to the created category.

## [1.2.1] – 2026-11-07

### Added
- **To-Do lists** (web and Android), in the side menu above Trash. Categories with sub-categories, smart lists (Today, Important, Planned, All tasks), due dates, reminders, repeating tasks (daily, weekdays, weekly, monthly, yearly), steps, notes and a star for important tasks. Finished tasks collapse into a "Finished" group under the same category.
- To-Dos use the same sync as notes (`/api/sync/pull` and `/api/sync/push`), so web and phone stay in step. The server creates the next occurrence of a repeating task when it is completed.
- Reminders: Nextcloud notification from a background job (every minute), and local alarms with Done / Snooze actions on Android.
- Android home-screen widgets (medium and large) that show to-dos from any mix of lists, let you tick tasks and add new ones.
- Android: bulk select (long-press), bulk finish and bulk delete with Undo, and a compact "Add a task" bar like Microsoft To-Do.

### Changed
- Database: two new tables, `prinotes_todo_lists` and `prinotes_todos` (additive migration; existing notes are untouched).

### Fixed
- Check circles in the To-Do list were stretched into ovals by Nextcloud's default button sizing.

## [1.1.3] – 2026-10-11

### Fixed
- Sharing a note failed with HTTP 500 on PostgreSQL (`null value in column "share_type"`). `Share::$shareType` defaulted to `'user'`, so Nextcloud's `Entity::setter()` treated `setShareType('user')` as unchanged and left the column out of the INSERT. Defaults are now `null` so the value is always written. (#2)

## [1.0.3] – 2026-08-10

### Fixed
- App store release signing used the wrong RSA padding scheme (PKCS1v15 instead of PSS with SHA-1 digest / SHA-512 MGF1, salt length 0), causing every published release to fail Nextcloud's code signature check with `InvalidSignatureException: Signature could not get verified.`. Releases are now signed correctly.

## [1.0.0] – 2026-05-13

### Added
- Rich block editor: paragraphs, headings (H1–H3), lists, checklists, code blocks, quotes, dividers
- Full-canvas freehand drawing support with undo/redo
- Image attachments with inline resize and rotate
- Notebooks with colour coding and drag-to-reorder
- Tags with colour labels; multi-tag support per note
- Pin notes to top of list
- Per-note colour theming
- Full-text search (title, preview, content)
- Archive and Trash with restore and permanent delete
- Per-note PIN lock (content hidden from search and previews when locked)
- App-wide PIN lock + biometric unlock (Android)
- Hidden notes vault — notes revealed only by typing a secret vault password in search
- Android offline-first client with automatic background sync (every 60 s)
- Grid and list view with persistent preference
- Dark / light / system theme (web + Android)
- Nextcloud 25–33 compatibility

# AmpBench manual

How to use the app: the window, the keyboard, recording, pieces, edits, the Presets area, the devices, the tuner and
AI Sound. The Mac app is described here; the [Linux app](../linux/README.md) has the same areas. For the Bluetooth
protocol see [PROTOCOL.md](PROTOCOL.md), for building and testing [DEVELOPMENT.md](DEVELOPMENT.md), for decisions
and device findings [STUDIO.md](STUDIO.md).

The UI is English by default and German when the system language is German; the menu "Language" switches it. This
manual quotes the English labels.

- [The window](#the-window)
- [Keyboard](#keyboard)
- [Where things are](#where-things-are)
- [Recording](#recording): [sound of a take](#every-take-knows-its-sound), [pieces](#pieces-and-songs),
  [safety](#recording-safety), [click](#feedback-and-the-click), [bars](#bars), [timing](#timing-of-click-and-bars),
  [audio quality](#audio-quality), [edits](#edits), [retro recording](#retro-recording)
- [The area Presets](#the-area-presets), [the library](#the-library), [Devices](#devices), [AI Sound](#ai-sound)
- [The area Tuner](#the-area-tuner)

## The window

AmpBench only records from a USB device with "Spark" in its name. Without one it records nothing: no microphone, no
other input and no automatic fallback. Pulling the cable closes the input, and plugging it back in starts nothing by
itself. For the [click calibration](#calibrating-with-the-microphone) it listens to the Mac's own microphone for a few
seconds, only when you start it; nothing of that is recorded.

- The **deck** stays on top: the record key with the display, the level, the Spark module (USB input, output, retro,
  and the lamp "BT" for the amp's Bluetooth) and the click.
- Below it the toolbar's tabs, or `⇧⌘1` to `⇧⌘5`, choose the **area**: **Record** (waveform, transport,
  library, pieces, statistics), **Presets** (the amp's slots, the presets on the Mac and the editor) or
  **Tuner** or **Metronome**.
- A running recording continues when the window closes. The Dock icon then shows REC and brings the window back.
- **Bluetooth**: on its very first start AmpBench does not look for the amp; it connects when the area Presets or
  Tuner first shows. Once it has been connected to a device, it looks for the amp as soon as it starts, whichever
  area shows. The key "Connect" at the foot of the presets' sidebar, a click on the lamp "BT" or
  "Amp → Connect to the amp" connect by hand. "Disconnect" lets the Spark app on the phone take the amp again,
  because the amp takes only one control connection; it holds until the next start.
- **Bluetooth off**: when the computer's Bluetooth is off, or AmpBench may not use it, a strip on top of the window
  says so, with a key to the Bluetooth settings (or to Privacy & Security). It goes away by itself once Bluetooth
  is on, and AmpBench then connects.
- **Several devices**: Spark MINI, Spark NEO and REACTOR 50 (see [Devices](#devices)). The first section of the
  presets' sidebar, **Device**, chooses one; its lamp is green when connected, amber when nearby and dark when not
  there.

## Keyboard

Single keys act only in the area Record, `R` and `Space` in every area, and `↩` and `Esc` in the library. None of them acts while you type in a text
field, and only `⌫` removes anything, only to the Trash, undoably. `⌘/` shows every shortcut.

| Key | Where | Action |
|---|---|---|
| `R` | all | Start or stop recording, also "Again" |
| `Space` | all | Play or pause. During a recording it stops it and plays the new take right away, during the count-in it cancels. In the areas Metronome and Timing it starts and stops the metronome or live timing |
| `⇧⌘1` / `⇧⌘2` / `⇧⌘3` / `⇧⌘4` / `⇧⌘5` | all | Area Record / Presets / Tuner / Metronome / Timing |
| `⌃⌘M` | all | Start or stop the metronome |
| `⌘Z` / `⇧⌘Z` | all | Undo / redo, in the area in front |
| `⌘S` | all | Save the preset in the editor on the Mac |
| `⌘1` – `⌘4` | all | Play slot 1 to 4 on the amp, while connected |
| `⌘E` / `⌘⌫` / `⇧⌘R` | all | Rename / to the Trash / show in Finder: the take in Record, the preset in Presets |
| `⌘F` | Record | Search the recordings |
| `L` | Record | Loop: first press sets A, second sets B, third removes it |
| `M` | Record | Marker, also during a recording |
| `K` | Record | Keep the take |
| `⌫` | Record | Discard the selected takes: they go to the Trash, the next take is in focus, and `⌘Z` brings them back. Not while recording |
| `←` `→` | Record | Jump 5 seconds, with `⇧` 1 second |
| `-` `+` / `0` | Record | Slower or faster / reset tempo and pitch |
| `1` – `5` / `F` | Record | Rate / favorite |
| `B` | Record | Switch take while comparing |
| `N` / `T` | Record | Click on or off, heard only while playing or recording / tap tempo |
| `G` | Record | Save the retro buffer ("That was good") |
| `Esc` | Record | Leave a text field |
| `⌘N` / `⇧⌘N` / `⌘D` | Presets | New preset / from a template / duplicate |
| `⌘L` / `⌘F` | Presets | Open or close the library / open it at its search |
| `↩` / `⌘↩` | Library | Hear the selected sound on the amp / open it in the editor |
| `⌘K` / `⇧⌘F` / `⌘T` | Library | To listen on or off / favorite on or off / add a tag, for every selected sound |
| `⌘G` / `Esc` | Library | Next grouping / close the library |
| `⇧⌘S` | Presets | Save under a new name |
| `⌥⌘1` – `⌥⌘4` | Presets | Save to slot 1 to 4 (asks first, backs up the slot, reads it back) |
| `⌘B` / `⇧⌘L` / `⌘R` | Presets | Compare with the saved state / live changes on or off / read the amp again |
| `⌃1` – `⌃7` / `⌃0` | Presets | Choose a unit of the chain / switch it on or off |
| arrows | Presets | Turn the focused knob, `⇧` for big steps |
| `⌘T` | Tuner | Needle or strobe |
| `⌘↑` / `⌘↓` / `⌘0` | Tuner | Concert pitch A4 0.1 Hz up / down / back to 440 Hz |
| `⌃1` – `⌃6` | Tuner | Tuning: Standard, Drop D, DADGAD, Open G, half a step down, chromatic |
| `⌘T` | Metronome | Tap the tempo |
| `⌘↑` / `⌘↓` | Metronome | 1 BPM faster / slower; with `⇧` 10 BPM |

On a device with more slots, `⌘1` – `⌘8` and `⌥⌘1` – `⌥⌘8` reach all of them. The list is
`Sources/SparkCore/StudioKeymap.swift`, and its tests make sure that no key does two things in one area.

## Where things are

Folder and file names on disk are English and the same in both languages. Names from versions before 1.0 (`Aufnahmen`, `Bibliothek.json` and the like) are renamed once at the first start; existing take files keep their names.

```
~/Music/AmpBench/
  Recordings/              The recordings folder.
    *.wav                  Recordings. They are the originals and are never rewritten.
    Library.json           Metadata: names, ratings, tags, notes, takes, markers, edits, pieces. Plain, readable JSON.
    Library.backup.json    The previous version of that file.
    Exports/               Default folder for exports. It is not part of the library.
    .waveforms/            Waveform cache. Safe to delete, it is rebuilt when needed.
    .presets/<take id>.json The sound each take was recorded with, as a preset file.
    .recording-in-progress.json  Exists only during a recording, for crash recovery.
  Presets/
    *.json                 Presets on the Mac, one readable JSON file each, the backups of overwritten slots,
                           and sound recipes written by hand or by an AI assistant (see AI Sound).
~/Library/Application Support/AmpBench/
  store-state.json         What was in step after the last sync of the sound store. No sound, no key.
```

The sound store's key and a server password are in the keychain; where the store is, is in the app's preferences.

**At the first start** AmpBench takes over the folders of the former apps, `~/Music/Spark Recorder` and
`~/Music/Spark Presets`, by copying them. On APFS the copy is instant and takes no space until a file changes. The old
folders stay exactly as they were and are never deleted. If Spark Recorder still runs, AmpBench says so and waits
until the next start, so no recording can be split between two folders. AmpBench also takes over the former apps'
settings, such as input and click. A library from before AmpBench keeps a copy of its file as
`Library.before-schema-2.from-1.json` before it is first saved in the new format, which older versions only open
read-only.

Files placed in the recordings folder are picked up on the next start or with "Check folder". Files renamed in the
Finder keep their metadata. A missing file keeps its entry and is marked. Older recordings are adopted unchanged, with
no gain and with an unknown source, because what happened to them before is not known. Presets placed in the presets
folder show up when the window comes to the front.

## Recording

![Area Record](pictures/record-dark.png)

### Every take knows its sound

When a recording starts while the amp is connected, the take keeps what the amp plays: the preset in the editor when
it plays live, a tried-out preset, or the stored slot. It is read from memory, never asked of the amp, so nothing can
delay a recording, and a failing Bluetooth connection cannot end one. The inspector shows "Sound: Crunch, slot 2".
"To the amp" plays it on the amp's temporary place, never in a slot, and "Open in editor" opens it as a new preset to
save. Takes recorded with the same sound share its fingerprint, the SHA-256 of the effect chain.

**One tempo.** Opening a preset sets the click to its tempo. Changing the click by hand asks whether the preset should
get the new tempo too, with a key in the message; nothing is written into a preset without that.

### Pieces and songs

A piece is a song or an exercise. It collects its takes and its practice time, which counts discarded takes too, and
it knows what it takes to play it: artist, tempo ("To metronome" sets the click to it), key, notes, a sound, and
parts such as intro, verse and solo, each with its own sound. "Play" plays a sound on the amp's temporary place. The
dot in front of a piece chooses it for new recordings.

![Pieces with their parts](pictures/pieces-dark.png)

### Recording safety

- The input runs on its own AUHAL unit. The realtime code is in C (`Sources/CSparkRT`) and does not lock, allocate or
  block. Playback, analysis and the UI have no way to stall it.
- Audio is written continuously. If the app crashes, the next start repairs the file's header and adds the take, with
  its markers and its sound. Repair only changes size fields in the header, and the audio bytes stay as they were. A
  file that cannot be repaired stays where it is and gets reported.
- A lost device or a sample rate changed by another app ends the recording safely and keeps what was recorded. If the
  input just stops delivering, the app warns but keeps the file open, in case the device returns.
- Recordings stop safely when the disk is nearly full and just below the 4 GB limit of the WAV format.
- Only one app at a time uses the recordings library. Started a second time, AmpBench leaves it alone and says so.

### Feedback and the click

Whether the amp's USB input also carries its USB output is not assumed. While recording, playback and click are
blocked on outputs of the same hardware as the input. The click picks a safe output on its own. "Record → Measure
feedback" plays quiet clicks and checks whether they arrive at the input. Only a measurement can unlock a pair of
devices, and it counts for exactly that pair.

The click has no code path into the recording, so the app cannot write it to a file.

While playing, the click is mixed into what plays and goes to the playback output. It follows the take's bars, or the
metronome's tempo from the start of a take without bars, and it never reaches a file or an export. While recording, it
runs on its own unit on the click output. A count-in always sounds, even with the click switched off.

**Only on 2 and 4.** The switch "Click only on 2 and 4" behind "⋯" in the module "Click" leaves the click out on 1 and
3, as a drummer's snare does. The count-in still sounds on every beat; from bar 1 on only 2 and 4 click, also while
playing. It needs an even number of beats per bar and is set before the recording, not during it.

### Bars

A recording with a count-in or with the click switched on knows its bars. The window shows the current bar and beat
while recording, and the waveform shows bar lines, also afterwards. Tempo and meter stay fixed during a recording,
because the bars rest on them.

Dragging over the waveform of such a take selects whole bars, and `⌥` selects freely. The bar controls below the
transport loop the chosen bars or record them again. Recording bars again counts in at the tempo and meter of the
take, stops by itself shortly after the last bar and creates a recording of its own, a file named after the take and
its bars (for example bars 5-8). It keeps the bar numbers and the piece of the take. The original stays as it is, and
the two are not merged.

### Timing of click and bars

The bars are meant to be as exact as in a DAW, well under a millisecond on the app's side:

- The click runs on the input's clock. Its beats lie on input frames, and every output block is placed by its host
  time stamp, so click and input never drift apart, even on two devices with separate clocks and for any length of
  take. The file and the count-in gate are counted in the same input frames, so bar 1 lies exactly where it should.
- The latencies the devices report are added: output latency of the click device and input latency of the amp,
  each as device plus stream latency. The safety offset is already part of Core Audio's time stamps and is not added.
- What the amp does inside, in its converters and effects, no device reports. "Record → Measure click latency" plays
  clicks through a cable from the click output into the amp's guitar input, the way a played note travels, and
  measures where they land in a temporary file. It refuses a result when the clicks are missing or spread more than
  2 ms. The result belongs to the amp (the input) and counts for recordings made afterwards with every wired click
  output; each output adds what it reports itself. It can also be set by hand in the metronome details, in steps of
  0.5 ms; the details show whether the value was measured, with its spread and date, or set by hand.

#### Measuring the latency

The Mac's headphone output is a 3.5 mm jack and the amp's guitar input is 6.3 mm, so the cable needs both ends: a
3.5 mm stereo to 6.3 mm mono cable, or a 3.5 mm cable with a 3.5 mm to 6.3 mm adapter. The click plays on both
channels, so the left one is enough.

1. Unplug the guitar and connect the cable from the headphone output to the amp's guitar input. Keep USB connected.
2. On the amp, choose a preset without delay, reverb and noise gate. Keep the master volume where you play: the
   amp's USB level follows it, so a master turned far down makes the clicks too quiet to find.
3. Set the Mac's volume to about half (with a headphone on the pickup: all the way up).
4. In the metronome details, the click output must be the headphone output (macOS calls it "External Headphones").
   "Check input" and retro recording must be off.
5. Choose "Record → Measure click latency …" and "Measure". It takes about ten seconds.
6. Unplug the cable and plug the guitar back in.

Without a cable, a wired headphone or earbud held directly on a pickup works too. The pickup picks up the speaker's
magnetic field without any delay of its own, so the click then takes exactly the way a played note does. Mute the
strings, turn the Mac up and use a preset with some gain. The neck pickup and single coils give the strongest signal.
Speakers on the headphone output do not work this way: they are shielded and reach the pickup far too weakly.

If the measurement finds no clicks at all, check that the amp sends sound over USB: now and then it sends only
silence until it is switched off and on again and USB is plugged in again.

The result is stored for the amp, with its spread and the day of the measurement. It holds when the click moves to
another wired output, such as the built-in speakers: that output's own delay comes from what it reports. A value
changed by hand afterwards counts as set by hand. A Bluetooth or AirPlay click output is recognised as such, also
behind an aggregate or multi-output device; its bars are corrected the same way, but its delay is not steady. A
measurement with the click on such an output is refused, since its delay would be taken for the amp's.

On the BlackHole loop test, every beat lands within one sample of the grid.

#### Calibrating with the microphone

With the click on speakers there is a way without a cable: AmpBench hears the click, and the strings, through the
microphone built into the Mac. It is set up once and then takes a few seconds before a session.

**Once,** for an amp, the Mac's microphone and a pair of speakers: "Set up the calibration …" behind "⋯" in the module
"Click", or in the menu "Record". "Check input", retro recording and the tuner must be off.

1. Put the Mac and the speakers where they stay while you play, and measure with a tape: the speakers to the Mac, and
   your head to the speakers, both to within 5 cm. Sound takes 1.5 ms for half a meter, so these count.
2. "Start": eight clicks sound on the speakers, in the tempo that is set. Keep still.
3. Then hold the guitar close to the Mac, about 20 cm from strings to keyboard, mute the strings with your left hand and
   strum single hard strokes, with the amp turned down. The sheet counts the strums that agree. It ends by itself once
   their mean is known to 0.4 ms, usually after 12 to 30 strums.

**Before a session:** the key "Calibrate" in the module "Click". Eight clicks, a few seconds, no guitar. Its lamp then
stays lit, and new takes rest on the calibration instead of the measurement with the cable. The strums and the
distances are stored; the clicks are measured anew each time and count for this session only, at most twelve hours.
The lamp goes out when the amp, the microphone or the click output changes or is unplugged, and after the Mac slept.

AmpBench does not use a calibration that does not fit, and says why:

- the clicks arrive more than 0.5 ms from where they did at the set-up: the Mac or the speakers stand elsewhere, so set
  it up again;
- all its errors together are worse than ±2 ms;
- it disagrees with the measurement with the cable, if there is one, by more than both allow;
- the microphone did not hear enough of the clicks. Headphones cannot be calibrated this way.

A take then uses the measurement with the cable, as before. Pressing record during a calibration ends it at once and
records.

The calibration includes the ways through the air: a note played exactly on the click you *hear* shows 0 ms. The
measurement with the cable leaves them out (see below), so the two differ by the way from the speakers to you, about
2.3 ms at 80 cm.

The microphone is open only while the calibration runs. What it hears stays in memory, is never written to disk and is
gone when the calibration ends. Only the results are kept: a few numbers.

#### Live timing

The area Timing (`⇧⌘5`) is for practising: a click, your guitar, and where you tend to lie against it while you play.
Everything it needs is on one page.

1. Choose the tempo and what you play: quarters, eighths, swing eighths, triplets, sixteenths, or "Mix" for all of them in
   turn, straight and shuffle (see "Mixed" below). "Only on 2 and 4"
   thins the click out.
2. `Space`, or the key "Start". If the calibration of this session is missing, the key says "Calibrate and start": eight
   clicks for the microphone in the same tempo, then it goes on by itself. "Without" starts on the measurement with the cable instead, if
   there is one. Without any of them the key opens the set-up first (see above).
3. One bar of count-in, then play. From the fourth note on the needle shows your tendency over the last 8 notes: left is
   behind the click, right is ahead of it, and the green field reaches 10 ms to either side. It is the middle one of these
   notes, so a slip or a wrong note hardly moves it. The number says the same in words, such as "13 ms ahead". The field around the needle holds half of the notes;
   "Variation" is how far it reaches to either side. When it is much larger than the tendency, the notes lie too far apart
   for the tendency to say much. The line below shows how the tendency went over the last 32 notes.
4. `Space` again stops and closes the input. The display then shows the tendency of all notes of the run. The notes
   are found by the same rules as in the timing review of a take, with the same reasons when there is no number. The
   review of a take gives the mean and the standard deviation instead, which stray notes move more.

Placement is shown, never judged: play behind the click on purpose and watch the variation instead. Another tempo, meter or
"Only on 2 and 4" while playing begins again with a count-in; another grid changes the display at once. If many notes lie
between the grid points, a line asks whether the grid is the one you play.

Nothing is recorded. The sound stays in memory for the review, the last five minutes at most, and goes with the next run
or when AmpBench ends. `R` records a take as everywhere and ends live timing, as do playing a take, another area and
closing the window.

#### Timing review

Every take recorded from now on remembers whether the click was on for its whole length (switching it off for a
moment is enough to clear that), the click latency its bars rest on, whether the amp's part of it was measured, and
whether the click went to a wired, a Bluetooth or an AirPlay output. A take repaired after a crash remembers none of this.

Below the bar controls, the line "Timing" shows for the take in focus where its notes lie against the click: the
placement (the average offset, positive is later than the click) and the spread (how tightly the notes lie around
it), in milliseconds, on the chosen grid. A single note counts from its start, a strummed chord by the middle of the
strum, the moment you hear as its beat: a slow strum begun a little early is on time. It belongs to a grid point only
within 35 % of the grid spacing to either side (on the mixed grid around where you usually lie against the click), and only the first clear note there counts, so delay echoes and notes
between the grid points do not. Next to placement and spread the line shows the accuracy, such as "±1.1 ms": half the
spread of the latency measurement plus 0.5 ms for finding the notes, or the accuracy of the calibration. Notes too
faint, too slow in their attack or too much drowned by the note before to place exactly, and touches that only damp the
strings, are shown but not counted.

Where a number could be wrong there is none, and the line says why:

- recorded without the click, or the click not on for the whole take;
- recorded before the measurement (every take from before this change);
- click latency neither measured nor calibrated (also when it was set by hand);
- the click went to a Bluetooth or AirPlay output, whose delay is not steady;
- accuracy not good enough (worse than ±2 ms): measure the click latency again, or calibrate;
- too few clear notes: fewer than 8 counted, two bars of quarters;
- the notes run into each other: full chords in sixteenths, or chords with a strongly driven sound, cannot be told apart
  well enough;
- the notes lie too far from the grid, such as eighths swung like triplets on straight eighths: choose another grid;
- on swing eighths, too few beats with an eighth between them;
- on the mixed grid, played too fast or too unevenly to tell shuffle from sixteenths: choose the grid you play.

The measurement with the cable leaves out the way through the air. Sitting 1.5 m from a speaker that plays the click, you hear it
about 4 ms late, so playing exactly on what you hear shows a placement of about +4 ms. On headphones there is no
such gap.

When the sound the take was recorded with has a delay switched on, a second line says "Delay in the sound: echoes
may count as notes. For exact practice choose a dry sound." The review is still shown. A take without a known
sound (recorded without the preset editor, or with a sound only listened to on REACTOR) gets no hint.

When many of the notes are strums, the line adds that their middle is only known to about 3 ms: trust the placement of
chords less than that of single notes. A strongly driven sound makes single notes look like strums, so for exact practice
choose a clean one.

A take with a review opens the timing band below the waveform. It shows two bars at a time, bars 1–2, 3–4 and so
on, with each beat magnified to about ±60 ms, so 10 ms are already a clear gap. The click lines stand still in the
middle of each beat with their numbers 1, 2, 3, 4; your notes are strokes beside them, later to the right, each
with its offset below it ("+18 ms"). Notes that do not count (echoes, later strings, notes between the beats) are
faint and carry no number. A note further off than the band shows sits at the edge with a small arrow and its true
offset. Each bar has a tint and a word between its first two beat numbers: "steady", or "unsteady" on amber when
its spread is more than 1.5 times the take's spread and above 8 ms, so a take uneven throughout has no weak spot of
its own and a few milliseconds are never one. A bar with a single note is not judged. Pointing at a bar shows its
placement, spread and number of notes, VoiceOver reads them, and a click chooses the bar for "Loop bars" and
"Record bars again". Bars recorded again are a take of their own with their own review, on the grid of the take
they replace. The band follows the playhead while playing, jumps to a click into the waveform, and shows the bars
chosen with the bar steppers. "Fold" on the "Timing" line folds it away, and it stays folded for the next takes until
"Unfold".

The popup "Grid" on the "Timing" line chooses what the notes are matched to: quarters, eighths, swing eighths,
triplets, sixteenths or mixed, and the review and the band change at once. A take opens on quarters, the beats the click plays while
recording, whatever the metronome's pattern. A grid chosen for a take that belongs to a piece is kept by the piece
and used for all its takes; a take without a piece keeps it for itself. On eighths a late eighth still counts
late on its own point, never early on the next beat. In the band the grid points between the beats stand fainter
than the beats, and where a cell is too narrow for "+18 ms" it says "+18".

**Swing eighths.** Here the "and" has no fixed place: AmpBench finds where you put it, between two of your own beats,
over the whole take. The second line shows it as "Swing 60 %": 50 % is straight, 67 % a triplet. It is what you
play, never an error; the offsets of the "ands" are measured from that place, so their spread shows how evenly you swing.
Beats and "ands" are listed apart. The measure needs at least six beats with their "and".

**Mixed.** For playing that does not keep to one note value: quarters, eighths, sixteenths, triplets and shuffle in one
take, or in live timing with "Mix". AmpBench finds out beat by beat whether you play straight, swung or in triplets, and
matches each note to the grid of its beat. The second line lists beats, eighths, sixteenths, swing eighths and triplets
apart, so you see which of them wobbles, and the swing of the shuffle once six swung beats are there. In the band every
beat shows the click lines of its own grid.

A single note between two beats can be a swung eighth as well as a sixteenth: at 100 BPM only 50 ms lie between them. So
the beats around it help decide, and where both fit about equally the note is shown but not counted; when that
happens often, the line says so. The slower and the steadier you play, the surer it is. A swing between 56 and 72 % counts as
shuffle here; a lighter one is taken for late eighths, a harder one for sixteenths. If you play only one note value, its own
grid is always the surer choice. Sixteenths that are swung themselves are not told apart yet.

**Click on 2 and 4.** For a take recorded that way the second line lists the beats with the click apart from those
without, so you see whether 1 and 3 hold on their own. In the band the lines of silent beats are fainter.

#### On Linux

The Linux app has the same click, bars, measurement and timing review, with these differences:

- No calibration with the microphone, no click on 2 and 4 alone, no swing eighths and no mixed grid yet. A chord still counts by its first
  string there, not by the middle of the strum.
- The click settings sit in the deck's module "Click": on or off with `N`, tempo, time signature, Tap (`T`) and the
  count-in; behind "⋯" volume, click output, "Compensation" (the amp's part by hand) and "Measure latency with a
  cable …". There is no menu "Record → Measure click latency".
- The click and the recording run in one small program, `ampbench-rt`, which the install builds when a C compiler
  and PipeWire's headers are there. Without it, or when it gets no sound from the input, AmpBench records as before
  but without click, count-in and bars, and says so when a take starts.
- The latencies the devices report come from PipeWire. It knows them only while the click runs, so the click
  details show the last ones reported.
- A Bluetooth click output is recognised by PipeWire's device (BlueZ); there is no AirPlay.
- There are no bar controls yet ("Loop bars", "Record bars again", the bar steppers), so a click on a bar of the
  timing band sends the playhead to its start.

### Audio quality

- The device runs at its highest rate up to 192 kHz during a recording, and its previous rate comes back afterwards.
- Files are always WAV with 24 bits. A 16-bit source stays lossless and gains headroom for editing, but no extra
  detail. The window therefore shows source and file separately, and nothing is labeled "Hi-Res".
- On the tested amp, the USB descriptor offers one channel at 16 bits and 44.1 kHz for capture. Higher quality from
  the amp needs a different signal path, such as its line out into an audio interface.

### Edits

Trim, fades, gain and automatic level are stored in the library and applied when listening and exporting. Automatic
level raises the peak to -1 dBFS with one constant gain of at most 30 dB. Dynamics stay intact and the noise floor
rises with it. Only an export writes a new file, and it refuses to replace the original.

### Retro recording

Off by default. While on, the input stays open and the display says "LISTENING". The last minutes are held in memory
only and never reach the disk on their own. "That was good" saves them. Turning it off, losing the device, closing the
window or quitting erases the buffer.

## The area Presets

![Area Presets, light](pictures/presets-light.png)

- **The sidebar** is short: on top the way into the [library](#the-library) ("Search 92 sounds", `⌘L`), then the
  device and its slots, your favorites (up to eight), the five sounds used last, and under "Library" the pinned
  tags, the sounds to listen to and the slot backups, each with its count. A click on one of these opens the
  library with that filter. Everything else is in the library.
- **Click to hear**: clicking a slot in the sidebar, or `⌘1` – `⌘4` (up to `⌘8` on a device with more slots),
  switches the amp to it and opens it in the editor, like the preset button on the amp. A speaker marks what plays.
  Clicking a preset on the Mac plays it on the amp's temporary place, which never touches a slot, and a new preset
  plays at once. Clicking quickly through the list sends only the last one. When the amp's own preset button (or the
  NEO's middle button) is pressed, the app follows, unless the editor holds unsaved changes.
- **Load meter**: a row of amber segments in the display fills while a preset travels to or from the amp, chunk by
  chunk as the amp confirms or sends them ("LOADING 9/17"). A switch between slots, a single message, shows a short
  sweep. With "Reduce motion" the sweep is left out.
- **Editor**: the signal chain as a row of pedals with the amp head in the middle. A click on a unit shows all its
  controls below: the model, chosen from the catalog, on and off, and every parameter as a knob, a switch or a
  selector. Knobs turn by dragging (`⌥` for fine steps), with the scroll wheel or the arrow keys (`⇧` for big steps),
  a double click goes back to the model's start value, and VoiceOver can adjust them. `⌃1` – `⌃7` choose a unit,
  `⌃0` switches it.
- **Tap tempo**: every delay has a "Tap" key beside its footswitch, on the Mac, the iPad and Linux. From the second
  tap on, the preset takes the tapped tempo (from the last six taps) and the delay's tempo switch goes to BPM, so the
  echo follows it. The tempo above the key is amber while tapping. The amp gets the whole preset once, 1.2 seconds
  after the last tap, never once per tap; all taps of one go are one undo step.
- **Live**: the first change sends the preset to the amp's temporary place, without touching a slot, and every change
  after it is heard at once. Only the newest value of a knob is sent, one message at a time, and model changes are
  spaced out, because a fast series of them once made the amp hang. After a lost connection the edited state goes
  back to the amp. `⇧⌘L` turns live changes off.
- **Undo, A/B, changed**: `⌘Z` and `⇧⌘Z` undo and redo, a whole knob turn being one step. `⌘B` plays the saved state
  for comparing and back. The display says when something differs from the saved state, and switching to another
  preset asks first.
- **Saving**: `⌘S` saves on the Mac, into the preset's own file or as a new one, `⇧⌘S` under a new name. "Store in
  slot N" (`⌥⌘1` – `⌥⌘4`) asks first, then reads the slot fresh from the amp and saves it on the Mac as a backup,
  stores the preset, switches to it and reads it back to check it arrived unchanged. If the connection breaks while
  storing, the app checks the slot as soon as the amp is back and says what it holds.
- **New presets** (`⌘N`, `⇧⌘N`, `⌘D`): empty, from five templates or as a copy, with name (at most 31 bytes),
  description and BPM.
- **On this Mac**: presets as files, one per sound. Rename with `⌘E`, `⌘⌫` moves the file to the Trash and the
  banner brings it back.
- **Hashtags**: every preset can carry tags such as `#basis`, `#unterricht`, `#song`, `#u2`, edited in the line below
  the editor's name (typed with or without "#", several separated by blanks) or in the library, for several sounds
  at once. A tag pinned in the library (right click, "Pin to the sidebar") gets a line in the sidebar.
- **Import from Kemper** (File menu, "+" in the sidebar): reads a Kemper Profiler backup (`.kpabackup` from a USB
  stick) or a rig (`.kipr`). For every performance you choose song, basic setup, lesson or skip; the window shows
  which Spark amp each slot becomes and which Kemper effects the Spark has no match for. Songs become pieces with one
  part per slot, each with its preset; equal sounds become one preset with the tags of all their uses. The import
  writes the tags `song`, `basis` (basic setup) and `unterricht` (lesson); these stored names are German in this
  release. A profile captures a real amp and the Spark models one, so every new imported sound is marked "To listen"
  in the library. Nothing is ever sent to the Kemper. `--kemper-list <file>` shows the same on the command line.
- **Copy text for REACTOR** (editor, "⋯"): the sound as English text for "Text to Tone" in the REACTOR app, the
  same as `--recipe-prompt`. The REACTOR reads the text itself and picks its own models.

### The library

![The library, dark](pictures/library-dark.png)

`⌘L`, or the search line on top of the sidebar, opens the library over the area: every saved sound at a glance, to
find, hear and look after sounds. `Esc` closes it again; sidebar and editor come back as they were.

- **Search** has the keyboard at once. It looks at names, amp and effect models, tags, origin and notes; several
  words must all be found ("glass verse"), "#song" searches tags only. `↓` goes to the list, `↩` in the search
  plays the first sound found.
- **Filters** on the left: *Show* (all sounds, favorites, to listen, close sounds, slot backups), *Origin* (Kemper
  import, recipe or AI Sound, from the amp, template, made here), *Amp* and *Tags*, each with its count. A click
  chooses one filter, `⌘`-click adds more: chosen tags must all match, amps and origins any of them. Tags used by one
  sound only are folded away. Right click on a tag pins it to the sidebar.
- **The list** is a table: name with a star for a favorite and the pill "To listen", the chain in miniature, amp,
  tags, origin and date; a click on a column header sorts. Above it the grouping: A–Z, by tag (a sound stands in
  each of its tags), by amp or by origin; `⌘G` switches to the next. Slot backups stay apart from the sounds and
  show only under "Slot backups".
- **Hearing**: `↩` or a double click plays the selected sound on the amp's temporary place, which never touches a
  slot; the editor keeps what it holds. `⌘↩` opens it in the editor and closes the library.
- **The preview** on the right shows the chosen sound: its chain place by place (switched-off effects dimmed),
  origin, date and tempo, favorite and "To listen", its tags and notes, the sounds close to it, and the pieces that
  use it.

![Several sounds selected, grouped by tag](pictures/library-maintenance-dark.png)

**Looking after the library.** `⌘`-click or `⇧`-click selects several sounds, `⌘A` all of the list. Then:

- **Tags**: `⌘T` goes to the tag field; a tag typed there goes to every selected sound. The preview counts how many
  carry each tag, and × takes it from all of them.
- **To listen** (`⌘K`) and **Favorite** (`⇧⌘F`) switch for all at once. "To listen" marks a sound that still wants
  a listen on the amp, such as every new Kemper import, which is an approximation. It is kept as the tag
  `#listen` in the preset file, so older versions, the Linux app and the sound store keep it unchanged. Sounds
  imported before this version have no mark: choose the origin Kemper import, `⌘A`, `⌘K` marks them all.
- **Rename** (`⌘E`): one sound as usual; several by replacing a text in their names, with a list of the new names
  before anything happens. A name the amp would not take (over 31 bytes, or empty) stays as it is.
- **To the Trash** (`⌘⌫`): when a piece uses one of the sounds, AmpBench names the pieces and asks first. The
  banner's "Undo" brings all of them back.
- **Close sounds**: sounds on the same amp whose effects are on and off alike and whose knobs differ by little are
  close; the same chain under another name is "the same sound". The Kemper import merges only sounds with the same
  name and the same chain; "Close sounds" shows what else is near, in groups, so you can hear them one after the
  other and keep one.

![Close sounds, at the smallest window](pictures/library-smallest-dark.png)

On the iPad the library opens from the search line in the sidebar, a tap selects, and the preview's keys "Hear" and
"Open" do what `↩` and `⌘↩` do. Grouped lists show their sounds there without group titles.

On Linux the library works the same with Ctrl in place of `⌘` (Ctrl+L, Ctrl+Return, Ctrl+K, Shift+Ctrl+F, Ctrl+T,
Ctrl+G, Ctrl+E, Ctrl+Backspace); its way in is the search line at the foot of the sidebar, its commands are in the
menu "Sounds", and the preview's second key is called "Edit". In a narrow window the columns Tags, Origin and Saved
step aside.

![The library on Linux, several sounds selected, grouped by tag](pictures/linux-library-maintenance.png)

### Devices

![Device choice with a Spark NEO](pictures/devices-neo-dark.png)

| Device | What AmpBench does | Checked |
|---|---|---|
| Spark MINI | everything above | firmware 1.11.2.75 |
| Spark NEO | everything above; it does not record over USB (its headphones show no audio device) | firmware 1.16.1.60 |
| REACTOR 50 | reads its eight presets after connecting and shows them like a Spark's slots (name, amp, effects); a click on a slot switches the amp to it and opens it in the editor: amp knobs, effects on/off and effect knobs are heard live where the model's name is known, and "Store" writes the preset back in the REACTOR's own format and reads it back; shows what is turned and pressed on the amp, stamps takes with it. "Play on the REACTOR" and AI Sound's "Listen" set amp, gain, tone and effects of a Spark preset with single live commands. Records over USB ("Reactor 50 USB Audio"). Models cannot be exchanged yet; wah, equalizer and FX loop stay as stored; never a Spark preset | presets read and seen, live commands heard by the owner, 2026-11-10; slot switch, store and read back checked with the probe on the amp, 2026-11-11; editing from the app, "Listen" and a take over USB not yet tried on the amp |
| REACTOR 100 | listens only, sends nothing | not checked |
| any other Spark | reads and switches slots, nothing more, until checked | – |

- **One connection at a time.** Choosing another device ends the current one first. The Spark NEO drops a sound
  that plays without being stored when the connection ends and plays its stored slot again, so AmpBench asks first:
  "The sound on the NEO is lost when you disconnect. Save it as a preset first?" The Spark MINI is treated the same
  until checked. If the connection ends anyway, a banner says so, and a running take keeps the sound it started with.
- **Play on the REACTOR** (editor, "⋯", with a REACTOR 50 connected and a preset from the Mac open): AmpBench
  works out the nearest of the REACTOR's six amps (Clean to Extreme) from the preset's amp model, and after a
  question sets bass, middle, treble and gain, then the amp, then switches the effects it knows by name (gate,
  compressor, drive, modulation, delay, reverb) and the reverb's level, one message at a time. The master is never
  touched; turn the volume down first, another amp can be louder. A Spark preset is never written to the REACTOR,
  so the sound holds until the slot changes and is stored only on the device, which overwrites that slot. A slot
  with other effects than the factory ones ignores their switches.
- **REACTOR**: after connecting, AmpBench reads the REACTOR 50's eight stored presets and the playing slot, and shows
  them in the sidebar like a Spark's slots, in two banks (Red, Green): the preset's name, and its amp and effects
  below.
  - **Click a slot:** the REACTOR switches to it and the preset opens in the editor with the seven places gate,
    compressor, drive, amp, modulation, delay and reverb. The amp shows Gain, Bass, Middle, Treble and Master.
  - **Change it:** knobs and on/off are heard at once for the slot that plays. Two delay models have no known name
    yet ("Model 0432", "Model 0425"); their changes are heard only after storing. Unsaved changes are gone when the
    slot changes, as on the device.
  - **Store:** "Store on slot" reads the slot fresh, saves what it holds to this Mac (as a preset and as a
    `.reactorpreset` file with the REACTOR's own bytes), writes the edited preset, plays it and reads it back.
  - **Not yet:** choosing another amp or effect model; wah, equalizer and FX loop (they stay as stored); playing a
    preset without storing it; following knobs turned on the REACTOR in the editor. A preset from a Spark or from
    the library cannot be stored on the REACTOR.
  - **The panel** (while no preset is open): amp, Push/Smooth, Heat, Gain to Master, the effects, the tapped tempo
    and its tuner, as the REACTOR reports them. A take recorded with it keeps those readings as "read only",
    without a fingerprint.

![The REACTOR panel](pictures/devices-reactor-dark.png)

The app only scans for devices that offer the Spark control service (FFC0) or REACTOR's (FFD0), so it never sees
other Bluetooth devices. A REACTOR's Bluetooth name ends in a part its owner chose; the window shows it, logs never
do. The Spark app on the phone must be disconnected, because the amp takes only one control connection. For the same
reason AmpBench and `spark-probe` cannot talk to the amp at the same time: whichever starts second keeps searching.

### AI Sound

A **sound recipe** describes a sound by what it is: a model and settings for each place of the chain, knobs from 0 to
10, in a small JSON file. Claude or any other AI assistant can write one, and AmpBench reads it from the presets
folder like a preset, marked with a wand. [ai/SOUND-GUIDE.md](ai/SOUND-GUIDE.md) explains the format and how
to choose models and values. [ai/spark-catalog.json](ai/spark-catalog.json) lists every model with its
parameter keys and start values.

In the Presets area, **AI Sound** turns a description in your own words — “Blues for my Tele”, “a sound like U2 …” —
into such a recipe right in the app, over Ollama's cloud API, and plays it on the amp to try. You get three different
suggestions, each shown as soon as it is ready; “warmer”, “more gain”, “less reverb” and “brighter” adjust one of them
with a follow-up request, and a request can be cancelled. Only the description leaves the Mac (a description with an
e-mail address, phone number or key in it is refused), and the last wishes are kept on this Mac to pick again. It
needs an Ollama API key (ollama.com/settings/keys), entered in the AI Sound dialog and stored in the macOS Keychain
(on Linux in the desktop's keyring, see the [Linux app](../linux/README.md)). The key is read when AI Sound first
opens; after an update macOS may ask once whether AmpBench may read it ("Always Allow").
With a REACTOR 50 connected, "Listen" plays a suggestion as the REACTOR's nearest sound on the slot it plays (amp,
gain, tone, effects on/off, reverb level); the master is not touched, nothing is stored, and a slot change brings the
stored sound back. Turn the volume down before the first one.
In this repository the project skill `spark-sound` lets Claude Code build sounds on request.

Positive Grid's REACTOR amp is not compatible with Spark and documents no preset format, so a recipe cannot become a
REACTOR preset. Its "Text to Tone" takes the
description from `--recipe-prompt`; the guide's section Devices has the details. The command-line modes for recipes
are listed in [DEVELOPMENT.md](DEVELOPMENT.md#command-line-modes).

## The sound store

![The sound store's sheet, on the iPad](pictures/ipad-store.png)

At the foot of the sidebar, under the connection, a lamp and a key belong to the sound store. It keeps every sound
of this device encrypted in a place you choose and fetches the sounds of your other devices, so a preset made on the
Mac is on the iPad too, and the other way round.

- **Set up**: the key "Set up" (or File → "Sound store …") opens the sheet. Choose the place: a **folder** (any
  folder, also one that iCloud Drive, Google Drive or Dropbox keeps in step), a **server over SSH** (Mac and Linux; the
  computer's own ssh, no login is stored) or an **HTTPS address** (a WebDAV folder or your own server; the password goes
  to the keychain). Then "Create a new key" for a new store, or enter the key of a store you already have.
- **The key** opens the store, and nothing else does. "Show key …" shows it; put a copy in your password manager and
  enter it on your other devices. "Copy" marks it as a secret for clipboard managers, and on the iPad it leaves the
  pasteboard after two minutes. Never put the key into a file that is shared or published.
- **Syncing** happens by itself: at the start, when the app comes to the front, a little after sounds changed. The
  key "Sync" does it at once. The lamp is green when the store is in step, amber after a failed sync; the row says
  when it last synced, and hovering shows the reason for a failure.
- **Both ways, and nothing is lost**: a sound changed on two devices keeps the newer version, and the older one stays
  in the store. A sound moved to the Trash on one device goes to the Trash on the others (on the iPad to a hidden
  folder beside the presets), and stays in the store.
- **Disconnect this device …** stops syncing here. The sounds here and in the store stay, and so does the key.

Recordings are not part of the store. How it works, what the place sees, how to read the store without the app and
how to run a place on your own server is in [STORE.md](STORE.md). The Linux app has the same row, dialog and syncs,
with the two menu items under Presets; where it keeps the key is in [STORE.md](STORE.md#on-linux).

## On the iPad

![Presets on the iPad](pictures/ipad-presets.png)

The iPad app has the areas Presets, Tuner and Metronome, the same as on the Mac, with tabs on top. Fingers do what the pointer
does: tap a slot or a preset to hear it, drag up or down on a knob to turn it, double-tap for the default value.
With a keyboard the Mac's shortcuts work (`⌘S`, `⌘Z`, `⌘1` – `⌘4`, `⇧⌘2` to `⇧⌘4` for the areas, Space for the
metronome).

- **Sounds** are files in the app's Documents folder, which the Files app shows under "On My iPad → AmpBench". The
  sound store brings the Mac's sounds there. A removed sound goes to a hidden folder `.Trash` beside the others.
- **The library** opens from the search line on top of the sidebar, the same as on the Mac: tap a sound to see it,
  "Hear" and "Open" in the preview. Which pieces use a sound is not shown there, since the pieces live in the
  Mac's recordings.

  ![The library on the iPad](pictures/ipad-library.png)
- **Tuner**: the input is what the iPad routes in, the Spark over USB-C or the built-in microphone, or the amp's own
  tuner over Bluetooth. It listens only while the tuner shows and the app is in front.
- **Narrow windows**: in portrait or beside another app the editor is shown smaller instead of cut off. Hide the
  sidebar for more room.
- **Metronome**: the same as on the Mac, on the iPad's current output (other apps keep playing). Its tempo is its
  own, since the iPad has no recorder; opening a preset sets it, and there are no pieces to keep it in.
- **Not on the iPad**: the area Record, and a store over SSH (use a folder or an HTTPS address).

## The area Tuner

![Area Tuner](pictures/tuner-dark.png)

A tuner for guitar and bass, 30 Hz to 1.4 kHz, read to a tenth of a cent. Play a string: the note shows large with
its octave and string ("STRING 6 · E2"), the deviation in cents with one decimal, the frequency in Hz with two, and
the lamps SIGNAL, TOO LOW, IN TUNE (green, within ±0.5 cents for 0.4 s) and TOO HIGH. Below it a needle field from
−50 to +50 cents, or with `⌘T` a strobe that stands still when the string is in tune. The concert pitch is set from
430.0 to 450.0 Hz in tenths; tuning, pitch and display are remembered.

- **Input:** the Spark chosen in the deck, read along with the recorder's own input, so a running recording or the
  retro buffer is never touched. Another input, such as an interface or the Mac's microphone, can be chosen in the
  module INPUT. The lamp says "SHARED" while a recording uses the same input.
- **The amp's own tuner:** INPUT starts on "Automatic": the Spark's USB input when the connected amp has USB
  audio and is plugged in (MINI), otherwise the amp's own tuner (NEO, or a MINI over Bluetooth only). It can also be
  chosen as "Tuner of the Spark NEO" (or MINI). AmpBench switches the amp's built-in tuner on over Bluetooth while the
  area shows, and off when you leave it, disconnect or quit. The amp is silent meanwhile, as when you use its tuner by
  hand. Its readings are coarser: whole cents, smoothed over 0.4 s, within about ±3 cents for IN TUNE. The amp names
  only the note, so for E in standard tuning (sixth and first string) the octave and Hz stay empty. This is how the
  NEO, which has no USB audio, can be tuned in AmpBench. Shown before the area Presets, the tuner starts the Bluetooth
  link itself (once; never after "Disconnect").
- **Only while it shows:** the tuner listens only while its area is in front and the window can be seen. Leaving it
  closes the input again, unless the recorder keeps it open anyway.
- **Never a sound:** apart from the amp's own tuner you chose, it sends nothing over Bluetooth, and it plays no
  reference tone. Audio is analyzed in memory only; nothing is stored, sent or logged.

How it measures, and what the tests prove, is in [STUDIO.md](STUDIO.md#tuner).

## The area Metronome

A practice metronome in an area of its own (`⇧⌘4`). The tempo shows large; beside it the bar and the beat, and while
the tempo trainer runs, the tempo it has reached.

- **Beats:** one lamp per beat. It lights when its click is heard, not when it is computed: every click comes with
  the time it leaves the output, latency included. A click on a lamp makes the beat an **accent** (higher and
  louder), **normal**, **soft** or **silent**; a silent beat is still counted. The first beat is an accent until you
  change it.
- **Bar and subdivision:** 1 to 16 beats per bar, and quarters, eighths, triplets or sixteenths between the beats,
  with their own volume.
- **Sound:** classic (the recorder's click), wood or beep, and the volume.
- **Tempo:** 20 to 400 BPM with the arrows, `⌘↑`/`⌘↓` (with `⇧` in tens) or tapped (`⌘T`). A new tempo, bar or
  subdivision starts on the next beat, never in the middle of one.
- **Tempo trainer:** raises the tempo by a step (1 to 20 BPM) every 1 to 32 bars until a target; a target below the
  tempo slows it down instead. It starts again from the set tempo whenever you change something.
- **Piece:** choose a piece, then "Load" takes its tempo, bar, accents and subdivision, and "Keep in piece" stores
  them there. "To metronome" in the piece's details does the same as "Load".
- **One tempo:** the metronome, the deck's click, a preset's tempo and the pieces share it. Opening a preset sets it;
  a tempo changed here is offered to the open preset, as from the deck.
- **Start and stop:** `Space` in this area, `⌃⌘M` from every area, or the key "Start". It keeps playing while you
  change to another area, so a sound can be adjusted while it counts. A recording or a playing take stops it, since
  they bring their own click on the same tempo.
- **Where it plays:** on the output chosen in the deck ("Output"). That can be the Spark itself over USB, so the
  click comes from the amp together with the guitar. With "System output" it follows the Mac: plug in headphones
  while it plays and it moves to them (macOS mutes the speakers then), pull them and it comes back to the speakers.
  A chosen output that goes away hands it to the system output. On a change it starts again on the new device.

**How exact it is.** The clicks are computed on the audio thread against the output's own sample clock, not by a
timer: each one lies at `start + n × interval`, a product and never a running sum, and its sound starts at the
fraction of a sample where it belongs. Tested offline: after two hours at 97 BPM no beat is off by a millionth of a
sample, and the sound does not depend on how the output cuts it into blocks. What remains is the output device's own
clock and latency, which the metronome cannot see past.


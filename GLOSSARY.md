# AmpBench

AmpBench records, shapes and checks a guitarist's playing through a modelling amp: takes, sounds, tuning and time.

## Recording and time

**Take**:
One recording, from pressing record to stopping it. Takes are the originals and are never rewritten.
_Avoid_: Recording file, clip

**Bars**:
The grid of bars and beats a take knows because it was recorded with a count-in or the click on.
_Avoid_: Beat grid, timeline

**Click latency**:
The delay from a click leaving its output to a played note arriving in the take. It is the output's reported part plus the amp's part, which no device reports and only a measurement or a calibration knows; the amp's part holds for every wired output of that computer.
_Avoid_: Round trip, amp delay

**Amp's part**:
The part of the click latency that no device reports: the delay inside the amp, from the strings to what it sends to the computer. It belongs to the amp, is measured once with a cable, calibrated before a session or set by hand, and one set by hand allows no timing review.
_Avoid_: Correction, compensation, amp latency

**Calibration**:
Finding the click latency before a session through the speakers and the Mac's microphone instead of a cable: clicks each time, strums and distances once. It includes the way of the click through the air to the player, and counts for the session.
_Avoid_: Sync, microphone measurement

**Set-up (of the calibration)**:
The part of a calibration done once per amp, microphone and speakers: muted strums heard by both the amp and the microphone, and the distances. It stops fitting when the Mac or the speakers move.

**Check take**:
A short take of muted strums on the click that shows whether the bars sit where the notes were played.
_Avoid_: Test recording, calibration take

**Laid back**:
Playing deliberately behind the beat, so onsets land later than the click on purpose. A timing review shows it as placement, never as an error.
_Avoid_: Dragging, late

**Onset**:
The moment a played note counts: a single note its start, a strummed chord the middle of its strum.
_Avoid_: Transient, hit, peak

**Grid point**:
A beat or subdivision of the bars (quarter, eighth, swing eighth, sixteenth or triplet; on the mixed grid by the feel of each beat) that an onset is matched to. An onset belongs to it only within its catch window, and only the first clear onset in that window counts, so echoes do not.
_Avoid_: Tick, slot

**Grid resolution**:
Which grid points a timing review matches onsets to: quarters, eighths, swing eighths, triplets, sixteenths or mixed. It starts at quarters, the beats the click plays, and a piece keeps the one chosen for it.
_Avoid_: Subdivision (the metronome's pattern), quantize

**Catch window**:
The stretch around a grid point, 35 % of the grid spacing to either side, in which an onset belongs to that grid point. On the mixed grid it lies around where the player's own beats lie.
_Avoid_: Snap range, tolerance

**Offset**:
How far an onset lies from its grid point, in milliseconds; positive means later than the click.
_Avoid_: Deviation, error, percentage of a beat

**Swing**:
How far into the beat the player puts the eighth between two beats, in percent: 50 is straight, 67 is a triplet. A timing review measures it from the player's own beats and never calls it an error.
_Avoid_: Shuffle, swing error

**Feel (of a beat)**:
How the player divides one beat on the mixed grid: straight, swung or in triplets, found from its notes and the beats around it. A beat that fits two of them about equally is unclear, and only the note on the beat counts.
_Avoid_: Groove, subdivision, mode

**Click on 2 and 4**:
The click left out on every other beat of a recording, from 1 on, while the count-in keeps all beats. The review shows the beats with and without it apart.
_Avoid_: Half-time click, backbeat mode

**Placement**:
The average offset of the counted onsets in a take or a bar: where the player sits against the click.
_Avoid_: Pocket, average, lag

**Spread**:
How tightly the counted onsets lie around their own placement. It is the main measure of good timing.
_Avoid_: Consistency, jitter, tightness

**Unsteady bar**:
A bar whose spread stands out against the take's: in a timing review it is colored apart from the steady bars, as a weak spot to practise. A bar with fewer than two counted onsets is neither.
_Avoid_: Bad bar, error, wrong bar

**Timing review**:
The look at a finished take, recorded with the click on throughout, that shows each onset's offset, the placement and the spread. It exists only for takes recorded after the click latency of that setup was measured or calibrated.
_Avoid_: Timing analysis, score, grading

**Timing stamp**:
What a take remembers of its click when it is recorded: whether the click was on throughout and on every beat or only on 2 and 4, the click latency its bars rest on and whether its amp's part was measured or calibrated, and whether the click went to a wired output. A take without one gets no timing review.
_Avoid_: Click info, timing metadata

**Review accuracy**:
The uncertainty a timing review states for its offsets, such as ±1 ms. Onsets found too unsure are shown but not counted.
_Avoid_: Confidence, precision score

**Timing band**:
The strip below a take's waveform that shows its timing review two bars at a time, each grid point magnified: the click lines stand still with their beat numbers and the onsets lie beside them.
_Avoid_: Timing graph, zoom view

**Hint**:
Something a timing review says about a take that does not stop the review, such as a delay in the sound whose echoes may count as notes.
_Avoid_: Warning, error

**Live timing**:
Playing to a click in the area Timing and seeing the tendency meanwhile. Nothing is recorded; stopping gives the tendency of all notes, found as in a take's review.
_Avoid_: Timing meter, timing mode

**Tendency**:
Where a player lies against the click in live timing: the middle one (median) of the last notes. Its **variation** is half the width of the range that holds the middle half of them. Unlike placement and spread, stray notes hardly move either.
_Avoid_: Average, trend

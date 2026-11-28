# flipiii
A bit-flipping generative sequencer for Monome Grid using iii

Current Version 1.0.0

![fipiii 1.0](img/flipiii_1.0_thumbnail.jpg)

## Overview
Flipiii is a generative, 6-track sequencer built around two independent shift registers whose probabilistic bit-flipping drives notes, gates, and modulation. The first two tracks output melody or CC modulation, while the last four fire drum triggers.

Each shift register is up to 16 steps long and can be locked, corrupted, bit-flipped, and clock-divided to shape how the sequence evolves. 

Registers A and B can also be chained together, and their states can be saved to a buffer for instant recall and playability. 

By default, Tracks 1, 3, and 4 follow Shift Register A while Tracks 2, 5, and 6 follow Shift Register B. Hitting the Flip control swaps that routing, pointing each group to the opposite register. 

Flipiii is inspired by the Music Thing Modular Turing Machine & Pulses, and the Moog Labyrinth.
![Overview](img/flipiii_Overview.png)

## Shift Registers - Clock Divide & Bit-Flip
**[A] Shift Registers A & B**  
Driving the sequencers are two independent shift registers with individual controls. As bits enter the left column (the playhead), their stored value is converted into a MIDI note or modulation amount depending on the track and scale settings, while their 1 or 0 state determines whether the step triggers. 

Each shift register can be set to any length between 1 and 16 by pressing a button in its row.

**[B] Clock Divide & Tie**  
Tap to cycle through subdivisions of the global clock (/1, /2, /4, /8). 

Holding **[B]** toggles Tie mode on a sequence track, which holds each note until the next 1 triggers. On a modulation track, it enables Sample & Hold, updating the CC value only when a 1 enters the register. The button pulses in Tie mode at the brightness of the divide.

**[C] Bit-Flip**  
Tap to flip the next bit entering the shift register from 1 to 0, or from 0 to 1 with a new random value. 

Hold **[C]** to force all incoming bits to 0, clearing triggers as they pass through.
![Shift Registers Clock Divide and Bit Flip](img/flipiii_Shift-ClockBitFlip.png)

## Shift Registers - Lock & Chain
**[D] Lock & Invert**  
This button locks the bits in the shift register to their current value. The shift register will continue to loop through the same sequence with some parameters still based on probability. Bits can be flipped manually while locked.

Shortening a track while it is locked will loop the same bits currently visible in the new loop length. The loop buffer stores the full 16 values and can be returned to when extending the length.

Holding **[D]** toggles invert mode (pulsing) where the shift register flips each bit automatically but remembers its original values. This effectively doubles the sequence length with it swapping back and forth between its original state and its rhythmically inverted state.

**[E] Chain & Unison**  
Tap to chain the two shift registers end-to-end into a single loop of up to 32 steps, following each register's length and Register A's clock divider. Each track continues reading from its own playhead.

Holding **[E]** toggles the unison mode (pulsing) where both shift registers read from playhead on Shift Register A.
![Shift Registers Lock and Chain](img/flipiii_Shift-LockChain.png)

## Shift Register - Flip & Corrupt
**[F] Flip & Store**  
The flip button swaps the routing between shift register A and B. This means that tracks 1, 3, and 4 will now read from register B and tracks 2, 5, and 6 will read from register A. The brightness of the tracks visibly flip as well.

Holding **[F]** will store the loop buffer for both shift registers. The buffer stores all 16 steps and their bits and values, the length of each register, the chain state, and the flip state. The buffer can be recalled by pressing reset **[K]**.

**[G] Corrupt**  
This row acts as a slider for setting the probability of a bit to shift in the register. Setting corrupt from 0% to 50% will only change the likelihood of the bit’s value (not 1 or 0) to change, preserving the rhythm. After 50%, both the bits and values corrupt with increasing probability up to 100%.

**[H] & [I] Register Select**  
These buttons choose whether the corrupt bar controls Shift Register A or Shift Register B.

_Shortcut:_  
Pressing **[H]** and **[I]** together allows corrupt to be set for both registers simultaneously.
![Shift Registers Flip and Corrupt](img/flipiii_Shift-Flip.png)

## Play/Stop & Reset
**[J] Play/Stop**  
This button starts and stops the sequencer. When clocking externally, this button only functions as a stop.

_Shortcut:_  
While playing, holding **[J]** for 2 seconds will randomize the shift registers and reseed the drum tracks. When stopped holding **[J]**, will empty the shift registers but still reseed the drum tracks.

**[K] Reset**  
This button resets both shift registers back to their stored buffer at the initial set point. Reset works in either clocking mode and can be handled by external resets sent through MIDI.
![Play Stop and Reset](img/flipiii_Play-Stop-Reset.png)

## Clock - Internal
**[L] Clock**  
The clock button toggles clock page and blinks at the current tempo.

**[M] Tap Tempo**  
This button is the tap tempo. Tap it ~4 times to set the internal tempo.

**[N] Internal Source**  
This button selects the internal clock and the BPM displays the current tempo.

**[O] Increments**  
The two sets of buttons next to the BPM display numbers are for increasing or decreasing the tempo.

**[P] Send MIDI Clock**  
When this button is toggled, a 24ppqn clock is sent out to other devices as well as signals for start, stop, and reset.
![Clock Internal](img/flipiii_Clock-Internal.png)

## Clock - External
**[Q] External MIDI Source**  
This button sets the clock to look for an external MIDI signal. It responds to start, stop, and reset signals. EXT is now showing instead of the BPM display.

If the clock is set back to internal after using an external, the internal clock will reflect the previously used external clock (approximate).

**[R] Clock Divider**  
The external clock can be divided. The division is global for all other time-based events. The options are divide by:  
/1, /2, /4, /8, /16
![Clock External](img/flipiii_Clock-External.png)

## Tracks - Sequence, Modulation, & Drums
**[U] Sequencer & Modulation**  
By default, tracks 1 and 2 are melodic sequencers driven by Shift Registers A and B, with notes, velocities, and gates set on the Scale page. 

Either track can be switched to a MIDI CC modulation lane on the MIDI page, where the Scale page controls its range, quantization, and slew.

**[V] Drums**  
Tracks 3–6 each have a 16-step trigger row. The default to:  
Track 3 - Open Hi-Hat  
Track 4 - Closed Hi-Hat  
Track 5 - Snare Drum  
Track 6 - Bass Drum

Tap a step for an **OR** trigger, which fires whenever an active bit enters its column. 

Hold a step for a pulsing **AND** trigger, which only fires when all **AND** steps in that row have active bits simultaneously. 

Velocity is derived from the firing bit's stored value, scaled across 45–109. An accent of +16 is added to the average of **AND** triggers or simultaneous **OR** hits.
![Tracks Sequence Modulation and Drums](img/flipiii_Tracks-Drum.png)

## Scale - Sequencer Tracks
**[W] Scale**  
This button toggles the Scale page, where each register's output is shaped into musical notes or CC modulation values depending on the track's mode. The left side controls Shift Register A and the right side controls Shift Register B. 

Scale settings are not stored in the buffer as they are chosen randomly from the active options on each trigger, even with locked loops. A default setting **[BB]** is selected if all options on a row are turned off (except on the keyboard, which mutes the track when empty).

**[X] Gate Length**  
This row shows the active gate length probabilities. They are:  
12, 25, 38, 50, 65, 80, 100.

**[Y] Velocity**  
This row shows the active velocity probabilities. They are:  
18, 36, 54, 72, 91, 109, 127.

**[Z] Octave**  
This row shows the active octave probabilities centered around MIDI note 60. They are:  
3, -2, -1, 0, +1, +2, +3.

**[AA] Notes**  
This row shows the active notes as a small 12-note keyboard.
![Scale Sequencer Tracks](img/flipiii_Scale-SEQ.png)

## Scale - Modulation Tracks
Modulation tracks have a different set of defaults and controls from sequencer tracks and are optimized for MIDI CC output.

**[CC] Slew**  
This row controls how smoothly the CC value glides from one step to the next. Enabling only the leftmost button (0%) produces crisp, stepped jumps, while enabling higher values creates smooth, modulation.

**[DD] Depth / Window**  
This row sets the minimum and maximum CC range using the lowest and highest enabled buttons (18–127). If only one button is active, the window runs from 0 up to that level.

**[EE] Offset**  
This row Shifts the entire modulation window up or down (up to ±48 CC values). Use this to change the center point of the modulation.

**[FF] Quantizer**  
This row snaps the CC output to 12 evenly spaced positions across the active window, from 0% to 100%. With all 12 keys enabled, quantization is bypassed (closest note still lights up). Turning all keys off mutes CC output.
![Scale Sequencer Tracks](img/flipiii_Scale-SEQ.png)

## MIDI - Notes & Channels
**[GG] Notes & MIDI**  
This button toggles the Notes and MIDI page and shows the settings for each track. Each track can play a different MIDI note and be on a different MIDI channel.

**[HH] MIDI In Settings**  
The button toggles the MIDI In settings view and defaults to ALL.

**[II] MIDI Out Settings**  
The button toggles the MIDI Out settings view and defaults to 1 for tracks 1 & 2, and 10 for tracks 3-6.

**[JJ] MIDI Track Select**  
This button column selects the track to edit for the MIDI channel value. MIDI channels can range from OFF to 16. 

**[KK] Track Type and CC**  
Theses buttons set the tracks to SEQ (sequencer track) or a CC value (modulation track) .

**[LL] Drum Track Note**  
MIDI notes can range from 0 to 127. The notes for tracks 3–6 are:  
46, 42, 38, 36.

**[MM] Increments**  
The two sets of buttons next to the number display are for increasing or decreasing the note number or MIDI channel.
![MIDI Notes and Channels](img/flipiii_MIDI-Note.png)

## MIDI - Presets & CCs
[NN] MIDI Presets
Presets are only for saving MIDI configurations across all tracks. Presets can be saved by holding a slot for 2 seconds and loaded by pressing a slot.

Presets are numbered 1-8. In diii you will see files that look like this:  
pset_flipiii_1.lua

Global preset:
pset_flipiii_100.lua
serves as a global state memory. It recalls the last loaded preset to run when the script starts. It is updated when selecting any preset.

**MIDI CCs**
Flipiii has many functions that can be controlled from a momentary foot switch or any device that can send continuous control signals. This is the list of available controls and their (Hold Function):
| CC Number | Function | Hold Function |
| :--- | :--- | :--- |
CC 102 | Play/Stop | Reseed |
CC 103 | Reset | Recall Buffer |
CC 104 | A - Clock Divider | Tie |
CC 105 | A - Bit Flip | Bit Clear |
CC 106 | A - Lock | Invert Lock |
CC 107 | Chain A & B | Unison |
CC 108 | B - Lock | Invert |
CC 109 | B - Bit Flip | Bit Clear |
CC 110 | B - Clock Divider | Tie |
CC 111 | Flip | Store Buffer |
CC 112 | A - Corrupt Level | - |
CC 113 | B - Corrupt Level | - |

![MIDI Presets and CCs](img/flipiii_MIDI-Presets.png)

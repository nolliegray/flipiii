# flipiii
A bit-flipping generatve sequencer for Monome Grid using iii

Current Version 1.0.0

![fipiii 1.0](img/flipiii_1.0_thumbnail.jpg)

## Overview
Flipiii is an generative, 6-track sequencer based on the probability of bits flipping in two parallel shift registers to determine notes and gates. The first two tracks can be for melody or modulation and the last four tracks are for drum triggers.

Each shift register is up to 16 steps and can be locked, corrupted, bit-flipped, and clock divided to give control over the way the sequence changes.

The two shift registers, A and B, can be chained together and have their buffers stored to return to a previous sequence. Tracks 1, 3, and 4 share shift register A, while tracks 2, 5, and 6 share shift register B. However, hitting the flip control swaps those designations and points those tracks to the opposite buffer.

Flipiii is inspired by the Music Thing Modular Turing Machine and Pulses and the Moog Labyrinth.

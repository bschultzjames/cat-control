# USB protocol: Scarlett 6i6, 1st generation

Implemented in `Sources/scarlett.c`. USB ID `1235:8012`.

## Two dangers

1. **Never send a source number above 25.** 27 produced loud garbage on real hardware. `Settings.load` rejects such files.
2. **Never read `CS_MEM` with `wValue` 0x0004 on unit 0x3c.** The refocus-scarlett-mixer project reports that it hangs the 6i6 until it is power-cycled. This app never does it, and it hasn't been tried here.

## Requests

Class control requests to endpoint 0, sent with IOKit `DeviceRequestTO`. The device doesn't have to be opened or claimed, so macOS keeps its audio driver.

| Field | Value |
| --- | --- |
| `bmRequestType` | 0x21 to set, 0xA1 to get |
| `bRequest` | 1 (CUR) for controls, 3 (MEM) for meters, sync and save |
| `wIndex` | unit << 8 |
| Data | little-endian, 2 bytes, or 1 byte where noted |

## Controls

Outputs, inputs, strips and buses count from 0.

| Unit | wValue | Meaning |
| --- | --- | --- |
| 0x01 | 0x0901 + i | Input 1-2: 1 = instrument, 0 = line |
| 0x01 | 0x0b01 + i | Input 1-2: pad |
| 0x01 | 0x0803 + i | Input 3-4: high gain |
| 0x0a | 0x0200 | Master volume, dB x 256, signed |
| 0x0a | 0x0201 + out | Output volume, dB x 256, signed |
| 0x0a | 0x0100 | Master mute, 1 = muted |
| 0x0a | 0x0101 + out | Output mute, 1 = muted |
| 0x28 | 0x0100 | Clock, 1 byte: 1 internal, 2 S/PDIF |
| 0x32 | 0x0600 + strip | Source of each of the 18 mixer strips |
| 0x33 | out | Source of each of the 6 outputs |
| 0x34 | channel | Source of each of the 6 recording channels |
| 0x3c | (strip << 3) + bus | Mixer gain, dB x 256, signed; -128 dB is off, +6 dB is the most |

The app keeps the master volume at 0 dB and does its monitor level per output.

### MEM requests on unit 0x3c

| wValue | Direction | Meaning |
| --- | --- | --- |
| 0 | get | 6 input meters, 16-bit |
| 1 | get | 8 mix meters |
| 3 | get | 12 DAW meters |
| 2 | get | Sync, 1 byte: 1 = locked |
| 0x5a | set | Data 0xa5: save the current settings inside the unit |

DAW meters freeze at their last value when no app is playing, rather than falling to zero.

## Sources

| Number | Source |
| --- | --- |
| -1 | Off |
| 0-11 | DAW 1-12 |
| 12-15 | Input 1-4 |
| 16-17 | S/PDIF in L, R |
| 18-25 | Mix bus A-H |

The app's **strip order is different**: inputs 1-4, S/PDIF in, then DAW 1-12. `Settings.stripSource` converts. DAW channel `n` from 0 is strip `n + 6`.

## Outputs

0-1 are line outputs 1/2 and HP 1. 2-3 are line outputs 3/4 and HP 2. 4-5 are S/PDIF.

## Limits

- Volumes, routing and gains can't be read back. The app keeps its own copy.
- The hardware mono switch doesn't work on the 6i6, so mono is summed in the mix matrix.
- The unit has no DSP for effects. EQ and plug-ins run on the Mac.
- At high sample rates there are fewer channels, so the audio engine needs 44.1 or 48 kHz.

# Developing Cat Control

## Build and test

```sh
./build.sh                          # deletes and recreates build/
swiftc Sources/Settings.swift tests/main.swift -o build/obj/t && build/obj/t
```

The tests cover levels, panning, solo, mono, reserved channels, file migration and unsafe source numbers. They don't touch the hardware.

## Look at the interface without the hardware

```sh
"build/Cat Control.app/Contents/MacOS/CatControl" --snapshot out.png -page 0
```

It draws your saved settings with made-up meters, sends nothing and saves nothing. Options:

| Option | Shows |
| --- | --- |
| `-page 0` / `-page 1` | Mixer / Routing |
| `-showAll YES` | Unused channels |
| `eq` | EQ on |
| `plug` | Example plug-ins on Input 3/4 |
| `plug split` | The same on a split pair |
| `plug panel` | The plug-in panel alone |
| `mono` | Split channels and mixes |

## Tools

| Tool | Use |
| --- | --- |
| `tools/plugtest.m` | Loads one AU, runs audio through it, reports timing and window size |
| `tools/listentest.c` + `analyse.py` | Measures the EQ against its file through the real hardware, using inaudible noise |
| `tools/squealtest.sh` + `silentstream.c` | Listening test: opens silent audio streams to show whether USB traffic alone brings on a noise |
| `tools/icon.swift` | Draws the icon, a cat in the back of a guitar cabinet |
| `tools/icon-original.swift` | Makes the first icon |

```sh
# after ./build.sh
clang -fobjc-arc -Wno-deprecated-declarations tools/plugtest.m build/obj/plugin.o -framework AppKit -framework AudioToolbox \
  -framework AVFoundation -framework CoreAudioKit -framework QuartzCore -o build/obj/plugtest
build/obj/plugtest list
build/obj/plugtest "Nolly X"

clang -Wno-deprecated-declarations tools/listentest.c build/obj/{scarlett,engine,plugin}.o -framework IOKit -framework CoreAudio \
  -framework AppKit -framework AudioToolbox -framework CoreAudioKit -framework AVFoundation -o build/obj/listentest
P="$HOME/Library/Application Support/cat-control/Profiles/YOUR PROFILE.txt"
build/obj/listentest /tmp/rec.f32 "$P" && python3 tools/analyse.py /tmp/rec.f32 "$P"
```

Run `listentest` with the app's EQ and plug-ins off. It uses DAW 9 and changes recording routing, so choose **Resend settings to the Scarlett** afterwards.

## Common changes

- **A new hardware control:** add it to `Settings` as an optional stored field, map it in `Model.desired`, then add the view. Add its number to [PROTOCOL.md](PROTOCOL.md).
- **A new level rule:** change `Settings.gain` or `volume` and add a check in `tests/main.swift`.
- **Another Scarlett model:** the USB ID is in `scar_open`, the device name in `findScarlett`, and channel counts are fixed throughout. Unit numbers differ between models, so check the Linux driver first.
- **VST3 support:** would need Steinberg's SDK and a second host beside `Plugin`. `PlugRT` and `plug_render` are the parts the engine uses.
- **Microphone prompts:** `build.sh` signs with a code-signing certificate named "Cat Apps Local Signing" if the keychain has one, so macOS remembers permissions between builds. Without it, the build is signed ad hoc and macOS asks again each time.

## Traps

- Use one audio IOProc per process.
- Don't run the test tool's noise and the engine in the same process.
- Stop the app with a normal quit. A forced kill leaves the guard to clean up, which is fine but skips the last save.
- To test plug-ins without a permission prompt, run the app's binary from a terminal that already has microphone access.
- Changing the source of a mixer strip that is in use is audible.

## What has been checked

On a real 6i6 at 48 kHz:

- All source numbers, mixer gains and the outputs-to-jacks mapping
- EQ within 0.3 dB of its file; 295 samples (6.1 ms) round trip
- A flat AU EQ on Input 3/4 in all three modes, judged by meters
- The guard process, including a control run without it
- Archetype Nolly X loading and showing its window in the app

With `plugtest` only: Archetype Gojira X, MixBox, Blackhole, AmpliTube 5 and TONEX processed audio. Archetype John Mayer X loaded but was silent. Morgan Amps Suite didn't open.

## Not checked yet

- Save to Scarlett
- Changing sample rate or clock source from the app
- PFL, Listen, Mono and the per-output buttons on hardware
- EQ and plug-ins running together
- A guitar played through an amp plug-in, and long sessions
- Opening at login after a real restart

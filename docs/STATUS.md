# Beta status

Version 4.4 beta 2. Tested on one Scarlett 6i6 (1st generation) with an Apple silicon Mac on macOS 26.

## Tested on hardware

- Mixing, routing, levels and metering
- Headphone EQ on HP 2, within 0.3 dB of its file, about 6 ms delay
- Plug-in audio path in all three channel modes, using a flat EQ plug-in
- Return to the direct signal if the app crashes

## Not tested yet

- Playing a guitar through an amp plug-in, and long sessions
- EQ and plug-ins running together
- Save to Scarlett
- Changing sample rate or clock source
- Compare, PFL, Listen, Mono and the output buttons
- Opening at login after a restart

## Known problems

- macOS asks for microphone access again after each update.
- Some plug-ins don't open or stay silent: Morgan Amps Suite and Archetype John Mayer X did on the test Mac. The cause isn't known.
- A high-pitched whine can come from USB noise when other USB gear also feeds the inputs. See [Problems](USER_GUIDE.md#problems).

## Reporting a problem

Say which Mac and macOS version you have, what you clicked, what you heard or saw, and which plug-in was loaded, if any.

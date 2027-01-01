# Cat Control user guide

Cat Control, the **C**ontrolled **A**udio **T**erminal, runs the 1st-generation Scarlett 6i6.

## First run

The Scarlett can't report its current volumes or routing. The app therefore starts from a known setup: Mac audio on every output at -20 dB, inputs recording as normal. **Apply starting setup** sends it. After that the app remembers your settings and resends them whenever the Scarlett connects.

Changes are temporary in the hardware. Power-cycling the unit restores what was last saved inside it. **Presets > Save to Scarlett** replaces that saved copy, so the unit starts up your way without the app. The EQ and plug-ins can't be stored there.

## Which output is which

| Socket | Follows |
| --- | --- |
| Monitor outputs 1/2 | Outputs 1/2 |
| Headphones 1 | Outputs 1/2, the same signal as the monitors |
| Headphones 2 | Outputs 3/4, so it can have its own mix |

The front Monitor knob is analogue and affects only the rear line outputs.

## Mixer

Each tab is a separate mix. The master strip on the right sets where that mix is heard.

- **Interlocked circles** mean a stereo pair. Click to split it into two mono channels, shown as **one circle** each. Click again to link them. This applies to every mix. The master strip has the same button for the mix itself.
- Linking takes the left channel's settings. Splitting pans the channels hard left and right, so nothing changes by ear. The exception is an input with plug-ins; see below.
- **M** mutes, **S** solos within this mix, and **PFL** plays one channel alone before its fader. PFL and **Listen** (hold) play on the output chosen in Routing > Options.
- The left number is the fader and the right number is the highest level reached. Click the meter or that number to reset it. The light above the meter means clipping.
- **Show unused channels** reveals channels whose fader is off in this mix. Inputs 1-4 and DAW 1/2 always show.
- Double-click a name to rename it. Double-click a pan knob to centre it.
- **Inst/Line**, **Pad** and **High/Low** set the input stage.

"DAW 1/2" is what your Mac plays. DAW 3-12 are extra outputs you can pick in Logic.

## Plug-ins

![Plug-in panel](images/plugins.png)

Click **+ Plug-in** on Input 1/2 or 3/4. The button is green while plug-ins are running and yellow if one has a problem.

| Mode | Use it for |
| --- | --- |
| Stereo input | A stereo source on both inputs |
| Mono input, stereo output | One guitar into an amp plug-in with stereo effects |
| Mono | One input, summed to mono |

If the plug-in has its own Mono/Stereo input switch, as Neural DSP's do, set it to match.

- Choosing a mono mode splits the pair and keeps the plug-ins on the first input. Choosing Stereo input links it again.
- Your DAW records the dry signal.
- Delay is about 6 ms at the default 64-sample buffer, plus the plug-in's own. Raise **Buffer** if you hear crackles.
- Plug-ins need 44.1 or 48 kHz.
- Knob changes inside a plug-in are saved with your settings and presets, but the app's Undo doesn't cover them.

Don't send DAW audio to the channels the app is using:

| In use | Reserved |
| --- | --- |
| Plug-ins on Input 1/2 | DAW 5/6, plus DAW 3/4 with stereo output from a mono input |
| Plug-ins on Input 3/4 | DAW 7/8, plus DAW 9/10 with stereo output from a mono input |
| Headphone EQ | DAW 11/12 and recording channels 5/6 |

Only AU effects are listed. VSTs aren't supported, and Intel-only AUs are hidden because they are too slow to play through.

## Headphone mode (Amp Cat)

No headphone profile comes with the app. Open the headphone menu and choose **Import headphone EQ**, pick the jack, then switch on **Headphone mode**. Sherlock wakes up when it's on. Hold **Compare** to hear your headphones without the EQ at a matched level, and let go to bring it back. It reads ParametricEQ `.txt` files. On HP 1 the monitors get the EQ too, because they share a signal.

## Routing

![Routing](images/routing.png)

A stereo pair has one source menu. Click its circles to choose left and right separately. **Recording** decides what your DAW receives.

## Monitor section

The large knob sets every output under monitor control. The 1-4 buttons on the output cards show each output's state: blue is under monitor control and red is muted. Right-click for fixed full level, which ignores the knob and can be very loud.

Mono works only for outputs that play a mix.

## Problems

| Symptom | Try |
| --- | --- |
| No sound | Read the output card: it says if the output is muted, unrouted or playing an empty mix |
| EQ or plug-ins don't start | System Settings > Privacy & Security > Microphone > Cat Control |
| Plug-in "couldn't open" | Check it opens and is activated in Logic, then click **Retry** |
| Plug-in "Skipped" | The app closed while opening it last time. **Retry** tries again |
| Crackles | Raise Buffer |
| High-pitched whine, often when the EQ or a plug-in starts | USB noise through a ground loop. Unplug the USB cable of any modeler or other gear that also feeds the inputs |
| Hardware and app disagree | Presets > Resend settings to the Scarlett |
| "No sync lock" | Set sync to Internal unless an S/PDIF source is connected |

If the app crashes, a helper process puts inputs and outputs back on their direct paths.

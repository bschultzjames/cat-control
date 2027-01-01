# Cat Control design notes

## Name and icon

"Cat Control" is for the cat in the icon, and CAT also stands for Controlled Audio Terminal. The icon is modeled on Sherlock, the Amp Cat, a gray and white ragdoll who once got stuck in the back of a guitar cabinet. The red cable is a nod to the Scarlett. Headphone mode is the headphone EQ, also called Amp Cat. It has one switch, like a pedal: Sherlock is awake when it's on and asleep when it's off. Compare is held down, so it can't be left on by mistake. The tubes are EL84s.

## Principles

- Match the options of Scarlett MixControl, and look like current console software.
- Say "Input" and "Output" in full. Audio from the Mac is "DAW".
- Pairs start linked.
- One mix per output pair by default, so changing the headphones never changes the speakers unless they share a jack.
- Never fail silently: output cards say why an output is quiet, and the direct signal returns if processing stops.

## Stereo and mono symbols

Checked in December 2026 before choosing the link button:

| Product | Linked | Split |
| --- | --- | --- |
| Scarlett MixControl | Lit blue button with two interlocked circles, above M and S | Same button, unlit |
| [Focusrite Control 2](https://userguides.focusrite.com/hc/en-gb/articles/37290503835410-Using-Focusrite-Control-2-with-your-Clarett-8Pre) | Two interlocked circles, one row | One circle, two rows |
| [Logic Pro](https://help.apple.com/logicpro/mac/10.2.1/en.lproj/lgcp45c6e19a.html) | Two interlocked circles, two meter columns | One circle, one column |
| [UAD Console](https://help.uaudio.com/hc/en-us/articles/25351484855828) | One strip; a lit LINK switch | Two strips side by side |
| [RME TotalMix FX](https://docs.rme-audio.de/aoxd/811-1c_channel_strip/) | "Stereo" switch in channel settings | Two channels, panned hard left and right |

The app uses interlocked circles in MixControl's position, a single circle when split, two strips side by side, and Focusrite's one-row-or-two layout in Routing. No clear description of the symbol turned up for MOTU, PreSonus, Audient or SSL. The unlit MixControl state is inferred from its manual.

## Differences from MixControl

- All 18 sources always have a strip, so sources aren't assigned to channels.
- Stereo link applies to every mix.
- PFL plays on HP 2 by default. MixControl used outputs 1/2.

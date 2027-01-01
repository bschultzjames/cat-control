<img src="docs/images/icon.png" width="128" alt="Cat Control icon: a grumpy gray and white cat looking out of the back of a guitar cabinet">

# Cat Control

**C.A.T.: Controlled Audio Terminal**

A Mac app that controls the **1st-generation Focusrite Scarlett 6i6**, which Focusrite's own software no longer supports. It covers the options of the original Scarlett MixControl and adds a headphone EQ and AU plug-ins on the inputs.

![Mixer](docs/images/mixer.png)

> **Beta.** It has been tested on one Scarlett 6i6, and some features haven't been tried on hardware yet. Start with your volume down and your headphones off. See [what's tested](docs/STATUS.md).

## What it does

- Mixer: 4 stereo or 8 mono mixes of all 18 sources, with pan, mute, solo, PFL, stereo link and metering
- Routing: any source to any output or recording channel
- Monitor section: level, dim, mute, mono, and control over each output
- Headphone mode (Amp Cat): an EQ for your headphones from ParametricEQ `.txt` files, on HP 1 or HP 2
- Up to four AU effects on each of inputs 1-4, in stereo, mono to stereo, or mono
- Presets, undo/redo, menu bar controls and open at login

No driver or admin rights are needed. It works only with USB ID `1235:8012`.

## Meet Sherlock, the Amp Cat

Amp Cat is based on my real cat, Sherlock. He got stuck in the back of my Vox guitar rig, and the idea came from there. He's okay now, and he's awesome.

<img src="docs/images/sherlock.jpg" width="600" alt="The real Sherlock, a fluffy gray and white cat, glaring out of the back of a cream Vox speaker cabinet">

In the app, he shows you whether headphone mode is on.

| On | Off |
| --- | --- |
| <img src="Resources/amp-cat.png" width="400" alt="Headphone mode on: a gray and white cat wide awake in the back of an amp, with glowing tubes"> | <img src="Resources/amp-cat-asleep.png" width="400" alt="Headphone mode off: the same cat asleep, with the tubes dark"> |

## Install

You need a 1st-generation Scarlett 6i6 and an Apple silicon Mac on macOS 14.4 or later.

1. Download the zip from this project's **Releases** page and open it.
2. Drag **Cat Control** to Applications and open it. macOS will block it, because the app isn't registered with Apple.
3. Go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.
4. Turn your volume down, then click **Apply starting setup** in the app.
5. Click **Allow** if macOS asks for the microphone. The EQ and plug-ins need it to hear the Scarlett. Nothing is recorded.

To remove it, turn off **Open at login** if you turned it on, quit, and delete the app and `~/Library/Application Support/cat-control`.

Have another 1st-generation Scarlett? Try [scarlett-mixcontrol-1stgen](https://github.com/MarecekW/scarlett-mixcontrol-1stgen), which covers the whole range.

## Build it yourself

Needs an Apple silicon Mac on macOS 14.4 or later, and the Command Line Tools (`xcode-select --install`). Xcode isn't needed.

```sh
./build.sh
```

Quit any running copy, then replace the installed one:

```sh
rm -rf "/Applications/Cat Control.app"
ditto "build/Cat Control.app" "/Applications/Cat Control.app"
open "/Applications/Cat Control.app"
```

macOS asks for microphone access the first time the EQ or a plug-in runs, and again after every rebuild unless you sign with your own certificate. See [Development](docs/DEVELOPMENT.md).

## Documentation

| Read | For |
| --- | --- |
| [Beta status](docs/STATUS.md) | What has been tested, and known problems |
| [User guide](docs/USER_GUIDE.md) | Using the app, and fixing common problems |
| [Architecture](docs/ARCHITECTURE.md) | How the code and the audio paths fit together |
| [USB protocol](docs/PROTOCOL.md) | Every control the hardware accepts, and what to avoid |
| [Development](docs/DEVELOPMENT.md) | Tests, tools, how to make common changes, what is still untested |
| [Design notes](docs/DESIGN.md) | Why the interface works the way it does |
| [Changelog](CHANGELOG.md) | What changed in each version |

**Before changing any USB code, read [the two dangers](docs/PROTOCOL.md#two-dangers).** One wrong value makes loud noise and one read hangs the unit.

## Headphone profiles

No profiles are included, because they belong to the people who made them. Please don't add any to this repo.

## Credits

- Control numbers: the Linux kernel driver, `sound/usb/mixer_scarlett.c`
- Headphone jack wiring and the hang warning: [triffski/refocus-scarlett-mixer](https://github.com/triffski/refocus-scarlett-mixer)
- Feature list: Focusrite's Scarlett 6i6 user guide, pages 19-30

No code was copied from these projects. This is not a Focusrite product, and Focusrite has no part in it. Scarlett and Focusrite are their owners' trademarks.

## License

[MIT](LICENSE). Free to use, change and share, with no warranty.

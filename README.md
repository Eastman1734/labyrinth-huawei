# Labyrinth for Huawei WATCH

**English** | [Русский](README.ru.md)

A tilt-controlled ball-in-a-maze game for Huawei WATCH 5 and WATCH 6 (HarmonyOS, ArkTS).
Tilt your wrist and roll the ball through a round maze to the hole in the center.

This is a port of [Labyrinth for Wear OS](https://github.com/Eastman1734/labyrinth).

> **Status.** The game core and the app logic are ported 1:1 and checked automatically against
> the original (see [How the port was checked](#how-the-port-was-checked)). The app has **not yet been
> built in DevEco Studio or run on a watch**. Please read
> [docs/PORT-NOTES.ru.md](docs/PORT-NOTES.ru.md) (in Russian), section "Проверить на часах", before the first run.

<table>
<tr>
<td align="center"><img src="docs/images/screens/01-splash.png" width="260" alt="Splash screen"><br>Splash screen</td>
<td align="center"><img src="docs/images/screens/02-easy-blue.png" width="260" alt="Easy level"><br>An easy level (cool blue)</td>
<td align="center"><img src="docs/images/screens/03-mid-green.png" width="260" alt="Mid-tier level"><br>A mid-tier level (green)</td>
</tr>
<tr>
<td align="center"><img src="docs/images/screens/04-parallax.png" width="260" alt="Parallax walls"><br>The walls lean with the tilt of the watch</td>
<td align="center"><img src="docs/images/screens/05-hard-red.png" width="260" alt="Hard level"><br>A hard level (red)</td>
<td align="center"><img src="docs/images/screens/06-neutral-tilt.png" width="260" alt="Setting the neutral tilt"><br>Long press sets the current tilt as neutral</td>
</tr>
</table>

These screenshots were taken on the original Wear OS version. The HarmonyOS port draws the same scene
with the same game code; it has no screenshots of its own yet.

## Where it comes from

Labyrinth is inspired by the Soviet ball-in-a-maze puzzle: a round handheld toy with
concentric ring walls, where you tilt the toy in your hands and try to bring a small ball
to the center.

The goal was to make that old puzzle genuinely interesting on a watch, and that is hard.
The screen is tiny, there is no toy to hold, and a flat dot sliding around feels like
nothing. So the ball behaves like a real one: it speeds up as it rolls, slows down on its
own and bounces off the walls. The mazes are built so that the passages are always wide
enough for the ball, and every level has exactly one way through.

The people who tested it liked it.

## The game

- **30 levels** in six tiers, from 5 to 10 rings. Inside a tier the way to the center gets
  longer from level to level. The color of the maze shows the difficulty: cool blue for easy
  levels, then green, yellow, and finally red. Your best time on every level is saved.
- **Super game.** An endless mode: the game generates a new maze every time, always at the
  hardest size (10 rings). For each level it builds 8 candidates and keeps the one with the
  longest way through, so there are no easy levels here. Your longest streak is saved as a
  record.
- **Ball physics.** The ball rolls like a solid sphere, with rolling resistance, bounces off
  the walls and friction. The gyroscope counts too: turn your wrist and the ball is pushed
  by that as well. Gravity, bounciness, friction and vibration can be tuned in Settings.
- **Looks and sound.** The walls lean as you tilt the watch (parallax), hard hits give a
  short haptic tap, the menu plays 8-bit music, and after the last level there is a
  pixel-art ending.
- **10 languages:** English, Russian, Spanish, French, German, Portuguese, Italian,
  Chinese (Simplified), Japanese, Korean.
- **Battery friendly:** when you hold the watch still, the game stops redrawing the screen.

### Controls

Tilt the watch to roll the ball. Tap to pause. Long press sets the current tilt as neutral.
(On the watch, the system "back" swipe also pauses the game and steps back through menus.)

## Install

There are no prebuilt releases yet. Build the HAP in DevEco Studio 5.x (HarmonyOS SDK 5.0.0 / API 12 or newer):
open this folder as a project, set up debug signing (*File > Project Structure > Signing Configs*), then run it on
the watch. On the watch, turn on Developer mode and debugging over Wi-Fi, connect with `hdc tconn <ip:port>`
([guide](https://github.com/Explore-In-HMOS/how-to-install-debug-hap-files)), and press *Run* in DevEco Studio or use
`hdc install`. Details and a checklist of what to verify on the first run:
[docs/PORT-NOTES.ru.md](docs/PORT-NOTES.ru.md).

## How the port was checked

The game core is written in the ArkTS subset of TypeScript and is a line-by-line port of the Kotlin core.
The same files run in Node.js, where they are compared with data recorded from the **original Kotlin code**:

- all 30 mazes, their solutions and the Super game generator are identical to the original;
- the ball trajectories match the original to within 6·10⁻⁹ px (a few billionths of a pixel) over 30-40 seconds of play, and the
  autopilot clears all 30 levels in exactly the same number of frames;
- all 690 strings (69 keys x 10 languages), the pixel-art ending (frame by frame) and the 8-bit music (byte by byte)
  are identical;
- the code passes Huawei's own ArkTS linter, and every platform API call is checked against the SDK declarations.

```
npm install
npm run check      # types, SDK check, API levels, ArkTS linter, 54 tests
```

## License

- Free for non-commercial use and for testing.
- If you like the game, please pay US$1 per copy.
- Companies, corporations and other organizations: use only under an agreement and a paid
  contract with me, the author.

To pay or to discuss an agreement, contact me through my GitHub profile
([@Eastman1734](https://github.com/Eastman1734)). The full text is in
[LICENSE.txt](LICENSE.txt) and is the one that counts.

## More pictures

These images are rendered from the game's own code (the maze generator and the physics
engine), not screenshots of the watch. The core of the HarmonyOS port is verified to be identical,
so they apply to it as well.

All 30 levels:

![All 30 levels](docs/images/1-levels-overview.png)

Super game levels:

![Super game](docs/images/4-super-game.png)

<details>
<summary>More renders</summary>

One route to the center. Every maze is perfect: fully connected, with exactly one way from
the outer ring to the hole.

![Solution path](docs/images/2-solution-path.png)

A ball path produced by the physics engine, steered by tilt only.

![Ball path](docs/images/3-ball-physics-trail.png)

Solution length grows through the campaign and stays high in the Super game.

![Difficulty by solution length](docs/images/5-difficulty-curve.png)

</details>

---

Made by Alex Balin & Claude.

# Pong (FPGA, pure Verilog)

Pong against an AI paddle in hardwired logic: no CPU, no software, no frame
buffer. A small state machine moves the ball and the paddles once a frame, and
a handful of comparators decide the colour of every pixel as the beam passes
it. On top of the classic game there is a score display, a ball that speeds up
during a rally, and a dashed net.

Course project 1 of 2110597 Graphics System Architecture, Chulalongkorn
University.

**Play it:** [open in the VGA Playground](https://vga-playground.com/?repo=https://github.com/xHexlabx/fpga-pong),
then turn on Gamepad mode.

![Pong, 0-1, the ball about to be served](images/playground_score.png)

## Controls

| Action | VGA Playground, Gamepad mode | ALINX AX7010 board |
| --- | --- | --- |
| paddle up | arrow up | `key[1]` |
| paddle down | arrow down | `key[2]` |
| new game, scores to 0 | `t` (start) or `s` (select) | `key[0]` |

Without Gamepad mode the playground's `ui_in` switches work too. They are
toggles, so each one counts as held while it is on: `ui_in[0]` = up,
`ui_in[1]` = down, `ui_in[7]` = new game.

## Rules

- You play the left paddle. The right paddle is an AI that follows the ball,
  at the same 3 px per frame as yours.
- Miss the ball and the other side gets a point. The ball is then served from
  the paddle that missed.
- The scoreboard counts to 9 and stops there. A new game sets it back to 0-0.
- The ball starts at 5 px per frame across and 3 px per frame up or down.
  Every 5 paddle hits in a rally, either paddle's, add 1 to both, up to 9 and
  7. Each new point starts slow again.

## How it works

```
vga_timing --> x, y, HS, VS --> pong --> RGB --> output stage --> screen
                                 ^
                              buttons
```

- **`vga_timing.v`** counts through a 640x480@60 frame (800x525 with
  blanking, 25.175 MHz pixel clock) and gives every pixel its `x`, `y`.
- **`pong.v`** is the game. Its logic is clocked by the rising edge of VS, so
  it runs once a frame, in vertical blanking: nothing moves while it is being
  drawn. Two states: `NEW_GAME` serves the ball, `PLAY` moves it, bounces it
  off the top and bottom, and tests it against the paddles and the two side
  walls.
- **Drawing** is comparators only. The ball, the paddles and the net are
  boxes; a pixel belongs to one if its `x`, `y` fall inside. The score digits
  come from a 5x7 font in a `case` table (`digit_font.v`), drawn at 5x. Where
  they overlap, the ball wins over the paddles and digits, and those win over
  the net. Everything else is black.

### Two builds, one game

| | VGA Playground | ALINX AX7010 board |
| --- | --- | --- |
| Top module | `src/tt_um_hextex_pong.v` | `hdl/top.v` |
| Game | `pong.v`, `vga_timing.v`, `digit_font.v` in `src/` | the same three files in `hdl/`, byte for byte |
| Input | gamepad (`src/gamepad_pmod_rx.v`) or `ui_in` switches | 4 push buttons |
| Output | Tiny VGA pins, 2 bits per colour | HDMI, 8 bits per colour, TMDS encoded and serialised in the FPGA |
| Clock | 25.175 MHz from the playground | 50 MHz -> 25.175 MHz through a Clocking Wizard |

The playground loads a project in Tiny Tapeout format: `info.yaml`, and every
source file in the `src/` folder beside it. The board build takes everything
from `hdl/`. That is why the three game files exist twice;
`sim/run_tb_tt.sh` refuses to run if the two copies differ.

`tt_um_hextex_pong.v` does two things beyond rewiring the pins:

- **Buttons are handed to the game once a frame.** Because `pong.v` reads them
  on the rising edge of VS, the top samples the gamepad and the switches at
  the first pixel of each picture, 492 lines away from that edge. The game
  never sees a button change while it is reading it.
- **A new game is held for two frames.** The playground's reset is a pulse far
  shorter than a frame, and one frame of reset is not enough for `pong.v`: the
  first frame restarts the game and clears the score, and only the second
  drops a miss that was still pending, which would otherwise be scored right
  after the reset. On the board a finger on the button always lasts longer
  than that, so `hdl/top.v` needs no such thing.

## Files

| File | What it is |
| --- | --- |
| `info.yaml` | Tiny Tapeout project file; the playground reads it |
| `src/tt_um_hextex_pong.v` | playground top: gamepad and switches in, Tiny VGA out |
| `src/pong.v` | the game: state machine, ball and paddle physics, AI, score, drawing |
| `src/vga_timing.v` | 640x480@60 timing and pixel coordinates |
| `src/digit_font.v` | 5x7 font for the digits 0-9 |
| `src/gamepad_pmod_rx.v` | receiver for the playground's gamepad |
| `hdl/top.v` | AX7010 top: clocking, button synchronisers, HDMI |
| `hdl/hdmi_tx.v`, `hdl/tmds_encoder.v`, `hdl/oserdes_tmds.v` | HDMI output: TMDS 8b/10b encoder and `OSERDESE2` serialisers |
| `constraints/ax7010_pong.xdc`, `scripts/create_project.tcl` | AX7010 pins, and the script that makes the Vivado project |
| `sim/tb_tt.v`, `sim/run_tb_tt.sh`, `sim/frames_to_png.py` | test of the playground top |

## Verification

`sim/tb_tt.v` drives `tt_um_hextex_pong` through its real pins only (`clk`,
`rst_n`, `ui_in`), with a copy of the playground's own gamepad signalling, and
reads the picture back off `uo_out` with the playground's bit mapping. The
position of every sample is worked out from the sync pulses, the way a monitor
does it.

```sh
sim/run_tb_tt.sh          # the whole test: Verilator if on PATH, else Icarus
sim/run_tb_tt.sh quick    # Icarus Verilog, up to the gamepad checks
```

Results, with the whole test run as a Verilator 5.054 binary (756 frames, about
two minutes):

- The game files in `src/` and `hdl/` are identical.
- Sync on the pins: 96-clock hsync, 2-line vsync, 800 clocks a line and 525
  lines a frame, without one fault in 396,900 lines, resets included.
- Four frames (the serve, mid-rally, a 0-1 score, after a reset) match a
  re-drawing from the game's state registers at every one of their 800x525
  samples, blanking included.
- `ui_in[0]` and `ui_in[1]` move the paddle exactly 3 px a frame while on (5
  frames: 15 px, 8 frames: 24 px) and not at all once off.
- Gamepad up and down move it; start and select each start exactly one new
  game.
- A point is played out with the paddle parked at the top: the AI takes it
  after 451 frames and the scoreboard shows 0-1.
- `ui_in[7]` holds the game in reset while on, then serves at 0-0.
- A 10-clock `rst_n` pulse, sent just after vsync while a miss is still
  pending, ends at 0-0. With the two-frame hold cut to one frame this check
  fails, the miss scored as 0-1, which is the case the hold is there for.

Icarus Verilog runs the same file. `quick` (61 frames, stopping before the
points are played) passes in about three and a half minutes; the whole test
would take most of an hour there.

Checked live as well, on 2026-12-19, by opening the playground link above in
headless Chrome. It fetched `info.yaml` and the five sources, built them and
ran the game at about 43 frames a second. With Gamepad mode on, holding arrow
up took the paddle to the top edge, arrow down took it to the bottom edge, and
`t` put the score back to 0-0.

The playground's Verilator (4.205, `-Wall`) prints six warnings, all in
`pong.v`: four width truncations in the digit lookup, the unused `clk` input,
and a `case` without a default. They do not stop the build, but the playground
marks the `pong.v` tab for them. `pong.v` is the board build's file, so it is
left as it is.

## Building for the AX7010

With Vivado on `PATH`:

```sh
vivado -mode batch -source scripts/create_project.tcl
```

Open `vivado_project/ax7010_pong.xpr`, run **Generate Bitstream**, then
**Open Hardware Manager -> Auto Connect -> Program Device**. The board is
HDMI only; plug the monitor into its HDMI port.

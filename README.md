# ROEZFETCH

**Personalized terminal identity & system dashboard, written in pure Bash.**
Like Neofetch, but the logo is *your name* in ASCII art.

![ROEZFETCH preview](assets/preview.png)

```text
██████╗  ██████╗ ███████╗███████╗    OS       : Ubuntu 22.04 LTS
██╔══██╗██╔═══██╗██╔════╝╚══███╔╝    Host     : thinkpad-x390
██████╔╝██║   ██║█████╗    ███╔╝     Kernel   : Linux 6.5.0-44-generic
██╔══██╗██║   ██║██╔══╝   ███╔╝      Uptime   : 2 hours, 37 minutes
██║  ██║╚██████╔╝███████╗███████╗    CPU      : Intel(R) Core(TM) i5-8365U (8)
╚═╝  ╚═╝ ╚═════╝ ╚══════╝╚══════╝    Memory   : 2.1 GiB / 7.7 GiB
                                     Storage  : 120.0 GiB / 476.0 GiB
Good Morning, ROEZ!                  Terminal : XFCE Terminal
```

## Features

- Your name or numbers as shadow-style ASCII art (`█` letters with a `╗ ║ ╝` outline; A-Z, 0-9, spaces).
- Solid colors and gradients, true-color with automatic 256 / 16 / no-color fallback.
- System dashboard: OS, hostname, kernel, uptime, CPU, memory, storage, terminal.
- Time-based greeting, or your own text.
- Three layouts (`compact`, `boxed`, `stacked`) that adapt to narrow terminals.
- JSON config and an interactive first-run setup.
- One self-contained script: no build step, no dependencies beyond Bash and coreutils, fully offline.

## Install

Needs **Bash 4.4 or newer** (Kali, Debian, Ubuntu, Fedora, Arch and WSL all have it) and the
standard tools `df`, `stty` and `nproc`.

```bash
git clone https://github.com/hamz-dev69/roezfetch.git
cd roezfetch
sudo make install
```

That copies the script to `/usr/local/bin/roezfetch`. Re-running it overwrites an older copy,
so it is always safe. Other targets:

| Command | What it does |
|---|---|
| `sudo make install` | install to `/usr/local/bin` |
| `make install-user` | install to `~/.local/bin` (no sudo; that folder must be in your `PATH`) |
| `sudo make uninstall` / `make uninstall-user` | remove it again |
| `make test` | run the test suite |
| `make` | list the targets |

Options: `sudo make install PREFIX=/opt/roez`, `make install DESTDIR=/tmp/stage`.

No `make`? The ASCII glyphs are built into the script, so that single file is all you need:

```bash
sudo install -m 755 roezfetch /usr/local/bin/roezfetch
```

Run it from anywhere:

```bash
roezfetch
```

No install at all? `bash roezfetch` works from the cloned folder.

### Show it on every new terminal

```bash
echo 'roezfetch' >> ~/.zshrc    # zsh (Kali default)
echo 'roezfetch' >> ~/.bashrc   # bash
```

### Update / uninstall

```bash
git pull && sudo make install
sudo make uninstall
```

## Usage

```bash
roezfetch                  # first run starts the setup, later runs just print
roezfetch --setup          # run the interactive setup again
roezfetch --config my.json # use another config file
roezfetch --no-color       # plain output
roezfetch --width 80       # force terminal width (handy for screenshots)
roezfetch --version
```

### First-run setup

1. Enter your username
2. Choose solid color or gradient
3. Pick the colors (presets or your own)
4. Automatic or custom greeting
5. Pick the dashboard layout
6. Preview, then save (`y`), use once (`n`) or start over (`r`)

Press `Ctrl+D` to cancel the setup (defaults are used for that run, nothing is saved).

## Configuration

The config is `~/.config/roezfetch/config.json` (or `$XDG_CONFIG_HOME/roezfetch/config.json`).
`config.example.json` in this repository is the public template. Edit the file by hand or
re-run `--setup`.

```json
{
    "username": "ROEZ",
    "color_mode": "gradient",
    "solid_color": "cyan",
    "gradient_colors": ["purple", "pink"],
    "greeting": "auto",
    "show_ascii": true,
    "show_system_info": true,
    "layout": "compact"
}
```

| Key | Values | Default |
|---|---|---|
| `username` | up to 24 characters; letters, digits, spaces are drawn as ASCII art | OS user |
| `color_mode` | `solid`, `gradient` | `gradient` |
| `solid_color` | `red green blue cyan magenta yellow white` (also `purple pink orange` or `#rrggbb`) | `cyan` |
| `gradient_colors` | list of 2 or more colors (names or `#hex`) | `["purple", "pink"]` |
| `greeting` | `"auto"` or custom text; `{username}` and `{greeting}` are replaced | `auto` |
| `show_ascii` | `true`, `false` | `true` |
| `show_system_info` | `true`, `false` | `true` |
| `layout` | `compact`, `boxed`, `stacked` | `compact` |

Invalid values never crash the script: they are reported on stderr and replaced by the
default. A broken `config.json` is never overwritten.

### Greeting schedule (`"greeting": "auto"`)

| Local time | Greeting |
|---|---|
| 05:00-10:59 | Good Morning |
| 11:00-14:59 | Good Afternoon |
| 15:00-17:59 | Good Day |
| 18:00-04:59 | Good Evening |

Custom example: `"greeting": "Welcome back, {username}!"` prints `Welcome back, ROEZ!`.

## ASCII library customization

```text
library/
├── letters/   A.txt ... Z.txt
└── numbers/   0.txt ... 9.txt
```

The glyphs are built into the script. The files in `library/` are editable copies (the test
suite checks that they match the built-in ones). To change a glyph, copy the folder and edit:

```bash
mkdir -p ~/.config/roezfetch && cp -r library ~/.config/roezfetch/
```

Files in `~/.config/roezfetch/library/letters|numbers/` replace the built-in glyph with the same
name; no rebuild is needed.

- One file per character; the file name is the character (`R.txt` draws `R`).
- Draw with any characters (default `█`, box-drawing `═║╔╗╚╝` and `▄▀` for the Q tail).
- Keep all glyphs the same height (the default font is 6 rows tall).
- Glyph widths may differ (`I` is 3 wide, `M` is 11). Short rows are padded to the glyph width.
  Glyphs touch each other: the `╗ ║ ╝` shadow column is what separates letters. Words are
  separated by 4 spaces.
- Unreadable or empty override files produce a warning and the built-in glyph is kept.
- Characters without a glyph (`-`, `!`, emoji...) are skipped and reported; accents are folded
  (`É` becomes `E`); lowercase is drawn as uppercase.

## Color customization

- **Solid:** set `"color_mode": "solid"` and `"solid_color"`.
- **Gradient:** set `"color_mode": "gradient"` and `"gradient_colors"`. Presets:
  Purple to Pink, Blue to Cyan, Red to Orange, Green to Cyan. Custom example:
  `["#ff8800", "red", "#6a00ff"]`. The gradient runs left to right across the ASCII art.
- Colors too dark for a dark background are lightened automatically.
- Terminal support is detected automatically: true-color, then 256, then 16 colors.
  Output is plain when piped, when `NO_COLOR` is set, or when `TERM=dumb`.
  `FORCE_COLOR=1` forces color when piped.

## Testing

```bash
make test                          # everything (same as: bash tests/run_tests.sh)
bash tests/run_tests.sh config     # only tests whose name contains "config"
```

About 120 tests covering JSON parsing, rendering (single/multi-character, digits, spaces,
unsupported characters, wrapping), solid and gradient colors and their fallbacks, config
validation and saving, greeting boundaries, system-info parsing, the three layouts against
golden output, small terminal widths, the command line, and the interactive setup.

## Platform support

| Platform | Status |
|---|---|
| Linux (including WSL) | Full: every dashboard field |
| macOS | Needs Bash 4.4+ (`brew install bash`); some fields show `Unavailable` |

System information is read from `/proc`, `/etc/os-release` and `df`; a field that cannot be read
shows `Unavailable` and the rest still work.

## Project structure

```text
roezfetch/
├── roezfetch             the whole program (one script)
├── Makefile                make install / uninstall / test
├── README.md
├── LICENSE
├── .gitignore
├── config.example.json     public config template
├── library/
│   ├── letters/            A.txt ... Z.txt   (editable copies of the built-in glyphs)
│   └── numbers/            0.txt ... 9.txt
├── tests/
│   └── run_tests.sh
└── assets/
    └── preview.png
```

## Troubleshooting

| Problem | Fix |
|---|---|
| `command not found` | Run `sudo make install` again from inside the `roezfetch` folder. |
| `bash 4.4 or newer is required` | Update Bash (on macOS: `brew install bash`). |
| No colors | Output is piped, `NO_COLOR` is set, or `TERM=dumb`. Try `FORCE_COLOR=1 roezfetch`. |
| Colors look banded | Terminal lacks true-color. Set `COLORTERM=truecolor` if it supports it. |
| Broken or gappy letters | Use a monospace font with box-drawing support (DejaVu Sans Mono, JetBrains Mono, Nerd Fonts) and line spacing 1.0. |
| `#`, `=`, `+` instead of blocks | Locale is not UTF-8; the ASCII fallback is used. Switch to a UTF-8 locale. |
| Layout is stacked | Terminal is too narrow for side-by-side (about 80+ columns for a 4-letter name). Widen it or use a shorter name. |
| `Unavailable` in a field | That value could not be read on this system; the rest still work. |
| Warning about config | `config.json` has an invalid value. Fix it or run `roezfetch --setup`. |
| Start over | Delete `~/.config/roezfetch/config.json` and run again. |

## License

MIT, see [LICENSE](LICENSE).

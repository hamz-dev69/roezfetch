# ROEZFETCH

**Personalized terminal identity & system dashboard.**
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

- Your name or numbers as shadow-style ASCII art (solid `█` letters with a `╗ ║ ╝` outline; A-Z, 0-9, spaces), built from editable `.txt` glyph files.
- Solid colors and gradients, true-color with automatic 256-color / 16-color / no-color fallback.
- System dashboard: OS, hostname, kernel, uptime, CPU, memory, storage, terminal.
- Time-based greeting, or your own custom text.
- Three layouts (`compact`, `boxed`, `stacked`) that adapt to narrow terminals.
- JSON config + interactive first-run setup. Works fully offline, no GUI.

## Installation

Requires **Python 3.8+**. Linux is the primary platform; Windows works where noted below.

```bash
git clone https://github.com/hamz-dev69/roezfetch.git
cd roezfetch
pip install -r requirements.txt   # optional
chmod +x main.py
sudo ln -sf "$PWD/main.py" /usr/local/bin/roezfetch
```

Run it from anywhere:

```bash
roezfetch
```

> Keep the `roezfetch` folder where it is. The command points to it, so moving or deleting it breaks the command.

### Show it on every new terminal

```bash
echo 'roezfetch' >> ~/.zshrc    # zsh (Kali default)
echo 'roezfetch' >> ~/.bashrc   # bash
```

### Uninstall

```bash
sudo rm /usr/local/bin/roezfetch
```

### Troubleshooting

| Problem | Fix |
|---|---|
| `command not found` | Re-run the `ln -sf` line from inside the `roezfetch` folder. |
| `Permission denied` | Run `chmod +x main.py`. |
| Command stopped working after moving the folder | Re-run the `ln -sf` line from the new location. |
`psutil` is the only dependency and it is optional: without it ROEZFETCH falls back to
`/proc` (Linux) or Windows system calls.

## Usage

```bash
python3 main.py              # first run starts the setup, later runs just print
python3 main.py --setup      # run the interactive setup again
python3 main.py --config my.json   # use another config file
python3 main.py --no-color   # plain output
python3 main.py --width 80   # force terminal width (handy for screenshots)
python3 main.py --version
```

Optional: run it on every new terminal by adding `python3 /path/to/roezfetch/main.py` to
`~/.bashrc` or `~/.zshrc`.


```bash
sudo cp -r roezfetch /opt/roezfetch
sudo chown -R $USER: /opt/roezfetch
sudo chmod +x /opt/roezfetch/main.py
sudo ln -s /opt/roezfetch/main.py /usr/local/bin/roezfetch
```

### First-run setup

1. Enter your username
2. Choose solid color or gradient
3. Pick the colors (presets or your own)
4. Automatic or custom greeting
5. Pick the dashboard layout
6. Preview, then save (`y`), use once (`n`) or start over (`r`)

## Configuration

Settings live in `config.json` next to `main.py` (git-ignored). `config.example.json` is the
public template. Edit the file by hand or re-run `--setup`.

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

Invalid values never crash the program: they are reported on stderr and replaced by the default.
The old `ascii_style` key from v1.0 is ignored if still present.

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

- One file per character; the file name is the character (`R.txt` draws `R`).
- Draw with any characters (default `█`, box-drawing `═║╔╗╚╝` and `▄▀` for the Q tail).
- Keep all glyphs the same height so words line up (the default font is 6 rows tall).
- Glyph widths may differ (`I` is 3 wide, `M` is 11). Short rows are padded to the glyph width,
  so keep trailing spaces if a glyph needs room on the right. Glyphs touch each other: the
  `╗ ║ ╝` shadow column is what separates letters. Words are separated by 4 spaces.
- Missing or unreadable files produce a warning and a placeholder box instead of a crash.
- Characters without a glyph (`-`, `!`, emoji...) are skipped and reported; accents are folded
  (`É` becomes `E`); lowercase is drawn as uppercase.

## Color customization

- **Solid:** set `"color_mode": "solid"` and `"solid_color"`.
- **Gradient:** set `"color_mode": "gradient"` and `"gradient_colors"`. Presets:
  Purple to Pink, Blue to Cyan, Red to Orange, Green to Cyan. Custom example:
  `["#ff8800", "red", "#6a00ff"]`. The gradient runs left to right across the ASCII art.
- Colors too dark for a dark background are lightened automatically.
- Terminal support is detected automatically: true-color, then 256, then 16 colors.
  Output is plain when piped or when `NO_COLOR` is set. `FORCE_COLOR=1` forces color.

## Testing

```bash
python3 -m unittest discover -s tests -v
```

Covers single/multi-character and numeric rendering, spaces, solid and gradient colors,
config creation/loading/validation, greeting boundaries, system info (with and without
psutil), invalid config, and small terminal widths.

## Dependencies

| Package | Use | Required |
|---|---|---|
| Python 3.8+ | runtime | yes |
| `psutil` | memory, uptime, process info | no (stdlib fallbacks) |

## Project structure

```text
roezfetch/
├── main.py                 entry point, layout, interactive setup
├── requirements.txt
├── README.md
├── LICENSE
├── .gitignore
├── config.example.json     public config template
├── library/
│   ├── letters/            A.txt ... Z.txt
│   └── numbers/            0.txt ... 9.txt
├── modules/
│   ├── ascii_renderer.py   load glyphs, render/wrap banners
│   ├── color_engine.py     solid + gradient ANSI colors, fallbacks
│   ├── system_info.py      OS and hardware detection
│   ├── greeting.py         time-based greetings
│   └── config_manager.py   load, validate, save JSON config
├── tests/
│   └── test_roezfetch.py
└── assets/
    └── preview.png
```

## Troubleshooting

| Problem | Fix |
|---|---|
| No colors | Output is piped, `NO_COLOR` is set, or `TERM=dumb`. Try `FORCE_COLOR=1 python3 main.py`. |
| Colors look banded | Terminal lacks true-color. Set `COLORTERM=truecolor` if it supports it. |
| Broken or gappy letters | Use a monospace font with box-drawing support (e.g. DejaVu Sans Mono, JetBrains Mono, Nerd Fonts) and line spacing 1.0. |
| `#`, `=`, `+` instead of blocks | Terminal encoding is not UTF-8; the ASCII fallback is used. Switch to a UTF-8 locale. |
| Layout is stacked | Terminal is too narrow for side-by-side (about 80+ columns for a 4-letter name). Widen it or use a shorter name. |
| `Unavailable` in a field | That value could not be read on this system; the rest still work. |
| Warning about config | `config.json` has an invalid value. Fix it or run `python3 main.py --setup`. |
| Start over | Delete `config.json` and run again. |

## License

MIT, see [LICENSE](LICENSE).

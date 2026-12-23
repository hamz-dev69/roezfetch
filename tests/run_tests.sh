#!/usr/bin/env bash
# ROEZFETCH test suite (pure bash).   Run:  bash tests/run_tests.sh
set -u
shopt -s extglob

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT=$ROOT/roezfetch
# shellcheck source=../roezfetch
source "$SCRIPT"
ensure_utf8_ctype

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
unset NO_COLOR FORCE_COLOR COLORTERM TERM_PROGRAM WT_SESSION XDG_CONFIG_HOME COLUMNS
export HOME=$TMP/home
mkdir -p "$HOME"

# ------------------------------------------------------------------ harness
T_FAILED=0
fail() { printf '    FAIL: %s\n' "$*"; T_FAILED=1; }
eq() {   # ACTUAL EXPECTED [MESSAGE]
    if [[ $1 != "$2" ]]; then
        fail "${3:-values differ}"
        printf '      expected: %q\n      actual:   %q\n' "$2" "$1"
    fi
}
ok() { if ! "$@"; then fail "expected success: $*"; fi; }
no() { if "$@"; then fail "expected failure: $*"; fi; }
has() { [[ $1 == *"$2"* ]] || fail "${3:-"missing '$2'"} in: $1"; }
hasnt() { [[ $1 != *"$2"* ]] || fail "${3:-"unexpected '$2'"} in: $1"; }

strip_ansi() { REPLY=${1//$'\e'\[*([0-9;])m/}; }

FAKE_K=(OS Host Kernel Uptime CPU Memory Storage Terminal)
FAKE_V=("Test Linux 1.0" box "Linux 6.1" "2 hours, 37 minutes" "Test CPU 9000 @ 3.0GHz (8)" "2.1 GiB / 7.7 GiB" "120.0 GiB / 476.0 GiB" "XFCE Terminal")
fake_info() { INFO_K=("${FAKE_K[@]}"); INFO_V=("${FAKE_V[@]}"); }

# env_default [COLS] : plain, UTF-8, 8 o'clock, default config with user ROEZ
env_default() {
    ENV_COLS=${1:-100}; ENV_SUPPORT=none; ENV_HOUR=8; ENV_UNICODE=1; ENV_LIBDIR=''
    config_defaults
    C_USERNAME=ROEZ
    ascii_reset
    fake_info
}
dash() { build_dashboard given; }   # fills DASH_LINES / DASH_NOTES from INFO_K/INFO_V
widest() {   # LINES... -> REPLY (visible width of the widest)
    local l w=0
    for l in "$@"; do strip_ansi "$l"; if (( ${#REPLY} > w )); then w=${#REPLY}; fi; done
    REPLY=$w
}
lines_eq() {   # name of expected array ; compares with DASH_LINES
    local -n _exp=$1
    eq "${#DASH_LINES[@]}" "${#_exp[@]}" "line count"
    local i
    for i in "${!_exp[@]}"; do eq "${DASH_LINES[i]-}" "${_exp[i]}" "line $i"; done
}
sandbox() { rm -rf "$TMP/sb"; mkdir -p "$TMP/sb"; REPLY=$TMP/sb; }

GOLDEN_COMPACT=(
"██████╗  ██████╗ ███████╗███████╗    OS       : Test Linux 1.0"
"██╔══██╗██╔═══██╗██╔════╝╚══███╔╝    Host     : box"
"██████╔╝██║   ██║█████╗    ███╔╝     Kernel   : Linux 6.1"
"██╔══██╗██║   ██║██╔══╝   ███╔╝      Uptime   : 2 hours, 37 minutes"
"██║  ██║╚██████╔╝███████╗███████╗    CPU      : Test CPU 9000 @ 3.0GHz (8)"
"╚═╝  ╚═╝ ╚═════╝ ╚══════╝╚══════╝    Memory   : 2.1 GiB / 7.7 GiB"
"                                     Storage  : 120.0 GiB / 476.0 GiB"
"Good Morning, ROEZ!                  Terminal : XFCE Terminal"
)
GOLDEN_BOXED=(
"██████╗  ██████╗ ███████╗███████╗    ╭───────────────────────────────────────╮"
"██╔══██╗██╔═══██╗██╔════╝╚══███╔╝    │ OS       : Test Linux 1.0             │"
"██████╔╝██║   ██║█████╗    ███╔╝     │ Host     : box                        │"
"██╔══██╗██║   ██║██╔══╝   ███╔╝      │ Kernel   : Linux 6.1                  │"
"██║  ██║╚██████╔╝███████╗███████╗    │ Uptime   : 2 hours, 37 minutes        │"
"╚═╝  ╚═╝ ╚═════╝ ╚══════╝╚══════╝    │ CPU      : Test CPU 9000 @ 3.0GHz (8) │"
"                                     │ Memory   : 2.1 GiB / 7.7 GiB          │"
"Good Morning, ROEZ!                  │ Storage  : 120.0 GiB / 476.0 GiB      │"
"                                     │ Terminal : XFCE Terminal              │"
"                                     ╰───────────────────────────────────────╯"
)
GOLDEN_STACKED=(
"██████╗  ██████╗ ███████╗███████╗"
"██╔══██╗██╔═══██╗██╔════╝╚══███╔╝"
"██████╔╝██║   ██║█████╗    ███╔╝"
"██╔══██╗██║   ██║██╔══╝   ███╔╝"
"██║  ██║╚██████╔╝███████╗███████╗"
"╚═╝  ╚═╝ ╚═════╝ ╚══════╝╚══════╝"
""
"Good Morning, ROEZ!"
""
"OS       : Test Linux 1.0"
"Host     : box"
"Kernel   : Linux 6.1"
"Uptime   : 2 hours, 37 minutes"
"CPU      : Test CPU 9000 @ 3.0GHz (8)"
"Memory   : 2.1 GiB / 7.7 GiB"
"Storage  : 120.0 GiB / 476.0 GiB"
"Terminal : XFCE Terminal"
)

# =================================================================== JSON
t_json_parses_config_like_object() {
    ok json_parse '{"username": "ROEZ", "n": 5, "ok": true, "none": null, "list": ["a", "b"]}'
    eq "${#CFG_KEYS[@]}" 5
    eq "${CFG_KEYS[*]}" "username n ok none list"
    eq "${CFG_TYPE[*]}" "str num bool null arr"
    eq "${CFG_STR[0]}" ROEZ
    eq "${CFG_STR[2]}" true
    eq "${ITEM_S[4:0]}${ITEM_S[4:1]}" ab
    eq "${CFG_DESC[4]}" '["a", "b"]'
    eq "$J_ROOT_T" obj
}
t_json_escapes_and_unicode() {
    ok json_parse '{"s": "a\n\"b\" \u00e9 \ud83d\ude00 \\ \/ \t"}'
    eq "${CFG_STR[0]}" $'a\n"b" é 😀 \\ / \t'
}
t_json_empty_containers() {
    ok json_parse '{}'; eq "${#CFG_KEYS[@]}" 0
    ok json_parse ' [ ] '; eq "$J_ROOT_T" arr
    ok json_parse '{"a": [], "b": {}}'; eq "${CFG_DESC[0]}|${CFG_DESC[1]}" '[]|{...}'
}
t_json_rejects_bad_input() {
    local bad
    for bad in '' '{' '{"a": }' '[1,]' '{} x' '{"a" 1}' '"abc' 'tru' '[1 2]' "{'a': 1}" '{"a": 01}' '{"a": 1.}' '{"a": -}' \
               '{"a": "\x"}' '{"a": "\u12"}' '{"a": "\ud83d"}' '{"a": "\ude00"}' $'{"a": "x\ty"}' '{"a":1,}' '{,}'; do
        no json_parse "$bad"
    done
}
t_json_error_reports_line() {
    no json_parse $'{\n"a": ?\n}'
    has "$J_ERR" "line 2"
    has "$J_ERR" "unexpected character"
}
t_json_numbers() {
    local n
    for n in 0 1 -1 1.5 -1.5e3 2E+10 0.0; do ok json_parse "{\"a\": $n}"; eq "${CFG_STR[0]}" "$n"; done
}
t_json_nesting_limit() {
    local deep='' i
    for (( i = 0; i < 40; i++ )); do deep+='['; done
    for (( i = 0; i < 40; i++ )); do deep+=']'; done
    no json_parse "{\"a\": $deep}"
    has "$J_ERR" "nesting too deep"
    ok json_parse '{"a": [[[1]]]}'
}
t_json_quote() {
    json_quote $'a"b\\c\n'; eq "$REPLY" '"a\"b\\c\n"'
    json_quote "é"; eq "$REPLY" '"é"'
    json_quote $'\x01'; eq "$REPLY" '"\u0001"'
    json_quote $'tab\there'; eq "$REPLY" '"tab\there"'
    json_quote ''; eq "$REPLY" '""'
}
t_json_quote_roundtrip() {
    local s=$'he said "hi"\t\\ {username} ╗ & \\n \e'
    json_quote "$s"
    ok json_parse "{\"s\": $REPLY}"
    eq "${CFG_STR[0]}" "$s"
}
t_json_describe_values() {
    ok json_parse '{"a": "x", "b": 5, "c": false, "d": ["a", null], "e": {"k": 1}}'
    eq "${CFG_DESC[0]}|${CFG_DESC[1]}|${CFG_DESC[2]}|${CFG_DESC[3]}|${CFG_DESC[4]}" '"x"|5|false|["a", null]|{...}'
}

# =================================================================== greeting
t_greeting_schedule() {
    local -A want=([0]="Evening" [4]="Evening" [5]="Morning" [10]="Morning" [11]="Afternoon" [14]="Afternoon"
                   [15]="Day" [17]="Day" [18]="Evening" [23]="Evening" [08]="Morning" [09]="Morning")
    local h
    for h in "${!want[@]}"; do time_greeting "$h"; eq "$REPLY" "Good ${want[$h]}" "hour $h"; done
}
t_greeting_auto_and_custom() {
    build_greeting ROEZ auto 8; eq "$REPLY" "Good Morning, ROEZ!"
    build_greeting ROEZ AUTO 8; eq "$REPLY" "Good Morning, ROEZ!"
    build_greeting ROEZ "  auto  " 8; eq "$REPLY" "Good Morning, ROEZ!"
    build_greeting ROEZ "Welcome back, {username}!" 8; eq "$REPLY" "Welcome back, ROEZ!"
    build_greeting ROEZ "{greeting} {username}" 8; eq "$REPLY" "Good Morning ROEZ"
    build_greeting ROEZ "" 8; eq "$REPLY" "Good Morning, ROEZ!"
    build_greeting ROEZ "Hello there" 20; eq "$REPLY" "Hello there"
    build_greeting 'A&B*' "Hi {username} & {username}" 8; eq "$REPLY" "Hi A&B* & A&B*"
}
t_local_hour_in_range() {
    local_hour
    (( REPLY >= 0 && REPLY < 24 )) || fail "hour $REPLY"
}

# =================================================================== colors
t_color_parse() {
    ok parse_color CYAN; eq "$PC_R $PC_G $PC_B" "80 220 240"
    ok parse_color "  red "; eq "$PC_R $PC_G $PC_B" "255 85 85"
    ok parse_color "#ff0000"; eq "$PC_R $PC_G $PC_B" "255 0 0"
    ok parse_color ff0000; eq "$PC_R $PC_G $PC_B" "255 0 0"
    ok parse_color f00; eq "$PC_R $PC_G $PC_B" "255 0 0"
    ok parse_color "#FFAA00"; eq "$PC_R $PC_G $PC_B" "255 170 0"
    ok parse_color "##abc"; eq "$PC_R $PC_G $PC_B" "170 187 204"
    local bad
    for bad in nope '' '#12345' '#gggggg' '*' '@' '[a-z]' 'red green' '1234567'; do no parse_color "$bad"; done
}
t_color_required_colors_exist() {
    local c
    for c in red green blue cyan magenta yellow white purple pink orange; do ok is_valid_color "$c"; done
    for c in "${GRADIENT_PRESET_STOPS[@]}"; do local s; for s in $c; do ok is_valid_color "$s"; done; done
    eq "${#GRADIENT_PRESET_NAMES[@]}" 4
    eq "${#SOLID_COLORS[@]}" 7
}
t_color_solid_rendering() {
    ENV_SUPPORT=truecolor
    build_scheme solid red
    local in=(AB CD) out=()
    colorize_array out in
    eq "${out[0]}" $'\e[38;2;255;85;85mAB\e[0m'
    eq "${out[1]}" $'\e[38;2;255;85;85mCD\e[0m'
    in=("A B"); colorize_array out in
    eq "${out[0]}" $'\e[38;2;255;85;85mA B\e[0m' "a space inside a run keeps one escape"
    in=("  "); colorize_array out in
    eq "${out[0]}" "  " "blank text is not coloured"
}
t_color_gradient_rendering() {
    ENV_SUPPORT=truecolor
    build_scheme gradient cyan purple pink
    eq "${#SCH_R[@]}" 2
    scheme_at 0 10; eq "$SA_R $SA_G $SA_B" "160 100 255"
    scheme_at 9 10; eq "$SA_R $SA_G $SA_B" "255 110 180"
    local in=("██████████") out=() n
    colorize_array out in
    n=${out[0]//[^$'\e']/}
    (( ${#n} > 4 )) || fail "expected many colour changes, got ${#n}"
    strip_ansi "${out[0]}"; eq "$REPLY" "██████████"
    scheme_at 0 1; eq "$SA_R $SA_G $SA_B" "160 100 255" "single column"
}
t_color_multi_stop_gradient() {
    build_scheme gradient cyan red '#00ff00' blue
    eq "${#SCH_R[@]}" 3
    scheme_at 5 11; eq "$SA_R $SA_G $SA_B" "$(( SCH_R[1] )) $(( SCH_G[1] )) $(( SCH_B[1] ))" "midpoint is the middle stop"
    scheme_at 0 11; eq "$SA_R" "${SCH_R[0]}"
    scheme_at 10 11; eq "$SA_R $SA_G $SA_B" "${SCH_R[2]} ${SCH_G[2]} ${SCH_B[2]}"
}
t_color_bad_gradient_falls_back_to_solid() {
    build_scheme gradient green nope red
    eq "${#SCH_R[@]}" 1
    eq "${SCH_R[0]} ${SCH_G[0]} ${SCH_B[0]}" "80 250 123"
    build_scheme solid nonsense
    eq "${SCH_R[0]} ${SCH_G[0]} ${SCH_B[0]}" "80 220 240" "unknown solid colour -> cyan"
    build_scheme gradient cyan
    eq "${#SCH_R[@]}" 1 "no gradient colours -> solid"
}
t_color_fallbacks() {
    build_scheme gradient cyan purple pink
    local in=("██") out=()
    ENV_SUPPORT=256; colorize_array out in; has "${out[0]}" '38;5;'
    ENV_SUPPORT=16; colorize_array out in
    [[ ${out[0]} == $'\e[3'* || ${out[0]} == $'\e[9'* ]] || fail "16-colour code: ${out[0]@Q}"
    ENV_SUPPORT=none; colorize_array out in; eq "${out[0]}" "██"
    in=(); colorize_array out in; eq "${#out[@]}" 0
}
t_color_quantising() {
    rgb_to_256 0 0 0; eq "$REPLY" 16
    rgb_to_256 255 255 255; eq "$REPLY" 231
    rgb_to_256 255 0 0; eq "$REPLY" 196
    rgb_to_256 128 128 128; eq "$REPLY" 244
    rgb_to_256 248 248 248; eq "$REPLY" 255
    rgb_to_256 7 7 7; eq "$REPLY" 16
    rgb_to_16 255 0 0; eq "$REPLY" 91
    rgb_to_16 0 255 255; eq "$REPLY" 96
    rgb_to_16 255 255 255; eq "$REPLY" 97
    local c code
    for c in "0 0 0" "0 0 40" "30 30 30"; do
        rgb_to_16 $c; code=$REPLY
        (( code != 30 && code != 34 && code != 90 )) || fail "dark colour $c -> $code"
    done
}
t_color_contrast() {
    ensure_contrast 0 0 40
    (( EC_R + EC_G + EC_B > 40 )) || fail "dark colour not lifted"
    ensure_contrast 255 255 255; eq "$EC_R $EC_G $EC_B" "255 255 255"
    ensure_contrast 160 100 255; eq "$EC_R $EC_G $EC_B" "160 100 255" "purple already readable"
    ensure_contrast 0 0 0
    (( EC_R > 0 && EC_B > 0 )) || fail "black not lifted"
    (( 2126 * LIN[EC_R] + 7152 * LIN[EC_G] + 722 * LIN[EC_B] >= 2000000000 )) || fail "still too dark"
}
support_of() {   # IS_TTY VAR=value... -> REPLY
    local is_tty=$1 kv; shift
    REPLY=$(
        unset NO_COLOR FORCE_COLOR COLORTERM TERM_PROGRAM WT_SESSION TERM
        for kv in "$@"; do export "$kv"; done
        detect_support_with "$is_tty"; printf '%s' "$COLOR_SUPPORT"
    )
}
t_color_detect_support() {
    support_of 1 COLORTERM=truecolor TERM=xterm; eq "$REPLY" truecolor
    support_of 1 COLORTERM=24bit; eq "$REPLY" truecolor
    support_of 1 TERM=xterm-256color; eq "$REPLY" 256
    support_of 1 TERM=xterm; eq "$REPLY" 16
    support_of 1 TERM=dumb; eq "$REPLY" none
    support_of 1; eq "$REPLY" none
    support_of 1 COLORTERM=truecolor NO_COLOR=1; eq "$REPLY" none
    support_of 1 COLORTERM=truecolor NO_COLOR=; eq "$REPLY" truecolor "empty NO_COLOR is ignored"
    support_of 0 COLORTERM=truecolor; eq "$REPLY" none
    support_of 0 COLORTERM=truecolor FORCE_COLOR=1; eq "$REPLY" truecolor
    support_of 1 WT_SESSION=abc TERM=xterm-256color; eq "$REPLY" truecolor
    support_of 1 TERM_PROGRAM=vscode; eq "$REPLY" truecolor
    support_of 1 TERM=xterm-direct; eq "$REPLY" truecolor
    support_of 0 FORCE_COLOR=1; eq "$REPLY" 16
}
t_color_paint_and_dim() {
    ENV_SUPPORT=truecolor
    paint hello 1 2 3 1; eq "$REPLY" $'\e[1;38;2;1;2;3mhello\e[0m'
    paint hello 1 2 3 0; eq "$REPLY" $'\e[38;2;1;2;3mhello\e[0m'
    dim x; eq "$REPLY" $'\e[2mx\e[0m'
    ENV_SUPPORT=none
    paint hello 1 2 3 1; eq "$REPLY" hello
    dim x; eq "$REPLY" x
}
t_div_round_even() {
    div_round_even 5 2; eq "$REPLY" 2
    div_round_even 7 2; eq "$REPLY" 4
    div_round_even 9 4; eq "$REPLY" 2
    div_round_even 11 4; eq "$REPLY" 3
    div_round_even 0 7; eq "$REPLY" 0
    div_round_even 10 5; eq "$REPLY" 2
}

# =================================================================== locale
t_locale_detection() {
    ok locale_is_utf8 ""
    ok locale_is_utf8 en_US.UTF-8
    ok locale_is_utf8 en_US.utf8
    ok locale_is_utf8 de_DE.UTF-8@euro
    ok locale_is_utf8 C
    ok locale_is_utf8 POSIX
    no locale_is_utf8 en_US.ISO-8859-1
    no locale_is_utf8 ja_JP.eucJP
}
t_locale_env_priority() {
    (unset LC_ALL LC_CTYPE LANG; terminal_supports_unicode) || fail "no locale -> unicode"
    (unset LC_ALL LC_CTYPE; LANG=en_US.ISO-8859-1; terminal_supports_unicode) && fail "LANG latin1"
    (unset LC_CTYPE; LC_ALL=C.UTF-8; LANG=en_US.ISO-8859-1; terminal_supports_unicode) || fail "LC_ALL wins"
    (LC_ALL=en_US.ISO-8859-1; LANG=C.UTF-8; terminal_supports_unicode) && fail "LC_ALL latin1 wins"
    return 0
}
t_utf8_ctype_counts_characters() {
    ensure_utf8_ctype
    local t='█╗é'
    eq "${#t}" 3
}

# =================================================================== ascii renderer
t_ascii_library_complete() {
    env_default
    ascii_init "" 1
    eq "${#ASCII_WARN[@]}" 0 "warnings"
    eq "$ASCII_HEIGHT" 6
    local c r w
    for (( i = 0; i < ${#SUPPORTED_CHARS}; i++ )); do
        c=${SUPPORTED_CHARS:i:1}
        [[ -n ${GLY_W[$c]+x} ]] || { fail "missing glyph $c"; continue; }
        w=${GLY_W[$c]}
        for (( r = 0; r < 6; r++ )); do eq "${#GLY_ROW["$c:$r"]}" "$w" "glyph $c row $r is ragged"; done
    done
    eq "${#GLY_W[@]}" 36
    eq "${GLY_W[I]}" 3; eq "${GLY_W[M]}" 11; eq "$ASCII_MIN_W" 11
}
t_ascii_builtin_matches_library_files() {
    env_default
    ascii_init "" 1
    local c d f r
    local -a rows
    for (( i = 0; i < ${#SUPPORTED_CHARS}; i++ )); do
        c=${SUPPORTED_CHARS:i:1}
        if [[ $c == [0-9] ]]; then d=numbers; else d=letters; fi
        f=$ROOT/library/$d/$c.txt
        [[ -f $f ]] || { fail "library file missing: $f"; continue; }
        mapfile -t rows <"$f"
        eq "${#rows[@]}" 6 "$c.txt rows"
        for (( r = 0; r < 6; r++ )); do eq "${GLY_ROW["$c:$r"]}" "${rows[r]}" "$c row $r differs from library/$d/$c.txt"; done
    done
}
t_ascii_single_character() {
    env_default; ascii_init "" 1
    ascii_render A
    eq "${#ASCII_OUT[@]}" 6
    trim "${ASCII_OUT[0]}"; eq "$REPLY" "█████╗"
    widest "${ASCII_OUT[@]}"; eq "$REPLY" 8
}
t_ascii_multiple_characters() {
    env_default; ascii_init "" 1
    ascii_render ROEZ
    eq "${#ASCII_OUT[@]}" 6
    eq "${ASCII_OUT[0]}" "██████╗  ██████╗ ███████╗███████╗"
    eq "${ASCII_OUT[5]}" "╚═╝  ╚═╝ ╚═════╝ ╚══════╝╚══════╝"
    widest "${ASCII_OUT[@]}"; eq "$REPLY" 33
}
t_ascii_lowercase_matches_uppercase() {
    env_default; ascii_init "" 1
    ascii_render ROEZ; local up=("${ASCII_OUT[@]}")
    ascii_render roez; eq "${ASCII_OUT[*]}" "${up[*]}"
}
t_ascii_spaces_between_words() {
    env_default; ascii_init "" 1
    ascii_render "AB CD"; widest "${ASCII_OUT[@]}"; eq "$REPLY" 36
    local one=("${ASCII_OUT[@]}")
    ascii_render "AB   CD"; eq "${ASCII_OUT[*]}" "${one[*]}"
    ascii_render "  AB CD  "; eq "${ASCII_OUT[*]}" "${one[*]}"
    ascii_render $'AB\tCD'; eq "${ASCII_OUT[*]}" "${one[*]}"
}
t_ascii_numbers() {
    env_default; ascii_init "" 1
    ascii_render 2026
    eq "${#ASCII_OUT[@]}" 6
    widest "${ASCII_OUT[@]}"; eq "$REPLY" 34
    local d
    for d in 0 1 2 3 4 5 6 7 8 9; do ascii_render "$d"; eq "${#ASCII_OUT[@]}" 6 "digit $d"; done
}
t_ascii_unsupported_characters_skipped() {
    env_default; ascii_init "" 1
    ascii_render "A-B!"; local out=("${ASCII_OUT[@]}")
    eq "${ASCII_SKIPPED[*]}" "- !"
    ascii_render AB; eq "${out[*]}" "${ASCII_OUT[*]}"
    eq "${#ASCII_SKIPPED[@]}" 0
    ascii_render "***"; eq "${#ASCII_OUT[@]}" 0 "only unsupported -> nothing"
    eq "${ASCII_SKIPPED[*]}" "*"
    ascii_render '[a-z] ? \ $x'; eq "${#ASCII_OUT[@]}" 6 "glob characters are taken literally"
}
t_ascii_accents_folded() {
    env_default; ascii_init "" 1
    ascii_render E; local e=("${ASCII_OUT[@]}")
    ascii_render É; eq "${ASCII_OUT[*]}" "${e[*]}"
    ascii_render é; eq "${ASCII_OUT[*]}" "${e[*]}"
    ascii_render SS; local ss=("${ASCII_OUT[@]}")
    ascii_render ß; eq "${ASCII_OUT[*]}" "${ss[*]}"
    ascii_render Ñoño; eq "${#ASCII_SKIPPED[@]}" 0
    eq "${#ASCII_OUT[@]}" 6
}
t_ascii_empty_input() {
    env_default; ascii_init "" 1
    ascii_render ""; eq "${#ASCII_OUT[@]}" 0
    ascii_render "   "; eq "${#ASCII_OUT[@]}" 0
}
t_ascii_wrapping() {
    env_default; ascii_init "" 1
    ascii_render ROEZ 12
    (( ${#ASCII_OUT[@]} > 6 )) || fail "expected wrapped banner"
    widest "${ASCII_OUT[@]}"; (( REPLY <= 12 )) || fail "too wide: $REPLY"
    ascii_render "ROEZ 2026" 40
    widest "${ASCII_OUT[@]}"; (( REPLY <= 40 )) || fail "too wide: $REPLY"
    local blank=0 l; for l in "${ASCII_OUT[@]}"; do [[ -z $l ]] && blank=1; done
    eq "$blank" 1 "rows separated by a blank line"
    ascii_render ROEZ 100; eq "${#ASCII_OUT[@]}" 6
    ascii_render ROEZ 33; eq "${#ASCII_OUT[@]}" 6 "exact fit"
    ascii_render ROEZ 32; (( ${#ASCII_OUT[@]} > 6 )) || fail "one column short must wrap"
}
t_ascii_missing_glyph_uses_placeholder() {
    env_default; ascii_init "" 1
    unset 'GLY_W[Q]'
    ascii_render AQ
    eq "${#ASCII_OUT[@]}" 6
    has "${ASCII_OUT[0]}" "████████"
    eq "$ASCII_PH_W" 8
    eq "${#ASCII_PH[@]}" 6
    eq "${ASCII_PH[2]}" "█      █"
}
t_ascii_override_files() {
    sandbox; local d=$REPLY
    mkdir -p "$d/letters"
    printf 'AB\nCD\n' >"$d/letters/A.txt"
    printf 'ignored' >"$d/letters/readme.txt"
    : >"$d/letters/b.TXT"
    printf '\t#\r\n\n\n' >"$d/letters/c.txt"
    env_default; ascii_init "$d" 1
    eq "${GLY_W[A]}" 2
    ascii_render A
    eq "${#ASCII_OUT[@]}" 6
    eq "${ASCII_OUT[0]}" "AB"
    eq "${ASCII_OUT[1]}" "CD"
    eq "${ASCII_OUT[2]}" ""
    eq "${GLY_W[B]}" 8 "empty override ignored, built-in kept"
    eq "${GLY_W[C]}" 5 "tab expanded, CR and blank rows dropped"
    local w found=0; for w in "${ASCII_WARN[@]}"; do [[ $w == "Empty glyph file: b.TXT" ]] && found=1; done
    eq "$found" 1 "warns about the empty file"
    ascii_reset
}
t_ascii_missing_override_dir_is_silent() {
    env_default; ascii_init "/definitely/not/here" 1
    eq "${#ASCII_WARN[@]}" 0
    eq "${#GLY_W[@]}" 36
}
t_ascii_fallback_without_unicode() {
    env_default; ENV_UNICODE=0; ascii_reset; ascii_init "" 0
    ascii_render "ROEZ 0Q"
    local l
    for l in "${ASCII_OUT[@]}"; do
        if printf '%s' "$l" | LC_ALL=C grep -q '[^ -~]'; then fail "non-ASCII output: $l"; fi
    done
    eq "${ASCII_OUT[0]:0:1}" "#"
    eq "${GLY_W[M]}" 11 "width unchanged by the fallback"
}
t_ascii_init_cache() {
    env_default; ascii_init "" 1
    GLY_W[A]=99
    ascii_init "" 1; eq "${GLY_W[A]}" 99 "same arguments reuse the loaded library"
    ascii_init "" 0; eq "${GLY_W[A]}" 8 "different arguments reload"
}

# =================================================================== configuration
cfg_summary() { printf '%s|%s|%s|%s|%s|%s|%s|%s' "$C_USERNAME" "$C_COLOR_MODE" "$C_SOLID" "${C_GRADIENT[*]}" "$C_GREETING" "$C_SHOW_ASCII" "$C_SHOW_INFO" "$C_LAYOUT"; }
defaults_summary() { config_defaults; cfg_summary; }
validate_text() { json_parse "$1" || { fail "test JSON invalid: $J_ERR"; return 1; }; validate_config; }

t_config_defaults_are_valid() {
    config_defaults
    [[ -n $C_USERNAME ]] || fail "username empty"
    (( ${#C_USERNAME} <= MAX_USERNAME )) || fail "username too long"
    eq "$C_COLOR_MODE|$C_SOLID|${C_GRADIENT[*]}|$C_GREETING|$C_SHOW_ASCII|$C_SHOW_INFO|$C_LAYOUT" "gradient|cyan|purple pink|auto|1|1|compact"
    config_json
    local before; before=$(cfg_summary)
    json_parse "$REPLY" && validate_config
    eq "$(cfg_summary)" "$before" "defaults round-trip through JSON"
    eq "${#CFG_WARN[@]}" 0
}
t_config_username_from_environment() {
    (USER=alice; config_defaults; eq "$C_USERNAME" ALICE)
    (unset USER USERNAME LOGNAME; config_defaults; eq "$C_USERNAME" USER)
    (USER=''; USERNAME=bob; config_defaults; eq "$C_USERNAME" BOB)
    (USER=$(printf 'x%.0s' {1..40}); config_defaults; eq "${#C_USERNAME}" 24)
}
t_config_missing_file_gives_defaults() {
    sandbox; local d=$REPLY
    load_config "$d/none.json"
    eq "$(cfg_summary)" "$(defaults_summary)"
    eq "${#CFG_WARN[@]}" 0
}
t_config_save_and_load_roundtrip() {
    sandbox; local d=$REPLY
    config_defaults
    C_USERNAME=ROEZ; C_COLOR_MODE=solid; C_SOLID=red; C_LAYOUT=boxed
    C_GREETING=$'Hi "{username}"\\ ✓'; C_GRADIENT=("#ff8800" blue pink); C_SHOW_ASCII=0
    local want; want=$(cfg_summary)
    ok save_config "$d/nested/deeper/config.json"
    [[ -f $d/nested/deeper/config.json ]] || fail "not written"
    [[ ! -e $d/nested/deeper/config.json.tmp ]] || fail "temp file left behind"
    config_defaults
    load_config "$d/nested/deeper/config.json"
    eq "$(cfg_summary)" "$want"
    eq "${#CFG_WARN[@]}" 0
}
t_config_save_format() {
    sandbox; local d=$REPLY
    config_defaults; C_USERNAME=ROEZ
    save_config "$d/c.json"
    eq "$(<"$d/c.json")" '{
    "username": "ROEZ",
    "color_mode": "gradient",
    "solid_color": "cyan",
    "gradient_colors": ["purple", "pink"],
    "greeting": "auto",
    "show_ascii": true,
    "show_system_info": true,
    "layout": "compact"
}'
}
t_config_save_failure() {
    no save_config "/proc/definitely/not/writable/config.json"
}
t_config_example_is_valid() {
    load_config "$ROOT/config.example.json"
    eq "${#CFG_WARN[@]}" 0 "${CFG_WARN[*]-}"
    eq "$(cfg_summary)" "ROEZ|gradient|cyan|purple pink|auto|1|1|compact"
}
t_config_invalid_json_gives_defaults_and_warning() {
    sandbox; local d=$REPLY
    printf '{ not json' >"$d/c.json"
    load_config "$d/c.json"
    eq "$(cfg_summary)" "$(defaults_summary)"
    eq "${#CFG_WARN[@]}" 1
    has "${CFG_WARN[0]}" "c.json is not valid JSON"
    eq "$(<"$d/c.json")" '{ not json' "a broken config is never overwritten"
}
t_config_invalid_values_fall_back() {
    validate_text '{"username": "", "color_mode": "rainbow", "solid_color": "nope", "gradient_colors": ["red"],
                    "greeting": 5, "show_ascii": "yes", "layout": "huge", "extra": 1}'
    eq "$(cfg_summary)" "$(defaults_summary)"
    eq "${#CFG_WARN[@]}" 8 "${CFG_WARN[*]}"
    has "${CFG_WARN[1]}" "Invalid 'color_mode': \"rainbow\" (use solid, gradient); using 'gradient'."
    has "${CFG_WARN[*]}" "Unknown setting 'extra' ignored."
    has "${CFG_WARN[*]}" "Invalid 'show_ascii': \"yes\" (use true or false); using true."
}
t_config_non_object_root() {
    validate_text '[1, 2]'
    eq "$(cfg_summary)" "$(defaults_summary)"
    eq "${#CFG_WARN[@]}" 1
    has "${CFG_WARN[0]}" "Config root must be a JSON object"
}
t_config_legacy_ascii_style_ignored_silently() {
    validate_text '{"ascii_style": "wide", "username": "ROEZ"}'
    eq "${#CFG_WARN[@]}" 0
    eq "$C_USERNAME" ROEZ
}
t_config_partial_gradient_keeps_valid_entries() {
    validate_text '{"gradient_colors": ["red", "oops", "#00F"]}'
    eq "${C_GRADIENT[*]}" "red #00f"
    eq "${#CFG_WARN[@]}" 1
    has "${CFG_WARN[0]}" 'Invalid gradient color "oops" ignored.'
}
t_config_gradient_not_a_list() {
    validate_text '{"gradient_colors": "red"}'
    eq "${C_GRADIENT[*]}" "purple pink"
    eq "${#CFG_WARN[@]}" 1
    validate_text '{"gradient_colors": [1, "red"]}'
    eq "${#CFG_WARN[@]}" 2 "${CFG_WARN[*]}"
}
t_config_choices_case_insensitive_and_trimmed() {
    validate_text '{"color_mode": " SOLID ", "layout": "Boxed", "solid_color": " RED ", "greeting": "  hi  "}'
    eq "${#CFG_WARN[@]}" 0 "${CFG_WARN[*]-}"
    eq "$C_COLOR_MODE|$C_LAYOUT|$C_SOLID|$C_GREETING" "solid|boxed|red|hi"
}
t_config_long_username_truncated() {
    validate_text "{\"username\": \"$(printf 'X%.0s' {1..50})\"}"
    eq "${#C_USERNAME}" 24
    eq "${#CFG_WARN[@]}" 1
    has "${CFG_WARN[0]}" "longer than 24 characters"
}
t_config_booleans_must_be_booleans() {
    validate_text '{"show_ascii": false, "show_system_info": 0}'
    eq "$C_SHOW_ASCII|$C_SHOW_INFO" "0|1"
    eq "${#CFG_WARN[@]}" 1
}
t_config_username_trimmed_and_unicode() {
    validate_text '{"username": "  Zoë 7  "}'
    eq "$C_USERNAME" "Zoë 7"
}
t_config_duplicate_keys_last_wins() {
    validate_text '{"layout": "boxed", "layout": "stacked"}'
    eq "$C_LAYOUT" stacked
}
t_config_dir_logic() {
    (unset XDG_CONFIG_HOME; HOME=/h; config_dir; eq "$REPLY" "/h/.config/roezfetch")
    (XDG_CONFIG_HOME=/x; HOME=/h; config_dir; eq "$REPLY" "/x/roezfetch")
    (unset XDG_CONFIG_HOME HOME; config_dir; eq "$REPLY" ".")
    (unset XDG_CONFIG_HOME; HOME=/h; config_default_path; eq "$REPLY" "/h/.config/roezfetch/config.json")
}

# =================================================================== system information
t_sys_format_bytes() {
    local -A want=([0]="0 B" [512]="512 B" [1023]="1023 B" [1024]="1.0 KiB" [1536]="1.5 KiB"
                   [1073741824]="1.0 GiB" [3298534883328]="3.0 TiB" [1125899906842624]="1024.0 TiB"
                   [1048575]="1024.0 KiB" [1048576]="1.0 MiB" [1288490188]="1.2 GiB")
    local b
    for b in "${!want[@]}"; do format_bytes "$b"; eq "$REPLY" "${want[$b]}" "bytes $b"; done
    format_bytes -5; eq "$REPLY" "0 B"
}
t_sys_format_uptime() {
    format_uptime $(( 2 * 3600 + 37 * 60 )); eq "$REPLY" "2 hours, 37 minutes"
    format_uptime $(( 86400 + 60 )); eq "$REPLY" "1 day, 1 minute"
    format_uptime 5; eq "$REPLY" "less than a minute"
    format_uptime 0; eq "$REPLY" "less than a minute"
    format_uptime $(( 3 * 86400 + 5 * 3600 )); eq "$REPLY" "3 days, 5 hours"
    format_uptime $(( 59 * 60 + 59 )); eq "$REPLY" "59 minutes"
    format_uptime 3600; eq "$REPLY" "1 hour"
}
t_sys_os_release_parsing() {
    ok parse_pretty_name $'NAME=Ubuntu\nPRETTY_NAME="Ubuntu 22.04 LTS"\nID=ubuntu\n'; eq "$REPLY" "Ubuntu 22.04 LTS"
    ok parse_pretty_name "PRETTY_NAME='Kali GNU/Linux Rolling'"; eq "$REPLY" "Kali GNU/Linux Rolling"
    ok parse_pretty_name 'PRETTY_NAME="Debian GNU/Linux 12 (bookworm)"'; eq "$REPLY" "Debian GNU/Linux 12 (bookworm)"
    no parse_pretty_name "NAME=x"
    no parse_pretty_name 'PRETTY_NAME=""'
    no parse_pretty_name ''
}
t_sys_cpuinfo_parsing() {
    ok parse_cpu_name $'processor\t: 0\nvendor_id\t: GenuineIntel\nmodel name\t: Intel(R)  Core(TM) i5-8365U CPU @ 1.60GHz\n'
    eq "$REPLY" "Intel(R) Core(TM) i5-8365U CPU @ 1.60GHz"
    ok parse_cpu_name $'processor\t: 0\nModel\t\t: Raspberry Pi 4 Model B Rev 1.4\n'
    eq "$REPLY" "Raspberry Pi 4 Model B Rev 1.4"
    no parse_cpu_name $'processor : 0\n'
    ok parse_cpu_name $'model name : A: B\n'; eq "$REPLY" "A: B" "colons in the value are kept"
}
t_sys_meminfo_parsing() {
    local text=$'MemTotal:        8123456 kB\nMemFree:          123456 kB\nMemAvailable:    4000000 kB\n'
    ok meminfo_kib "$text" MemTotal; eq "$REPLY" 8123456
    ok meminfo_kib "$text" MemAvailable; eq "$REPLY" 4000000
    no meminfo_kib "$text" Nope
    no meminfo_kib "MemTotal: abc kB" MemTotal
}
t_sys_df_parsing() {
    ok parse_df $'Filesystem     1024-blocks      Used Available Capacity Mounted on\n/dev/sdc        263174212   7000000 242000000       3% /\n'
    eq "$DF_USED $DF_TOTAL" "$(( 7000000 * 1024 )) $(( 263174212 * 1024 ))"
    ok parse_df $'Filesystem 1024-blocks Used Available Capacity Mounted on\nmy disk 100 40 60 40% /\n'
    eq "$DF_USED $DF_TOTAL" "$(( 40 * 1024 )) $(( 100 * 1024 ))" "filesystem names with spaces"
    no parse_df $'Filesystem 1024-blocks\n'
    no parse_df ''
    no parse_df $'h\nx y z\n'
}
t_sys_stat_ppid_parsing() {
    ok stat_ppid "1234 (bash) S 1200 1234 1234 0 -1"; eq "$REPLY" 1200
    ok stat_ppid "99 (my (weird) name) R 42 1 1 0"; eq "$REPLY" 42
    no stat_ppid "garbage"
    no stat_ppid "1 (x) S abc"
}
t_sys_terminal_name_matching() {
    ok terminal_from_names zsh gnome-terminal- systemd; eq "$REPLY" "GNOME Terminal"
    ok terminal_from_names WindowsTerminal.exe; eq "$REPLY" "Windows Terminal"
    ok terminal_from_names fish Alacritty; eq "$REPLY" "Alacritty"
    no terminal_from_names bash sshd
    no terminal_from_names
}
t_sys_terminal_environment() {
    (unset TERM_PROGRAM; WT_SESSION=x; get_terminal; eq "$REPLY" "Windows Terminal")
    (unset WT_SESSION; TERM_PROGRAM=vscode; get_terminal; eq "$REPLY" "VS Code")
    (unset WT_SESSION; TERM_PROGRAM=iTerm.app; get_terminal; eq "$REPLY" "iTerm2")
    (unset WT_SESSION; TERM_PROGRAM=SomeTerm; get_terminal; eq "$REPLY" "SomeTerm")
}
t_sys_collect_structure() {
    collect_info
    eq "${INFO_K[*]}" "OS Host Kernel Uptime CPU Memory Storage Terminal"
    eq "${#INFO_V[@]}" 8
    local v; for v in "${INFO_V[@]}"; do [[ -n $v ]] || fail "empty value"; done
}
t_sys_live_values_on_linux() {
    [[ $OSTYPE == linux* ]] || return 0
    collect_info
    local i; for i in 0 1 2 3 5 6; do
        [[ ${INFO_V[i]} != Unavailable ]] || fail "${INFO_K[i]} unavailable on Linux"
    done
    [[ ${INFO_V[2]} == Linux\ * ]] || fail "kernel: ${INFO_V[2]}"
    [[ ${INFO_V[5]} =~ ^[0-9.]+\ (B|KiB|MiB|GiB|TiB)\ /\ [0-9.]+\ (B|KiB|MiB|GiB|TiB)$ ]] || fail "memory: ${INFO_V[5]}"
    [[ ${INFO_V[6]} =~ ^[0-9.]+\ (B|KiB|MiB|GiB|TiB)\ /\ [0-9.]+\ (B|KiB|MiB|GiB|TiB)$ ]] || fail "storage: ${INFO_V[6]}"
}
t_sys_failing_getters_are_unavailable() {
    boom() { return 1; }
    blank() { REPLY='   '; return 0; }
    fine() { REPLY=' X '; return 0; }
    noisy() { echo "stray output"; echo "oops" >&2; REPLY=Y; }
    INFO_LABELS=(CPU OS Host Noisy Missing)
    INFO_GETTERS=(boom fine blank noisy no_such_function)
    collect_info
    eq "${INFO_V[*]}" "Unavailable X Unavailable Y Unavailable"
}

# =================================================================== dashboard
t_dash_golden_compact() {
    env_default; C_LAYOUT=compact; dash
    eq "${#DASH_NOTES[@]}" 0
    lines_eq GOLDEN_COMPACT
}
t_dash_golden_boxed() { env_default; C_LAYOUT=boxed; dash; lines_eq GOLDEN_BOXED; }
t_dash_golden_stacked() { env_default; C_LAYOUT=stacked; dash; lines_eq GOLDEN_STACKED; }
t_dash_narrow_terminal_stacks() {
    env_default 40; C_LAYOUT=compact; dash
    lines_eq GOLDEN_STACKED
    widest "${DASH_LINES[@]}"; (( REPLY <= 40 )) || fail "too wide"
}
t_dash_eighty_columns_stays_side_by_side() {
    env_default 80; dash
    has "${DASH_LINES[0]}" "OS       : Test Linux 1.0"
    widest "${DASH_LINES[@]}"; (( REPLY <= 80 )) || fail "too wide: $REPLY"
}
t_dash_long_values_truncated() {
    env_default 80; INFO_V[4]="An Extremely Long Processor Model Name That Goes On And On (128)"
    dash
    widest "${DASH_LINES[@]}"; (( REPLY <= 80 )) || fail "too wide: $REPLY"
    has "${DASH_LINES[4]}" "…"
    eq "${#DASH_LINES[@]}" 8
}
t_dash_any_width_never_fails_and_fits() {
    local lay cols w
    for lay in compact boxed stacked; do
        for cols in 0 1 3 5 8 11 12 16 20 24 30 40 60 80 100 120 200; do
            env_default "$cols"; C_LAYOUT=$lay; C_USERNAME="ROEZ 2026"; dash
            (( ${#DASH_LINES[@]} > 0 )) || fail "$lay/$cols: no lines"
            if (( cols >= 24 )); then
                widest "${DASH_LINES[@]}"; (( REPLY <= cols )) || fail "$lay at $cols columns: $REPLY wide"
            fi
        done
    done
}
t_dash_visible_width_with_color() {
    env_default 60; C_LAYOUT=boxed; ENV_SUPPORT=truecolor; dash
    widest "${DASH_LINES[@]}"; (( REPLY <= 60 )) || fail "too wide: $REPLY"
    local colored=("${DASH_LINES[@]}") joined
    printf -v joined '%s' "${colored[*]}"
    has "$joined" $'\e[' "has colour"
    ENV_SUPPORT=none; dash
    local i a b
    for i in "${!DASH_LINES[@]}"; do
        strip_ansi "${colored[i]}"; rtrim "$REPLY"; a=$REPLY
        rtrim "${DASH_LINES[i]}"; b=$REPLY
        eq "$a" "$b" "line $i differs once colours are stripped"
    done
}
t_dash_gradient_colors_the_banner() {
    env_default; ENV_SUPPORT=truecolor; dash
    local first=${DASH_LINES[0]} esc
    esc=${first%%OS*}; esc=${esc//[^$'\e']/}
    (( ${#esc} > 5 )) || fail "banner row should change colour many times"
    [[ ${DASH_LINES[0]} == $'\e[38;2;160;100;255m'* ]] || fail "starts with the first gradient stop: ${DASH_LINES[0]:0:30@Q}"
}
t_dash_solid_color_uses_accent_for_labels() {
    env_default; C_COLOR_MODE=solid; C_SOLID=red; ENV_SUPPORT=truecolor; dash
    has "${DASH_LINES[0]}" $'\e[1;38;2;255;85;85mOS      \e[0m : Test Linux 1.0'
}
t_dash_toggles() {
    env_default; C_SHOW_ASCII=0; dash
    [[ ${DASH_LINES[0]} == "Good Morning, ROEZ!"*"OS"* ]] || fail "no banner: ${DASH_LINES[0]}"
    env_default; C_SHOW_INFO=0; dash
    eq "${#DASH_LINES[@]}" 8
    hasnt "${DASH_LINES[*]}" "Terminal"
    env_default; C_SHOW_INFO=0; C_SHOW_ASCII=0; dash
    eq "${#DASH_LINES[@]}" 1
    eq "${DASH_LINES[0]}" "Good Morning, ROEZ!"
}
t_dash_unsupported_username_characters_reported() {
    env_default; C_USERNAME="RO-EZ"; dash
    eq "${DASH_NOTES[0]}" "Skipped unsupported characters in username: -"
    [[ ${DASH_LINES[0]} == "██████╗"* ]] || fail "banner still drawn"
}
t_dash_tiny_terminal_uses_plain_name() {
    env_default 8; C_USERNAME=roez; C_LAYOUT=stacked; dash
    eq "${DASH_LINES[0]}" ROEZ
    env_default 3; C_USERNAME=roez; dash
    eq "${DASH_LINES[0]}" ROE
}
t_dash_custom_greeting_and_hour() {
    env_default; C_LAYOUT=stacked; C_GREETING="Welcome back, {username}!"; dash
    eq "${DASH_LINES[7]}" "Welcome back, ROEZ!"
    env_default; C_LAYOUT=stacked; ENV_HOUR=20; dash
    eq "${DASH_LINES[7]}" "Good Evening, ROEZ!"
    env_default; C_LAYOUT=stacked; ENV_HOUR=08; dash
    eq "${DASH_LINES[7]}" "Good Morning, ROEZ!" "leading zero hour"
}
t_dash_ascii_fallback_without_unicode() {
    env_default; ENV_UNICODE=0; C_LAYOUT=boxed; dash
    local l
    for l in "${DASH_LINES[@]}"; do
        if printf '%s' "$l" | LC_ALL=C grep -q '[^ -~]'; then fail "non-ASCII: $l"; fi
    done
    has "${DASH_LINES[0]}" "+"
    has "${DASH_LINES[0]}" "#"
}
t_dash_live_system_info() {
    env_default 120; C_LAYOUT=stacked; build_dashboard live
    has "${DASH_LINES[*]}" "Terminal :"
    has "${DASH_LINES[*]}" "Kernel   :"
}
t_dash_trunc() {
    ENV_UNICODE=1
    trunc hello 10; eq "$REPLY" hello
    trunc hello 5; eq "$REPLY" hello
    trunc hello 4; eq "$REPLY" "hel…"
    trunc hello 1; eq "$REPLY" "…"
    trunc hello 0; eq "$REPLY" ""
    trunc "héllo wörld" 6; eq "$REPLY" "héllo…"
    ENV_UNICODE=0
    trunc hello 4; eq "$REPLY" "hel."
}
t_dash_library_override_directory() {
    sandbox; local d=$REPLY
    mkdir -p "$d/library/letters"
    printf '██\n██\n██\n██\n██\n██\n' >"$d/library/letters/R.txt"
    env_default; ENV_LIBDIR=$d/library; ascii_reset; C_LAYOUT=stacked; dash
    eq "${DASH_LINES[0]}" "██ ██████╗ ███████╗███████╗" "custom R glyph is used (2 wide)" || true
    [[ ${DASH_LINES[0]} == "██"* ]] || fail "override not applied: ${DASH_LINES[0]}"
    ascii_reset
}
t_dash_no_state_leaks_between_calls() {
    env_default; C_LAYOUT=compact; dash; local first=("${DASH_LINES[@]}")
    dash; eq "${DASH_LINES[*]}" "${first[*]}"
    C_LAYOUT=stacked; dash; eq "${#DASH_LINES[@]}" 17
    C_LAYOUT=compact; dash; eq "${DASH_LINES[*]}" "${first[*]}"
}

# =================================================================== command line
t_cli_parse_args() {
    ok parse_args; eq "$ARG_SETUP|$ARG_CONFIG|$ARG_NOCOLOR|$ARG_WIDTH|$ARG_HELP|$ARG_VERSION" "0||0||0|0"
    ok parse_args --setup --no-color --width 90 --config my.json
    eq "$ARG_SETUP|$ARG_CONFIG|$ARG_NOCOLOR|$ARG_WIDTH" "1|my.json|1|90"
    ok parse_args --width=70 --config=/tmp/c.json -h -V
    eq "$ARG_WIDTH|$ARG_CONFIG|$ARG_HELP|$ARG_VERSION" "70|/tmp/c.json|1|1"
    ok parse_args --width 090; eq "$ARG_WIDTH" 90 "leading zeros are decimal"
}
t_cli_parse_args_errors() {
    local -a bad
    for bad in "--nope" "--width" "--width abc" "--width 0" "--width=-3" "--width=" "--config" "--config=" "extra" "--width 99999999999"; do
        # shellcheck disable=SC2086
        no parse_args $bad
        [[ -n $ARG_ERR ]] || fail "no error text for: $bad"
    done
    no parse_args --config ""
    parse_args --width abc; eq "$ARG_ERR" "invalid width 'abc'"
    parse_args --bogus; eq "$ARG_ERR" "unknown option '--bogus'"
}
t_cli_terminal_width() {
    ARG_WIDTH=123; terminal_width; eq "$ENV_COLS" 123
    ARG_WIDTH=''; (COLUMNS=77; terminal_width; eq "$ENV_COLS" 77)
    ARG_WIDTH=''; (COLUMNS=abc; terminal_width; eq "$ENV_COLS" 80 "falls back when stdout is not a terminal") </dev/null >/dev/null
    ARG_WIDTH=''; (COLUMNS=0; terminal_width; eq "$ENV_COLS" 80)
    ARG_WIDTH=''; (COLUMNS=080; terminal_width; eq "$ENV_COLS" 80 "octal-looking value is decimal")
}
t_cli_help_mentions_every_option() {
    local f; for f in --setup --config --no-color --width --version --help; do has "$ROEZ_HELP" "$f"; done
    [[ $ROEZ_HELP != *$'\n' ]] || fail "help ends with a blank line"
}

run_cli() { # ARGS... -> CLI_OUT CLI_ERR CLI_RC   (clean environment, stdout/stdin not a terminal)
    local errf=$TMP/cli.err
    CLI_OUT=$(env -i HOME="$HOME" PATH="$PATH" "$@" 2>"$errf" </dev/null); CLI_RC=$?
    CLI_ERR=$(<"$errf")
}
t_cli_version_and_help() {
    run_cli "$SCRIPT" --version; eq "$CLI_OUT" "ROEZFETCH 1.0.0"; eq "$CLI_RC" 0
    run_cli "$SCRIPT" -V; eq "$CLI_OUT" "ROEZFETCH 1.0.0"
    run_cli "$SCRIPT" --help; has "$CLI_OUT" "USAGE:"; eq "$CLI_RC" 0
    run_cli "$SCRIPT" -h --version; has "$CLI_OUT" "USAGE:" "help wins over version"
}
t_cli_bad_arguments_exit_2() {
    run_cli "$SCRIPT" --bogus; eq "$CLI_RC" 2
    has "$CLI_ERR" "roezfetch: unknown option '--bogus'"
    has "$CLI_ERR" "Try 'roezfetch --help'."
    eq "$CLI_OUT" ""
    run_cli "$SCRIPT" --width x; eq "$CLI_RC" 2
}
t_cli_runs_with_example_config() {
    run_cli "$SCRIPT" --config "$ROOT/config.example.json" --width 90 --no-color
    eq "$CLI_RC" 0
    hasnt "$CLI_OUT" $'\e['
    has "$CLI_OUT" "Terminal :"
    has "$CLI_OUT" "██████╗  ██████╗ ███████╗███████╗"
    has "$CLI_OUT" "Good "
    eq "$CLI_ERR" ""
}
t_cli_piped_output_has_no_color() {
    run_cli "$SCRIPT" --config "$ROOT/config.example.json" --width 90
    hasnt "$CLI_OUT" $'\e['
}
t_cli_force_color() {
    run_cli env FORCE_COLOR=1 TERM=xterm-256color "$SCRIPT" --config "$ROOT/config.example.json" --width 90
    has "$CLI_OUT" $'\e[38;5;'
    run_cli env FORCE_COLOR=1 TERM=xterm COLORTERM=truecolor "$SCRIPT" --config "$ROOT/config.example.json" --width 90
    has "$CLI_OUT" $'\e[38;2;160;100;255m'
    run_cli env FORCE_COLOR=1 NO_COLOR=1 TERM=xterm COLORTERM=truecolor "$SCRIPT" --config "$ROOT/config.example.json" --width 90
    hasnt "$CLI_OUT" $'\e['
    run_cli env FORCE_COLOR=1 TERM=xterm COLORTERM=truecolor "$SCRIPT" --config "$ROOT/config.example.json" --width 90 --no-color
    hasnt "$CLI_OUT" $'\e['
    run_cli env FORCE_COLOR=1 TERM=dumb COLORTERM=truecolor "$SCRIPT" --config "$ROOT/config.example.json" --width 90
    hasnt "$CLI_OUT" $'\e[' "TERM=dumb never gets colours"
}
t_cli_missing_config_non_interactive_uses_defaults() {
    sandbox; local d=$REPLY
    run_cli "$SCRIPT" --config "$d/none.json" --width 100 --no-color
    eq "$CLI_RC" 0
    has "$CLI_OUT" "OS       :"
    has "$CLI_ERR" "No config found and no interactive terminal"
    has "$CLI_ERR" 'roezfetch --setup'
    [[ ! -e $d/none.json ]] || fail "config must not be created without a terminal"
    run_cli "$SCRIPT" --config "$d/none.json" --setup --width 100 --no-color
    has "$CLI_ERR" "No config found" "--setup on a missing config"
}
t_cli_setup_flag_with_existing_config_non_interactive() {
    run_cli "$SCRIPT" --config "$ROOT/config.example.json" --setup --width 100 --no-color
    has "$CLI_ERR" "--setup needs an interactive terminal."
    has "$CLI_OUT" "OS       :"
}
t_cli_invalid_config_warns_and_runs() {
    sandbox; local d=$REPLY
    printf '{"layout": "nope", "username": "ROEZ"}' >"$d/c.json"
    run_cli "$SCRIPT" --config "$d/c.json" --width 100 --no-color
    eq "$CLI_RC" 0
    has "$CLI_ERR" "Invalid 'layout'"
    has "$CLI_OUT" "██████╗  ██████╗ ███████╗███████╗"
    printf '{broken' >"$d/b.json"
    run_cli "$SCRIPT" --config "$d/b.json" --width 100 --no-color
    has "$CLI_ERR" "b.json is not valid JSON"
    eq "$CLI_RC" 0
}
t_cli_config_equals_and_default_location() {
    sandbox; local d=$REPLY
    printf '{"username": "ZED", "layout": "stacked", "show_system_info": false}' >"$d/c.json"
    run_cli "$SCRIPT" --config="$d/c.json" --width=100 --no-color
    has "$CLI_OUT" "Good "
    hasnt "$CLI_OUT" "Terminal"
    mkdir -p "$d/home/.config/roezfetch"
    printf '{"username": "HOMEUSER", "show_system_info": false}' >"$d/home/.config/roezfetch/config.json"
    run_cli env HOME="$d/home" "$SCRIPT" --width 100 --no-color
    has "$CLI_OUT" ", HOMEUSER!"
    mkdir -p "$d/xdg/roezfetch"
    printf '{"username": "XDGUSER", "show_system_info": false}' >"$d/xdg/roezfetch/config.json"
    run_cli env HOME="$d/home" XDG_CONFIG_HOME="$d/xdg" "$SCRIPT" --width 100 --no-color
    has "$CLI_OUT" ", XDGUSER!"
}
t_cli_library_override_next_to_config() {
    sandbox; local d=$REPLY
    mkdir -p "$d/cfg/library/letters"
    printf 'XX\nXX\nXX\nXX\nXX\nXX\n' >"$d/cfg/library/letters/Z.txt"
    printf '{"username": "Z", "show_system_info": false}' >"$d/cfg/config.json"
    run_cli "$SCRIPT" --config "$d/cfg/config.json" --width 100 --no-color
    eq "${CLI_OUT%%$'\n'*}" "XX"
}
t_cli_install_through_symlink_and_copy() {
    sandbox; local d=$REPLY
    mkdir -p "$d/bin" "$d/elsewhere"
    ln -s "$SCRIPT" "$d/bin/roezfetch"
    run_cli env -C "$d/elsewhere" "$d/bin/roezfetch" --version; eq "$CLI_OUT" "ROEZFETCH 1.0.0"
    cp "$SCRIPT" "$d/bin/copy"
    run_cli env -C "$d/elsewhere" "$d/bin/copy" --config "$ROOT/config.example.json" --width 100 --no-color
    has "$CLI_OUT" "██████╗  ██████╗ ███████╗███████╗" "a lone copied script works (glyphs are built in)"
    run_cli env -C "$d/elsewhere" PATH="$d/bin:$PATH" copy --version; eq "$CLI_OUT" "ROEZFETCH 1.0.0"
}
t_cli_sourcing_does_not_run_main() {
    local out; out=$(bash -c "source '$SCRIPT'; printf done" 2>&1)
    eq "$out" "done"
}
t_cli_locale_handling() {
    local c=$ROOT/config.example.json
    run_cli env -u LANG -u LC_ALL "$SCRIPT" --config "$c" --width 100 --no-color
    has "$CLI_OUT" "██████╗" "no locale at all -> still blocks"
    run_cli env LANG=C "$SCRIPT" --config "$c" --width 100 --no-color
    has "$CLI_OUT" "██████╗" "plain C locale -> still blocks"
    run_cli env LANG=en_US.ISO-8859-1 "$SCRIPT" --config "$c" --width 100 --no-color
    hasnt "$CLI_OUT" "█" "latin-1 locale -> ASCII art"
    has "$CLI_OUT" "######+"
    run_cli env LC_ALL=en_US.ISO-8859-1 LANG=C.UTF-8 "$SCRIPT" --config "$c" --width 100 --no-color
    has "$CLI_OUT" "######+" "LC_ALL has priority"
}
t_cli_env_var_columns() {
    run_cli env COLUMNS=40 "$SCRIPT" --config "$ROOT/config.example.json" --no-color
    local first=${CLI_OUT%%$'\n'*}
    eq "$first" "██████╗  ██████╗ ███████╗███████╗" "COLUMNS=40 stacks (banner alone on row 1)"
    run_cli env COLUMNS=160 "$SCRIPT" --config "$ROOT/config.example.json" --no-color
    has "${CLI_OUT%%$'\n'*}" "OS"
}
t_cli_runs_quickly() {
    local s e
    s=$EPOCHREALTIME
    run_cli "$SCRIPT" --config "$ROOT/config.example.json" --width 100 --no-color
    e=$EPOCHREALTIME
    local ms=$(( (${e/./} - ${s/./}) / 1000 ))
    (( ms < 1500 )) || fail "took ${ms}ms"
}

# =================================================================== interactive setup
feed_setup() {   # ANSWERS(newline separated) -> runs run_setup, output discarded, status in SETUP_RC
    run_setup >"$TMP/setup.out" <<<"$1"
    SETUP_RC=$?
}
t_setup_full_custom_flow() {
    env_default; ENV_COLS=100
    feed_setup $'MY NAME 7\n2\n5\n#ff8800, BLUE\n2\nWelcome back, {username}!\n2\ny'
    eq "$SETUP_RC" 0
    eq "$SETUP_SAVE" 1
    eq "$(cfg_summary)" "MY NAME 7|gradient|cyan|#ff8800 blue|Welcome back, {username}!|1|1|boxed"
    local out; out=$(<"$TMP/setup.out")
    has "$out" "ROEZFETCH setup"
    has "$out" "1/6 Username"
    has "$out" "6/6 Preview"
    has "$out" "Welcome back, MY NAME 7!"
    has "$out" "╭"
}
t_setup_defaults_with_enter() {
    env_default
    C_USERNAME=KEEP; C_COLOR_MODE=solid; C_SOLID=green; C_LAYOUT=stacked; C_GREETING="Hi {username}"
    feed_setup $'\n\n\n\n\n\n'
    eq "$SETUP_RC" 0
    eq "$SETUP_SAVE" 1 "default answer to the save prompt is yes"
    eq "$(cfg_summary)" "KEEP|solid|green|purple pink|Hi {username}|1|1|stacked" "enter keeps the current settings"
}
t_setup_solid_and_presets() {
    env_default
    feed_setup $'ROEZ\n1\n3\n1\n1\nn'
    eq "$SETUP_RC|$SETUP_SAVE" "0|0" "n = use once"
    eq "$C_COLOR_MODE|$C_SOLID|$C_GREETING|$C_LAYOUT" "solid|blue|auto|compact"
    env_default
    feed_setup $'ROEZ\n2\n3\n1\n1\ny'
    eq "$C_COLOR_MODE|${C_GRADIENT[*]}" "gradient|red orange" "third preset"
    feed_setup $'ROEZ\n2\n4\n1\n1\ny'
    eq "${C_GRADIENT[*]}" "green cyan"
}
t_setup_invalid_input_reprompts() {
    env_default
    feed_setup $'\n9\nabc\n0\n2\n7\n1\n99\n1\n4\n2\ny'
    eq "$SETUP_RC" 0
    eq "$C_COLOR_MODE|${C_GRADIENT[*]}|$C_GREETING|$C_LAYOUT" "gradient|purple pink|auto|boxed"
    local out; out=$(<"$TMP/setup.out")
    has "$out" "Enter a number from 1 to 2."
    has "$out" "Enter a number from 1 to 5."
    has "$out" "Enter a number from 1 to 3."
}
t_setup_username_too_long_reprompts() {
    env_default
    feed_setup "$(printf 'X%.0s' {1..30})"$'\nOK\n1\n1\n1\n1\ny'
    eq "$C_USERNAME" OK
    has "$(<"$TMP/setup.out")" "Max 24 characters."
}
t_setup_custom_gradient_validation() {
    env_default
    feed_setup $'ROEZ\n2\n5\nred\nred, nope\n  RED , #00F ,Blue \n1\n1\ny'
    eq "${C_GRADIENT[*]}" "red #00f blue"
    local out; out=$(<"$TMP/setup.out")
    has "$out" "Invalid: need at least 2 colors. Known names: red, green, blue, cyan, magenta, yellow, white, purple, pink, orange"
    has "$out" "Invalid: nope."
}
t_setup_restart_keeps_edits_as_defaults() {
    env_default
    feed_setup $'FIRST\n1\n2\n1\n1\nr\n\n\n\n\n\ny'
    eq "$SETUP_RC" 0
    eq "$C_USERNAME|$C_COLOR_MODE|$C_SOLID" "FIRST|solid|green" "second round starts from the first round's answers"
}
t_setup_cancel_on_end_of_input() {
    env_default
    feed_setup $'ROEZ\n1'
    eq "$SETUP_RC" 1
    feed_setup ''
    eq "$SETUP_RC" 1
    feed_setup $'ROEZ\n2\n1\n1\n1'
    eq "$SETUP_RC" 1 "ends at the save prompt"
    eq "$SETUP_SAVE" 0
}
t_setup_last_line_without_newline() {
    env_default
    run_setup >"$TMP/setup.out" < <(printf 'ROEZ\n1\n1\n1\n1\ny')
    eq "$?" 0
    eq "$SETUP_SAVE" 1
}
t_setup_saved_config_loads_back() {
    sandbox; local d=$REPLY
    env_default
    feed_setup $'Zoë Q\n2\n5\n#ff8800, #6a00ff\n2\nHello "{username}"\n3\ny'
    save_config "$d/c.json"
    config_defaults
    load_config "$d/c.json"
    eq "${#CFG_WARN[@]}" 0
    eq "$(cfg_summary)" "Zoë Q|gradient|cyan|#ff8800 #6a00ff|Hello \"{username}\"|1|1|stacked"
}

# =================================================================== runner
main_tests() {
    local filter=${1-} fn pass=0 failed=0 out rc
    local -a names
    mapfile -t names < <(declare -F | awk '{print $3}' | grep '^t_' | sort)
    for fn in "${names[@]}"; do
        [[ -z $filter || $fn == *"$filter"* ]] || continue
        out=$( ( "$fn"; exit $(( T_FAILED != 0 )) ) 2>&1 )
        rc=$?
        if (( rc == 0 )); then
            pass=$(( pass + 1 ))
        else
            failed=$(( failed + 1 ))
            printf 'not ok  %s\n' "$fn"
            [[ -n $out ]] && printf '%s\n' "$out"
        fi
    done
    printf '\n%d passed, %d failed\n' "$pass" "$failed"
    (( failed == 0 ))
}
main_tests "${1-}"

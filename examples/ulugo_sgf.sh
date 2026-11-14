#!/usr/bin/env bash
# ============================================================================
# ulugo-sgf.sh — konvertiert ulugo.com-Links ⇄ SGF-Text
#
# Aufruf:
#   ./ulugo-sgf.sh decode "<ulugo-url>" [ausgabe.sgf]
#   ./ulugo-sgf.sh encode <datei.sgf|-> [basis-url]
#   ./ulugo-sgf.sh test          (eingebauter Testfall, keine Argumente nötig)
# ============================================================================
set -euo pipefail
LC_ALL=C                       # byteweise Verarbeitung (wichtig für UTF-8-SGFs)

# ---------- sgf=-Parameter aus der URL extrahieren -------------------------
extract_sgf_param() {
    local url="$1" encoded=""
    if [[ "$url" == *"#sgf="* ]]; then        # Fragment-Variante #sgf=…
        encoded="${url##*#sgf=}"
    elif [[ "$url" == *"sgf="* ]]; then       # Query-Variante ?sgf=… / &sgf=…
        encoded="${url##*sgf=}"
    elif [[ "$url" == %* ]]; then             # schon kodierter String
        encoded="$url"
    fi
    printf '%s' "${encoded%%&*}"              # weitere Parameter abschneiden
}

# ---------- URL-Dekodierung: %XX → Byte ------------------------------------
urldecode() {
    local s="$1" out="" i c hex
    for (( i = 0; i < ${#s}; i++ )); do
        c="${s:i:1}"
        if [[ "$c" == "%" && $(( i + 2 )) -lt ${#s} ]]; then
            hex="${s:i+1:2}"
            if [[ "$hex" =~ ^[0-9A-Fa-f]{2}$ ]]; then
                printf -v c '\x'"$hex"
                (( i += 2 ))
            fi
        fi
        out+="$c"
    done
    printf '%s' "$out"
}

# ---------- URL-Kodierung: Byte → %XX --------------------------------------
urlencode() {
    local s="$1" out="" i c hex
    for (( i = 0; i < ${#s}; i++ )); do
        c="${s:i:1}"
        case "$c" in
            [A-Za-z0-9._~-]) out+="$c" ;;     # unreservierte Zeichen bleiben
            *) printf -v hex '%02X' "'$c"; out+="%$hex" ;;
        esac
    done
    printf '%s' "$out"
}

usage() {
    cat >&2 <<'EOF'
Verwendung:
  ulugo-sgf.sh decode "<ulugo-url>" [ausgabe.sgf]
  ulugo-sgf.sh encode <datei.sgf|-> [basis-url]
  ulugo-sgf.sh test
EOF
    exit 1
}

[[ $# -ge 1 ]] || usage
cmd="$1"; shift

case "$cmd" in

# -------------------------------------------------------------- decode ----
decode)
    [[ $# -ge 1 ]] || usage
    encoded="$(extract_sgf_param "$1")"
    [[ -n "$encoded" ]] || { echo "Fehler: kein sgf=-Parameter gefunden." >&2; exit 1; }
    sgf="$(urldecode "$encoded")"
    if [[ -n "${2:-}" ]]; then
        printf '%s\n' "$sgf" > "$2"
        echo "OK: ${#sgf} Zeichen SGF → $2" >&2
    else
        printf '%s\n' "$sgf"
    fi
    ;;

# -------------------------------------------------------------- encode ----
encode)
    [[ $# -ge 1 ]] || usage
    if [[ "$1" == "-" ]]; then sgf="$(cat)"
    else
        [[ -f "$1" ]] || { echo "Fehler: Datei '$1' nicht gefunden." >&2; exit 1; }
        sgf="$(<"$1")"
    fi
    [[ "$sgf" == "(;"* ]] || echo "Warnung: Inhalt beginnt nicht mit '(;' – wirklich SGF?" >&2
    link="${2:-https://ulugo.com/}#sgf=$(urlencode "$sgf")"
    (( ${#link} <= 8000 )) || echo "Warnung: ${#link} Zeichen – Link evtl. zu lang für Browser/Chat." >&2
    printf '%s\n' "$link"
    ;;

# ---------------------------------------------------------------- test ----
test)
    test_url='https://ulugo.com/#sgf=%28%3BC%5BRank%3A%202D%0ABlack%20To%20Play%5DAB%5Brr%5DAB%5Brq%5DAB%5Bqp%5DAB%5Bpp%5DAB%5Boq%5DAB%5Bnq%5DAB%5Bmq%5DAB%5Bmr%5DAB%5Bms%5DAB%5Bop%5DAW%5Bqq%5DAW%5Bpq%5DAW%5Bor%5DAW%5Bnr%5DAW%5Bqs%5DAW%5Bsq%5DAW%5Bsp%5DAW%5Brp%5DAW%5Bro%5DAW%5Bqo%5DAW%5Bpn%5DTR%5Bnr%5DTR%5Bor%5DTR%5Bpq%5DTR%5Bqq%5D%28%3BB%5Bps%5D%3BW%5Bpr%5D%28%3BB%5Bns%5D%3BW%5Bsr%5D%28%3BB%5Bos%5DC%5BCORRECT%5D%29%28%3BB%5Brs%5D%3BW%5Bss%5D%29%29%28%3BB%5Bqr%5D%3BW%5Bsr%5D%28%3BB%5Brs%5D%3BW%5Bss%5D%29%28%3BB%5Bns%5D%3BW%5Brs%5D%29%28%3BB%5Bos%5D%3BW%5Bns%5D%29%29%28%3BB%5Brs%5D%3BW%5Bsr%5D%28%3BB%5Bns%5D%3BW%5Bss%5D%29%28%3BB%5Bqr%5D%3BW%5Bss%5D%29%29%28%3BB%5Bos%5D%3BW%5Bns%5D%29%29%28%3BB%5Brs%5D%3BW%5Bpr%5D%28%3BB%5Bns%5D%3BW%5Bsr%5D%28%3BB%5Bos%5D%3BW%5Bss%5D%29%28%3BB%5Bps%5D%3BW%5Bss%5D%29%29%28%3BB%5Bqr%5D%3BW%5Bsr%5D%3BB%5Bps%5D%3BW%5Bss%5D%29%28%3BB%5Bos%5D%3BW%5Bsr%5D%29%28%3BB%5Bps%5D%3BW%5Bsr%5D%28%3BB%5Bns%5D%3BW%5Bss%5D%29%28%3BB%5Bqr%5D%29%29%29%28%3BB%5Bqr%5D%3BW%5Bpr%5D%28%3BB%5Bps%5D%3BW%5Bsr%5D%28%3BB%5Brs%5D%3BW%5Bss%5D%29%28%3BB%5Bns%5D%3BW%5Brs%5D%29%28%3BB%5Bos%5D%3BW%5Bns%5D%29%29%28%3BB%5Brs%5D%3BW%5Bsr%5D%3BB%5Bps%5D%29%28%3BB%5Bns%5D%3BW%5Bsr%5D%29%28%3BB%5Bos%5D%3BW%5Bsr%5D%29%29%28%3BB%5Bpr%5D%3BW%5Bqr%5D%28%3BB%5Brs%5D%3BW%5Bps%5D%3BB%5Bns%5D%3BW%5Bsr%5D%29%28%3BB%5Bns%5D%3BW%5Bps%5D%28%3BB%5Bos%5D%3BW%5Brs%5D%29%28%3BB%5Brs%5D%3BW%5Bsr%5D%29%29%28%3BB%5Bos%5D%3BW%5Bps%5D%3BB%5Bns%5D%3BW%5Brs%5D%29%28%3BB%5Bps%5D%3BW%5Bos%5D%29%29%28%3BB%5Bns%5D%3BW%5Bqr%5D%28%3BB%5Brs%5D%3BW%5Bsr%5D%29%28%3BB%5Bps%5D%3BW%5Brs%5D%29%28%3BB%5Bpr%5D%3BW%5Bps%5D%28%3BB%5Bos%5D%3BW%5Brs%5D%29%28%3BB%5Brs%5D%29%29%29%28%3BB%5Bos%5D%3BW%5Bqr%5D%28%3BB%5Brs%5D%3BW%5Bsr%5D%29%28%3BB%5Bps%5D%3BW%5Brs%5D%29%28%3BB%5Bpr%5D%3BW%5Bps%5D%3BB%5Bns%5D%29%29%29'

    # 1) URL → SGF dekodieren und Inhalt prüfen
    sgf="$(urldecode "$(extract_sgf_param "$test_url")")"
    [[ "$sgf" == "(;C[Rank: 2D"$'\n'"Black To Play]"* ]] \
        || { echo "FEHLER: SGF-Kopf stimmt nicht." >&2; exit 1; }
    [[ "$sgf" == *"C[CORRECT]"* ]] \
        || { echo "FEHLER: C[CORRECT] fehlt." >&2; exit 1; }
    open=$(tr -cd '(' <<<"$sgf" | wc -c); close=$(tr -cd ')' <<<"$sgf" | wc -c)
    (( open == close )) || { echo "FEHLER: Klammern unbalanciert ($open/$close)." >&2; exit 1; }

    # 2) Round-Trip: SGF → URL → SGF muss identisch sein
    [[ "$(urldecode "$(urlencode "$sgf")")" == "$sgf" ]] \
        || { echo "FEHLER: Round-Trip fehlgeschlagen." >&2; exit 1; }

    # 3) Neu kodiert muss exakt dem Original-Link entsprechen
    [[ "$(urlencode "$sgf")" == "$(extract_sgf_param "$test_url")" ]] \
        || { echo "FEHLER: Kodierung weicht vom Original ab." >&2; exit 1; }

    echo "Alle Tests OK — ${#sgf} Zeichen SGF, Klammern balanciert ($open)." >&2
    printf '%s\n' "$sgf"          # Statuszeilen gehen an stderr → stdout ist reines SGF
    ;;

*) usage ;;
esac

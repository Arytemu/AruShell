#!/usr/bin/env bash
set -euo pipefail

PID_FILE="/tmp/arushell_rec.pid"
OUT_FILE_META="/tmp/arushell_rec.out"

is_running() {
    [ -f "${PID_FILE}" ] && kill -0 "$(cat "${PID_FILE}" 2>/dev/null)" 2>/dev/null
}

case "${1:-status}" in
  status)
    if is_running; then
        echo "RECORDING"
    else
        rm -f "${PID_FILE}" 2>/dev/null || true
        echo "IDLE"
    fi
    ;;

  start)
    MODE="${2:-screen}"   # screen | region
    AUDIO="${3:-1}"       # 1 | 0

    if is_running; then
        echo "ALREADY"
        exit 0
    fi

    REC_BIN=""
    if command -v wf-recorder >/dev/null 2>&1; then
        REC_BIN="wf-recorder"
    elif command -v wl-screenrec >/dev/null 2>&1; then
        REC_BIN="wl-screenrec"
    elif command -v gpu-screen-recorder >/dev/null 2>&1; then
        REC_BIN="gpu-screen-recorder"
    else
        echo "MISSING"
        exit 0
    fi

    GEOM=""
    if [ "${MODE}" = "region" ]; then
        if ! command -v slurp >/dev/null 2>&1; then
            echo "NO_SLURP"
            exit 0
        fi
        GEOM="$(slurp 2>/dev/null || true)"
        if [ -z "${GEOM}" ]; then
            echo "CANCELLED"
            exit 0
        fi
    fi

    if [ -d "${HOME}/Видео" ]; then
        SAVE_DIR="${HOME}/Видео/Записи"
    else
        SAVE_DIR="${HOME}/Videos/Recordings"
    fi
    mkdir -p "${SAVE_DIR}"
    OUT_MP4="${SAVE_DIR}/rec_$(date +%Y%m%d_%H%M%S).mp4"
    echo "${OUT_MP4}" > "${OUT_FILE_META}"

    AUDIO_SRC=""
    if [ "${AUDIO}" = "1" ] && command -v pactl >/dev/null 2>&1; then
        DEF_SINK="$(pactl get-default-sink 2>/dev/null || true)"
        if [ -n "${DEF_SINK}" ]; then
            AUDIO_SRC="${DEF_SINK}.monitor"
        fi
    fi

    if [ "${REC_BIN}" = "wf-recorder" ]; then
        ARGS=(-f "${OUT_MP4}")
        [ -n "${GEOM}" ] && ARGS+=(-g "${GEOM}")
        [ -n "${AUDIO_SRC}" ] && ARGS+=(--audio="${AUDIO_SRC}")
        nohup wf-recorder "${ARGS[@]}" >/tmp/arushell_rec.log 2>&1 &
        echo $! > "${PID_FILE}"
    elif [ "${REC_BIN}" = "wl-screenrec" ]; then
        ARGS=(-f "${OUT_MP4}")
        [ -n "${GEOM}" ] && ARGS+=(-g "${GEOM}")
        [ -n "${AUDIO_SRC}" ] && ARGS+=(--audio --audio-device "${AUDIO_SRC}")
        nohup wl-screenrec "${ARGS[@]}" >/tmp/arushell_rec.log 2>&1 &
        echo $! > "${PID_FILE}"
    else
        ARGS=(-w screen -f 60 -o "${OUT_MP4}")
        [ -n "${AUDIO_SRC}" ] && ARGS+=(-a default_output)
        nohup gpu-screen-recorder "${ARGS[@]}" >/tmp/arushell_rec.log 2>&1 &
        echo $! > "${PID_FILE}"
    fi

    sleep 0.25
    if is_running; then
        echo "STARTED:${OUT_MP4}"
    else
        rm -f "${PID_FILE}" 2>/dev/null || true
        echo "ERROR"
    fi
    ;;

  stop)
    if is_running; then
        PID="$(cat "${PID_FILE}")"
        kill -INT "${PID}" 2>/dev/null || true
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            kill -0 "${PID}" 2>/dev/null || break
            sleep 0.2
        done
        kill -TERM "${PID}" 2>/dev/null || true
    fi
    rm -f "${PID_FILE}" 2>/dev/null || true
    OUT_MP4="$(cat "${OUT_FILE_META}" 2>/dev/null || true)"
    if [ -n "${OUT_MP4}" ] && [ -f "${OUT_MP4}" ] && command -v wl-copy >/dev/null 2>&1; then
        printf "%s" "${OUT_MP4}" | wl-copy 2>/dev/null || true
    fi
    echo "STOPPED:${OUT_MP4}"
    ;;
esac

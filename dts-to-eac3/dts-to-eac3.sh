#!/usr/bin/env bash
set -euo pipefail

# $1 - 'convert' | 'info'
# $2 - media filename relative to /srv/tmp (e.g. video.mkv)
# $3 - optional comma-separated subtitle stream indices (e.g. "0,1,2")

ACTION="${1:-}"
MEDIA_FILE="${2:-}"
SUB_STREAMS="${3:-}"

if [[ -z "$ACTION" || -z "$MEDIA_FILE" ]]; then
    echo "Usage: $0 <convert|info> <file.mkv> [subtitle_indices]" >&2
    exit 1
fi

if [[ "${BUILD:-0}" == "1" ]]; then
    docker build -t dts-to-eac3 .
fi

case "$ACTION" in
    convert)
        docker run --rm \
            --user "$(id -u):$(id -g)" \
            -v "/srv/tmp:/media:rw" \
            dts-to-eac3 "/media/${MEDIA_FILE}" "$SUB_STREAMS"
        ;;
    info)
        docker run --rm \
            --user "$(id -u):$(id -g)" \
            --entrypoint ffprobe \
            -v "/srv/tmp:/media:ro" \
            dts-to-eac3 \
            -v error -select_streams v:0 \
            -show_entries stream_side_data \
            -of default=nw=1 \
            "/media/${MEDIA_FILE}"
        ;;
    *)
        echo "Unknown action: $ACTION (expected 'convert' or 'info')" >&2
        exit 1
        ;;
esac
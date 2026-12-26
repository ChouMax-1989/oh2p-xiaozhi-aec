#!/bin/sh
set -eu
WORK=/data/open-xiaoai
mkdir -p /tmp/open-xiaoai
chmod 700 /tmp/open-xiaoai
exec 9>/tmp/open-xiaoai/aec-supervisor.lock
flock -n 9 || exit 0
[ -f "$WORK/enabled" ] || exit 0
LOG_DIR="$WORK/logs"
DIAG_LOG="$LOG_DIR/wake-status.log"
mkdir -p "$LOG_DIR"
chmod 700 "$LOG_DIR"
rotate_log() {
    log_path=$1
    [ -f "$log_path" ] || return 0
    log_size=$(wc -c <"$log_path")
    if [ "$log_size" -gt 131072 ]; then
        mv -f "$log_path" "$log_path.1"
    fi
}
log_event() {
    rotate_log "$DIAG_LOG"
    printf '%s %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$1" >>"$DIAG_LOG"
}
log_event 'supervisor_start'
cd "$WORK/aec"
[ -x bin/aplay ] && grep -Eq '^[a-f0-9]{64}  bin/aplay$' SHA256SUMS || exit 1
sha256sum -c SHA256SUMS >/dev/null || exit 1
[ "$(sha256sum "$WORK/client" | cut -d ' ' -f 1)" = 7c19a777bf4bbadb305dd44beb29b344708a35a70923f803ba896542ba5fea20 ] || exit 1
# Refuse to start a second custom consumer. A routing change takes effect after
# the firmware capture has reopened (normally on the next speaker boot).
[ -r /proc/asound/card0/pcm3c/sub0/status ] && grep -q '^closed' /proc/asound/card0/pcm3c/sub0/status || exit 1
owner_pid=
client_pid=
cleanup() {
    if [ -n "$client_pid" ]; then
        for status in /proc/[0-9]*/status; do
            parent=$(awk '/^PPid:/{print $2}' "$status" 2>/dev/null || true)
            if [ "$parent" = "$client_pid" ]; then
                child=${status#/proc/}; child=${child%/status}
                kill "$child" 2>/dev/null || true
            fi
        done
        kill "$client_pid" 2>/dev/null || true
    fi
    [ -z "$owner_pid" ] || kill "$owner_pid" 2>/dev/null || true
    [ -z "$client_pid" ] || wait "$client_pid" 2>/dev/null || true
    [ -z "$owner_pid" ] || wait "$owner_pid" 2>/dev/null || true
    rm -f /tmp/open-xiaoai/aec-pids
}
trap 'cleanup' EXIT
trap 'exit 0' INT TERM HUP
# This mode requests the already implemented continuous VPM stream; no Sherpa is run.
"$WORK/aec/vpm-owner" --wake-mode sherpa </dev/null >/dev/null 2>/tmp/open-xiaoai/aec-owner.log &
owner_pid=$!
attempt=0
while [ ! -S /tmp/family-voice-vpm-audio.sock ]; do
    if ! kill -0 "$owner_pid" 2>/dev/null; then
        log_event 'vpm_owner_exited_before_socket'
        exit 1
    fi
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 30 ]; then
        log_event 'vpm_audio_socket_timeout'
        exit 1
    fi
    sleep 1
done
log_event 'vpm_owner_ready'
last_event_size=0
if [ -f /tmp/open-xiaoai/kws.log ]; then
    last_event_size=$(wc -c </tmp/open-xiaoai/kws.log)
fi
PATH="$WORK/aec/bin:/usr/bin:/bin:/usr/sbin:/sbin" "$WORK/client" "$(cat "$WORK/server.txt")" </dev/null >/dev/null 2>&1 &
client_pid=$!
log_event 'client_started'
printf '%s %s %s\n' "$$" "$owner_pid" "$client_pid" >/tmp/open-xiaoai/aec-pids
while kill -0 "$owner_pid" 2>/dev/null && kill -0 "$client_pid" 2>/dev/null; do
    event_size=0
    if [ -f /tmp/open-xiaoai/kws.log ]; then
        event_size=$(wc -c </tmp/open-xiaoai/kws.log)
    fi
    if [ "$event_size" -gt "$last_event_size" ]; then
        log_event 'wake_event_written'
    elif [ "$event_size" -lt "$last_event_size" ]; then
        log_event 'wake_event_log_reset'
    fi
    last_event_size=$event_size
    sleep 1
done
if ! kill -0 "$owner_pid" 2>/dev/null; then log_event 'vpm_owner_exited'; fi
if ! kill -0 "$client_pid" 2>/dev/null; then log_event 'client_exited'; fi
exit 1

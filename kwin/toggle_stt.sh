#!/usr/bin/env bash

# Configuration paths
WHISPER_DIR="$HOME/whisper.cpp"
WHISPER_BIN="$WHISPER_DIR/build/bin/whisper-cli"
MODEL="$WHISPER_DIR/models/ggml-base.en.bin"
AUDIO_FILE="/tmp/dictation.wav"
PID_FILE="/tmp/dictation.pid"
NOTIFY_FILE="/tmp/dictation_notify.id"

if [ -f "$PID_FILE" ]; then
    # --- 1. STOP RECORDING ---
    PID=$(cat "$PID_FILE")
    kill "$PID" 2>/dev/null
    rm -f "$PID_FILE"
    
    # --- 2. UPDATE NOTIFICATION ---
    # Read the ID of the 'Listening' notification and replace it
    if [ -f "$NOTIFY_FILE" ]; then
        NOTIFY_ID=$(cat "$NOTIFY_FILE")
        notify-send -r "$NOTIFY_ID" "🎙️ Transcribing..." "Processing with Whisper" -t 2000
        rm -f "$NOTIFY_FILE"
    else
        notify-send "🎙️ Transcribing..." "Processing with Whisper" -t 2000
    fi
    
    # --- 3. RUN WHISPER ---
    # -nt strips timestamp output; stderr is silenced to avoid junk output
    TEXT=$("$WHISPER_BIN" -m "$MODEL" -f "$AUDIO_FILE" -nt 2>/dev/null)
    
    # Trim leading/trailing whitespace & newlines
    TEXT=$(echo "$TEXT" | xargs)
    
    # --- 4. INJECT TEXT ---
    if [ -n "$TEXT" ]; then
        # Ensure ydotoold service is running
        if ! systemctl --user is-active --quiet ydotool; then
            systemctl --user start ydotool 2>/dev/null
            sleep 0.3
        fi

        if echo -n "$TEXT " | ydotool type -f - 2>/dev/null; then
            notify-send "✅ Done" "Transcribed and typed" -t 1500
        else
            notify-send "❌ Error" "ydotool failed to type text" -t 2500
        fi
    else
        notify-send "❌ Error" "No speech detected" -t 2000
    fi
else
    # --- 1. START RECORDING ---
    # Captures audio via PulseAudio/PipeWire from KDE's active default input
    parecord --file-format=wav --format=s16le --rate=16000 --channels=1 "$AUDIO_FILE" > /dev/null 2>&1 &
    echo $! > "$PID_FILE"
    
    # --- 2. SPAWN NOTIFICATION ---
    # -p prints the notification ID so we can save it to a file
    # We remove `-u critical` so it doesn't get permanently stuck if the script crashes
    NOTIFY_ID=$(notify-send -p "🎙️ Listening..." "Press hotkey again to transcribe." -t 0)
    echo "$NOTIFY_ID" > "$NOTIFY_FILE"
fi

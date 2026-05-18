# WhisperKey Local Mac

WhisperKey is a small macOS menu bar dictation app tuned through daily use since February 2026.

Hold a shortcut, speak, release, and the transcription is pasted into the active app. It talks to your own local `whisper.cpp` server, so there is no API key and no cloud transcription path.

## Why this exists

This is not trying to be the biggest transcription app. It is built around one daily workflow:

- hold Right Option to record
- release to transcribe and paste
- use Right Option + Space for longer recordings
- keep the user's clipboard intact after auto-paste
- pass custom vocabulary to Whisper for recurring misrecognitions
- convert Traditional Chinese output to Simplified Chinese
- skip silent recordings and stop short recordings after silence

It is especially useful for Chinese / English mixed dictation and for speaking directly into AI tools, editors, chat apps, notes, and browsers.

## Requirements

- macOS
- Xcode
- A local `whisper.cpp` server listening at `127.0.0.1:8178`
- A Whisper model, for example `ggml-large-v3-turbo.bin`

Example `whisper.cpp` server command:

```sh
./build/bin/whisper-server \
  -m ./models/ggml-large-v3-turbo.bin \
  --host 127.0.0.1 \
  --port 8178 \
  -l auto
```

## Build

Open the project:

```sh
open WhisperKeyLocal.xcodeproj
```

Then build and run the `WhisperKey` target in Xcode.

Or build from the command line:

```sh
xcodebuild -project WhisperKeyLocal.xcodeproj -target WhisperKey build
```

## Permissions

WhisperKey needs:

- Microphone access for recording
- Accessibility access to simulate Cmd+V for auto-paste

After rebuilding the app, macOS may require you to toggle Accessibility permission off and on again.

## Usage

- Hold `Right Option`: start recording
- Release `Right Option`: stop, transcribe, and paste
- Press `Right Option + Space`: start long recording
- Press `Right Option + Space` again: stop, transcribe, and copy to clipboard
- Click a history item in the menu bar popover to paste it again

Custom vocabulary can be edited from the menu bar popover. Add words or phrases that Whisper often gets wrong, separated by commas or new lines.

## Notes

- The app sends audio only to the local server configured in `WhisperService.swift`.
- The default local endpoint is `http://127.0.0.1:8178/inference`.
- Transcription history is stored locally.
- Recent recording files are kept briefly under the user's cache directory and cleaned up automatically.


# Background Transcriber for iPhone

A robust iOS app for **continuous background speech-to-text transcription** that handles all iOS quirks to ensure reliable, uninterrupted operation for hours.

## Features

- **Continuous Background Recording**: Transcribes speech even when the app is in the background
- **Automatic Session Management**: Handles iOS's 1-minute speech recognition limit by seamlessly restarting sessions
- **Robust Error Recovery**: Automatically recovers from interruptions, errors, and iOS lifecycle events
- **Health Monitoring**: Built-in diagnostics to monitor transcription health and trigger recovery when needed
- **Persistent Storage**: All transcriptions are saved locally with automatic backups
- **Export Options**: Export transcriptions as text files or copy to clipboard
- **Real-time Display**: View live transcription updates and recent history

## How It Achieves Reliable Background Operation

iOS aggressively suspends background apps. This app uses multiple strategies to ensure continuous operation:

### 1. Audio Session Configuration
```swift
// Uses playAndRecord category with specific options
try audioSession.setCategory(
    .playAndRecord,
    mode: .measurement,
    options: [.mixWithOthers, .duckOthers]
)
```

### 2. Background Modes
The app declares these background modes in `Info.plist`:
- `audio` - For continuous audio recording
- `processing` - For background task processing
- `fetch` - For periodic app refresh

### 3. Keep-Alive Strategies
- **Silent Audio Player**: Plays inaudible audio to keep the audio session active
- **Background Tasks**: Uses `BGTaskScheduler` to schedule periodic wake-ups
- **UIBackgroundTask**: Extends background execution time during critical operations

### 4. Automatic Recovery
- Handles audio interruptions (phone calls, Siri, alarms)
- Recovers from audio route changes (headphone plug/unplug)
- Auto-restarts recognition sessions before iOS's 60-second limit
- Recovers from media server resets

### 5. Health Monitoring
- Continuous health checks every 5 seconds
- Detects prolonged silence and triggers recovery
- Monitors audio session status
- Tracks consecutive errors and triggers full restart if needed

## Requirements

- iOS 15.0+
- iPhone with microphone
- Xcode 15.0+ (for building)

## Installation

### From Xcode

1. Clone this repository
2. Open `BackgroundTranscriber.xcodeproj` in Xcode
3. Select your development team in Signing & Capabilities
4. Build and run on your device

### Permissions Required

The app will request these permissions on first launch:
- **Microphone Access**: Required for audio capture
- **Speech Recognition**: Required for transcription

## Usage

### Basic Operation

1. **Start Recording**: Tap the microphone button to begin transcription
2. **Background Mode**: Simply switch to another app - transcription continues
3. **View Results**: Return to the app to see live transcription and history
4. **Export**: Tap the export button to share or save your transcriptions

### Settings

- **Keep Alive Audio**: Enable for most reliable background operation (recommended)
- **Auto-Restart**: Automatically restart transcription if it fails
- **Auto-Save Interval**: How often to persist transcriptions to storage

### Diagnostics

Access the diagnostics panel (waveform icon) to:
- View current system status
- Check audio session health
- View recent logs
- Force a manual recovery
- Export diagnostic reports

## Architecture

```
BackgroundTranscriber/
├── Sources/
│   ├── App/
│   │   └── BackgroundTranscriberApp.swift    # App entry point
│   ├── Managers/
│   │   ├── AudioSessionManager.swift         # iOS audio session handling
│   │   ├── TranscriptionEngine.swift         # Speech recognition core
│   │   ├── TranscriptionCoordinator.swift    # Orchestrates all components
│   │   ├── PersistenceManager.swift          # Data storage
│   │   ├── BackgroundTaskManager.swift       # iOS background tasks
│   │   └── HealthMonitor.swift               # System health monitoring
│   ├── Models/
│   │   └── TranscriptionState.swift          # Observable app state
│   ├── Views/
│   │   ├── ContentView.swift                 # Main UI
│   │   ├── HistoryView.swift                 # Transcription history
│   │   ├── SettingsView.swift                # App settings
│   │   └── DiagnosticsView.swift             # Debug/diagnostics
│   └── Extensions/
│       └── Logger.swift                       # Logging utilities
└── Info.plist                                 # App configuration
```

## Key Components

### AudioSessionManager
Handles all iOS audio session configuration and interruption handling. This is critical for background operation.

### TranscriptionEngine
Wraps Apple's Speech framework with automatic session restart to work around the 1-minute recognition limit.

### TranscriptionCoordinator
Central coordinator that manages the interaction between all components and handles lifecycle events.

### BackgroundTaskManager
Schedules and handles iOS background tasks to ensure the app gets periodic execution time.

### HealthMonitor
Monitors system health and triggers automatic recovery when issues are detected.

## Troubleshooting

### Transcription Stops in Background

1. Ensure "Keep Alive Audio" is enabled in Settings
2. Check that Background App Refresh is enabled in iOS Settings
3. Disable Low Power Mode
4. Check the Diagnostics panel for errors

### Poor Recognition Quality

1. Ensure you're in a quiet environment
2. Speak clearly at a moderate pace
3. Check the microphone isn't blocked

### High Battery Usage

The app is designed for continuous operation. To reduce battery:
1. Disable "Keep Alive Audio" (may reduce background reliability)
2. Increase the auto-save interval
3. Use on-device recognition when available

## Technical Notes

### iOS Speech Recognition Limits
- Recognition sessions are limited to ~60 seconds
- The app automatically restarts sessions at 55 seconds
- Seamless transition between sessions preserves continuity

### On-Device vs Cloud Recognition
- iOS 13+ supports on-device recognition for better privacy
- The app prefers on-device but falls back to cloud for better accuracy
- On-device is more reliable for offline/background use

### Memory Management
- Transcriptions are saved incrementally to prevent data loss
- Old log entries are automatically pruned
- Memory usage is monitored with alerts at 200MB

## License

MIT License - feel free to use and modify for your needs.

## Contributing

Contributions welcome! Please:
1. Fork the repository
2. Create a feature branch
3. Submit a pull request

## Acknowledgments

- Apple Speech Framework
- AVFoundation for audio handling
- SwiftUI for the interface

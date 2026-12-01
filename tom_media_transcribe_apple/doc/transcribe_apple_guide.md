# Transcripts with Apple's Speech framework

How `AppleTranscriber` uses the system's recognizer on macOS and iOS.

## How a transcript is made

1. `transcribe(sound)` opens a temporary WAV file (16 kHz mono, 16 bit) on
   the Swift side (`begin`) and writes every chunk to it (`append`).
2. When the sound has ended (`finish`), the permission is asked for if it
   was never decided, and an `SFSpeechURLRecognitionRequest` runs over the
   file with `requiresOnDeviceRecognition` and, on macOS 13 and iOS 16,
   `addsPunctuation`.
3. The recognizer finishes one result per utterance and then the task; a
   collector keeps every result. A request that stopped at the first final
   result would lose every sentence but the last.
4. Each utterance becomes a segment: its formatted text, its words with
   start, end and confidence, the segment from its first word's start to
   its last word's end. An utterance without words is dropped; a file
   without speech is an empty transcript.
5. The file is deleted when the request ends, whatever its outcome.

Cancelling while the sound is read drops the file (`abort`); cancelling
while it is recognized cancels the task, and `transcribe` throws
`TomOperationCancelled`.

## The description

| | |
| --- | --- |
| `engine` | `Apple Speech (<locale>)` |
| `inputFormat` | 16 kHz mono |
| `languages` | the transcriber's locale; another language is refused |
| `detectsLanguage` | no |
| `wordTimes`, `confidence` | yes |
| `sendsAudio` | no: on-device recognition is required |

## Capabilities and errors

`capabilities()` asks for no permission; it answers, in this order:

| Situation | Answer |
| --- | --- |
| not macOS or iOS | unavailable |
| permission refused / restricted | unavailable, `permissionRefused` |
| no recognizer for the locale | unavailable, `unsupported` |
| the recognizer does not run on the device | unavailable, `unavailable` |
| not available now (on macOS: Dictation off) | unavailable, `unavailable` |
| otherwise (an undecided permission included) | available |

A recognition that fails throws the typed `MediaException` for its code,
with the system's message and its error domain and code as the detail.

## Permissions

- `NSSpeechRecognitionUsageDescription` in the application's `Info.plist`.
- On macOS, Dictation on in System Settings (Keyboard), else every request
  fails with "Siri and Dictation are disabled".
- On macOS the permission dialog appears only for an application started
  through Launch Services (Finder, Dock, `open`); a binary started from a
  terminal waits for an answer that never comes.

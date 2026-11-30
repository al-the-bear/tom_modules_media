# Recording: the contract

What an application may rely on and what an implementation of
`tom_media_capture` has to do. The symbols are listed in
[api/api_summary_media_capture.md](api/api_summary_media_capture.md); the
values (`AudioRecordingSettings`, `MediaRecording`, `AudioLevel`,
`MediaDevice`) are those of `tom_media_model`, which this package exports.

## The order of calls

1. `capabilities()`: is recording possible here, and what is offered.
2. `permission(request: true)`: may this application record.
3. `devices()`: which microphones or cameras there are, the default first.
4. `start(settings)`: a session.
5. `session.stop()`: the recording. Or `session.cancel()`: nothing.
6. `dispose()` when the recorder is no longer needed.

An application may skip 1 to 3; `start` then fails with the typed error the
skipped step would have shown.

## Capabilities

| Field | `AudioRecorderCapabilities` | `VideoRecorderCapabilities` |
| --- | --- | --- |
| `available`, `code`, `reason` | whether recording is possible, else why | the same |
| `formats` | the file formats that were seen to start | – |
| `mimeType` | – | the type recordings come in (`video/mp4`, `video/webm` in a browser) |
| `pause` | whether a recording can be paused | the same |
| `sampleStream` | whether raw samples can be had while recording | – |
| `requirements` | what has to be installed for more, in words | the same |

An implementation lists a format only after it has started a recording in
it: a platform may claim an encoder and then fail. Where a program is
missing (on Linux), the formats that need it are left out and
`requirements` names it.

## Permission

`MediaPermissionState` is `granted`, `notDetermined`, `denied`,
`permanentlyDenied` or `notApplicable` (a desktop program on Windows or
Linux is not asked). `allowsRecording` is true for the first and the last.

`permission(request: true)` shows the system's dialog when the state is not
determined. A dialog nobody answers ends after `timeout` (a minute by
default) with `notDetermined`; an implementation never waits for ever.

## Sessions

| Member | Contract |
| --- | --- |
| `state` | `recording`, `paused` or `stopped` |
| `elapsed` | the time recorded, pauses left out |
| `levels` | a broadcast stream of `AudioLevel`, about ten a second while recording, that ends with the session; empty for a video without sound |
| `samples` (audio) | a broadcast stream of `AudioChunk` in the device's own format, which each chunk states and which need not be the one asked for |
| `pause()`, `resume()` | hold and go on; `MediaUnavailable` where the recorder cannot pause |
| `stop()` | ends the recording and gives the `MediaRecording` with its format as recorded; a second call fails with `MediaFailed` |
| `cancel()` | ends the recording and deletes what was recorded; safe to call twice |
| `ended` | completes once the session has ended, with a `RecordingEnd`: `stopped` or `cancelled` when the application ended it, or `interrupted`, `deviceLost`, `permissionRevoked`, `failed` when the system did (`bySystem`), with the platform's words in `message` |

The system may end a session: a call or another program takes the device,
the device goes away, the permission is withdrawn. `stop()` then gives what
was recorded up to that moment, or throws `MediaFailed` when nothing was
kept; an application listens to `ended` to tell the user.

A `MediaRecording` says what was recorded. The channel count is the
device's, a browser records WebM, and a platform may choose another sample
rate: code that goes on with the recording reads the recording, not the
settings.

## Refusals

`start` throws:

| Error | When |
| --- | --- |
| `MediaUnavailable` | the capability is not there (its reason is the message) |
| `MediaPermissionRefused` | the permission is not granted |
| `MediaNoDevice` | there is no device, or the one in the settings is gone |
| `MediaUnsupported` | the format is not among `capabilities().formats` |
| `TomOperationCancelled` | the token was cancelled |

## Testing with the fakes

`package:tom_media_capture/testing.dart` exports the API and three fakes.

```dart
final recorder = FakeAudioRecorder(
  permissionState: MediaPermissionState.notDetermined,
)..permissionAfterRequest = MediaPermissionState.denied;

await tester.pumpWidget(RecordButton(recorder: recorder));
```

- `FakeAudioRecorder` and `FakeVideoRecorder` answer a scripted
  `capability`, `permissionState` and device list, refuse a start as the
  table above says, and keep the `started` settings and the `sessions`.
- `FakeRecordingSession` records nothing: a test feeds it with
  `emitLevel` and `emitSamples`, and reads `calls` (`pause`, `resume`,
  `stop`, `cancel`).

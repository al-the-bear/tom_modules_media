# Header fixtures

Small files `readMediaHeader` is tested on, made with ffmpeg from a test tone
and a test picture. ffmpeg writes the movie box of an MPEG-4 file after the
media data, as AVFoundation does.

| File | Made with |
| --- | --- |
| `tone_aac_mono.m4a` | `ffmpeg -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=1.5" -ac 1 -c:a aac -b:a 64k` |
| `tone_16k_stereo.wav` | `ffmpeg -f lavfi -i "sine=frequency=440:sample_rate=16000:duration=1" -ac 2 -c:a pcm_s16le` |
| `tone_mono.flac` | `ffmpeg -f lavfi -i "sine=frequency=440:sample_rate=48000:duration=2" -ac 1 -c:a flac` |
| `tone_stereo.opus` | `ffmpeg -f lavfi -i "sine=frequency=440:sample_rate=48000:duration=1" -ac 2 -c:a libopus -b:a 32k` |
| `picture_320x240.mp4` | `ffmpeg -f lavfi -i "testsrc=size=320x240:rate=15:duration=1" -f lavfi -i "sine=...:duration=1" -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -b:a 32k -shortest` |
| `picture.webm` | `ffmpeg -f lavfi -i "testsrc=size=160x120:rate=10:duration=1" -c:v libvpx-vp9 -b:v 50k` |

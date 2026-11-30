# Fixtures

`picture_320x240.mp4`: one second of a 320×240 test picture at 15 frames a second (H.264) with a 440 Hz tone (AAC-LC mono, 44.1 kHz), made with
`ffmpeg -f lavfi -i "testsrc=size=320x240:rate=15:duration=1" -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=1" -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -b:a 32k -shortest`.
The fake camera hands it out as what a recording wrote, so the recorder reads its header back.

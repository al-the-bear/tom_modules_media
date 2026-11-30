# Fixtures

`tone_aac_mono.m4a`: 1.5 s of a 440 Hz tone, AAC-LC mono at 44.1 kHz in an M4A file, made with
`ffmpeg -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=1.5" -ac 1 -c:a aac -b:a 64k`.
The fake `record` hands it out as what an AAC recording wrote, so the recorder reads its header back.

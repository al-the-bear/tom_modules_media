# The sample video

`speech_two.mp4` is the source of the example's check and its *Sample
video* button: 61.16 s, 320×240 H.264 at 15 frames per second, its sound
AAC-LC at 48 kHz mono, 1.44 MB.

- **The sound** is the FLEURS passage `en_two` of the transcript and
  analysis examples: six English sentences read by six FLEURS readers,
  men and women alternating, joined. FLEURS
  is Google's, under CC-BY-4.0 (Conneau et al., "FLEURS: Few-shot Learning
  Evaluation of Universal Representations of Speech", 2022, `google/fleurs`
  on Hugging Face); the sentences and the voices are FLEURS's.
- **The picture** is FFmpeg's `testsrc2` test pattern.
- `speech_two.txt` is the text read (the reference of the word error rate)
  and `speech_two.json` the marked speech stretches and sentences with
  their readers (`voice`) and the readers' sex (`speaker`): the references
  of the speech F1 and of the diarization error rate, which the chain,
  telling the separation there are two speakers, takes as men and women.
  Both are copied from the analysis fixture `en_two`.
- **Loudness by FFmpeg's `ebur128` filter** (`-af ebur128=peak=true`):
  integrated −24.9 LUFS, loudness range 9.0 LU, true peak −1.3 dBFS. The
  check holds the analysis to these.

Written with FFmpeg 8:

```bash
ffmpeg -f lavfi -i "testsrc2=size=320x240:rate=15" -i en_two.wav \
  -map 0:v -map 1:a -t 61.16 \
  -c:v libx264 -profile:v high -pix_fmt yuv420p -g 30 -b:v 120k \
  -c:a aac -b:a 64k -ar 48000 -ac 1 -movflags +faststart speech_two.mp4
```

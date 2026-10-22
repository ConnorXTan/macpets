# HyperFrames promo

A second promo, made with [HyperFrames](https://github.com/heygen-com/hyperframes)
(HTML compositions rendered to MP4) to compare with the Remotion video in
`demo/`. A 29 s "nature documentary" about the pet, in two projects:
`macpets-promo` (1920×1080) and `macpets-promo-vertical` (1080×1920). Each
has its brief (`BRIEF.md`), plan (`STORYBOARD.md`), narration (`SCRIPT.md`)
and frames (`compositions/frames/`). The HyperFrames skills are in
`.claude/skills`, so a Claude session started in this folder loads them.

## Render

```
./app-assets.sh                     # the app's own pictures → assets/app-* (gitignored)
export PATH="$HOME/.nvm/versions/node/v24.15.0/bin:$PATH"   # needs Node 22+
export HYPERFRAMES_SKIP_SKILLS=1    # keeps the CLI from installing its skills globally
cd macpets-promo                    # or macpets-promo-vertical
npx hyperframes preview             # Studio: watch and edit
npx hyperframes render --quality high --output ../../demo/out/macpets-hyperframes-landscape.mp4   # -vertical.mp4 for the vertical project
```

Needs FFmpeg. Making the narration again needs Kokoro in a Python
environment: `python3.12 -m venv .venv && .venv/bin/pip install kokoro-onnx
soundfile`, then `HYPERFRAMES_PYTHON=.venv/bin/python`.

The music (`assets/bgm/track.wav`) is MusicGen medium, made outside the
skill's own script (which uses the small model): `.venv/bin/pip install
transformers torch`, the prompt and seed in `audio_meta.json`, half precision
on the GPU (full precision ran a 16 GB Mac out of memory), then trimmed to the
cut, faded and set to −16 LUFS. The bed plays at `data-volume="1"` with the
skill's voiceover carve (`hyperframes-audio/scripts/carve.mjs`). The carve
already ducks the bed under the voice, so the assembler's default 0.12 on top
of it left the music 35 dB under the narration, effectively silent.

The pet clips live inside their frames, not at the top of `index.html` where
the skill's `assemble-index.mjs` puts them: up there they can't follow a
frame's fades and slides, so pets popped in and card windows went empty at
scene changes. Clips that pop in with a card or drop onto a seat sit in a
wrapper the frame's timeline animates. Don't run `assemble-index.mjs` again
(it rejects media inside a frame); edit `index.html` by hand. Sounds and
credits: `CREDITS.md`.

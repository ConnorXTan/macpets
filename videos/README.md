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
npx hyperframes render --quality high --output renders/video.mp4
```

Needs FFmpeg. Making the narration again needs Kokoro in a Python
environment: `python3.12 -m venv .venv && .venv/bin/pip install kokoro-onnx
soundfile`, then `HYPERFRAMES_PYTHON=.venv/bin/python`.

Running the skill's `assemble-index.mjs` again: it moves each frame's clips
into `index.html` and removes them from the frame file, so restore the
frames from git first. Sounds and credits: `CREDITS.md`.

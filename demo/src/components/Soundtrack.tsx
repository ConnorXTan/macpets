import React from "react";
import { Audio } from "@remotion/media";
import { interpolate, random, staticFile } from "remotion";
import { CUES, FILES, HEART_EVERY, MIX, MUSIC, PETTING, RAMP, hasMusic } from "../audio";
import { TOTAL_DURATION } from "../timings";
import { useClip } from "./manifest";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

type Stretch = { from: number; to: number; petted: number };

/** The petted stretches in video frames, each clamped to what is left of the clip's petted segment. */
const useStretches = (): Stretch[] => {
  const seg = useClip("petted").segment("petted");
  const length = seg.to - seg.from + 1;
  return PETTING.map((p) => ({ from: p.from, petted: p.petted, to: Math.min(p.to, p.from + length - p.petted) }));
};

/**
 * Every heart that spawns over a stretch (see HEART_EVERY). A stretch that
 * opens mid-petting picks up the app's heart rhythm where it already is.
 */
const heartsIn = (s: Stretch) => {
  const first = s.from + ((HEART_EVERY - (s.petted % HEART_EVERY)) % HEART_EVERY);
  return Array.from({ length: Math.max(0, Math.ceil((s.to - first) / HEART_EVERY)) }, (_, i) => first + i * HEART_EVERY);
};

/** Fades the looped purr in at the stretch's start and out past its end. */
const Purr: React.FC<{ stretch: Stretch }> = ({ stretch }) => {
  const length = stretch.to - stretch.from;
  return (
    <Audio
      name="Purr"
      src={staticFile(FILES.purr)}
      from={stretch.from}
      durationInFrames={length + RAMP.purrOut}
      loop
      loopVolumeCurveBehavior="extend"
      volume={(f) =>
        MIX.master * MIX.purr * interpolate(f, [0, RAMP.purrIn, length, length + RAMP.purrOut], [0, 1, 1, 0], clamp)
      }
    />
  );
};

/** One soft pop per heart, cycling the three pitches, each a touch louder or quieter. */
const HeartPops: React.FC<{ stretch: Stretch }> = ({ stretch }) => (
  <>
    {heartsIn(stretch).map((at, i) => (
      <Audio
        key={at}
        name="Heart pop"
        src={staticFile(FILES.pops[i % FILES.pops.length])}
        from={at}
        volume={MIX.master * MIX.pops * (0.5 + 0.3 * random(`pop-${at}`))}
      />
    ))}
  </>
);

/** All of the video's sound, laid over the whole timeline (cues in audio.ts). */
export const Soundtrack: React.FC = () => {
  const stretches = useStretches();
  const sfx = (gain: number) => MIX.master * gain;

  return (
    <>
      {hasMusic() ? (
        <Audio
          name="Music"
          src={staticFile(MUSIC.file)}
          volume={(f) => {
            // Dips under the purr, then fades out at the end.
            const duck = Math.max(
              ...stretches.map((s) =>
                interpolate(f, [s.from - RAMP.duck, s.from, s.to, s.to + RAMP.duck], [0, 1, 1, 0], clamp),
              ),
            );
            return (
              MIX.master *
              interpolate(duck, [0, 1], [MIX.music, MIX.musicDucked]) *
              interpolate(f, [CUES.musicFadeOut, TOTAL_DURATION], [1, 0], clamp)
            );
          }}
        />
      ) : null}

      {stretches.map((s) => (
        <React.Fragment key={s.from}>
          <Purr stretch={s} />
          <HeartPops stretch={s} />
        </React.Fragment>
      ))}

      <Audio name="Chime: title" src={staticFile(FILES.chime)} from={CUES.title} volume={sfx(MIX.chime)} />
      {CUES.turns.map((at) => (
        <Audio key={at} name="Whoosh: turn" src={staticFile(FILES.whoosh)} from={at} volume={sfx(MIX.whoosh)} />
      ))}
      <Audio name="Dim: hand over the sensor" src={staticFile(FILES.dim)} from={CUES.handDim} volume={sfx(MIX.dim)} />
      {CUES.bagsLand.map((at, i) => (
        <Audio key={at} name="Pop: bag lands" src={staticFile(FILES.pops[i])} from={at} volume={sfx(MIX.slap * 0.8)} />
      ))}
      <Audio name="Chime: overtake" src={staticFile(FILES.chime)} from={CUES.overtake} volume={sfx(MIX.chime)} />
      {CUES.stickers.map((at) => (
        <Audio key={at} name="Pop: sticker" src={staticFile(FILES.pops[2])} from={at} volume={sfx(MIX.slap)} />
      ))}
      <Audio name="Shimmer: new #1" src={staticFile(FILES.shimmer)} from={CUES.stickers[1]} volume={sfx(MIX.shimmer)} />
      <Audio name="Chime: back" src={staticFile(FILES.chime)} from={CUES.backTitle} volume={sfx(MIX.chime)} />
    </>
  );
};

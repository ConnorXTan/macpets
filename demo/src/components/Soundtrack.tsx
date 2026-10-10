import React from "react";
import { Audio } from "@remotion/media";
import { interpolate, random, staticFile } from "remotion";
import { CUES, FILES, HEART_EVERY, MIX, MUSIC, PETTING, RAMP, hasMusic } from "../audio";
import { TOTAL_DURATION } from "../timings";
import { useClip } from "./manifest";

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

type Stretch = { from: number; to: number };

/** A petted stretch in video frames, clamped to the clip's petted segment. */
const useStretch = (p: (typeof PETTING)[keyof typeof PETTING]): Stretch => {
  const seg = useClip(p.clip).segment("petted");
  return { from: p.from, to: Math.min(p.glow, p.from + seg.to - seg.from + 1) };
};

/** Every heart that spawns over a stretch (see HEART_EVERY). */
const heartsIn = (s: Stretch) =>
  Array.from({ length: Math.ceil((s.to - s.from) / HEART_EVERY) }, (_, i) => s.from + i * HEART_EVERY);

/** Fades a looped recording in at the stretch's start and out past its end. */
const PettingSound: React.FC<{ name: string; src: string; gain: number; stretch: Stretch }> = ({
  name,
  src,
  gain,
  stretch,
}) => {
  const length = stretch.to - stretch.from;
  return (
    <Audio
      name={name}
      src={staticFile(src)}
      from={stretch.from}
      durationInFrames={length + RAMP.purrOut}
      loop
      loopVolumeCurveBehavior="extend"
      volume={(f) =>
        MIX.master * gain * interpolate(f, [0, RAMP.purrIn, length, length + RAMP.purrOut], [0, 1, 1, 0], clamp)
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
  const mochi = useStretch(PETTING.mochi);
  const dog = useStretch(PETTING.dog);
  const ducked = [mochi, dog];
  const sfx = (gain: number) => MIX.master * gain;

  return (
    <>
      {hasMusic() ? (
        <Audio
          name="Music"
          src={staticFile(MUSIC.file)}
          volume={(f) => {
            // Dips under the purr and the dog, then fades out with the outro.
            const duck = Math.max(
              ...ducked.map((s) =>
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

      {/* Hook */}
      <Audio name="Whoosh: hook push-in" src={staticFile(FILES.whoosh)} from={CUES.hookPush} volume={sfx(MIX.whoosh)} />
      <Audio name="Chime: title" src={staticFile(FILES.chime)} from={CUES.title} volume={sfx(MIX.chime)} />

      {/* Cover the sensor to pet */}
      <Audio name="Whoosh: to petting" src={staticFile(FILES.whoosh)} from={CUES.toPet} volume={sfx(MIX.whoosh)} />
      <Audio name="Dim: hand over the sensor" src={staticFile(FILES.dim)} from={CUES.handDim} volume={sfx(MIX.dim)} />
      <PettingSound name="Purr" src={FILES.purr} gain={MIX.purr} stretch={mochi} />
      <HeartPops stretch={mochi} />

      {/* Your own pet */}
      <Audio name="Whoosh: to own pet" src={staticFile(FILES.whoosh)} from={CUES.toOwnPet} volume={sfx(MIX.whoosh)} />
      <Audio name="Shimmer: scan" src={staticFile(FILES.shimmer)} from={CUES.scan} volume={sfx(MIX.shimmer)} />
      <Audio name="Pop: dog badge" src={staticFile(FILES.pops[1])} from={CUES.badge} volume={sfx(MIX.badge)} />
      <Audio name="Whoosh: onto the Mac" src={staticFile(FILES.whoosh)} from={CUES.toMac} volume={sfx(MIX.whoosh)} />
      <Audio name="Dim: hand over dog" src={staticFile(FILES.dim)} from={CUES.dogDim} volume={sfx(MIX.dim)} />
      <PettingSound name="Dog thump" src={FILES.dog} gain={MIX.dog} stretch={dog} />
      <HeartPops stretch={dog} />

      {/* Friends */}
      <Audio name="Whoosh: to friends" src={staticFile(FILES.whoosh)} from={CUES.toFriends} volume={sfx(MIX.whoosh)} />
      <Audio name="Chime: overtake" src={staticFile(FILES.chime)} from={CUES.overtake} volume={sfx(MIX.chime)} />
      <Audio name="Pop: friend request" src={staticFile(FILES.pops[2])} from={CUES.request} volume={sfx(MIX.badge)} />
      <Audio name="Click: accept" src={staticFile(FILES.click)} from={CUES.accept} volume={sfx(MIX.badge)} />

      {/* Outro */}
      <Audio name="Whoosh: to outro" src={staticFile(FILES.whoosh)} from={CUES.toOutro} volume={sfx(MIX.whoosh)} />
      <Audio name="Chime: outro logo" src={staticFile(FILES.chime)} from={CUES.outroLogo} volume={sfx(MIX.chime)} />
    </>
  );
};

import React from "react";
import { TransitionSeries, linearTiming } from "@remotion/transitions";
import { fade } from "@remotion/transitions/fade";
import { Soundtrack } from "./components/Soundtrack";
import { Friends } from "./scenes/Friends";
import { Hook } from "./scenes/Hook";
import { Moods } from "./scenes/Moods";
import { Outro } from "./scenes/Outro";
import { PetIt } from "./scenes/PetIt";
import { SCENES, TRANSITION } from "./timings";

const crossfade = <TransitionSeries.Transition presentation={fade()} timing={linearTiming({ durationInFrames: TRANSITION })} />;

/**
 * The whole demo, about 26 seconds. The same scenes make both cuts: each
 * lays itself out for the frame it's given (see layout.ts). Scene lengths
 * and the crossfade live in timings.ts, sound cues in audio.ts.
 */
export const MacPetsDemo: React.FC = () => (
  <>
    <TransitionSeries>
      <TransitionSeries.Sequence name="Hook" durationInFrames={SCENES.hook} premountFor={30}>
        <Hook />
      </TransitionSeries.Sequence>
      {crossfade}
      <TransitionSeries.Sequence name="Cover the sensor to pet" durationInFrames={SCENES.pet} premountFor={30}>
        <PetIt />
      </TransitionSeries.Sequence>
      {crossfade}
      <TransitionSeries.Sequence name="Moods" durationInFrames={SCENES.moods} premountFor={30}>
        <Moods />
      </TransitionSeries.Sequence>
      {crossfade}
      <TransitionSeries.Sequence name="Friends" durationInFrames={SCENES.friends} premountFor={30}>
        <Friends />
      </TransitionSeries.Sequence>
      {crossfade}
      <TransitionSeries.Sequence name="Outro" durationInFrames={SCENES.outro} premountFor={30}>
        <Outro />
      </TransitionSeries.Sequence>
    </TransitionSeries>
    <Soundtrack />
  </>
);

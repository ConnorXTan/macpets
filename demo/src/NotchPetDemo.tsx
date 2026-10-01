import React from "react";
import { TransitionSeries, linearTiming } from "@remotion/transitions";
import { fade } from "@remotion/transitions/fade";
import { Soundtrack } from "./components/Soundtrack";
import { CupHand } from "./scenes/CupHand";
import { Hook } from "./scenes/Hook";
import { Moods } from "./scenes/Moods";
import { Outro } from "./scenes/Outro";
import { OwnHand } from "./scenes/OwnHand";
import { OwnPet } from "./scenes/OwnPet";
import { SCENES, TRANSITION } from "./timings";

/** The whole demo. Scene lengths and the crossfade live in timings.ts, sound cues in audio.ts. */
export const NotchPetDemo: React.FC = () => (
  <>
    <TransitionSeries>
      <TransitionSeries.Sequence name="Hook" durationInFrames={SCENES.hook} premountFor={30}>
        <Hook />
      </TransitionSeries.Sequence>
      <TransitionSeries.Transition presentation={fade()} timing={linearTiming({ durationInFrames: TRANSITION })} />
      <TransitionSeries.Sequence name="Cup your hand" durationInFrames={SCENES.hand} premountFor={30}>
        <CupHand />
      </TransitionSeries.Sequence>
      <TransitionSeries.Transition presentation={fade()} timing={linearTiming({ durationInFrames: TRANSITION })} />
      <TransitionSeries.Sequence name="A hand of your own" durationInFrames={SCENES.ownHand} premountFor={30}>
        <OwnHand />
      </TransitionSeries.Sequence>
      <TransitionSeries.Transition presentation={fade()} timing={linearTiming({ durationInFrames: TRANSITION })} />
      <TransitionSeries.Sequence name="Moods" durationInFrames={SCENES.moods} premountFor={30}>
        <Moods />
      </TransitionSeries.Sequence>
      <TransitionSeries.Transition presentation={fade()} timing={linearTiming({ durationInFrames: TRANSITION })} />
      <TransitionSeries.Sequence name="Your own pet" durationInFrames={SCENES.ownPet} premountFor={30}>
        <OwnPet />
      </TransitionSeries.Sequence>
      <TransitionSeries.Transition presentation={fade()} timing={linearTiming({ durationInFrames: TRANSITION })} />
      <TransitionSeries.Sequence name="Outro" durationInFrames={SCENES.outro} premountFor={30}>
        <Outro />
      </TransitionSeries.Sequence>
    </TransitionSeries>
    <Soundtrack />
  </>
);

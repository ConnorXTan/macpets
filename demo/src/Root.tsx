import React from "react";
import { Composition, Folder } from "remotion";
import { NotchPetDemo } from "./NotchPetDemo";
import { CupHand } from "./scenes/CupHand";
import { Hook } from "./scenes/Hook";
import { OwnHand } from "./scenes/OwnHand";
import { HandPreview } from "./dev/HandPreview";
import { Moods } from "./scenes/Moods";
import { Outro } from "./scenes/Outro";
import { OwnPet } from "./scenes/OwnPet";
import { FPS, HEIGHT, SCENES, TOTAL_DURATION, WIDTH } from "./timings";

export const RemotionRoot: React.FC = () => (
  <>
    <Composition
      id="NotchPetDemo"
      component={NotchPetDemo}
      durationInFrames={TOTAL_DURATION}
      fps={FPS}
      width={WIDTH}
      height={HEIGHT}
    />
    <Folder name="Scenes">
      <Composition id="Hook" component={Hook} durationInFrames={SCENES.hook} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="CupHand" component={CupHand} durationInFrames={SCENES.hand} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="OwnHand" component={OwnHand} durationInFrames={SCENES.ownHand} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="Moods" component={Moods} durationInFrames={SCENES.moods} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="OwnPet" component={OwnPet} durationInFrames={SCENES.ownPet} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="Outro" component={Outro} durationInFrames={SCENES.outro} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="HandPreview" component={HandPreview} durationInFrames={1} fps={FPS} width={960} height={720} />
    </Folder>
  </>
);

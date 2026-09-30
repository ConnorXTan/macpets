import React from "react";
import { Composition, Folder } from "remotion";
import { NotchPetDemo } from "./NotchPetDemo";
import { CupHand } from "./scenes/CupHand";
import { Hook } from "./scenes/Hook";
import { Moods } from "./scenes/Moods";
import { Outro } from "./scenes/Outro";
import { OwnPet } from "./scenes/OwnPet";
import { Stroke } from "./scenes/Stroke";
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
      <Composition id="Stroke" component={Stroke} durationInFrames={SCENES.stroke} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="CupHand" component={CupHand} durationInFrames={SCENES.hand} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="Moods" component={Moods} durationInFrames={SCENES.moods} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="OwnPet" component={OwnPet} durationInFrames={SCENES.ownPet} fps={FPS} width={WIDTH} height={HEIGHT} />
      <Composition id="Outro" component={Outro} durationInFrames={SCENES.outro} fps={FPS} width={WIDTH} height={HEIGHT} />
    </Folder>
  </>
);

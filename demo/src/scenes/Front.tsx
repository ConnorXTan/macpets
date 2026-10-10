import React from "react";
import { useCurrentFrame } from "remotion";
import { Bag } from "../components/Bag";
import { Burst } from "../components/Burst";
import { PaintedHand, handCover, handGlide, handHeightFor } from "../components/Hand";
import { Laptop, laptop } from "../components/Laptop";
import { PetClip } from "../components/PetClip";
import { PetAt } from "../components/Pet";
import { useClip } from "../components/manifest";
import { Headline, Line } from "../components/Type";
import { useLayout } from "../layout";
import { BEATS } from "../timings";

const b = BEATS.front;

/**
 * The front of the bag, already mid-action: the app's painted hand comes
 * down over the light sensor and Mochi purrs in the screen window before
 * the name lands.
 */
export const Front: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait, height } = useLayout();
  const petted = useClip("petted").segment("petted");
  // The lid runs off the frame; in portrait it's wide and set right, so the
  // hand comes down beside the name rather than through it.
  const g = portrait ? laptop(13, 640, 1300) : laptop(600, 500, 1220);
  // Mochi sits to one side of the camera, so your hand on the sensor and the
  // app's hand on Mochi read as cause and effect, not one arm.
  const pet = portrait ? { cx: 300, feetY: 1560, h: 600 } : { cx: 900, feetY: 1072, h: 430 };
  const tipY = g.sensor.y + g.bezel * 0.9;
  // Tall enough that the painted wrist always runs off the top of the frame.
  const handH = handHeightFor(tipY) + 24;

  return (
    <Bag>
      <Laptop g={g} frameHeight={height} />
      <PetAt clip="petted" cx={pet.cx} feetY={pet.feetY} height={pet.h}>
        {(w) => <PetClip clip="petted" startAt={petted.from - b.dark} width={w} />}
      </PetAt>
      <PaintedHand
        tipX={g.sensor.x}
        tipY={tipY}
        height={handH}
        cover={handCover(frame, b)}
        glide={handGlide(frame, b.dark)}
        // the portrait hand is huge beside the name, so its stroke stays small
        reach={portrait ? 28 : undefined}
      />
      {portrait ? (
        <>
          <Headline at={b.title} size={168} style={{ left: 60, top: 210, transformOrigin: "left center" }}>
            Mac
            <br />
            Pets
          </Headline>
          <Line at={b.tagline} size={42} style={{ left: 64, top: 530 }}>
            A pet that lives
            <br />
            on your Mac
          </Line>
          <Burst at={b.burst} size={300} fontSize={50} angle={8} style={{ left: 720, top: 1060 }}>
            Pet it
            <br />
            with your
            <br />
            hand
          </Burst>
        </>
      ) : (
        <>
          <Headline at={b.title} size={200} style={{ left: 88, top: 82, transformOrigin: "left center" }}>
            Mac Pets
          </Headline>
          <Line at={b.tagline} size={48} style={{ left: 96, top: 282 }}>
            A pet that lives on your Mac
          </Line>
          <Burst at={b.burst} size={360} fontSize={58} style={{ left: 120, top: 420 }}>
            Pet it
            <br />
            with your
            <br />
            hand
          </Burst>
        </>
      )}
    </Bag>
  );
};

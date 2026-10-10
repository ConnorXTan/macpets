import React from "react";
import { useCurrentFrame } from "remotion";
import { Bag } from "../components/Bag";
import { Burst } from "../components/Burst";
import { PaintedHand, handCover, handGlide } from "../components/Hand";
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
  const g = portrait ? laptop(60, 900, 960) : laptop(600, 500, 1220);
  // Mochi sits to one side of the camera, so your hand on the sensor and the
  // app's hand on Mochi read as cause and effect, not one arm.
  const pet = portrait ? { cx: 320, feetY: 1600, h: 520 } : { cx: 930, feetY: 1072, h: 430 };
  const handH = portrait ? 470 : 620;

  return (
    <Bag>
      <Laptop g={g} frameHeight={height} />
      <PetAt clip="petted" cx={pet.cx} feetY={pet.feetY} height={pet.h}>
        {(w) => <PetClip clip="petted" startAt={petted.from - b.dark} width={w} />}
      </PetAt>
      <PaintedHand
        tipX={g.sensor.x}
        tipY={g.sensor.y + g.bezel * 0.9}
        height={handH}
        cover={handCover(frame, b)}
        glide={handGlide(frame, b.dark)}
      />
      {portrait ? (
        <>
          <Headline at={b.title} size={196} style={{ left: 0, right: 0, top: 200, textAlign: "center" }}>
            Mac Pets
          </Headline>
          <Line at={b.tagline} size={46} style={{ left: 0, right: 0, top: 404, textAlign: "center" }}>
            A pet that lives on your Mac
          </Line>
          <Burst at={b.burst} size={300} fontSize={50} angle={8} style={{ left: 740, top: 1080 }}>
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

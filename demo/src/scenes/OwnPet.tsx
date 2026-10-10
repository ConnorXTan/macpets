import React from "react";
import {
  AbsoluteFill,
  Easing,
  Img,
  Interactive,
  Sequence,
  interpolate,
  useCurrentFrame,
} from "remotion";
import { Caption } from "../components/Caption";
import { CuppedHand, handCover, handStroke, lightLevel } from "../components/Hand";
import { Check, Paw } from "../components/Icons";
import { LightMeter } from "../components/LightMeter";
import { useStaticImage } from "../components/manifest";
import { MacStage, closeCamera } from "../components/MacStage";
import { PettedPet } from "../components/PettedPet";
import { PlaceholderPet } from "../components/PlaceholderPet";
import { useLayout } from "../layout";
import { colors, fontFamily, sceneBackground } from "../theme";
import { BEATS, SCENES } from "../timings";

const b = BEATS.ownPet;
const ease = Easing.bezier(0.16, 1, 0.3, 1);
const PHOTO = 600;
/** The photo card: left of the words in landscape, above them in portrait. */
const useCard = () => {
  const { portrait, width } = useLayout();
  return portrait ? { left: (width - PHOTO) / 2, top: 330 } : { left: 250, top: 210 };
};

const clamp = { extrapolateLeft: "clamp", extrapolateRight: "clamp" } as const;

/** Stand-in photo until stills/dog-photo.png exists. */
const FakePhoto: React.FC = () => (
  <div
    style={{
      width: PHOTO,
      height: PHOTO,
      background:
        "radial-gradient(ellipse 60% 40% at 50% 95%, #6E8B4E, transparent 70%), linear-gradient(180deg, #9CC3E6 0%, #CFE3D0 55%, #7FA05C 56%, #5E7F42 100%)",
    }}
  >
    <div style={{ position: "absolute", left: 0, top: 180, width: PHOTO, height: PHOTO * 0.6 }}>
      <PlaceholderPet activity="awake" t={0.4} species="dog" />
    </div>
  </div>
);

const Cutout: React.FC<{ src: string | null | undefined }> = ({ src }) =>
  src ? (
    <Img src={src} style={{ width: "100%", height: "100%", objectFit: "contain" }} />
  ) : (
    <div style={{ position: "absolute", left: 0, top: 120, width: PHOTO, height: PHOTO * 0.6 }}>
      <PlaceholderPet activity="awake" t={0.4} species="dog" />
    </div>
  );

const PhotoToCutout: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait } = useLayout();
  const CARD = useCard();
  const photo = useStaticImage("stills/dog-photo.png");
  const cutout = useStaticImage("stills/dog-cutout.png");
  const scanY = interpolate(frame, [b.scan, b.scanEnd], [0, PHOTO], {
    ...clamp,
    easing: Easing.bezier(0.45, 0, 0.55, 1),
  });
  const lifted = interpolate(frame, [b.lift, b.lift + 28], [0, 1], clamp);

  return (
    <AbsoluteFill style={{ background: sceneBackground, fontFamily }}>
      {/* the photo card, dropped onto the desk */}
      <div
        style={{
          position: "absolute",
          left: CARD.left,
          top: CARD.top,
          width: PHOTO,
          height: PHOTO,
          rotate: interpolate(frame, [b.photoIn, b.photoIn + 40, b.lift, b.lift + 30], ["-9deg", "-3deg", "-3deg", "0deg"], {
            ...clamp,
            easing: [Easing.spring({ damping: 12 }), Easing.linear, ease],
          }),
          translate: interpolate(frame, [b.photoIn, b.photoIn + 40], ["0px -1000px", "0px 0px"], {
            ...clamp,
            easing: Easing.spring({ damping: 15 }),
          }),
        }}
      >
        <div
          style={{
            position: "absolute",
            inset: -16,
            borderRadius: 40,
            background: "#F6EFE6",
            boxShadow: "0 40px 100px rgba(0,0,0,0.55)",
            opacity: 1 - lifted,
          }}
        />
        <div
          style={{
            position: "absolute",
            inset: 0,
            borderRadius: 26,
            overflow: "hidden",
            opacity: 1 - lifted,
            filter: `blur(${lifted * 14}px)`,
            scale: String(1 + lifted * 0.06),
          }}
        >
          {photo ? (
            <Img src={photo} style={{ width: PHOTO, height: PHOTO, objectFit: "cover" }} />
          ) : (
            <FakePhoto />
          )}
          {/* scanned region gets a cool tint */}
          <div
            style={{
              position: "absolute",
              left: 0,
              top: 0,
              width: PHOTO,
              height: scanY,
              background: "rgba(140, 170, 255, 0.16)",
            }}
          />
        </div>
        {/* the scan line */}
        <div
          style={{
            position: "absolute",
            left: -30,
            width: PHOTO + 60,
            top: scanY - 2,
            height: 4,
            borderRadius: 2,
            background: "#fff",
            boxShadow: "0 0 24px 6px rgba(150,190,255,0.9)",
            opacity: interpolate(frame, [b.scan, b.scan + 6, b.scanEnd - 6, b.scanEnd], [0, 1, 1, 0], clamp),
          }}
        />
        {/* the cut-out, lifted off the photo */}
        <div
          style={{
            position: "absolute",
            inset: 0,
            opacity: lifted,
            scale: interpolate(frame, [b.lift, b.lift + 40], [0.9, 1.04], {
              ...clamp,
              easing: Easing.spring({ damping: 11 }),
              output: "perceptual-scale",
            }),
            filter: "drop-shadow(0 0 22px rgba(255, 200, 140, 0.55)) drop-shadow(0 26px 30px rgba(0,0,0,0.5))",
          }}
        >
          <Cutout src={cutout} />
        </div>
        {/* species badge */}
        <div
          style={{
            position: "absolute",
            right: -30,
            top: -10,
            display: "flex",
            alignItems: "center",
            gap: 12,
            padding: "14px 28px 14px 22px",
            borderRadius: 999,
            background: colors.mochi,
            color: "#2A1406",
            fontSize: 46,
            fontWeight: 700,
            boxShadow: "0 16px 40px rgba(0,0,0,0.45)",
            scale: interpolate(frame, [b.badge, b.badge + 24], [0, 1], {
              ...clamp,
              easing: Easing.spring({ damping: 9 }),
              output: "perceptual-scale",
            }),
          }}
        >
          <Paw size={40} color="#2A1406" />
          Dog
        </div>
      </div>

      {/* the words */}
      <div
        style={
          portrait
            ? { position: "absolute", left: 60, right: 60, top: 1040, color: colors.ink, textAlign: "center", display: "flex", flexDirection: "column", alignItems: "center" }
            : { position: "absolute", left: 1010, top: 290, width: 800, color: colors.ink }
        }
      >
        <Interactive.Div
          name="Own pet title"
          style={{
            fontSize: portrait ? 92 : 100,
            fontWeight: 700,
            letterSpacing: "-0.04em",
            lineHeight: 1.02,
            opacity: interpolate(frame, [b.photoIn + 10, b.photoIn + 30], [0, 1], clamp),
            translate: interpolate(frame, [b.photoIn + 10, b.photoIn + 46], ["0px 40px", "0px 0px"], {
              ...clamp,
              easing: ease,
            }),
          }}
        >
          Bring your own pet
        </Interactive.Div>
        <Interactive.Div
          name="Own pet sub"
          style={{
            marginTop: 22,
            fontSize: portrait ? 44 : 48,
            fontWeight: 500,
            lineHeight: 1.2,
            textWrap: "balance",
            color: colors.inkSoft,
            opacity: interpolate(frame, [b.scan, b.scan + 20], [0, 1], clamp),
          }}
        >
          Import a photo of your cat or dog. The background comes off by itself.
        </Interactive.Div>
        <div
          style={{
            marginTop: 44,
            display: "flex",
            flexDirection: "column",
            gap: 20,
            fontSize: 42,
            fontWeight: 600,
          }}
        >
          <div
            style={{
              display: "flex",
              alignItems: "center",
              gap: 18,
              opacity: interpolate(frame, [b.badge + 8, b.badge + 24], [0, 1], clamp),
              translate: interpolate(frame, [b.badge + 8, b.badge + 36], ["30px 0px", "0px 0px"], {
                ...clamp,
                easing: ease,
              }),
            }}
          >
            <Check size={48} color={colors.mint} />
            Knows cats from dogs
          </div>
          <div
            style={{
              display: "flex",
              alignItems: "center",
              gap: 18,
              opacity: interpolate(frame, [b.badge + 22, b.badge + 38], [0, 1], clamp),
              translate: interpolate(frame, [b.badge + 22, b.badge + 50], ["30px 0px", "0px 0px"], {
                ...clamp,
                easing: ease,
              }),
            }}
          >
            <Check size={48} color={colors.mint} />
            Leaves out whoever holds it
          </div>
        </div>
      </div>
    </AbsoluteFill>
  );
};

/** The dog, now on the Mac, petted the same way: a hand over the sensor. */
const DogOnMac: React.FC = () => {
  const frame = useCurrentFrame();
  const { portrait } = useLayout();
  const d = b.dog;
  const cover = handCover(frame, d);
  return (
    <>
      <MacStage
        camera={{
          zoom: interpolate(frame, [0, 60], [closeCamera(portrait).zoom - 0.3, closeCamera(portrait).zoom], { ...clamp, easing: ease }),
          cy: closeCamera(portrait).cy,
        }}
        dim={cover * 0.85}
        pet={<PettedPet clip="dog" pettedAt={d.dark} glowAt={d.glow} />}
        overlay={<CuppedHand cover={cover} stroke={handStroke(frame, d)} />}
      />
      <LightMeter
        level={lightLevel(frame, d)}
        style={{
          position: "absolute",
          ...(portrait ? { right: 40, top: 640, transformOrigin: "top right" } : { right: 70, top: 200, transformOrigin: "top right" }),
          scale: "0.72",
          opacity: interpolate(frame, [d.handIn - 20, d.handIn], [0, 1], clamp),
        }}
      />
      <Caption title="…and it moves in" sub="Pet it the same way" enterAt={20} />
    </>
  );
};

export const OwnPet: React.FC = () => {
  const frame = useCurrentFrame();
  return (
    <AbsoluteFill style={{ background: colors.bg }}>
      <Sequence durationInFrames={b.toMac + 24} premountFor={30}>
        <PhotoToCutout />
      </Sequence>
      <Sequence
        from={b.toMac}
        durationInFrames={SCENES.ownPet - b.toMac}
        premountFor={30}
        style={{
          opacity: interpolate(frame, [b.toMac, b.toMac + 24], [0, 1], clamp),
        }}
      >
        <DogOnMac />
      </Sequence>
      <PhotoCredit />
    </AbsoluteFill>
  );
};

/** Small print in the corner: the lines stack upwards from the bottom. */
export const Credits: React.FC<{ lines: string[] }> = ({ lines }) => (
  <div
    style={{
      position: "absolute",
      right: 32,
      bottom: 24,
      fontFamily,
      fontSize: 18,
      lineHeight: 1.45,
      textAlign: "right",
      color: colors.inkSoft,
      opacity: 0.7,
    }}
  >
    {lines.map((line) => (
      <div key={line}>{line}</div>
    ))}
  </div>
);

export const PHOTO_CREDIT = "Labrador photo: Elf / Djmirko, Wikimedia Commons, CC BY-SA 3.0";

/** The Labrador photo is CC BY-SA 3.0, so it's credited while it's on screen (see CREDITS.md). */
export const PhotoCredit: React.FC = () => <Credits lines={[PHOTO_CREDIT]} />;

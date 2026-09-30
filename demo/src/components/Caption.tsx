import React from "react";
import {
  Easing,
  Interactive,
  interpolate,
  useCurrentFrame,
  useVideoConfig,
} from "remotion";
import { colors, fontFamily } from "../theme";

const ease = Easing.bezier(0.16, 1, 0.3, 1);

/**
 * A big line and a quieter one under it, rising in and fading out before the
 * scene ends. `enterAt` is in scene frames.
 */
export const Caption: React.FC<{
  title: React.ReactNode;
  sub?: React.ReactNode;
  enterAt?: number;
  /** Distance of the block's bottom from the frame's bottom. */
  bottom?: number;
  align?: "center" | "left";
  left?: number;
}> = ({ title, sub, enterAt = 0, bottom = 110, align = "center", left }) => {
  const frame = useCurrentFrame();
  const { durationInFrames } = useVideoConfig();
  const t = frame - enterAt;
  return (
    <div
      style={{
        position: "absolute",
        left: left ?? 0,
        right: align === "center" ? 0 : undefined,
        bottom,
        display: "flex",
        flexDirection: "column",
        alignItems: align === "center" ? "center" : "flex-start",
        textAlign: align,
        fontFamily,
        color: colors.ink,
        opacity: interpolate(frame, [durationInFrames - 22, durationInFrames - 4], [1, 0], {
          extrapolateLeft: "clamp",
          extrapolateRight: "clamp",
        }),
      }}
    >
      <Interactive.Div
        name="Caption title"
        style={{
          fontSize: 96,
          fontWeight: 700,
          letterSpacing: "-0.035em",
          lineHeight: 1.05,
          opacity: interpolate(t, [0, 18], [0, 1], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
          }),
          translate: interpolate(t, [0, 30], ["0px 36px", "0px 0px"], {
            extrapolateLeft: "clamp",
            extrapolateRight: "clamp",
            easing: ease,
          }),
          textShadow: "0 4px 30px rgba(0,0,0,0.55)",
        }}
      >
        {title}
      </Interactive.Div>
      {sub ? (
        <Interactive.Div
          name="Caption sub"
          style={{
            marginTop: 18,
            fontSize: 48,
            fontWeight: 500,
            letterSpacing: "-0.015em",
            color: colors.inkSoft,
            opacity: interpolate(t, [10, 30], [0, 1], {
              extrapolateLeft: "clamp",
              extrapolateRight: "clamp",
            }),
            translate: interpolate(t, [10, 40], ["0px 28px", "0px 0px"], {
              extrapolateLeft: "clamp",
              extrapolateRight: "clamp",
              easing: ease,
            }),
            textShadow: "0 3px 24px rgba(0,0,0,0.6)",
          }}
        >
          {sub}
        </Interactive.Div>
      ) : null}
    </div>
  );
};

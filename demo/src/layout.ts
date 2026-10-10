import { useVideoConfig } from "remotion";

/**
 * Which cut is rendering. The portrait cut stacks what the landscape one
 * puts side by side, and its type is a touch smaller to fit 1080 wide.
 */
export const useLayout = () => {
  const { width, height } = useVideoConfig();
  return { width, height, portrait: height > width };
};

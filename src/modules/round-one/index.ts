export {
  SCENARIO_TYPES,
  type ScenarioType,
  type RoundOneVitals,
  type RoundOneSubmissionState,
  type PlaybookOption,
  type CeoTurnIntel,
  type SpecialistTurnIntel,
  type RoundOneTurnView,
  type RoundOneDecision,
  type RoundOneDeltas,
  type RoundOneDebrief,
  type RoundOneErrorCode,
} from "@/modules/round-one/types";

export const MODULE_BOUNDARY = {
  id: "round-one",
  name: "Round 1 — The Genesis (The Founder's Gauntlet)",
} as const;

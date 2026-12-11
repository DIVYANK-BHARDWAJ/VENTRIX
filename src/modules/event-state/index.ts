export {
  EVENT_PHASES,
  PITCH_STAGES,
  type EventPhase,
  type PitchStage,
  type EventSnapshot,
  type EventStateErrorCode,
  type PhaseChangedBroadcastPayload,
} from "@/modules/event-state/types";

export const MODULE_BOUNDARY = {
  id: "event-state",
  name: "Global Event State Machine",
} as const;

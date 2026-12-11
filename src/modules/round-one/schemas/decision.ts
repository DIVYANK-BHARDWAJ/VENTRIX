import { z } from "zod";
import type { RoundOneDecision, ScenarioType } from "@/modules/round-one/types";

export const playbookDecisionSchema = z.object({
  option_id: z.string().trim().min(1, "Select an option"),
});

export const sliderDecisionSchema = z.object({
  allocations: z.record(z.string(), z.number().finite().min(0)),
});

export const termSheetDecisionSchema = z.object({
  choice: z.enum(["ACCEPT", "REJECT"]),
});

export const auctionDecisionSchema = z.object({
  bid_ec: z.number().finite().min(0),
});

export function validateDecisionForScenario(
  scenarioType: ScenarioType,
  raw: unknown,
  options?: { budget?: number; categories?: readonly string[]; maxBid?: number }
): { ok: true; data: RoundOneDecision } | { ok: false; message: string } {
  if (scenarioType === "PLAYBOOK") {
    const parsed = playbookDecisionSchema.safeParse(raw);
    return parsed.success
      ? { ok: true, data: parsed.data }
      : { ok: false, message: "Select a valid playbook card." };
  }

  if (scenarioType === "TERM_SHEET") {
    const parsed = termSheetDecisionSchema.safeParse(raw);
    return parsed.success
      ? { ok: true, data: parsed.data }
      : { ok: false, message: "Choose ACCEPT or REJECT." };
  }

  if (scenarioType === "SLIDER") {
    const parsed = sliderDecisionSchema.safeParse(raw);
    if (!parsed.success) {
      return { ok: false, message: "All slider allocations must be >= 0." };
    }
    const cats = options?.categories ?? [
      "infra",
      "compliance",
      "growth",
      "reserve",
    ];
    let sum = 0;
    for (const c of cats) {
      const v = parsed.data.allocations[c];
      if (v === undefined || v < 0) {
        return {
          ok: false,
          message: `Missing or invalid allocation for ${c}.`,
        };
      }
      sum += v;
    }
    if (options?.budget !== undefined && sum !== options.budget) {
      return {
        ok: false,
        message: `Total allocation (${sum} EC) must equal ${options.budget} EC.`,
      };
    }
    return { ok: true, data: parsed.data };
  }

  if (scenarioType === "AUCTION") {
    const parsed = auctionDecisionSchema.safeParse(raw);
    if (!parsed.success) {
      return { ok: false, message: "Bid must be a non-negative number." };
    }
    if (options?.maxBid !== undefined && parsed.data.bid_ec > options.maxBid) {
      return {
        ok: false,
        message: `Bid cannot exceed ${options.maxBid} EC.`,
      };
    }
    return { ok: true, data: parsed.data };
  }

  return { ok: false, message: "Unsupported scenario type." };
}

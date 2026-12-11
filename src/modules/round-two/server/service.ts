import "server-only";
import { createServerSupabaseClient } from "@/lib/supabase/server";
import { requireSystemRole } from "@/modules/auth/server/guards";
import { roundTwoStartupInputSchema } from "@/modules/round-two/schemas/startup";
import type {
  RoundTwoJudgeableSet,
  RoundTwoReadinessSummary,
  RoundTwoStartupDraft,
  RoundTwoStartupSubmission,
  RoundTwoSubmissionState,
} from "@/modules/round-two/types";
import {
  mapRoundTwoRpcError,
  parseRoundTwoJudgeableSet,
  parseRoundTwoReadinessSummary,
  parseRoundTwoStartup,
  parseRoundTwoSubmissionState,
  RoundTwoError,
} from "@/modules/round-two/utils/helpers";

export async function getMyRoundTwoStartup(): Promise<RoundTwoSubmissionState> {
  await requireSystemRole("PARTICIPANT");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_my_round_two_startup");

  if (error) {
    const mapped = mapRoundTwoRpcError(error.message);
    throw new RoundTwoError(mapped.code, mapped.message);
  }

  return parseRoundTwoSubmissionState(data);
}

export async function upsertRoundTwoStartup(
  draft: RoundTwoStartupDraft
): Promise<RoundTwoStartupSubmission> {
  await requireSystemRole("PARTICIPANT");

  const parsed = roundTwoStartupInputSchema.safeParse(draft);
  if (!parsed.success) {
    throw new RoundTwoError(
      "ROUND_TWO_ERROR",
      parsed.error.issues[0]?.message ?? "Invalid startup submission input."
    );
  }

  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("upsert_round_two_startup", {
    p_name: parsed.data.name,
    p_tagline: parsed.data.tagline,
    p_description: parsed.data.description,
    p_demo_url: parsed.data.demoUrl,
    p_deck_url: parsed.data.deckUrl,
    p_pre_money_val: parsed.data.preMoneyVal,
    p_max_equity_pct: parsed.data.maxEquityPct,
    p_min_investment_ec: parsed.data.minInvestmentEc,
  });

  if (error) {
    const mapped = mapRoundTwoRpcError(error.message);
    throw new RoundTwoError(mapped.code, mapped.message);
  }

  return parseRoundTwoStartup(data);
}

export async function getRoundTwoReadiness(): Promise<RoundTwoReadinessSummary> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc("get_round_two_readiness");

  if (error) {
    const mapped = mapRoundTwoRpcError(error.message);
    throw new RoundTwoError(mapped.code, mapped.message);
  }

  return parseRoundTwoReadinessSummary(data);
}

export async function setRoundTwoDeadline(endsAtIso: string): Promise<void> {
  await requireSystemRole("ADMIN");
  const supabase = await createServerSupabaseClient();
  const { error } = await supabase.rpc("set_r2_deadline", {
    p_ends_at: endsAtIso,
  });

  if (error) {
    const mapped = mapRoundTwoRpcError(error.message);
    throw new RoundTwoError(mapped.code, mapped.message);
  }
}

export async function getRoundTwoJudgeableStartups(): Promise<RoundTwoJudgeableSet> {
  await requireSystemRole(["JUDGE", "ADMIN"]);
  const supabase = await createServerSupabaseClient();
  const { data, error } = await supabase.rpc(
    "get_round_two_judgeable_startups"
  );

  if (error) {
    const mapped = mapRoundTwoRpcError(error.message);
    throw new RoundTwoError(mapped.code, mapped.message);
  }

  return parseRoundTwoJudgeableSet(data);
}

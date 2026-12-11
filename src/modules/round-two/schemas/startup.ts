import { z } from "zod";

export function isSafeHttpUrl(raw: string): boolean {
  const trimmed = raw.trim();
  if (!trimmed) {
    return false;
  }

  let parsed: URL;
  try {
    parsed = new URL(trimmed);
  } catch {
    return false;
  }

  if (parsed.protocol === "https:") {
    return Boolean(parsed.hostname);
  }

  if (
    parsed.protocol === "http:" &&
    (parsed.hostname === "localhost" || parsed.hostname === "127.0.0.1")
  ) {
    return true;
  }

  return false;
}

const optionalSafeUrlSchema = z
  .string()
  .trim()
  .max(500, "URL must be at most 500 characters.")
  .refine(
    (value) => value === "" || isSafeHttpUrl(value),
    "URL must use https:// (or http://localhost for local testing)."
  );

export const roundTwoStartupInputSchema = z
  .object({
    name: z
      .string()
      .trim()
      .min(2, "Startup name must be at least 2 characters.")
      .max(120, "Startup name must be at most 120 characters."),
    tagline: z
      .string()
      .trim()
      .max(180, "Tagline must be at most 180 characters."),
    description: z
      .string()
      .trim()
      .max(2000, "Description must be at most 2000 characters."),
    demoUrl: optionalSafeUrlSchema,
    deckUrl: optionalSafeUrlSchema,
    preMoneyVal: z.coerce
      .number()
      .finite("Pre-money valuation must be a valid number.")
      .positive("Pre-money valuation must be greater than 0 EC.")
      .max(100000000000, "Pre-money valuation exceeds maximum allowed range."),
    maxEquityPct: z.coerce
      .number()
      .finite("Maximum equity pool must be a valid number.")
      .min(1, "Maximum equity pool must be at least 1%.")
      .max(49, "Maximum equity pool cannot exceed 49%."),
    minInvestmentEc: z.coerce
      .number()
      .finite("Minimum investment must be a valid number.")
      .min(50, "Minimum investment must be at least 50 EC.")
      .max(1000000000, "Minimum investment exceeds maximum allowed range."),
  })
  .superRefine((data, ctx) => {
    const preMoney =
      Math.round((data.preMoneyVal + Number.EPSILON) * 100) / 100;
    const equity = Math.round((data.maxEquityPct + Number.EPSILON) * 100) / 100;
    const postMoney =
      Math.round((preMoney / (1 - equity / 100) + Number.EPSILON) * 100) / 100;
    const targetInvestment =
      Math.round((postMoney - preMoney + Number.EPSILON) * 100) / 100;
    const minInvest =
      Math.round((data.minInvestmentEc + Number.EPSILON) * 100) / 100;

    if (targetInvestment < 50) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["preMoneyVal"],
        message:
          "Target investment (post-money minus pre-money) must be at least 50 EC.",
      });
    } else if (minInvest > targetInvestment) {
      ctx.addIssue({
        code: z.ZodIssueCode.custom,
        path: ["minInvestmentEc"],
        message: `Minimum investment (${minInvest.toFixed(2)} EC) cannot exceed target investment (${targetInvestment.toFixed(2)} EC).`,
      });
    }
  });

export const roundTwoDeadlineSchema = z.object({
  endsAtIso: z.string().datetime({ offset: true }),
});

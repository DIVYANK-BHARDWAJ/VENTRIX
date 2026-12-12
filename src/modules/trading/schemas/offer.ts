import { z } from "zod";

export const investmentOfferInputSchema = z.object({
  targetStartupId: z.string().uuid("Select a valid target startup."),
  amountEc: z.coerce
    .number()
    .finite("Offer amount must be a valid number.")
    .positive("Offer amount must be greater than 0 EC.")
    .max(100000000, "Offer amount exceeds maximum allowed range."),
  requestedEquityPct: z.coerce
    .number()
    .finite("Requested equity must be a valid number.")
    .gt(0, "Requested equity must be greater than 0%.")
    .max(49, "Requested equity cannot exceed 49%."),
  rationaleText: z
    .string()
    .trim()
    .min(15, "Investment rationale must be at least 15 characters.")
    .max(1000, "Investment rationale must be at most 1000 characters."),
  idempotencyKey: z.string().uuid().optional(),
});

export const offerActionSchema = z.object({
  offerId: z.string().uuid("Invalid offer identifier."),
});

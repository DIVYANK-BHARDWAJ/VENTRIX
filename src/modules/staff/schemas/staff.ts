import { z } from "zod";

const passwordSchema = z
  .string()
  .min(8, "Password must be at least 8 characters.")
  .max(128, "Password cannot exceed 128 characters.")
  .refine(
    (val) => /[A-Za-z]/.test(val) && /[0-9]/.test(val),
    "Password must include at least one letter and one number."
  );

const fullNameSchema = z
  .string()
  .trim()
  .min(2, "Full name must be at least 2 characters.")
  .max(100, "Full name cannot exceed 100 characters.");

const emailSchema = z
  .string()
  .trim()
  .toLowerCase()
  .email("Enter a valid email address.")
  .max(254, "Email address is too long.");

export const staffRoleSchema = z.enum(["ADMIN", "JUDGE"]);

export const bootstrapAdminInputSchema = z
  .object({
    fullName: fullNameSchema,
    email: emailSchema,
    password: passwordSchema,
    bootstrapSecret: z.string().min(1, "Bootstrap secret is required."),
  })
  .strict();

export const createStaffInputSchema = z
  .object({
    fullName: fullNameSchema,
    email: emailSchema,
    systemRole: staffRoleSchema,
    temporaryPassword: z
      .union([passwordSchema, z.literal("")])
      .optional()
      .transform((val) => (val && val.length > 0 ? val : undefined)),
  })
  .strict();

export const changeStaffRoleInputSchema = z
  .object({
    userId: z.string().uuid("Invalid staff user ID."),
    newRole: staffRoleSchema,
  })
  .strict();

export const toggleStaffStatusInputSchema = z
  .object({
    userId: z.string().uuid("Invalid staff user ID."),
    isActive: z.boolean(),
  })
  .strict();

export const resetStaffPasswordInputSchema = z
  .object({
    userId: z.string().uuid("Invalid staff user ID."),
    temporaryPassword: z
      .union([passwordSchema, z.literal("")])
      .optional()
      .transform((val) => (val && val.length > 0 ? val : undefined)),
  })
  .strict();

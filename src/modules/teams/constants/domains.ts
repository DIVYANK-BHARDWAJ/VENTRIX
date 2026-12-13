export const STARTUP_DOMAIN_CODES = [
  "SAAS",
  "FINTECH",
  "HEALTHTECH",
  "MARKETPLACE",
  "CONSUMER",
  "EDTECH",
  "CLIMATETECH",
  "DEVELOPER_TOOLS",
] as const;

export type StartupDomainCode = (typeof STARTUP_DOMAIN_CODES)[number];

export const STARTUP_DOMAIN_LABELS = [
  "SaaS",
  "FinTech",
  "HealthTech",
  "Marketplace",
  "Consumer App",
  "EdTech",
  "ClimateTech",
  "Developer Tools",
] as const;

export type StartupDomainLabel = (typeof STARTUP_DOMAIN_LABELS)[number];

export interface StartupDomainProfile {
  readonly code: StartupDomainCode;
  readonly label: StartupDomainLabel;
  readonly description: string;
  readonly primaryPressure: string;
  readonly marketCharacteristics: {
    readonly cacBehavior: string;
    readonly monetization: string;
    readonly salesCycle: string;
    readonly grossMargin: string;
    readonly regulatoryExposure: string;
    readonly infraSensitivity: string;
    readonly trustSensitivity: string;
  };
  readonly signalLabels: readonly string[];
}

export const STARTUP_DOMAINS: readonly StartupDomainProfile[] = [
  {
    code: "SAAS",
    label: "SaaS",
    description: "Recurring B2B/B2C software revenue",
    primaryPressure: "Churn, infra scale, enterprise sales",
    marketCharacteristics: {
      cacBehavior: "Moderate-to-high outbound & PLG blended CAC",
      monetization: "Seat-based & tiered ARR subscriptions",
      salesCycle: "30–60 day mid-market & enterprise cycles",
      grossMargin: "80–85% cloud software margin",
      regulatoryExposure: "SOC2, GDPR, enterprise data isolation",
      infraSensitivity: "Multi-tenant SLA & webhook reliability",
      trustSensitivity: "High renewal & expansion sensitivity",
    },
    signalLabels: [
      "MRR",
      "Net Churn",
      "Expansion Revenue",
      "Sales Pipeline",
      "Seat Utilization",
    ],
  },
  {
    code: "FINTECH",
    label: "FinTech",
    description: "Transaction and financial infrastructure product",
    primaryPressure: "Compliance, trust, fraud, liquidity",
    marketCharacteristics: {
      cacBehavior: "Trust-gated partner & direct acquisition CAC",
      monetization: "Interchange, take-rate & ledger API fees",
      salesCycle: "45–90 day risk & compliance onboarding",
      grossMargin: "70–76% after rail & settlement costs",
      regulatoryExposure: "KYC/AML, PCI-DSS, liquidity reserve rules",
      infraSensitivity: "Zero-tolerance ledger & settlement SLA",
      trustSensitivity: "Extreme sensitivity to fraud or downtime",
    },
    signalLabels: [
      "Transaction Volume",
      "Fraud Rate",
      "Compliance Cost",
      "Take Rate",
      "Trust Incidents",
    ],
  },
  {
    code: "HEALTHTECH",
    label: "HealthTech",
    description: "Clinical & healthcare workflow technology",
    primaryPressure: "Regulation, reliability, adoption cycles",
    marketCharacteristics: {
      cacBehavior: "High relationship-driven enterprise CAC",
      monetization: "Provider seats & clinical workflow contracts",
      salesCycle: "60–120 day hospital procurement cycles",
      grossMargin: "75–80% with clinical support overhead",
      regulatoryExposure: "HIPAA, PHI audit trails, clinical safety",
      infraSensitivity: "Zero-downtime EHR integration reliability",
      trustSensitivity: "Zero tolerance for privacy or patient errors",
    },
    signalLabels: [
      "Provider Adoption",
      "Clinical SLA",
      "Regulatory Exposure",
      "Integration Backlog",
    ],
  },
  {
    code: "MARKETPLACE",
    label: "Marketplace",
    description: "Two-sided supply and demand platform",
    primaryPressure: "Liquidity, CAC, network effects",
    marketCharacteristics: {
      cacBehavior: "Dual-sided supply + demand CAC balancing",
      monetization: "GMV take-rate & promoted placement",
      salesCycle: "Fast self-serve with supply-side onboarding",
      grossMargin: "65–72% net of payment & dispute ops",
      regulatoryExposure: "Escrow, seller verification & dispute rules",
      infraSensitivity: "Search matching & checkout throughput",
      trustSensitivity: "Fill-rate & counterparty quality trust",
    },
    signalLabels: [
      "GMV",
      "Buyer/Seller Ratio",
      "Liquidity",
      "Take Rate",
      "Blended CAC",
    ],
  },
  {
    code: "CONSUMER",
    label: "Consumer App",
    description: "High-volume consumer engagement product",
    primaryPressure: "Retention, virality, monetization",
    marketCharacteristics: {
      cacBehavior: "Low organic CAC, volatile paid social CAC",
      monetization: "Freemium subscriptions & ad-tier ARPU",
      salesCycle: "Instant mobile/web self-serve adoption",
      grossMargin: "74–80% net of media & app store fees",
      regulatoryExposure: "Consumer privacy & app-store policies",
      infraSensitivity: "Viral traffic burst & feed latency",
      trustSensitivity: "Review-score & paywall backlash risk",
    },
    signalLabels: [
      "DAU/MAU",
      "D30 Retention",
      "Viral K-Factor",
      "Ad Load",
      "Paid Conversion",
    ],
  },
  {
    code: "EDTECH",
    label: "EdTech",
    description: "Learning, skill & cohort platform product",
    primaryPressure: "Engagement, seasonality, conversion",
    marketCharacteristics: {
      cacBehavior: "Seasonal cohort & institutional CAC spikes",
      monetization: "Learner subscriptions & campus licenses",
      salesCycle: "Academic term & B2C trial conversion",
      grossMargin: "76–82% net of content & streaming delivery",
      regulatoryExposure: "Student data privacy & accessibility",
      infraSensitivity: "Live cohort & assessment peak concurrency",
      trustSensitivity: "Outcome credibility & completion rates",
    },
    signalLabels: [
      "Learner Activation",
      "Course Completion",
      "Subscriber Conversion",
      "Seasonality Index",
    ],
  },
  {
    code: "CLIMATETECH",
    label: "ClimateTech",
    description: "Capital & impact-focused climate technology",
    primaryPressure: "Capex, regulation, enterprise adoption",
    marketCharacteristics: {
      cacBehavior: "Long-horizon enterprise & public-sector CAC",
      monetization: "Monitoring SaaS + hardware/grid contracts",
      salesCycle: "60–120 day pilot-to-deployment cycles",
      grossMargin: "66–74% with field & telemetry ops",
      regulatoryExposure: "Carbon reporting & grid compliance",
      infraSensitivity: "Edge telemetry & sensor ingestion uptime",
      trustSensitivity: "Auditable impact & SLA reliability",
    },
    signalLabels: [
      "Enterprise Contracts",
      "Infra & Field Cost",
      "Regulatory Incentives",
      "Deployment Cycle",
    ],
  },
  {
    code: "DEVELOPER_TOOLS",
    label: "Developer Tools",
    description: "Technical product for engineering teams",
    primaryPressure: "Infra cost, developer adoption, enterprise conversion",
    marketCharacteristics: {
      cacBehavior: "Bottom-up open/PLG adoption, low initial CAC",
      monetization: "Usage-metered API/build + enterprise tier",
      salesCycle: "Instant dev trial, 30-day security review",
      grossMargin: "80–86% sensitive to compute bursts",
      regulatoryExposure: "Supply-chain security & SOC2 audit",
      infraSensitivity: "Zero-tolerance CI/CD & API p99 latency",
      trustSensitivity: "Extreme sensitivity to breaking changes",
    },
    signalLabels: [
      "API Calls",
      "Build Minutes",
      "Developer Activation",
      "Enterprise Conversion",
      "Infra Cost",
    ],
  },
] as const;

const DOMAIN_LOOKUP = new Map<string, StartupDomainProfile>();
for (const profile of STARTUP_DOMAINS) {
  DOMAIN_LOOKUP.set(profile.code.toUpperCase(), profile);
  DOMAIN_LOOKUP.set(profile.label.toUpperCase(), profile);
}

export function resolveStartupDomain(
  input: string | null | undefined
): StartupDomainProfile | null {
  if (!input) return null;
  const trimmed = input.trim().toUpperCase();
  return DOMAIN_LOOKUP.get(trimmed) ?? null;
}

export function getStartupDomainLabel(
  input: string | null | undefined
): string {
  const profile = resolveStartupDomain(input);
  return profile ? profile.label : (input ?? "Unassigned");
}

export function isValidStartupDomain(
  input: string | null | undefined
): boolean {
  return resolveStartupDomain(input) !== null;
}

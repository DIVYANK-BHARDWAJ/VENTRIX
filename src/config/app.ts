export interface AppConfig {
  readonly name: "VENTRIX";
  readonly eventName: "Equity Wars";
  readonly eventTitle: "Equity Wars Exchange";
  readonly tagline: "Build. Survive. Invest. Dominate.";
  readonly description: string;
  readonly version: string;
}

export const appConfig: AppConfig = {
  name: "VENTRIX",
  eventName: "Equity Wars",
  eventTitle: "Equity Wars Exchange",
  tagline: "Build. Survive. Invest. Dominate.",
  description:
    "Real-Time Multiplayer Startup Competition and Virtual Investment Platform powering the Equity Wars competition.",
  version: "1.0.0",
} as const;

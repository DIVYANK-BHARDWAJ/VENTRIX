import { VentrixLoadingState } from "@/components/ventrix";
import { VentrixShell } from "@/components/ventrix/shell";

export default function TeamLoading() {
  return (
    <VentrixShell phaseLabel="SYNCING..." identityLabel="TEAM TERMINAL">
      <VentrixLoadingState rows={4} />
    </VentrixShell>
  );
}

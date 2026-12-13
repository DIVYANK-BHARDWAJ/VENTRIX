import { VentrixLoadingState } from "@/components/ventrix";
import { VentrixShell } from "@/components/ventrix/shell";

export default function LeaderboardLoading() {
  return (
    <VentrixShell phaseLabel="LOADING STANDINGS..." identityLabel="EQUITY WARS">
      <VentrixLoadingState rows={5} />
    </VentrixShell>
  );
}

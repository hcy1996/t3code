import { useGT } from "gt-react";
import { SlidersHorizontalIcon } from "lucide-react";

import { persistClientSettingsPatch, useClientSettings } from "~/hooks/useSettings";
import { SidebarHeaderIconButton } from "./SidebarThreadHeader";

export function SidebarLayoutToggle() {
  const gt = useGT();
  const grouped = useClientSettings((settings) => settings.boringSidebarEnabled);

  return (
    <SidebarHeaderIconButton
      label={gt("Sidebar layout")}
      tooltip={gt("Boring sidebar (group by project)")}
      isActive={grouped}
      aria-pressed={grouped}
      onClick={() => {
        void persistClientSettingsPatch({ boringSidebarEnabled: !grouped });
      }}
    >
      <SlidersHorizontalIcon />
    </SidebarHeaderIconButton>
  );
}

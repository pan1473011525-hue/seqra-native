import { AppProvider } from "./v2/store";
import { Shell } from "./v2/Shell";

export function App() {
  return (
    <AppProvider>
      <Shell />
    </AppProvider>
  );
}

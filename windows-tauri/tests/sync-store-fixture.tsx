// Test-only entry served by Vite. This file is not imported by the production app.
import React, { useEffect } from 'react';
import { createRoot } from 'react-dom/client';
import { AppProvider, useApp } from '../src/v2/store';
import { SecureSyncSection } from '../src/v2/SecureSyncSection';
import '../src/v2/v2.css';
import '../src/v2/desktop.css';
function Probe() {
  const app = useApp();
  useEffect(() => { (window as any).__app = app; });
  return <div className="v2-page"><div className="v2-page-inner"><SecureSyncSection /></div></div>;
}
createRoot(document.getElementById('root')!).render(<AppProvider><Probe /></AppProvider>);

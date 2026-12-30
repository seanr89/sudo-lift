# sudo-lift
A local-first, single-device Flutter + SQLite (Drift) architecture designed for instant startup at the gym with zero network latency, no backend hosting costs, and minimal moving parts.

## Running on Web (Drift WASM + OPFS)

To enable fast **OPFS** storage via `sqlite3.wasm` and `drift_worker.js` (otherwise Drift falls back to IndexedDB), run Chrome with COOP/COEP headers:

```bash
flutter run -d chrome \
  --web-header=Cross-Origin-Opener-Policy=same-origin \
  --web-header=Cross-Origin-Embedder-Policy=require-corp
```

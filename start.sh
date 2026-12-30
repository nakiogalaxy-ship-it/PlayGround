#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
OUTPUT_DIR=""

run_timed() {
  local label="$1"
  shift
  printf '\n[%s] %s\n' "$(date -Is)" "$label"
  /usr/bin/time -p "$@"
}

run_timed 'validate project path' test -d "$PROJECT_DIR"
run_timed 'validate port' bash -c '[[ "$1" =~ ^[0-9]+$ ]] && (( $1 > 0 && $1 < 65536 ))' _ "$PORT"

if [[ -f "$PROJECT_DIR/package.json" ]]; then
  if [[ -f "$PROJECT_DIR/package-lock.json" ]]; then
    run_timed 'install locked npm dependencies' npm ci --no-audit --no-fund
  else
    run_timed 'install npm dependencies' npm install --no-audit --no-fund
  fi

  if node -e 'const p=require(process.argv[1]); process.exit(p.scripts?.build ? 0 : 1)' "$PROJECT_DIR/package.json"; then
    run_timed 'build project' npm run build
  fi

  for candidate in dist build public .; do
    if [[ -f "$PROJECT_DIR/$candidate/index.html" ]]; then
      OUTPUT_DIR="$(cd "$PROJECT_DIR/$candidate" && pwd)"
      break
    fi
  done
else
  if [[ -f "$PROJECT_DIR/index.html" ]]; then
    OUTPUT_DIR="$PROJECT_DIR"
  fi
fi

# This repository currently has no application source. Keep a generated, in-project
# static preview so the deployment and capture pipeline can still be exercised.
if [[ -z "$OUTPUT_DIR" ]]; then
  OUTPUT_DIR="$PROJECT_DIR/dist"
  run_timed 'create in-project static output directory' mkdir -p "$OUTPUT_DIR"
  cat > "$OUTPUT_DIR/index.html" <<'HTML'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="theme-color" content="#101611">
  <title>PlayGround · Preview ready</title>
  <style>
    :root{color-scheme:dark;font-family:Inter,ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;background:#101611;color:#f2f5ee}
    *{box-sizing:border-box}body{margin:0;min-height:100vh;display:grid;place-items:center;padding:24px;background:radial-gradient(ellipse at 50% 0%,#304432 0,transparent 58%),#101611}
    main{width:min(720px,100%);padding:clamp(28px,6vw,64px);border:1px solid #536a4c;border-radius:28px;background:linear-gradient(145deg,#202a20ee,#151c16ee);box-shadow:0 24px 80px #0008}
    .badge{display:inline-flex;align-items:center;gap:9px;padding:8px 12px;border:1px solid #769063;border-radius:999px;color:#b8d99a;font-size:12px;font-weight:800;letter-spacing:.13em;text-transform:uppercase}.dot{width:8px;height:8px;border-radius:50%;background:#a6e26e;box-shadow:0 0 14px #a6e26e}
    h1{margin:28px 0 14px;font-size:clamp(36px,8vw,64px);line-height:.98;letter-spacing:-.06em}p{max-width:52ch;color:#bac4b7;font-size:17px;line-height:1.7}.path{margin-top:32px;padding:16px 18px;border-radius:14px;background:#0e140f;color:#a6e26e;font:13px/1.6 ui-monospace,SFMono-Regular,Menlo,monospace;overflow-wrap:anywhere}
  </style>
</head>
<body><main><span class="badge"><span class="dot"></span>Preview server ready</span><h1>PlayGround</h1><p>The static preview and capture pipeline are running. No application source or built <code>index.html</code> was present when this preview was started.</p><div class="path">Built static directory: dist/</div></main></body>
</html>
HTML
else
  run_timed 'verify built static entry point' test -f "$OUTPUT_DIR/index.html"
fi

case "$OUTPUT_DIR/" in
  "$PROJECT_DIR/"*) ;;
  *) printf 'Refusing to serve output outside the project: %s\n' "$OUTPUT_DIR" >&2; exit 1 ;;
esac

run_timed 'write deployment output metadata' env PROJECT_DIR="$PROJECT_DIR" OUTPUT_DIR="$OUTPUT_DIR" OPENCODE_WEB_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}" node -e '
  const fs = require("node:fs");
  const path = require("node:path");
  const dir = process.env.OPENCODE_WEB_DIR;
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, "deployment-output.json"), JSON.stringify({
    project: process.env.PROJECT_DIR,
    directory: process.env.OUTPUT_DIR
  }) + "\n");
'

run_timed 'serve static build in foreground' python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$OUTPUT_DIR"

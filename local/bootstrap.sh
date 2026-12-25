#!/usr/bin/env bash
set -euo pipefail

# Reloop local one-command setup.
# Usage: bun setup [--start] [--force] [--skip-docker]

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

COMPOSE_FILE="local/docker-compose.yml"

START=0
FORCE=0
SKIP_DOCKER=0

for arg in "$@"; do
  case "$arg" in
    --start) START=1 ;;
    --force) FORCE=1 ;;
    --skip-docker) SKIP_DOCKER=1 ;;
    # Accepted for old scripts; there is no hosts entry or TLS cert any more.
    --skip-hosts | --skip-tls) ;;
    -h|--help)
      cat <<'EOF'
Reloop local setup

Usage:
  bun setup [options]

Options:
  --start         Start the full stack with bun dev after setup
  --force         Re-run bun install even if node_modules exists
  --skip-docker   Skip docker compose up and db:push
  -h, --help      Show this help
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg (try --help)"
      exit 1
      ;;
  esac
done

step=0
total=6

next() {
  step=$((step + 1))
  echo ""
  echo "=================================================="
  echo "Next ($step/$total): $1"
  echo "=================================================="
}

info() { echo "  → $1"; }
ok() { echo "  ✓ $1"; }
warn() { echo "  ! $1"; }
fail() { echo "  ✗ $1" >&2; exit 1; }

echo ""
echo "Reloop local setup"
echo "This will prepare http://localhost:3000 for end-to-end development."
echo ""

# ---------------------------------------------------------------------------
# 1. Prerequisites
# ---------------------------------------------------------------------------
next "Check prerequisites (Bun + Docker)"

if ! command -v bun >/dev/null 2>&1; then
  fail "Bun is not installed. Install from https://bun.sh/get (v1.3.0+), then re-run bun setup."
fi

BUN_VERSION="$(bun --version)"
info "Found Bun v${BUN_VERSION}"

MAJOR="$(echo "$BUN_VERSION" | cut -d. -f1)"
MINOR="$(echo "$BUN_VERSION" | cut -d. -f2)"
if [ "$MAJOR" -lt 1 ] || { [ "$MAJOR" -eq 1 ] && [ "$MINOR" -lt 3 ]; }; then
  fail "Bun v1.3.0+ required (found v${BUN_VERSION}). Upgrade: https://bun.sh/get"
fi
ok "Bun version OK"

if ! command -v docker >/dev/null 2>&1; then
  fail "Docker is not installed. Install Docker Desktop from https://www.docker.com/products/docker-desktop/ then re-run bun setup."
fi
ok "Docker CLI found"

if [ "$SKIP_DOCKER" -eq 0 ]; then
  if ! docker info >/dev/null 2>&1; then
    warn "Docker daemon is not running. Waiting up to 60s for Docker Desktop…"
    waited=0
    while [ "$waited" -lt 60 ]; do
      if docker info >/dev/null 2>&1; then
        break
      fi
      sleep 2
      waited=$((waited + 2))
    done
    if ! docker info >/dev/null 2>&1; then
      fail "Docker daemon is still not running. Open Docker Desktop, wait until it is ready, then re-run bun setup."
    fi
  fi
  ok "Docker daemon is running"
fi

# ---------------------------------------------------------------------------
# 2. Dependencies
# ---------------------------------------------------------------------------
next "Install workspace dependencies"

if [ "$FORCE" -eq 1 ] || [ ! -d "$ROOT/node_modules" ]; then
  info "Running bun install…"
  bun install
  ok "Dependencies installed"
else
  ok "node_modules present (use --force to reinstall)"
fi

# ---------------------------------------------------------------------------
# 3. Environment files
# ---------------------------------------------------------------------------
next "Populate .env files from .env.dev templates"

bash "$ROOT/local/setup.sh"
ok "Environment files ready"

# ---------------------------------------------------------------------------
# 4. Docker
# ---------------------------------------------------------------------------
next "Start Docker infrastructure"

if [ "$SKIP_DOCKER" -eq 1 ]; then
  info "Skipped (--skip-docker)"
else
  info "Starting Docker services (Postgres, Redis, Mailpit, SMTP, inbound, …)…"
  if ! bun docker:up; then
    fail "Docker services failed to start.
    Free conflicting ports (25, 465, 587, 5432, 6379, 9010, 4222) and re-run.
    See: https://reloop.sh/docs/setup/port"
  fi
  ok "Containers started"
fi

# ---------------------------------------------------------------------------
# 5. Wait for Postgres
# ---------------------------------------------------------------------------
next "Wait for Postgres to become healthy"

if [ "$SKIP_DOCKER" -eq 1 ]; then
  info "Skipped (--skip-docker)"
else
  info "Polling reloop-postgres (up to 120s)…"
  waited=0
  until docker compose -f "$COMPOSE_FILE" exec -T reloop-postgres pg_isready -U reloop -d reloop >/dev/null 2>&1; do
    if [ "$waited" -ge 120 ]; then
      fail "Postgres did not become healthy in time. Check: docker compose -f $COMPOSE_FILE ps"
    fi
    sleep 2
    waited=$((waited + 2))
  done
  ok "Postgres is ready"
fi

# ---------------------------------------------------------------------------
# 6. Database schema
# ---------------------------------------------------------------------------
next "Apply database schema (bun db:push)"

if [ "$SKIP_DOCKER" -eq 1 ]; then
  info "Skipped (--skip-docker). Run bun db:push yourself when Postgres is up."
else
  bun db:push
  ok "Schema applied"
fi

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
echo ""
echo "=================================================="
echo "Setup complete"
echo "=================================================="
echo ""
echo "  App:        http://localhost:3000"
echo "  Dashboard:  http://localhost:3000/dashboard"
echo "  Docs:       http://localhost:3000/docs"
echo "  Console:    http://localhost:3000/console"
echo "  API:        http://localhost:3000/api/<service>  (or each service's own port)"
echo "  Mailpit:    http://localhost:8025"
echo "  MinIO:      http://localhost:9001  (reloop / reloop123)"
echo ""
echo "  Local OTP for signup/login: 888888"
echo "  The web dev server on :3000 routes /dashboard, /docs, /console and /api/*"
echo "  to the other services, so keep it running (bun dev starts everything)."
echo ""

if [ "$START" -eq 1 ]; then
  echo "Starting bun dev…"
  echo ""
  exec bun dev
fi

echo "Next: start the stack with:"
echo "  bun dev"
echo ""
echo "Or re-run setup and start in one step:"
echo "  bun setup --start"
echo ""

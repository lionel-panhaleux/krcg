# Use bash with strict modes for better error handling
set shell := ["bash", "-eu", "-o", "pipefail", "-c"]

# Configuration variables
VTESCSV_GITHUB := "https://raw.githubusercontent.com/GiottoVerducci/vtescsv/main"
VDB_GITHUB := "https://raw.githubusercontent.com/smeea/vdb/master/misc/cards-update"
# Set SOURCE=vdb to sync and release before vtescsv catches up with a new set
SOURCE := "vtescsv"
CARDS_GITHUB := if SOURCE == "vdb" { VDB_GITHUB } else if SOURCE == "vtescsv" { VTESCSV_GITHUB } else { error("SOURCE must be vtescsv or vdb") }
RULINGS_GITHUB := "https://raw.githubusercontent.com/vtes-biased/vtes-rulings/main/rulings"

# Default recipe - show available commands
default:
    @just --list

# Run all quality checks and tests
all: quality test

# Run linters and format checks
quality:
    @echo "🔍 Running quality checks..."
    uv run ruff check
    uv run ruff format --check
    uv run ty check krcg
    @echo "✅ Quality checks passed!"

# Run tests (includes quality checks)
test: quality
    @echo "🧪 Running tests..."
    uv run pytest -vvs
    @echo "✅ Tests passed!"

# Sync CSV files from vtescsv repository
sync-cards:
    @echo "📥 Syncing CSV files from {{ SOURCE }}..."
    @mkdir -p krcg/cards
    @curl -f -s -o krcg/cards/vtescrypt.csv "{{ CARDS_GITHUB }}/vtescrypt.csv"
    @curl -f -s -o krcg/cards/vteslib.csv "{{ CARDS_GITHUB }}/vteslib.csv"
    @curl -f -s -o krcg/cards/vtessets.csv "{{ VTESCSV_GITHUB }}/vtessets.csv"
    @echo "📥 Syncing rulings YAML files from vtes-biased/vtes-rulings..."
    @curl -f -s -o krcg/cards/groups.yaml "{{ RULINGS_GITHUB }}/groups.yaml"
    @curl -f -s -o krcg/cards/references.yaml "{{ RULINGS_GITHUB }}/references.yaml"
    @curl -f -s -o krcg/cards/rulings.yaml "{{ RULINGS_GITHUB }}/rulings.yaml"
    @echo "📥 Fetching translations from vtescsv..."
    @mkdir -p krcg/cards/vtescsv-fr krcg/cards/vtescsv-es
    @curl -f -s -o krcg/cards/vtescsv-fr/vtescrypt.fr-FR.csv "{{ VTESCSV_GITHUB }}/French/vtescrypt.fr-FR.csv"
    @curl -f -s -o krcg/cards/vtescsv-fr/vteslib.fr-FR.csv "{{ VTESCSV_GITHUB }}/French/vteslib.fr-FR.csv"
    @curl -f -s -o krcg/cards/vtescsv-fr/vtessets.fr-FR.csv "{{ VTESCSV_GITHUB }}/French/vtessets.fr-FR.csv"
    @curl -f -s -o krcg/cards/vtescsv-es/vtescrypt.es-ES.csv "{{ VTESCSV_GITHUB }}/Spanish/vtescrypt.es-ES.csv"
    @curl -f -s -o krcg/cards/vtescsv-es/vteslib.es-ES.csv "{{ VTESCSV_GITHUB }}/Spanish/vteslib.es-ES.csv"
    @curl -f -s -o krcg/cards/vtescsv-es/vtessets.es-ES.csv "{{ VTESCSV_GITHUB }}/Spanish/vtessets.es-ES.csv"
    @echo "📥 Fixing CSV files..."
    @uv run python krcg/scripts/fix_csv.py
    @echo "📥 Syncing TWDA..."
    @uv run python krcg/scripts/fetch_twda.py --output krcg/cards/twda.json.xz
    @echo "✅ CSV files synced successfully!"

# Upgrade all dependencies (including dev dependencies)
update: sync-cards
    @echo "📦 Updating dependencies..."
    uv sync --upgrade --dev
    @echo "✅ Dependencies updated!"

# Clean build artifacts
clean-build:
    @echo "🧹 Cleaning build artifacts..."
    rm -rf build dist
    @echo "✅ Cleaned!"

# Clean build and cache artifacts
clean: clean-build
    @echo "🧹 Cleaning cache..."
    rm -rf .pytest_cache .ruff_cache
    @echo "✅ Cleaned!"

# Ensure we're on main branch and working tree is clean
check:
    @echo "🔍 Checking release prerequisites..."
    @if [[ "$(git branch --show-current)" != "main" ]]; then echo "❌ Not on main branch"; exit 1; fi
    @if [[ -n "$(git status --porcelain)" ]]; then echo "❌ Working directory is dirty"; exit 1; fi
    @echo "✅ Release checks passed!"

# Build the package
build:
    @echo "🔨 Building package..."
    uv build
    @echo "✅ Package built!"

# Bump the version (level: minor | major)
bump level="minor": check
    #!/usr/bin/env bash
    set -euo pipefail
    uv version --bump "{{ level }}"
    VERSION="$(uv version --short --color never)"
    echo "📝 Committing version ${VERSION}..."
    git add pyproject.toml
    git commit -m "Release ${VERSION}" && git tag "v${VERSION}"
    echo "📤 Pushing to remote..."
    git push origin main --tags

# Publish package to PyPI
publish:
    @echo "📦 Publishing to PyPI..."
    @UV_PUBLISH_TOKEN="$(tr -d '\n' < ~/.pypi_token)" uv publish
    @echo "✅ Release completed!"

release: sync-cards clean-build check test
    @just bump minor
    @just build
    @just publish

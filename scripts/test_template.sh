#!/usr/bin/env bash
# Render the template and verify the generated project works.
#
#   scripts/test_template.sh             # defaults (base components only)
#   scripts/test_template.sh all         # every optional component enabled
#   scripts/test_template.sh update      # render the previous tag, then `copier update` to HEAD
#
# Env vars: OUT_DIR (where to render), PYTHON (3.13 | 3.14, default 3.14),
#           COPIER_SPEC (Copier to run, e.g. copier==9.19.1; default: latest)
# Used locally and by .github/workflows/template-ci.yml (same commands).
set -euo pipefail

PROFILE="${1:-base}"
PYTHON="${PYTHON:-3.14}"
TEMPLATE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$(mktemp -d)}/demo-${PROFILE}-py${PYTHON/./}"

if [[ -e "$OUT_DIR" ]]; then
  echo ">> ${OUT_DIR} already exists; remove it or set another OUT_DIR"; exit 1
fi

COPIER=(uvx --from "${COPIER_SPEC:-copier}" copier)
COMMON=(--trust --defaults --data python_version="$PYTHON")
# Longer than one line on purpose: regression test for the package docstring.
LONG_DESCRIPTION="User-level multi-touch attribution and journey optimization on GA4 data, plus A/B testing of bidding strategies"
OPTIONAL=()
if [[ "$PROFILE" == "all" ]]; then
  OPTIONAL=(--data use_dvc=true --data use_dbt=true --data use_prefect=true
            --data use_compose=true --data use_monitoring=true)
fi

commit_all() {
  git add -A
  git -c user.email=ci@example.com -c user.name=ci commit -qm "$1" --no-verify --allow-empty
}

if [[ "$PROFILE" == "update" ]]; then
  PREVIOUS_TAG="$(git -C "$TEMPLATE_DIR" describe --tags --abbrev=0 HEAD^ 2>/dev/null || true)"
  if [[ -z "$PREVIOUS_TAG" ]]; then
    echo ">> No previous tag found: nothing to update from. Skipping."
    exit 0
  fi
  echo ">> Rendering ${PREVIOUS_TAG}, then updating to HEAD"
  "${COPIER[@]}" copy "${COMMON[@]}" --vcs-ref="$PREVIOUS_TAG" \
    --data project_name="Demo update" "$TEMPLATE_DIR" "$OUT_DIR"
  cd "$OUT_DIR" && git init -q -b main && commit_all "scaffold ${PREVIOUS_TAG}"
  "${COPIER[@]}" update "${COMMON[@]}" --vcs-ref=HEAD --conflict=inline
  if grep -rIl --exclude-dir=.git '^<<<<<<< ' . ; then
    echo ">> Update produced conflicts"; exit 1
  fi
  git add -A
else
  echo ">> Rendering template (${PROFILE}, Python ${PYTHON}) into ${OUT_DIR}"
  "${COPIER[@]}" copy "${COMMON[@]}" --vcs-ref=HEAD \
    --data project_name="Demo ${PROFILE}" "${OPTIONAL[@]}" \
    --data description="${LONG_DESCRIPTION}" \
    "$TEMPLATE_DIR" "$OUT_DIR"
  cd "$OUT_DIR"
  # run_setup (default: true) makes Copier's tasks do git init, uv sync,
  # pre-commit install and the first commit: verify they did.
  git log --oneline -1 | grep -q "scaffold from mlops-project-template" \
    || { echo ">> Copier setup tasks did not create the first commit"; exit 1; }
  test -f uv.lock || { echo ">> uv.lock missing after setup tasks"; exit 1; }
  test -f .git/hooks/pre-commit || { echo ">> pre-commit hook not installed"; exit 1; }
fi

if [[ "$PROFILE" == "base" ]]; then
  echo ">> Answers that would break pyproject.toml are rejected"
  if "${COPIER[@]}" copy --trust --defaults --vcs-ref=HEAD --data run_setup=false \
      --data project_name="Bad input" --data description='Has "quotes"' \
      "$TEMPLATE_DIR" "$(mktemp -d)/bad" > /dev/null 2>&1; then
    echo ">> A description with double quotes was accepted"; exit 1
  fi
fi

echo ">> Installing"
uv sync

echo ">> Workflow security (zizmor)"
uvx zizmor@1.33.1 --offline .github/workflows

echo ">> Pre-commit hooks (format, lint, lockfile, notebooks...)"
uv run pre-commit run --all-files

echo ">> Lint + tests"
uv run poe check

echo ">> Dependency vulnerabilities"
uv run poe audit

echo ">> End-to-end pipeline"
uv run poe pipeline

if [[ "$PROFILE" == "all" ]]; then
  echo ">> Optional components"
  uv run poe dbt-build
  uv run poe drift
  uv run poe flow
  commit_all init
  uv run dvc repro
fi

echo ">> OK: ${OUT_DIR}"

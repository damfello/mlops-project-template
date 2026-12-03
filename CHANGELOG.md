# Changelog

What changes for projects created or updated with this template. Format:
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow
[Semantic Versioning](https://semver.org).

## [0.5.0] - 2026-12-03

### Added
- `promote` stage: a trained model is served only if it passes the quality gate
  and beats the current champion on the same test split. Promoted models become
  versions in the MLflow Model Registry, and the served one has the alias
  `champion`.
- `uv run poe export-champion`: re-exports the champion after you move the alias
  by hand (rollback).
- `uv run poe docker-smoke`: starts the image and checks that it loads the model
  and answers `/predict`. CI runs it too.
- CI also runs weekly and can be started by hand.
- Dependabot also updates the pre-commit hooks.

### Changed
- `train` writes `models/candidate.joblib`. `models/model.joblib` is always the
  exported champion, and `/health` and `/predict` report its registry version
  (`name/N`).
- The Docker image ships the champion: run `uv run poe pipeline` before
  `docker-build`. `docker-run` and compose no longer mount `./models`.
- Projects require uv 0.13.12 or newer; CI uses the newest uv.

### Fixed
- `random_forest` failed when the model was saved to MLflow.

## [0.4.0] - 2026-12-03

### Changed
- New projects default to Python 3.14. Choose 3.13 when a dependency has no 3.14
  wheels yet (e.g. TensorFlow, used by Meridian).
- Requires Copier 9.19.1 or newer, the oldest version tested in CI.
- `uv run poe lint` also type-checks `src` with mypy (strict).
- uv is pinned to 0.13.12 in CI, the Docker image and pre-commit.

### Added
- `uv run poe audit`: checks every locked dependency for known vulnerabilities.
  Also runs in CI.
- The template's own CI runs weekly, so upstream breakage shows up before you
  create a project.

### Removed
- Python 3.12. `copier update --defaults` moves a 3.12 project to 3.14; answer
  3.13 instead if a dependency needs it.

### Fixed
- Quotes or backslashes in the name, description or author are rejected when
  asked, instead of producing an invalid `pyproject.toml`.
- The API returns 422, not 500, for NaN, infinite or overflowing inputs.
- Copier before 9.6 skipped the setup tasks but still reported success; it is
  now refused.

### Security
- Generated CI: read-only token, actions pinned to a commit SHA, no stored git
  credentials, job timeouts.

## [0.3.1] - 2026-11-12

### Fixed
- A long description no longer breaks `ruff check` in the package docstring.
- Setup stops at the start with a clear message when git has no `user.name` or
  `user.email`, instead of failing at the first commit.

### Added
- New project guide: one-command `copier copy` and troubleshooting.

## [0.3.0] - 2026-11-11

### Added
- Optional setup after `copier copy` (default: yes): `git init`, `uv sync`,
  `pre-commit install` and a first commit.
- `docs/new_project_guide.md`: from prerequisites to publishing on GitHub
  (Ubuntu/WSL).

### Fixed
- The large-file pre-commit hook no longer blocks `uv.lock`.

## [0.2.0] - 2026-11-11

### Added
- Tests for the optional components (Prefect flow, drift report) and the CLI.
- Tests fail below 85 % coverage.
- Dependabot: monthly updates for dependencies, GitHub Actions and Docker images.
- Template CI renders every profile and Python version and tests `copier update`
  from the previous release.

### Changed
- MLflow models are logged with an explicit signature (float features in, class
  probabilities out).

## [0.1.0] - 2026-11-11

### Added
- Copier template whose pipeline runs end to end on day one: synthetic data,
  pandera contracts, shared features, MLflow training, quality gate, FastAPI.
- Tests: unit, data contracts, behavioural (MFT / INV / DIR), integration and
  training-serving parity.
- uv dependency groups, serving-only Docker image, Poe tasks, ruff, pre-commit
  and GitHub Actions CI.
- Docs: MLOps blueprint, ADRs, `CLAUDE.md`.
- Optional components: DVC, dbt + DuckDB, Prefect, docker compose with an MLflow
  server, Evidently.

[0.5.0]: https://github.com/damfello/mlops-project-template/compare/v0.4.0...v0.5.0
[0.4.0]: https://github.com/damfello/mlops-project-template/compare/v0.3.1...v0.4.0
[0.3.1]: https://github.com/damfello/mlops-project-template/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/damfello/mlops-project-template/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/damfello/mlops-project-template/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/damfello/mlops-project-template/tree/v0.1.0

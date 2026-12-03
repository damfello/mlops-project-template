"""Promotion: decide which model is served (champion / challenger).

The candidate from ``train`` replaces the champion only if it passes the
quality gate AND beats the champion on the current test split. Both models
are scored on the same data, so the comparison stays fair when the data
changes. A promoted candidate becomes a new version in the MLflow Model
Registry and the champion alias moves to it.

The served file (``APP_MODEL_PATH``) is always exported from the registry's
champion, so the API and the Docker image never serve an unpromoted model.
To roll back, move the alias to an earlier version (MLflow UI) and run
``uv run poe export-champion``.
"""

from __future__ import annotations

import json
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

import joblib
import pandas as pd
from loguru import logger
from sklearn.metrics import roc_auc_score

from ..config import ProjectConfig, get_settings, load_config
from ..data.ingest import TARGET_COLUMN
from ..training.train import metadata_path


def should_promote(candidate: float, champion: float | None, minimum: float) -> bool:
    """Pass the quality gate and strictly beat the current champion, if any."""
    return candidate >= minimum and (champion is None or candidate > champion)


def champion_version(config: ProjectConfig, tracking_uri: str) -> int | None:
    """Registry version that carries the champion alias, if any."""
    from mlflow import MlflowClient

    name = config.registry.model_name
    found = MlflowClient(tracking_uri).search_registered_models(
        filter_string=f"name = '{name}'"
    )
    return found[0].aliases.get(config.registry.champion_alias) if found else None


def export_champion(config: ProjectConfig, model_path: Path, tracking_uri: str) -> bool:
    """Write the registry's champion to ``model_path``; False if there is none."""
    import mlflow  # imported here: serving never needs MLflow installed
    import mlflow.sklearn
    from mlflow import MlflowClient

    version = champion_version(config, tracking_uri)
    if version is None:
        logger.warning("No champion in the registry; {} not written", model_path)
        return False
    mlflow.set_tracking_uri(tracking_uri)
    name = config.registry.model_name
    model_path.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(mlflow.sklearn.load_model(f"models:/{name}/{version}"), model_path)
    exported = {
        "model_version": f"{name}/{version}",
        "mlflow_run_id": MlflowClient().get_model_version(name, str(version)).run_id,
        "exported_at": datetime.now(UTC).isoformat(timespec="seconds"),
    }
    metadata_path(model_path).write_text(json.dumps(exported, indent=2))
    logger.info("Champion {}/{} exported -> {}", name, version, model_path)
    return True


def run_promotion(config: ProjectConfig, model_path: Path, tracking_uri: str) -> bool:
    """Promote the candidate if it wins, then export the champion to ``model_path``.

    Returns whether the candidate was promoted.
    """
    import mlflow
    import mlflow.sklearn
    from mlflow import MlflowClient

    mlflow.set_tracking_uri(tracking_uri)
    name, alias = config.registry.model_name, config.registry.champion_alias

    test = pd.read_csv(config.data.test_path)
    X, y = test.drop(columns=[TARGET_COLUMN]), test[TARGET_COLUMN]

    def score(model: Any) -> float:
        return float(roc_auc_score(y, model.predict_proba(X)[:, 1]))

    candidate_score = score(joblib.load(config.model.candidate_path))
    version = champion_version(config, tracking_uri)
    champion_score = (
        score(mlflow.sklearn.load_model(f"models:/{name}/{version}"))
        if version is not None
        else None
    )

    promoted = should_promote(
        candidate_score, champion_score, config.evaluation.min_roc_auc
    )
    if promoted:
        meta = json.loads(metadata_path(config.model.candidate_path).read_text())
        version = int(mlflow.register_model(meta["model_uri"], name).version)
        MlflowClient().set_registered_model_alias(name, alias, str(version))
        logger.info("Promoted {} v{} (roc_auc {:.3f})", name, version, candidate_score)
    else:
        logger.info(
            "Champion kept: candidate roc_auc {:.3f} vs champion {}",
            candidate_score,
            "none" if champion_score is None else f"{champion_score:.3f}",
        )

    export_champion(config, model_path, tracking_uri)
    return promoted


def main() -> None:
    """Re-export the champion, e.g. after moving the alias to roll back."""
    settings = get_settings()
    config = load_config(settings.config_path)
    export_champion(config, settings.model_path, settings.mlflow_tracking_uri)


if __name__ == "__main__":
    main()

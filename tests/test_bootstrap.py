"""Unit tests for scripts/bootstrap.py (no network or pip execution)."""

from __future__ import annotations

import importlib.util
from pathlib import Path


def _load_bootstrap():
    path = Path(__file__).resolve().parents[1] / "scripts" / "bootstrap.py"
    spec = importlib.util.spec_from_file_location("bootstrap", path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


bootstrap = _load_bootstrap()


def _state(mode: str = "fresh") -> dict:
    return {"mode": mode, "pyproject_sha256": "manifest"}


def test_fresh_state_is_current():
    assert bootstrap._is_current(
        _state(),
        mode="fresh",
        pyproject_sha256="manifest",
        lock_sha256=None,
        venv_version=(3, 11),
    )


def test_fresh_state_rejects_old_python_or_changed_manifest():
    assert not bootstrap._is_current(
        _state(),
        mode="fresh",
        pyproject_sha256="manifest",
        lock_sha256=None,
        venv_version=(3, 9),
    )
    assert not bootstrap._is_current(
        _state(),
        mode="fresh",
        pyproject_sha256="changed",
        lock_sha256=None,
        venv_version=(3, 11),
    )


def test_ensure_keeps_a_valid_locked_environment():
    state = _state("locked")
    state["requirements_lock_sha256"] = "lock"
    assert bootstrap._is_current(
        state,
        mode="ensure",
        pyproject_sha256="manifest",
        lock_sha256=None,
        venv_version=(3, 12),
    )


def test_explicit_fresh_mode_switches_from_locked_state():
    assert not bootstrap._is_current(
        _state("locked"),
        mode="fresh",
        pyproject_sha256="manifest",
        lock_sha256=None,
        venv_version=(3, 12),
    )


def test_locked_mode_requires_python_312_state_and_lock():
    state = _state("locked")
    state["requirements_lock_sha256"] = "lock"
    common = {
        "mode": "locked",
        "pyproject_sha256": "manifest",
        "lock_sha256": "lock",
    }
    assert bootstrap._is_current(state, venv_version=(3, 12), **common)
    assert not bootstrap._is_current(state, venv_version=(3, 13), **common)
    assert not bootstrap._is_current(
        state, venv_version=(3, 12), **{**common, "lock_sha256": "changed"}
    )
    assert not bootstrap._is_current(
        _state(), venv_version=(3, 12), **common
    )


def test_missing_state_or_unusable_interpreter_is_not_current():
    assert not bootstrap._is_current(
        None,
        mode="ensure",
        pyproject_sha256="manifest",
        lock_sha256=None,
        venv_version=(3, 12),
    )
    assert bootstrap._python_version("definitely-not-a-python-executable") is None

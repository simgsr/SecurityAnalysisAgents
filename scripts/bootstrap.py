#!/usr/bin/env python3
"""Create or refresh the local .venv and install SecurityAnalysisAgents.

Only the standard library is used here, so this can run before the project's
dependencies exist. In normal use this script is invoked by ``make install``
or automatically by ``make run``.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VENV_DIR = ROOT / ".venv"
VENV_BIN = VENV_DIR / ("Scripts" if os.name == "nt" else "bin")
VENV_PYTHON = VENV_BIN / ("python.exe" if os.name == "nt" else "python")
STATE_FILE = VENV_DIR / ".bootstrap-state.json"
PYPROJECT = ROOT / "pyproject.toml"
LOCKFILE = ROOT / "requirements.lock"
ENV_EXAMPLE = ROOT / ".env.example"
ENV_FILE = ROOT / ".env"

MIN_PYTHON = (3, 10)
LOCKED_PYTHON = (3, 12)


def _say(quiet: bool, message: str) -> None:
    if not quiet:
        print(message, flush=True)


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _python_version(executable: str | Path) -> tuple[int, int] | None:
    """Return ``(major, minor)`` for an interpreter, or None if it cannot run."""
    try:
        completed = subprocess.run(
            [
                str(executable),
                "-c",
                "import sys; print(f'{sys.version_info[0]}.{sys.version_info[1]}')",
            ],
            check=True,
            capture_output=True,
            text=True,
        )
    except (OSError, subprocess.CalledProcessError):
        return None
    try:
        major, minor = completed.stdout.strip().split(".", 1)
        return int(major), int(minor)
    except ValueError:
        return None


def _find_python(locked: bool) -> str:
    """Find an installed interpreter that satisfies the requested install mode."""
    current_version = _python_version(sys.executable)
    if locked and current_version == LOCKED_PYTHON:
        return sys.executable
    if not locked and current_version is not None and current_version >= MIN_PYTHON:
        return sys.executable

    if locked:
        names = ("python3.12",)
    else:
        names = (
            "python3.15",
            "python3.14",
            "python3.13",
            "python3.12",
            "python3.11",
            "python3.10",
            "python3",
            "python",
        )
    for name in names:
        candidate = shutil.which(name)
        if candidate is None:
            continue
        version = _python_version(candidate)
        if version is None:
            continue
        if (locked and version == LOCKED_PYTHON) or (
            not locked and version >= MIN_PYTHON
        ):
            return candidate

    if locked:
        raise SystemExit(
            "bootstrap: Python 3.12 is required because requirements.lock was "
            "generated for it. Install Python 3.12 (for example: "
            "brew install python@3.12) or run `make install` for the unpinned "
            "install."
        )
    raise SystemExit(
        "bootstrap: Python 3.10 or newer is required. Install a newer Python "
        "(for example: brew install python@3.12) or run "
        "`make install PYTHON=/path/to/python3`."
    )


def _is_current(
    state: dict | None,
    *,
    mode: str,
    pyproject_sha256: str,
    lock_sha256: str | None,
    venv_version: tuple[int, int] | None,
) -> bool:
    """Return True when the existing venv satisfies the requested mode.

    ``mode`` is ``"fresh"`` (resolve from pyproject.toml), ``"locked"``
    (install requirements.lock with Python 3.12), or ``"ensure"`` (accept any
    valid installed environment so routine commands do not silently unpin a
    locked one).
    """
    if state is None or venv_version is None or venv_version < MIN_PYTHON:
        return False
    if state.get("pyproject_sha256") != pyproject_sha256:
        return False
    if mode == "ensure":
        return True
    if mode == "locked":
        return (
            venv_version == LOCKED_PYTHON
            and state.get("mode") == "locked"
            and state.get("requirements_lock_sha256") == lock_sha256
        )
    return state.get("mode") == "fresh"


def _read_state() -> dict | None:
    try:
        data = json.loads(STATE_FILE.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def _run(command: list[str]) -> None:
    print("+ " + " ".join(command), flush=True)
    result = subprocess.run(command, cwd=ROOT)
    if result.returncode:
        raise SystemExit(result.returncode)


def _create_venv(base_python: str, base_version: tuple[int, int], quiet: bool) -> None:
    if VENV_DIR.exists():
        previous = _python_version(VENV_PYTHON)
        previous_text = f"{previous[0]}.{previous[1]}" if previous else "unknown"
        _say(
            quiet,
            f"Recreating .venv (found Python {previous_text}; "
            f"using {base_version[0]}.{base_version[1]})...",
        )
        shutil.rmtree(VENV_DIR)
    else:
        _say(quiet, f"Creating .venv with Python {base_version[0]}.{base_version[1]}...")
    _run([base_python, "-m", "venv", str(VENV_DIR)])


def _bootstrap(mode: str, quiet: bool) -> None:
    if not PYPROJECT.is_file():
        raise SystemExit(f"bootstrap: {PYPROJECT} not found; run this from the repo checkout.")
    if mode == "locked" and not LOCKFILE.is_file():
        raise SystemExit(f"bootstrap: {LOCKFILE} not found.")

    locked = mode == "locked"
    lock_sha256 = _sha256(LOCKFILE) if locked else None
    pyproject_sha256 = _sha256(PYPROJECT)
    venv_version = _python_version(VENV_PYTHON) if VENV_PYTHON.exists() else None

    if _is_current(
        _read_state(),
        mode=mode,
        pyproject_sha256=pyproject_sha256,
        lock_sha256=lock_sha256,
        venv_version=venv_version,
    ):
        _say(quiet, "Python environment is up to date.")
    else:
        base_python = _find_python(locked)
        base_version = _python_version(base_python)
        if base_version is None:
            raise SystemExit(f"bootstrap: could not run {base_python}.")
        version_matches = (
            venv_version is not None
            and venv_version >= MIN_PYTHON
            and (not locked or venv_version == LOCKED_PYTHON)
        )
        if not version_matches:
            _create_venv(base_python, base_version, quiet)
        else:
            _say(
                quiet,
                "Refreshing the Python environment "
                f"(Python {venv_version[0]}.{venv_version[1]})...",
            )

        venv_python = str(VENV_PYTHON)
        _run([venv_python, "-m", "pip", "install", "--upgrade", "pip"])
        if locked:
            _say(quiet, "Installing pinned dependencies from requirements.lock ...")
            _run([venv_python, "-m", "pip", "install", "-r", str(LOCKFILE)])
            _run([venv_python, "-m", "pip", "install", "-e", ".", "--no-deps"])
        else:
            _say(quiet, "Installing SecurityAnalysisAgents and developer tools...")
            _run([venv_python, "-m", "pip", "install", "-e", ".[dev]"])
        _run([venv_python, "-m", "pip", "check"])

        installed_version = _python_version(venv_python)
        state = {
            "mode": "locked" if locked else "fresh",
            "python": (
                f"{installed_version[0]}.{installed_version[1]}"
                if installed_version
                else "unknown"
            ),
            "pyproject_sha256": pyproject_sha256,
        }
        if locked:
            state["requirements_lock_sha256"] = lock_sha256
        STATE_FILE.write_text(
            json.dumps(state, indent=2, sort_keys=True) + "\n", encoding="utf-8"
        )
        _say(quiet, "Python environment installed.")

    if not ENV_FILE.exists():
        if not ENV_EXAMPLE.is_file():
            raise SystemExit(f"bootstrap: {ENV_EXAMPLE} not found; cannot scaffold .env.")
        ENV_FILE.write_text(ENV_EXAMPLE.read_text(encoding="utf-8"), encoding="utf-8")
        _say(quiet, "Created .env from .env.example (add a provider key or use Ollama).")
    else:
        _say(quiet, ".env already exists (left unchanged).")

    if not quiet:
        print()
        print("Ready. Next: make run")
        print("  - No provider key is needed for the default Ollama path.")
        print("  - To use a hosted provider, add its key to .env or enter it when prompted.")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument(
        "--fresh",
        action="store_true",
        help="Resolve and install dependencies from pyproject.toml.",
    )
    group.add_argument(
        "--locked",
        action="store_true",
        help="Install exact versions from requirements.lock using Python 3.12.",
    )
    parser.add_argument(
        "--quiet",
        action="store_true",
        help="Suppress routine status messages (pip output is still shown).",
    )
    args = parser.parse_args()
    mode = "locked" if args.locked else "fresh" if args.fresh else "ensure"
    _bootstrap(mode=mode, quiet=args.quiet)
    return 0


if __name__ == "__main__":
    sys.exit(main())

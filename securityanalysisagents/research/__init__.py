"""Evidence-first long-horizon equity research (finance-00-workflow MVP)."""

from .evidence import build_evidence_pack
from .pipeline import ResearchError, run_research

__all__ = ["ResearchError", "build_evidence_pack", "run_research"]

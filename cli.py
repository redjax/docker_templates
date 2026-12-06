from __future__ import annotations

import logging
from pathlib import Path
import sys

log = logging.getLogger(__name__)

## Add parent directory to PYTHONPATH dynamically
sys.path.append(str(Path("./scripts").resolve()))

from scripts.project_cli import run

if __name__ == "__main__":
    run()

import os
import subprocess
import sys

import pytest

sys.path.insert(0, os.path.dirname(__file__))
from harness import Backend  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))


@pytest.fixture(scope="session", autouse=True)
def fresh_database():
    if os.environ.get("CHRISMA_SKIP_APPLY") != "1":
        subprocess.run([os.path.join(ROOT, "supabase/tests/local/apply.sh"), "chrisma_test"], check=True,
                       capture_output=True)
    yield


@pytest.fixture()
def be():
    b = Backend()
    yield b
    b.close()

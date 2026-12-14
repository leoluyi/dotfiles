import json
import os
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


STATUSLINE = Path(__file__).resolve().parents[1] / "common_dotfiles/.codex/statusline.py"


class EffortTest(unittest.TestCase):
    def test_unknown_model_skips_cache_lookup(self):
        render = runpy.run_path(str(STATUSLINE))["render"]
        with patch.dict(render.__globals__, codex_credit_state=lambda: None), patch("os.stat") as stat:
            render({"thread": {"model": {}}})
            stat.assert_not_called()

    def test_render_effort(self):
        render = runpy.run_path(str(STATUSLINE))["render"]
        model = {"display_name": "Example"}
        state = {"thread": {"model": model}}
        with tempfile.TemporaryDirectory() as home, patch.dict(os.environ, CODEX_HOME=home), \
                patch.dict(render.__globals__, codex_credit_state=lambda: None):
            without_effort = render(state)
            self.assertIn('"Example"', json.dumps(without_effort))
            self.assertNotIn('"low"', json.dumps(without_effort))

            cache = Path(home) / "models_cache.json"
            cache.write_text(json.dumps({"models": [
                {"slug": "example-v1", "display_name": "Example", "default_reasoning_level": "low"}
            ]}), encoding="utf-8")
            self.assertIn('"low"', json.dumps(render(state)))

            model["reasoning_level"] = "high"
            output = json.dumps(render(state))
            self.assertIn('"high"', output)
            self.assertNotIn('"low"', output)

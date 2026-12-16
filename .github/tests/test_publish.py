import hashlib
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

from plan import manual

MANIFEST = '{"schemaVersion":2}'
DIGEST = "sha256:" + hashlib.sha256(MANIFEST.encode()).hexdigest()


class Publish(unittest.TestCase):
    def publish(self, last_digest=DIGEST):
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "app-local.digest").write_text(DIGEST)
            if last_digest is not None:
                Path(tmp, "app-production.digest").write_text(last_digest)

            # Проверяем порядок команд без доступа к Docker и реестру.
            return subprocess.run(
                ["bash", "-c", """
                    docker() {
                        case "$3" in
                            inspect) printf '%s' "$MANIFEST" ;;
                            create) echo "publish $*" ;;
                            *) exit 2 ;;
                        esac
                    }
                    source .github/ci/publish.sh
                """],
                env={
                    **os.environ,
                    "MANIFEST": MANIFEST,
                    "QRIKO_MATRIX": json.dumps(manual("php-apps")),
                    "QRIKO_DIGESTS": tmp,
                    "GITHUB_STEP_SUMMARY": f"{tmp}/summary",
                },
                capture_output=True,
                text=True,
            )

    def test_all_digests_checked_before_first_tag(self):
        for invalid in (None, "", "broken", "sha256:" + "0" * 64):
            with self.subTest(digest=invalid):
                run = self.publish(invalid)
                self.assertNotEqual(run.returncode, 0)
                self.assertNotIn("publish ", run.stdout)

    def test_publish_only_selected_tags(self):
        run = self.publish()
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout.count("publish "), 2)
        for name in ("app-local", "app-production"):
            self.assertIn(f"--tag ghcr.io/webdeveloperzbk/qriko-{name}:", run.stdout)
            self.assertIn(f"qriko-{name}@sha256:", run.stdout)

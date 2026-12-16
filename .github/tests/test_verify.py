import json
import os
import subprocess
import unittest


AMD = "sha256:" + "a" * 64
ARM = "sha256:" + "b" * 64
INDEX = "sha256:" + "c" * 64


def verify(manifest, platforms="linux/amd64,linux/arm64/v8"):
    # Имитируем реестр, сохраняя реальные команды выбора платформы и digest.
    return subprocess.run(
        ["bash", "-c", """
            docker() {
                case "$1" in
                    buildx)
                        if [[ "$4" == --raw ]]; then
                            echo "$MANIFEST"
                        else
                            echo '{"os":"linux","architecture":"amd64"}'
                        fi ;;
                    run)
                        for arg in "$@"; do
                            if [[ "$arg" == repo@* ]]; then echo "run $3 $arg"; fi
                        done ;;
                    *) exit 2 ;;
                esac
            }
            source .github/ci/verify-image.sh runtime "repo@$INDEX"
        """],
        env={**os.environ, "QRIKO_PLATFORMS": platforms, "MANIFEST": json.dumps(manifest), "INDEX": INDEX},
        capture_output=True,
        text=True,
    )


class Verify(unittest.TestCase):
    def test_runs_each_architecture_by_its_own_digest(self):
        result = verify({"manifests": [
            {"platform": {"os": "linux", "architecture": "arm64"}, "digest": ARM},
            {"annotations": {"vnd.docker.reference.type": "attestation-manifest"}},
            {"platform": {"os": "linux", "architecture": "amd64"}, "digest": AMD},
        ]})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            [line for line in result.stdout.splitlines() if line.startswith("run ")],
            [f"run linux/amd64 repo@{AMD}", f"run linux/arm64/v8 repo@{ARM}"],
        )

    def test_single_manifest_keeps_original_digest(self):
        result = verify({"schemaVersion": 2}, "linux/amd64")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(f"run linux/amd64 repo@{INDEX}", result.stdout)

    def test_bad_or_repeated_digest_fails_before_start(self):
        for digest in ("invalid", AMD):
            result = verify({"manifests": [
                {"platform": {"os": "linux", "architecture": "amd64"}, "digest": AMD},
                {"platform": {"os": "linux", "architecture": "arm64", "variant": "v8"}, "digest": digest},
            ]})
            self.assertNotEqual(result.returncode, 0)
            self.assertNotIn("run linux/", result.stdout)

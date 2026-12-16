import io
import os
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path

from plan import DIRECTORIES, PHP, changed_images, git, manual, push


def targets(plan):
    return {image for job in plan["include"] for image in job["targets"]}


LOCAL = {"php-cli-base-local", "app-local"}
PRODUCTION = {"php-cli-base-production", "app-production"}
APPS = {"app-local", "app-production"}
PHP_IMAGES = LOCAL | PRODUCTION | {"runtime"}
NGINX = {"nginx-local", "nginx-production"}
ALL = PHP_IMAGES | NGINX | {"hmr-local", "frontend-ssr", "postgres"}


class ImageSelection(unittest.TestCase):
    def test_versions(self):
        for key, expected in {
            "NODE_VER": LOCAL | {"runtime", "hmr-local", "frontend-ssr"},
            "NPM_VER": LOCAL | {"runtime", "hmr-local", "frontend-ssr"},
            "COMPOSER_VER": LOCAL | {"runtime"},
            "PHP_VER": PHP_IMAGES,
            "REDIS_VER": PHP_IMAGES,
            "PIE_VER": PHP_IMAGES,
            "PIE_SHA256": PHP_IMAGES,
            "NGINX_VER": NGINX,
            "POSTGRES_VER": {"postgres"},
            "POSTGRES_DIGEST": {"postgres"},
            "POSTGIS_VER": {"postgres"},
            "POSTGIS_SHA256": {"postgres"},
            "NEW_SETTING": ALL,
        }.items():
            with self.subTest(key=key):
                selected = changed_images({".env"}, f"{key}=old", f"{key}=new")
                self.assertEqual(targets(selected), expected)

    def test_paths(self):
        for path, expected in {
            "README.md": set(),
            ".github/ci/verify-image.sh": ALL,
            ".github/workflows/publish_images.yml": ALL,
            "build-env.sh": ALL,
            f"{PHP}/build.sh": LOCAL | PRODUCTION,
            f"{PHP}/services/start.sh": APPS,
            f"{PHP}/extensions/install.sh": PHP_IMAGES,
            f"{PHP}/local/base/Dockerfile": LOCAL,
            f"{PHP}/production/build.sh": PRODUCTION,
            f"{PHP}/production/php.ini": {"app-production"},
            "certs/root.cer": APPS | {"runtime"},
            "frontend_hmr/docker-entrypoint.sh": {"hmr-local"},
            "frontend_ssr/Dockerfile": {"frontend-ssr"},
            "nginx/local/nginx.conf": {"nginx-local"},
            "runtime/Dockerfile": {"runtime"},
            "postgres/Dockerfile": {"postgres"},
            "postgres/init.sql": {"postgres"},
        }.items():
            with self.subTest(path=path):
                self.assertEqual(targets(changed_images({path})), expected)

    def test_combined_changes(self):
        plan = changed_images({"certs/file", ".env"}, "NODE_VER=1", "NODE_VER=2")
        self.assertEqual(targets(plan), LOCAL | APPS | {"runtime", "hmr-local", "frontend-ssr"})
        self.assertEqual(targets(changed_images({".env"}, "# old", "# new")), set())

    def test_manual_scopes_and_matrix(self):
        self.assertEqual(targets(manual("all")), ALL)
        self.assertEqual(targets(manual("nginx")), NGINX)
        self.assertEqual(targets(manual("php-apps")), APPS)
        self.assertTrue(all(job["app_only"] for job in manual("php-apps")["include"]))
        for name in DIRECTORIES:
            job, = manual(name)["include"]
            self.assertEqual(job["id"], name)
            self.assertFalse(job["app_only"])
            self.assertTrue((Path(job["directory"]) / job["script"]).is_file())
            self.assertEqual("arm64" in job["platforms"], name != "php-production")
        with self.assertRaises(ValueError):
            manual("typo")


class PushHistory(unittest.TestCase):
    def setUp(self):
        # Ожидаемые предупреждения тестовых сценариев не должны попадать в отчёт Actions.
        self.enterContext(redirect_stdout(io.StringIO()))
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(tmp.name)
        git("init", "-q", "-b", "main")
        git("config", "user.name", "CI fixture")
        git("config", "user.email", "ci@example.invalid")
        self.first = self.commit(".env", "NODE_VER=1\nPHP_VER=1\n")

    @staticmethod
    def commit(path, text):
        file = Path(path)
        file.parent.mkdir(exist_ok=True, parents=True)
        file.write_text(text)
        git("add", "-A")
        git("commit", "-qm", "fixture")
        return git("rev-parse", "HEAD").strip()

    def test_failed_or_skipped_push_is_included(self):
        self.commit("frontend_ssr/Dockerfile", "changed")
        head = self.commit(".env", "NODE_VER=1\nPHP_VER=2\n")
        self.assertEqual(targets(push(self.first, head)), PHP_IMAGES | {"frontend-ssr"})
        self.assertEqual(targets(push(head, head)), set())

    def test_renamed_file_affects_both_directories(self):
        old = self.commit("nginx/local/a.conf", "moved")
        Path("nginx/local/a.conf").unlink()
        head = self.commit("nginx/production/a.conf", "moved")
        self.assertEqual(targets(push(old, head)), NGINX)

    def test_missing_history_and_unreadable_versions_build_all(self):
        self.assertEqual(targets(push("", self.first)), ALL)
        head = self.commit(".env", "not a version")
        self.assertEqual(targets(push(self.first, head)), ALL)

    def test_out_of_order_run_cannot_overwrite_newer_images(self):
        published = self.commit("runtime/Dockerfile", "published")
        git("update-ref", "refs/remotes/origin/main", published)
        with self.assertRaises(SystemExit):
            push(published, self.first)
        git("update-ref", "refs/remotes/origin/main", self.first)
        self.assertEqual(targets(push(published, self.first)), ALL)

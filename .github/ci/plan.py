"""Выбор заданий публикации Qriko. Нужны только Git и стандартная библиотека Python."""

import json
import os
import re
import subprocess

PHP = "common_php_8.5.x"
DIRECTORIES = {
    "runtime": "runtime",
    "ssr": "frontend_ssr",
    "hmr": "frontend_hmr",
    "php-local": f"{PHP}/local",
    "php-production": f"{PHP}/production",
    "nginx-local": "nginx/local",
    "nginx-production": "nginx/production",
    "postgres": "postgres",
}
PHP_JOBS = {"php-local", "php-production"}
NGINX_JOBS = {"nginx-local", "nginx-production"}
WITH_EXTENSIONS = {"runtime", *PHP_JOBS}
WITH_NODE = {"runtime", "php-local", "hmr", "ssr"}
VERSIONS = {
    "PHP_VER": WITH_EXTENSIONS,
    "PIE_VER": WITH_EXTENSIONS,
    "PIE_SHA256": WITH_EXTENSIONS,
    "REDIS_VER": WITH_EXTENSIONS,
    "NODE_VER": WITH_NODE,
    "NPM_VER": WITH_NODE,
    "COMPOSER_VER": {"runtime", "php-local"},
    "NGINX_VER": NGINX_JOBS,
    "POSTGRES_VER": {"postgres"},
    "POSTGRES_DIGEST": {"postgres"},
    "POSTGIS_VER": {"postgres"},
    "POSTGIS_SHA256": {"postgres"},
}


def matrix(selected, rebuild_bases):
    jobs = []
    for name, directory in DIRECTORIES.items():
        if name not in selected:
            continue
        targets = [{"ssr": "frontend-ssr", "hmr": "hmr-local"}.get(name, name)]
        if name in PHP_JOBS:
            mode = name.removeprefix("php-")
            targets = [f"app-{mode}"]
            if name in rebuild_bases:
                targets.insert(0, f"php-cli-base-{mode}")
        jobs.append({
            "id": name,
            "directory": directory,
            "script": "build.sh" if name in PHP_JOBS else "buildx.txt",
            "app_only": name in PHP_JOBS and name not in rebuild_bases,
            "platforms": "linux/amd64" if name == "php-production" else "linux/amd64,linux/arm64/v8",
            "targets": targets,
        })
    return {"include": jobs}


def manual(scope):
    if scope == "all":
        return matrix(DIRECTORIES, PHP_JOBS)
    if scope == "php-apps":
        return matrix(PHP_JOBS, set())
    if scope == "nginx":
        return matrix(NGINX_JOBS, set())
    if scope not in DIRECTORIES:
        raise ValueError(f"Unknown build scope: {scope}")
    return matrix({scope}, {scope})


def versions(text):
    # Никогда не исполняем содержимое .env из старого коммита.
    result = {}
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        key, separator, value = line.partition("=")
        if not separator or not re.fullmatch(r"[A-Z][A-Z0-9_]*", key) or key in result:
            raise ValueError("Expected unique KEY=value lines in .env")
        result[key] = value
    return result


def changed_images(paths, old_env="", new_env=""):
    selected = set()
    rebuild_bases = set()
    if ".env" in paths:
        old, new = versions(old_env), versions(new_env)
        for key in old.keys() | new.keys():
            if old.get(key) == new.get(key):
                continue
            if key not in VERSIONS:
                return manual("all")
            selected.update(VERSIONS[key])
            rebuild_bases.update(PHP_JOBS & VERSIONS[key])

    for path in paths:
        if path in {"build-env.sh", ".github/workflows/publish_images.yml"} or path.startswith(".github/ci/"):
            return manual("all")
        if path.startswith(f"{PHP}/extensions/"):
            selected.update(WITH_EXTENSIONS)
            rebuild_bases.update(PHP_JOBS)
        elif path.startswith("certs/"):
            # Сертификаты копируют runtime и конечные образы PHP, но не их базы.
            selected.update(WITH_EXTENSIONS)
        elif path.startswith(f"{PHP}/services/"):
            selected.update(PHP_JOBS)
        elif path == f"{PHP}/build.sh":
            selected.update(PHP_JOBS)
            rebuild_bases.update(PHP_JOBS)
        for name, directory in DIRECTORIES.items():
            if path.startswith(directory + "/"):
                selected.add(name)
                if name in PHP_JOBS and (path.startswith(directory + "/base/") or path == directory + "/build.sh"):
                    rebuild_bases.add(name)
    return matrix(selected, rebuild_bases)


def git(*args):
    return subprocess.check_output(["git", *args], text=True)


def push(previous, head):
    # Базой служит только успешный push. Ручной запуск мог обновить один образ.
    if not re.fullmatch(r"[0-9a-f]{40}", previous):
        print("::warning::No successful push found. Building all images.")
        return manual("all")
    if subprocess.run(["git", "merge-base", "--is-ancestor", previous, head]).returncode:
        # Порядок попадания в очередь GitHub может отличаться от порядка push.
        if not subprocess.run(["git", "merge-base", "--is-ancestor", head, previous]).returncode:
            if git("rev-parse", "origin/main").strip() != head:
                raise SystemExit("::error::A newer commit has already been published.")
        print("::warning::No successful ancestor found. Building all images.")
        return manual("all")
    print(f"Comparing {previous}..{head}")
    # Перенос файла должен затрагивать как старую, так и новую директорию.
    paths = set(git("diff", "--name-only", "--no-renames", "-z", previous, head).split("\0"))
    if ".env" not in paths:
        return changed_images(paths)
    try:
        return changed_images(paths, git("show", f"{previous}:.env"), git("show", f"{head}:.env"))
    except (subprocess.CalledProcessError, ValueError):
        print("::warning::Could not compare build versions. Building all images.")
        return manual("all")


if __name__ == "__main__":
    if os.environ["GITHUB_EVENT_NAME"] == "workflow_dispatch":
        plan = manual(os.environ["BUILD_SCOPE"])
    else:
        plan = push(os.environ["LAST_SUCCESS_SHA"], os.environ["GITHUB_SHA"])
    print(json.dumps(plan, indent=2))
    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
        print("matrix=" + json.dumps(plan, separators=(",", ":")), file=output)
        print(f"count={len(plan['include'])}", file=output)

#!/usr/bin/env bash
set -Eeuo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
source ../../build-env.sh

# Берём имена и теги из плана и репозитория. От заданий сборки нужны только digest.
targets=$(jq -er '.include[].targets[]' <<< "$QRIKO_MATRIX")
declare -A digests tags

check_digest() {
    local sum
    sum=$(docker buildx imagetools inspect --raw "$1" | sha256sum)
    if [[ "sha256:${sum%% *}" != "$2" ]]; then
        echo "::error::Unexpected digest for $1"
        exit 1
    fi
}

# Проверяем весь комплект до изменения первого версионного тега.
while read -r name; do
    tag=$(image_tag "$name")
    digest=$(<"$QRIKO_DIGESTS/$name.digest")
    if [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
        echo "::error::Invalid digest for $name"
        exit 1
    fi
    check_digest "$QRIKO_REGISTRY-$name@$digest" "$digest"
    digests[$name]=$digest
    tags[$name]="$QRIKO_REGISTRY-$name:$tag"
done <<< "$targets"

while read -r name; do
    docker buildx imagetools create --prefer-index=false \
        --tag "${tags[$name]}" "$QRIKO_REGISTRY-$name@${digests[$name]}"
    check_digest "${tags[$name]}" "${digests[$name]}"
    printf -- '- %s (%s)\n' "${tags[$name]}" "${digests[$name]}" >> "$GITHUB_STEP_SUMMARY"
done <<< "$targets"

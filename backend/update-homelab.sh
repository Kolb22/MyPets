#!/bin/sh
set -eu
umask 077

export PATH=/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin
export DOCKER_CONTEXT=colima GIT_TERMINAL_PROMPT=0
unset MYPETS_BACKEND_IMAGE

state="$HOME/homelab/ops/mypets-deploy"
repo="$HOME/homelab/apps/mypets"
image=ghcr.io/kolb22/mypets-backend
mkdir -p "$state"

case "${1:-}" in
    --locked) ;;
    '')
        # The parent process holds the lock until the update exits.
        exec /usr/bin/perl -MFcntl=:flock -e '
            open my $lock, ">>", shift @ARGV or die "Deployment lock: $!";
            flock($lock, LOCK_EX | LOCK_NB) or exit 0;
            system @ARGV;
            exit ($? == -1 || ($? & 127) ? 1 : $? >> 8);
        ' "$state/lock" /bin/sh "$0" --locked
        ;;
    *) exit 2 ;;
esac

cd "$repo"
env_file="$repo/backend/.env"
test -r "$env_file"
if [ "$(git branch --show-current)" != main ] || ! git diff --quiet HEAD; then
    echo 'The MyPets deployment checkout must be on main with no tracked changes.' >&2
    exit 1
fi

git fetch --quiet origin main
current=$(git rev-parse HEAD)
target=$(git rev-parse FETCH_HEAD)
git merge-base --is-ancestor "$current" "$target"

manifest_digest() {
    docker buildx imagetools inspect "$image:$1" --format '{{.Manifest.Digest}}'
}

production=$(manifest_digest production)
if ! candidate=$(manifest_digest "sha-$target" 2>"$state/registry-error"); then
    if grep -Eqi 'manifest unknown|name unknown|: not found' "$state/registry-error"; then
        printf 'GitHub has not published an image for main commit %s yet.\n' "$target"
        touch "$state/last-check"
        exit 0
    fi
    cat "$state/registry-error" >&2
    exit 1
fi

# Wait for the workflow to promote the image for this exact commit.
if [ "$production" != "$candidate" ]; then
    printf 'GitHub has not promoted main commit %s to production yet.\n' "$target"
    touch "$state/last-check"
    exit 0
fi
printf '%s\n' "$candidate" | grep -Eq '^sha256:[0-9a-f]{64}$'
next_image="$image@$candidate"

if [ "$current" = "$target" ] && grep -Fxq "MYPETS_BACKEND_IMAGE=$next_image" "$env_file"; then
    printf 'MyPets already uses the production image for %s.\n' "$target"
    touch "$state/last-check"
    exit 0
fi

docker info >/dev/null
if ! git diff --quiet "$current" "$target" -- backend/migrations; then
    backup_dir="$HOME/homelab/backups/mypets"
    mkdir -p "$backup_dir"
    backup="$backup_dir/before-$target.dump"
    if [ ! -s "$backup" ]; then
        partial=$(mktemp "$backup.XXXXXX")
        trap 'rm -f "$partial"' EXIT
        docker compose --env-file "$env_file" -f backend/compose.deploy.yaml \
            -f backend/compose.homelab.yaml exec -T db pg_dump -U mypets -d mypets -Fc > "$partial"
        test -s "$partial"
        mv "$partial" "$backup"
        trap - EXIT
    fi
fi

git merge --ff-only "$target"
printf '%s Deploying MyPets %s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$target"
MYPETS_BACKEND_IMAGE="$next_image" sh backend/deploy-homelab.sh

# Record the digest only after Compose reports that the deployment is healthy.
new_env=$(mktemp "$env_file.XXXXXX")
trap 'rm -f "$new_env"' EXIT
sed -E '/^[[:space:]]*(export[[:space:]]+)?MYPETS_BACKEND_IMAGE[[:space:]]*=/d' "$env_file" > "$new_env"
printf 'MYPETS_BACKEND_IMAGE=%s\n' "$next_image" >> "$new_env"
mv "$new_env" "$env_file"
touch "$state/last-check"

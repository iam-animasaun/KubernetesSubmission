#!/usr/bin/env bash
# Prints the namespace for a branch.
# Usage: branch-namespace.sh <branch> <default-branch> <main-namespace>
#
# The default branch uses the main namespace. Any other branch gets a namespace
# named after it (lowercased, other characters turned into "-", at most 63 characters).
set -euo pipefail

branch="$1"
default_branch="$2"
main_ns="$3"

if [ "$branch" = "$default_branch" ]; then
  echo "$main_ns"
  exit 0
fi

ns=$(printf '%s' "$branch" | tr 'A-Z' 'a-z' | tr -c 'a-z0-9-' '-' | cut -c1-63 | sed 's/^-*//; s/-*$//')

case "$ns" in
  "" | default | kube-* | gke-* | gmp-* | "$main_ns")
    echo "Branch '$branch' would map to the namespace '$ns', which is not allowed. Rename the branch." >&2
    exit 1
    ;;
esac

echo "$ns"

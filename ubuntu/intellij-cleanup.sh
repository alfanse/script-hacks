#!/usr/bin/env bash
#
# intellij-cleanup.sh — find old IntelliJ IDEA versions on this machine and
# remove them one by one, asking for confirmation each time.
#
# Looks at:
#   ~/.local/share/JetBrains/IntelliJIdea* | IdeaIC*   (settings)
#   ~/.cache/JetBrains/IntelliJIdea*     | IdeaIC*     (caches / indexes)
#   ~/.IntelliJIdea* | ~/.IdeaIC*                    (legacy, pre-2020 layout)
#   disabled revisions of the 'intellij-idea' snap    (if installed via snap)
#
# The version reported by the snap package (or the newest data dir when there
# is no snap) is treated as current and skipped. Settings and cache dirs of
# the same install are grouped, so you confirm once per version.
#
# Usage:
#   ./intellij-cleanup.sh        interactive removal, one version at a time
#   ./intellij-cleanup.sh -l     list only, no prompts

set -euo pipefail

SNAP_NAME="intellij-idea"
LIST_ONLY=0
case "${1:-}" in
    -l|--list) LIST_ONLY=1 ;;
esac

freed=0
removed=0

# --- detect the currently installed version ----------------------------------
current_version=""
snap_active=""
if command -v snap >/dev/null 2>&1 && snap list "$SNAP_NAME" >/dev/null 2>&1; then
    snap_active=$(snap list "$SNAP_NAME" | awk 'NR>1 {print $2; exit}')
    current_version=$(printf '%s' "$snap_active" | cut -d. -f1,2)
fi

# --- collect data directories -------------------------------------------------
entries=()
for base in "$HOME/.local/share/JetBrains" "$HOME/.cache/JetBrains" "$HOME"; do
    [[ -d "$base" ]] || continue
    for d in "$base"/IntelliJIdea* "$base"/IdeaIC* "$base"/.IntelliJIdea* "$base"/.IdeaIC*; do
        [[ -d "$d" ]] || continue
        name=${d##*/}
        version=${name#.}
        version=${version#IntelliJIdea}
        version=${version#IdeaIC}
        [[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || continue
        entries+=("$version"$'\t'"$name"$'\t'"$d")
    done
done

# sort by version, oldest first
sorted=()
if ((${#entries[@]})); then
    while IFS= read -r line; do
        sorted+=("$line")
    done < <(printf '%s\n' "${entries[@]}" | sort -V)
fi

# no snap -> assume the newest data dir is the current version
if [[ -z "$current_version" ]] && ((${#sorted[@]})); then
    current_version=${sorted[-1]%%$'\t'*}
fi

if [[ -n "$snap_active" ]]; then
    echo "Current version: ${current_version:-unknown} (snap active: $SNAP_NAME $snap_active)"
else
    echo "Current version: ${current_version:-unknown}"
fi
echo

# --- ask about one install (all its dirs together) ----------------------------
process_group() {
    local name="$1" version="$2"
    local dir size ans

    if [[ "$version" == "$current_version" ]]; then
        for dir in "${g_dirs[@]}"; do
            printf 'SKIP   %s  (%s, version %s — currently in use)\n' \
                "$dir" "$(du -sh "$dir" 2>/dev/null | cut -f1)" "$version"
        done
        return 0
    fi

    echo "Old version $version ($name):"
    for dir in "${g_dirs[@]}"; do
        size=$(du -sh "$dir" 2>/dev/null | cut -f1)
        printf '  FOUND  %s  (%s)\n' "$dir" "${size:-?}"
    done
    if ((LIST_ONLY)); then
        return 0
    fi
    printf '  Remove %s? [y/N] ' "$name"
    read -r ans || ans=""
    if [[ "$ans" =~ ^[Yy] ]]; then
        for dir in "${g_dirs[@]}"; do
            size=$(du -sb "$dir" 2>/dev/null | cut -f1)
            if rm -rf "$dir"; then
                freed=$((freed + ${size:-0}))
                removed=$((removed + 1))
                echo "  removed $dir"
            else
                echo "  failed to remove $dir"
            fi
        done
    else
        echo "  kept"
    fi
}

# entries are sorted oldest-first; same install name -> consecutive lines
g_name="" g_version="" g_dirs=()
for entry in "${sorted[@]}"; do
    version=${entry%%$'\t'*}
    rest=${entry#*$'\t'}
    name=${rest%%$'\t'*}
    dir=${rest#*$'\t'}
    if [[ "$name" != "$g_name" ]]; then
        [[ -n "$g_name" ]] && process_group "$g_name" "$g_version"
        g_name=$name g_version=$version g_dirs=()
    fi
    g_dirs+=("$dir")
done
[[ -n "$g_name" ]] && process_group "$g_name" "$g_version"

# --- disabled snap revisions ---------------------------------------------------
if command -v snap >/dev/null 2>&1 && snap list "$SNAP_NAME" --all >/dev/null 2>&1; then
    revs=()
    while IFS=$'\t' read -r rev version; do
        revs+=("$rev"$'\t'"$version")
    done < <(snap list "$SNAP_NAME" --all 2>/dev/null | awk 'NR>1 && $NF ~ /disabled/ {print $3 "\t" $2}')

    for entry in "${revs[@]}"; do
        rev=${entry%%$'\t'*}
        version=${entry#*$'\t'}
        size=$(du -sh "/snap/$SNAP_NAME/$rev" 2>/dev/null | cut -f1)
        printf 'FOUND  /snap/%s/%s  (%s, revision %s, version %s — disabled)\n' \
            "$SNAP_NAME" "$rev" "${size:-?}" "$rev" "$version"
        if ((LIST_ONLY)); then
            continue
        fi
        printf '  Remove? [y/N] (needs sudo) '
        read -r ans || ans=""
        if [[ "$ans" =~ ^[Yy] ]]; then
            if sudo snap remove "$SNAP_NAME" --revision="$rev"; then
                removed=$((removed + 1))
                echo "  removed revision $rev"
            else
                echo "  failed to remove revision $rev"
            fi
        else
            echo "  kept"
        fi
    done
fi

echo
if ((removed > 0)); then
    echo "Done. Items removed: $removed — freed $(numfmt --to=iec "$freed")"
else
    echo "Done. Nothing removed."
fi
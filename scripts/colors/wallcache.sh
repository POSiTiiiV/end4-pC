# Per-wallpaper colour cache, sourced by switchwall.sh and warm_wallpaper.sh. An entry belongs to one file
# as it is (path, mtime, size) and, for matugen, to the exact arguments: a changed file or setting misses.
#   ~/.cache/quickshell/wallcolors/<id>.type  scheme_for_image.py's pick (palette type "auto")
#   ~/.cache/quickshell/wallcolors/<id>.json  matugen's --json output; `matugen json` renders it again
#                                             identically (base16 and {{image}} included) in ~0 s
WALLCACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/wallcolors"
_WALLCACHE_SCRIPTS="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

wallcache_id() { # <image> [what...]
    local st
    st=$(stat -c '%Y %s' -- "$1" 2>/dev/null) || return 1
    printf '%s\0' "$1" "$st" "${@:2}" | sha1sum | cut -c1-24
}

_wallcache_put() { # <file>: stdin into it, atomically
    mkdir -p "$WALLCACHE_DIR" && cat > "$1.$$" && [[ -s "$1.$$" ]] && mv "$1.$$" "$1" || rm -f "$1.$$"
}

wallcache_scheme_type() { # <image>: prints the detected scheme type (may be empty)
    local id f t
    id=$(wallcache_id "$1" scheme) && f="$WALLCACHE_DIR/$id.type"
    if [[ -n "$id" && -s "$f" ]]; then touch "$f"; cat "$f"; return; fi
    t=$("$(eval echo "$ILLOGICAL_IMPULSE_VIRTUAL_ENV")/bin/python" "$_WALLCACHE_SCRIPTS/scheme_for_image.py" "$1" 2>/dev/null | tr -d '\n')
    [[ -n "$id" && -n "$t" ]] && printf '%s' "$t" | _wallcache_put "$f"
    printf '%s' "$t"
}

wallcache_matugen() { # <matugen args...>: like `matugen "$@" --json hex`; with "image <file>" in the args,
    # the result comes from / goes to the cache. WALLCACHE_DRY=1 adds --dry-run (warming, no templates written).
    local args=("$@") i img="" id f out
    for i in "${!args[@]}"; do [[ "${args[$i]}" == image ]] && img="${args[$((i + 1))]}" && break; done
    local dry=(); [[ -n "$WALLCACHE_DRY" ]] && dry=(--dry-run)
    if [[ -z "$img" ]] || ! id=$(wallcache_id "$img" "${args[@]}"); then
        matugen "${args[@]}" "${dry[@]}" --json hex
        return
    fi
    f="$WALLCACHE_DIR/$id.json"
    if [[ -s "$f" ]]; then
        touch "$f"
        args[i]=json; args[i + 1]="$f"
        matugen "${args[@]}" "${dry[@]}" --json hex && return
    fi
    out=$(matugen "${args[@]}" "${dry[@]}" --json hex) || return
    printf '%s' "$out" | _wallcache_put "$f"
    printf '%s\n' "$out"
}

wallcache_prune() { # entries unused for 60 days
    find "$WALLCACHE_DIR" -type f -mtime +60 -delete 2>/dev/null
}

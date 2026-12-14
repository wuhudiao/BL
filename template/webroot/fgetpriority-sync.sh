#!/system/bin/sh
# SPDX-License-Identifier: GPL-2.0
#
# Rebuild /data/adb/fgetpriority.conf from the HMA-OSS presets the viewers
# apply: every package a preset matches becomes a uid the fgetpriority KPM
# hides from app callers. custom_rom is left out; those packages belong to the
# ROM itself.
#
# The kernel side hides a listed uid from *every* app caller, so the list is
# not tied to one viewer: any detector that asks getpriority()/ioprio() about
# a listed uid gets -ESRCH.

CONF=/data/adb/fgetpriority.conf
W=/data/local/tmp/fgetpriority_sync

mkdir -p "$W" || exit 0
rm -f "$W"/*

log() { echo "$*"; }

CFG=
for f in /data/misc/hide_my_applist_*/config.json; do
    [ -f "$f" ] && CFG="$f"
done
[ -n "$CFG" ] || { log "no HMA config"; exit 0; }
CACHE="$(dirname "$CFG")/preset_cache_v2.json"
[ -f "$CACHE" ] || { log "no preset cache"; exit 0; }

# flattened copies; toybox sed keeps "no newline at EOF", which would glue
# neighbouring lists together, so add one
{ tr '\n' ' '; echo; } <"$CFG" >"$W/cfg"
{ tr '\n' ' '; echo; } <"$CACHE" >"$W/cache"

# every preset any viewer applies, except custom_rom (the ROM's own packages)
grep -o '"applyPresets":\[[^]]*\]' "$W/cfg" |
    sed 's/.*\[//; s/\].*//' | tr ',' '\n' | tr -d ' "' |
    sed '/^$/d' | grep -vx custom_rom | sort -u >"$W/presets"

# whatever an explicit extra list hides is hidden too
grep -o '"extraAppList":\[[^]]*\]' "$W/cfg" |
    sed 's/.*\[//; s/\].*//' | tr ',' '\n' | tr -d ' "' |
    sed '/^$/d' >"$W/extra"

# presets are expanded through HMA's own cache
: >"$W/want"
while read -r p; do
    sed -n "s/.*\"$p\":\[\([^]]*\)\].*/\1/p" "$W/cache" |
        tr ',' '\n' | tr -d ' "' >>"$W/want"
done <"$W/presets"
cat "$W/extra" >>"$W/want"

sort -u "$W/want" | sed '/^$/d' >"$W/want.u"
[ -s "$W/want.u" ] || { log "empty package set, keeping $CONF"; exit 0; }

# package manager may still be starting at the service stage
i=0
while [ $i -lt 20 ] && [ ! -s "$W/pm" ]; do
    timeout 10 pm list packages -U >"$W/pm" 2>/dev/null
    i=$((i + 1))
    [ -s "$W/pm" ] || sleep 1
done
[ -s "$W/pm" ] || { log "pm not ready, keeping $CONF"; exit 0; }

awk 'NR==FNR { w[$0] = 1; next }
     /^package:/ { p = substr($1, 9); u = substr($2, 5)
                   if (p in w && u >= 10000 && u <= 19999) print u }' \
    "$W/want.u" "$W/pm" | sort -n -u >"$W/uids"
[ -s "$W/uids" ] || { log "no app uid matched, keeping $CONF"; exit 0; }

if [ "$(wc -l <"$W/uids")" -gt 64 ]; then
    log "more than 64 uids, keeping the first 64"
    head -64 "$W/uids" >"$W/uids.cap"
    mv -f "$W/uids.cap" "$W/uids"
fi

{
    echo "# generated from the HMA-OSS presets, custom_rom excluded"
    echo "# change HMA-OSS or this script, not this file"
    cat "$W/uids"
} >"$CONF.tmp" || exit 0
chmod 644 "$CONF.tmp"
mv -f "$CONF.tmp" "$CONF" || exit 0

# a preset cache keeps package names after the app is uninstalled, and those
# have no uid to hide
MISSING=
for p in $(cat "$W/want.u"); do
    grep -q "^package:$p " "$W/pm" || MISSING="$MISSING $p"
done
[ -n "$MISSING" ] && log "not installed:$MISSING"
log "wrote $(wc -l <"$W/uids") uid(s) from $(wc -l <"$W/want.u") package(s)"

#!/usr/bin/env bash
# Railway wrapper for the official tolgee/tolgee image: checks the variables, sizes the JVM to the
# service's memory, waits for Postgres and hands over to upstream's start script. Anything that
# would stop Tolgee at startup shows a notice page on $PORT instead of a crash loop.
set -u
R=/opt/railway
NOTICE=/tmp/railway-notice.txt
DATA=/data
notice_pid=""; job_pid=""; tolgee_pid=""
BAD_PORT=""
case "${PORT:-8080}" in *[!0-9]*) BAD_PORT=1; PORT=8080 ;; esac
export PORT="${PORT:-8080}"

log() { echo "[railway] $*"; }
show_notice() { # title, body (paragraphs separated by blank lines)
  printf '%s\n%s\n' "$1" "$2" > "$NOTICE"
  if [ -z "$notice_pid" ] || ! kill -0 "$notice_pid" 2>/dev/null; then
    java -XX:+UseSerialGC -Xmx16m -Xss256k -XX:TieredStopAtLevel=1 -cp "$R" Notice "$NOTICE" & notice_pid=$!
  fi
}
stop_notice() {
  if [ -n "$notice_pid" ]; then kill "$notice_pid" 2>/dev/null; wait "$notice_pid" 2>/dev/null; notice_pid=""; fi
}
on_term() {
  if [ -n "$tolgee_pid" ]; then kill -TERM "$tolgee_pid" 2>/dev/null; wait "$tolgee_pid"; exit 0; fi
  [ -n "$job_pid" ] && kill "$job_pid" 2>/dev/null
  stop_notice
  exit 0
}
trap on_term TERM INT
nap() { sleep "$1" & job_pid=$!; wait "$job_pid"; job_pid=""; }
hold() { # title, body: show the notice until the next deploy
  log "not started. $1: $(tr '\n' ' ' <<<"$2")"
  show_notice "$1" "$2"
  while :; do nap 3600; done
}

lim=$(cat /sys/fs/cgroup/memory.max 2>/dev/null || echo max)
case "$lim" in ''|max|*[!0-9]*) mb=8192 ;; *) mb=$((lim / 1024 / 1024)) ;; esac

[ -n "$BAD_PORT" ] && hold "PORT is not valid" "\`PORT\` must be 8080, the port the public domain points to."
if [ -n "${RAILWAY_ENVIRONMENT_ID:-}" ] && [ "${RAILWAY_VOLUME_MOUNT_PATH:-}" != "$DATA" ]; then
  hold "Tolgee has no volume" "Attach a volume to this service at \`$DATA\`. Tolgee keeps screenshots and avatars there, and without it they would be lost at the next redeploy."
fi
if [ "$mb" -lt "${TOLGEE_MIN_MEMORY_MB:-900}" ]; then
  hold "Tolgee needs more memory" "This service has ${mb} MB of memory, and Tolgee needs about 1 GB to start and work.

Raise the memory limit in Railway (Settings, Resources) and redeploy. Railway's Free plan allows 0.5 GB per service, which is not enough; the Trial and paid plans allow more."
fi
if [ "${TOLGEE_AUTHENTICATION_ENABLED:-true}" != true ]; then
  hold "Sign-in is turned off" "With \`TOLGEE_AUTHENTICATION_ENABLED\` off, everyone who opens this address is an administrator, so this template doesn't start that way. Set it to \`true\` or remove it, then redeploy."
fi
jwt="${TOLGEE_AUTHENTICATION_JWT_SECRET:-}"
if [ "${#jwt}" -lt 32 ]; then
  hold "TOLGEE_AUTHENTICATION_JWT_SECRET is missing or too short" "It signs the sign-in sessions and must have at least 32 characters. The template generates one."
fi
pw="${TOLGEE_AUTHENTICATION_INITIAL_PASSWORD:-}"
if [ -n "$pw" ] && [ "${#pw}" -lt 8 ]; then
  hold "TOLGEE_AUTHENTICATION_INITIAL_PASSWORD is too short" "The administrator's password must have at least 8 characters. The template generates one."
fi
url="${TOLGEE_FRONT_END_URL:-https://${RAILWAY_PUBLIC_DOMAIN:-}}"; url="${url%/}"
if ! [[ "$url" =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || [ "$url" = "https://" ]; then
  hold "TOLGEE_FRONT_END_URL is not valid" "It must be the public address of this site without a path, like \`https://translate.example.com\`. The template sets it to the Railway domain, so check that the service has a public domain."
fi
if ! [[ "${DATABASE_URL:-}" =~ ^postgres(ql)?://([^:@/]+):([^@/]*)@([^:/?]+)(:([0-9]+))?/([^?]+) ]]; then
  hold "DATABASE_URL is not valid" "\`DATABASE_URL\` must be the address of the Postgres service. The template sets it to a reference to that service; put the reference back and redeploy."
fi
export PGUSER="${BASH_REMATCH[2]}" PGPASSWORD="${BASH_REMATCH[3]}" PGHOST="${BASH_REMATCH[4]}" PGPORT="${BASH_REMATCH[6]:-5432}" PGDATABASE="${BASH_REMATCH[7]}"

tries=0; last=""
until out=$(PGCONNECT_TIMEOUT=5 psql -XAtqc 'select 1' 2>&1); do
  tries=$((tries + 1))
  case "$out" in
    *"authentication failed"*|*"does not exist"*)
      t="Postgres refused the connection"; b="Postgres at \`$PGHOST\` answered, but refused the user, password or database in \`DATABASE_URL\`. The database keeps the password it was created with, so if you changed a variable on the Postgres service, put the old value back and redeploy." ;;
    *) t="Waiting for Postgres"; b="Tolgee can't reach Postgres at \`$PGHOST\`. It tries again every few seconds and starts by itself once the database answers. Check that the Postgres service is running." ;;
  esac
  [ "$t" != "$last" ] && log "$t ($(head -n 1 <<<"$out"))" && last="$t"
  if [ "$tries" -ge 12 ] || [ "$t" = "Postgres refused the connection" ]; then show_notice "$t" "$b"; fi
  if [ "$tries" -lt 12 ]; then nap 5; else nap 15; fi
done

# A start that was killed while it changed the tables leaves Liquibase's lock set, and every later
# start would wait for it and fail. A service with a volume runs one Tolgee at a time, so a lock
# found here has no owner: end that start's leftover connections and release it.
if [ "$(psql -XAtqc "select to_regclass('databasechangeloglock') is not null" 2>/dev/null)" = t ] &&
   [ "$(psql -XAtqc 'select bool_or(locked) from databasechangeloglock' 2>/dev/null)" = t ]; then
  log "an earlier start was cut short while it changed the tables; releasing its lock"
  psql -XAtqc "select count(pg_terminate_backend(pid)) from pg_stat_activity where datname = current_database() and usename = current_user and application_name = 'PostgreSQL JDBC Driver'" >/dev/null 2>&1
  psql -XAtqc 'update databasechangeloglock set locked = false, lockgranted = null, lockedby = null' || log "could not release the lock"
fi
stop_notice

export SPRING_DATASOURCE_URL="jdbc:postgresql://$PGHOST:$PGPORT/$PGDATABASE" SPRING_DATASOURCE_USERNAME="$PGUSER" SPRING_DATASOURCE_PASSWORD="$PGPASSWORD"
unset PGUSER PGPASSWORD PGHOST PGPORT PGDATABASE PGDATA
# The image's own Postgres stays off: upstream removes it in Tolgee 4.
export TOLGEE_POSTGRES_AUTOSTART_ENABLED=false
export TOLGEE_AUTHENTICATION_ENABLED=true
export TOLGEE_FRONT_END_URL="$url" TOLGEE_BACK_END_URL="${TOLGEE_BACK_END_URL:-$url}"
export TOLGEE_FILE_STORAGE_FS_DATA_PATH="$DATA"
export SERVER_PORT="$PORT"
# Only the health check is public, not the build details and metrics.
export MANAGEMENT_ENDPOINTS_WEB_EXPOSURE_INCLUDE="${MANAGEMENT_ENDPOINTS_WEB_EXPOSURE_INCLUDE:-health}"
# Railway's edge puts the visitor's address in X-Real-IP, replacing whatever the visitor sent.
# Without this, all visitors share one address and one rate limit.
export SERVER_TOMCAT_REMOTEIP_REMOTE_IP_HEADER="${SERVER_TOMCAT_REMOTEIP_REMOTE_IP_HEADER:-X-Real-IP}"

# JVM: the heap gets what the rest of the process leaves free.
if [ "$mb" -le 1200 ]; then
  # The quick compiler only: the optimizing one takes about 150 MB that a 1 GB service doesn't have.
  heap=$((mb * 38 / 100))
  export JAVA_OPTS="-XX:+UseSerialGC -Xms64m -Xmx${heap}m -XX:TieredStopAtLevel=1 -XX:MaxMetaspaceSize=320m -XX:ReservedCodeCacheSize=80m -Xss512k -XX:+ExitOnOutOfMemoryError ${JAVA_OPTS:-}"
  # Fewer threads and database connections, and a cache that fits.
  export SERVER_TOMCAT_THREADS_MAX="${SERVER_TOMCAT_THREADS_MAX:-50}"
  export TOLGEE_CACHE_CAFFEINE_MAX_SIZE="${TOLGEE_CACHE_CAFFEINE_MAX_SIZE:-20000}"
else
  heap=$((mb * 60 / 100)); [ "$heap" -gt 2048 ] && heap=2048
  export JAVA_OPTS="-Xms64m -Xmx${heap}m -XX:+UseG1GC -XX:G1PeriodicGCInterval=120000 -XX:MinHeapFreeRatio=15 -XX:MaxHeapFreeRatio=35 -XX:+ExitOnOutOfMemoryError ${JAVA_OPTS:-}"
fi
export MALLOC_ARENA_MAX="${MALLOC_ARENA_MAX:-2}"
log "starting Tolgee with a ${heap} MB heap (service limit ${mb} MB)"
cd /
/app/cmd.sh & tolgee_pid=$!
wait "$tolgee_pid"; code=$?
log "Tolgee stopped ($code)"
exit "$code"

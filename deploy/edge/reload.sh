#!/bin/sh
# The shared entrance's one way to change sites. Run as root:
#   sudo /opt/edge/reload.sh                  check and apply what is in sites/
#   sudo /opt/edge/reload.sh /path/NAME.caddy add or replace sites/NAME.caddy
# With a file, the file is checked together with every other site first and is
# put into sites/ only if the whole configuration is valid, so a mistake never
# lands in sites/ (where it would stop the entrance, and every site, at its next
# start). It also connects the entrance to every project's network (the Docker
# networks labelled edge.entrance=true) and applies the configuration without
# stopping any site.
set -eu
cd "$(dirname "$0")"
fail() { echo "edge: $*" >&2; exit 1; }
# One change at a time: two runs would share .candidate/ below.
exec 8>.reload.lock
flock -w 300 8 || fail "another reload.sh has been running for 5 minutes; run this again when it has finished"
validate() { # validate <Caddyfile path inside the container>
  if ! out=$(docker compose exec -T caddy caddy validate --config "$1" --adapter caddyfile 2>&1); then
    printf '%s\n' "$out" | grep -v '"level":"info"' >&2
    return 1
  fi
}

new=${1:-}
if [ -n "$new" ]; then
  name=$(basename "$new")
  printf '%s\n' "$name" | grep -Eqx '[a-z0-9][a-z0-9._-]*\.caddy' || fail "the site file must be named <name>.caddy (lower case): $name"
  [ -f "$new" ] || fail "$new is not a file"
fi

docker compose up -d caddy >/dev/null 2>&1 || docker compose up -d caddy
entrance=$(docker compose ps -q caddy)
[ -n "$entrance" ] || fail "the entrance is not running (sudo docker compose -f $PWD/compose.yml logs caddy)"
joined=$(docker inspect -f '{{range $name, $_ := .NetworkSettings.Networks}}{{$name}} {{end}}' "$entrance")
for network in $(docker network ls --filter label=edge.entrance=true --format '{{.Name}}'); do
  case " $joined " in
    *" $network "*) ;;
    *)
      docker network connect "$network" "$entrance" ||
        fail "the entrance could not join $network (above); the sites on it would answer 502"
      echo "edge: connected to $network"
      ;;
  esac
done

if [ -n "$new" ]; then
  # The candidate: today's sites plus the new file, under .candidate/ (this
  # directory is the container's /etc/caddy).
  rm -rf .candidate
  trap 'rm -rf .candidate' EXIT
  mkdir -p .candidate/sites
  for site in sites/*.caddy; do
    if [ -f "$site" ]; then cp "$site" .candidate/sites/; fi
  done
  cp "$new" ".candidate/sites/$name"
  sed 's#/etc/caddy/sites/#/etc/caddy/.candidate/sites/#' Caddyfile >.candidate/Caddyfile
  validate /etc/caddy/.candidate/Caddyfile ||
    fail "$name was refused (above); sites/ is unchanged"
  install -m 644 "$new" "sites/.$name.new"
  mv "sites/.$name.new" "sites/$name"
fi
validate /etc/caddy/Caddyfile ||
  fail "the configuration in $PWD has a mistake (above); nothing was applied. Fix or remove the file it names: the entrance cannot start again until then"
docker compose exec -T caddy caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile
echo "edge: configuration applied"

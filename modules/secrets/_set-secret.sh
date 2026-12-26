# Store one value in secrets/secrets.yaml without exposing it in shell history or process listings.
# Expects: sopsEasy.

secretsFile=secrets/secrets.yaml

usage() {
  cat <<'EOF'
usage: set-secret [--file PATH] NAME

Stores a value in secrets/secrets.yaml. Run it inside a checkout of the repository.
A slash in NAME separates nested keys, for example syncthing/keys/armin.

The value comes from PATH with --file, which keeps it byte for byte, or from standard input,
without trailing newlines. On a terminal, the command prompts for it and does not show it.
EOF
}

file=
case ${1-} in
  -h | --help)
    usage
    exit 0
    ;;
  --file)
    if [ $# -lt 2 ]; then
      usage >&2
      exit 2
    fi
    file=$(realpath -e -- "$2")
    shift 2
    ;;
esac
if [ $# -ne 1 ] || ! [[ $1 =~ ^[A-Za-z0-9_.][A-Za-z0-9_.-]*(/[A-Za-z0-9_.-]+)*$ ]]; then
  usage >&2
  exit 2
fi
name=$1

root=$(git rev-parse --show-toplevel 2>/dev/null) || root=$PWD
cd "$root"
if [ ! -f "$secretsFile" ]; then
  echo "set-secret: no $secretsFile here; run it inside a checkout of the repository." >&2
  exit 1
fi

if [ -n "$file" ]; then
  json=$(jq -Rs . "$file")
else
  if [ -t 0 ]; then
    read -rsp "Value for $name: " value
    echo >&2
  else
    value=$(cat)
  fi
  json=$(printf %s "$value" | jq -Rs .)
fi
if [ "$json" = '""' ]; then
  echo "set-secret: the value is empty; nothing was changed." >&2
  exit 1
fi

# sops takes the key as ["a"]["b"] and the value as JSON.
index=$(jq -rn --arg name "$name" '$name | split("/") | map("[" + tojson + "]") | join("")')
printf '%s\n' "$json" | run0 "$sopsEasy" set --value-stdin "$secretsFile" "$index"
run0 chown "$(id -u):$(id -g)" "$secretsFile"
echo "Stored $name in $root/$secretsFile. Commit it and merge it to main."

#!/usr/bin/env sh
set -eu

REPOSITORY="${PAIRO_GITHUB_REPOSITORY:-redabelyazid21-rgb/pairo}"
case "$REPOSITORY" in
  */*) ;;
  *) echo "PAIRO_GITHUB_REPOSITORY must be owner/repository." >&2; exit 1 ;;
esac

if ! command -v node >/dev/null 2>&1; then
  echo "Node.js 26.4.0 or newer is required. Install Node.js first." >&2
  exit 1
fi
node -e 'const v=process.versions.node.split(".").map(Number); if(v[0]<26 || (v[0]===26 && (v[1]<4 || (v[1]===4 && v[2]<0)))) { console.error("Node.js 26.4.0+ is required; detected "+process.versions.node); process.exit(1); }'
for command in curl tar; do
  command -v "$command" >/dev/null 2>&1 || { echo "Required command not found: $command" >&2; exit 1; }
done

if [ -n "${PAIRO_DATA_HOME:-}" ]; then
  DATA_HOME=$PAIRO_DATA_HOME
elif [ -n "${XDG_DATA_HOME:-}" ]; then
  DATA_HOME=$XDG_DATA_HOME/pairo
else
  DATA_HOME=$HOME/.local/share/pairo
fi
BIN_HOME=$HOME/.local/bin
API_URL="https://api.github.com/repos/$REPOSITORY/releases/latest"
TEMP_ROOT=${TMPDIR:-/tmp}/pairo-install-$$
mkdir -p "$TEMP_ROOT"
chmod 700 "$TEMP_ROOT"
cleanup() { rm -rf "$TEMP_ROOT"; }
trap cleanup EXIT HUP INT TERM

fetch() {
  URL=$1
  case "$URL" in https://*) ;; *) echo "Refusing a non-HTTPS release URL." >&2; exit 1 ;; esac
  curl --proto '=https' --tlsv1.2 -fsSL -H 'Accept: application/vnd.github+json' -H 'User-Agent: pairo-installer' "$URL" -o "$2"
}

fetch "$API_URL" "$TEMP_ROOT/release-api.json"
ASSET_FIELDS=$(node - "$TEMP_ROOT/release-api.json" <<'NODE'
const fs=require("node:fs");
const doc=JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
if(doc.draft || typeof doc.tag_name!=="string" || !Array.isArray(doc.assets)) throw new Error("No published Pairo release was found.");
const version=doc.tag_name.replace(/^v/,"");
if(!/^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?$/.test(version)) throw new Error("The latest release tag is not a valid Pairo version.");
function asset(name) {
  const found=doc.assets.filter(x=>x.name===name);
  if(found.length!==1 || typeof found[0].browser_download_url!=="string") throw new Error("Release is missing "+name);
  const url=new URL(found[0].browser_download_url);
  if(url.protocol!=="https:" || url.username || url.password) throw new Error("Release assets must use HTTPS.");
  return url.toString();
}
const values=[version,asset("release.json"),asset("SHA512SUMS"),asset("pairo-"+version+".tgz")];
process.stdout.write(values.map(v=>Buffer.from(v).toString("base64")).join(" "));
NODE
)
set -- $ASSET_FIELDS
decode64() {
  if base64 --help 2>&1 | grep -q -- '-d'; then printf '%s' "$1" | base64 -d; else printf '%s' "$1" | base64 -D; fi
}
VERSION=$(decode64 "$1")
RELEASE_MANIFEST_URL=$(decode64 "$2")
SUMS_URL=$(decode64 "$3")
ARCHIVE_URL=$(decode64 "$4")
case "$ARCHIVE_URL" in https://*) ;; *) echo "Invalid archive URL." >&2; exit 1 ;; esac

fetch "$RELEASE_MANIFEST_URL" "$TEMP_ROOT/release.json"
fetch "$SUMS_URL" "$TEMP_ROOT/SHA512SUMS"
fetch "$ARCHIVE_URL" "$TEMP_ROOT/pairo.tgz"

read -r ARCHIVE_NAME EXPECTED_SHA512 NODE_ENGINE <<EOF
$(node - "$TEMP_ROOT/release.json" "$VERSION" <<'NODE'
const fs=require("node:fs");
const m=JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
const version=process.argv[3];
if(m.schemaVersion!==1 || m.packageName!=="pairo" || m.version!==version ||
   m.archive!=="pairo-"+version+".tgz" || !/^[a-f0-9]{128}$/.test(m.sha512) ||
   typeof m.nodeEngine!=="string") throw new Error("Release manifest is invalid.");
process.stdout.write([m.archive,m.sha512,m.nodeEngine].join(" "));
NODE
)
EOF

if ! printf '%s\n' "$NODE_ENGINE" | grep -Eq '^(>=|\^|~)?26\.4\.0$'; then
  echo "Release requires an unsupported Node.js engine: $NODE_ENGINE" >&2
  exit 1
fi
ACTUAL_SHA512=
if command -v sha512sum >/dev/null 2>&1; then
  ACTUAL_SHA512=$(sha512sum "$TEMP_ROOT/pairo.tgz" | awk '{print $1}')
else
  ACTUAL_SHA512=$(shasum -a 512 "$TEMP_ROOT/pairo.tgz" | awk '{print $1}')
fi
SUMS_SHA512=$(awk -v name="$ARCHIVE_NAME" '$2==name || $2=="*"name {print $1}' "$TEMP_ROOT/SHA512SUMS")
if [ "$ACTUAL_SHA512" != "$EXPECTED_SHA512" ] || [ "$SUMS_SHA512" != "$EXPECTED_SHA512" ]; then
  echo "Pairo release SHA-512 verification failed. Nothing was installed." >&2
  exit 1
fi

tar -tzf "$TEMP_ROOT/pairo.tgz" | node -e '
let input=""; process.stdin.on("data",c=>input+=c); process.stdin.on("end",()=>{
  const entries=input.trim().split(/\r?\n/);
  if(!entries.length) throw new Error("Release archive is empty.");
  for(const raw of entries) {
    const name=raw.replace(/\/$/,"");
    if(!name.startsWith("package/") || name.startsWith("/") || name.includes("\\") ||
       name.split("/").some(part=>part===".." || part===".")) throw new Error("Unsafe archive path: "+raw);
  }
});
'

if [ -e "$DATA_HOME/active.json" ]; then
  echo "An existing managed Pairo installation was found. Use 'pairo update' instead of reinstalling." >&2
  exit 1
fi

mkdir -p "$TEMP_ROOT/extract" "$DATA_HOME/versions" "$DATA_HOME/bin" "$BIN_HOME"
chmod 700 "$DATA_HOME" "$DATA_HOME/versions" "$DATA_HOME/bin"
tar --no-same-owner --no-same-permissions -xzf "$TEMP_ROOT/pairo.tgz" -C "$TEMP_ROOT/extract"
PACKAGE_DIR=$TEMP_ROOT/extract/package
node - "$PACKAGE_DIR/package.json" "$VERSION" <<'NODE'
const fs=require("node:fs");
const p=JSON.parse(fs.readFileSync(process.argv[2],"utf8"));
if(p.name!=="pairo" || p.version!==process.argv[3] || p.private===true ||
   p.engines?.node!==">=26.4.0" || p.bin?.pairo!=="./bin/pairo.cjs") {
  throw new Error("The verified archive does not contain the expected Pairo package.");
}
NODE
npm install --prefix "$PACKAGE_DIR" --omit=dev --ignore-scripts --no-audit --no-fund
mv "$PACKAGE_DIR" "$DATA_HOME/versions/$VERSION"
cp "$DATA_HOME/versions/$VERSION/bin/pairo.cjs" "$DATA_HOME/bin/pairo.cjs"
chmod 600 "$DATA_HOME/bin/pairo.cjs"
printf '{"version":1,"activeVersion":"%s","updatedAt":"%s"}\n' "$VERSION" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" > "$DATA_HOME/active.json.tmp"
chmod 600 "$DATA_HOME/active.json.tmp"
mv "$DATA_HOME/active.json.tmp" "$DATA_HOME/active.json"

cat > "$BIN_HOME/pairo" <<'WRAPPER'
#!/usr/bin/env sh
set -eu
if [ -z "${PAIRO_DATA_HOME:-}" ]; then
  if [ -n "${XDG_DATA_HOME:-}" ]; then PAIRO_DATA_HOME=$XDG_DATA_HOME/pairo
  else PAIRO_DATA_HOME=$HOME/.local/share/pairo
  fi
fi
export PAIRO_DATA_HOME
exec node --experimental-ffi "$PAIRO_DATA_HOME/bin/pairo.cjs" "$@"
WRAPPER
chmod 755 "$BIN_HOME/pairo"

echo "Pairo $VERSION installed successfully."
echo "The UACP settings and OS Secret Store were not modified."
case ":$PATH:" in
  *":$BIN_HOME:"*) echo "Run: pairo --help" ;;
  *) echo "Add $BIN_HOME to PATH, then run: pairo --help" ;;
esac

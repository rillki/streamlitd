#!/usr/bin/env bash
# Runs D unit tests (incl. headless AppTest suites) and Playwright end-to-end tests.
set -uo pipefail
cd "$(dirname "$0")"
DC="${DC:-ldc2}"
log="$(mktemp)"
trap 'rm -f "$log"' EXIT

echo "== dub test =="
dub test --compiler="$DC" >"$log" 2>&1
status=$?
{ grep -E "^(source|tests)/|Error|Assertion|modules passed|failed" "$log" | grep -v Deprecation || true; } | tail -20
if [ $status -ne 0 ]; then
	echo "dub test failed (exit $status)"
	exit $status
fi

echo "== unit tests of the larger examples =="
for ex in helpdesk planning todo gantt monitor; do
	( cd "examples/$ex" && dub test --compiler="$DC" -q ) >"$log" 2>&1 || { grep -E "Error|Assertion|FAILED" "$log" | grep -v Deprecation | tail -20; echo "examples/$ex: dub test failed"; exit 1; }
	echo "ok: examples/$ex"
done

echo "== default build: no opt-in libraries, only the icons used =="
( cd tests/default-build && dub build --compiler="$DC" -q ) || { echo "default-build failed"; exit 1; }
# the last marker: the path of :material/hourglass_empty:, an icon the app does not use
for marker in SwaggerUIBundle "plotly.js v" "Leaflet 1." "M308-140h344v-127q0-72-50-121.5T480-438q"; do
	if grep -a -q -- "$marker" tests/default-build/default-build; then
		echo "'$marker' is embedded in a build that does not ask for it"
		exit 1
	fi
done
# :material/factory: (icon! in the app) is
grep -a -q -- "M140-80q-24.75 0-42.37-17.63Q80-115.25 80-140v-381" tests/default-build/default-build || { echo "icon! did not embed :material/factory:"; exit 1; }
echo "ok: no Swagger UI, Plotly, Leaflet or unused icons; the icon! icon is in"
( cd tests/default-build && dub test --compiler="$DC" -q ) >"$log" 2>&1 || { grep -E "Error|Assertion|FAILED" "$log" | grep -v Deprecation | tail -20; echo "tests/default-build: dub test failed"; exit 1; }
echo "ok: plotlyChart and map without their build options show an error and the app runs on"

echo "== doc snippets =="
DC="$DC" python3 tools/check_doc_snippets.py || exit 1

echo "== e2e (Playwright) =="
( cd tests/e2e && { [ -d node_modules ] || npm install; } && DC="$DC" npx playwright test ) || exit 1

if [ "${LOAD:-1}" != "0" ]; then
	echo "== load test (many sessions at once; LOAD=0 skips it) =="
	( cd tests/load && dub build --compiler="$DC" -q ) || { echo "load test app build failed"; exit 1; }
	node tests/load/load.mjs --sessions 100 --threads 2 2>&1 | grep -v -e "FD [0-9]" -e "leaking eventcore" -e "EventCoreLeakTrace" -e "tasks running at exit"
	[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1
fi

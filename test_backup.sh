#!/usr/bin/env bash
# Tests for backup.sh (plain bash, no extra tools).
# Usage: ./test_backup.sh [path/to/backup.sh]
# Exit code is 0 only if every test passes.

SCRIPT=$(realpath "${1:-./backup.sh}")
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

pass=0; fail=0; skipped=0

ok()   { printf 'PASS  %s\n' "$1"; pass=$((pass + 1)); }
bad()  { printf 'FAIL  %s\n' "$1"; fail=$((fail + 1)); }
skip() { printf 'SKIP  %s\n' "$1"; skipped=$((skipped + 1)); }

# assert_eq <description> <expected> <actual>
assert_eq() {
	if [[ "$2" == "$3" ]]; then ok "$1"; else bad "$1 (expected '$2', got '$3')"; fi
}

# assert_contains <description> <text> <needle>
assert_contains() {
	if [[ "$2" == *"$3"* ]]; then ok "$1"; else bad "$1 (no '$3' in: $2)"; fi
}

# count_backups <folder>: how many backup_*.tar.gz files are in it
count_backups() {
	( shopt -s nullglob; f=("$1"/backup_*.tar.gz); echo "${#f[@]}" )
}

# new_case: fresh src/ (with one file) and dst/ in a private folder
new_case() {
	CASE=$(mktemp -d -p "$TMP")
	mkdir "$CASE/src" "$CASE/dst"
	echo hello > "$CASE/src/a.txt"
}

# run <args...>: runs the script, fills CODE, OUT (stdout+stderr) and ERR (stderr only)
run() {
	OUT=$("$SCRIPT" "$@" 2>&1); CODE=$?
	ERR=$("$SCRIPT" "$@" 2>&1 >/dev/null)
}

# fake_backups <folder> <n>: n old fake archives with sortable names (year 2020)
fake_backups() {
	local i
	for ((i = 1; i <= $2; i++)); do
		touch "$1/backup_2020-01-01_00-00-0$i.tar.gz"
	done
}

is_root() { [[ $EUID -eq 0 ]]; }

# ---------------------------------------------------------------- arguments

echo "== argument validation =="

new_case
run
assert_eq "no arguments -> exit 1" 1 "$CODE"
assert_contains "no arguments -> usage message" "$OUT" "Usage"

run "$CASE/src" "$CASE/dst"
assert_eq "two arguments -> exit 1" 1 "$CODE"

run "$CASE/src" "$CASE/dst" 3 4
assert_eq "four arguments -> exit 1" 1 "$CODE"

for bad_count in 0 abc -3 1.5 007 ""; do
	run "$CASE/src" "$CASE/dst" "$bad_count"
	assert_eq "count '$bad_count' rejected -> exit 1" 1 "$CODE"
done
assert_eq "rejected counts create no archive" 0 "$(count_backups "$CASE/dst")"

# ------------------------------------------------------------ folder checks

echo "== folder checks =="

new_case
run "$CASE/nema" "$CASE/dst" 3
assert_eq "missing source -> exit 1" 1 "$CODE"
assert_contains "missing source -> message" "$OUT" "source does not exist"
assert_contains "missing source -> message goes to stderr" "$ERR" "source does not exist"
assert_eq "missing source -> no archive" 0 "$(count_backups "$CASE/dst")"

new_case
run "$CASE/src" "$CASE/nema" 3
assert_eq "missing destination -> exit 1" 1 "$CODE"
assert_contains "missing destination -> message" "$OUT" "destination does not exist"

new_case
run "$CASE/src/a.txt" "$CASE/dst" 3
assert_eq "source is a file, not a folder -> exit 1" 1 "$CODE"

new_case
run "$CASE/src" "$CASE/src/a.txt" 3
assert_eq "destination is a file, not a folder -> exit 1" 1 "$CODE"

new_case
if is_root; then
	skip "read-only destination (root ignores permissions, run as normal user)"
else
	chmod 555 "$CASE/dst"
	run "$CASE/src" "$CASE/dst" 3
	assert_eq "read-only destination -> exit 1" 1 "$CODE"
	assert_contains "read-only destination -> message" "$OUT" "not writable"
	chmod 755 "$CASE/dst"
fi

# ---------------------------------------------------------------- happy path

echo "== successful backup =="

new_case
run "$CASE/src" "$CASE/dst" 3
assert_eq "valid run -> exit 0" 0 "$CODE"
assert_eq "valid run -> exactly one archive" 1 "$(count_backups "$CASE/dst")"

archive=$(ls "$CASE"/dst/backup_*.tar.gz)
if tar -tzf "$archive" > /dev/null 2>&1; then ok "archive is a valid tar.gz"; else bad "archive is a valid tar.gz"; fi
assert_contains "archive contains the source file" "$(tar -tzf "$archive")" "a.txt"

log=$(cat "$CASE/dst/backup.log" 2>/dev/null)
assert_contains "log has the new file name" "$log" "New backup file: backup_"
assert_contains "log has the size" "$log" "Size:"

# a second entry must start on its own line (no missing newline at the end)
sleep 1
run "$CASE/src" "$CASE/dst" 3
bad_lines=$(grep -c 'Size: .*New backup file' "$CASE/dst/backup.log")
assert_eq "log lines are not glued together" 0 "$bad_lines"

# ------------------------------------------------------------------ rotation

echo "== rotation =="

new_case
fake_backups "$CASE/dst" 5
run "$CASE/src" "$CASE/dst" 2
assert_eq "5 old + 1 new, keep 2 -> 2 left" 2 "$(count_backups "$CASE/dst")"
if [[ ! -e "$CASE/dst/backup_2020-01-01_00-00-01.tar.gz" ]]; then ok "oldest archive deleted"; else bad "oldest archive deleted"; fi
if [[ -e "$CASE/dst/backup_2020-01-01_00-00-05.tar.gz" ]]; then ok "newest old archive kept"; else bad "newest old archive kept"; fi
assert_contains "log lists deleted files" "$(cat "$CASE/dst/backup.log")" "Deleted:"

new_case
fake_backups "$CASE/dst" 3
run "$CASE/src" "$CASE/dst" 1
assert_eq "keep 1 -> only 1 left" 1 "$(count_backups "$CASE/dst")"
if [[ -z "$(ls "$CASE"/dst/backup_2020* 2>/dev/null)" ]]; then ok "keep 1 -> the survivor is the new archive"; else bad "keep 1 -> the survivor is the new archive"; fi

new_case
fake_backups "$CASE/dst" 2
run "$CASE/src" "$CASE/dst" 5
assert_eq "fewer archives than keep -> nothing deleted" 3 "$(count_backups "$CASE/dst")"

new_case
touch "$CASE/dst/notes.txt" "$CASE/dst/backup.log"
fake_backups "$CASE/dst" 3
run "$CASE/src" "$CASE/dst" 1
if [[ -e "$CASE/dst/notes.txt" ]]; then ok "rotation does not touch other files"; else bad "rotation does not touch other files"; fi

# ------------------------------------------------------------ odd file names

echo "== names with spaces =="

CASE=$(mktemp -d -p "$TMP")
mkdir "$CASE/my src" "$CASE/my dst"
echo hello > "$CASE/my src/a.txt"
run "$CASE/my src" "$CASE/my dst" 2
assert_eq "spaces in folder names -> exit 0" 0 "$CODE"
assert_eq "spaces in folder names -> archive created" 1 "$(count_backups "$CASE/my dst")"

# ------------------------------------------------------------- tar failure

echo "== tar failure =="

new_case
if is_root; then
	skip "tar failure (root can read everything, run as normal user)"
else
	echo secret > "$CASE/src/b.txt"
	chmod 000 "$CASE/src/b.txt"
	fake_backups "$CASE/dst" 1
	run "$CASE/src" "$CASE/dst" 1
	assert_eq "unreadable file in source -> exit 1" 1 "$CODE"
	assert_contains "unreadable file -> error message" "$OUT" "Error in tar"
	assert_eq "failed tar leaves no broken archive and rotation did not run" 1 "$(count_backups "$CASE/dst")"
	if [[ -e "$CASE/dst/backup_2020-01-01_00-00-01.tar.gz" ]]; then ok "old good backup survives a failed run"; else bad "old good backup survives a failed run"; fi
	chmod 644 "$CASE/src/b.txt"
fi

# ------------------------------------------------------------------ Ctrl+C

echo "== Ctrl+C during tar =="

new_case
# random data compresses slowly, so tar runs long enough to interrupt
head -c 150M /dev/urandom > "$CASE/src/big.bin"

set -m                                  # own process group, and SIGINT is not ignored
"$SCRIPT" "$CASE/src" "$CASE/dst" 3 > /dev/null 2>&1 &
pid=$!

# wait until tar has started writing the archive
for _ in $(seq 1 200); do
	[[ -n "$(ls "$CASE/dst" 2>/dev/null)" ]] && break
	sleep 0.05
done
kill -INT -- "-$pid" 2>/dev/null        # whole group, like a real Ctrl+C
wait "$pid"; CODE=$?
set +m

assert_eq "Ctrl+C -> exit code 130" 130 "$CODE"
assert_eq "Ctrl+C -> unfinished archive removed" 0 "$(count_backups "$CASE/dst")"
assert_contains "Ctrl+C -> log says interrupted" "$(cat "$CASE/dst/backup.log" 2>/dev/null)" "interrupted"

# ------------------------------------------- not implemented yet (opt-in)
# Reviewer suggestions. Run with: RUN_TODO=1 ./test_backup.sh
# They are expected to FAIL until you implement the change.

if [[ -n "$RUN_TODO" ]]; then
	echo "== TODO: reviewer suggestions =="

	# destination inside source would put old backups into the new archive
	new_case
	mkdir "$CASE/src/backups"
	run "$CASE/src" "$CASE/src/backups" 3
	if [[ $CODE -ne 0 ]]; then ok "destination inside source is rejected"; else bad "destination inside source is rejected"; fi

	# similar name must NOT count as 'inside' (src2 is not inside src)
	new_case
	mkdir "$CASE/src2"
	run "$CASE/src" "$CASE/src2" 3
	assert_eq "sibling folder with similar name is allowed" 0 "$CODE"

	# while tar is running, nothing should match backup_*.tar.gz yet (temp name + mv)
	new_case
	head -c 150M /dev/urandom > "$CASE/src/big.bin"
	set -m
	"$SCRIPT" "$CASE/src" "$CASE/dst" 3 > /dev/null 2>&1 &
	pid=$!
	for _ in $(seq 1 200); do
		[[ -n "$(ls "$CASE/dst" 2>/dev/null)" ]] && break
		sleep 0.05
	done
	during=$(count_backups "$CASE/dst")
	kill -KILL -- "-$pid" 2>/dev/null   # SIGKILL: trap cannot catch it
	wait "$pid" 2>/dev/null
	set +m
	assert_eq "partial archive during tar has no final name" 0 "$during"
	assert_eq "kill -9 leaves no fake backup behind" 0 "$(count_backups "$CASE/dst")"
fi

# ---------------------------------------------------------------- summary

echo
printf 'Passed: %d   Failed: %d   Skipped: %d\n' "$pass" "$fail" "$skipped"
(( fail == 0 ))

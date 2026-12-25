#!/usr/bin/env bash
set -euo pipefail

: "${DROID_UID:=2147400000}"
: "${DROID_GID:=2147400000}"
: "${PACKAGE_NAME:=com.termux.nix}"
: "${APP_FILES:=/data/data/${PACKAGE_NAME}/files}"
: "${INSTALLATION_DIR:=${APP_FILES}/usr}"

NIX_BUILD=(nix build --no-link --print-out-paths --impure)
BASH_BIN=$(${NIX_BUILD[@]} .#pkgsStatic.bash.out)/bin/bash
BSDTAR_BIN=$(${NIX_BUILD[@]} .#libarchive.out)/bin/bsdtar
SED_BIN=$(${NIX_BUILD[@]} .#pkgsStatic.gnused.out)/bin/sed
BWRAP_BIN=$(${NIX_BUILD[@]} .#bubblewrap.out)/bin/bwrap
PROCPS=$(${NIX_BUILD[@]} .#pkgsStatic.procps.out)
COREUTILS=$(${NIX_BUILD[@]} .#pkgsStatic.coreutils.out)
BOOTSTRAP_ZIP=$(find "$(${NIX_BUILD[@]} .#bootstrap-zip)" -maxdepth 1 -name "*.zip" -type f 2>/dev/null | head -n1)

WORKSPACE=$(mktemp --directory --tmpdir android-sim.XXXXXXXXXX)
LOGIN_PID=
trap 'echo "[LOG] Cleaning up workspace: ${WORKSPACE}"; exec 3>&- 2>/dev/null || true; [[ -n "${LOGIN_PID}" ]] && kill "${LOGIN_PID}" 2>/dev/null || true; sudo rm -rf "${WORKSPACE}"' EXIT

echo "[LOG] Creating simulated Android directory structure"
mkdir --parents "${WORKSPACE}/system/bin" \
	"${WORKSPACE}/system/etc" \
	"${WORKSPACE}/system/lib" \
	"${WORKSPACE}/system/lib64" \
	"${WORKSPACE}/system/usr" \
	"${WORKSPACE}/data/local/tmp" \
	"${WORKSPACE}${APP_FILES}/home"

chmod --recursive 0755 "${WORKSPACE}"
chmod 1777 "${WORKSPACE}/data/local/tmp"

cp --force --dereference "${BASH_BIN}" "${WORKSPACE}/system/bin/sh"
cp --force --dereference "${BASH_BIN}" "${WORKSPACE}/system/bin/bash"
chmod +x "${WORKSPACE}/system/bin/sh" "${WORKSPACE}/system/bin/bash"
cp --force --dereference "${SED_BIN}" "${WORKSPACE}/system/bin/sed"
chmod +x "${WORKSPACE}/system/bin/sed"

for cmd in env ls cat mv rm cp mkdir chmod chown ln id whoami pwd stat tail head dirname basename readlink true false printenv; do
	cp --force --dereference "${COREUTILS}/bin/${cmd}" "${WORKSPACE}/system/bin/${cmd}"
	chmod +x "${WORKSPACE}/system/bin/${cmd}"
done

cp --force --dereference "${PROCPS}/bin/ps" "${WORKSPACE}/system/bin/ps"
chmod +x "${WORKSPACE}/system/bin/ps"
cp --force --dereference "${PROCPS}/bin/pgrep" "${WORKSPACE}/system/bin/pgrep"
chmod +x "${WORKSPACE}/system/bin/pgrep"

cat >"${WORKSPACE}/system/etc/passwd" <<EOF
root:x:0:0:root:${INSTALLATION_DIR}/root:/system/bin/sh
nix-on-droid:x:${DROID_UID}:${DROID_GID}:nix-on-droid:${APP_FILES}/home:/system/bin/sh
EOF
echo "nix-on-droid:x:${DROID_GID}:" >"${WORKSPACE}/system/etc/group"

echo "[LOG] Extracting bootstrap archive"
mkdir --parents "${WORKSPACE}${INSTALLATION_DIR}/"
"${BSDTAR_BIN}" -xf "${BOOTSTRAP_ZIP}" -C "${WORKSPACE}${INSTALLATION_DIR}/" --no-same-permissions --no-same-owner
sudo chattr -i -R "${WORKSPACE}${INSTALLATION_DIR}"
chmod --recursive u+w "${WORKSPACE}${INSTALLATION_DIR}"

cp --recursive ${WORKSPACE}/system/etc ${WORKSPACE}/etc

NIX_CONF_DIR="${WORKSPACE}${APP_FILES}/home/.config/nix"
mkdir --parents "${NIX_CONF_DIR}"
cat >"${NIX_CONF_DIR}/nix.conf" <<EOF
access-tokens = github.com=${GITHUB_TOKEN:-}
build-users-group =
sandbox = false
allow-unsafe-native-code-during-evaluation = true
experimental-features = nix-command flakes
max-jobs = 1
cores = 1
EOF

sudo chown --recursive 0:0 "${WORKSPACE}${INSTALLATION_DIR}"
sudo chown --recursive 0:0 "${WORKSPACE}/data"

BWRAP_CMD=(sudo "${BWRAP_BIN}" --unshare-pid --unshare-ipc --unshare-uts --unshare-cgroup --unshare-user --uid "${DROID_UID}" --gid "${DROID_GID}" --hostname android-sim)

echo "[LOG] Preparing Android bwrap sandbox launcher"
launch_login() {
	"${BWRAP_CMD[@]}" \
		--tmpfs /storage \
		--tmpfs /vendor \
		--tmpfs /mnt \
		--bind "${WORKSPACE}/system" /system \
		--bind "${WORKSPACE}/data" /data \
		--bind "${WORKSPACE}/etc" /etc \
		--proc /proc \
		--dev /dev \
		--setenv PATH "/system/bin:/system/xbin:/data/local/bin:${INSTALLATION_DIR}/bin" \
		--setenv ANDROID_DATA "/data" \
		--setenv ANDROID_ROOT "/system" \
		--setenv ANDROID_VERSION "14" \
		--setenv ANDROID_SDK "34" \
		--setenv ANDROID_ART_ROOT "/system/bin/art" \
		--setenv ANDROID_I18N_ROOT "/system/usr" \
		--setenv ANDROID_RUNTIME_ROOT "/system" \
		--setenv ANDROID_TZDATA_ROOT "/system/usr/share/zoneinfo" \
		--setenv HOME "${APP_FILES}/home" \
		--setenv USER "nix-on-droid" \
		--setenv TERM "xterm-256color" \
		--setenv TMPDIR "${INSTALLATION_DIR}/tmp" \
		--setenv TEMP "${INSTALLATION_DIR}/tmp" \
		--setenv EXTERNAL_STORAGE "/sdcard" \
		--setenv ANDROID_ASSETS "assets" \
		--setenv ANDROID_PRIVATE "/data/data/${PACKAGE_NAME}" \
		--setenv LD_LIBRARY_PATH "/system/lib64:/system/lib" \
		--setenv LANG "C" \
		--setenv LC_ALL "C" \
		--setenv PROOT_NO_SECCOMP "1" \
		--setenv ARM64EMU_PATHFAST_VERIFY "1" \
		--setenv ARM64EMU_NATIVE_NO_FALLBACK "1" \
		--setenv ARM64EMU_NATIVE_DEBUG "1" \
		--setenv TERMUX_VERSION "0.118.0" \
		--setenv TERMUX_APP_PACKAGE "${PACKAGE_NAME}" \
		--setenv TERMUX_PREFIX "${INSTALLATION_DIR}" \
		--setenv TERMUX_HOME "${APP_FILES}/home" \
		--setenv PREFIX "${INSTALLATION_DIR}" \
		--setenv ANDROID_DATA_ROOT "/data" \
		--setenv ANDROID_CACHE "/data/data/${PACKAGE_NAME}/cache" \
		--setenv ANDROID_SOCKET "unix" \
		--setenv INITIAL_SETUP "$1" \
		/system/bin/sh -c "
        set -euo pipefail
        cd ${INSTALLATION_DIR}
        if [[ \$INITIAL_SETUP == 1 ]]; then
            EXEC_TXT=\"${INSTALLATION_DIR}/EXECUTABLES.txt\"
            echo \"[LOG] Restoring executable permissions configured in \$EXEC_TXT\"
            while IFS= read -r p || [[ -n \"\$p\" ]]; do
                [[ -z \"\$p\" ]] && continue
                t=\"${INSTALLATION_DIR}/\${p#/}\"
                [[ -e \"\$t\" ]] && chmod 0755 \"\$t\"
            done <\"\$EXEC_TXT\"

            SYM_TXT=\"${INSTALLATION_DIR}/SYMLINKS.txt\"
            echo \"[LOG] Restoring symlinks from \$SYM_TXT\"
            while IFS= read -r l || [[ -n \"\$l\" ]]; do
                [[ -z \"\$l\" ]] && continue
                tgt=\"\${l%←*}\"
                lnk=\"\${l#*←}\"
                abs_lnk=\"${INSTALLATION_DIR}/\${lnk#/}\"
                mkdir --parents \"\$(dirname \"\$abs_lnk\")\"
                rm --force \"\$abs_lnk\"
                ln --symbolic --force \"\$tgt\" \"\$abs_lnk\"
            done <\"\$SYM_TXT\"

            chmod 0555 /
        else
            echo \"[LOG] Starting login shell\"
        fi
        ${INSTALLATION_DIR}/bin/login
    "
}

LOGIN_LOG="${WORKSPACE}/login.log"
LOGIN_INPUT="${WORKSPACE}/login.in"

start_login() {
	rm --force "${LOGIN_INPUT}"
	mkfifo "${LOGIN_INPUT}"
	: >"${LOGIN_LOG}"
	launch_login "$1" <"${LOGIN_INPUT}" >"${LOGIN_LOG}" 2>&1 &
	LOGIN_PID=$!
	exec 3>"${LOGIN_INPUT}"
	echo "[LOG] Login session started"
}

wait_for() {
	local EXPECTED=$1
	local TIMEOUT=${2:-50}
	local START=$(date +%s)
	local NOW
	local REMAINING

	while :; do
		if grep --quiet --fixed-strings "${EXPECTED}" "${LOGIN_LOG}"; then
			echo "[LOG] Found: ${EXPECTED}"
			return 0
		fi
		NOW=$(date +%s)
		REMAINING=$((TIMEOUT - NOW + START))
		if ((REMAINING <= 0)); then
			echo "[LOG] Timed out waiting for '${EXPECTED}' after ${TIMEOUT}s" >&2
			cat "${LOGIN_LOG}"
			return 1
		fi
		echo "[LOG] Waiting for '${EXPECTED}': ${REMAINING}s..."
		sleep 1
	done
}

run_cmd() {
	local COMMAND=$1
	local WAIT=${2:-1}
	echo "[LOG] Running: ${COMMAND}"
	printf '%s\n' "${COMMAND}" >&3
	sleep "${WAIT}"
}

stop_login() {
	local STATUS=0
	exec 3>&-
	wait "${LOGIN_PID}" || STATUS=$?
	LOGIN_PID=
	cat "${LOGIN_LOG}"
	return "${STATUS}"
}

echo "[LOG] Running stage"
start_login 1
wait_for "[LOG] Restoring symlinks" 36
run_cmd "nix --extra-experimental-features nix-command --extra-experimental-features flakes flake new ~/.config/nix-on-droid/template --template github:kyehn/nix-on-droid"
wait_for "template/nix-on-droid.nix" 36
run_cmd "nix --extra-experimental-features nix-command --extra-experimental-features flakes run nixpkgs#nixos-rebuild -- switch --flake ~/.config/nix-on-droid/template#default --impure --accept-flake-config --show-trace --use-substitutes"
wait_for "The new configuration is" 420
sleep 3
stop_login

echo "[LOG] Running post-restart stage"
start_login 0
wait_for "[LOG] Starting login shell" 36
run_cmd "nix shell nixpkgs#fastfetch-unwrapped --command fastfetch"
wait_for "Terminal" 90
run_cmd "nix build --print-out-paths --impure nixpkgs#hello-go --rebuild && ./result/bin/hello-go"
wait_for "Hello, world!" 150
stop_login

echo "[LOG] test success"

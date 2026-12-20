#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROFILE_DIR="$SCRIPT_DIR/serial_modem_k230"

# The legacy profile is kept for the existing no-sysbuild firmware. The app-dfu
# profile is the signed XDFU path. The maintenance-unsigned profile is a
# separate development/repair path with B0. development-ab uses MCUboot
# directly with the upstream no-B0 memory map and a manual TEST confirmation.
PROFILE="${PROFILE:-legacy}"
case "$PROFILE" in
	legacy|app-dfu|maintenance-unsigned|development-ab) ;;
	*) echo "unsupported PROFILE: $PROFILE (use legacy, app-dfu, maintenance-unsigned or development-ab)" >&2; exit 2 ;;
esac

NCS_ROOT="${NCS_ROOT:-$SCRIPT_DIR/ncs/v3.4.0}"
UPSTREAM_SRC="${UPSTREAM_SRC:-$SCRIPT_DIR/third_party/ncs-serial-modem}"
WORK_SRC="${WORK_SRC:-}"
SYSBUILD="${SYSBUILD:-0}"
BUILD_DIR="${BUILD_DIR:-}"
BOARD="${BOARD:-nrf9151dk/nrf9151/ns}"
if [[ "$PROFILE" == "app-dfu" || "$PROFILE" == "maintenance-unsigned" || "$PROFILE" == "development-ab" ]]; then
	if [[ "$SYSBUILD" != "1" ]]; then
		echo "PROFILE=$PROFILE requires SYSBUILD=1" >&2
		exit 2
	fi
	if [[ "$PROFILE" == "app-dfu" ]]; then
		CONF="${CONF:-$PROFILE_DIR/k230_serial_modem_app_dfu.conf}"
		OVERLAY="${OVERLAY:-$PROFILE_DIR/k230_serial_modem_app_dfu.overlay}"
		SYSBUILD_CONF="${SYSBUILD_CONF:-$PROFILE_DIR/sysbuild_app_dfu.conf}"
		MCUBOOT_CONF="${MCUBOOT_CONF:-$PROFILE_DIR/mcuboot_app_dfu.conf}"
	elif [[ "$PROFILE" == "maintenance-unsigned" ]]; then
		CONF="${CONF:-$PROFILE_DIR/k230_serial_modem_maintenance_unsigned.conf}"
		OVERLAY="${OVERLAY:-$PROFILE_DIR/k230_serial_modem_maintenance_unsigned.overlay}"
		SYSBUILD_CONF="${SYSBUILD_CONF:-$PROFILE_DIR/sysbuild_maintenance_unsigned.conf}"
		MCUBOOT_CONF="${MCUBOOT_CONF:-$PROFILE_DIR/mcuboot_maintenance_unsigned.conf}"
	else
		APP_VARIANT="${APP_VARIANT:-A}"
		RELEASE_CANDIDATE="${RELEASE_CANDIDATE:-0}"
		if [[ "$RELEASE_CANDIDATE" != "0" && "$RELEASE_CANDIDATE" != "1" ]]; then
			echo "RELEASE_CANDIDATE must be 0 or 1" >&2
			exit 2
		fi
		case "$APP_VARIANT" in
			A) APP_MCUBOOT_VERSION="${APP_MCUBOOT_VERSION:-2.0.0+6}" ;;
			B) APP_MCUBOOT_VERSION="${APP_MCUBOOT_VERSION:-2.0.1+7}" ;;
			*) echo "APP_VARIANT must be A or B" >&2; exit 2 ;;
		esac
		if [[ ! "$APP_MCUBOOT_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+\+([1-9][0-9]*)$ ]]; then
			echo "Expected APP_MCUBOOT_VERSION=major.minor.revision+counter" >&2
			exit 2
		fi
		app_counter="${BASH_REMATCH[1]}"
		WORK_SRC="${WORK_SRC:-$SCRIPT_DIR/work/serial_modem_dev_$APP_VARIANT}"
		BUILD_DIR="${BUILD_DIR:-$SCRIPT_DIR/build/serial_modem_dev_$APP_VARIANT}"
		CONF="$PROFILE_DIR/k230_serial_modem_app_dfu.conf"
		RELEASE_CONF=""
		if [[ "$RELEASE_CANDIDATE" == "1" ]]; then
			RELEASE_CONF="$PROFILE_DIR/k230_serial_modem_release_candidate.conf"
		fi
		OVERLAY="$PROFILE_DIR/k230_serial_modem_app_dfu.overlay;$WORK_SRC/app/disable-b0.overlay"
		SYSBUILD_CONF="$PROFILE_DIR/sysbuild_development_ab.conf"
		MCUBOOT_CONF="$PROFILE_DIR/mcuboot_development_ab.conf"
	fi
	if [[ "$PROFILE" == "app-dfu" ]]; then
		WORK_SRC="${WORK_SRC:-/mnt/code-server/external/work/tmp/k230/scratch/t-display-k230-nrf9151/item202-nrf9151-fw-phase1/serial_modem_src}"
		BUILD_DIR="${BUILD_DIR:-/mnt/code-server/external/work/tmp/k230/build/t-display-k230-nrf9151/item202-nrf9151-fw-phase1/sysbuild}"
	elif [[ "$PROFILE" == "maintenance-unsigned" ]]; then
		WORK_SRC="${WORK_SRC:-/mnt/code-server/external/work/tmp/k230/scratch/t-display-k230-nrf9151/item204-nrf9151-unsigned-maintenance/serial_modem_src}"
		BUILD_DIR="${BUILD_DIR:-/mnt/code-server/external/work/tmp/k230/build/t-display-k230-nrf9151/item204-nrf9151-unsigned-maintenance/sysbuild}"
	fi
else
	CONF="${CONF:-$PROFILE_DIR/k230_serial_modem.conf}"
	OVERLAY="${OVERLAY:-$PROFILE_DIR/k230_serial_modem.overlay}"
	SYSBUILD_CONF="${SYSBUILD_CONF:-}"
	MCUBOOT_CONF="${MCUBOOT_CONF:-}"
	WORK_SRC="${WORK_SRC:-$SCRIPT_DIR/work/serial_modem_k230_src}"
	if [[ "$SYSBUILD" == "1" ]]; then
		BUILD_DIR="${BUILD_DIR:-$SCRIPT_DIR/build/serial_modem_k230_sys}"
	else
		BUILD_DIR="${BUILD_DIR:-$SCRIPT_DIR/build/serial_modem_k230}"
	fi
fi
PROVISIONING_CONF="${PROVISIONING_CONF:-$PROFILE_DIR/nrf-device-provisioning.conf}"

APP_MCUBOOT_VERSION="${APP_MCUBOOT_VERSION:-1.0.0+1}"
if [[ "$PROFILE" == "app-dfu" ]]; then
	if [[ -z "${MCUBOOT_KEY:-}" || -z "${NSIB_KEY:-}" ]]; then
		echo "PROFILE=app-dfu requires MCUBOOT_KEY and NSIB_KEY" >&2
		echo "Keys are external inputs and must never be committed." >&2
		exit 2
	fi
	[[ -f "$MCUBOOT_KEY" ]] || { echo "MCUBOOT_KEY does not exist: $MCUBOOT_KEY" >&2; exit 2; }
	[[ -f "$NSIB_KEY" ]] || { echo "NSIB_KEY does not exist: $NSIB_KEY" >&2; exit 2; }
elif [[ "$PROFILE" == "maintenance-unsigned" ]]; then
	if [[ -z "${NSIB_KEY:-}" ]]; then
		echo "PROFILE=maintenance-unsigned requires NSIB_KEY for the signed B0/NSIB stage" >&2
		echo "The application image has no MCUboot signature. Keys are external inputs and must never be committed." >&2
		exit 2
	fi
	[[ -f "$NSIB_KEY" ]] || { echo "NSIB_KEY does not exist: $NSIB_KEY" >&2; exit 2; }
fi

if [[ ! -d "$NCS_ROOT/zephyr" ]]; then
	echo "NCS workspace not found: $NCS_ROOT" >&2
	echo "Install it under this repository with:" >&2
	echo "  nrfutil sdk-manager install --install-dir \"$SCRIPT_DIR/ncs\" v3.4.0" >&2
	echo "or set NCS_ROOT=/path/to/ncs/v3.4.0" >&2
	exit 1
fi

if [[ ! -d "$UPSTREAM_SRC/app" ]]; then
	echo "Serial Modem source not found: $UPSTREAM_SRC/app" >&2
	echo "Initialize the bundled submodule first:" >&2
	echo "  git submodule update --init --recursive third_party/ncs-serial-modem" >&2
	exit 1
fi

if [[ ! -f "$CONF" ]]; then
	echo "Serial Modem config not found: $CONF" >&2
	exit 1
fi

if [[ "$PROFILE" != "development-ab" && ! -f "$PROVISIONING_CONF" ]]; then
	echo "Provisioning config not found: $PROVISIONING_CONF" >&2
	exit 1
fi

if [[ -d "$WORK_SRC" ]]; then
	mv "$WORK_SRC" "${WORK_SRC}.old.$(date +%Y%m%d_%H%M%S)"
fi
mkdir -p "$WORK_SRC"
rsync -a --delete --exclude '.git' "$UPSTREAM_SRC"/ "$WORK_SRC"/

find "$WORK_SRC/app" -type f \( -name '*.c' -o -name '*.h' -o -name 'Kconfig' -o -name 'CMakeLists.txt' -o -name '*.conf' -o -name '*.overlay' \) \
	-exec perl -pi -e 's/\r$//' {} +

for patch_file in "$PROFILE_DIR"/patches/*.patch; do
	[[ -f "$patch_file" ]] || continue
	patch -d "$WORK_SRC" -p1 < "$patch_file"
done
if [[ "$PROFILE" == "development-ab" ]]; then
	patch -d "$WORK_SRC" -p1 < "$PROFILE_DIR/development_ab.patch"
fi

if [[ -d "$BUILD_DIR" ]]; then
	mv "$BUILD_DIR" "${BUILD_DIR}.old.$(date +%Y%m%d_%H%M%S)"
fi

west_args=(west build --no-sysbuild -p always)
if [[ "$SYSBUILD" == "1" ]]; then
	west_args=(west build -p always)
elif [[ "${NO_SYSBUILD:-1}" == "0" ]]; then
	echo "NO_SYSBUILD=0 is deprecated for this script; use SYSBUILD=1 instead."
	west_args=(west build -p always)
else
	west_args=(west build --no-sysbuild -p always)
fi

extra_conf="$CONF;$PROVISIONING_CONF"
if [[ "$PROFILE" == "development-ab" ]]; then
	extra_conf="$CONF${RELEASE_CONF:+;$RELEASE_CONF}"
fi
cmake_args=(
	-DZEPHYR_EXTRA_MODULES="$WORK_SRC"
	-DEXTRA_CONF_FILE="$extra_conf"
	-DEXTRA_DTC_OVERLAY_FILE="$OVERLAY"
)

if [[ "$PROFILE" == "app-dfu" ]]; then
	cmake_args+=(
		-DSB_CONF_FILE="$SYSBUILD_CONF"
		-Dmcuboot_EXTRA_CONF_FILE="$MCUBOOT_CONF"
		-DSB_CONFIG_BOOT_SIGNATURE_KEY_FILE=\"$MCUBOOT_KEY\"
		-DSB_CONFIG_SECURE_BOOT_SIGNING_KEY_FILE=\"$NSIB_KEY\"
		-DCONFIG_MCUBOOT_IMGTOOL_SIGN_VERSION=\"$APP_MCUBOOT_VERSION\"
	)
elif [[ "$PROFILE" == "maintenance-unsigned" ]]; then
	cmake_args+=(
		-DSB_CONF_FILE="$SYSBUILD_CONF"
		-Dmcuboot_EXTRA_CONF_FILE="$MCUBOOT_CONF"
		-DSB_CONFIG_SECURE_BOOT_SIGNING_KEY_FILE=\"$NSIB_KEY\"
		-DCONFIG_MCUBOOT_IMGTOOL_SIGN_VERSION=\"$APP_MCUBOOT_VERSION\"
	)
elif [[ "$PROFILE" == "development-ab" ]]; then
	cmake_args+=(
		-DSB_CONF_FILE="$SYSBUILD_CONF"
		-Dmcuboot_EXTRA_CONF_FILE="$MCUBOOT_CONF"
		-Dmcuboot_EXTRA_DTC_OVERLAY_FILE="$WORK_SRC/app/disable-b0.overlay"
		-DCONFIG_MCUBOOT_IMGTOOL_SIGN_VERSION=\"$APP_MCUBOOT_VERSION\"
		-DCONFIG_FW_INFO_FIRMWARE_VERSION="$app_counter"
		-DCONFIG_SM_CUSTOMER_VERSION=\"k230-dfu-$APP_VARIANT\"
	)
fi

# The standalone Serial Modem tree can repeatedly trigger CMake regeneration
# with NCS v3.4.0/Zephyr 4.4 when built outside its original west workspace.
# Suppressing regeneration keeps the generated Kconfig inputs stable after the
# fresh configure done by "west build -p always".
if [[ "$SYSBUILD" != "1" ]]; then
	cmake_args+=(-DCMAKE_SUPPRESS_REGENERATION=ON)
fi

nrfutil sdk-manager toolchain launch --ncs-version v3.4.0 \
	--chdir "$NCS_ROOT" \
	-- "${west_args[@]}" \
	-b "$BOARD" \
	"$WORK_SRC/app" \
	-d "$BUILD_DIR" \
	-- \
	"${cmake_args[@]}"

echo
echo "Serial Modem build complete:"
find "$BUILD_DIR" \
	-path '*/zephyr/tfm_merged.hex' -o \
	-path '*/zephyr/merged.hex' -o \
	-path '*/zephyr/zephyr.hex' -o \
	-path '*/zephyr/zephyr.elf' -o \
	-name 'merged.hex' \
	| sort | sed 's/^/  /'

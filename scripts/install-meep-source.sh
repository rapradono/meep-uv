#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREFIX="${MEEP_PREFIX:-$ROOT_DIR/.local/meep}"
SRC_DIR="${MEEP_SRC_DIR:-$ROOT_DIR/vendor/src}"
JOBS="${JOBS:-$(nproc)}"
MEEP_REF="${MEEP_REF:-}"
SKIP_APT="${SKIP_APT:-0}"
UV_PYTHON="${UV_PYTHON:-3.12.13}"
LIBCTL_RELEASE_URL="${LIBCTL_RELEASE_URL:-https://github.com/NanoComp/libctl/releases/download/v4.5.1/libctl-4.5.1.tar.gz}"
FFTW_RELEASE_URL="${FFTW_RELEASE_URL:-https://www.fftw.org/fftw-3.3.10.tar.gz}"
GSL_RELEASE_URL="${GSL_RELEASE_URL:-https://ftp.gnu.org/gnu/gsl/gsl-2.8.tar.gz}"
HDF5_RELEASE_URL="${HDF5_RELEASE_URL:-https://github.com/HDFGroup/hdf5/releases/download/hdf5_1.14.6/hdf5-1.14.6.tar.gz}"

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        echo "Missing required command: $1" >&2
        exit 1
    fi
}

clone_or_update() {
    local repo_url="$1"
    local dest_dir="$2"

    if [[ -d "$dest_dir/.git" ]]; then
        git -C "$dest_dir" pull --ff-only
    else
        git clone "$repo_url" "$dest_dir"
    fi
}

clone_or_update_branch() {
    local repo_url="$1"
    local dest_dir="$2"
    local branch="$3"

    if [[ -d "$dest_dir/.git" ]]; then
        git -C "$dest_dir" fetch origin "$branch" --tags
        git -C "$dest_dir" checkout "$branch"
        git -C "$dest_dir" pull --ff-only origin "$branch"
    else
        git clone --branch "$branch" --single-branch "$repo_url" "$dest_dir"
    fi
}

checkout_ref_if_requested() {
    local dest_dir="$1"
    local ref="$2"

    if [[ -z "$ref" ]]; then
        return
    fi

    git -C "$dest_dir" fetch origin --tags
    git -C "$dest_dir" checkout "$ref"

    if git -C "$dest_dir" show-ref --verify --quiet "refs/remotes/origin/$ref"; then
        git -C "$dest_dir" pull --ff-only origin "$ref"
    fi
}

ensure_meep_checkout() {
    local repo_url="$1"
    local dest_dir="$2"
    local ref="$3"
    local rel_dest

    if git -C "$dest_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        checkout_ref_if_requested "$dest_dir" "$ref"
        return
    fi

    rel_dest="${dest_dir#$ROOT_DIR/}"
    if git -C "$ROOT_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1 &&
       git -C "$ROOT_DIR" config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null | awk '{print $2}' | grep -Fxq "$rel_dest"; then
        git -C "$ROOT_DIR" submodule update --init --recursive -- "$rel_dest"
        checkout_ref_if_requested "$dest_dir" "$ref"
        return
    fi

    if [[ -n "$ref" ]]; then
        clone_or_update_branch "$repo_url" "$dest_dir" "$ref"
    else
        git clone "$repo_url" "$dest_dir"
    fi
}

download_and_extract_tarball() {
    local tarball_url="$1"
    local dest_dir="$2"
    local stamp_file="$dest_dir/.codex-source-url"
    local tmpdir
    local tarball_path

    if [[ -f "$stamp_file" ]] && [[ "$(cat "$stamp_file")" == "$tarball_url" ]]; then
        return
    fi

    tmpdir="$(mktemp -d)"
    tarball_path="$tmpdir/src.tar.gz"

    rm -rf "$dest_dir"
    mkdir -p "$dest_dir"

    curl -fsSL "$tarball_url" -o "$tarball_path"
    tar -xzf "$tarball_path" -C "$tmpdir"

    local extracted_dir
    extracted_dir="$(find "$tmpdir" -mindepth 1 -maxdepth 1 -type d | head -n 1)"

    if [[ -z "$extracted_dir" ]]; then
        echo "Failed to extract source tarball from $tarball_url" >&2
        exit 1
    fi

    cp -a "$extracted_dir"/. "$dest_dir"/
    printf '%s\n' "$tarball_url" >"$stamp_file"
    rm -rf "$tmpdir"
}

configure_build_install() {
    local source_dir="$1"
    shift

    (
        cd "$source_dir"

        if [[ -f Makefile ]]; then
            make distclean >/dev/null 2>&1 || true
        fi

        if [[ -d .git && -x ./autogen.sh ]]; then
            sh ./autogen.sh "$@"
        elif [[ -x ./configure ]]; then
            ./configure "$@"
        elif [[ -x ./autogen.sh ]]; then
            sh ./autogen.sh "$@"
        else
            echo "No autogen.sh or configure script found in $source_dir" >&2
            exit 1
        fi

        make -j"$JOBS"
        make install
    )
}

write_env_file() {
    local env_file="$ROOT_DIR/.local/meep-env.sh"
    local python_path

    python_path="$(find "$PREFIX/lib" -type d \( -name site-packages -o -name dist-packages \) | sort | paste -sd: -)"

    mkdir -p "$(dirname "$env_file")"
    cat >"$env_file" <<EOF
#!/usr/bin/env bash
export PATH="$PREFIX/bin:\${PATH}"
export LD_LIBRARY_PATH="$PREFIX/lib:\${LD_LIBRARY_PATH:-}"
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:\${PKG_CONFIG_PATH:-}"
EOF

    if [[ -n "$python_path" ]]; then
        cat >>"$env_file" <<EOF
export PYTHONPATH="${python_path}:\${PYTHONPATH:-}"
EOF
    fi
}

require_command uv
require_command git
require_command make
require_command curl
require_command tar

mkdir -p "$PREFIX" "$SRC_DIR"

if [[ "$SKIP_APT" != "1" ]]; then
    require_command sudo
    require_command apt

    sudo apt update
    sudo apt install -y \
        autoconf \
        automake \
        bison \
        build-essential \
        cmake \
        flex \
        gfortran \
        git \
        hdf5-tools \
        libblas-dev \
        libfftw3-dev \
        libfftw3-mpi-dev \
        libgmp-dev \
        libgsl-dev \
        libhdf5-openmpi-dev \
        liblapack-dev \
        libltdl-dev \
        libopenmpi-dev \
        libpng-dev \
        libreadline-dev \
        libtool \
        openmpi-bin \
        pkg-config \
        python3-dev \
        swig
fi

(
    cd "$ROOT_DIR"
    uv python install "$UV_PYTHON"
    uv sync --python "$UV_PYTHON"
)

PYTHON_BIN="$(cd "$ROOT_DIR" && uv run --python "$UV_PYTHON" python -c 'import sys; print(sys.executable)')"

export PATH="$ROOT_DIR/.venv/bin:$PREFIX/bin:$PATH"
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig:$PREFIX/share/pkgconfig:${PKG_CONFIG_PATH:-}"
export LD_LIBRARY_PATH="$PREFIX/lib:${LD_LIBRARY_PATH:-}"
export RPATH_FLAGS="-Wl,-rpath,$PREFIX/lib"
export MY_LDFLAGS="-L$PREFIX/lib $RPATH_FLAGS"
export MY_CPPFLAGS="-I$PREFIX/include"

MEEP_HDF5_ARGS=()
MPB_HDF5_ARGS=()
BUILD_H5UTILS=1
BUILD_MPB=1
BOOTSTRAP_FFTW=0
BOOTSTRAP_GSL=0
BOOTSTRAP_HDF5=0

if ! pkg-config --exists hdf5 2>/dev/null && [[ ! -f /usr/include/hdf5.h ]] && [[ ! -f /usr/include/hdf5/serial/hdf5.h ]] && [[ ! -f /usr/include/hdf5/openmpi/hdf5.h ]]; then
    BOOTSTRAP_HDF5=1
fi

if ! pkg-config --exists fftw3 2>/dev/null && [[ ! -f /usr/include/fftw3.h ]]; then
    BOOTSTRAP_FFTW=1
fi

if ! pkg-config --exists gsl 2>/dev/null && [[ ! -f /usr/include/gsl/gsl_math.h ]]; then
    BOOTSTRAP_GSL=1
fi

clone_or_update "https://github.com/NanoComp/harminv.git" "$SRC_DIR/harminv"
clone_or_update "https://github.com/NanoComp/h5utils.git" "$SRC_DIR/h5utils"
clone_or_update "https://github.com/HomerReid/libGDSII.git" "$SRC_DIR/libGDSII"
ensure_meep_checkout "https://github.com/NanoComp/meep.git" "$SRC_DIR/meep" "$MEEP_REF"

LIBCTL_SOURCE_DIR="$SRC_DIR/libctl"
if [[ "$SKIP_APT" == "1" ]]; then
    LIBCTL_SOURCE_DIR="$SRC_DIR/libctl-release"
    download_and_extract_tarball "$LIBCTL_RELEASE_URL" "$LIBCTL_SOURCE_DIR"
else
    clone_or_update "https://github.com/NanoComp/libctl.git" "$LIBCTL_SOURCE_DIR"
fi

if [[ "$BOOTSTRAP_FFTW" == "1" ]]; then
    download_and_extract_tarball "$FFTW_RELEASE_URL" "$SRC_DIR/fftw"
fi

if [[ "$BOOTSTRAP_GSL" == "1" ]]; then
    download_and_extract_tarball "$GSL_RELEASE_URL" "$SRC_DIR/gsl"
fi

if [[ "$BOOTSTRAP_HDF5" == "1" ]]; then
    download_and_extract_tarball "$HDF5_RELEASE_URL" "$SRC_DIR/hdf5"
fi

configure_build_install \
    "$SRC_DIR/harminv" \
    --disable-static \
    --enable-shared \
    --prefix="$PREFIX"

configure_build_install \
    "$LIBCTL_SOURCE_DIR" \
    --disable-static \
    --enable-shared \
    --without-guile \
    --prefix="$PREFIX"

if [[ "$BOOTSTRAP_FFTW" == "1" ]]; then
    configure_build_install \
        "$SRC_DIR/fftw" \
        --disable-static \
        --enable-shared \
        --enable-openmp \
        --enable-mpi \
        --prefix="$PREFIX" \
        CC=mpicc
fi

if [[ "$BOOTSTRAP_GSL" == "1" ]]; then
    configure_build_install \
        "$SRC_DIR/gsl" \
        --disable-static \
        --enable-shared \
        --prefix="$PREFIX"
fi

if [[ "$BOOTSTRAP_HDF5" == "1" ]]; then
    configure_build_install \
        "$SRC_DIR/hdf5" \
        --disable-static \
        --enable-shared \
        --enable-parallel \
        --prefix="$PREFIX" \
        CC=mpicc \
        CXX=mpicxx
fi

if ! pkg-config --exists hdf5 2>/dev/null && [[ ! -f "$PREFIX/include/hdf5.h" ]]; then
    MEEP_HDF5_ARGS+=(--without-hdf5)
    MPB_HDF5_ARGS+=(--without-hdf5)
    BUILD_H5UTILS=0
fi

if ! pkg-config --exists fftw3 2>/dev/null && [[ ! -f "$PREFIX/include/fftw3.h" ]] && [[ ! -f /usr/include/fftw3.h ]]; then
    BUILD_MPB=0
fi

if [[ "$BUILD_MPB" == "1" ]]; then
    clone_or_update "https://github.com/NanoComp/mpb.git" "$SRC_DIR/mpb"
fi

if [[ "$BUILD_H5UTILS" == "1" ]]; then
    configure_build_install \
        "$SRC_DIR/h5utils" \
        --prefix="$PREFIX" \
        CC=mpicc \
        LDFLAGS="$MY_LDFLAGS" \
        CPPFLAGS="$MY_CPPFLAGS"
fi

if [[ "$BUILD_MPB" == "1" ]]; then
    configure_build_install \
        "$SRC_DIR/mpb" \
        --disable-static \
        --enable-shared \
        --without-libctl \
        --with-hermitian-eps \
        --prefix="$PREFIX" \
        "${MPB_HDF5_ARGS[@]}" \
        CC=mpicc \
        LDFLAGS="$MY_LDFLAGS" \
        CPPFLAGS="$MY_CPPFLAGS"
fi

configure_build_install \
    "$SRC_DIR/libGDSII" \
    --prefix="$PREFIX"

configure_build_install \
    "$SRC_DIR/meep" \
    --disable-static \
    --enable-shared \
    --with-mpi \
    --with-openmp \
    --without-scheme \
    --with-libctl="$PREFIX/share/libctl" \
    --prefix="$PREFIX" \
    "${MEEP_HDF5_ARGS[@]}" \
    PYTHON="$PYTHON_BIN" \
    CC=mpicc \
    CXX=mpicxx \
    LDFLAGS="$MY_LDFLAGS" \
    CPPFLAGS="$MY_CPPFLAGS"

write_env_file

echo
echo "Meep source build finished."
echo "Run:"
echo "  source \"$ROOT_DIR/.local/meep-env.sh\""
echo "  ./scripts/with-meep.sh python -c 'import meep as mp; print(mp.__file__)'"

# Meep `master` with `uv`

This directory uses `uv` for the Python environment and builds Meep from source into a repo-local prefix at `.local/meep`.

No Conda or micromamba is involved.

## First Run

```bash
git submodule update --init --recursive
uv sync
./scripts/install-meep-source.sh
```

## Run Meep Through `uv`

```bash
./scripts/with-meep.sh python -c "import meep as mp; print(mp.__file__)"
./scripts/with-meep.sh python
```

## Notes

- The installer targets Ubuntu/Debian under WSL and uses `apt` for native build dependencies.
- Python packages live in `.venv`; native Meep artifacts live in `.local/meep`.
- The pinned Meep source checkout lives at `vendor/src/meep` as a submodule. The installer will initialize that submodule automatically if this directory is a Git checkout.
- If you do not want to use `sudo`, the installer will try a rootless path with a `uv`-managed Python, a `swig` binary from the project environment, the official `libctl` release tarball, and local source builds of FFTW, GSL, and parallel HDF5 when system development files are unavailable.
- The installer builds the full Python-side feature set, including HDF5, MPI, Harminv, libGDSII, and MPB support. It intentionally does not build the Scheme interface.
- By default the installer builds whatever is currently checked out in `vendor/src/meep`. Override that checkout explicitly with `MEEP_REF=<branch-or-tag-or-commit>`.

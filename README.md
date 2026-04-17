# Meep with `uv`

This directory uses `uv` for the Python environment and builds Meep from source into a repo-local prefix at `.local/meep`.

No Conda or micromamba is involved.

## First Run

```bash
git clone https://github.com/rapradono/meep.git ../meep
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
- By default the installer expects a sibling Meep checkout at `../meep`. Override that path with `MEEP_SRC_DIR=/path/to/meep`.
- If `MEEP_SRC_DIR` does not exist yet, the installer clones `MEEP_REPO_URL` into that location. The default repo URL is `https://github.com/rapradono/meep.git`.
- If you do not want to use `sudo`, the installer will try a rootless path with a `uv`-managed Python, a `swig` binary from the project environment, the official `libctl` release tarball, and local source builds of FFTW, GSL, and parallel HDF5 when system development files are unavailable.
- The installer builds the full Python-side feature set, including HDF5, MPI, Harminv, libGDSII, and MPB support. It intentionally does not build the Scheme interface.
- By default the installer builds whatever is currently checked out in `MEEP_SRC_DIR`. Override that checkout explicitly with `MEEP_REF=<branch-or-tag-or-commit>`.

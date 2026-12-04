#!/usr/bin/env bash
set -euo pipefail

# =============================================
#  Interacting-DM-DE (CLASS) + Cobaya Full Setup
#  1. Installs system dependencies & OpenMPI
#  2. Installs Miniconda (if not present)
#  3. Creates Python 3.11 conda env ('axiclass')
#  4. Installs Python deps + Cobaya + mpi4py
#  5. Clones & compiles Interacting-DM-DE
#  6. Downloads Cobaya likelihood datasets
#  7. Drops you into the activated conda env
# =============================================

PYTHON_VERSION="3.11"
CONDA_ENV_NAME="axiclass"
REPO_URL="https://github.com/Jainam369/Interacting-DM-DE.git"
TARGET_DIR="${HOME}/Interacting-DM-DE"
COBAYA_PACKAGES_DIR="${HOME}/cobaya_packages"

echo "======================================"
echo " Interacting-DM-DE + Cobaya Setup"
echo " Conda env : ${CONDA_ENV_NAME}"
echo " Python    : ${PYTHON_VERSION}"
echo " Packages  : ${COBAYA_PACKAGES_DIR}"
echo "======================================"

# ------------------------------------------
# 1. Install system-level dependencies
# ------------------------------------------
echo ""
echo "[1/7] Installing system packages..."

sudo apt update -y

sudo apt install -y \
    build-essential \
    gcc \
    g++ \
    gfortran \
    make \
    git \
    cmake \
    pkg-config \
    wget \
    curl \
    libopenblas-dev \
    liblapack-dev \
    libfftw3-dev \
    libgsl-dev \
    openmpi-bin \
    libopenmpi-dev

echo "System packages installed."

# ------------------------------------------
# 2. Ensure conda is installed & initialized
# ------------------------------------------
echo ""
echo "[2/7] Checking / installing conda..."

init_conda() {
    if [ -f "${HOME}/miniconda3/etc/profile.d/conda.sh" ]; then
        source "${HOME}/miniconda3/etc/profile.d/conda.sh"
        return 0
    elif [ -f "${HOME}/anaconda3/etc/profile.d/conda.sh" ]; then
        source "${HOME}/anaconda3/etc/profile.d/conda.sh"
        return 0
    elif [ -f "${HOME}/miniforge3/etc/profile.d/conda.sh" ]; then
        source "${HOME}/miniforge3/etc/profile.d/conda.sh"
        return 0
    elif command -v conda &>/dev/null; then
        eval "$(conda shell.bash hook)"
        return 0
    fi
    return 1
}

# Disable -u around conda scripts (conda activate references unset env vars)
set +u
if ! init_conda; then
    echo "conda not found. Installing Miniconda3 automatically..."
    MINICONDA_INSTALLER="/tmp/Miniconda3-latest-Linux-x86_64.sh"
    wget -q --show-progress \
        "https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh" \
        -O "${MINICONDA_INSTALLER}"
    bash "${MINICONDA_INSTALLER}" -b -p "${HOME}/miniconda3"
    rm -f "${MINICONDA_INSTALLER}"

    source "${HOME}/miniconda3/etc/profile.d/conda.sh"
    conda init bash

    # Accept default channel ToS if required by newer Miniconda versions
    conda tos accept --override-channels \
        --channel https://repo.anaconda.com/pkgs/main \
        --channel https://repo.anaconda.com/pkgs/r 2>/dev/null || true

    echo "Miniconda3 installed."
fi
set -u

echo "Found conda: $(conda --version)"

# ------------------------------------------
# 3. Create conda environment with Python 3.11
# ------------------------------------------
echo ""
echo "[3/7] Setting up conda environment '${CONDA_ENV_NAME}' with Python ${PYTHON_VERSION}..."

set +u
if conda env list | grep -qw "${CONDA_ENV_NAME}"; then
    echo "Conda environment '${CONDA_ENV_NAME}' already exists."
else
    echo "Creating conda environment '${CONDA_ENV_NAME}'..."
    conda create -y -n "${CONDA_ENV_NAME}" python="${PYTHON_VERSION}"
    echo "Conda environment created."
fi

conda activate "${CONDA_ENV_NAME}"
set -u
echo "Activated: $(which python) -> $(python --version)"

# ------------------------------------------
# 4. Install Python dependencies + Cobaya
# ------------------------------------------
echo ""
echo "[4/7] Installing Python packages & Cobaya in '${CONDA_ENV_NAME}'..."

pip install --upgrade pip setuptools wheel

pip install \
    numpy \
    scipy \
    cython \
    matplotlib \
    jupyter \
    "cobaya>=3.6.1" \
    getdist \
    anesthetic \
    mpi4py

echo "Python packages & Cobaya installed."

# ------------------------------------------
# 5. Clone Interacting-DM-DE repository
# ------------------------------------------
echo ""
echo "[5/7] Setting up Interacting-DM-DE repository..."

if [ -d "${TARGET_DIR}/.git" ]; then
    echo "Repository already exists at ${TARGET_DIR}. Pulling latest changes..."
    cd "${TARGET_DIR}"
    git pull --recurse-submodules || true
else
    echo "Cloning Interacting-DM-DE..."
    git clone --recurse-submodules "${REPO_URL}" "${TARGET_DIR}"
    cd "${TARGET_DIR}"
fi

# ------------------------------------------
# 6. Compile CLASS & classy Python wrapper
# ------------------------------------------
echo ""
echo "[6/7] Compiling CLASS (Interacting-DM-DE)..."

cd "${TARGET_DIR}"
make clean 2>/dev/null || true
make -j"$(nproc)" class
make libclass.a 2>/dev/null || true

echo "Building Python wrapper (classy)..."
pip install --no-build-isolation . 2>/dev/null || \
    (cd "${TARGET_DIR}/python" && python setup.py install 2>/dev/null) || \
    echo "⚠️  classy wrapper build failed (optional — the CLASS binary still works)"

# ------------------------------------------
# 7. Download Cobaya likelihoods
# ------------------------------------------
echo ""
echo "[7/7] Downloading Cobaya likelihood data into ${COBAYA_PACKAGES_DIR}..."
echo "      (This may take several minutes depending on network speed.)"

mkdir -p "${COBAYA_PACKAGES_DIR}"
export COBAYA_PACKAGES_PATH="${COBAYA_PACKAGES_DIR}"

if ! grep -q "COBAYA_PACKAGES_PATH" "${HOME}/.bashrc" 2>/dev/null; then
    echo "export COBAYA_PACKAGES_PATH=\"${COBAYA_PACKAGES_DIR}\"" >> "${HOME}/.bashrc"
fi

LIKELIHOODS=(
    "sn.desdovekie"
    "sn.union3"
    "sn.pantheonplus"
    "bao.desi_dr2"
    "planck_2018_lowl.EE"
    "planck_2018_lowl.TT"
    "planck_NPIPE_highl_CamSpec.TTTEEE"
    "act_dr6_lenslike"
)

for like in "${LIKELIHOODS[@]}"; do
    echo ""
    echo "--- Installing likelihood: ${like} ---"
    cobaya-install "${like}" -p "${COBAYA_PACKAGES_DIR}" || \
        echo "⚠️  Failed to install ${like} (you can retry later with: cobaya-install ${like} -p ${COBAYA_PACKAGES_DIR})"
done

# ------------------------------------------
# 8. Install & patch PolyChord (gfortran 14/15 fix)
# ------------------------------------------
echo ""
echo "[8/8] Installing PolyChord and patching Fortran format descriptors..."

cobaya-install polychord -p "${COBAYA_PACKAGES_DIR}" || true

POLYCHORD_DIR="${COBAYA_PACKAGES_DIR}/code/PolyChordLite"
if [ -d "${POLYCHORD_DIR}" ]; then
    echo "Patching PolyChordLite Fortran format strings for modern gfortran..."
    python - "${POLYCHORD_DIR}" <<'PYEOF'
import pathlib, re, sys

root = pathlib.Path(sys.argv[1])
patched = 0
# Fix missing commas in Fortran format strings like: (" <nlike>:    ",3F8.2,"   ("3F8.2 " per slice )")
pattern = re.compile(r'"(\s*\()"\s*3F8\.2\s*"(\s*per slice\s*\))"')

for path in list(root.rglob("*.f90")) + list(root.rglob("*.F90")) + list(root.rglob("*.f")):
    text = path.read_text(encoding="utf-8", errors="ignore")
    new_text, n = pattern.subn(r'"\1",3F8.2,"\2"', text)
    if n > 0:
        path.write_text(new_text, encoding="utf-8")
        print(f"Patched {n} occurrence(s) in {path}")
        patched += n

if patched == 0:
    print("No unpatched format strings found (already clean).")
PYEOF

    echo "Rebuilding pypolychord..."
    cd "${POLYCHORD_DIR}"
    make clean 2>/dev/null || true
    pip install --no-build-isolation --force-reinstall . || \
        echo "⚠️  pypolychord rebuild failed — check ${POLYCHORD_DIR}"
    cd "${TARGET_DIR}"
else
    echo "⚠️  PolyChordLite directory not found at ${POLYCHORD_DIR}"
fi

echo ""
echo "======================================"
echo " ✅  Setup completed successfully!"
echo "======================================"
echo ""
echo " Repository      : ${TARGET_DIR}"
echo " Conda env       : ${CONDA_ENV_NAME}"
echo " Python          : $(python --version) ($(which python))"
echo " Cobaya packages : ${COBAYA_PACKAGES_DIR}"
echo ""
echo " Quick start:"
echo "   cd ${TARGET_DIR}"
echo "   ./class coupledaxion_test"
echo ""
echo " To run Cobaya MCMC:"
echo "   export OMP_NUM_THREADS=1 OPENBLAS_NUM_THREADS=1 MKL_NUM_THREADS=1"
echo "   mpirun --use-hwthread-cpus -n 2 cobaya-run your_config.yaml"
echo "======================================"

# ------------------------------------------
# Drop user into an interactive shell inside
# the conda env
# ------------------------------------------
cd "${TARGET_DIR}"
exec bash --rcfile <(
    cat ~/.bashrc 2>/dev/null
    echo ""
    if [ -f "${HOME}/miniconda3/etc/profile.d/conda.sh" ]; then
        echo "source '${HOME}/miniconda3/etc/profile.d/conda.sh'"
    elif [ -f "${HOME}/anaconda3/etc/profile.d/conda.sh" ]; then
        echo "source '${HOME}/anaconda3/etc/profile.d/conda.sh'"
    elif [ -f "${HOME}/miniforge3/etc/profile.d/conda.sh" ]; then
        echo "source '${HOME}/miniforge3/etc/profile.d/conda.sh'"
    fi
    echo "export COBAYA_PACKAGES_PATH='${COBAYA_PACKAGES_DIR}'"
    echo "conda activate '${CONDA_ENV_NAME}'"
    echo "cd '${TARGET_DIR}'"
    echo "echo ''"
    echo "echo '🚀 You are inside the \"${CONDA_ENV_NAME}\" conda env (Python ${PYTHON_VERSION}).'"
    echo "echo '   COBAYA_PACKAGES_PATH=${COBAYA_PACKAGES_DIR}'"
    echo "echo ''"
)




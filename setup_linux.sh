#!/usr/bin/env bash
set -euo pipefail

# =============================================
#  Interacting-DM-DE (CLASS) — Full Setup
#  Creates a conda env with Python 3.11,
#  clones the repo, compiles CLASS, and drops
#  you into the activated conda environment.
# =============================================

PYTHON_VERSION="3.11"
CONDA_ENV_NAME="axiclass"
REPO_URL="https://github.com/Jainam369/Interacting-DM-DE.git"
TARGET_DIR="${HOME}/Interacting-DM-DE"

echo "======================================"
echo " Interacting-DM-DE (CLASS) Setup"
echo " Conda env: ${CONDA_ENV_NAME}"
echo " Python ${PYTHON_VERSION}"
echo "======================================"

# ------------------------------------------
# 1. Install system-level dependencies
# ------------------------------------------
echo ""
echo "[1/6] Installing system packages..."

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
    libopenblas-dev \
    liblapack-dev \
    libfftw3-dev \
    libgsl-dev

echo "System packages installed."

# ------------------------------------------
# 2. Ensure conda is available
# ------------------------------------------
echo ""
echo "[2/6] Checking for conda..."

# Try to initialize conda in this shell session
if [ -f "${HOME}/miniconda3/etc/profile.d/conda.sh" ]; then
    source "${HOME}/miniconda3/etc/profile.d/conda.sh"
elif [ -f "${HOME}/anaconda3/etc/profile.d/conda.sh" ]; then
    source "${HOME}/anaconda3/etc/profile.d/conda.sh"
elif [ -f "${HOME}/miniforge3/etc/profile.d/conda.sh" ]; then
    source "${HOME}/miniforge3/etc/profile.d/conda.sh"
elif command -v conda &>/dev/null; then
    eval "$(conda shell.bash hook)"
else
    echo "ERROR: conda not found!"
    echo ""
    echo "Please install Miniconda or Anaconda first:"
    echo "  wget https://repo.anaconda.com/miniconda/Miniconda3-latest-Linux-x86_64.sh"
    echo "  bash Miniconda3-latest-Linux-x86_64.sh"
    echo ""
    echo "Then re-run this script."
    exit 1
fi

echo "Found conda: $(conda --version)"

# ------------------------------------------
# 3. Create conda environment with Python 3.11
# ------------------------------------------
echo ""
echo "[3/6] Setting up conda environment '${CONDA_ENV_NAME}' with Python ${PYTHON_VERSION}..."

if conda env list | grep -qw "${CONDA_ENV_NAME}"; then
    echo "Conda environment '${CONDA_ENV_NAME}' already exists."
else
    echo "Creating conda environment '${CONDA_ENV_NAME}'..."
    conda create -y -n "${CONDA_ENV_NAME}" python="${PYTHON_VERSION}"
    echo "Conda environment created."
fi

# Activate the conda environment
conda activate "${CONDA_ENV_NAME}"

echo "Activated: $(which python) → $(python --version)"

# ------------------------------------------
# 4. Install Python dependencies inside conda env
# ------------------------------------------
echo ""
echo "[4/6] Installing Python packages in '${CONDA_ENV_NAME}'..."

pip install --upgrade pip setuptools wheel

pip install \
    numpy \
    scipy \
    cython \
    matplotlib \
    jupyter

echo "Python packages installed."

# ------------------------------------------
# 5. Clone Interacting-DM-DE repository
# ------------------------------------------
echo ""
echo "[5/6] Setting up Interacting-DM-DE repository..."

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
# 6. Compile CLASS
# ------------------------------------------
echo ""
echo "[6/6] Compiling CLASS (Interacting-DM-DE)..."

cd "${TARGET_DIR}"

# Clean any previous build artifacts
make clean 2>/dev/null || true

# Build CLASS using all available CPU cores
make -j"$(nproc)"

echo ""
echo "======================================"
echo " ✅  Setup completed successfully!"
echo "======================================"
echo ""
echo " Repository  : ${TARGET_DIR}"
echo " Conda env   : ${CONDA_ENV_NAME}"
echo " Python      : $(python --version)  ($(which python))"
echo ""
echo " You are now inside the '${CONDA_ENV_NAME}' conda environment."
echo ""
echo " Quick start:"
echo "   cd ${TARGET_DIR}"
echo "   ./class coupledaxion_test"
echo ""
echo " To use the Python wrapper (classy):"
echo "   cd ${TARGET_DIR}/python"
echo "   python setup.py install  # or: pip install -e ."
echo "   python -c 'from classy import Class; print(\"classy works!\")'"
echo ""
echo " To reactivate the env later:"
echo "   conda activate ${CONDA_ENV_NAME}"
echo "   cd ${TARGET_DIR}"
echo "======================================"

# ------------------------------------------
# Drop user into an interactive shell inside
# the conda env so they can start using CLASS
# immediately after the script finishes.
# ------------------------------------------
cd "${TARGET_DIR}"
exec bash --rcfile <(
    cat ~/.bashrc 2>/dev/null
    # Re-source conda so it works in the new shell
    echo ""
    if [ -f "${HOME}/miniconda3/etc/profile.d/conda.sh" ]; then
        echo "source '${HOME}/miniconda3/etc/profile.d/conda.sh'"
    elif [ -f "${HOME}/anaconda3/etc/profile.d/conda.sh" ]; then
        echo "source '${HOME}/anaconda3/etc/profile.d/conda.sh'"
    elif [ -f "${HOME}/miniforge3/etc/profile.d/conda.sh" ]; then
        echo "source '${HOME}/miniforge3/etc/profile.d/conda.sh'"
    fi
    echo "conda activate '${CONDA_ENV_NAME}'"
    echo "cd '${TARGET_DIR}'"
    echo "echo ''"
    echo "echo '🚀 You are inside the \"${CONDA_ENV_NAME}\" conda env (Python ${PYTHON_VERSION}).'"
    echo "echo '   Run: ./class coupledaxion_test'"
    echo "echo ''"
)



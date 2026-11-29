
#!/usr/bin/env bash
set -euo pipefail

# ==========================================
# CLASS / AxiCLASS / Interacting-DM-DE Setup
# Python 3.11 Conda Environment
# ==========================================

ENV_NAME="axiclass"
PYTHON_VERSION="3.11"
REPO_URL="https://github.com/Jainam369/Interacting-DM-DE.git"
TARGET_DIR="${HOME}/Interacting-DM-DE"

echo "=========================================="
echo " Starting CLASS / AxiCLASS installation"
echo "=========================================="

# ------------------------------------------
# 1. Install Ubuntu system dependencies
# ------------------------------------------

echo "[1/6] Installing system dependencies..."

sudo apt update

sudo apt install -y \
    build-essential \
    gcc \
    g++ \
    gfortran \
    make \
    git \
    cmake \
    pkg-config \
    python3-dev \
    libopenblas-dev \
    liblapack-dev \
    libfftw3-dev \
    libgsl-dev

echo "System dependencies installed."

# ------------------------------------------
# 2. Check Conda installation
# ------------------------------------------

echo "[2/6] Checking Conda..."

if ! command -v conda >/dev/null 2>&1; then
    echo "ERROR: Conda is not installed or not in PATH."
    echo "Install Miniconda or Miniforge first."
    exit 1
fi

CONDA_BASE="$(conda info --base)"

echo "Conda installation: ${CONDA_BASE}"

# ------------------------------------------
# 3. Create Python 3.11 environment
# ------------------------------------------

echo "[3/6] Creating Conda environment..."

if conda env list | awk '{print $1}' | grep -qx "${ENV_NAME}"; then
    echo "Environment ${ENV_NAME} already exists."
    echo "Installing/updating required packages..."
else
    conda create -y -n "${ENV_NAME}" \
        python="${PYTHON_VERSION}" \
        pip \
        numpy=1.26.4 \
        scipy \
        pandas \
        matplotlib \
        cython \
        ipython \
        jupyter
fi

# Install additional Python packages

conda run -n "${ENV_NAME}" python -m pip install --upgrade pip

conda run -n "${ENV_NAME}" python -m pip install \
    cobaya \
    getdist \
    emcee \
    arviz

echo "Python environment configured."

# ------------------------------------------
# 4. Clone working repository
# ------------------------------------------

echo "[4/6] Setting up Interacting-DM-DE..."

if [ -d "${TARGET_DIR}/.git" ]; then

    echo "Repository already exists."
    echo "Keeping existing source code unchanged."

else

    git clone --recurse-submodules \
        "${REPO_URL}" \
        "${TARGET_DIR}"

fi

# Initialize submodules if present

git -C "${TARGET_DIR}" submodule update --init --recursive

# ------------------------------------------
# 5. Compile modified CLASS and Python wrapper
# ------------------------------------------

echo "[5/6] Compiling CLASS inside ${ENV_NAME}..."

cd "${TARGET_DIR}"

# Use available CPU cores

JOBS="$(nproc)"

echo "Using ${JOBS} CPU cores."

# Build using Python 3.11 from the Conda environment

conda run -n "${ENV_NAME}" \
    make -j"${JOBS}"

echo "CLASS compilation completed."

# ------------------------------------------
# 6. Verify Python and CLASS installation
# ------------------------------------------

echo "[6/6] Verifying installation..."

conda run -n "${ENV_NAME}" python --version

conda run -n "${ENV_NAME}" python -c \
    "import numpy, scipy, classy; print('NumPy:', numpy.__version__); print('SciPy:', scipy.__version__); print('CLASS module:', classy.__file__); print('CLASS import successful!')"

echo "=========================================="
echo " INSTALLATION COMPLETED"
echo "=========================================="

echo "Working repository:"
echo "${TARGET_DIR}"

echo "Conda environment:"
echo "${ENV_NAME}"

echo ""
echo "To activate your environment, run:"
echo "conda activate ${ENV_NAME}"

echo ""
echo "To enter your working repository, run:"
echo "cd ${TARGET_DIR}"

echo "=========================================="



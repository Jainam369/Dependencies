
#!/usr/bin/env bash
set -euo pipefail

echo "======================================"
echo " CLASS / AxiCLASS Setup"
echo "======================================"

# 1. Install Linux system dependencies
echo "Installing system packages..."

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
    python3-pip \
    python3-venv \
    libopenblas-dev \
    liblapack-dev \
    libfftw3-dev \
    libgsl-dev

echo "System packages installed."

# 2. Clone Interacting-DM-DE repository
REPO_URL="https://github.com/Jainam369/Interacting-DM-DE.git"
TARGET_DIR="${HOME}/Interacting-DM-DE"

if [ -d "${TARGET_DIR}/.git" ]; then
    echo "Interacting-DM-DE already exists."
    echo "Skipping clone: ${TARGET_DIR}"
else
    echo "Cloning Interacting-DM-DE..."

    git clone --recurse-submodules \
        "${REPO_URL}" \
        "${TARGET_DIR}"
fi

echo "======================================"
echo " Setup completed!"
echo " Working directory: ${TARGET_DIR}"
echo "======================================"

echo "Next steps:"
echo "  cd ${TARGET_DIR}"
echo "  conda activate axiclass"
echo "  make -j$(nproc)"



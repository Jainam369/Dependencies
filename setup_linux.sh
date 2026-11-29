
#!/usr/bin/env bash
set -euo pipefail

echo "Installing CLASS build dependencies..."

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

echo "System dependencies installed."


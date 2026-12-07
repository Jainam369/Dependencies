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
echo "[6/9] Enabling OpenMP (-fopenmp) and compiling CLASS (Interacting-DM-DE)..."

cd "${TARGET_DIR}"

if [ -f "${TARGET_DIR}/Makefile" ]; then
    python - "${TARGET_DIR}/Makefile" <<'PYEOF'
import pathlib, re, sys

mf = pathlib.Path(sys.argv[1])
text = mf.read_text(encoding="utf-8")

# Comment out active -pthread OMPFLAG so it doesn't override -fopenmp
text = re.sub(r'^(OMPFLAG\s*=\s*-pthread.*)$', r'#\1', text, flags=re.MULTILINE)
# Uncomment -fopenmp OMPFLAG line
text, n = re.subn(r'^#\s*(OMPFLAG\s*=.*-fopenmp.*)$', r'\1', text, flags=re.MULTILINE)

if n == 0 and 'OMPFLAG' in text and '-fopenmp' not in text:
    text = re.sub(r'^#?(OMPFLAG\s*=.*)$', r'OMPFLAG = -fopenmp', text, count=1, flags=re.MULTILINE)

mf.write_text(text, encoding="utf-8")
print("Updated Makefile to use -fopenmp.")
PYEOF
fi

make clean 2>/dev/null || true
make -j"$(nproc)" class
make libclass.a 2>/dev/null || true

echo "Building Python wrapper (classy)..."
pip install --no-build-isolation --force-reinstall . 2>/dev/null || \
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
echo "[8/8] Installing PolyChord and patching Fortran for modern gfortran..."

# Let cobaya-install download PolyChord (may fail during build on gfortran 14/15, which we fix below)
cobaya-install polychord -p "${COBAYA_PACKAGES_DIR}" || true

# Cobaya puts PolyChord in code/PolyChord (or code/PolyChordLite depending on version)
POLYCHORD_DIR=""
if [ -d "${COBAYA_PACKAGES_DIR}/code/PolyChord" ]; then
    POLYCHORD_DIR="${COBAYA_PACKAGES_DIR}/code/PolyChord"
elif [ -d "${COBAYA_PACKAGES_DIR}/code/PolyChordLite" ]; then
    POLYCHORD_DIR="${COBAYA_PACKAGES_DIR}/code/PolyChordLite"
else
    echo "Cloning PolyChordLite directly..."
    mkdir -p "${COBAYA_PACKAGES_DIR}/code"
    git clone https://github.com/PolyChord/PolyChordLite.git "${COBAYA_PACKAGES_DIR}/code/PolyChord"
    POLYCHORD_DIR="${COBAYA_PACKAGES_DIR}/code/PolyChord"
fi

echo "Using PolyChord directory: ${POLYCHORD_DIR}"

# Patch missing commas in Fortran format strings for gfortran 14/15
python - "${POLYCHORD_DIR}" <<'PYEOF'
import pathlib, re, sys

root = pathlib.Path(sys.argv[1])
patched = 0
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

echo "Building pypolychord with MPI and gfortran compatibility flags..."
cd "${POLYCHORD_DIR}"
make clean 2>/dev/null || true

export FFLAGS="-fallow-argument-mismatch -O3"
export FCFLAGS="-fallow-argument-mismatch -O3"

make pypolychord MPI=1 FFLAGS="-fallow-argument-mismatch -O3" || \
    make pypolychord MPI=1 || true

pip install --no-build-isolation --force-reinstall . || \
    python setup.py install || \
    echo "⚠️  pypolychord build failed — check output above in ${POLYCHORD_DIR}"

python -c "import pypolychord; print('✅ pypolychord imported successfully!')" || \
    echo "⚠️  pypolychord import check failed"

cd "${TARGET_DIR}"

# ------------------------------------------
# 9. Create yamlfiles directory & Coupled_axion.yaml
# ------------------------------------------
echo ""
echo "[9/9] Setting up yamlfiles directory..."

YAML_DIR="${HOME}/yamlfiles"
mkdir -p "${YAML_DIR}/chains" "${YAML_DIR}/files"

# Also link inside the active axiclass conda environment if CONDA_PREFIX is set
if [ -n "${CONDA_PREFIX:-}" ] && [ ! -e "${CONDA_PREFIX}/yamlfiles" ]; then
    ln -s "${YAML_DIR}" "${CONDA_PREFIX}/yamlfiles"
fi

cat > "${YAML_DIR}/Coupled_axion.yaml" <<YAMLEOF
theory:
  coupled_axion_theory.CoupledAxionClassy:
    path: ${TARGET_DIR}
    python_path: ${YAML_DIR}
    ignore_obsolete: True
    extra_args:
      scf_potential: axion
      n_axion: 1.0
      attractor_ic_scf: 'no'
      do_shooting_scf: 'yes'
      scf_evolve_as_fluid: 'no'
      scf_evolve_like_axionCAMB: 'no'
      scf_has_perturbations: 'yes'
      use_big_theta_scf: 'no'
      use_delta_scf_over_1plusw: 'no'
      include_scf_in_delta_m: 'no'
      loop_over_background_for_closure_relation: 'yes'
      precision_loop_over_background: 1e-2
      DMDE_interaction: 0
      evolver: 0
      gauge: synchronous
      lensing: 'yes'
      non_linear: 'halofit'
      Omega_cdm: 0
      background_verbose: 0
      input_verbose: 0

params:
  H0:
    prior: {min: 50, max: 80}
    ref: {dist: norm, loc: 67.6, scale: 0.5}
    latex: H_0
  omega_b:
    prior: {min: 0.018, max: 0.026}
    ref: {dist: norm, loc: 0.0224, scale: 0.0002}
    latex: \omega_b
  n_s:
    prior: {min: 0.8, max: 1.2}
    ref: {dist: norm, loc: 0.966, scale: 0.002}
    latex: n_s
  logA:
    prior: {min: 2.5, max: 3.5}
    ref: {dist: norm, loc: 3.044, scale: 0.005}
    latex: \log(10^{10}A_s)
    drop: true
  A_s:
    value: 'lambda logA: 1e-10*np.exp(logA)'
    latex: A_s
  tau_reio:
    prior: {min: 0.01, max: 0.12}
    ref: {dist: norm, loc: 0.055, scale: 0.003}
    latex: \tau_{\rm reio}
  Omega_c:
    prior: {min: 0.2, max: 0.4}
    ref: {dist: norm, loc: 0.260, scale: 0.002}
    latex: \Omega_c

  beta_axion:
    prior: {min: 0, max: 0.15}
    ref: {dist: uniform, loc: 0.04, scale: 0.07}
    latex: \beta
  log_mphi_H0:
    prior: {min: -1.5, max: 0.35}
    ref: {dist: uniform, loc: -0.8, scale: 1.1}
    latex: \log(m_\phi/H_0)
  delta_i:
    prior: {min: 0.01, max: 1.57}
    ref: {dist: uniform, loc: 0.3, scale: 1.2}
    latex: \delta_i

  Omega_m:
    derived: 'lambda Omega_c, omega_b, H0: Omega_c + omega_b / (H0 / 100.0)**2'
    latex: \Omega_m
  f_axion:
    derived: true
    latex: f_\phi/M_P
  logf_phi:
    derived: 'lambda f_axion: np.log10(f_axion)'
    latex: \log(f_\phi/M_P)

likelihood:
  sn.union3: null
  bao.desi_dr2: null
  planck_2018_lowl.TT: null
  planck_2018_lowl.EE: null
  planck_NPIPE_highl_CamSpec.TTTEEE: null
  act_dr6_lenslike.ACTDR6LensLike: {lens_only: false, stop_at_error: True, lmax: 4000, variant: actplanck_baseline}

sampler:
  mcmc:
    covmat: ${COBAYA_PACKAGES_DIR}/Coupled_axion_Union3_0.covmat
    proposal_scale: 1.9
    learn_proposal: true
    learn_proposal_Rminus1_max: 20
    learn_proposal_Rminus1_min: 0.0
    Rminus1_stop: 0.03
    Rminus1_cl_stop: 0.15
    Rminus1_cl_level: 0.95
    oversample_power: 0.4
    drag: false
    measure_speeds: true
    max_tries: 10000
    burn_in: 0
    output_every: 60s

output: ${YAML_DIR}/chains/axion_union3
YAMLEOF

echo "Created ${YAML_DIR}/Coupled_axion.yaml"

cat > "${YAML_DIR}/coupled_axion_theory.py" <<'PYEOF'
import numpy as np
from cobaya.theories.classy import classy

class CoupledAxionClassy(classy):
    def calculate(self, state, want_derived=True, **params_values_dict):
        Omega_c     = params_values_dict.pop('Omega_c')
        beta_axion  = params_values_dict.pop('beta_axion')
        log_mphi_H0 = params_values_dict.pop('log_mphi_H0')
        delta_i     = params_values_dict.pop('delta_i')
        H0          = params_values_dict.get('H0')
        omega_b     = params_values_dict.get('omega_b')

        theta_i = np.pi - delta_i                 # our confirmed convention
        params_values_dict['omega_idm'] = Omega_c * (H0/100.0)**2
        params_values_dict['m_axion'] = 10**log_mphi_H0
        params_values_dict['Omega_scf_shoot_fa'] = 1.0 - omega_b/(H0/100.0)**2 - Omega_c - 9.2e-5
        params_values_dict['scf_parameters'] = f'{theta_i}, 0'
        params_values_dict['beta_axion'] = beta_axion
        return super().calculate(state, want_derived=want_derived, **params_values_dict)
PYEOF

echo "Created ${YAML_DIR}/coupled_axion_theory.py"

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




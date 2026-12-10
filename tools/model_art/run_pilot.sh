#!/usr/bin/env bash
# Phase 2R art pilot, unattended: finish the TRELLIS setup, then make Hamza's 3D model and preview renders.
# Safe to re-run: finished steps are skipped (pip skips installed packages, downloads are cached).
#
#   nohup setsid tools/model_art/run_pilot.sh hamza > ~/opt/pilot.log 2>&1 &
#   tail -f ~/opt/pilot.log            # progress; the last line says DONE or FAILED
#
# Needs: the `trellis` conda env (CPython 3.10, cuda-nvcc 12.4, gcc 12 from conda-forge; see CLAUDE.md),
# TRELLIS in ~/opt/TRELLIS, extension sources in ~/opt/ext, Blender on PATH.
set -uo pipefail
FIGHTER="${1:-hamza}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"
EXT="$HOME/opt/ext"
RUN="conda run --no-capture-output -n trellis"
PIP="$RUN pip install --retries 20 --timeout 120"
export TORCH_CUDA_ARCH_LIST="8.9"   # RTX 4070 Ti SUPER (Ada); speeds up the extension builds
export ATTN_BACKEND=xformers       # flash-attn is not built in this env (make_model.py sets the same)
stamp() { echo "[$(date +%H:%M:%S)] $*"; }
retry() { local n; for n in 1 2 3 4 5 6; do "$@" && return 0; stamp "retry $n: $*"; sleep 30; done; return 1; }
fail() { stamp "FAILED: $*"; exit 1; }

stamp "waiting for any earlier pip run in the trellis env to finish"
while pgrep -f "envs/trellis/bin/pip install" >/dev/null; do sleep 20; done

stamp "1/6 python packages"
retry $PIP torch==2.4.0 torchvision==0.19.0 xformers==0.0.27.post2 --index-url https://download.pytorch.org/whl/cu121 || fail "torch"
retry $PIP pillow imageio imageio-ffmpeg tqdm easydict "opencv-python-headless<4.11" "numpy<2" scipy rembg onnxruntime trimesh \
    open3d xatlas pyvista pymeshfix igraph "transformers<5" huggingface_hub spconv-cu120 moderngl "plyfile<1.1" || fail "basic packages"
retry $PIP kaolin==0.17.0 -f https://nvidia-kaolin.s3.us-east-2.amazonaws.com/torch-2.4.0_cu121.html || fail "kaolin"
retry $PIP --no-deps "$EXT/utils3d" || fail "utils3d"  # --no-deps: it would pull plyfile>=1.1 -> numpy 2

stamp "2/6 GPU extensions (compiling, ~10 min)"
build() {  # $1 = python module to test, $2 = source dir
    $RUN python -c "import torch, $1" 2>/dev/null && { stamp "  $1 already built"; return 0; }
    $RUN bash -c "export CC=\$CONDA_PREFIX/bin/x86_64-conda-linux-gnu-gcc CXX=\$CONDA_PREFIX/bin/x86_64-conda-linux-gnu-g++ \
        CUDA_HOME=\$CONDA_PREFIX; pip install --no-build-isolation '$2'"
}
build nvdiffrast.torch "$EXT/nvdiffrast" || fail "nvdiffrast build"
build diff_gaussian_rasterization "$EXT/mip-splatting/submodules/diff-gaussian-rasterization" || fail "gaussian rasterizer build"

stamp "3/6 model weights (TRELLIS, DINOv2, rembg u2net)"
retry $RUN huggingface-cli download microsoft/TRELLIS-image-large || \
    retry $RUN hf download microsoft/TRELLIS-image-large || fail "TRELLIS weights"
retry $RUN python -c "import torch; torch.hub.load('facebookresearch/dinov2', 'dinov2_vitl14_reg', pretrained=True)" || fail "DINOv2"
retry $RUN python -c "import rembg; rembg.new_session('u2net')" || fail "u2net"

stamp "4/6 import check"
$RUN python -c "
import sys; sys.path.insert(0, '$HOME/opt/TRELLIS')
import torch; from trellis.pipelines import TrellisImageTo3DPipeline; from trellis.utils import postprocessing_utils
print('torch', torch.__version__, 'cuda ok' if torch.cuda.is_available() else 'NO CUDA')" || fail "imports"

stamp "5/6 image to 3D for $FIGHTER (waits for >= 13 GB free GPU memory, up to 8 h)"
GLB="$REPO/tools/model_art/models/$FIGHTER/${FIGHTER}_raw.glb"
if [ ! -f "$GLB" ]; then
    $RUN python "$REPO/tools/model_art/make_model.py" "$FIGHTER" --wait 28800 || fail "make_model"
fi

stamp "6/6 preview renders"
PREV="$REPO/tools/model_art/models/$FIGHTER/preview"
blender -b -P "$REPO/tools/model_art/preview_model.py" -- "$GLB" "$PREV" > "$PREV.blender.log" 2>&1 || fail "blender preview (see $PREV.blender.log)"
"$HOME/anaconda3/envs/trellis/bin/python" - "$PREV" <<'EOF' || fail "contact sheet"
import sys
from pathlib import Path
from PIL import Image
d = Path(sys.argv[1])
ims = [Image.open(d / f"{n}.png").convert("RGB") for n in ("front", "three_quarter", "side", "back")]
sheet = Image.new("RGB", (sum(i.width for i in ims), max(i.height for i in ims)), (210, 212, 219))
x = 0
for im in ims:
    sheet.paste(im, (x, 0)); x += im.width
sheet.save(d / "sheet.png")
print("wrote", d / "sheet.png")
EOF
stamp "DONE: $PREV/sheet.png"

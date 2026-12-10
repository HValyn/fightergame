"""Image to 3D: turn a fighter's model sheet into a textured mesh with TRELLIS (Phase 2R, step 2).

Runs in the `trellis` conda env (TRELLIS is MIT-licensed; see docs/REDO_PLAN.md), not in `pygame`:

    conda run -n trellis python tools/model_art/make_model.py hamza [--seed 1] [--front-only]

Reads  tools/model_art/model_raw/<id>/{front,side,back}.(png|jpg)   (front is required)
Writes tools/model_art/models/<id>/<id>_raw.glb  plus the background-removed inputs it used (*_in.png).

TRELLIS lives in ~/opt/TRELLIS (override with TRELLIS_DIR). It needs ~16 GB of GPU memory, so close
other GPU work first; the script waits for the GPU if less than MIN_FREE_MB is free.
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
import time
from pathlib import Path

os.environ.setdefault("ATTN_BACKEND", "xformers")  # flash-attn isn't built in this env
os.environ.setdefault("SPCONV_ALGO", "native")  # no slow benchmark on the first run

HERE = Path(__file__).resolve().parent
TRELLIS_DIR = Path(os.environ.get("TRELLIS_DIR", Path.home() / "opt" / "TRELLIS"))
VIEWS = ("front", "side", "back")
MIN_FREE_MB = 13000


def find_views(fighter: str, views: tuple) -> list[Path]:
    raw = HERE / "model_raw" / fighter
    found = []
    for view in views:
        for ext in ("png", "jpg", "jpeg", "webp"):
            p = raw / f"{view}.{ext}"
            if p.exists():
                found.append(p)
                break
    if not found or found[0].stem != "front":
        sys.exit(f"no front image in {raw}")
    return found


def gpu_free_mb() -> int:
    out = subprocess.run(["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"],
                         capture_output=True, text=True, check=True).stdout
    return int(out.split()[0])


def wait_for_gpu(timeout_s: int) -> None:
    start = time.time()
    while (free := gpu_free_mb()) < MIN_FREE_MB:
        if time.time() - start > timeout_s:
            sys.exit(f"GPU still busy ({free} MB free, need {MIN_FREE_MB}); try again later")
        print(f"waiting for the GPU: {free} MB free, need {MIN_FREE_MB}", flush=True)
        time.sleep(60)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("fighter")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--front-only", action="store_true", help="ignore side/back views")
    ap.add_argument("--views", default=",".join(VIEWS),
                    help="comma list of views to use, e.g. front,side (leave out one that disagrees)")
    ap.add_argument("--tag", default="", help="write <id>_raw_<tag>.glb instead of <id>_raw.glb (try variants)")
    ap.add_argument("--texture", type=int, default=2048, help="texture size of the GLB")
    ap.add_argument("--wait", type=int, default=3600, help="seconds to wait for a free GPU")
    args = ap.parse_args()

    views = find_views(args.fighter, ("front",) if args.front_only else tuple(args.views.split(",")))
    out_dir = HERE / "models" / args.fighter
    out_dir.mkdir(parents=True, exist_ok=True)
    wait_for_gpu(args.wait)

    sys.path.insert(0, str(TRELLIS_DIR))
    from PIL import Image
    from trellis.pipelines import TrellisImageTo3DPipeline
    from trellis.utils import postprocessing_utils

    pipe = TrellisImageTo3DPipeline.from_pretrained("microsoft/TRELLIS-image-large")
    pipe.cuda()

    images = []
    for p in views:
        img = pipe.preprocess_image(Image.open(p))  # removes the background, crops to the figure
        img.save(out_dir / f"{p.stem}_in.png")
        images.append(img)
    print("views:", [p.name for p in views], flush=True)

    common = dict(seed=args.seed,
                  sparse_structure_sampler_params={"steps": 25, "cfg_strength": 7.5},
                  slat_sampler_params={"steps": 25, "cfg_strength": 3.0},
                  formats=["gaussian", "mesh"])
    if len(images) == 1:
        outputs = pipe.run(images[0], preprocess_image=False, **common)
    else:
        outputs = pipe.run_multi_image(images, preprocess_image=False, mode="stochastic", **common)

    glb = postprocessing_utils.to_glb(outputs["gaussian"][0], outputs["mesh"][0],
                                      simplify=0.9, texture_size=args.texture)
    path = out_dir / (f"{args.fighter}_raw_{args.tag}.glb" if args.tag else f"{args.fighter}_raw.glb")
    glb.export(path)
    print("wrote", path)


if __name__ == "__main__":
    main()

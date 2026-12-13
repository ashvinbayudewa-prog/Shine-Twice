#!/bin/bash
# Downloads Apple's Depth Anything V2 Core ML model into the app folder.
# If it fails, the app still builds and uses its simple fallback depth.
set -u
DEST="ShineTwice/DepthAnythingV2SmallF16.mlpackage"
if [ -d "$DEST" ]; then echo "Depth model already present"; exit 0; fi
python3 -m venv /tmp/hfenv && /tmp/hfenv/bin/pip install --quiet huggingface_hub || exit 0
/tmp/hfenv/bin/python - <<'PY' || echo "::warning::Depth model download failed; building without it."
from huggingface_hub import snapshot_download
import shutil, os
path = snapshot_download("apple/coreml-depth-anything-v2-small",
                         allow_patterns=["DepthAnythingV2SmallF16.mlpackage/*"],
                         local_dir="/tmp/depth")
shutil.move(os.path.join(path, "DepthAnythingV2SmallF16.mlpackage"), "ShineTwice/DepthAnythingV2SmallF16.mlpackage")
print("Depth model downloaded")
PY
exit 0

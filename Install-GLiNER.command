#!/bin/zsh
set -eu
cd "${0:A:h}"
umask 077
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
export UV_PYTHON_INSTALL_DIR="$PWD/.local-ner/python" UV_CACHE_DIR="$PWD/.local-ner/uv-cache"
export UV_NO_MODIFY_PATH=1 UV_LINK_MODE=copy PIP_DISABLE_PIP_VERSION_CHECK=1 HF_HUB_DOWNLOAD_TIMEOUT=120
mkdir -p .local-ner
print '1/4  Preparing an isolated Python 3.12 environment…'
if [[ ! -x .venv/bin/python ]]; then python3 -m venv .venv; fi
if [[ ! -x .venv/bin/uv ]]; then .venv/bin/python -m pip install --no-cache-dir --only-binary=:all: uv==0.14.0; fi
if [[ ! -x .local-ner/runtime/bin/python ]]; then
  .venv/bin/uv venv --python 3.12 .local-ner/runtime
fi
py="$PWD/.local-ner/runtime/bin/python"
print '2/4  Installing GLiNER2 and PyTorch…'
.venv/bin/uv pip install --python "$py" -r requirements.txt
.venv/bin/uv pip freeze --python "$py" > .local-ner/versions.txt
print '3/4  Downloading GLiNER2.5 Multi (1.17 GB) and verifying the weights…'
"$py" gliner_local.py --download
print '4/4  Testing English and Chinese samples offline…'
"$py" gliner_local.py --test
print "team-1.2" > .local-ner/verified
print 'Verification passed. Select GLiNER2.5 Multi in NER Lab.'
if [[ "${1:-}" != '--inside' ]]; then
  [[ -x "NER-Lab-Team.app/Contents/MacOS/NERLab" ]] || ./build.command
  open "NER-Lab-Team.app"
fi

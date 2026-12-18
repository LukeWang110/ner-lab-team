"""Offline GLiNER inference. Only --download uses the network."""
from pathlib import Path
import sys, os, json, hashlib, re, contextlib, time, argparse
for stream in (sys.stdout, sys.stdin):
    if hasattr(stream, "reconfigure"):
        stream.reconfigure(encoding="utf-8")
BASE = Path(__file__).resolve().parent
REPO = "fastino/gliner2.5-multi-v1"
REV = "7b005274e82da37dcf1f5fd9d6a2ef413c6a004c"
SHA = "c1ff4ec0bc00031c15530b8f3c33d3677f27949e6a0cb52e1247a6224b6c5395"
ROOT = BASE / ".local-ner"
MODEL = ROOT / REV
DEFAULT = ["person", "organization", "location"]
EXAMPLES = ["Alice Chen joined Northwind Labs in Seattle.", "张伟在上海加入了星河科技有限公司。"]
os.environ.update(HF_HOME=str(ROOT/"hf"), HF_HUB_DISABLE_TELEMETRY="1",
                  HF_HUB_DISABLE_IMPLICIT_TOKEN="1", TOKENIZERS_PARALLELISM="false")

def download():
    from huggingface_hub import snapshot_download
    snapshot_download(repo_id=REPO, revision=REV, local_dir=str(MODEL), token=False,
                      allow_patterns=["*.json","encoder_config/*.json","model.safetensors"])
    weights = MODEL / "model.safetensors"
    with weights.open("rb") as f:
        if hashlib.file_digest(f, "sha256").hexdigest() != SHA:
            raise ValueError("The model checksum did not match. Download the model again.")
    print("SHA-256 OK", REPO, REV)

def load():
    os.environ.update(HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1")
    from gliner2 import AutoExtractor
    import torch
    torch.set_num_threads(min(6, os.cpu_count() or 1))
    return AutoExtractor.from_pretrained(str(MODEL), map_location="cpu").eval()

def run(model, text, labels=DEFAULT, threshold=0.5):
    if not text.strip() or len(text)>240:
        raise ValueError("Enter 1 to 240 characters.")
    labels = list(dict.fromkeys(s.strip() for s in labels if s.strip()))
    if not 1 <= len(labels) <= 8 or any(len(s)>32 for s in labels) or not 0 < threshold < 1:
        raise ValueError("Enter 1 to 8 labels of up to 32 characters each and a threshold between 0 and 1.")
    split = "char" if re.search(r"[\u3400-\u9fff\uf900-\ufaff]",text) else "whitespace"
    model.set_word_splitter(split)
    t=time.perf_counter()
    raw = model.extract_entities(text, labels, threshold=threshold, include_confidence=True, include_spans=True)
    found=[]
    for label, matches in raw["entities"].items():
        for m in matches:
            a,b=int(m["start"]),int(m["end"])
            if not 0<=a<b<=len(text) or text[a:b]!=m["text"]:
                raise ValueError("The model returned offsets that do not match the input text.")
            found.append(dict(label=label, text=text[a:b], start=a, end=b, confidence=float(m["confidence"])))
    return dict(model=REPO, revision=REV, splitter=split, threshold=threshold, labels=labels,
                elapsed_ms=round((time.perf_counter()-t)*1000,2),
                entities=sorted(found,key=lambda e:(e["start"],e["end"])))

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--download",action="store_true")
    ap.add_argument("--test",action="store_true")
    ap.add_argument("--worker",action="store_true")
    ap.add_argument("--labels",default=",".join(DEFAULT))
    ap.add_argument("--threshold",default=0.5,type=float)
    args=ap.parse_args()
    if args.download:
        return download()
    out=sys.stdout
    def emit(x): print(json.dumps(x,ensure_ascii=False,allow_nan=False),file=out,flush=True)
    with contextlib.redirect_stdout(sys.stderr):
        model=load()
        if args.test:
            results=[run(model,q) for q in EXAMPLES]
            for x in results: emit(x)
            if not any(x["entities"] for x in results): raise RuntimeError("The model found no entities in either sample.")
        elif args.worker:
            for line in sys.stdin:
                try: emit(run(model,**json.loads(line)))
                except ValueError as exc: emit(dict(error=str(exc)))
                except Exception as exc: emit(dict(error=type(exc).__name__+" · Check the labels or try a shorter input."))
        else:
            emit(run(model,sys.stdin.read().rstrip("\n"),args.labels.replace("，",",").split(","),args.threshold))
if __name__=="__main__": main()

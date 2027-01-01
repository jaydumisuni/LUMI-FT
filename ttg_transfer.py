#!/usr/bin/env python3
import argparse, hashlib, json, os, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path
MAX_BYTES = 500 * 1024 * 1024
PROVIDER = "qurl.sh"
DEFAULT_TTL = "24h"
DEFAULT_DOWNLOADS = 1

def fail(msg, code=1):
    print(f"ttg-send: ERROR: {msg}", file=sys.stderr)
    raise SystemExit(code)

def sha256_file(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""): h.update(chunk)
    return h.hexdigest()

def make_archive(source, workdir):
    source = source.resolve()
    if not source.exists(): fail(f"path does not exist: {source}")
    if source.is_file() and source.suffix.lower() == ".zip": return source
    archive = workdir / f"{source.name or 'transfer'}.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        if source.is_file():
            zf.write(source, arcname=source.name)
        else:
            for p in source.rglob("*"):
                if p.is_file(): zf.write(p, arcname=str(p.relative_to(source.parent)))
    return archive

def upload_qurl(path, password, ttl, downloads):
    cmd = ["curl", "-sS", "--fail", "-T", str(path)]
    if password: cmd += ["-H", f"X-Password: {password}"]
    if ttl: cmd += ["-H", f"X-TTL: {ttl}"]
    cmd += ["-H", f"X-Downloads: {downloads}", "https://qurl.sh"]
    try: proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    except FileNotFoundError: fail("curl is required for upload")
    if proc.returncode != 0: fail((proc.stderr or proc.stdout).strip() or f"curl exited with {proc.returncode}")
    output = proc.stdout.strip()
    link = qr = None
    for line in output.splitlines():
        if "You can download your file at " in line: link = line.split("You can download your file at ",1)[1].strip()
        elif "QR Code:" in line: qr = line.split("QR Code:",1)[1].strip()
    if not link:
        for token in output.split():
            if token.startswith("https://qurl.sh/") and "/qr/" not in token:
                link = token; break
    if not link: fail(f"upload completed but no download link was detected:\n{output}")
    return link, qr

def copy_clipboard(text):
    try:
        if os.name == "nt": subprocess.run(["clip"], input=text, text=True, check=False)
        elif shutil.which("wl-copy"): subprocess.run(["wl-copy"], input=text, text=True, check=False)
        elif shutil.which("xclip"): subprocess.run(["xclip","-selection","clipboard"], input=text, text=True, check=False)
    except Exception: pass

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("path", nargs="?", default=".")
    ap.add_argument("--password", default=None)
    ap.add_argument("--ttl", default=DEFAULT_TTL)
    ap.add_argument("--downloads", type=int, default=DEFAULT_DOWNLOADS)
    ap.add_argument("--no-clipboard", action="store_true")
    args = ap.parse_args()
    if not 1 <= args.downloads <= 100: fail("--downloads must be 1..100")
    source = Path(args.path).expanduser().resolve()
    workdir = Path(tempfile.mkdtemp(prefix="ttg-transfer-"))
    try:
        archive = make_archive(source, workdir)
        size = archive.stat().st_size
        print(f"Source:   {source}")
        print(f"Archive:  {archive.name}")
        print(f"Size:     {size:,} bytes")
        if size > MAX_BYTES: fail(f"archive is {size:,} bytes; qurl.sh currently accepts at most {MAX_BYTES:,} bytes")
        digest = sha256_file(archive)
        print(f"SHA-256:  {digest}")
        print(f"Upload:   {PROVIDER}")
        link, qr = upload_qurl(archive, args.password, args.ttl, args.downloads)
        receipt = {"schema":"ttg-transfer-receipt.v1","provider":PROVIDER,"source":str(source),
                   "archive_name":archive.name,"archive_bytes":size,"sha256":digest,
                   "download_url":link,"qr_url":qr,"ttl":args.ttl,"downloads":args.downloads}
        receipt_path = source.parent / f"{archive.stem}.transfer-receipt.json"
        receipt_path.write_text(json.dumps(receipt, indent=2), encoding="utf-8")
        print(f"\nDOWNLOAD: {link}")
        if qr: print(f"QR:       {qr}")
        print(f"RECEIPT:  {receipt_path}")
        if not args.no_clipboard:
            copy_clipboard(link); print("Clipboard: download link copied")
        return 0
    finally:
        shutil.rmtree(workdir, ignore_errors=True)

if __name__ == "__main__": raise SystemExit(main())

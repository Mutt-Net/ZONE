#!/usr/bin/env python3
"""make_torrent.py - a BitTorrent v1 .torrent for a release folder, plus SHA256SUMS.txt.

  python make_torrent.py D:/ZONE_torrent/ZONE-playtest-2026-10-29 [--tracker URL ...] [--piece-mb 16]

Writes <folder>/SHA256SUMS.txt (every file, read once together with the piece hashes) and <folder>.torrent next to
the folder. No tracker by default: the torrent is not private, so clients find peers through DHT / PEX and magnet
links work; add --tracker for a tracker of your own. The torrent's name is the folder's name, so seeding from the
folder itself needs no copying.
"""
import argparse, hashlib, os, sys, time


def bencode(v):
    if isinstance(v, int):
        return b"i%de" % v
    if isinstance(v, bytes):
        return b"%d:%s" % (len(v), v)
    if isinstance(v, str):
        return bencode(v.encode("utf-8"))
    if isinstance(v, list):
        return b"l" + b"".join(bencode(x) for x in v) + b"e"
    if isinstance(v, dict):
        return b"d" + b"".join(bencode(k) + bencode(v[k]) for k in sorted(v, key=lambda k: k.encode("utf-8"))) + b"e"
    raise TypeError(type(v))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--tracker", action="append", default=[])
    ap.add_argument("--piece-mb", type=int, default=16)
    ap.add_argument("--comment", default="")
    a = ap.parse_args()
    root = os.path.abspath(a.folder)
    name = os.path.basename(root)
    piece = a.piece_mb << 20

    sums_path = os.path.join(root, "SHA256SUMS.txt")
    if os.path.exists(sums_path):
        os.remove(sums_path)
    rel = sorted(os.path.relpath(os.path.join(d, f), root) for d, _, fs in os.walk(root) for f in fs)

    # SHA256SUMS goes into the torrent too: hash the data files first, write it, then hash it last.
    pieces, buf, files, sums = [], bytearray(), [], []
    t0, done = time.time(), 0

    def feed(path, sha=None):
        nonlocal buf, done
        with open(path, "rb") as f:
            while True:
                chunk = f.read(8 << 20)
                if not chunk:
                    break
                if sha:
                    sha.update(chunk)
                buf += chunk
                done += len(chunk)
                while len(buf) >= piece:
                    pieces.append(hashlib.sha1(buf[:piece]).digest())
                    del buf[:piece]

    for r in rel:
        p = os.path.join(root, r)
        sha = hashlib.sha256()
        feed(p, sha)
        sums.append(f"{sha.hexdigest()} *{r.replace(os.sep, '/')}")
        files.append({"length": os.path.getsize(p), "path": r.replace(os.sep, "/").split("/")})
        print(f"  {r}  {done / 2**30:.1f} GB  {done / 2**20 / max(time.time() - t0, 1e-3):.0f} MB/s", flush=True)
    with open(sums_path, "w", encoding="utf-8", newline="\r\n") as s:
        s.write("\n".join(sums) + "\n")
    feed(sums_path)
    files.append({"length": os.path.getsize(sums_path), "path": ["SHA256SUMS.txt"]})
    if buf:
        pieces.append(hashlib.sha1(bytes(buf)).digest())

    meta = {
        "info": {"name": name, "piece length": piece, "pieces": b"".join(pieces), "files": files},
        "created by": "Z.O.N.E make_torrent.py",
        "creation date": int(time.time()),
    }
    if a.comment:
        meta["comment"] = a.comment
    if a.tracker:
        meta["announce"] = a.tracker[0]
        meta["announce-list"] = [[t] for t in a.tracker]
    out = root + ".torrent"
    with open(out, "wb") as f:
        f.write(bencode(meta))
    ih = hashlib.sha1(bencode(meta["info"])).hexdigest()
    total = sum(x["length"] for x in files)
    print(f"{out}: {len(files)} files, {total / 2**30:.2f} GB, {len(pieces)} pieces of {a.piece_mb} MB")
    print(f"info hash {ih}")
    print(f"magnet:?xt=urn:btih:{ih}&dn={name}" + "".join(f"&tr={t}" for t in a.tracker))


if __name__ == "__main__":
    main()

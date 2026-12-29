#!/usr/bin/env python3
"""Extract standalone system_a.img (and optional .img.gz) directly from v5 sparse super.img.

Works on Windows, Linux, and macOS with Python 3 standard library only (no lpunpack/simg2img needed).

Usage:
    python3 extract_gsi_from_spflash.py super.img
    python3 extract_gsi_from_spflash.py super.img --gzip
"""
import argparse
import gzip
import hashlib
import os
import struct
import sys


def parse_sparse_segments(f):
    magic, maj, minv, file_hdr_sz, chunk_hdr_sz, blk_sz, total_blks, total_chunks, _ = struct.unpack(
        "<IHHHHIIII", f.read(28)
    )
    if magic != 0xED26FF3A:
        raise ValueError(f"Not an Android sparse image (magic={hex(magic)})")
    if file_hdr_sz > 28:
        f.seek(file_hdr_sz - 28, 1)
    segs = []
    out_blk = 0
    for _ in range(total_chunks):
        ctype, _rsv, csz, tsz = struct.unpack("<HHII", f.read(12))
        if chunk_hdr_sz > 12:
            f.seek(chunk_hdr_sz - 12, 1)
        data_sz = tsz - chunk_hdr_sz
        if ctype == 0xCAC1:  # RAW
            segs.append((out_blk * blk_sz, (out_blk + csz) * blk_sz, "RAW", f.tell()))
            f.seek(data_sz, 1)
        elif ctype == 0xCAC2:  # FILL
            fill = f.read(4)
            segs.append((out_blk * blk_sz, (out_blk + csz) * blk_sz, "FILL", fill))
        elif ctype == 0xCAC3:  # DONT_CARE
            segs.append((out_blk * blk_sz, (out_blk + csz) * blk_sz, "DONT", b"\x00" * 4))
        else:
            raise ValueError(f"Unsupported sparse chunk type: {hex(ctype)}")
        out_blk += csz
    return segs


def read_virtual(f, segs, off, length):
    res = bytearray()
    cur = off
    rem = length
    for s, e, k, v in segs:
        if e <= cur:
            continue
        if s >= cur + rem:
            break
        a = max(cur, s)
        b = min(cur + rem, e)
        n = b - a
        if k == "RAW":
            f.seek(v + (a - s))
            res.extend(f.read(n))
        elif k == "FILL":
            pat = v * ((n + 3) // 4 + 1)
            start = (a - s) % 4
            res.extend(pat[start : start + n])
        else:
            res.extend(b"\x00" * n)
        cur += n
        rem -= n
    return bytes(res)


def find_partition(f, segs, name="system_a"):
    gmagic, _gsz, _gcsum, _max_sz, _slots, _lg_blk = struct.unpack(
        "<II32sIII", read_virtual(f, segs, 4096, 52)
    )
    if gmagic != 0x616C4467:
        raise ValueError(f"LP geometry magic mismatch: {hex(gmagic)}")
    hdr = read_virtual(f, segs, 12288, 128)
    hmagic, _hmaj, _hmin, hsz, _hcsum, tsz, _tcsum = struct.unpack("<IHHI32sI32s", hdr[:80])
    if hmagic != 0x414C5030:
        raise ValueError(f"LP header magic mismatch: {hex(hmagic)}")
    p_off, p_num, p_esz = struct.unpack("<III", hdr[80:92])
    e_off, e_num, e_esz = struct.unpack("<III", hdr[92:104])
    tables = read_virtual(f, segs, 12288 + hsz, tsz)
    exts = [struct.unpack_from("<QIQI", tables, e_off + i * e_esz) for i in range(e_num)]
    for i in range(p_num):
        nb, _attrs, first_e, num_e, _grp = struct.unpack_from("<36sIIII", tables, p_off + i * p_esz)
        pname = nb.split(b"\x00", 1)[0].decode()
        if pname == name:
            if num_e != 1:
                raise ValueError(f"Expected 1 extent for {name}, got {num_e}")
            num_sec, ttype, target_data, _src = exts[first_e]
            if ttype != 0:
                raise ValueError(f"Expected linear extent for {name}, got type {ttype}")
            return target_data * 512, num_sec * 512
    raise ValueError(f"Partition '{name}' not found")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("super_img", help="Path to sparse super.img from the SP Flash package")
    ap.add_argument("--part", default="system_a", help="Logical partition to extract (default: system_a)")
    ap.add_argument("--out", default="UZAIR_LineageOS_24.0_Lite_v5_arm64_bvN4-gsi.img", help="Output raw image path")
    ap.add_argument("--gzip", action="store_true", help="Also write <out>.gz")
    args = ap.parse_args()

    with open(args.super_img, "rb") as f:
        segs = parse_sparse_segments(f)
        start, size = find_partition(f, segs, args.part)
        print(f"Found {args.part}: offset={start}, size={size} B ({size / 1024**2:.1f} MiB)")
        h_raw = hashlib.sha256()
        h_gz = hashlib.sha256()
        out_gz_path = args.out + ".gz"
        gz_out = gzip.open(out_gz_path, "wb", compresslevel=6) if args.gzip else None
        try:
            with open(args.out, "wb") as out:
                cur = start
                end = start + size
                buf_sz = 4 * 1024 * 1024
                for s, e, k, v in segs:
                    if e <= cur:
                        continue
                    if s >= end:
                        break
                    a = max(cur, s)
                    b = min(end, e)
                    rem = b - a
                    if k == "RAW":
                        f.seek(v + (a - s))
                        while rem > 0:
                            chunk = f.read(min(buf_sz, rem))
                            out.write(chunk)
                            h_raw.update(chunk)
                            if gz_out:
                                gz_out.write(chunk)
                            rem -= len(chunk)
                    elif k == "FILL":
                        pos = (a - s) % 4
                        block = (v[pos:] + v[:pos]) * (1024 * 1024)
                        while rem > 0:
                            n = min(len(block), rem)
                            out.write(block[:n])
                            h_raw.update(block[:n])
                            if gz_out:
                                gz_out.write(block[:n])
                            rem -= n
                    else:
                        z = b"\x00" * (1024 * 1024)
                        while rem > 0:
                            n = min(len(z), rem)
                            out.write(z[:n])
                            h_raw.update(z[:n])
                            if gz_out:
                                gz_out.write(z[:n])
                            rem -= n
                    cur = b
        finally:
            if gz_out:
                gz_out.close()

    print(f"Wrote {args.out} ({os.path.getsize(args.out)} B)")
    print(f"Raw SHA-256: {h_raw.hexdigest()}")
    if args.gzip:
        with open(out_gz_path, "rb") as gf:
            for chunk in iter(lambda: gf.read(4 * 1024 * 1024), b""):
                h_gz.update(chunk)
        print(f"Wrote {out_gz_path} ({os.path.getsize(out_gz_path)} B)")
        print(f"Gzip SHA-256: {h_gz.hexdigest()}")


if __name__ == "__main__":
    main()

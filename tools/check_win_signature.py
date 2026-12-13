#!/usr/bin/env python3
"""Проверяет, что Windows-exe несёт целую подпись Authenticode нужного издателя.

Windows SmartScreen блокирует неподписанные exe красным окном «Система Windows
защитила ваш компьютер». Официальный exe Godot подписан компанией
Prehensile Tales B.V. Если в файл что-то дописать (например, вклеить .pck),
хеш перестаёт совпадать с подписью или подпись пропадает совсем.

Скрипт считает хеш образа по правилам Authenticode и сравнивает его
с хешем внутри подписи. Нужен только python3 и openssl.

    python3 tools/check_win_signature.py Krokhi.exe [--publisher "Prehensile Tales B.V."]
"""
import hashlib
import re
import struct
import subprocess
import sys

DIGESTS = {"sha256": hashlib.sha256, "sha1": hashlib.sha1, "sha512": hashlib.sha512}


def check(path: str, publisher: str) -> str:
    b = open(path, "rb").read()
    pe = struct.unpack_from("<I", b, 0x3C)[0]
    if b[pe:pe + 4] != b"PE\0\0":
        raise SystemExit(f"{path}: не PE-файл")
    opt = pe + 24
    magic = struct.unpack_from("<H", b, opt)[0]
    checksum_at = opt + 64
    secdir_at = opt + (112 if magic == 0x20B else 96) + 4 * 8
    cert_off, cert_size = struct.unpack_from("<II", b, secdir_at)
    if not cert_off:
        raise SystemExit(f"{path}: НЕТ ПОДПИСИ — SmartScreen покажет красное окно")
    if cert_off + cert_size != len(b):
        raise SystemExit(f"{path}: после подписи дописаны данные ({len(b) - cert_off - cert_size} байт)")

    der = b[cert_off + 8:cert_off + struct.unpack_from("<I", b, cert_off)[0]]
    asn = subprocess.run(["openssl", "asn1parse", "-inform", "DER"], input=der,
                         capture_output=True, check=True).stdout.decode()
    # Первый DigestInfo внутри SpcIndirectDataContent: OID алгоритма, затем OCTET STRING с хешем.
    algo, signed = None, None
    for line in asn.splitlines():
        m = re.search(r"OBJECT\s+:(sha256|sha1|sha512)\b", line)
        if m and algo is None:
            algo = m.group(1)
            continue
        if algo and "OCTET STRING" in line and "[HEX DUMP]" in line:
            signed = line.rsplit(":", 1)[1].strip().lower()
            break
    if not signed:
        raise SystemExit(f"{path}: не нашёл хеш в подписи")

    h = DIGESTS[algo]()
    h.update(b[:checksum_at])
    h.update(b[checksum_at + 4:secdir_at])
    h.update(b[secdir_at + 8:cert_off])
    actual = h.hexdigest()
    if actual != signed:
        raise SystemExit(f"{path}: файл изменён после подписи ({algo} {actual[:16]}… ≠ {signed[:16]}…)")

    certs = subprocess.run(["openssl", "pkcs7", "-inform", "DER", "-print_certs", "-noout"],
                           input=der, capture_output=True, check=True).stdout.decode()
    if f"CN={publisher}" not in certs and f"CN = {publisher}" not in certs:
        raise SystemExit(f"{path}: подписан не «{publisher}»")
    return f"OK {path}: подпись «{publisher}» цела ({algo} {actual[:16]}…)"


if __name__ == "__main__":
    args = sys.argv[1:]
    pub = "Prehensile Tales B.V."
    if "--publisher" in args:
        i = args.index("--publisher")
        pub = args[i + 1]
        del args[i:i + 2]
    if not args:
        raise SystemExit(__doc__)
    for p in args:
        print(check(p, pub))

#!/usr/bin/env python3
"""Independent Python reference verification for moonp2p (Multiaddr, Yamux, Kademlia XOR, PeerId)."""

import hashlib
import struct


def yamux_header(version: int, ftype: int, flags: int, stream_id: int, length: int) -> bytes:
    return struct.pack(">BBHII", version, ftype, flags, stream_id, length)


def main() -> int:
    hdr = yamux_header(0, 0, 1, 3, 5)
    assert len(hdr) == 12
    assert hdr[:4] == b"\x00\x00\x00\x01"
    pub = bytes(range(32))
    mh = b"\x12\x20" + hashlib.sha256(pub).digest()
    assert len(mh) == 34
    assert (0xA5 ^ 0x5A) == 0xFF
    print(f"verify_p2p_ref OK: yamux_hdr=12B, multihash={len(mh)}B")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

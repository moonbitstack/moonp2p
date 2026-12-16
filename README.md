# moonp2p

libp2p networking stack in MoonBit: `PeerId` & `Multiaddr`, Yamux & Noise XX multiplexing, `Swarm` CRDT peer-state sync (`mooncrdt`), Kademlia DHT, and GossipSub v1.1.

## Quick Start

```moonbit
test "readme_quick_start" {
  let seed : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20"
  let pid = @moonp2p.keypair_from_seed(seed[:]).peer_id()
  let ma = @moonp2p.parse_multiaddr(("/ip4/127.0.0.1/tcp/4001/p2p/" + pid.to_base58())[:])
  assert_eq(ma.protocols.length(), 3)
}
```

## Conformance

- Kademlia XOR distance, Noise/Yamux framing, and GossipSub invariants proved in `src/laws` (`moon prove src/laws`) and checked via `scripts/verify_p2p_ref.py`.

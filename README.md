<div align="center">

<img src="docs/assets/logo.svg" width="84" alt="moonp2p — Glyph One logo">

# moonp2p

**Peer-to-peer networking for MoonBit** — PeerId &amp; Multiaddr, Yamux &amp; Noise XX, Swarm CRDT sync, Kademlia DHT and GossipSub v1.1.

[**Home**](https://moonbitstack.github.io/moonp2p/) · [**Guide**](https://moonbitstack.github.io/moonp2p/guide.html) · [**API**](https://moonbitstack.github.io/moonp2p/api.html) · [**mooncakes**](https://mooncakes.io/docs/moonbitstack/moonp2p)

</div>

`moonp2p` is a small libp2p-style stack that runs entirely on MoonBit. Give it a 32-byte seed and you get an Ed25519 identity, a base58 `PeerId`, slash-delimited `Multiaddr` addresses with their compact wire form, Yamux frames and Noise XX encrypted channels, a CRDT-backed Swarm address book, a Kademlia routing table, and a GossipSub v1.1 mesh. It targets `wasm`, `wasm-gc`, `js` and `native` from the same source.

## Install

```bash
moon add moonbitstack/moonp2p
```

Import the umbrella package, and any subpackage you call directly:

```moonbit
import {
  "moonbitstack/moonp2p",
  "moonbitstack/moonp2p/id",
  "moonbitstack/moonp2p/mux",
}
```

## Quick start

```moonbit
test "readme_quick_start" {
  let seed : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20"
  let pid = @id.Keypair::from_seed(seed[:]).peer_id()
  assert_eq(pid.to_base58(), "QmVBgsUPEtaFT2tpJtMK26uFokxZtEAyxGwRdrtPd5acJB")
  let ma = @id.Multiaddr::parse(
    ("/ip4/127.0.0.1/tcp/4001/p2p/" + pid.to_base58())[:],
  )
  assert_eq(ma.encode().length(), 45)
  let gs = @pubsub.GossipSub::new(pid)
  gs.subscribe("blocks")
  let (msg, _) = gs.publish("blocks", 1UL, b"blk0")
  assert_eq(msg.message_id().length(), 32)
}
```

## Packages

| Package | What it does |
|:--|:--|
| `moonp2p` | Pure `pub using` facade re-exporting every subpackage. |
| `moonp2p/id` | Multi-key `Keypair` (Ed25519/Secp256k1/ECDSA-P256/RSA), `PeerId` (SHA-256 & inline Identity, base58btc & CIDv1), `Multiaddr` (17 protocols), `SignedEnvelope`, `PeerRecord`, `IdError`. |
| `moonp2p/mux` | `multistream-select` (`V1Lazy`), full 3-message `NoiseHandshake` XX & `NoiseSession`, `libp2p-tls` `TlsSignedKey`, stateful `YamuxConn` and open `StreamMuxer` trait. |
| `moonp2p/swarm` | `SwarmConfig`/`ConnLimits` (`@moonknob.Merge`), open `NetworkBehaviour`, `Swarm` CRDT address sync, `IdentifyInfo`/Push, `Ping`, AutoNAT v1/v2. |
| `moonp2p/relay` | Circuit Relay v2 (`RelayHop` byte/duration quotas) and deterministic `HolePuncher` (DCUtR). |
| `moonp2p/discover` | LAN mDNS (`_p2p._udp.local` TXT via `@moondns`) and WAN `RendezvousServer` (`/rendezvous/1.0.0`). |
| `moonp2p/kad` | 256 LRS k-buckets (`RoutingTable`/`KBucket`), `/ipfs/kad/1.0.0` protobuf wire RPC, `KadQuery` (iterative alpha & disjoint paths), open `RecordValidator` and `KadTable`. |
| `moonp2p/pubsub` | GossipSub v1.1 `P1`-`P7` `PeerScorer`, heartbeat mesh healing, PX/backoff and v1.2 `IDONTWANT` suppression. |
| `moonp2p/rpc` | Bounded `RequestResponse[Req, Resp]` RPC, open `RpcCodec` and IPFS `BitswapEngine` 1.2.0 (`Want-Have`/`Want-Block`). |
| `moonp2p/net` | `TcpTransport`, `QuicTransport` (QUIC v1 + WebTransport), `WebRtcTransport` and `SwarmRunner` (`@moonsync.Closable`/`AsyncClosable`). |
| `moonp2p/laws` | Nine provable Z3 SMT invariants verified by `moon prove src/laws`. |

## Identity and multiaddrs

`PeerId` is a 34-byte SHA-256 multihash: the two-byte prefix `0x12 0x20` followed by the 32-byte digest of the Ed25519 public key. Seeds are 32 bytes; `Keypair::sign` and `Keypair::verify` operate on arbitrary byte messages.

`Multiaddr` supports seven protocol segments and encodes each with its canonical varint code:

| Segment | Code | Text example |
|:--|:--|:--|
| `/ip4` | 4 | `/ip4/127.0.0.1` |
| `/ip6` | 41 | `/ip6/::1` |
| `/tcp` | 6 | `/tcp/4001` |
| `/udp` | 273 | `/udp/4001` |
| `/quic-v1` | 461 | `/quic-v1` |
| `/dns` | 53 | `/dns/bootstrap.example` |
| `/p2p` | 421 | `/p2p/Qm…` |

`Multiaddr::parse` and `Multiaddr::to_string` handle text; `Multiaddr::encode` and `Multiaddr::decode` handle binary wire bytes. Malformed input raises `IdError`.

## Multiplexing and encryption

```moonbit
test "readme_mux" {
  let seed_a : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20"
  let seed_b : Bytes = b"\x21\x22\x23\x24\x25\x26\x27\x28\x29\x2a\x2b\x2c\x2d\x2e\x2f\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x3a\x3b\x3c\x3d\x3e\x3f\x40"
  let frame : @mux.YamuxFrame = {
    version: 0,
    frame_type: @mux.YamuxType::Data,
    flags: 1,
    stream_id: 3U,
    payload: b"ping!",
  }
  let wire = @mux.encode_yamux(frame)
  assert_eq(wire.length(), 17)
  assert_eq(@mux.decode_yamux(wire[:]), frame)
  let pub_a = @mux.x25519_public(seed_a[:])
  let pub_b = @mux.x25519_public(seed_b[:])
  let s_a = @mux.NoiseSession::handshake_xx(seed_a[:], pub_b[:])
  let s_b = @mux.NoiseSession::handshake_xx(seed_b[:], pub_a[:])
  let ct = s_a.encrypt(b"secret-p2p"[:])
  assert_eq(s_b.decrypt(ct[:]), b"secret-p2p")
}
```

`YamuxFrame` is a 12-byte big-endian header (version, type, flags, stream id, length) plus payload. `NoiseSession::handshake_xx` derives a shared X25519 secret, hashes it with SHA-256 and opens a ChaCha20-Poly1305 channel; each direction keeps its own nonce counter.

## Swarm, Kademlia and GossipSub

- **Swarm** records a peer's `Multiaddr` in a CRDT document keyed by the peer's base58 id. `export_state_delta(other)` encodes the operations `other` has not seen, `apply_state_delta` applies them, and `get_synced_addr` reads the value back. `Transport` is an open trait so callers can supply their own transport kinds.
- **Kademlia** measures distance with `xor_distance` and orders peers with `cmp_distance`. `KadTable::closest_peers(target, k)` returns up to `k` peers sorted by distance; `put_record` / `get_record` keep local key-value records.
- **GossipSub** tracks subscribed topics, a per-topic mesh of peer ids and a seen-message set. `publish` returns the message and current mesh targets; `receive` accepts each message id once for subscribed topics and returns `false` for duplicates or unknown topics. Message ids are SHA-256 over the sender multihash and payload.

## Examples

`src/examples/01-p2p-mesh` wires identity, Multiaddr, Swarm CRDT sync and Noise XX together:

```bash
moon run src/examples/01-p2p-mesh --target native
```

## Conformance

CI verifies all targets on `ubuntu-26.04`, `macos-26`, and `windows-2025`, and runs a parallel `conformance` job covering `moon prove src/laws` formal invariants, `scripts/verify_p2p_ref.py`, `moon test` conformance suite.

## License

Apache-2.0.

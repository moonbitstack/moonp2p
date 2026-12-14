///|
fn main {
  let seed_a : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20"
  let seed_b : Bytes = b"\x21\x22\x23\x24\x25\x26\x27\x28\x29\x2a\x2b\x2c\x2d\x2e\x2f\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x3a\x3b\x3c\x3d\x3e\x3f\x40"
  let pid_a = @moonp2p.keypair_from_seed(seed_a[:]).peer_id()
  let pid_b = @moonp2p.keypair_from_seed(seed_b[:]).peer_id()
  try {
    let ma = @moonp2p.parse_multiaddr(
      ("/ip4/127.0.0.1/tcp/4001/p2p/" + pid_a.to_base58())[:],
    )
    let sw_a = @moonp2p.swarm(pid_a)
    let sw_b = @moonp2p.swarm(pid_b)
    sw_a.add_peer_addr(pid_a, ma, now_ms=10UL)
    let delta = sw_a.export_state_delta(sw_b)
    ignore(sw_b.apply_state_delta(delta[:]))
    let pub_b = @mux.x25519_public(seed_b[:])
    let s_a = @mux.NoiseSession::handshake_xx(seed_a[:], pub_b[:])
    let ct = s_a.encrypt(b"mesh-ready"[:])
    println(
      "01-p2p-mesh OK: ma_bytes=\{ma.encode().length()}, noise_ct=\{ct.length()}B",
    )
  } catch {
    _ => println("p2p error")
  }
}

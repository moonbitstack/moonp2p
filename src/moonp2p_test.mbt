///|
test "peer_id, multiaddr, yamux, noise_xx, swarm crdt, kad and gossipsub" {
  let seed_a : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20"
  let seed_b : Bytes = b"\x21\x22\x23\x24\x25\x26\x27\x28\x29\x2a\x2b\x2c\x2d\x2e\x2f\x30\x31\x32\x33\x34\x35\x36\x37\x38\x39\x3a\x3b\x3c\x3d\x3e\x3f\x40"
  let kp_a = @moonp2p.keypair_from_seed(seed_a[:])
  let kp_b = @moonp2p.keypair_from_seed(seed_b[:])
  let pid_a = kp_a.peer_id()
  let pid_b = kp_b.peer_id()
  let sig = kp_a.sign(b"hello-p2p"[:])
  assert_true(kp_a.verify(b"hello-p2p"[:], sig[:]))

  let ma_str = "/ip4/127.0.0.1/tcp/4001/p2p/" + pid_a.to_base58()
  let ma = @moonp2p.parse_multiaddr(ma_str[:])
  assert_eq(ma.to_string(), ma_str)
  let ma_wire = ma.encode()
  let ma2 = @id.Multiaddr::decode(ma_wire[:])
  assert_eq(ma2, ma)

  // Yamux frame round-trip
  let frame : @mux.YamuxFrame = {
    version: 0,
    frame_type: @mux.YamuxType::Data,
    flags: 1,
    stream_id: 3U,
    payload: b"ping!",
  }
  let ywire = @mux.encode_yamux(frame)
  assert_eq(ywire.length(), 17)
  let ydec = @mux.decode_yamux(ywire[:])
  assert_eq(ydec, frame)

  // Noise XX X25519 + ChaCha20-Poly1305 encrypted channel
  let pub_a = @mux.x25519_public(seed_a[:])
  let pub_b = @mux.x25519_public(seed_b[:])
  let s_a = @mux.NoiseSession::handshake_xx(seed_a[:], pub_b[:])
  let s_b = @mux.NoiseSession::handshake_xx(seed_b[:], pub_a[:])
  let ct = s_a.encrypt(b"secret-p2p"[:])
  let pt = s_b.decrypt(ct[:])
  assert_eq(pt, b"secret-p2p")

  // Swarm CRDT peer-address sync
  let sw_a = @moonp2p.swarm(pid_a)
  let sw_b = @moonp2p.swarm(pid_b)
  sw_a.add_peer_addr(pid_a, ma, now_ms=10UL)
  let delta = sw_a.export_state_delta(sw_b)
  assert_true(sw_b.apply_state_delta(delta[:]))
  assert_eq(sw_b.get_synced_addr(pid_a), Some(ma_str))

  // Kademlia XOR distance + closest_peers + record store
  let d_self = @kad.xor_distance(pid_a.bytes()[:], pid_a.bytes()[:])
  for i = 0; i < d_self.length(); i = i + 1 {
    assert_eq(d_self[i], b'\x00')
  }
  let kt = @moonp2p.kad(pid_a)
  kt.add_peer(pid_b)
  assert_eq(kt.closest_peers(pid_b.bytes()[:], 1), [pid_b])
  kt.put_record("/k/1", b"v1")
  assert_eq(kt.get_record("/k/1"), Some(b"v1"))

  // GossipSub v1.1 publish + deduplicated receive
  let gs = @moonp2p.gossipsub(pid_b)
  gs.subscribe("blocks")
  gs.graft("blocks", pid_a)
  let (msg, targets) = gs.publish("blocks", 1UL, b"blk0")
  assert_eq(targets, [pid_a])
  assert_false(gs.receive(msg))
}

///|
priv struct StubQuicTransport {}

///|
impl @swarm.Transport for StubQuicTransport with fn kind(_self) {
  @swarm.TransportKind::Quic
}

///|
impl @swarm.Transport for StubQuicTransport with fn can_dial(_self, addr) {
  addr.protocols.contains(@id.Protocol::QuicV1)
}

///|
priv struct StubTcpTransport {}

///|
impl @swarm.Transport for StubTcpTransport with fn kind(_self) {
  @swarm.TransportKind::Tcp
}

///|
impl @swarm.Transport for StubTcpTransport with fn can_dial(_self, addr) {
  for p in addr.protocols {
    if p is @id.Protocol::Tcp(_) {
      return true
    }
  }
  false
}

///|
test "multiaddr dns4/dns6/dnsaddr/ws/wss/webrtc-direct, Identify, Ping, AutoNAT, and transport dispatch" {
  let ma1 = @id.Multiaddr::parse("/dns4/node.example/tcp/443/wss")
  assert_eq(ma1.to_string(), "/dns4/node.example/tcp/443/wss")
  assert_eq(@id.Multiaddr::decode(ma1.encode()[:]), ma1)

  let ma2 = @id.Multiaddr::parse("/dns6/v6.example/udp/4001/quic-v1")
  assert_eq(ma2.to_string(), "/dns6/v6.example/udp/4001/quic-v1")
  assert_eq(@id.Multiaddr::decode(ma2.encode()[:]), ma2)

  let ma3 = @id.Multiaddr::parse("/dnsaddr/bootstrap.libp2p.io")
  assert_eq(@id.Multiaddr::decode(ma3.encode()[:]), ma3)

  let ma4 = @id.Multiaddr::parse("/ip4/203.0.113.5/udp/9090/webrtc-direct")
  assert_eq(ma4.to_string(), "/ip4/203.0.113.5/udp/9090/webrtc-direct")
  assert_eq(@id.Multiaddr::decode(ma4.encode()[:]), ma4)

  let ma5 = @id.Multiaddr::parse("/ip4/127.0.0.1/tcp/8080/ws")
  assert_eq(@id.Multiaddr::decode(ma5.encode()[:]), ma5)

  // DNSADDR TXT record parsing
  let resolved = @id.parse_dnsaddr_txt(
    b"dnsaddr=/dns4/node.example/tcp/443/wss"[:],
  )
  assert_eq(resolved, ma1)

  // Identify /ipfs/id/1.0.0 protobuf round-trip
  let info : @swarm.IdentifyInfo = {
    protocol_version: "ipfs/0.1.0",
    agent_version: "moonp2p/0.3.0",
    listen_addrs: [ma1, ma2],
    protocols: [
      @swarm.protocol_identify, @swarm.protocol_ping, @swarm.protocol_autonat,
    ],
  }
  let id_wire = info.encode()
  let id_dec = @swarm.IdentifyInfo::decode(id_wire[:])
  assert_eq(id_dec, info)

  // Ping /ipfs/ping/1.0.0 32-byte payload codec & verification
  let ping_bytes = Bytes::make(32, b'\x5a')
  let p = @swarm.ping_payload(ping_bytes[:])
  assert_true(@swarm.verify_ping(p[:], ping_bytes[:]))
  assert_false(@swarm.verify_ping(p[:], Bytes::make(32, b'\x5b')[:]))

  // AutoNAT /libp2p/autonat/1.0.0 dial + response codecs
  let dial_wire = @swarm.encode_autonat_dial([ma1, ma4])
  assert_eq(@swarm.decode_autonat_dial(dial_wire[:]), [ma1, ma4])
  let nat_resp : @swarm.AutoNatResponse = {
    status: @swarm.NatStatus::Public(ma2),
    text: "reachable",
  }
  assert_eq(
    @swarm.decode_autonat_response(@swarm.encode_autonat_response(nat_resp)[:]),
    nat_resp,
  )

  // Swarm transport registration and dispatch
  let seed : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20"
  let sw = @moonp2p.swarm(@moonp2p.keypair_from_seed(seed[:]).peer_id())
  sw.register_transport(StubQuicTransport::{ })
  sw.register_transport(StubTcpTransport::{ })
  assert_eq(sw.select_transport(ma2), Some(@swarm.TransportKind::Quic))
  assert_eq(sw.select_transport(ma1), Some(@swarm.TransportKind::Tcp))
  assert_eq(sw.select_transport(ma4), None)
}

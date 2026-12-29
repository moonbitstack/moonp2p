///|
fn seed(b : Byte) -> Bytes {
  Bytes::make(32, b)
}

///|
test "peer_id, multiaddr, yamux, noise_xx, swarm crdt, kad and gossipsub" {
  let seed_a = seed(b'\x01')
  let seed_b = seed(b'\x02')
  let kp_a = @id.Keypair::from_seed(seed_a[:])
  let kp_b = @id.Keypair::from_seed(seed_b[:])
  let pid_a = kp_a.peer_id()
  let pid_b = kp_b.peer_id()
  let sig = kp_a.sign(b"hello-p2p"[:])
  assert_true(kp_a.verify(b"hello-p2p"[:], sig[:]))

  let ma_str = "/ip4/127.0.0.1/tcp/4001/p2p/" + pid_a.to_base58()
  let ma = @id.Multiaddr::parse(ma_str[:])
  assert_eq(ma.to_string(), ma_str)
  assert_eq(@id.Multiaddr::decode(ma.encode()[:]), ma)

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
  assert_eq(@mux.decode_yamux(ywire[:]), frame)

  // Noise XX symmetric session compatibility
  let pub_a = @mux.x25519_public(seed_a[:])
  let pub_b = @mux.x25519_public(seed_b[:])
  let s_a = @mux.NoiseSession::handshake_xx(seed_a[:], pub_b[:])
  let s_b = @mux.NoiseSession::handshake_xx(seed_b[:], pub_a[:])
  let ct = s_a.encrypt(b"secret-p2p"[:])
  assert_eq(s_b.decrypt(ct[:]), b"secret-p2p")

  // Swarm CRDT peer-address sync
  let sw_a = @swarm.Swarm::new(pid_a)
  let sw_b = @swarm.Swarm::new(pid_b)
  sw_a.add_peer_addr(pid_a, ma, now_ms=10UL)
  let delta = sw_a.export_state_delta(sw_b)
  assert_true(sw_b.apply_state_delta(delta[:]))
  assert_eq(sw_b.get_synced_addr(pid_a), Some(ma_str))

  // Kademlia XOR distance + closest_peers + record store
  let d_self = @kad.xor_distance(pid_a.bytes()[:], pid_a.bytes()[:])
  for i = 0; i < d_self.length(); i = i + 1 {
    assert_eq(d_self[i], b'\x00')
  }
  let kt = @kad.KadTable::new(pid_a)
  kt.add_peer(pid_b)
  assert_eq(kt.closest_peers(pid_b.bytes()[:], 1), [pid_b])
  kt.put_record("/k/1", b"v1")
  assert_eq(kt.get_record("/k/1"), Some(b"v1"))

  // GossipSub publish + deduplicated receive
  let gs = @pubsub.GossipSub::new(pid_b)
  gs.subscribe("blocks")
  gs.graft("blocks", pid_a)
  let (msg, targets) = gs.publish("blocks", 1UL, b"blk0")
  assert_eq(targets, [pid_a])
  assert_false(gs.receive(msg))
}

///|
test "P2P10: multi-key, inline PeerId, CIDv1, extended Multiaddr, SignedEnvelope & PeerRecord" {
  let kp_ed = @id.Keypair::from_seed(seed(b'\x11')[:])
  let inline_pid = kp_ed.peer_id(inline=true)
  assert_true(inline_pid.is_inline())
  assert_eq(@id.PeerId::from_base58(inline_pid.to_base58()[:]), inline_pid)
  assert_eq(@id.PeerId::from_cid_v1(inline_pid.to_cid_v1()[:]), inline_pid)

  let kp_p256 = @id.Keypair::from_ecdsa_seed(seed(b'\x12')[:])
  let sig_p256 = kp_p256.sign(b"ecdsa-msg"[:])
  assert_true(kp_p256.verify(b"ecdsa-msg"[:], sig_p256[:]))
  let pk_dec = @id.PublicKey::decode(kp_p256.public_key().encode()[:])
  assert_true(pk_dec.verify(b"ecdsa-msg"[:], sig_p256[:]))

  let kp_k1 = @id.Keypair::from_secp256k1_seed(seed(b'\x13')[:])
  let sig_k1 = kp_k1.sign(b"secp-msg"[:])
  assert_true(kp_k1.verify(b"secp-msg"[:], sig_k1[:]))

  // Extended multiaddrs: webtransport, certhash, p2p-circuit, memory
  let wt = @id.Multiaddr::parse(
    "/ip4/127.0.0.1/udp/4433/quic-v1/webtransport/p2p-circuit",
  )
  assert_true(wt.is_relayed())
  assert_eq(@id.Multiaddr::decode(wt.encode()[:]), wt)
  let mem = @id.Multiaddr::parse("/memory/42")
  assert_eq(@id.Multiaddr::decode(mem.encode()[:]), mem)

  // SignedEnvelope & PeerRecord round-trip + monotonic seq
  let rec1 : @id.PeerRecord = {
    peer_id: kp_ed.peer_id(),
    seq: 1UL,
    addresses: [wt],
  }
  let rec2 : @id.PeerRecord = {
    peer_id: kp_ed.peer_id(),
    seq: 2UL,
    addresses: [mem],
  }
  assert_true(rec2.is_newer_than(rec1))
  let env = rec1.to_envelope(kp_ed)
  let env_dec = @id.SignedEnvelope::decode(env.encode()[:])
  assert_eq(@id.PeerRecord::from_envelope(env_dec), rec1)

  // Wrong domain rejected
  let bad_domain = try {
    ignore(env_dec.open("wrong-domain"))
    false
  } catch {
    e =>
      @moonward.ErrorClassified::error_class(e) == @moonward.ErrorClass::Refused
  }
  assert_true(bad_domain)
}

///|
test "P2P05/P2P06/P2P11: multistream V1Lazy, 3-msg Noise XX, libp2p-tls & stateful YamuxConn" {
  let supported = [@swarm.protocol_identify, @swarm.protocol_ping]
  let lazy_wire = @mux.encode_lazy_proposal(@swarm.protocol_ping)
  let (sel, _) = @mux.accept_lazy_proposal(lazy_wire[:], supported)
  assert_eq(sel, @mux.SelectResult::Selected(@swarm.protocol_ping))

  let ps = @mux.ProtocolSelect::new(supported)
  let (rej, _) = ps.handle("/unknown/1.0.0")
  assert_eq(rej, @mux.SelectResult::Rejected)

  // Full 3-message Noise XX handshake with identity binding + certhashes
  let id_i = @id.Keypair::from_seed(seed(b'\x21')[:])
  let id_r = @id.Keypair::from_seed(seed(b'\x22')[:])
  let hs_i = @mux.NoiseHandshake::new(
    true,
    id_i,
    seed(b'\x31')[:],
    seed(b'\x32')[:],
    certhashes=[b"\xaa\xbb"],
  )
  let hs_r = @mux.NoiseHandshake::new(
    false,
    id_r,
    seed(b'\x41')[:],
    seed(b'\x42')[:],
    certhashes=[b"\xcc\xdd"],
  )
  let m1 = hs_i.write_msg1()
  let m2 = hs_r.read_msg1_write_msg2(m1[:])
  let (m3, sess_i) = hs_i.read_msg2_write_msg3(m2[:])
  let sess_r = hs_r.read_msg3(m3[:])
  assert_eq(sess_i.remote_peer(), Some(id_r.peer_id()))
  assert_eq(sess_r.remote_peer(), Some(id_i.peer_id()))
  assert_eq(sess_i.remote_certhashes(), [b"\xcc\xdd"])
  assert_eq(sess_r.remote_certhashes(), [b"\xaa\xbb"])
  let ct1 = sess_i.encrypt(b"hello responder"[:])
  assert_eq(sess_r.decrypt(ct1[:]), b"hello responder")
  let ct2 = sess_r.encrypt(b"hello initiator"[:])
  assert_eq(sess_i.decrypt(ct2[:]), b"hello initiator")

  // Forged Noise payload signature rejected
  let forged : @mux.NoisePayload = {
    identity_key: id_i.public_key(),
    identity_sig: Bytes::make(64, b'\x00'),
    certhashes: [],
  }
  assert_false(forged.verify(seed(b'\x32')[:]))

  // libp2p-tls SignedKey extension verification
  let spki = b"dummy-cert-spki"
  let tsk = @mux.TlsSignedKey::sign(id_i, spki[:])
  let tsk_dec = @mux.TlsSignedKey::decode(tsk.encode()[:])
  assert_true(tsk_dec.verify(spki[:], expected_peer=id_i.peer_id()))
  assert_false(tsk_dec.verify(spki[:], expected_peer=id_r.peer_id()))

  // Stateful YamuxConn: odd/even stream IDs, flow control, half-close
  let cli = @mux.YamuxConn::new(true)
  let srv = @mux.YamuxConn::new(false)
  let (sid1, syn1) = cli.open_outbound()
  let (sid2, syn2) = cli.open_outbound()
  assert_eq(sid1, 1U)
  assert_eq(sid2, 3U)
  srv.ingest(syn1)
  srv.ingest(syn2)
  let d1 = cli.send_data(sid1, b"stream-one"[:])
  let d2 = cli.send_data(sid2, b"stream-two"[:])
  srv.ingest(d1)
  srv.ingest(d2)
  assert_eq(srv.pop_data(sid1), Some(b"stream-one"))
  assert_eq(srv.pop_data(sid2), Some(b"stream-two"))
  assert_eq(cli.send_window_of(sid1), @mux.yamux_initial_window - 10)
  let wu = srv.grant_window(sid1, 10)
  cli.ingest(wu)
  assert_eq(cli.send_window_of(sid1), @mux.yamux_initial_window)
  srv.ingest(cli.fin_stream(sid1))
  assert_eq(srv.state_of(sid1), Some(@mux.StreamState::HalfClosedRemote))
  ignore(srv.fin_stream(sid1))
  assert_eq(srv.state_of(sid1), Some(@mux.StreamState::Closed))
}

///|
priv struct EchoBehaviour {
  proto : String
}

///|
impl @swarm.NetworkBehaviour for EchoBehaviour with fn protocols(self) {
  [self.proto]
}

///|
impl @swarm.NetworkBehaviour for EchoBehaviour with fn on_connected(
  _self,
  _peer,
  _addr,
) {
  ()
}

///|
impl @swarm.NetworkBehaviour for EchoBehaviour with fn on_disconnected(
  _self,
  _peer,
) {
  ()
}

///|
impl @swarm.NetworkBehaviour for EchoBehaviour with fn on_stream(
  _self,
  _peer,
  _proto,
  payload,
) {
  Some(payload.to_owned())
}

///|
impl @swarm.NetworkBehaviour for EchoBehaviour with fn poll(_self, _now_ms) {
  []
}

///|
test "P2P04/P2P07/P2P14: SwarmConfig/ConnLimits, NetworkBehaviour, IdentifyPush & AutoNAT v2" {
  let kp_a = @id.Keypair::from_seed(seed(b'\x51')[:])
  let kp_b = @id.Keypair::from_seed(seed(b'\x52')[:])
  let kp_c = @id.Keypair::from_seed(seed(b'\x53')[:])
  let cfg = @swarm.SwarmConfig::resolve(max_connections=1, max_per_peer=1)
  let sw = @swarm.Swarm::new(kp_a.peer_id(), config=cfg)
  sw.register_behaviour(EchoBehaviour::{ proto: "/echo/1.0.0", })
  assert_eq(sw.advertised_protocols(), ["/echo/1.0.0"])

  let ma = @id.Multiaddr::parse("/ip4/203.0.113.10/tcp/4001")
  sw.notify_connected(kp_b.peer_id(), ma)
  let exceeded = try {
    sw.notify_connected(kp_c.peer_id(), ma)
    false
  } catch {
    e =>
      @moonward.ErrorClassified::error_class(e) ==
      @moonward.ErrorClass::Exceeded
  }
  assert_true(exceeded)
  assert_eq(
    sw.dispatch_stream(kp_b.peer_id(), "/echo/1.0.0", b"ping"[:]),
    Some(b"ping"),
  )

  // Majority-vote observed external address consensus
  sw.record_observed_addr(kp_b.peer_id(), ma)
  assert_eq(sw.external_addrs(min_votes=2).length(), 0)
  sw.record_observed_addr(kp_c.peer_id(), ma)
  assert_eq(sw.external_addrs(min_votes=2), [ma])

  // Identify & IdentifyPush round-trip
  let info : @swarm.IdentifyInfo = {
    protocol_version: "ipfs/0.1.0",
    agent_version: "moonp2p/0.4.0",
    listen_addrs: [ma],
    protocols: [@swarm.protocol_identify, @swarm.protocol_identify_push],
  }
  assert_eq(
    @swarm.decode_identify_push(@swarm.encode_identify_push(info)[:]),
    info,
  )

  // Ping verification
  let pbytes = Bytes::make(32, b'\x5a')
  assert_true(@swarm.verify_ping(@swarm.ping_payload(pbytes[:])[:], pbytes[:]))
  assert_false(@swarm.verify_ping(pbytes[:], Bytes::make(32, b'\x5b')[:]))

  // AutoNAT v2 anti-amplification nonce verification
  let v2 = @swarm.AutoNatV2Verifier::new()
  let req : @swarm.DialRequestV2 = { addr: ma, nonce: 0xdeadbeef12345678UL, }
  let req_dec = @swarm.DialRequestV2::decode(req.encode()[:])
  assert_eq(req_dec, req)
  v2.register(kp_b.peer_id(), req_dec)
  assert_false(v2.verify_dial_back(kp_b.peer_id(), { nonce: 1UL, }))
  assert_true(v2.verify_dial_back(kp_b.peer_id(), { nonce: req.nonce, }))
  assert_false(v2.verify_dial_back(kp_b.peer_id(), { nonce: req.nonce, }))
}

///|
test "P2P08/P2P12: Kademlia LRS k-bucket, wire RPC, iterative query & disjoint paths" {
  let me = @id.Keypair::from_seed(seed(b'\x60')[:]).peer_id()
  let bucket = @kad.KBucket::new(cap=2)
  let p1 = @id.Keypair::from_seed(seed(b'\x61')[:]).peer_id()
  let p2 = @id.Keypair::from_seed(seed(b'\x62')[:]).peer_id()
  let p3 = @id.Keypair::from_seed(seed(b'\x63')[:]).peer_id()
  assert_eq(bucket.insert(p1), @kad.InsertResult::Inserted)
  assert_eq(bucket.insert(p2), @kad.InsertResult::Inserted)
  assert_eq(bucket.insert(p3), @kad.InsertResult::Cached)
  assert_true(bucket.entries.contains(p1))
  assert_true(bucket.entries.contains(p2))
  assert_false(bucket.entries.contains(p3))
  assert_true(bucket.evict(p1))
  assert_true(bucket.entries.contains(p3))

  // Wire protobuf round-trip
  let msg : @kad.KadMessage = {
    msg_type: @kad.KadMsgType::PutValue,
    key: b"/ipns/test",
    record: Some({ key: b"/ipns/test", value: b"val", time_received: "now", }),
    closer_peers: [{ id: p1, addrs: [], }],
    provider_peers: [],
  }
  assert_eq(@kad.KadMessage::decode(msg.encode()[:]), msg)

  // Iterative query & disjoint seeds + majority value anti-poisoning
  let q = @kad.KadQuery::new(me.bytes()[:], [p1, p2, p3], k=2, alpha=2)
  let batch = q.next_batch()
  assert_eq(batch.length(), 2)
  q.ingest([], value=Some(b"truth"))
  assert_true(q.is_done())
  let lanes = @kad.disjoint_seeds([p1, p2, p3], 2)
  assert_eq(lanes.length(), 2)
  assert_eq(@kad.majority_value([b"good", b"evil", b"good"]), Some(b"good"))

  // Provider index
  let kt = @kad.KadTable::new(me)
  kt.add_provider("cid1", p1)
  assert_eq(kt.get_providers("cid1"), [p1])
}

///|
test "P2P09/P2P13: GossipSub v1.1 P1-P7 scoring, heartbeat & v1.2 IDONTWANT" {
  let me = @id.Keypair::from_seed(seed(b'\x70')[:]).peer_id()
  let good = @id.Keypair::from_seed(seed(b'\x71')[:]).peer_id()
  let sybil = @id.Keypair::from_seed(seed(b'\x72')[:]).peer_id()
  let params = @pubsub.GossipParams::resolve(
    d=2,
    d_low=1,
    d_high=3,
    idontwant_min_bytes=4,
  )
  let gs = @pubsub.GossipSub::new(me, params~)
  gs.subscribe("t")
  gs.graft("t", good)
  gs.graft("t", sybil)

  // Penalize sybil with invalid messages + IP colocation -> graylisted
  gs.scorer.set_ip_colocation(sybil, 8)
  gs.scorer.record_invalid(sybil)
  gs.scorer.record_invalid(sybil)
  assert_true(gs.scorer.is_graylisted(sybil))

  // Heartbeat prunes sybil automatically
  let emitted = gs.heartbeat(1000UL)
  assert_true(emitted.length() >= 1)
  assert_false(gs.mesh_peers("t").contains(sybil))
  assert_true(gs.mesh_peers("t").contains(good))

  // v1.2 IDONTWANT emitted for large payload and suppresses duplicate forward
  let big_msg : @pubsub.GossipMessage = {
    topic: "t",
    from: good,
    seqno: 1UL,
    data: b"large-block-payload",
  }
  let (accepted, idw) = gs.receive_validated(
    good,
    big_msg,
    @pubsub.ValidationResult::Accept,
  )
  assert_true(accepted)
  assert_true(idw is Some(@pubsub.ControlMsg::IDontWant(_)))
  gs.handle_idontwant(good, [big_msg.message_id()])
  assert_true(gs.should_skip_forward(good, big_msg.message_id()))
}

///|
test "P2P15/P2P16/P2P17/P2P18/P2P19: Relay v2, DCUtR, mDNS, Rendezvous, RPC, Bitswap & SwarmRunner" {
  let src = @id.Keypair::from_seed(seed(b'\x81')[:]).peer_id()
  let dst = @id.Keypair::from_seed(seed(b'\x82')[:]).peer_id()
  let obs = @id.Multiaddr::parse("/ip4/198.51.100.1/tcp/4001")

  // Circuit Relay v2 quota enforcement
  let hop = @relay.RelayHop::new(default_limit={
    duration_ms: 5000UL,
    data_bytes: 100UL,
  })
  let (rs, _) = hop.reserve(dst, [obs], b"voucher", 0UL)
  assert_eq(rs, @relay.RelayStatus::Ok)
  assert_eq(hop.connect(src, dst, 10UL), @relay.RelayStatus::Ok)
  assert_eq(hop.forward(src, dst, 60UL, 100UL), @relay.RelayStatus::Ok)
  assert_eq(
    hop.forward(src, dst, 50UL, 200UL),
    @relay.RelayStatus::ResourceLimitExceeded,
  )

  // DCUtR deterministic RTT synchronization
  let hp_a = @relay.HolePuncher::new([obs])
  let hp_b = @relay.HolePuncher::new([obs])
  let c1 = hp_a.start(1000L)
  let c2 = hp_b.handle_connect(c1)
  let (sync_msg, sched) = hp_a.finish_connect(c2, 1200L)
  assert_eq(sched.rtt_ns, 200L)
  assert_eq(sched.dial_at_ns, 1300L)
  assert_eq(@relay.HolePunchMsg::decode(sync_msg.encode()[:]), sync_msg)

  // mDNS _p2p._udp.local TXT discovery
  let q_pkt = @discover.build_mdns_query()
  assert_true(q_pkt.length() > 12)
  let ann_pkt = @discover.build_mdns_announce("node1", [obs])
  assert_eq(@discover.parse_mdns_announce(ann_pkt[:]), [obs])

  // Rendezvous TTL & pagination cookie
  let rv = @discover.RendezvousServer::new()
  ignore(rv.register("app", src, [obs], 0UL, ttl_ms=1000UL))
  ignore(rv.register("app", dst, [obs], 0UL, ttl_ms=2000UL))
  let page1 = rv.discover("app", 500UL, limit=1)
  assert_eq(page1.registrations.length(), 1)
  assert_true(page1.cookie is Some(_))
  let page2 = rv.discover(
    "app",
    500UL,
    limit=1,
    cookie=page1.cookie.unwrap()[:],
  )
  assert_eq(page2.registrations.length(), 1)
  assert_eq(rv.discover("app", 1500UL).registrations.length(), 1)

  // RequestResponse timeout & concurrency cap
  let rpc = @rpc.RequestResponse::new(
    "/app/echo/1",
    fn(s : Bytes) { s },
    raw => raw.to_owned(),
    timeout_ms=500UL,
    max_concurrent=1,
  )
  let (rid, req_wire) = rpc.send_request(dst, b"hi", 100UL)
  assert_eq(req_wire, b"hi")
  assert_eq(rpc.in_flight(), 1)
  let cap_hit = try {
    ignore(rpc.send_request(dst, b"hi2", 100UL))
    false
  } catch {
    e =>
      @moonward.ErrorClassified::error_class(e) ==
      @moonward.ErrorClass::Exceeded
  }
  assert_true(cap_hit)
  assert_eq(rpc.receive_response(rid, b"ok"[:]), b"ok")
  assert_eq(rpc.in_flight(), 0)

  // Bitswap 1.2.0 Want-Have probe -> single Want-Block pull
  let leech = @rpc.BitswapEngine::new()
  let seed_node = @rpc.BitswapEngine::new()
  seed_node.put_block(b"cid-a", b"block-data")
  let probe = leech.probe_have([b"cid-a", b"cid-b"])
  let probe_dec = @rpc.BitswapMsg::decode(probe.encode()[:])
  let pres_reply = seed_node.handle(probe_dec)
  let want_blk = leech.select_blocks(dst, pres_reply.presences)
  assert_eq(want_blk.wantlist.length(), 1)
  assert_eq(want_blk.wantlist[0].cid, b"cid-a")
  assert_eq(want_blk.wantlist[0].want_type, @rpc.WantType::Block)
  let blk_reply = seed_node.handle(want_blk)
  ignore(leech.handle(blk_reply))
  assert_eq(leech.get_block(b"cid-a"), Some(b"block-data"))

  // SwarmRunner multi-transport selection + Closable
  let runner = @net.SwarmRunner::new(src)
  assert_eq(runner.select_transport(obs), Some(@swarm.TransportKind::Tcp))
  assert_eq(
    runner.select_transport(
      @id.Multiaddr::parse("/ip4/127.0.0.1/udp/4433/quic-v1/webtransport"),
    ),
    Some(@swarm.TransportKind::Quic),
  )
  assert_eq(
    runner.select_transport(
      @id.Multiaddr::parse("/ip4/127.0.0.1/udp/9000/webrtc-direct"),
    ),
    Some(@swarm.TransportKind::WebRtc),
  )
  @moonsync.Closable::close_sync(runner)
  assert_true(runner.is_closed())
  assert_eq(runner.select_transport(obs), None)
}

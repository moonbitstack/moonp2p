// Browser glue for the docs site: every export is a thin JSON wrapper over
// the published moonp2p packages, compiled to JS in the Docs workflow.

///|
let kad_tables : Map[String, @kad.KadTable] = Map([])

///|
let kad_locals : Map[String, @id.PeerId] = Map([])

///|
let gossip_nodes : Map[String, @pubsub.GossipSub] = Map([])

///|
let gossip_peers : Map[String, @id.PeerId] = Map([])

///|
let gossip_last : Map[String, @pubsub.GossipMessage] = Map([])

///|
fn json_escape(s : String) -> String {
  let raw = @utf8.encode(s)
  let out = Buffer()
  for i = 0; i < raw.length(); i = i + 1 {
    let b = raw[i]
    match b {
      b'"' => {
        out.write_byte(b'\\')
        out.write_byte(b'"')
      }
      b'\\' => {
        out.write_byte(b'\\')
        out.write_byte(b'\\')
      }
      b'\n' => {
        out.write_byte(b'\\')
        out.write_byte(b'n')
      }
      b'\r' => {
        out.write_byte(b'\\')
        out.write_byte(b'r')
      }
      b'\t' => {
        out.write_byte(b'\\')
        out.write_byte(b't')
      }
      _ => out.write_byte(b)
    }
  }
  String::from_array(
    out.to_bytes().to_array().map(fn(x) { x.to_int().to_char().unwrap() }),
  )
}

///|
fn fail(msg : String) -> String {
  "{\"ok\":false,\"error\":\"" + json_escape(msg) + "\"}"
}

///|
fn hex_of(bs : BytesView) -> String {
  let out = Buffer()
  for i = 0; i < bs.length(); i = i + 1 {
    let v = bs[i].to_int()
    let hi = v / 16
    let lo = v % 16
    out.write_byte((if hi < 10 { 48 + hi } else { 87 + hi }).to_byte())
    out.write_byte((if lo < 10 { 48 + lo } else { 87 + lo }).to_byte())
  }
  String::from_array(
    out.to_bytes().to_array().map(fn(x) { x.to_int().to_char().unwrap() }),
  )
}

///|
fn byte_of_hex_pair(hi : Int32, lo : Int32) -> Byte {
  (hi * 16 + lo).to_byte()
}

///|
fn seed_of_hex(hex : String) -> Bytes? {
  if hex.length() != 64 {
    return None
  }
  let out = Buffer()
  let mut hi = -1
  for ch in hex {
    let code = ch.to_int()
    let v = if code >= 48 && code <= 57 {
      code - 48
    } else if code >= 97 && code <= 102 {
      code - 87
    } else if code >= 65 && code <= 90 {
      code - 55
    } else {
      -1
    }
    if v < 0 {
      return None
    }
    if hi < 0 {
      hi = v
    } else {
      out.write_byte(byte_of_hex_pair(hi, v))
      hi = -1
    }
  }
  if hi >= 0 {
    None
  } else {
    Some(out.to_bytes())
  }
}

///|
fn bytes_of_hex(hex : String) -> Bytes? {
  if hex.length() % 2 != 0 {
    return None
  }
  let out = Buffer()
  let mut hi = -1
  for ch in hex {
    let code = ch.to_int()
    let v = if code >= 48 && code <= 57 {
      code - 48
    } else if code >= 97 && code <= 102 {
      code - 87
    } else if code >= 65 && code <= 90 {
      code - 55
    } else {
      -1
    }
    if v < 0 {
      return None
    }
    if hi < 0 {
      hi = v
    } else {
      out.write_byte(byte_of_hex_pair(hi, v))
      hi = -1
    }
  }
  if hi >= 0 {
    None
  } else {
    Some(out.to_bytes())
  }
}

///|
fn peer_of_seed(seed : Bytes) -> @id.PeerId {
  @moonp2p.keypair_from_seed(seed[:]).peer_id()
}

///|
fn seed_for(seed_hex : String) -> Bytes? {
  seed_of_hex(seed_hex)
}

///|
#export_name("moonp2p_peer_from_seed")
pub fn peer_from_seed(seed_hex : String) -> String {
  match seed_for(seed_hex) {
    None => fail("seed must be 64 hex characters (32 bytes)")
    Some(seed) => {
      let pid = peer_of_seed(seed)
      "{\"ok\":true,\"peerId\":\"" +
      pid.to_base58() +
      "\",\"multihashHex\":\"" +
      hex_of(pid.bytes()[:]) +
      "\",\"multihashBytes\":" +
      pid.bytes().length().to_string() +
      "}"
    }
  }
}

///|
#export_name("moonp2p_peer_from_base58")
pub fn peer_from_base58(text : String) -> String {
  let pid = @id.PeerId::from_base58(text[:]) catch {
    @id.IdError::InvalidPeerId(m) => return fail(m)
    _ => return fail("invalid base58 peer id")
  }
  "{\"ok\":true,\"peerId\":\"" +
  pid.to_base58() +
  "\",\"multihashBytes\":" +
  pid.bytes().length().to_string() +
  "}"
}

///|
#export_name("moonp2p_parse_multiaddr")
pub fn parse_multiaddr(text : String) -> String {
  let ma = @moonp2p.parse_multiaddr(text[:]) catch {
    @id.IdError::InvalidMultiaddr(m) => return fail(m)
    _ => return fail("invalid multiaddr")
  }
  let wire = ma.encode()
  "{\"ok\":true,\"text\":\"" +
  json_escape(ma.to_string()) +
  "\",\"wireHex\":\"" +
  hex_of(wire[:]) +
  "\",\"wireBytes\":" +
  wire.length().to_string() +
  "}"
}

///|
#export_name("moonp2p_decode_multiaddr")
pub fn decode_multiaddr(hex : String) -> String {
  match bytes_of_hex(hex) {
    None => fail("wire bytes must be hex")
    Some(raw) => {
      let ma = @id.Multiaddr::decode(raw[:]) catch {
        @id.IdError::InvalidMultiaddr(m) => return fail(m)
        _ => return fail("invalid multiaddr bytes")
      }
      let wire = ma.encode()
      "{\"ok\":true,\"text\":\"" +
      json_escape(ma.to_string()) +
      "\",\"wireHex\":\"" +
      hex_of(wire[:]) +
      "\",\"wireBytes\":" +
      wire.length().to_string() +
      "}"
    }
  }
}

///|
#export_name("moonp2p_sign_verify")
pub fn sign_verify(seed_hex : String, message : String) -> String {
  match seed_for(seed_hex) {
    None => fail("seed must be 64 hex characters (32 bytes)")
    Some(seed) => {
      let kp = @moonp2p.keypair_from_seed(seed[:])
      let sig = kp.sign(@utf8.encode(message)[:])
      let msg_bytes = @utf8.encode(message)
      let ok = kp.verify(msg_bytes[:], sig[:])
      "{\"ok\":true,\"signatureHex\":\"" +
      hex_of(sig[:]) +
      "\",\"signatureBytes\":" +
      sig.length().to_string() +
      ",\"verified\":" +
      (if ok { "true" } else { "false" }) +
      "}"
    }
  }
}

///|
#export_name("moonp2p_yamux_demo")
pub fn yamux_demo(payload : String) -> String {
  let frame : @mux.YamuxFrame = {
    version: 0,
    frame_type: @mux.YamuxType::Data,
    flags: 1,
    stream_id: 3U,
    payload: @utf8.encode(payload),
  }
  let wire = @mux.encode_yamux(frame)
  let back = @mux.decode_yamux(wire[:]) catch {
    @mux.MuxError::InvalidFrame(m) => return fail(m)
    _ => return fail("yamux decode failed")
  }
  let kind = match back.frame_type {
    @mux.YamuxType::Data => "Data"
    @mux.YamuxType::WindowUpdate => "WindowUpdate"
    @mux.YamuxType::Ping => "Ping"
    @mux.YamuxType::GoAway => "GoAway"
  }
  "{\"ok\":true,\"hex\":\"" +
  hex_of(wire[:]) +
  "\",\"bytes\":" +
  wire.length().to_string() +
  ",\"type\":\"" +
  kind +
  "\",\"flags\":" +
  back.flags.to_string() +
  ",\"streamId\":" +
  back.stream_id.to_string() +
  ",\"payload\":\"" +
  json_escape(payload) +
  "\"}"
}

///|
#export_name("moonp2p_noise_demo")
pub fn noise_demo(
  seed_a_hex : String,
  seed_b_hex : String,
  message : String,
) -> String {
  match (seed_for(seed_a_hex), seed_for(seed_b_hex)) {
    (Some(seed_a), Some(seed_b)) => {
      let pub_a = @mux.x25519_public(seed_a[:]) catch {
        _ => return fail("x25519 public failed")
      }
      let pub_b = @mux.x25519_public(seed_b[:]) catch {
        _ => return fail("x25519 public failed")
      }
      let s_a = @mux.NoiseSession::handshake_xx(seed_a[:], pub_b[:]) catch {
        @mux.MuxError::NoiseError(m) => return fail(m)
        _ => return fail("noise handshake failed")
      }
      let s_b = @mux.NoiseSession::handshake_xx(seed_b[:], pub_a[:]) catch {
        @mux.MuxError::NoiseError(m) => return fail(m)
        _ => return fail("noise handshake failed")
      }
      let plain = @utf8.encode(message)
      let ct = s_a.encrypt(plain[:])
      let pt = s_b.decrypt(ct[:]) catch {
        @mux.MuxError::NoiseError(m) => return fail(m)
        _ => return fail("noise decrypt failed")
      }
      let matched = pt == plain
      "{\"ok\":true,\"pubAHex\":\"" +
      hex_of(pub_a[:]) +
      "\",\"cipherHex\":\"" +
      hex_of(ct[:]) +
      "\",\"cipherBytes\":" +
      ct.length().to_string() +
      ",\"plain\":\"" +
      json_escape(message) +
      "\",\"matched\":" +
      (if matched { "true" } else { "false" }) +
      "}"
    }
    _ => fail("seeds must be 64 hex characters (32 bytes)")
  }
}

///|
#export_name("moonp2p_swarm_demo")
pub fn swarm_demo(
  seed_a_hex : String,
  seed_b_hex : String,
  addr : String,
) -> String {
  match (seed_for(seed_a_hex), seed_for(seed_b_hex)) {
    (Some(seed_a), Some(seed_b)) => {
      let pid_a = peer_of_seed(seed_a)
      let pid_b = peer_of_seed(seed_b)
      let ma = @moonp2p.parse_multiaddr(addr[:]) catch {
        @id.IdError::InvalidMultiaddr(m) => return fail(m)
        _ => return fail("invalid multiaddr")
      }
      let sw_a = @moonp2p.swarm(pid_a)
      let sw_b = @moonp2p.swarm(pid_b)
      sw_a.add_peer_addr(pid_a, ma, now_ms=10UL)
      let delta = sw_a.export_state_delta(sw_b)
      let applied = sw_b.apply_state_delta(delta[:])
      let synced = sw_b.get_synced_addr(pid_a).unwrap_or("")
      "{\"ok\":true,\"peerCount\":" +
      sw_a.peer_count().to_string() +
      ",\"deltaBytes\":" +
      delta.length().to_string() +
      ",\"deltaHex\":\"" +
      hex_of(delta[:]) +
      "\",\"applied\":" +
      (if applied { "true" } else { "false" }) +
      ",\"syncedAddr\":\"" +
      json_escape(synced) +
      "\"}"
    }
    _ => fail("seeds must be 64 hex characters (32 bytes)")
  }
}

///|
#export_name("moonp2p_kad_create")
pub fn kad_create(id : String, seed_hex : String) -> String {
  match seed_for(seed_hex) {
    None => fail("seed must be 64 hex characters (32 bytes)")
    Some(seed) => {
      let pid = peer_of_seed(seed)
      kad_locals[id] = pid
      kad_tables[id] = @moonp2p.kad(pid)
      "{\"ok\":true,\"peerId\":\"" + pid.to_base58() + "\"}"
    }
  }
}

///|
fn leading_zero_bits(a : BytesView, b : BytesView) -> Int32 {
  let d = @kad.xor_distance(a, b)
  let mut bits = 0
  for i = 0; i < d.length(); i = i + 1 {
    let v = d[i].to_int()
    if v == 0 {
      bits = bits + 8
    } else {
      let mut mask = 128
      while v < mask {
        bits = bits + 1
        mask = mask / 2
      }
      return bits
    }
  }
  bits
}

///|
#export_name("moonp2p_kad_add")
pub fn kad_add(id : String, seed_hex : String) -> String {
  match (kad_tables.get(id), seed_for(seed_hex)) {
    (Some(kt), Some(seed)) => {
      let pid = peer_of_seed(seed)
      let me = kad_locals.get(id).unwrap()
      kt.add_peer(pid)
      let count = kt.closest_peers(me.bytes()[:], 4096).length()
      "{\"ok\":true,\"peerId\":\"" +
      pid.to_base58() +
      "\",\"bucket\":" +
      leading_zero_bits(pid.bytes()[:], me.bytes()[:]).to_string() +
      ",\"count\":" +
      count.to_string() +
      "}"
    }
    (None, _) => fail("kad table not created")
    (_, None) => fail("seed must be 64 hex characters (32 bytes)")
  }
}

///|
#export_name("moonp2p_kad_query")
pub fn kad_query(id : String, target_seed_hex : String, k : Int32) -> String {
  match (kad_tables.get(id), kad_locals.get(id), seed_for(target_seed_hex)) {
    (Some(kt), Some(me), Some(seed)) => {
      let target = peer_of_seed(seed)
      let all = kt.closest_peers(me.bytes()[:], 4096)
      let scored : Array[(@id.PeerId, Bytes)] = all.map(fn(p) {
        (p, @kad.xor_distance(p.bytes()[:], target.bytes()[:]))
      })
      scored.sort_by(fn(a, b) { @kad.cmp_distance(a.1[:], b.1[:]) })
      let rows = StringBuilder()
      for i = 0; i < scored.length(); i = i + 1 {
        let p = scored[i].0
        if i > 0 {
          rows.write_string(",")
        }
        rows.write_string(
          "{\"peerId\":\"" +
          p.to_base58() +
          "\",\"distanceHex\":\"" +
          hex_of(scored[i].1[:]) +
          "\",\"bucket\":" +
          leading_zero_bits(p.bytes()[:], me.bytes()[:]).to_string() +
          ",\"closest\":" +
          (if i < k { "true" } else { "false" }) +
          "}",
        )
      }
      "{\"ok\":true,\"me\":\"" +
      me.to_base58() +
      "\",\"target\":\"" +
      target.to_base58() +
      "\",\"targetPeerId\":\"" +
      target.to_base58() +
      "\",\"peers\":[" +
      rows.to_string() +
      "]}"
    }
    (None, _, _) => fail("kad table not created")
    (_, None, _) => fail("kad table not created")
    (_, _, None) => fail("seed must be 64 hex characters (32 bytes)")
  }
}

///|
#export_name("moonp2p_kad_put")
pub fn kad_put(id : String, key : String, value : String) -> String {
  match kad_tables.get(id) {
    None => fail("kad table not created")
    Some(kt) => {
      kt.put_record(key, @utf8.encode(value))
      let stored = match kt.get_record(key) {
        Some(v) => @utf8.decode(v[:]) catch { _ => "" }
        None => ""
      }
      "{\"ok\":true,\"key\":\"" +
      json_escape(key) +
      "\",\"value\":\"" +
      json_escape(stored) +
      "\"}"
    }
  }
}

///|
fn gossip_register(id : String, seed_hex : String) -> String {
  match seed_for(seed_hex) {
    None => fail("seed must be 64 hex characters (32 bytes)")
    Some(seed) => {
      let pid = peer_of_seed(seed)
      gossip_peers[id] = pid
      gossip_nodes[id] = @moonp2p.gossipsub(pid)
      "{\"ok\":true,\"peerId\":\"" + pid.to_base58() + "\"}"
    }
  }
}

///|
#export_name("moonp2p_gossip_create")
pub fn gossip_create(id : String, seed_hex : String) -> String {
  gossip_register(id, seed_hex)
}

///|
#export_name("moonp2p_gossip_subscribe")
pub fn gossip_subscribe(id : String, topic : String) -> String {
  match gossip_nodes.get(id) {
    None => fail("gossip node not created")
    Some(gs) => {
      gs.subscribe(topic)
      "{\"ok\":true}"
    }
  }
}

///|
#export_name("moonp2p_gossip_graft")
pub fn gossip_graft(
  id : String,
  topic : String,
  peer_seed_hex : String,
) -> String {
  match (gossip_nodes.get(id), seed_for(peer_seed_hex)) {
    (Some(gs), Some(seed)) => {
      let peer = peer_of_seed(seed)
      gs.graft(topic, peer)
      "{\"ok\":true,\"peerId\":\"" + peer.to_base58() + "\"}"
    }
    (None, _) => fail("gossip node not created")
    (_, None) => fail("seed must be 64 hex characters (32 bytes)")
  }
}

///|
#export_name("moonp2p_gossip_prune")
pub fn gossip_prune(
  id : String,
  topic : String,
  peer_seed_hex : String,
) -> String {
  match (gossip_nodes.get(id), seed_for(peer_seed_hex)) {
    (Some(gs), Some(seed)) => {
      let peer = peer_of_seed(seed)
      gs.prune(topic, peer)
      "{\"ok\":true,\"peerId\":\"" + peer.to_base58() + "\"}"
    }
    (None, _) => fail("gossip node not created")
    (_, None) => fail("seed must be 64 hex characters (32 bytes)")
  }
}

///|
#export_name("moonp2p_gossip_publish")
pub fn gossip_publish(id : String, topic : String, data : String) -> String {
  match (gossip_nodes.get(id), gossip_peers.get(id)) {
    (Some(gs), Some(pid)) => {
      let (msg, targets) = gs.publish(topic, 1UL, @utf8.encode(data))
      gossip_last[id] = msg
      let names = StringBuilder()
      for i = 0; i < targets.length(); i = i + 1 {
        if i > 0 {
          names.write_string(",")
        }
        names.write_string("\"" + targets[i].to_base58() + "\"")
      }
      "{\"ok\":true,\"from\":\"" +
      pid.to_base58() +
      "\",\"topic\":\"" +
      json_escape(topic) +
      "\",\"data\":\"" +
      json_escape(data) +
      "\",\"messageIdHex\":\"" +
      hex_of(msg.message_id()[:]) +
      "\",\"targets\":[" +
      names.to_string() +
      "]}"
    }
    (None, _) => fail("gossip node not created")
    (_, None) => fail("gossip node not created")
  }
}

///|
#export_name("moonp2p_gossip_deliver")
pub fn gossip_deliver(to_id : String, from_id : String) -> String {
  match (gossip_nodes.get(to_id), gossip_last.get(from_id)) {
    (Some(gs), Some(msg)) => {
      let delivered = gs.receive(msg)
      "{\"ok\":true,\"delivered\":" +
      (if delivered { "true" } else { "false" }) +
      "}"
    }
    (None, _) => fail("gossip node not created")
    (_, None) => fail("publish a message from the source node first")
  }
}

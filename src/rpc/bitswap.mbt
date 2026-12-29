///|
/// IPFS Bitswap 1.2.0 protocol identifier.
pub let protocol_bitswap : String = "/ipfs/bitswap/1.2.0"

///|
/// Bitswap 1.2.0 wantlist entry type (`Block` or `Have`).
#derive(Eq, Debug)
pub(all) enum WantType {
  Block
  Have
}

///|
/// Bitswap 1.2.0 block presence feedback (`Have` or `DontHave`).
#derive(Eq, Debug)
pub(all) enum PresenceType {
  Have
  DontHave
}

///|
/// Entry in a Bitswap 1.2.0 wantlist.
#derive(Eq, Debug)
pub(all) struct WantEntry {
  cid : Bytes
  priority : Int32
  cancel : Bool
  want_type : WantType
  send_dont_have : Bool
}

///|
/// Presence response for a probed CID.
#derive(Eq, Debug)
pub(all) struct BlockPresence {
  cid : Bytes
  presence : PresenceType
}

///|
/// Bitswap 1.2.0 wire message carrying wantlist, raw blocks, and block presences.
#derive(Eq, Debug)
pub(all) struct BitswapMsg {
  wantlist : Array[WantEntry]
  blocks : Array[(Bytes, Bytes)]
  presences : Array[BlockPresence]
}

///|
/// Encode a `BitswapMsg` using protobuf wire bytes.
pub fn BitswapMsg::encode(self : BitswapMsg) -> Bytes {
  let w = @wire.Writer::new()
  let wl = @wire.Writer::new()
  for entry in self.wantlist {
    let ew = @wire.Writer::new()
    ew.bytes_(1, entry.cid)
    ew.int32(2, entry.priority)
    ew.bool_(3, entry.cancel)
    ew.enum_(
      4,
      match entry.want_type {
        Block => 0
        Have => 1
      },
    )
    ew.bool_(5, entry.send_dont_have)
    wl.bytes_(1, ew.to_bytes())
  }
  if self.wantlist.length() > 0 {
    w.bytes_(1, wl.to_bytes())
  }
  for blk in self.blocks {
    let bw = @wire.Writer::new()
    bw.bytes_(1, blk.0)
    bw.bytes_(2, blk.1)
    w.bytes_(3, bw.to_bytes())
  }
  for pr in self.presences {
    let pw = @wire.Writer::new()
    pw.bytes_(1, pr.cid)
    pw.enum_(
      2,
      match pr.presence {
        Have => 0
        DontHave => 1
      },
    )
    w.bytes_(4, pw.to_bytes())
  }
  w.to_bytes()
}

///|
/// Decode a `BitswapMsg` from protobuf wire bytes.
pub fn BitswapMsg::decode(raw : BytesView) -> BitswapMsg raise RpcError {
  let r = @wire.ViewReader::new(raw)
  let wantlist : Array[WantEntry] = []
  let blocks : Array[(Bytes, Bytes)] = []
  let presences : Array[BlockPresence] = []
  while !r.eof() {
    let (field, wt) = r.read_tag() catch {
      _ => raise Malformed("bad bitswap tag")
    }
    match (field, wt) {
      (1, @wire.WireType::LengthDelimited) => {
        let wl_bytes = r.read_bytes() catch {
          _ => raise Malformed("bad wantlist")
        }
        let wr = @wire.ViewReader::new(wl_bytes[:])
        while !wr.eof() {
          let (wf, wwt) = wr.read_tag() catch {
            _ => raise Malformed("bad wantlist tag")
          }
          match (wf, wwt) {
            (1, @wire.WireType::LengthDelimited) => {
              let eb = wr.read_bytes() catch {
                _ => raise Malformed("bad want entry")
              }
              let er = @wire.ViewReader::new(eb[:])
              let mut cid : Bytes = b""
              let mut priority = 1
              let mut cancel = false
              let mut want_type = WantType::Block
              let mut send_dont_have = false
              while !er.eof() {
                let (ef, ewt) = er.read_tag() catch {
                  _ => raise Malformed("bad entry tag")
                }
                match (ef, ewt) {
                  (1, @wire.WireType::LengthDelimited) =>
                    cid = er.read_bytes() catch {
                      _ => raise Malformed("bad cid")
                    }
                  (2, @wire.WireType::Varint) =>
                    priority = er.read_int32() catch {
                      _ => raise Malformed("bad priority")
                    }
                  (3, @wire.WireType::Varint) =>
                    cancel = er.read_bool() catch {
                      _ => raise Malformed("bad cancel")
                    }
                  (4, @wire.WireType::Varint) => {
                    let t = er.read_int32() catch {
                      _ => raise Malformed("bad want_type")
                    }
                    want_type = if t == 1 {
                      WantType::Have
                    } else {
                      WantType::Block
                    }
                  }
                  (5, @wire.WireType::Varint) =>
                    send_dont_have = er.read_bool() catch {
                      _ => raise Malformed("bad send_dont_have")
                    }
                  _ =>
                    er.skip(ewt) catch {
                      _ => raise Malformed("bad entry field")
                    }
                }
              }
              wantlist.push({
                cid,
                priority,
                cancel,
                want_type,
                send_dont_have,
              })
            }
            _ =>
              wr.skip(wwt) catch {
                _ => raise Malformed("bad wantlist field")
              }
          }
        }
      }
      (3, @wire.WireType::LengthDelimited) => {
        let bb = r.read_bytes() catch { _ => raise Malformed("bad block") }
        let br = @wire.ViewReader::new(bb[:])
        let mut cid : Bytes = b""
        let mut data : Bytes = b""
        while !br.eof() {
          let (bf, bwt) = br.read_tag() catch {
            _ => raise Malformed("bad block tag")
          }
          match (bf, bwt) {
            (1, @wire.WireType::LengthDelimited) =>
              cid = br.read_bytes() catch {
                _ => raise Malformed("bad block cid")
              }
            (2, @wire.WireType::LengthDelimited) =>
              data = br.read_bytes() catch {
                _ => raise Malformed("bad block data")
              }
            _ => br.skip(bwt) catch { _ => raise Malformed("bad block field") }
          }
        }
        blocks.push((cid, data))
      }
      (4, @wire.WireType::LengthDelimited) => {
        let pb = r.read_bytes() catch { _ => raise Malformed("bad presence") }
        let pr = @wire.ViewReader::new(pb[:])
        let mut cid : Bytes = b""
        let mut presence = PresenceType::DontHave
        while !pr.eof() {
          let (pf, pwt) = pr.read_tag() catch {
            _ => raise Malformed("bad presence tag")
          }
          match (pf, pwt) {
            (1, @wire.WireType::LengthDelimited) =>
              cid = pr.read_bytes() catch {
                _ => raise Malformed("bad presence cid")
              }
            (2, @wire.WireType::Varint) => {
              let t = pr.read_int32() catch {
                _ => raise Malformed("bad presence type")
              }
              presence = if t == 0 {
                PresenceType::Have
              } else {
                PresenceType::DontHave
              }
            }
            _ =>
              pr.skip(pwt) catch {
                _ => raise Malformed("bad presence field")
              }
          }
        }
        presences.push({ cid, presence, })
      }
      _ => r.skip(wt) catch { _ => raise Malformed("bad bitswap field") }
    }
  }
  { wantlist, blocks, presences, }
}

///|
/// Bitswap 1.2.0 scheduler performing `Want-Have` probes before targeted `Want-Block` fetches
/// so each CID is pulled from exactly one provider (zero duplicate block pulls).
pub struct BitswapEngine {
  store : Map[Bytes, Bytes]
  in_flight_block : Map[Bytes, @id.PeerId]
}

///|
/// Create an empty Bitswap 1.2.0 engine.
pub fn BitswapEngine::new() -> BitswapEngine {
  { store: Map([]), in_flight_block: Map([]), }
}

///|
/// Store a local block by CID.
pub fn BitswapEngine::put_block(
  self : BitswapEngine,
  cid : Bytes,
  data : Bytes,
) -> Unit {
  self.store[cid] = data
  self.in_flight_block.remove(cid)
}

///|
/// Retrieve a stored block by CID.
pub fn BitswapEngine::get_block(self : BitswapEngine, cid : Bytes) -> Bytes? {
  self.store.get(cid)
}

///|
/// Build a `Want-Have` probe message for missing CIDs.
pub fn BitswapEngine::probe_have(
  self : BitswapEngine,
  cids : Array[Bytes],
) -> BitswapMsg {
  let wantlist : Array[WantEntry] = []
  for cid in cids {
    if !self.store.contains(cid) && !self.in_flight_block.contains(cid) {
      wantlist.push({
        cid,
        priority: 1,
        cancel: false,
        want_type: WantType::Have,
        send_dont_have: true,
      })
    }
  }
  { wantlist, blocks: [], presences: [], }
}

///|
/// Respond to an incoming `BitswapMsg` with presences or requested blocks.
pub fn BitswapEngine::handle(
  self : BitswapEngine,
  msg : BitswapMsg,
) -> BitswapMsg {
  let blocks : Array[(Bytes, Bytes)] = []
  let presences : Array[BlockPresence] = []
  for blk in msg.blocks {
    self.put_block(blk.0, blk.1)
  }
  for entry in msg.wantlist {
    if entry.cancel {
      continue
    }
    match self.store.get(entry.cid) {
      Some(data) =>
        match entry.want_type {
          Have =>
            presences.push({ cid: entry.cid, presence: PresenceType::Have, })
          Block => blocks.push((entry.cid, data))
        }
      None =>
        if entry.send_dont_have {
          presences.push({ cid: entry.cid, presence: PresenceType::DontHave, })
        }
    }
  }
  { wantlist: [], blocks, presences, }
}

///|
/// Given a peer's `BlockPresence` replies, emit targeted `Want-Block` requests only for CIDs
/// that are not already stored or requested from another provider.
pub fn BitswapEngine::select_blocks(
  self : BitswapEngine,
  from : @id.PeerId,
  presences : Array[BlockPresence],
) -> BitswapMsg {
  let wantlist : Array[WantEntry] = []
  for pr in presences {
    if pr.presence == PresenceType::Have &&
      !self.store.contains(pr.cid) &&
      !self.in_flight_block.contains(pr.cid) {
      self.in_flight_block[pr.cid] = from
      wantlist.push({
        cid: pr.cid,
        priority: 1,
        cancel: false,
        want_type: WantType::Block,
        send_dont_have: true,
      })
    }
  }
  { wantlist, blocks: [], presences: [], }
}

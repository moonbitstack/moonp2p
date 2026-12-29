///|
/// Libp2p mDNS service type name (`_p2p._udp.local`).
pub let mdns_service_name : String = "_p2p._udp.local"

///|
/// TXT record prefix used by libp2p mDNS announcements.
pub let mdns_dnsaddr_prefix : String = "dnsaddr="

///|
/// Errors raised by mDNS and Rendezvous discovery protocols.
#derive(Eq, Debug)
pub(all) suberror DiscoverError {
  Malformed(String)
  NotAuthorized(String)
  InvalidNamespace(String)
}

///|
pub impl @moonward.ErrorClassified for DiscoverError with fn error_class(_self) {
  @moonward.ErrorClass::Refused
}

///|
/// Build an mDNS PTR query packet for `_p2p._udp.local` using `@moondns/mdns`.
pub fn build_mdns_query() -> Bytes raise DiscoverError {
  let name = @moondns.Name::parse(mdns_service_name[:]) catch {
    _ => raise Malformed("invalid mdns service name")
  }
  let msg = @mdns.mdns_query(name, @moondns.RecordType::PTR)
  msg.encode() catch {
    _ => raise Malformed("failed to encode mdns query")
  }
}

///|
/// Build a TXT record payload encoding a `dnsaddr=<multiaddr>` announcement.
pub fn encode_mdns_txt(addr : @id.Multiaddr) -> Bytes {
  @utf8.encode(mdns_dnsaddr_prefix + addr.to_string())
}

///|
/// Parse a TXT record payload containing `dnsaddr=<multiaddr>`.
pub fn decode_mdns_txt(txt : BytesView) -> @id.Multiaddr raise DiscoverError {
  @id.parse_dnsaddr_txt(txt) catch {
    _ => raise Malformed("invalid mdns dnsaddr txt")
  }
}

///|
/// Build an mDNS announcement carrying one or more libp2p multiaddrs in TXT records.
pub fn build_mdns_announce(
  instance : String,
  addrs : Array[@id.Multiaddr],
  ttl~ : UInt32 = 120U,
) -> Bytes raise DiscoverError {
  let name = @moondns.Name::parse((instance + "." + mdns_service_name)[:]) catch {
    _ => raise Malformed("invalid mdns instance name")
  }
  let txt_blobs : Array[Bytes] = addrs.map(encode_mdns_txt)
  let rr : @moondns.ResourceRecord = {
    name,
    rtype: @moondns.RecordType::TXT,
    rclass: @moondns.RecordClass::IN,
    cache_flush: false,
    ttl,
    rdata: @moondns.RData::TXT(txt_blobs),
  }
  let msg = @mdns.mdns_announce([rr])
  msg.encode() catch {
    _ => raise Malformed("failed to encode mdns announce")
  }
}

///|
/// Parse discovered peer multiaddrs from an encoded mDNS announcement packet.
pub fn parse_mdns_announce(
  wire : BytesView,
) -> Array[@id.Multiaddr] raise DiscoverError {
  let msg = @moondns.Message::decode(wire) catch {
    _ => raise Malformed("failed to decode mdns packet")
  }
  let out : Array[@id.Multiaddr] = []
  for rr in msg.answers {
    match rr.rdata {
      @moondns.RData::TXT(items) =>
        for item in items {
          let ma = decode_mdns_txt(item[:]) catch { _ => continue }
          out.push(ma)
        }
      _ => ()
    }
  }
  out
}

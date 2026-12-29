///|
pub using @id {
  type IdError,
  type KeyType,
  type PublicKey,
  type Keypair,
  type PeerId,
  type Protocol,
  type Multiaddr,
  type SignedEnvelope,
  type PeerRecord,
  parse_dnsaddr_txt,
}

///|
pub using @mux {
  type MuxError,
  type SelectResult,
  type ProtocolSelect,
  type NoisePayload,
  type NoiseSession,
  type NoiseHandshake,
  type TlsSignedKey,
  type YamuxType,
  type YamuxFrame,
  type YamuxConn,
  type StreamState,
  trait StreamMuxer,
  x25519_public,
  encode_yamux,
  decode_yamux,
}

///|
pub using @swarm {
  type SwarmError,
  type SwarmConfig,
  type ConnLimits,
  type SwarmAction,
  type TransportKind,
  type Swarm,
  type IdentifyInfo,
  type NatStatus,
  type AutoNatResponse,
  type DialRequestV2,
  type DialBackV2,
  type AutoNatV2Verifier,
  trait Transport,
  trait NetworkBehaviour,
  ping_payload,
  verify_ping,
}

///|
pub using @relay {
  type RelayError,
  type RelayStatus,
  type RelayLimit,
  type Reservation,
  type RelayHop,
  type HolePunchKind,
  type HolePunchMsg,
  type SyncSchedule,
  type HolePuncher,
}

///|
pub using @discover {
  type DiscoverError,
  type Registration,
  type DiscoverReply,
  type RendezvousServer,
  build_mdns_query,
  build_mdns_announce,
  parse_mdns_announce,
}

///|
pub using @kad {
  type KadError,
  type InsertResult,
  type KBucket,
  type RoutingTable,
  type KadMsgType,
  type KadPeer,
  type KadRecord,
  type KadMessage,
  type KadQuery,
  type DefaultValidator,
  type KadTable,
  trait RecordValidator,
  xor_distance,
  cmp_distance,
}

///|
pub using @pubsub {
  type ValidationResult,
  type GossipMessage,
  type ControlMsg,
  type GossipRpc,
  type ScoreParams,
  type PeerCounters,
  type PeerScorer,
  type GossipParams,
  type GossipSub,
}

///|
pub using @rpc {
  type RpcError,
  type PendingRequest,
  type RequestResponse,
  type WantType,
  type PresenceType,
  type WantEntry,
  type BlockPresence,
  type BitswapMsg,
  type BitswapEngine,
  trait RpcCodec,
}

///|
pub using @net {
  type TcpTransport,
  type QuicTransport,
  type WebRtcTransport,
  type SwarmRunner,
}

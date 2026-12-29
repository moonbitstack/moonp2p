name = "moonbitstack/moonp2p"

version = "0.4.0"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonp2p"

license = "Apache-2.0"

keywords = [
  "p2p",
  "libp2p",
  "multiaddr",
  "yamux",
  "noise",
  "kademlia",
  "gossipsub",
  "rust-libp2p",
  "go-libp2p",
  "js-libp2p",
]

description = "libp2p networking stack: PeerId/Multiaddr, Yamux/Noise XX mux, Swarm CRDT peer-state sync, Kademlia DHT and GossipSub v1.1."

source = "src"

import {
  "moonbitstack/moonbase@0.9.0",
  "moonbitstack/mooncrypt@0.9.0",
  "moonbitstack/moonip@0.4.0",
  "moonbitstack/moonvar@0.6.0",
  "moonbitstack/moonnet@0.7.0",
  "moonbitstack/moontls@0.13.0",
  "moonbitstack/moonquic@0.7.0",
  "moonbitstack/moonrtc@0.4.0",
  "moonbitstack/moondns@0.4.0",
  "moonbitstack/mooncrdt@0.2.3",
  "moonbitstack/moonknob@0.5.0",
  "moonbitstack/moonward@0.5.0",
  "moonbitstack/moonproto@0.5.0",
  "moonbitstack/mooncred@0.12.0",
  "moonbitstack/moonsync@0.4.0",
  "moonbitstack/moonrand@0.5.0",
}

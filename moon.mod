name = "moonbitstack/moonp2p"

version = "0.5.0"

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
  "moonbitstack/mooncrypt@0.9.1",
  "moonbitstack/moonip@0.5.0",
  "moonbitstack/moonvar@0.6.0",
  "moonbitstack/moonnet@0.7.1",
  "moonbitstack/moontls@0.13.1",
  "moonbitstack/moonquic@0.7.1",
  "moonbitstack/moonrtc@0.5.0",
  "moonbitstack/moondns@0.5.0",
  "moonbitstack/mooncrdt@0.4.0",
  "moonbitstack/moonknob@0.5.1",
  "moonbitstack/moonward@0.5.1",
  "moonbitstack/moonproto@0.5.1",
  "moonbitstack/mooncred@0.12.1",
  "moonbitstack/moonsync@0.4.1",
  "moonbitstack/moonrand@0.5.0",
}

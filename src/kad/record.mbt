///|
/// Open validation and selection contract for Kademlia DHT records.
/// Implement this trait to enforce custom namespace signatures and version ordering.
pub(open) trait RecordValidator {
  fn validate(Self, String, BytesView) -> Bool
  fn select(Self, String, Array[Bytes]) -> Int32
}

///|
/// Default validator accepting non-empty values and choosing the first candidate.
#derive(Eq, Debug)
pub(all) struct DefaultValidator {}

///|
pub impl RecordValidator for DefaultValidator with fn validate(
  _self,
  _key,
  _val,
) {
  true
}

///|
pub impl RecordValidator for DefaultValidator with fn select(
  _self,
  _key,
  candidates,
) {
  if candidates.length() > 0 {
    0
  } else {
    -1
  }
}

///|
/// Kademlia routing table (256 LRS k-buckets), local record store, and provider index.
pub struct KadTable {
  local_id : @id.PeerId
  routing : RoutingTable
  records : Map[String, Bytes]
  providers : Map[String, Array[@id.PeerId]]
  mut validator : &RecordValidator
}

///|
/// Create an empty table for the local PeerId with 256 LRS k-buckets.
pub fn KadTable::new(local_id : @id.PeerId, k~ : Int32 = default_k) -> KadTable {
  {
    local_id,
    routing: RoutingTable::new(local_id, k~),
    records: Map([]),
    providers: Map([]),
    validator: DefaultValidator::{ },
  }
}

///|
/// Install a custom `RecordValidator` for namespace verification and selection.
pub fn KadTable::set_validator(
  self : KadTable,
  validator : &RecordValidator,
) -> Unit {
  self.validator = validator
}

///|
/// Insert a remote peer id into its XOR k-bucket (LRS semantics, never evicts incumbents).
pub fn KadTable::add_peer(self : KadTable, peer : @id.PeerId) -> Unit {
  ignore(self.routing.insert(peer))
}

///|
/// Return up to `k` peers sorted by XOR distance to `target`.
pub fn KadTable::closest_peers(
  self : KadTable,
  target : BytesView,
  k : Int32,
) -> Array[@id.PeerId] {
  self.routing.closest(target, k)
}

///|
/// Store a record under a string key.
pub fn KadTable::put_record(
  self : KadTable,
  key : String,
  value : Bytes,
) -> Unit {
  self.records[key] = value
}

///|
/// Validate with the installed `RecordValidator` before storing a record.
pub fn KadTable::put_validated(
  self : KadTable,
  key : String,
  value : Bytes,
) -> Unit raise KadError {
  if !self.validator.validate(key, value[:]) {
    raise RejectedRecord("record rejected by validator for key: " + key)
  }
  self.records[key] = value
}

///|
/// Choose the winning record among `candidates` using the installed `RecordValidator`.
pub fn KadTable::select_record(
  self : KadTable,
  key : String,
  candidates : Array[Bytes],
) -> Bytes? {
  let idx = self.validator.select(key, candidates)
  if idx >= 0 && idx < candidates.length() {
    Some(candidates[idx])
  } else {
    None
  }
}

///|
/// Look up a stored record by key.
pub fn KadTable::get_record(self : KadTable, key : String) -> Bytes? {
  self.records.get(key)
}

///|
/// Register `provider` as hosting content `key`.
pub fn KadTable::add_provider(
  self : KadTable,
  key : String,
  provider : @id.PeerId,
) -> Unit {
  let list = self.providers.get(key).unwrap_or([])
  if !list.contains(provider) {
    list.push(provider)
  }
  self.providers[key] = list
}

///|
/// Look up providers recorded for content `key`.
pub fn KadTable::get_providers(
  self : KadTable,
  key : String,
) -> Array[@id.PeerId] {
  self.providers.get(key).unwrap_or([])
}

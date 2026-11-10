# System Design Principles

## Instructions for the implementing AI

Use this document as architecture and implementation guidance. Apply only the principles relevant to the requested system and change. These principles do not override explicit task requirements, repository instructions, or security boundaries. Resolve conflicts openly.

**Central rule: choose the simplest architecture that satisfies explicit requirements and correctness invariants. Add complexity only for a demonstrated need or a credible, stated requirement.**

- Inspect the existing code, contracts, dependencies, and deployment constraints before proposing changes. Reuse established patterns when they fit; do not preserve an existing correctness defect merely for consistency.
- Distinguish observed facts, assumptions, estimates, and verified guarantees. Never invent load figures, benchmark results, provider capabilities, or completed tests.
- Proceed on reasonable, reversible assumptions. Ask for clarification when an unresolved choice materially affects correctness, data integrity, security, or scope.
- Treat examples as conditional patterns. Do not add caches, queues, microservices, sharding, distributed locks, or multiple regions simply because they appear here.
- Prefer established libraries and managed capabilities when they satisfy the requirements. Verify the actual version, configuration, and documented guarantees of the chosen implementation.
- Preserve business invariants before optimizing throughput. Explain any intentional loss of freshness, availability, ordering, or durability.
- Keep changes proportional to the task. A local fix does not require a full architecture exercise.
- Verify the properties affected by the change. Report what was checked and what remains uncertain; do not describe a design as production-ready solely because it follows this document.

**Language:** “Must” denotes a correctness or security obligation when its stated condition applies. “Prefer” denotes a default with justified exceptions. “Consider” denotes an option requiring evidence.

## 1. Establish the problem before choosing the architecture

### P01. Define the user journeys and boundaries first

Identify the few operations the system must support. Separate required features from optional features and explicit exclusions. “Build chat” is insufficient: one-to-one messaging, small groups, large channels, attachments, offline delivery, and encryption imply different designs.

**Apply:** Write the primary journeys and their success conditions before selecting databases, protocols, or services. Ask questions when missing information changes the architecture; otherwise state the assumption.

**Avoid:** Expanding a scoped feature into a complete product architecture.

### P02. Translate quality goals into measurable constraints

Define latency, throughput, availability, durability, consistency, retention, and cost expectations separately. A system can respond quickly while returning stale data, or preserve data while being temporarily unavailable.

**Apply:** Specify which operations need immediate results, which can finish asynchronously, and how stale each result may be.

**Trade-off:** Stronger guarantees generally require more coordination, resources, or restricted behavior during failure.

**Specify:** Use latency percentiles and a measurement window, such as a p99 target under a defined load. Define the service-level indicator and objective (SLI/SLO), recovery time objective (RTO), and recovery point objective (RPO) where relevant. A timeout or error response does not automatically count as successful availability.

### P03. Estimate only what influences a decision

Use rough calculations to find the dominant resource: request processing, persistent connections, storage, bandwidth, memory, or background computation. Record assumptions and units.

| Quantity                | Working estimate                                        |
| ----------------------- | ------------------------------------------------------- |
| Average requests/second | Daily operations ÷ 86,400                               |
| Peak requests/second    | Average rate × an explicitly assumed peak factor        |
| Raw retained storage    | New records/day × bytes/record × retention days         |
| Physical storage        | Raw data plus replicas, indexes, versions, and overhead |
| Transfer rate           | Operations/second × average bytes transferred           |
| Connection memory       | Concurrent connections × memory per connection          |
| Cache payload           | Cached items × average cached item size                 |
| Delivery cost           | Delivered data volume × applicable unit price           |

**Apply:** Use estimates to decide whether one machine suffices, whether the working set fits in memory, or whether media delivery dominates cost.

**Avoid:** Treating a peak multiplier, cache percentage, latency number, or provider price from an example as a universal constant.

Include burstiness, request fanout, index growth, replication traffic, and failover headroom when material. State whether sizes are decimal or binary and distinguish bits from bytes. For a stable system with consistent boundaries, Little's Law relates average in-flight work to arrival rate times average time in the system; it does not size peak capacity or tail latency by itself.

### P04. Explain complete flows before deep-diving into components

Trace one write and one read from the client to storage and back. Show where authentication, validation, persistence, queues, and caches participate. Then investigate the component most likely to determine correctness or capacity.

**Apply:** Establish a coherent overall design before implementation details. Seek explicit alignment when a consequential decision is unresolved; routine implementation does not require a new approval step.

**Avoid:** A diagram of named technologies with no explanation of data movement.

## 2. Scale incrementally and separate responsibilities

### P05. Make complexity earn its place

Start from a viable simple design. Add replication for the required availability, a cache for repeated expensive reads, queues for deferrable work, and partitioning when capacity or throughput demands it.

**Apply:** For every added component, name the requirement it satisfies and the operational burden it introduces.

**Trade-off:** Vertical scaling is simple but bounded. Horizontal scaling expands capacity but introduces routing, coordination, and failure-management work.

### P06. Separate components that need to scale independently

Web serving, durable storage, caching, and background processing have different resource profiles. Give them clear interfaces so one can grow without scaling everything else.

**Apply:** Separate video transcoding from metadata requests, or notification delivery from the request that triggers it.

**Constraint:** A logical boundary does not automatically require a separately deployed microservice. Keep deployment complexity proportional to the need.

### P07. Keep general request servers replaceable

Avoid storing the only copy of session or business state in an individual application server. Requests should be routable to another healthy instance.

**Apply:** Externalize shared session state and persist business records in durable storage.

**Exception:** Persistent chat connections are stateful. Track connection ownership and design reconnection and resynchronization explicitly.

### P08. Treat redundancy and recovery as separate design tasks

Extra instances reduce dependence on one machine, but a working failover path still needs health detection, routing, sufficient surviving capacity, and a usable copy of state.

**Apply:** Explain what happens when an application server, database primary, cache, queue, or region fails.

**Constraint:** Asynchronous replication can lose recently acknowledged writes during failover. Replicas also do not replace backups: destructive changes can propagate to every replica.

**Recovery requirements:** Test restoration from backups against the stated recovery objectives. For single-writer designs, ensure a former leader cannot continue making accepted writes after losing ownership. A health check alone does not prevent split brain.

### P09. Introduce geographic distribution for a concrete reason

Use proximity to reduce latency and independent locations to reduce correlated failures. Account for cross-region replication, routing, and deployment coordination.

**Trade-off:** More regions can improve reach and resilience while making consistency and operations harder.

## 3. Design data around access patterns and guarantees

### P10. Choose storage by operations, not category labels

List the reads, writes, relationships, transactions, sizes, and retention requirements before choosing a database. Different data within the same product may justify different storage.

**Apply:** File metadata and permissions can live in a database while file bytes live in object storage. Chat profiles and message history need not share one access model.

**Constraint:** “SQL cannot scale” and “NoSQL is always faster” are invalid decision rules. Category labels do not establish a system's actual performance or consistency guarantees.

Start with the existing datastore if it fits. Inspect indexes, query plans, query counts, connection limits, and transaction boundaries before introducing another store. Denormalization must include an update and repair strategy.

### P11. Separate replication from partitioning

Replication makes copies of data; partitioning divides ownership of data. They solve different problems and may be used together.

**Apply:** Use read replicas when reads are the bottleneck and their freshness is acceptable. Consider partitioning when a single data node becomes a capacity or throughput constraint.

**Trade-off:** Replication adds synchronization and failover concerns. Partitioning adds cross-shard queries, rebalancing, and transaction complexity.

### P12. Choose partition keys for locality and skew

A useful partition key keeps common operations local while distributing storage and traffic. Evaluate both ordinary users and unusually active users, tenants, channels, or prefixes.

**Apply:** A channel-based message partition supports local history reads, but a very large channel can still dominate one partition. Alphabetic autocomplete partitions must account for unequal prefix popularity.

**Avoid:** Assuming equal record counts imply equal request load.

### P13. Use consistent hashing to limit reassignment

When membership changes frequently, consistent hashing can reduce the portion of keys that need to move. Virtual nodes improve distribution and can represent differing machine capacities.

**Trade-off:** More virtual nodes require more routing metadata and migration management. Replicas must land on distinct physical failure domains, not merely distinct virtual positions.

**Constraint:** Consistent hashing does not split the traffic for one exceptionally hot key. That requires a separate strategy such as replication, caching, or changing the data model.

### P14. Specify consistency per operation

Decide whether each operation can tolerate stale data, concurrent versions, or temporarily unavailable service. A presence indicator and a committed file-version pointer do not need identical guarantees.

**Apply:** Document what readers may observe after a successful write and what happens during a network partition.

**Constraint:** CAP concerns the conflict between linearizable consistency and availability during partitions. It is not a general instruction to “pick any two.” A consistent system may continue serving a component that retains the required quorum while rejecting requests elsewhere.

Linearizability respects real-time ordering of completed operations. Serializable transaction isolation makes committed transactions equivalent to some serial execution, without by itself imposing real-time order. Strict serializability combines both. Eventual consistency requires convergence after updates cease and communication resumes; it does not specify a staleness bound or guarantee read-your-writes. State the actual guarantee required.

### P15. Treat quorums as protocol ingredients

Let `N` be replica count, `W` the acknowledgments required for a write, and `R` the responses required for a read. Increasing `W` or `R` changes latency and the number of failures an operation can tolerate.

**Apply:** Explain which replicas participate, what is acknowledged, how versions are compared, and how conflicting writes are handled.

**Constraint:** With a fixed replica set, `R + W > N` creates read/write quorum overlap. That inequality alone does not establish linearizability; version selection, concurrent writes, and the full protocol matter. Sloppy quorums require additional care because temporary participants can invalidate the assumed overlap.

### P16. Define conflict resolution before allowing concurrent versions

Detecting a conflict and deciding its outcome are different responsibilities. Version metadata can expose concurrency; product semantics determine whether to merge, reject, preserve both versions, or select one.

**Apply:** File synchronization can preserve a conflicting copy for user resolution rather than silently discarding it.

**Trade-off:** Version vectors and revision histories add metadata and reconciliation work. Discarding old version information can remove evidence needed to detect conflicts accurately.

### P17. Pair fast storage paths with durability and repair

An LSM-style storage engine can combine a write-ahead log, an in-memory write buffer, and sorted on-disk tables. This is one storage-engine design, not a requirement for every key-value store. Reads consult memory and use Bloom filters to avoid some unnecessary disk lookups.

**Apply:** State when a write becomes durable and how a node reconstructs its state. Use replica comparison and repair to address divergence; Merkle trees help locate differing portions of a dataset.

**Constraint:** A Bloom filter can indicate “possibly present” or “definitely absent” under its normal assumptions. A positive result is not proof that the record exists.

A log append is durable only under the configured flush and replication acknowledgment policy. Account for compaction, write amplification, tombstones, and recovery if implementing an LSM engine. Prefer a proven storage engine over building these mechanisms for ordinary application work.

## 4. Reduce work on the critical path

### P18. Cache reusable work with an explicit freshness policy

Cache frequently reused data or expensive results when the freshness requirements allow it. Define the key, expiration, eviction, update behavior, and fallback.

**Apply:** Cache hot post objects, URL mappings, or autocomplete results. Keep an authoritative durable source for data that must survive cache loss.

**Trade-off:** Longer lifetimes reduce origin work but increase staleness exposure. Larger caches consume more memory and increase rebuild cost.

**Constraint:** An application-managed check-cache, fetch-database, populate-cache flow is cache-aside. Cache invalidation alone does not prove strong consistency because updates and fills can race.

Cache keys must encode every dimension that affects the result, including tenant or authorization scope when relevant. Avoid caching private data in shared entries. Define how permission changes and deletions invalidate derived data; an ordinary TTL may be too weak for revocation requirements.

### P19. Plan for cache misses and cache failure

The system must have defined behavior when cached data is absent, expired, or unavailable. A cache outage can transfer a large load to the underlying database.

**Apply:** Evaluate the fallback path and capacity, not just the cache-hit path. Decide whether failure should return reduced functionality, reject work, or read the origin.

**Avoid:** Counting cached copies as the only durable copy of important records.

Where concurrent misses threaten the origin, consider request coalescing, randomized expiration, bounded refresh concurrency, and stale serving only within the permitted freshness policy. Negative caching needs a short, intentional lifetime and correct invalidation when the object is created.

### P20. Move computation to the side that can afford it

Precompute repeated expensive reads when additional write-time or background work is worthwhile. Compute on demand when results are rarely requested or must be exceptionally fresh.

**Apply:** Precompute ordinary users' feed entries and autocomplete top results. Handle very high-fanout authors differently rather than duplicating every post into millions of inboxes.

**Trade-off:** Precomputation improves read latency at the cost of storage, update work, and freshness management.

### P21. Bound the hot working set

Keep the frequently accessed subset in fast storage rather than assuming the whole history must fit. Store compact references when full objects can be fetched separately.

**Apply:** Feed caches can hold a limited sequence of post IDs; object caches supply the content. Old files and rarely accessed media can follow different storage policies.

**Trade-off:** Hydration adds lookups, and cold-data access may be slower. Preserve a path to retrieve data beyond the hot subset.

### P22. Separate large payload delivery from application control

Let application APIs handle permissions, metadata, and coordination while object storage and delivery infrastructure handle large byte transfers.

**Apply:** Store video and file content separately from metadata. Use a CDN for delivery where locality and reuse justify it; use scoped upload authorization when direct uploads fit the design.

**Trade-off:** Direct upload reduces application-server bandwidth, but client complexity, validation, and completion tracking remain.

## 5. Control load and make asynchronous work reliable

### P23. Enforce resource limits at a trusted boundary

Define what is limited: a user, IP, endpoint, tenant, recipient, or the entire service. Enforce the rule server-side and explain how rejected callers should respond.

**Apply:** Bound expensive API work and notification frequency. Choose deliberately whether a limiter failure permits requests or rejects them.

| Algorithm                 | Useful when                                         | Main limitation                                    |
| ------------------------- | --------------------------------------------------- | -------------------------------------------------- |
| Token bucket              | A sustained rate with bounded bursts is acceptable  | Bucket size and refill rate need tuning            |
| Leaky bucket with a queue | Work should leave at a steady rate                  | Bursts create delay and may fill the queue         |
| Fixed window              | Simplicity and calendar-aligned quotas matter       | Boundary bursts can exceed a rolling-window target |
| Sliding timestamp log     | A precise rolling-window count matters              | Per-request timestamps consume memory              |
| Sliding window counter    | Low memory and approximate smoothing are sufficient | Estimates depend on prior-window distribution      |

Rate limits and concurrent-work limits solve different problems. Bound active expensive operations as well as request arrivals. Define whether the quota counts attempts or accepted work, whether expensive calls have weighted cost, and how abandoned limiter keys expire. Use HTTP 429 for caller quota exhaustion and a documented retry policy; choose overload responses according to the API contract.

### P24. Make shared admission decisions atomic

Reading a counter, checking a limit, and writing a new value as separate uncoordinated steps allows concurrent callers to oversubscribe the quota.

**Apply:** Use an atomic operation or atomic server-side procedure for the complete decision. Coordinate the relevant quota across application instances.

**Trade-off:** Shared global state improves enforcement but adds coordination and dependency costs. Local limits are cheaper but do not automatically enforce a strict global quota.

### P25. Queue work that can complete after the request

Use queues to buffer bursts, decouple producers and consumers, and scale workers separately. Preserve a clear distinction between accepting a job and completing it.

**Apply:** Queue notification delivery, feed fanout, and media processing. Isolate workloads whose delays or failures should not block each other.

**Constraint:** Queues absorb temporary imbalance; they do not fix a sustained processing deficit or remove real data dependencies.

Bound queue size, job age, payload size, and worker concurrency. Define admission rejection or backpressure when capacity is exhausted. Acknowledge a consumed job only after its required durable effect is complete or safely handed off. Define visibility or lease expiration, retries, poison-message isolation, retention, and controlled replay. A dead-letter queue needs an owner and recovery process.

### P26. Design retries together with duplicate handling

A sender can time out after a receiver has already completed an action. Repeating the request may repeat its effect.

**Apply:** Use stable operation or event IDs and define how consumers recognize repeated work. Persist enough job state to recover after failure. Retry recoverable failures with a finite policy; surface persistent failures.

**Constraint:** A separate “check whether seen” followed by a side effect is not automatically safe under concurrency or crashes. The durable deduplication decision must be coordinated with the effect where possible, and external-provider uncertainty must remain explicit.

Scope idempotency keys to the caller and operation; reject reuse with a different payload. Retain deduplication state for the required retry and replay interval. For transactional effects, commit the effect and deduplication record together. For external effects, use supported provider idempotency and reconciliation. “Exactly once” must name the protected effect and transaction boundary; broker-level guarantees alone do not cover arbitrary external side effects.

### P27. Observe backlog and failure at each stage

Measure whether producers, workers, storage, and external providers can sustain the workload. Queue growth indicates a mismatch; more workers help only when the downstream system can accept more work.

**Apply:** Track request rate, latency, failures, resource saturation, queue depth, and delivery outcomes. Extend queue monitoring with oldest-job age to show user-visible delay.

**Avoid:** Equating “accepted by a provider” with “received by the user.”

Use structured logs, metrics, and traces with correlation identifiers where useful. Avoid secrets and unnecessary personal data in telemetry. Bound label cardinality. Alert on user impact and actionable failure signals, not every transient error.

## 6. Design identifiers, ordering, and synchronization deliberately

### P28. Specify the properties of an identifier

Uniqueness, compactness, sortability, generation throughput, and independence from central coordination are separate requirements.

**Apply:** Compare a centralized sequence, UUID-style generation, and a timestamp/worker/sequence design against the actual requirements. Size the fields for the intended lifetime and per-worker rate.

**Constraint:** Timestamp-based IDs need policies for clock rollback, worker-ID reuse, and sequence exhaustion. Rough time sorting is not proof of causal or globally strict ordering.

Do not infer authorization or secrecy from an identifier. Random and time-ordered UUID variants have different properties. Preserve large integer IDs exactly across API clients, using a string representation where numeric precision would be lost. Enforce uniqueness in authoritative storage where feasible.

### P29. Guarantee ordering only within the required scope

Determine whether ordering is needed per conversation, file, user, partition, or globally. Narrower ordering domains are generally easier to coordinate.

**Apply:** A conversation-local sequence can support message ordering without imposing a global sequence on every conversation.

**Avoid:** Using timestamps alone to distinguish simultaneous events or assuming arrival order matches creation order.

Sequence allocation is not necessarily commit order: a later number can commit before an earlier one. Define tie handling, gaps, duplicate IDs, and late arrivals. Stable pagination needs a deterministic sort and tie-breaker; choose snapshot semantics when pages must reflect one consistent view.

### P30. Separate durable synchronization from live delivery

A live connection provides a transport path, not a durable history. Reconnected and additional devices still need a way to retrieve missed changes.

**Apply:** Persist messages or changes and maintain device progress. Treat push notifications and presence as supporting features, not the authoritative record.

**Constraint:** A “largest ID seen” cursor is safe only if it cannot skip late-arriving lower IDs. Use an ordering and replay scheme that matches the cursor's guarantees.

Define replay retention, cursor expiration, full-resync behavior, and duplicate suppression. Persist client progress only after applying the corresponding data safely. Reconnection must reauthenticate, restore subscriptions, and catch up before relying on live events. Protect the service from synchronized reconnect storms.

### P31. Treat presence as expiring evidence

Infer online status from heartbeats and a timeout rather than flipping status on every brief disconnect. Restrict presence fanout to the audience that needs it.

**Trade-off:** Short timeouts improve detection but can create false offline indicators and more traffic; long timeouts leave stale presence visible longer.

## 7. Apply specialized patterns only when relevant

### P32. URL shortening: separate identity from redirect behavior

Choose how codes are generated and how uniqueness is enforced. Hash truncation needs collision handling; encoding a unique numeric ID requires a reliable ID source. Cache popular mappings when appropriate.

**Apply:** Decide whether redirect caching, changeable destinations, and click measurement matter. Redirect status and caching behavior influence both origin load and analytics.

**Constraint:** Base62 is an encoding, not encryption. Redirect cache behavior also depends on cache directives and clients, not solely on the status code.

Enforce short-code uniqueness with an atomic insertion or equivalent constraint, not a separate existence check. Handle collisions and expiration explicitly. If previews or metadata fetches follow user-supplied destinations, apply outbound request protections.

### P33. Crawling: schedule for politeness, value, and freshness

Separate prioritization from per-host request scheduling. Track visited URLs and duplicate content, persist crawl progress, respect robots rules, and bound time spent on slow hosts or traps.

**Apply:** Revisit important, frequently changing pages more often. Use concurrency across hosts without overwhelming an individual host.

**Trade-off:** Maximum raw download throughput may conflict with politeness, useful coverage, and freshness.

Treat fetched URLs and content as untrusted. Restrict schemes and destinations, including redirects and resolved addresses, to prevent access to private services or cloud metadata. Bound response sizes, redirect counts, decompression, and execution resources. Run untrusted page rendering in an isolated environment when needed.

### P34. Notifications: isolate channels and honor recipient settings

Separate event acceptance, template rendering, channel routing, and delivery. Different providers and channels should be able to fail or scale independently.

**Apply:** Check preferences, cap frequency, persist delivery work, track outcomes, and handle retries and duplicates. Model multiple device destinations per user.

**Avoid:** Treating a notification as one synchronous API call whose success proves delivery.

### P35. Feeds: choose fanout from audience distribution

Push-on-write makes reads fast but multiplies work by audience size. Pull-on-read avoids unnecessary precomputation but makes reads more expensive. A hybrid can handle ordinary authors and very large audiences differently.

**Apply:** Estimate fanout volume and active-reader behavior. Store compact feed references and retrieve content separately. Apply visibility and user-preference rules.

Re-evaluate access where needed at retrieval time; a previously authorized fanout entry can become private or deleted. Batch object hydration to avoid one database request per feed item. Define fallback and pagination behavior for missing or outdated feed entries.

### P36. Autocomplete: separate index building from serving

Aggregate query observations outside the serving path, build a prefix-oriented structure, and cache top results for low-latency lookup. Choose rebuild frequency from freshness needs.

**Apply:** Use periodic rebuilds when suggestions change slowly; use a faster update path when trends matter. Filter unwanted suggestions promptly rather than waiting for a full rebuild.

**Trade-off:** Cached top results exchange memory and update work for faster reads. Partition by actual load rather than equal letter ranges.

**Constraint:** Prefix traversal plus returning results is naturally described as `O(p + k)`, excluding output-string bytes. Calling it constant time assumes fixed bounds on prefix length and result size.

For multilingual input, define Unicode normalization, tokenization, and comparison behavior. Debounce or cancel obsolete client requests as appropriate, and prevent an older response from replacing newer suggestions. Publish index versions consistently and retain a rollback path when rebuilds are operationally significant.

### P37. Video: design ingestion, processing, and playback separately

Use resumable upload, durable source storage, independent processing tasks, and delivery suited to network and device capabilities. Represent processing dependencies explicitly so independent tasks can run concurrently.

**Apply:** Retry failed processing tasks without restarting unrelated work. Track whether a video is uploaded, processing, ready, or failed. Estimate bandwidth cost as well as compute and storage.

**Trade-off:** More encoded variants improve compatibility and playback choice but increase processing and storage. Popularity and regional demand can guide which variants to prepare and distribute.

Keep upload chunking distinct from codec-aware segmenting: network upload parts need not align with independently decodable video segments. Validate media and isolate parsers or transcoders. Publish readiness only after the promised playback assets are durable and addressable. On-demand encoding is appropriate only when its startup latency and compute cost satisfy the playback target.

### P38. File synchronization: version metadata and transfer changes

Keep ordered block references and file versions in metadata. Chunking enables resumable transfer and reuse; delta synchronization sends changed blocks rather than repeatedly transferring the entire file.

**Apply:** Track pending versus complete uploads, preserve conflicting revisions, notify connected clients, and let offline clients catch up from durable state.

**Trade-off:** Smaller blocks can improve reuse but increase metadata and request overhead. Compression, encryption, and deduplication must fit together in a deliberate pipeline.

**Constraint:** File-level conflict handling does not by itself implement collaborative document editing. A relational database's ACID properties also do not automatically make caches and offline clients strongly consistent.

Use conditional version updates to detect stale writers. Verify uploaded content against expected size and integrity metadata before publishing a completed version. Plan cleanup for abandoned uploads and unreferenced blocks without deleting data still referenced by revisions or concurrent uploads. Cross-tenant deduplication can reveal content existence; design its trust boundary explicitly.

## 8. Operate and evolve the design

### P39. Include protection in the relevant flows

Authenticate callers, enforce permissions, validate input, and restrict access to stored objects. Rate limiting protects capacity; it does not replace authorization.

**Apply:** Authorize file access and upload destinations, protect private feed or chat data, and authenticate notification producers.

**Constraint:** Signed URLs, encryption, DRM, and watermarking address different threats. None should be described as a universal guarantee against content copying. Client-side encryption is a separate trust and key-management decision, not inherently invalid because it runs on a client.

Authorize every object and tenant operation server-side, including retrieval and background execution. Use parameterized queries, managed secrets, transport encryption, and deliberate key rotation. Signed URLs are bearer credentials: restrict operation, object, and expiry, and avoid logging them. Validate upload limits and content separately from granting upload permission.

### P40. Finish with limitations and the next scaling trigger

State the current bottleneck, tolerated failures, unresolved risks, and what change would become necessary at the next scale. Prefer evidence from measurements and real architecture studies over memorized diagrams.

**Apply:** Record why an option was chosen, which alternative was rejected, and what evidence would reverse that choice.

**Avoid:** Calling a design perfect or importing every component from a large-company architecture.

### P41. Protect business invariants with the correct transaction boundary

Name what must remain true under concurrent requests: for example, a reservation must not exceed inventory, or an operation key must identify one accepted request. Use database constraints, atomic conditional writes, appropriate locking, or suitable transaction isolation to enforce the invariant.

**Apply:** Do not implement a read-check-write decision without concurrency protection. When the database aborts a transaction for a serialization failure, retry the whole transaction with fresh reads under a bounded policy. Keep external side effects out of retryable transaction bodies unless they are independently safe to repeat.

**Constraint:** ACID is not a promise that every isolation level prevents every anomaly. Inspect the selected database's actual semantics and configuration.

### P42. Make database changes and event publication recoverable

When a committed business change requires an event, a database write followed by an unrelated publish can lose the event if the process crashes between them. Publishing first can emit an event for a transaction that never commits.

**Apply:** Where this invariant matters, persist an outbox record in the same transaction as the business change, then relay it, or use another verified atomic publication mechanism. Relays can publish duplicates; consumers still need idempotency. Define per-entity order, retention, and recovery from a stuck relay.

**Constraint:** An outbox provides recoverable publication intent, not proof that a downstream effect has happened. Monitor delivery lag and reconcile failures. Do not introduce this mechanism when no cross-system publication requirement exists.

### P43. Bound dependency calls and retries

Set connection and operation timeouts within an overall request or job deadline. Include connection setup and other stages that the client library might not cover. Propagate cancellation where supported and verify whether the underlying work actually stops.

**Apply:** Retry only appropriate transient failures when repeating the operation is safe. Use capped backoff with jitter, bounded attempts or elapsed time, and a retry budget. Coordinate retry ownership across layers to avoid multiplying traffic. Respect the provider's retry instructions when compatible with the deadline.

**Constraint:** A timeout means the caller lacks a confirmed outcome; it does not prove the operation failed. Circuit breakers are optional failure-isolation mechanisms with their own recovery behavior, not a replacement for timeouts, concurrency bounds, or idempotency.

### P44. Bound resource use and isolate overload

Every untrusted input or workload should have relevant bounds: request size, fanout, page size, query complexity, execution time, concurrent jobs, and memory. Apply tenant fairness where one customer could monopolize shared capacity.

**Apply:** Bound connection pools and worker pools to downstream capacity. Reject or defer excess work early. Shed optional work before essential operations when product requirements permit it. Scale from bottleneck measurements and account for startup time and surviving capacity during failure.

**Constraint:** An asynchronous function or an unbounded queue does not make work free. More concurrency can reduce throughput when the limiting resource is already saturated.

### P45. Evolve contracts and data without breaking live consumers

Preserve compatibility across API clients, queued events, application versions, and database migrations. Use explicit schemas and validate data at boundaries. Version incompatible contract changes deliberately.

**Apply:** For consequential schema changes, consider expand, migrate or backfill, switch readers and writers, and contract only after old dependencies are removed. Make backfills resumable and bounded. Stage deployment, observe impact, and define rollback or forward-recovery behavior.

**Constraint:** Rolling back application code does not reverse a destructive data migration. Do not claim reversibility without checking stored data and concurrent versions. Stable compatibility does not require a new API version for every additive change.

### P46. Verify the guarantees that matter

Use tests and measurements proportional to the change. For affected distributed flows, verify concurrent updates, duplicate delivery, partial success, timeout ambiguity, stale replicas, interrupted uploads, reconnection, and recovery as relevant.

**Apply:** Test business invariants and failure outcomes rather than mirroring implementation details. Use representative load and skew for performance claims, and distinguish estimates from measured results. Validate restore procedures where durability depends on them.

**Constraint:** Passing unit tests does not establish system capacity, failover correctness, or end-to-end security. State the environment, coverage, and remaining limitations. Stop testing when the identified risks and required gates are sufficiently addressed.

## 9. Principles for a web product on constrained hosting

The sections above cover distributed backends. These cover what a hosted web product with third-party AI calls, browser-held state and a small single-instance host also needs.

### P47. Treat every third-party AI call as an unreliable, metered, untrusted dependency

Model providers are slow, rate-limited, occasionally wrong, and billed per token. Design every AI call path for that.

**Apply:** Set an explicit per-call timeout and retry budget (P43) rather than relying on SDK defaults. Cap input size, output tokens, history length, and concurrent in-flight calls per instance and per user. Validate structured output against its schema before use. Define the non-AI fallback (rule-based scoring, scripted reply) and when it triggers. Set a spend alert or hard budget at the provider and in the application. Choose or change a model by measured quality and cost per task, not by name.

**Constraint:** Treat user text, transcripts, and retrieved content as data inside the prompt, never as instructions that can change tools, scoring rules, or other users' data. Never place keys in browser code. Do not send licensed or private content to a provider that the license or privacy terms forbid. Log request ids, latency, token counts, and outcome; not prompts or answers containing personal data.

### P48. Treat browser-held state as a datastore with its own failure modes

When the browser is the only copy of user data (for example `localStorage`), it can be cleared, blocked, full, edited, corrupted, or shared by several tabs, and it cannot be recovered by the operator.

**Apply:** Version the stored schema and migrate forward on load. Validate and default every field on read; never trust stored shape. Handle quota and blocked-storage errors without losing the in-memory session. Decide how multi-tab writes merge. Offer export and import when losing the data would hurt the user. Keep keys stable across releases.

**Trade-off:** Local-only storage scales to unlimited users at no server cost but gives no cross-device sync, recovery, or analytics. Adding accounts and server storage brings P10–P16, P39, and P51 into scope; do it only for a stated requirement. In this repo the student's progress is browser-only, but the owner's problem reports and usage events (keyed by a random browser ID) are stored server-side in Postgres or SQLite ([`resume-builder/store.py`](../resume-builder/store.py)).

### P49. Set and enforce a delivery budget for the web client

Page weight and main-thread work are scale constraints: they grow with the dataset, the feature count, and the slowest supported device.

**Apply:** Set budgets for initial JavaScript, total transfer, and key interaction latency (for example Core Web Vitals targets) on a throttled mid-range phone profile. Split code by route; lazy-load large datasets and heavy modules; virtualize or paginate long lists. Serve fingerprinted assets with long-lived cache headers and the entry document with revalidation. Measure with a production build, not the dev server, and treat a budget regression like a failing test.

**Constraint:** Accessibility, keyboard access, reduced-motion support, and small-viewport layout are release gates, not optimizations to drop under load or schedule pressure.

### P50. Ship so that every release can be verified, limited, and undone

When a push to a branch deploys to production, the branch is the release process.

**Apply:** Run build, type, lint, and test gates before a change can reach the deploying branch (P46). Validate required configuration and secrets at startup and fail fast with a clear message; never log secret values. Expose health checks that reflect real readiness (dependencies the request path needs), not only that the process is up. Prefer small, frequent releases with a known previous good version and a stated rollback or forward-fix path (P45). Gate risky or costly features behind a switch that can be turned off without a deploy (for example disabling AI calls). Rotate secrets on suspected exposure and on a schedule.

**Supply chain:** Commit lockfiles, install from them in CI and builds, keep dependencies few and current, review new dependencies for need, maintenance, and license, and run a vulnerability audit before release.

### P51. Classify data and define its lifecycle

Know what personal and sensitive data exists, where it flows, who processes it, and when it leaves.

**Apply:** List each data type (identity, resume content, interview transcripts, voice, progress), where it is stored (browser, server, provider), and its retention. Minimize collection. Provide a way to delete a user's data wherever it is held server-side, and state what third-party processors retain. Keep personal data out of URLs, logs, metrics labels, and error reports. Include the owner's usage events and reports ([`resume-builder/store.py`](../resume-builder/store.py)) in that list. Obtain the consent and give the notices the applicable rules require; confirm requirements with the owner rather than assuming them.

**Constraint:** Backups and caches hold copies; deletion must account for them within a stated window.

### P52. Design for the host you actually have

A small container or free tier has a memory ceiling, ephemeral disk, one or few instances, idle spin-down, and cold starts. These are design inputs, not surprises.

**Apply:** Record the host limits (memory, CPU, disk, instance count, spin-down). Keep the local filesystem disposable: durable data goes to a managed store (P10). Bound heap, worker, and subprocess concurrency under the memory ceiling and reject or queue excess work (P44). Handle SIGTERM: stop accepting work, finish or checkpoint in-flight work, then exit within the platform's grace period. Measure cold-start time and memory under realistic load on the real runtime, not only on a laptop. State the signal that triggers moving to a larger plan, a second instance, or an external store (P40).

**Constraint:** A single instance has no redundancy: its restart is an outage. In-process caches, counters, and rate limits are per-instance and reset on restart, so they are not a global guarantee (P24).

### P53. Treat cost as a first-class constraint

Cost scales with usage, and AI calls, voice, and bandwidth often dominate.

**Apply:** Estimate cost per user action and per active user per month (P03), tied to the quota in P23 and the budgets in P47. Review it when a model, feature, or provider changes. Prefer the cheapest option that meets the measured quality bar. Alert on abnormal spend, not only on errors.

**Where this repo applies P47 to P53:** AI call timeouts, retries and schema checks in [`server/deepseek.ts`](../server/deepseek.ts); admission, body limits and the `AI_DISABLED` switch in [`resume-builder/server.py`](../resume-builder/server.py); host and deploy settings in [`render.yaml`](../render.yaml) and [`Dockerfile`](../Dockerfile); browser progress storage in [`src/data/progress.ts`](../src/data/progress.ts); the bundle gate in [`scripts/check-bundle.mjs`](../scripts/check-bundle.mjs).

## 10. Architecture review checklist

Review the items relevant to the change. Mark irrelevant items as not applicable rather than implementing unnecessary infrastructure:

- [ ] Primary user journeys, exclusions, and assumptions are explicit.
- [ ] Latency, peak load, freshness, durability, and retention requirements are stated.
- [ ] Capacity estimates include units and the dominant overheads.
- [ ] Each component has a requirement-backed purpose.
- [ ] One read and one write have been traced end to end.
- [ ] Every data type has a named authoritative store.
- [ ] Acknowledgment, durability, and completion mean clearly different things where necessary.
- [ ] Partition keys have been evaluated for hot users, keys, and tenants.
- [ ] Replication, failover, and recovery behavior are defined.
- [ ] Cache freshness, invalidation, misses, and outages are addressed.
- [ ] Queued work has retry, duplicate-handling, and persistent-failure behavior.
- [ ] Ordering scope and synchronization cursors match the actual guarantees.
- [ ] Large payloads have an appropriate storage and delivery path.
- [ ] Permissions and resource limits are enforced at trusted boundaries.
- [ ] Metrics reveal latency, failures, saturation, and unfinished work.
- [ ] Business invariants are protected under concurrency and transaction retries.
- [ ] Required database-to-event publication survives a crash between steps.
- [ ] Dependency deadlines, retry budgets, backpressure, and concurrency bounds are defined.
- [ ] Tenant isolation and authorization changes are handled by caches and derived views.
- [ ] Schema changes and deployments preserve required compatibility and recovery paths.
- [ ] Verification targets the changed guarantees; unverified assumptions are identified.
- [ ] AI calls have timeouts, input and output bounds, per-user and global limits, a non-AI fallback, and a spend limit.
- [ ] Browser-held state is versioned, validated on read, and survives blocked or full storage.
- [ ] Web delivery stays within the stated size and interaction budgets, with accessibility intact.
- [ ] The release can be verified, switched off, and rolled back; required config fails fast at startup.
- [ ] Personal data has a stated location, retention, and deletion path; none appears in URLs or logs.
- [ ] Host limits (memory, instances, spin-down, shutdown signal) are recorded and respected.
- [ ] Cost per action and per user is estimated and monitored.
- [ ] The next bottleneck and the trigger for changing the design are documented.

## 11. Reusable design brief

```markdown
# System: [name]

## Required behavior

- Primary journeys:
- Business invariants:
- Out of scope:
- Assumptions requiring confirmation:

## Constraints

- Daily and peak operations:
- Concurrent connections, if relevant:
- Latency percentiles and measurement window:
- Consistency and permitted staleness, by operation:
- Availability SLO, RTO, and RPO:
- Retention, storage, and bandwidth:
- Cost and operational constraints (cost per action, host limits):

## Proposed design

- Components and the purpose of each:
- Authoritative stores and access patterns:
- Read flow:
- Write flow and acknowledgment point:
- Background processing and publication guarantees:
- Authorization and tenant boundaries:
- Third-party and AI calls (timeouts, limits, fallback, budget):
- Data held, where, retention and deletion:

## Decisions and trade-offs

| Decision | Requirement addressed | Alternative | Cost or limitation | Revisit when |
| -------- | --------------------- | ----------- | ------------------ | ------------ |
| ...      | ...                   | ...         | ...                | ...          |

## Failure behavior

- Instance or dependency unavailable:
- Timeout after possible success:
- Duplicate or out-of-order event:
- Stale cache or lagging replica:
- Concurrent update:
- Burst or sustained overload:
- Client disconnect and recovery:

## Verification and operation

- Correctness properties to verify:
- Capacity assumptions to measure:
- User-visible health metrics:
- Recovery and backup restoration procedure:
- Delivery budget (size, interaction latency):
- Migration, compatibility, and rollback plan:
- Known limitations and next scaling trigger:
```

## Compact operating principles

1. Clarify required behavior before choosing technology.
2. Estimate the resource that will constrain the design.
3. Begin simply and justify each added component.
4. Design storage from access patterns and consistency needs.
5. Separate authoritative state from caches and derived views.
6. Partition for locality while accounting for skew.
7. Move deferrable work out of the request path.
8. Design retries, duplicates, ordering, and recovery together.
9. Make failure behavior as explicit as normal behavior.
10. Measure the system and revisit choices when the evidence changes.
11. Treat third-party calls, browser storage, and the host's limits as design inputs with defined failure behavior.
12. Ship small, with a switch and a way back; keep personal data minimal and deletable.

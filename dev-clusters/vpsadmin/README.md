# vpsAdmin Dev Clusters

## Portal controls and retained starts

The workspace portal offers Start/Stop and Release beside cluster readiness.
Start runs `vpsadmin-devcluster start <slug> --existing`, which reuses the saved
topology and network, validates the requested layout against the session's
selected sources, and boots the proved applied payloads. It requires existing cluster state and configuration and
accepts no other options. Stop keeps persistent disks and configuration;
Release stops the cluster and removes them after confirmation.

Use the CLI for initial setup and maintenance recovery. A pending maintenance
hold permits Stop but disables ordinary Start and Release. Normal source/schema
compatibility requirements still apply when starting retained disks.

The providers return available `actions` only when the portal sets
`DEVCLUSTER_PORTAL_CONTROLS=1`; ordinary status JSON stays compatible with older
readers. This environment also makes the cluster mutation lock nonblocking, so
overlapping portal/native operations refuse rather than queue. The generic
runtime's [provider contract](https://github.com/aither64/dev-workspace/blob/master/docs/workspace-portal.md#cluster-provider-status-and-shutdown-contract)
owns the HTTP and status interface. No disk or cluster-state conversion is
required.

The installed `vpsadmin-devcluster` command runs vpsAdmin development clusters
from feature worktrees under `worktrees/<slug>/`. Run it from the registered
workspace or pass `--workspace NAME` before the command.

Runtime state, certificates, SSH keys, result links, and logs are stored under
`.dev-clusters/` at the workspace root and are intentionally not tracked by git.

The selected vpsAdminOS source must provide OSVM's per-disk `preserve` setting,
`rootDisk` descriptors, `overlays.all` and `vpsadminosRubyGemConfig`. The runner
checks the disk API before constructing any VM. Update older selected OS
sources before starting the cluster. Existing complete VM disk images need no
conversion.

Services and DNS root disks are retained across stop/start. Apply configuration
changes with `update` while the VMs are running so their disks contain the new
closures. Starting retained disks with older runner versions can replace them
with fresh images and erase their data.

### Build candidates and retained boot selections

`result-config` describes the configuration built for the operation. An ordinary
update includes new payloads only for its selected targets and retains the other
guests' applied descriptors. The provider records the
retained boot selection in one private `applied-config.json` envelope. Its
version-1 format contains the workspace/slug, full configuration, machine
provenance and one nullable pending operation. Guest proof determines which
built descriptors become part of the retained selection.

An update records its pending target before copy or activation. It promotes
that target's complete descriptor after verifying exact `/run/current-system`,
closure validity, executable init where applicable and a guest GC root.
A services update also finishes its restart and Node refresh before promotion.
The provider retains every other descriptor and proof. On failure, the target
stays pending and completed earlier targets remain recorded. A retry may select
a new candidate for the same target; another target cannot clear that pending
operation.

Ordinary cold start uses only a complete, non-pending applied selection. A newly
built candidate validates the requested routing/layout but does not replace
retained boot payloads. Ordinary NixOS updates may change toplevel/kernel/initrd
while preserving the reused disk's recorded `rootDisk.image`; direct vpsAdminOS updates may change
toplevel/kernel/initrd/squashfs. Spin, boot options, resources, preserved disk
fields, networks and shared mounts must remain exact. The separate maintenance
copy-only procedure below retains its existing source-image rules.

Fresh creation records a pending boot before starting guests and establishes
residency after full boot proof. Legacy images remain readable, but an ordinary
update refuses a target without validated applied proof. Existing residency
recovery may establish that proof when historical evidence supports it. Cold
start requires proof for every guest. A build, image age, stale readiness file
or another guest's proof cannot establish the missing context. This requirement
does not change the stored envelope format.

Full boot proof isolates noninteractive SSH from caller stdin and checks that
every configured guest has proved its exact system and rooted closure once.
Failed enumeration, missing or duplicate coverage, or a failed guest proof
leaves the boot pending without publishing a complete applied selection.

## Maintenance boot for retained disks

When the cluster is stopped and the required services closure has not been
copied into its retained disk, use a recorded resident configuration to boot
services with application writers held from initial boot. This requires the
maintenance-aware provider and runtime transition policy 3. Keep a private
database backup and positive evidence that the exact services closure is
resident before beginning. A selected build or stale ready file does not prove
residency.

```sh
vpsadmin-devcluster maintenance-start <slug> \
  --resident-config /nix/store/recorded-config \
  --expect-services-toplevel /nix/store/recorded-services \
  --residency-evidence /private/residency-evidence.json
vpsadmin-devcluster update <slug> services --copy-only
vpsadmin-devcluster stop <slug>
vpsadmin-devcluster start <slug> --copied-config
```

The evidence file must be an operator-owned regular file with mode 0600,
without a symlink, and at most 8 KiB. Its version-1 JSON has exactly these
fields:

```json
{
  "version": 1,
  "workspace": "/absolute/registered/workspace",
  "slug": "bound-session-slug",
  "resident_config": "/nix/store/recorded-config",
  "resident_config_sha256": "64-lowercase-hex-digits",
  "services_toplevel": "/nix/store/recorded-services",
  "evidence_kind": "prior_copy",
  "evidence_reference": "private operator evidence reference"
}
```

Use SHA-256 of the exact configuration bytes. `evidence_kind` accepts
`prior_activation`, `prior_copy` or `cold_residency`. The reference records
trusted operator evidence; the helper does not open the referenced artifact.
The helper bounds strings to 2048 bytes and the slug to 128 bytes. Retry must
use the same evidence bytes and resident selection; moving an identical file
is allowed. Status omits its private reference and paths.

Maintenance requires the existing owned bridge cluster, no live runner or
socket processes, and all retained managed disks present with positive size
and `preserve=true`. It starts only services. Fixed kernel masks hold the API,
seed, scheduler, supervisor, application containers, ingress and timer graph.
SSH, MariaDB and the Nix daemon remain available. MariaDB recovery and ordinary
OS bookkeeping can still write; this hold does not establish storage quiet or
repair authority. Unknown writers, activation triggers, boot parameters or
generator evidence refuse the boot. The helper passes no arbitrary kernel
parameters and checks the complete command line against its supported bound.

Copy-only requires the proved masks and the same runner and guest boot identity.
The candidate must carry the provider's exact preserving-seed contract:
`labels.vpsadminPreservingSeed` is the JSON string
`{"version":1,"existingAssignments":"preserve"}`. The enabled profile must
emit it from the selection that actually preserves existing assignments.
An old or disabled seed without this marker refuses copy. The marker does not
replace the separate API schema, scheduler and plan compatibility checks.

Copy-only verifies the complete guest closure and executable `init`, retains a
guest GC root, then records a matching next configuration. It does not activate
the closure, restart units, refresh nodes or load the API. The next configuration
changes only services and keeps every other guest entry, network, mount and
disk layout. A rebuilt services root image may have a different **source**
`rootDisk.image`; its retained destination and every other disk field stay
exact. The helper rechecks disks before machine construction and immediately
before each start. A missing disk refuses boot before OSVM can create an image.

The copied-config boot uses the recorded configuration without rebuilding it.
It releases the hold only after the new seed has run successfully, API and
supervisor are active, the normal Node refresh completes, and every guest
proves its exact recorded system and rooted closure. The complete applied
selection is published before release; publication failure leaves the hold
pending. Pending or unknown maintenance state blocks plain start, update,
refresh, restart and
reset. Status and stop remain available. Private hold/copy records and their
configuration GC roots survive stop and interruption. Failed copy has no
release receipt; stop and retry the same proved maintenance selection or
diagnose while stopped. If a new boot may have changed schema or state, verify
compatibility before selecting an old resident generation for masked recovery.
Never reset retained state or run an old package to evade a refusal.

### Correcting an unproved DNS selection while stopped

If a completed services copy recorded rebuilt DNS descriptors that were never
copied, stop the owned runner and collect trustworthy historical evidence.
Then use the metadata-only command:

```sh
vpsadmin-devcluster maintenance-recover-config <slug> \
  --residency-evidence /private/retained-boot-evidence.json
```

Recovery requires a completed pending copy in `copied` or `starting_copied`,
the existing stopped-owner/socket/address checks and all retained disks. This
metadata operation records a boot selection without building guest closures,
starting guests, copying or activating systems, or releasing the hold. It
restores the complete configured DNS primary/secondary descriptors from one
prior successful full boot.
Both prior and recorded DNS descriptors must be NixOS with compatible retained
layout. Services remains the exact copied candidate; every Node descriptor,
including squashfs, must equal its actual last update and the recorded next.
An arbitrary merged config or whole-old-config rollback is not accepted.

The operator-owned, non-symlink 0600 evidence is at most 16 KiB. Its version-1
JSON has exactly `version`, `kind` (`retained_boot_recovery`), `workspace`,
`slug`, `expected_hold_sha256` and `machines`. Use SHA-256 of the exact original
hold bytes. `machines` must contain every recorded machine, without extras.
Each entry has these fields:

```json
{
  "source_config": "/nix/store/immutable-source-config",
  "source_config_sha256": "64-lowercase-hex-digits",
  "proof_kind": "prior_boot",
  "proof_reference": "private historical continuity and action evidence reference",
  "disks": [{ "device": "dns-primary-root.img", "dev": 1, "ino": 1, "size": 1 }]
}
```

The stat numbers above are placeholders; supply actual current measurements.
DNS uses `prior_boot`, Nodes use `prior_update`, and services uses `held_copy`.
Source configs remain bounded to 2 MiB, references to 2048 bytes and machine
names to 128 bytes. The provider validates exact bindings and layout; the
trusted local operator supplies the underlying historical continuity account.
Original paths, sizes and mtimes, cold copies, and successful boot/update/copy
source records support that account when there is no known replacement, reset,
restore, truncation or contradictory evidence. Historical device/inode may be
unmeasured and must not be backfilled. Expected mtime changes from guest writes
and unexplained runner loss alone do not establish a disk replacement.

Current device/inode/size bind this stopped recovery attempt. The helper checks
them under the lifecycle lock and before each boot, refusing changed bindings.
Historical residency and payload equality need their own evidence; a fresh stat
cannot establish them or replace missing historical proof.

Recovery durably archives the exact predecessor hold and evidence as private
0600 files in a 0700 history directory, roots immutable source configs and the
derived next, then publishes the version-2 hold last. The old ledger and roots
remain intact. An identical evidence retry returns the same selection; changed
evidence refuses. The hold stays pending with its phase and copy identity
preserved. Run the existing
`start <slug> --copied-config` separately to establish full seed/refresh and
residency proof before release. A recovered selection cannot be overwritten by
a masked copy retry.

Maintenance records are version 2; legacy version 1 remains readable with its
original validation. Explicit supported transitions write version 2. Mask
policy, preserving seed, residency/recovery evidence and applied envelope stay
version 1; canonical runtime schema 1/policy 3 is unchanged. Old version-1
helpers reject version-2 holds even after release. Old providers can still
ignore applied metadata on other clusters without a version-2 hold. Rollback
requires a reviewed provider that preserves this selection contract. Never use
an old candidate helper to evade it.

Runtime policy 3 permits the supported forward transition from policy 2 with
schema 1. It conservatively rejects normal transitions to policy 2 while any
development-cluster state exists, even after maintenance completes. Recover
with a reviewed compatible package. Old candidate recovery helpers cannot
prove this maintenance state and are outside the supported procedure.

For focused provider tests, use the pinned Ruby in the repository root. The
provider has no development shell. Select its canonical runtime contract and
run each fixture in a separate process. Use the pinned Ruby's bundled gems so
an inherited user gem directory cannot replace its Minitest version:

```sh
export DEVCLUSTER_RUNTIME_CONTRACT="$(nix eval --raw --impure --expr \
  '(builtins.getFlake (toString ./.)).inputs.dev-workspace.lib.runtimeContract')"
nix shell --inputs-from . nixpkgs#ruby nixpkgs#bash nixpkgs#coreutils \
  nixpkgs#git nixpkgs#jq nixpkgs#nix nixpkgs#openssl nixpkgs#util-linux -c bash -ec '
    unset RUBYOPT
    export GEM_HOME="$(ruby -rrubygems -e "puts Gem.default_dir")"
    export GEM_PATH="$GEM_HOME"
    for name in maintenance runner commands status store_roots webui_credentials; do
      ruby "test/devcluster_${name}_test.rb"
    done
  '
```

The normal flake test check also runs these fixtures. They do not boot a guest;
generator masks, seed preservation and copy/restart interruption require the
separate disposable VM acceptance check after review.
The store-roots fixture uses real Nix adds, indirect roots and queries in a
temporary private local store. It performs no builds or GC; root-query results
prove registration, not observed survival through collection.

## Basic Usage

For a new cluster that needs React, complete the
[Web UI preparation](#optional-react-web-ui) before its first boot. Keep React
enabled in the cluster config, select a distinct `domains.newadmin`, and start
with bridge networking:

```sh
vpsadmin-devcluster start <slug> --topology dual --network bridge
```

The initial enabled layout includes the Web UI credential mount. Enabling React
after boot changes that layout; ordinary `update` and `start --existing` cannot
add the mount to retained guests. Prepare the source and configuration before
creating review fixtures that need to be preserved.

```sh
vpsadmin-devcluster start 2026-05-29-security-advisories --topology dual
vpsadmin-devcluster urls 2026-05-29-security-advisories
vpsadmin-devcluster config 2026-05-29-security-advisories
vpsadmin-devcluster refresh 2026-05-29-security-advisories
vpsadmin-devcluster update 2026-05-29-security-advisories services
vpsadmin-devcluster ssh 2026-05-29-security-advisories services
vpsadmin-devcluster stop 2026-05-29-security-advisories
vpsadmin-devcluster gcroots --cleanup
```

When running inside a `dev-session` shell, `ssh` can use
`DEV_SESSION_SLUG` automatically:

```sh
vpsadmin-devcluster ssh node1
vpsadmin-devcluster ssh services -- hostname
vpsadmin-devcluster ssh node1 -t -- bash -l
```

Topologies:

- `single`: services VM and one vpsAdminOS node.
- `dual`: services VM and two vpsAdminOS nodes.
- `storage`: services VM, two regular nodes, and one storage node.

Only one VPN-visible dev cluster should be active at a time. The cluster uses
the existing the development host dev-network names and IPs, especially
`webui.staging.example.test`. The `*-tmp.staging.example.test`
names are configured as secondary frontend entries for internal/maintenance
access tests.

Network modes:

- `bridge` is the default. It attaches VMs to `br0` and uses the predictable
  `172.16.106.*` dev addresses. The current user needs access to `/dev/kvm` and
  a usable `qemu-bridge-helper`. On the development host, deploy the host configuration
  that provides `/run/wrappers/bin/qemu-bridge-helper` and keeps
  `/etc/qemu/bridge.conf` restricted to the allowed bridges.
- `local` runs without bridge privileges. VMs talk to each other on a QEMU
  socket network and expose host forwards on localhost:
  `10443` for HTTPS, `10022` for services SSH, `10122` for node1 SSH, `10222`
  for node2 SSH, and `10322` for storage1 SSH.

The bridge helper path defaults to `/run/wrappers/bin/qemu-bridge-helper`.
Override it with `VPSADMIN_DEVCLUSTER_BRIDGE_HELPER=/path/to/helper`, or set it
to an empty value to omit the QEMU `helper=` option.

`start` and `update` keep the built cluster config rooted at
`.dev-clusters/vpsadmin/clusters/<slug>/result-config` while the cluster is in
use. `stop` removes that root after the runner exits, and `reset` removes it
with the rest of the cluster state. Applied-selection and maintenance source
roots survive ordinary stop so retained provenance stays readable. Use
`vpsadmin-devcluster gcroots` to list retained cluster config roots and
`vpsadmin-devcluster gcroots --cleanup` to remove roots for
stopped clusters left by older tooling.

Importing config JSON with `nix-store --add` does not register the store paths
named in its contents as dependencies. The provider registers indirect host GC
roots for selected boot payloads before boot, copy, activation or publishing the
selection. It covers kernel/initrd/toplevel, QEMU/virtiofs packages, squashfs/ISO,
and store-backed shares and bridge helpers. File subpaths use the containing
store item, with duplicates removed and at most 512 items per config. An existing
preserved disk does not consume its source image, so a missing old NixOS image
is allowed. Fresh disk creation requires its image. External worktree,
credential and wrapper paths keep their existing handling; these roots do not
protect them.

Permanent JSON roots use
`maintenance-source-<sha256-of-containing-store-item-path>`. Hashing the store
item path keeps distinct JSON files rooted even when their bytes are identical.
Record content digests stay unchanged, and existing roots remain in place.

Each `maintenance-payload-<sha256-of-store-item-path>` root must bind the exact
existing, registered non-derivation item. A missing item or failed registration
refuses the operation without building, substituting or repairing it. Recovery
keeps historical JSON for provenance and roots payloads from the corrected
selection. An identical retry checks or restores those roots before reporting
success. Host roots retain host store items; guest residency and disk continuity
require separate proofs.

Config/provenance and payload roots accumulate across changes and survive stop
or interruption. The provider does not prune them automatically or promise to
reclaim disk space.

Resolver behavior is configured in `config.json` under `resolver`. The default
mode, `cluster`, runs dnsmasq on the services VM, serves all devcluster host
records from the same config, and forwards other lookups to configurable
upstream nameservers. The default upstreams are the vpsFree.cz internal
resolvers `172.16.9.90` and `172.19.9.90`. Other supported modes are
`upstream`, which points every VM directly at `resolver.upstreamNameservers`;
`gateway`, which points every VM at `network.gateway`; and `none`, which leaves
the machine defaults alone.

## Configuration And Seed Data

Each cluster gets its own editable config at:

```sh
.dev-clusters/vpsadmin/clusters/<slug>/config.json
```

The package receives its defaults from the consuming workspace through
`siteConfig.clusterDefaults.vpsadmin`. On first use, the helper copies them to
the cluster config. Nix merges this config over the packaged defaults, preserving
per-cluster overrides. Use it to change domains, service and node
IP addresses, topology membership, seeded users, resource packages, pool
settings, networks, IP addresses, and mail recipients.

The optional `vpsadminosWorktree` setting selects another registered OS worktree
in the same session. See [Runtime updates](#runtime-updates) for source selection
and retained-cluster behavior.

The default seed creates:

- one hypervisor pool on each regular node, using filesystem `tank/ct`;
- public and private IPv4 networks with allocatable addresses;
- two non-admin users, `test-user1` and `test-user2`;
- default VPS resource values and per-user resource packages;
- mail recipients for admin daily reports;
- vpsfree mail templates, when the matching worktree exists;
- Adminer database browser, exposed as
  `https://adminer.staging.example.test/`;
- vpsFree.cz web, exposed as `https://web-cs.staging.example.test/`
  and `https://web-en.staging.example.test/`, when the matching
  worktree exists;
- a vpsf-status instance on the services VM, exposed as
  `https://status.staging.example.test/`.

### Incident policy declaration

To use a local incident-policy declaration, set `incidentPolicyFile` in the
cluster's `config.json`:

```json
{
  "incidentPolicyFile": "/absolute/site/incident_escalation.rb"
}
```

The value must be an absolute path to a readable regular file. Empty or relative
paths, missing files, directories, symlinks and other JSON types are rejected.
Omitting the key or setting it to null keeps the existing fixture configuration,
including the storage profile when it is enabled.

Nix reads the file once and copies its bytes into the built closure as
`incident_escalation.rb`. This replaces only the declaration in the selected
configuration directory. Sibling files and the normal preStart link installation
stay unchanged. API, supervisor and database setup use the same directory.
Selecting this file does not load the rest of the site configuration or execute
Ruby during Nix evaluation.

Later edits to the host file do not change the built closure. Apply them through
the ordinary services build/update. Setting the value to null on a later update
restores the original fixture selection without changing historical incidents.
Older providers ignore this key. Do not update with an older provider as a recovery
step when the cluster must retain the selected declaration.

### Storage profile

The storage topology can enable representative member NAS and VPS backup
policy through the cluster configuration:

```json
{
  "storageProfile": { "enable": true, "enrollment": true }
}
```

`enrollment` defaults to `true` and must be a boolean. The enabled profile
preserves existing namespace allocations/maps, personal packages and effective
resource assignments on repeat seed runs. Incompatible accounting or ambiguous
ownership refuses the update. Missing namespaces are allocated after services
and nodes are ready, through normal API chains. The disabled profile retains
the ordinary fixture seed behavior.

The profile uses the regular hypervisor pools as sources and creates separate
`tank/backup` and `tank/nas` roots on the storage node. Both have an initial
limit of 32 datasets. They share the same physical zpool. Provision checks
catalog and physical root presence before Pool creation and refuses adoption
of an uncatalogued root. Pool capacity must have fresh allocation evidence.

Future active level-1 members receive a shared package with 4 CPUs, 4096 MiB
memory, 2048 MiB swap, 8192 MiB disk space, four public IPv4 addresses and
16 private IPv4 addresses. Their NAS root has a 1024 MiB quota. Existing users
keep their entitlement; catch-up reports insufficient resources rather than
changing a personal package. Administrative/service accounts receive no
automatic member NAS allocation.

After the compatible services generation and Node workers are running, use:

```sh
vpsadmin-devcluster storage-profile <slug> provision
```

Provision creates missing configured roots through normal Pool chains, waits
for readiness, commits shared empty snapshot templates, then enrolls existing
members and confirmed sources. Its initial admission observation completes in
a short database transaction. Each chain and template writer checks admission
again in its own staging transaction; physical waits hold no database
transaction or freeze lock. A later freeze refuses subsequent work and retains
previously committed chains and their evidence.

Newly profile-created sources use minimum 2, maximum 3 snapshots and maximum
age 1800 seconds; new backup copies use minimum
2, maximum 5 and maximum age 3600 seconds. These are rotation targets after
successful Backup, not hard growth or physical-space bounds. Failed or locked
work and snapshot dependencies can retain more history. Existing source
retention stays unchanged. Catch-up does not Rotate; later normal Backup may
prune under that unchanged policy. A new backup copy uses only its own
dataset-create command; existing logical Dataset rows and shared templates do
not belong to that command's rollback.
Snapshot tasks use `*/5` minutes and backup tasks use `2-59/10`. Enabled
profile scheduling reloads tasks every 60 seconds. The selected API must
support interval syntax and retained shared templates before enrollment.

To retire, keep the overlay enabled and select `enrollment: false`. Complete
the supported services update/restart so every API, supervisor and scheduler
process has loaded that selection, then run:

```sh
vpsadmin-devcluster storage-profile <slug> retire
```

The loaded helper reports its enrollment value; a desired/deployed mismatch
refuses the command before effects. Editing the host config alone is not a
services restart. Retired boot still preserves existing assignments and the
preserving-seed marker. Static bootstrap only removes the exact owned future
default-package link, including while storage is read-only. It creates no
package/default and changes no Environment permissions or existing allocation.
Hooks skip new enrollment, and explicit provision, template creation, catch-up
and direct Plan add/verify refuse. Normal Plan removal remains available.

Retirement stops dispatch, requires admitted work to have settled, and removes
only owned memberships, actions/tasks, templates, Environment plan links and
the future default link in an atomic configuration transaction. It preserves
the Plan definition, all packages/assignments and storage catalog/payloads.
Remaining owned rows indicate pending retirement. Success resumes unrelated
scheduling; failure keeps the scheduler stopped and evidence available for
diagnosis. Repeating retirement or a services seed does not reactivate the
profile. Never disable the overlay on retained disks to retire or recover.
Re-enrollment requires a compatible services generation with enrollment true,
then provision. These operations do not establish quiet or repair authority.

### Storage profile verification

The optional no-VM smoke selection evaluates active and retired profile
closures, their preserving-seed marker and invalid selections. Override the
API input with the compatible source being tested; setting only a launcher
source environment variable does not replace the imported Nix module:

```sh
nix run --no-write-lock-file \
  --override-input devcluster-vpsadmin path:/absolute/compatible/vpsadmin \
  .#devcluster-check -- --storage-profile
```

The real database helper specs use that API's test environment and disposable
database. Run the wrapper from its `.#api` shell, which already enters `api/`.
It refuses an inherited `DATABASE_URL` or a configured database and controls
RSpec's options so the guard runs before schema loading:

```sh
nix develop /absolute/compatible/vpsadmin#api -c \
  /absolute/provider/dev-clusters/vpsadmin/tests/run-storage-profile-api-specs.sh
```

After committing and reviewing the provider, the explicit retained-services
fixture boots one disposable services guest across old, held and copied
generations. Its configuration arguments are fixed by the app; it accepts only
an optional new artifact directory. It checks real seeds, generator masks,
writer-start counters, interrupted copy/boot recovery and retained assignments
and payload. It keeps the hold at `starting_copied`: services-only coverage
cannot prove the full cluster's Node refresh or release.

The app evaluates and builds its two fixed fixture configurations only when
invoked, carrying the selected input sources and their declared follows into
that build. Ordinary flake checks keep the disabled default API selection.
An invocation without a compatible API override refuses the enabled candidate
configuration before starting a guest. The native runner receives only the
built store JSON files.

The same ordered example also boots one real old DNS guest and proves that its
rebuilt candidate closure is absent. It seals a fixture-only legacy selection
with that unproved DNS descriptor, recovers after stop/reap, and boots new
services with the old DNS descriptor and unchanged payload/disk identity. The
combined legacy selection is never claimed booted; six-machine unit fixtures
cover exact Node preservation. No new DNS candidate is copied or booted.

```sh
nix run --no-write-lock-file \
  --override-input devcluster-vpsadmin path:/absolute/compatible/vpsadmin \
  .#devcluster-maintenance-check
```

The fixture retains private failure artifacts and stops only its own guest.
It does not replace registered cluster disks. The existing
`host-migration-test` remains a separate required check for runtime policy
compatibility; neither fixture proves the other's contract.

The payload fixture runs against an explicitly selected, owned storage
cluster after its compatible services generation and profile provision are
ready. It requires read-write storage, a running scheduler, an active seeded
`test-admin`, and an enabled compatible OS template. Run its host script with
a new private artifact directory:

```sh
ruby dev-clusters/vpsadmin/tests/storage-profile-acceptance.rb \
  --slug <bound-session-slug> --artifact-dir /private/new-profile-fixture \
  --os-template-id <enabled-template-id>
```

Enabled services package the fixed `vpsadmin-storage-profile-acceptance`
guest wrapper from the same profile selection as the preserving seed. The
host script uses public provider SSH, provision and services-update commands;
the guest wrapper invokes only its packaged fixture through the ordinary
database task. It accepts no arbitrary script path and exports no credentials.

The fixture creates its own member, VPS and NAS child through normal chains.
Immediately before each payload write, a fresh guest `info` request checks
read-write mode, settled evidence and the bound source/destination routing.
The trial requires no concurrent operator freeze change during these direct
file writes: the observation is not an atomic interlock across DB and SSH.
It writes only those new objects, verifies full and incremental sends, and
checks both historical payload versions through normal `UseClone` read-only
views. Each view must have `readonly=on`, matching checksums and the expected
file absence. Cleanup uses normal `FreeClone` and `RemoveClone` operations
restricted to that returned, owned clone ID; it never runs the global inactive
clone sweep. Rotation and an actual scheduled cycle check the configured
retention targets and a common base for both cross-node VPS and same-node NAS
copies. Repeat provision and services seed must preserve other users'
allocations and task identities.

The host prints a numeric summary and keeps mode-0600 IDs, projections and
diagnostic files in private mode-0700 artifact directories. Guest failures
retain private mode-0700 diagnostic directories with chain and object IDs
recorded before waiting. A timeout or failure does not cancel admitted chains,
delete fixture objects, change storage mode or reset disks.
Inspect that evidence before retrying; scheduling may remain stopped. Successful
fixtures remain available for inspection and do not establish storage quiet,
repair readiness or APPLY authority.

### Optional React Web UI

The legacy PHP Web UI remains available. A separate React Web UI runs on the
services VM when the cluster config enables it:

```json
{
  "newWebui": { "enable": true },
  "domains": { "newadmin": "newadmin.devhost.example.test" }
}
```

Use a distinct DNS name for `domains.newadmin`. The consuming workspace can
enable React in its cluster defaults. New clusters use those defaults, and
existing configurations inherit missing fields during normal merging. Set
`newWebui.enable` to `false` to keep React disabled. React remains disabled
unless the merged configuration enables it.

React requires bridge networking. Set `newWebui.enable` to `false` for local
networking; `start` and `update` reject an enabled local cluster.

The public TLS endpoint proxies to the new container's private nginx on loopback
port 18082. Its OAuth BFF listens on loopback port 3001 inside that container. The
container uses the cluster CA to validate its HTTPS calls to the auth service.

Before the first boot, prepare the selected API and WebUI sources together.
Verify that the generated TypeScript SDK actually contains the API actions being
reviewed; its version label alone does not establish action support. Build and
check the matching frontend and BFF packages from the same WebUI source. For a
local archive and `importNpmLock`, follow `docs/design/PACKAGING.md` in the exact
WebUI checkout/revision selected for this cluster.
Leave an enabled setting supplied by the consuming workspace in place; this
preparation does not require changing workspace defaults.

With React enabled from the first boot, the ordinary provider supplies the
credential mount, separate OAuth client, packaged frontend/BFF services and TLS
route. A successful build establishes package readiness; verify the applied
services source and real OAuth/UI behavior after the ordinary start.

The enabled service uses API version 7.0 and a separate, nondefault OAuth
client with 20-minute access tokens and 30-day refresh tokens. Its callback is
`https://<newadmin-domain>/oauth/callback`; the PHP client's default status,
credentials and service are retained. The new container keeps BFF sessions in
its own persistent `/var/lib/vpsadmin-webui/sessions` directory.

The first enabled build generates an OAuth client ID, client secret and session
secret under
`.dev-clusters/vpsadmin/clusters/<slug>/webui-credentials/`. It keeps that
bundle across `stop`, `start` and services updates. An incomplete, malformed or
unexpected bundle stops the build; the launcher does not replace or rotate it.
By default, `newWebui.credentialsDelivery` is `"mount"`. The credentials enter
the services VM through a dedicated runtime mount and are never copied into
Nix source or cluster status. Existing enabled clusters keep this delivery
mode. Cluster reset remains a separate destructive operation under the normal
session rules.

#### Enabling React on an existing services guest

Adding the credential mount changes the VM layout. Ordinary updates and retained
starts reject that change, including after a stop. To enable React on an existing
bridge cluster that has no credential mount, explicitly select SSH delivery:

```json
{
  "newWebui": { "enable": true, "credentialsDelivery": "ssh" }
}
```

Keep its distinct `domains.newadmin` setting and all VM layout settings. With a
provider that supports this mode, use the ordinary command:

```sh
vpsadmin-devcluster update <slug> services
```

The provider first copies the services closure, then streams the three raw
credential files over its existing services SSH connection. Values never enter
command arguments, environment variables, the Nix store or command output. The
guest receiver validates the complete fixed bundle in a private sibling directory
and atomically publishes `/var/lib/vpsadmin-devcluster-webui-credentials`, owned
by root with mode 0700 and three mode-0600 files. Only then can the services switch
run. The existing runtime credential copy, container bindings and systemd
`LoadCredential` authentication remain unchanged. Missing or invalid guest
credentials prevent the OAuth seed and React container from starting.

An identical complete bundle is accepted on retry without replacing files or
rotating credentials. A conflicting, incomplete or ambiguous destination or
`.pending` sibling refuses delivery and stays intact for the operation owner to
reconcile. Preserve the host originals. A failed copy or transfer leaves the
prior applied services selection and pending update intact; a failed switch
requires the normal pending-operation reconciliation. Successful credential
delivery alone does not promote the applied selection. Maintenance copy-only
updates deliver the same bundle before publishing their copied candidate.

SSH delivery requires an existing services guest. For a new cluster, use the
default mounted delivery or first boot with React disabled and then update
services with SSH delivery. There is no automatic conversion between modes:
all existing machine-layout and share equality checks still apply.

Select a reviewed compatible workspace package before this update. The public
gateway dispatches the selected package's provider; it has no candidate-provider
override. Keep that package for recovery. An older mounted-only provider cannot
update or boot this retained SSH layout with React enabled: its added credential
share fails the layout check. It must not be used to regenerate credentials or
as a rollback step. A capable provider can update services back to the disabled
frontend while retaining the guest bundle and BFF session data.

Selected and applied configuration labels record `webuiCredentialsDelivery` and,
for SSH delivery, the receiver's closure path. These labels contain no secret
values and do not change the machine descriptors.

The packaged WebUI source is pinned to reviewed revision
`534caa83a5f97d2b40b4a126886649b14dc9e8d3`. If the same session owns
`worktrees/<slug>/vpsadmin-webui`, the launcher uses that source instead and
records its revision and dirty state in `status --json`. Both frontend and BFF
packages come from that input and must have matching provenance. Changes to a
local WebUI worktree require `update <slug> services`; there is no live Vite
process in the VM. The cluster's selected vpsAdmin worktree supplies the API,
and the packaged smoke check pins a compatible API revision.

The selected `result-config` JSON records the WebUI source revision, dirty
state, and whether it came from the pinned input or a session worktree. Status
reports those values from that selected build, even if `config.json` changes
afterward. It does not confirm that the services VM has activated the build.
Older `webui-source.json` files are ignored. A build with only the former
revision and dirty labels must be rebuilt to record its source kind.

The plugin set is configured with `plugins.enabled`. The default value is
`"all"`, which enables every plugin directory bundled in the selected vpsAdmin
worktree. Set it to a JSON array such as `["webui", "payments"]` to test a
smaller set, or to `"none"` to disable plugins.

Regular devcluster nodes set nodectld's `zfs_send` and `zfs_recv` queue
`start_delay` to `nodectld.zfsTransferStartDelay`, which defaults to `0`.
This avoids production transfer pacing during manual migration, clone, backup,
and VPS replacement testing. Set it in a cluster config only when the delay
itself is what you need to test.

After a services seed has changed pool data, `devcluster refresh <slug>` prepares
the vpsAdmin pool working directories and default pool device grants on regular
nodes, then restarts nodectld so DB-seeded pools are usable by node transactions.
`start` and `update ... services` run the same refresh automatically.
Refresh waits up to two minutes for SSH on each machine before checking the seed
or preparing a node. Probes cannot prompt for credentials; a stalled probe fails
after five seconds. A failed remote action stops refresh immediately.
On each node, refresh also waits up to three minutes for the pool to be imported
in ZFS and active in osctld before preparing directories and granting devices.

Example local start:

```sh
vpsadmin-devcluster start 2026-05-29-security-advisories --topology single --network local
```

For browser testing in `local` mode, resolve the printed dev hostnames to
`127.0.0.1` and use port `10443`, for example
`https://webui.staging.example.test:10443/`.

## HTTPS

`start` ensures a certificate set exists. By default, it generates a
workspace-local CA and leaf certificate. To reuse an existing CA and server
certificate, import a directory containing `vpsadmin-ca.crt`,
`vpsadmin-ca.key`, `vpsadmin-cert.crt`, and `vpsadmin-cert.key`:

```sh
vpsadmin-devcluster cert import /path/to/certs
```

Set `VPSADMIN_DEVCLUSTER_CERT_IMPORT_DIR=/path/to/certs` to have `start`
import an existing certificate set automatically when the cluster has no
certificate yet. When the configured domains change, the helper reissues the
leaf certificate from the current CA. If the current CA key is encrypted and
cannot sign unattended, it falls back to a fresh workspace-local CA. Set
`VPSADMIN_DEVCLUSTER_CA_PASSPHRASE` before `start` or `update` to reissue from
an encrypted imported CA instead.

Use:

```sh
vpsadmin-devcluster cert show-ca
```

to print the CA certificate path and fingerprint for browser trust setup.

## Email

Outgoing vpsAdmin mail is captured by Mailpit in the mailer container. The
Mailpit UI is exposed through the services nginx frontend at the HTTPS URL
printed by `devcluster urls`, currently
`https://mailpit.staging.example.test/`, and is protected with the
configured development basic-auth credentials. The raw Mailpit HTTP listener is
bound to `127.0.0.1` inside the services VM.

If `worktrees/<slug>/vpsfree-mail-templates` exists, its templates are copied
into the Nix closure and used as vpsAdmin's complete notification-template
source. The notification-template service reconciles them after database setup
before the repeatable development seed attaches configured mail recipients.
Both steps complete before the API or supervisor starts. Re-run:

```sh
vpsadmin-devcluster update <slug> services
```

after changing template files or the cluster mail config. Runtime virtiofs
mounts cannot be added to an already-running VM, so templates are intentionally
closure-copied instead of mounted live.

Template installation requires vpsAdmin commit `cbd0fa16` or a compatible
newer revision with authoritative notification-template mode, plus the template
repository's declarative `templates/` layout. Nix evaluation stops with an
error when the paired worktrees are incompatible. To run an older vpsAdmin and
template pair, set `mail.templates.install` to `false` in the cluster's
`config.json`. The cluster then uses vpsAdmin's bundled defaults without
reconciling the external worktree.

## Database Browser

Adminer runs on the services VM and is exposed through the same nginx HTTPS
frontend as the Web UI, API, Mailpit, and status page. The default basic-auth
credentials are printed by `devcluster urls`.

Use `MySQL`, server `127.0.0.1`, user `vpsadmin`, and password
`testMariadbApiPassword` to browse the vpsAdmin database.

## Status Page

vpsf-status runs on the services VM and is exposed through the same nginx HTTPS
frontend as the Web UI, API, and Mailpit. If `worktrees/<slug>/vpsf-status`
exists, it is used as the source for the status package. If
`worktrees/<slug>/vpsadmin-go-client` exists, it is made available to that
package for local generated-client testing.

Re-run:

```sh
vpsadmin-devcluster update <slug> services
```

after changing vpsf-status or the generated Go client.

## Runtime Updates

The web UI is served from a live symlink tree backed by the selected vpsAdmin
worktree, with Composer/vendor dependencies coming from the Nix package.
Changes to existing PHP/templates/static files are visible after normal
PHP-FPM/nginx behavior.

When `worktrees/<slug>/web` exists, the vpsFree.cz web is served from a live
symlink tree backed by that worktree. Its generated `config.php` points to the
devcluster API.

Ruby services and system-level changes use:

```sh
vpsadmin-devcluster update <slug> services
vpsadmin-devcluster update <slug> node1
```

By default, creation and ordinary updates select vpsAdminOS from
`worktrees/<slug>/vpsadminos` when that checkout exists. Otherwise, they use the
canonical repository's local `origin/staging` ref without fetching it.

To select another OS worktree in the same session, set its registered name in the
cluster's `config.json`:

```json
{
  "vpsadminosWorktree": "vpsadminos-feature"
}
```

The name must identify a registered `vpsadminos` worktree in this session, with
the recorded branch checked out. It is not a path or branch selector. An invalid
explicit selection stops the operation without falling back to the default.
Omit the setting or set it to `null` to use the default selection.

Both OS inputs, build revision metadata and dirty-source labels use this
selection. When a worktree is selected, a fresh cluster exports it at
`/mnt/vpsadminos`.

An update preserves the recorded host path exported at `/mnt/vpsadminos` and the
host QEMU and virtiofsd paths established at boot. Selecting a newer OS for the
build does not retarget the export. If the export points to a worktree, its contents
still follow that worktree. Every other requested topology or layout change must
match the retained configuration.

A new cluster shares `worktrees/<slug>/vpsfree-cz-configuration` at
`/mnt/configuration` when that checkout exists. When the applied configuration
records no configuration export in any guest, retained starts and updates leave
it absent, even if the checkout has since been created. If the export is recorded,
its path must match the selected checkout; missing or changed paths and
inconsistent guest exports still fail the layout checks. Adding the export to an
existing cluster requires a separate layout transition, which these commands do
not provide.

A `services` update builds only the services payloads, copies and switches the
services system, then completes the existing API restart and node refresh. A named
node or storage update switches only that guest. `all` updates the configured
targets sequentially and records each completed target. These switches leave the
running kernels in place. A retained cold start validates the requested layout
and boots the proved applied payloads with their recorded export and host tools.
The reused NixOS root disk keeps its recorded `rootDisk.image`.

Each requested target needs its own validated applied proof. Guests outside the
update retain their descriptors and proof status; an unproved peer does not block
a proven target. `all` requires proof for every target it updates. A retry uses
the target's prior applied VM metadata and a newly selected build candidate.
Missing or unproved target context, or a conflicting pending operation, refuses
before the build or credential preparation. Use the existing residency recovery
procedure only when historical evidence supports it. Another guest's proof cannot
establish this target's context; resetting the cluster is not a recovery step.

When changing Ruby code packaged as gems, rebuild vpsAdmin packaged gems before
updating the cluster:

```sh
cd worktrees/<slug>/vpsadmin
nix develop -c rake vpsadmin:gems
```

`start` and `update` stop if credential or source preparation fails. A failure
before Nix publishes `result-config` leaves the previous result selected, or
no result on a first build. Nix can fail after publishing a complete new
result, for example while registering its GC root. In that case, status
describes the selected build; it does not show whether the services VM
activated it. Record the selected output path and failure phase, then retry
the normal build to establish rooting and validation before updating a VM.
Keep the compatible API and database schema, WebUI credentials, and BFF
session state. Do not reset the cluster or rotate secrets to recover from this
failure. An update stops at the first failed copy, activation, or refresh.
Only targets with completed copy, activation and residency proof are promoted
in the applied envelope. A failed target remains pending; its running generation
may already have changed and needs an explicit same-target retry.

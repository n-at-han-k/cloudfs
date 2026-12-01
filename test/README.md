# E2E Tests

End-to-end tests for OpenVFS. The suite is written in Ruby with Minitest and Specinfra. Each scenario boots an OpenCloud server in Docker, runs the OpenVFS CLI/daemon against it, and asserts on facts gathered from both sides.

## Prerequisites

- Ruby with Bundler, and the gems from the repository `Gemfile` (`minitest`, `specinfra`)
- Docker with `docker compose`
- FUSE support on the host (`fusermount3` or `umount` available for cleanup)
- A working build environment for `rake build` (Gob/Go toolchain as used by this repo)

Install Ruby dependencies from the repository root:

```sh
bundle install
```

## Build

The e2e tasks build OpenVFS before running scenarios. You can also build explicitly:

```sh
rake build
```

This transpiles `src/` into `build/src/` and produces `build/openvfs`, which the tests execute.

## Running Tests

Run every scenario:

```sh
rake test:e2e:all
```

List scenario tasks:

```sh
rake -T test:e2e
```

Run a single scenario to completion:

```sh
rake test:e2e:standard-client-a-solo
```

Scenario task names are derived from `test/*_test.rb` files, with underscores replaced by hyphens.

## Stepwise Execution

Scenarios are stateful and can be advanced one step at a time. Progress is stored in `tmp/e2e/<scenario>.json`.

Show status for all standing scenarios:

```sh
rake test:e2e:status
```

Show status for one scenario:

```sh
rake 'test:e2e:standard-client-a-solo[status]'
```

Run the next step and leave the environment up:

```sh
rake 'test:e2e:standard-client-a-solo[next]'
```

Run up to a specific step:

```sh
rake 'test:e2e:standard-client-a-solo' step=3
```

Stop and tear down a standing scenario:

```sh
rake 'test:e2e:standard-client-a-solo[stop]'
```

If a scenario is already complete, rerunning it without advancing past completion is a no-op. A failed scenario is left standing at the failing step so it can be inspected.

Teardown unmounts every FUSE mount under the scenario's scratch tree and reaps the `openvfs mount run` daemons serving them, found in `/proc/mounts` and `/proc/<pid>/cmdline` rather than through the pid files `openvfs mount down` relies on. If a mount survives, teardown says so and leaves the progress file in place rather than reporting the scenario as gone.

Sweep anything already orphaned - a scratch tree deleted while its daemon was still running leaves a daemon no pid file can reach:

```sh
rake test:e2e:clean
```

This unmounts and reaps everything under `tmp/e2e`, removes the `ovfs-*` containers and volumes, and then deletes `tmp/e2e` - including the snapshots of any failed run.

If a mount will not come down even after its daemon is killed, the delete is skipped and the surviving mountpoints are printed. Deleting a scratch tree out from under a live mount is what orphans a daemon past the reach of its pid file, so the sweep refuses to do the thing it exists to undo.

## What A Scenario Creates

For a scenario named `<name>`, the suite uses:

- `tmp/e2e/<name>.json` - persisted progress/state for the scenario.
- `tmp/e2e/<name>/scratch/` - scratch tree for client XDG dirs, mount roots/mountpoints, server bind mounts, and runtime files.
- `tmp/e2e/<name>/snapshots/` - JSON snapshots of client/server facts, one per step, plus `latest.json`.

The server runs as a Docker Compose project named `ovfs-<name>` using `docker-compose.yml` and `test/compose.test.yml`. Each scenario has its own OpenCloud port declared in the test file.

## Debugging

### 1. Check scenario status

```sh
rake test:e2e:status
rake 'test:e2e:standard-client-a-solo[status]'
```

The status line shows whether the scenario is fresh, paused, failed, or done, how many steps completed, and the next step name.

### 2. Inspect snapshots

Snapshots are the fastest way to understand a failure. They contain CLI status, mount config, mount status, journal rows, conflicts, blacklist/selectivesync rows, local paths, mountpoint tree/content, unreadable files, OpenVFS logs, server container facts, server files/sizes, and server logs.

```sh
ls tmp/e2e/standard-client-a-solo/snapshots
cat tmp/e2e/standard-client-a-solo/snapshots/latest.json
jq . tmp/e2e/standard-client-a-solo/snapshots/step-03-*.json
```

Compare the failing step snapshot with the previous one to see what changed.

### 3. Inspect OpenVFS logs

The daemon log for a mount is captured in snapshots and also lives in the scratch XDG data dir:

```sh
cat tmp/e2e/standard-client-a-solo/scratch/client/data/openvfs/mounts/ta/openvfs.log
```

### 4. Inspect the journal database

The mount journal is a SQLite database:

```sh
sqlite3 tmp/e2e/standard-client-a-solo/scratch/client/data/openvfs/mounts/ta/journal.db '.tables'
sqlite3 tmp/e2e/standard-client-a-solo/scratch/client/data/openvfs/mounts/ta/journal.db 'SELECT * FROM files;'
sqlite3 tmp/e2e/standard-client-a-solo/scratch/client/data/openvfs/mounts/ta/journal.db 'SELECT * FROM conflicts;'
```

Use read-only inspection when debugging a live scenario.

### 5. Inspect server state

Server content is stored in the Docker container under `/var/lib/opencloud/storage/users/...`. You can inspect the container directly:

```sh
docker ps --filter name=ovfs-standard-client-a-solo
docker exec -it ovfs-standard-client-a-solo-opencloud-1 sh
```

Or inspect compose logs from the repo root with the scenario environment. The easiest way is usually to read `server.log` from the snapshot; it contains recent compose logs.

### 6. Reproduce manually against a standing scenario

After `next` or a failure, the mounts and server are still up. Use the scenario scratch paths from `tmp/e2e/<scenario>.json` or the config conventions:

- Mountpoint: `tmp/e2e/<name>/scratch/mnt-<mount>`
- Root/cache: `tmp/e2e/<name>/scratch/root-<mount>`
- XDG config: `tmp/e2e/<name>/scratch/client/config`
- XDG data: `tmp/e2e/<name>/scratch/client/data`

Run CLI commands against the same XDG dirs the test used:

```sh
XDG_CONFIG_HOME=tmp/e2e/standard-client-a-solo/scratch/client/config \
XDG_DATA_HOME=tmp/e2e/standard-client-a-solo/scratch/client/data \
./build/openvfs status

XDG_CONFIG_HOME=tmp/e2e/standard-client-a-solo/scratch/client/config \
XDG_DATA_HOME=tmp/e2e/standard-client-a-solo/scratch/client/data \
./build/openvfs mount status ta
```

### 7. Clean up

If you need to remove a standing scenario completely:

```sh
rake 'test:e2e:standard-client-a-solo[stop]'
```

This stops mounts, tears down the compose project, removes the scratch tree, and clears the scenario state file. Snapshots are kept outside the scratch tree during a run; a fresh `reset` in the test removes them when starting over.

## Notes

- Scenarios are intentionally serialized as one minitest test per scenario because steps are ordered and stateful.
- `settle` waits for poll cycles; timing-sensitive failures may need inspection of snapshots/logs rather than more sleeps.
- The harness gathers facts through Specinfra; if a mount is wedged, mount reads are bounded by timeouts and reported as unreadable/facts errors.
- The OpenCloud test image is built from `test/Dockerfile.test` on top of `opencloudeu/opencloud-rolling:9.0.0` and adds tools used for server-side inspection.

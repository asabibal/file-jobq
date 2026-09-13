# file-jobq

A small file-based job queue for shell work. Jobs wait in `pending/`, get moved to `claimed/` by a worker, and finish in `done/`. The queue lives in a normal directory, so you can inspect it with `ls`.

## Quick start

```sh
./bin/jobq init
./bin/jobq add "printf 'hello\n'"
# job-20250101120000-1234-5678
./bin/jobq claim worker-a
# job-20250101120000-1234-5678
./bin/jobq done job-20250101120000-1234-5678
./bin/jobq list
```

The default queue directory is `.jobq`. Change it in `config/jobq.yml`.

## Commands

| Command | What it does |
| --- | --- |
| `init` | Creates pending, claimed, done, and failed directories. |
| `add "command"` | Adds a job file and prints its id. |
| `claim [worker]` | Atomically moves the next pending job to claimed. |
| `done ID` | Moves a claimed job to done. |
| `fail ID [reason]` | Moves a claimed job to failed. |
| `status ID` | Prints the state and command for one job. |
| `list` | Prints counts for every state. |

## Configuration

`config/jobq.yml` uses simple `key: value` lines:

```yaml
queue_dir: .jobq
lock_timeout: 5
retry_limit: 3
done_keep_days: 7
```

Set `JOBQ_CONFIG` to load a different file. The parser ignores blank lines and lines starting with `#`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Command completed. |
| `1` | No job matched, or the job is not in the expected state. |
| `2` | Usage error, bad id, or missing argument. |

## Example output

```text
$ ./bin/jobq list
pending=2
claimed=1
done=4
failed=0

$ ./bin/jobq status job-20250101120000-1234-5678
id=job-20250101120000-1234-5678
state=pending
command=printf 'hello\n'
```

## Tests

```sh
./tests/test_jobq.sh
```

The test script uses a temporary queue and checks add, claim, done, fail, status, and config parsing. It does not touch your real queue.

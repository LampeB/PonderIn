"""Observe two real service-role RPCs contend for the same seed audio lease.

Run only against a disposable *_test database with migrations through 026.
psql uses the normal PG* environment on both the local Windows host and CI.
"""

import contextlib
import os
import subprocess
import time
import uuid


def main():
    if not os.environ.get("PGDATABASE", "").endswith("_test"):
        raise SystemExit("Refusing concurrency probe outside a *_test database")

    path = "seed/v1/fr/" + "7" * 64 + ".mp3"
    command = ["psql", "-XqAt", "-v", "ON_ERROR_STOP=1", "-v", f"seed_path={path}"]
    environment = dict(os.environ, PGCONNECT_TIMEOUT="5",
                       PGOPTIONS="-c statement_timeout=10000 -c idle_in_transaction_session_timeout=15000")
    label = "ponderin-seed-" + uuid.uuid4().hex

    def query(sql):
        return subprocess.run(command, input=sql, text=True, encoding="utf-8",
                              capture_output=True, check=True, timeout=12,
                              env=environment).stdout.strip()

    def start(name, sql):
        actor = subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                 stderr=subprocess.PIPE, text=True, encoding="utf-8",
                                 env=dict(environment, PGAPPNAME=name))
        actor.stdin.write(sql)
        actor.stdin.flush()
        return actor

    def wait_for(sql, description):
        deadline = time.monotonic() + 8
        while time.monotonic() < deadline:
            if query(sql) == "t":
                return
            time.sleep(0.05)
        raise AssertionError(description)

    def finish(actor, sql=""):
        if actor.stdin is not None:
            actor.stdin.write(sql)
            actor.stdin.close()
            actor.stdin = None
        output, error = actor.communicate(timeout=12)
        if actor.returncode != 0:
            raise AssertionError(f"Lease RPC process failed: {error}")
        return output.strip()

    actors = []
    cleanup = "DELETE FROM public.audio_generation_leases WHERE path=:'seed_path';"
    query(cleanup)
    try:
        first = start(label + "-first", """
BEGIN;
SET ROLE service_role;
SELECT public.acquire_seed_audio_generation(:'seed_path') IS NOT NULL;
SELECT pg_advisory_xact_lock(826026);
""")
        actors.append(first)
        wait_for(f"""SELECT EXISTS(
SELECT 1 FROM pg_locks l JOIN pg_stat_activity a USING(pid)
WHERE a.datname=current_database() AND a.application_name='{label}-first'
AND l.locktype='advisory' AND l.objid=826026 AND l.granted);""",
                 "First RPC did not reach its uncommitted seed lease")
        second = start(label + "-second", """
SET ROLE service_role;
SELECT public.acquire_seed_audio_generation(:'seed_path') IS NULL;
""")
        actors.append(second)
        wait_for(f"""SELECT EXISTS(
SELECT 1 FROM pg_stat_activity writer JOIN pg_stat_activity first
ON first.pid=ANY(pg_blocking_pids(writer.pid))
WHERE writer.datname=current_database()
AND writer.application_name='{label}-second'
AND first.application_name='{label}-first');""",
                 "Second RPC did not wait behind the uncommitted seed lease")

        # No timed sleep releases the first transaction. PostgreSQL itself must
        # report the second blocked before the observer permits the commit.
        if finish(first, "COMMIT;\n").splitlines()[0] != "t":
            raise AssertionError("The first RPC did not acquire the lease")
        if finish(second) != "t":
            raise AssertionError("The second RPC did not return an empty lease")
        if query("""SELECT count(*)=1 FROM public.audio_generation_leases
WHERE path=:'seed_path' AND expires_at > now();""") != "t":
            raise AssertionError("The committed seed reservation was lost")
        print("Seed lease: two real RPC connections serialized and returned one reservation.")
    finally:
        for actor in actors:
            if actor.poll() is None:
                with contextlib.suppress(OSError, AssertionError, subprocess.TimeoutExpired):
                    finish(actor)  # EOF rolls an unfinished first transaction back.
                if actor.poll() is None:
                    actor.kill()
                    actor.communicate()
        query(cleanup)


if __name__ == "__main__":
    main()

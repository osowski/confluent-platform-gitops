"""Tests for the cmf-keygen PreSync Job script (stdlib unittest only).

The Job generates two Secrets CMF cannot start without: the embedded MDS signing
key pair and the JKS keystore password. Replacing either one invalidates every
issued token or breaks the keystore already issued, so the script must never
write over an existing Secret. These tests extract the script from the manifest
and run it with a fake `kubectl` on PATH that keeps its Secrets in a directory
and logs every call.

Run from the repository root:
    python3 -I -m unittest discover -s scripts/tests -v
"""

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
JOB = REPO / "workloads/cmf-operator/overlays/flink-demo-rbac/cmf-keygen-job.yaml"

sys.dont_write_bytecode = True

KEYPAIR = "cmf-embedded-mds-keypair"
KEYPAIR_KEYS = ("tokenKeypair.pem", "tokenPublicKey.pem")
PASSWORDS = "cfk-cmf-jks-passwords"
PASSWORD_KEYS = ("keystore-password", "truststore-password")

FAKE_KUBECTL = r"""#!/usr/bin/env bash
echo "$*" >> "$FAKE_LOG"
verb=$1
if [ "$verb" = get ]; then
  if [ -n "${FAKE_GET_ERROR:-}" ]; then
    echo "Unable to connect to the server: net/http: TLS handshake timeout" >&2
    exit 1
  fi
  name=$3
  if [ ! -d "$FAKE_STORE/$name" ]; then
    echo "Error from server (NotFound): secrets \"$name\" not found" >&2
    exit 1
  fi
  out=""
  prev=""
  for a in "$@"; do
    if [ "$prev" = "-o" ]; then out=$a; fi
    prev=$a
  done
  case "$out" in
    name) echo "secret/$name" ;;
    jsonpath=*)
      key=${out#jsonpath=\{.data.}
      key=${key%\}}
      key=${key//\\./.}
      [ -f "$FAKE_STORE/$name/$key" ] && base64 < "$FAKE_STORE/$name/$key" | tr -d '\n'
      ;;
  esac
  exit 0
fi
if [ "$verb $2" = "create secret" ]; then
  name=$4
  if [ -d "$FAKE_STORE/$name" ]; then
    echo "Error from server (AlreadyExists): secrets \"$name\" already exists" >&2
    exit 1
  fi
  mkdir -p "$FAKE_STORE/$name"
  exit 0
fi
exit 0
"""


def job_script():
    """The bash script inside the Job's container `command`, dedented."""
    text = JOB.read_text()
    start = text.index("            - |\n") + len("            - |\n")
    end = text.index("          resources:", start)
    lines = text[start:end].splitlines()
    return "\n".join(line[14:] if line.startswith(" " * 14) else line for line in lines) + "\n"


class KeygenJobTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        root = Path(self.tmp.name)
        self.store = root / "secrets"
        self.store.mkdir()
        self.log = root / "kubectl.log"
        self.log.touch()
        bindir = root / "bin"
        bindir.mkdir()
        kubectl = bindir / "kubectl"
        kubectl.write_text(FAKE_KUBECTL)
        kubectl.chmod(0o755)
        self.bindir = bindir

    def put(self, name, keys, empty=()):
        d = self.store / name
        d.mkdir()
        for k in keys:
            (d / k).write_text("" if k in empty else "present-value")

    def run_script(self, **env):
        full = dict(os.environ)
        full.update(PATH=f"{self.bindir}:{full['PATH']}", FAKE_STORE=str(self.store), FAKE_LOG=str(self.log))
        full.update(env)
        return subprocess.run(["bash", "-c", job_script()], env=full, capture_output=True, text=True, timeout=120)

    def calls(self, verb):
        return [l for l in self.log.read_text().splitlines() if l.startswith(verb)]

    def writes(self):
        return [l for l in self.log.read_text().splitlines() if not l.startswith("get ")]

    def test_creates_both_secrets_when_absent(self):
        r = self.run_script()
        self.assertEqual(r.returncode, 0, r.stderr)
        created = self.calls("create secret generic")
        self.assertEqual(len(created), 2, created)
        self.assertTrue(any(KEYPAIR in c for c in created))
        self.assertTrue(any(PASSWORDS in c for c in created))
        self.assertTrue(any("keystore-password" in c and "truststore-password" in c for c in created))

    def test_complete_secrets_are_left_alone(self):
        self.put(KEYPAIR, KEYPAIR_KEYS)
        self.put(PASSWORDS, PASSWORD_KEYS)
        r = self.run_script()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(self.writes(), [])

    def test_transient_read_error_is_not_treated_as_absent(self):
        r = self.run_script(FAKE_GET_ERROR="1")
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(self.writes(), [], "a failed read must not lead to a write")

    def test_partial_keypair_fails_without_overwriting(self):
        self.put(KEYPAIR, ("tokenPublicKey.pem",))
        self.put(PASSWORDS, PASSWORD_KEYS)
        r = self.run_script()
        self.assertNotEqual(r.returncode, 0)
        self.assertIn(KEYPAIR, r.stderr)
        self.assertEqual(self.writes(), [])

    def test_empty_private_key_counts_as_partial(self):
        self.put(KEYPAIR, KEYPAIR_KEYS, empty=("tokenKeypair.pem",))
        self.put(PASSWORDS, PASSWORD_KEYS)
        r = self.run_script()
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(self.writes(), [])

    def test_partial_password_secret_fails_without_overwriting(self):
        self.put(KEYPAIR, KEYPAIR_KEYS)
        self.put(PASSWORDS, ("keystore-password",))
        r = self.run_script()
        self.assertNotEqual(r.returncode, 0)
        self.assertIn(PASSWORDS, r.stderr)
        self.assertEqual(self.writes(), [])

    def test_only_the_missing_secret_is_created(self):
        self.put(KEYPAIR, KEYPAIR_KEYS)
        r = self.run_script()
        self.assertEqual(r.returncode, 0, r.stderr)
        created = self.calls("create secret generic")
        self.assertEqual(len(created), 1, created)
        self.assertIn(PASSWORDS, created[0])


if __name__ == "__main__":
    unittest.main()

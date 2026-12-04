"""Exercise real rclone content checks against isolated local directories."""
import importlib.util
import os
from pathlib import Path
import shutil
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('cloud_pull', ROOT/'scripts/pull-invora-cloud-backups.py')
cloud_pull = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cloud_pull)

@unittest.skipUnless(shutil.which('rclone'), 'rclone is required for this integration test')
class CopyTests(unittest.TestCase):
    def test_identical_archive_with_different_timestamp_is_accepted(self):
        with tempfile.TemporaryDirectory() as d:
            src, dst = Path(d)/'source', Path(d)/'disk'
            src.mkdir(); dst.mkdir()
            (src/'backup.invora').write_bytes(b'ciphertext A')
            (dst/'backup.invora').write_bytes(b'ciphertext A')
            os.utime(src/'backup.invora',(1000000000,1000000000))
            os.utime(dst/'backup.invora',(1500000000,1500000000))
            cloud_pull.copy_verified(str(src),str(dst))
            self.assertEqual((dst/'backup.invora').read_bytes(),b'ciphertext A')
    def test_changed_same_size_archive_is_rejected_without_overwriting_disk(self):
        with tempfile.TemporaryDirectory() as d:
            src, dst = Path(d)/'source', Path(d)/'disk'
            src.mkdir(); dst.mkdir()
            (src/'backup.invora').write_bytes(b'ciphertext B')
            (dst/'backup.invora').write_bytes(b'ciphertext A')
            with self.assertRaises(RuntimeError):
                cloud_pull.copy_verified(str(src),str(dst))
            self.assertEqual((dst/'backup.invora').read_bytes(),b'ciphertext A')

if __name__ == '__main__': unittest.main()

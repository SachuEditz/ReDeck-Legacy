import unittest
from tempfile import TemporaryDirectory
from pathlib import Path
from unittest.mock import patch
import sys
from build_pcdeck import patch_uia,migrate,GUARD,OLD
from pcdeck_companion_core import worker_command,Supervisor

class BuildTests(unittest.TestCase):
    def test_patch(self):
        text="def worker_main(): pass\n"+GUARD+"\n    worker_main()\ncmd="+OLD+"\n"
        fixed,isolated=patch_uia(text)
        self.assertIn("getattr(sys, 'frozen', False)",fixed)
        self.assertNotIn(GUARD,isolated)
        self.assertNotIn("cmd=",isolated)
    def test_unknown_patch_refused(self):
        with self.assertRaises(ValueError):patch_uia("def worker_main(): pass")
    def test_frozen_command(self):
        with patch.object(sys,"frozen",True,create=True):
            self.assertEqual(worker_command("ignored"),[sys.executable,"--worker"])
    def test_no_spotify_required(self):
        with TemporaryDirectory() as tmp:
            root=Path(tmp);src=root/"source";data=root/"data";src.mkdir()
            migrate(src,data)
            self.assertTrue((data/"Lyrics").is_dir())
            self.assertFalse((data/"pcdeck_spotify_local.json").exists())
    def test_migration(self):
        with TemporaryDirectory() as tmp:
            root=Path(tmp);src=root/"source";data=root/"data";src.mkdir()
            (src/"pcdeck_spotify_local.json").write_text("test-key")
            (src/"pcdeck_apps_local.json").write_text("old-list")
            (src/"Lyrics").mkdir()
            (src/"Lyrics"/"original.lrc").write_text("[00:01]Original test")
            (src/"Lyrics"/"PCDeck-Timing-Test-1.lrc").write_text("test")
            migrate(src,data)
            self.assertEqual((data/"pcdeck_spotify_local.json").read_text(),"test-key")
            self.assertTrue((data/"Lyrics"/"original.lrc").is_file())
            self.assertFalse((data/"Lyrics"/"PCDeck-Timing-Test-1.lrc").exists())
            (data/"pcdeck_apps_local.json").write_text("new-list")
            migrate(src,data)
            self.assertEqual((data/"pcdeck_apps_local.json").read_text(),"new-list")
            (src/"pcdeck_spotify_local.json").write_text("different-key")
            with self.assertRaises(ValueError):migrate(src,data)
            self.assertEqual((data/"pcdeck_spotify_local.json").read_text(),"test-key")
if __name__=="__main__":unittest.main()

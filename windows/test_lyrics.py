import tempfile,unittest
from pathlib import Path
from pcdeck_lyrics import parse,Catalog,response

SAMPLE=b"[ti:Quiet Blue]\n[ar:Test Artist]\n[00:02.00]Original sample\n[00:04.125][00:06]Another line\n[00:08.0]\n"

class Parser(unittest.TestCase):
    def test_timestamps(self):
        t,rows=parse(SAMPLE);self.assertEqual(t["ti"],"Quiet Blue")
        self.assertEqual([r["ms"] for r in rows],[2000,4125,6000,8000])
        self.assertEqual(rows[-1]["text"],"")
    def test_offset(self):
        _,rows=parse(SAMPLE+b"[offset:+250]")
        self.assertEqual(rows[0]["ms"],1750)
    def test_negative_offset(self):
        _,rows=parse(SAMPLE+b"[offset:-500]")
        self.assertEqual(rows[0]["ms"],2500)
    def test_utf16(self):
        _,rows=parse(SAMPLE.decode().encode("utf-16"));self.assertEqual(len(rows),4)
    def test_word_stamps_removed(self):
        _,r=parse(b"[00:01.0]<00:01.0>One <00:01.5>step");self.assertEqual(r[0]["text"],"One step")
    def test_invalid_seconds(self):
        _,r=parse(b"[00:99.0]bad");self.assertFalse(r)
    def test_oversize(self):
        with self.assertRaises(ValueError):parse(b"a"*131073)
    def test_same_stamp_merge(self):
        _,r=parse(b"[00:01.0]One\n[00:01.0]Two");self.assertEqual(r[0]["text"],"One\nTwo")

class Match(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.root=Path(self.tmp.name)
        (self.root/"arbitrary.lrc").write_bytes(SAMPLE);self.c=Catalog(self.root)
    def tearDown(self):self.tmp.cleanup()
    def test_tag_match(self):self.assertIsNotNone(self.c.lookup("Quiet Blue","Test Artist")[0])
    def test_wrong_artist(self):self.assertIsNone(self.c.lookup("Quiet Blue","Different")[0])
    def test_apple_artist_album(self):self.assertIsNotNone(self.c.lookup("Quiet Blue","Test Artist — Test Album")[0])
    def test_ambiguous(self):
        (self.root/"another.lrc").write_bytes(SAMPLE)
        self.assertIn("Multiple",self.c.lookup("Quiet Blue","Test Artist")[1])
    def test_filename_fallback(self):
        (self.root/"Other Artist - Other Title.lrc").write_text("[00:01.00]Original line")
        self.assertIsNotNone(self.c.lookup("Other Title","Other Artist")[0])
    def test_symlink_ignored(self):
        try:
            (self.root/"copy.lrc").symlink_to(self.root/"arbitrary.lrc")
        except OSError as e:
            if getattr(e, "winerror", None) == 1314:
                self.skipTest("Windows symlink permission unavailable")
            raise
        self.assertIsNotNone(self.c.lookup("Quiet Blue","Test Artist")[0])
    def test_response_revision(self):
        media={"available":True,"title":"Quiet Blue","artist":"Test Artist","id":"Spotify.exe","position":3,"duration":10,"status":4}
        a=response(media,self.c);self.assertEqual(len(a["lines"]),4)
        self.assertTrue(a["playing"]);self.assertNotIn("lines",response(media,self.c,a["revision"]))
        media["title"]="Other Title"
        self.assertFalse(response(media,self.c,a["revision"])["has_lyrics"])
    def test_demo_filename_excluded(self):
        (self.root/"PCDeck-Timing-Test-abcd.lrc").write_bytes(SAMPLE)
        self.assertIsNotNone(self.c.lookup("Quiet Blue","Test Artist")[0])
    def test_renamed_demo_excluded(self):
        (self.root/"renamed.lrc").write_bytes(SAMPLE+b"[00:12]This is a sync test, not song lyrics\n")
        self.assertIsNotNone(self.c.lookup("Quiet Blue","Test Artist")[0])
    def test_only_demo_matches(self):
        (self.root/"arbitrary.lrc").unlink()
        (self.root/"PCDeck-Timing-Test-test.lrc").write_bytes(SAMPLE)
        self.assertIsNone(self.c.lookup("Quiet Blue","Test Artist")[0])
    def test_wrong_album(self):
        (self.root/"arbitrary.lrc").write_bytes(SAMPLE+b"[al:Different Album]\n")
        self.assertIsNone(self.c.lookup("Quiet Blue","Test Artist","Correct Album")[0])
    def test_valid_album(self):
        (self.root/"arbitrary.lrc").write_bytes(SAMPLE+b"[al:Correct Album]\n")
        self.assertIsNotNone(self.c.lookup("Quiet Blue","Test Artist — Correct Album")[0])
    def test_empty_media(self):self.assertFalse(response({"available":False},self.c)["available"])

if __name__=="__main__":unittest.main()

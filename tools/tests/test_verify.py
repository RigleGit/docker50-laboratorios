import io
import os
import stat
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import verify  # noqa: E402


def make_lab(root, n, script):
    d = Path(root) / "laboratorios" / f"{n:02d}"
    d.mkdir(parents=True, exist_ok=True)
    if script is not None:
        p = d / "comprobar.sh"
        p.write_text(script)
        p.chmod(p.stat().st_mode | stat.S_IXUSR)
    return d


class Ranges(unittest.TestCase):
    def test_single_and_range(self):
        self.assertEqual(verify.parse_ranges(["3"]), [3])
        self.assertEqual(verify.parse_ranges(["1-4"]), [1, 2, 3, 4])
        self.assertEqual(verify.parse_ranges(["5-7", "12", "6"]), [5, 6, 7, 12])

    def test_default_uses_available(self):
        self.assertEqual(verify.parse_ranges([], [3, 1, 2]), [1, 2, 3])

    def test_invalid(self):
        for bad in ("x", "0", "9-3", "1-100", "1-", "-3"):
            with self.assertRaises(ValueError, msg=bad):
                verify.parse_ranges([bad])

    def test_prefix_regex(self):
        rx = verify.prefix_regex(4)
        for ok in ("dl50-04-web", "dl50-04_default", "dl50-04"):
            self.assertTrue(rx.match(ok), ok)
        for bad in ("dl50-040-web", "dl50-14-web", "otro-dl50-04-web", "dl50-4-web"):
            self.assertFalse(rx.match(bad), bad)


class Labs(unittest.TestCase):
    def test_find_labs(self):
        with tempfile.TemporaryDirectory() as t:
            make_lab(t, 2, "")
            make_lab(t, 10, "")
            (Path(t) / "laboratorios" / "notas").mkdir()
            (Path(t) / "laboratorios" / "03.txt").write_text("")
            self.assertEqual(verify.find_labs(t), [2, 10])
            self.assertEqual(verify.find_labs(Path(t) / "nada"), [])


class Simulated(unittest.TestCase):
    def run_main(self, root, *args, left=None):
        out = io.StringIO()
        with mock.patch.object(verify, "docker_available", return_value=True), \
                mock.patch.object(verify, "leftover_resources",
                                  side_effect=lambda n: (left or {}).get(n, [])), \
                redirect_stdout(out):
            code = verify.main(["--root", str(root), *args])
        return code, out.getvalue()

    def test_ok_fail_missing_and_leftovers(self):
        with tempfile.TemporaryDirectory() as t:
            make_lab(t, 1, 'echo "OK lab 01"\n')
            make_lab(t, 2, 'echo roto >&2; exit 3\n')
            make_lab(t, 3, None)
            make_lab(t, 4, 'echo "OK lab 04"\n')
            code, out = self.run_main(t, left={4: [("contenedor", "dl50-04-web")]})
            self.assertEqual(code, 1)
            self.assertIn("OK    laboratorio 01", out)
            self.assertIn("FALLO laboratorio 02", out)
            self.assertIn("estado 3", out)
            self.assertIn("falta comprobar.sh", out)
            self.assertIn("contenedor: dl50-04-web", out)
            self.assertIn("1 OK, 3 FALLO", out)

    def test_all_ok_range_and_jobs(self):
        with tempfile.TemporaryDirectory() as t:
            for n in (1, 2, 3):
                make_lab(t, n, f'echo "OK lab {n:02d}"\n')
            code, out = self.run_main(t, "1-2", "--jobs", "2")
            self.assertEqual(code, 0)
            self.assertIn("2 OK, 0 FALLO", out)
            self.assertNotIn("laboratorio 03", out)

    def test_missing_ok_line_is_failure(self):
        with tempfile.TemporaryDirectory() as t:
            make_lab(t, 1, "true\n")
            code, out = self.run_main(t)
            self.assertEqual(code, 1)
            self.assertIn("no imprimió", out)

    def test_timeout(self):
        with tempfile.TemporaryDirectory() as t:
            make_lab(t, 1, "sleep 5\n")
            code, out = self.run_main(t, "--timeout", "1")
            self.assertEqual(code, 1)
            self.assertIn("superó 1 s", out)

    def test_docker_down(self):
        with tempfile.TemporaryDirectory() as t:
            make_lab(t, 1, "")
            err = io.StringIO()
            with mock.patch.object(verify, "docker_available", return_value=False), \
                    mock.patch("sys.stderr", err):
                code = verify.main(["--root", t])
            self.assertEqual(code, 2)
            self.assertIn("docker info", err.getvalue())


if __name__ == "__main__":
    unittest.main()

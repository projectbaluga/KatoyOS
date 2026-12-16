#!/usr/bin/env python3
"""Regression tests for katoy-browser URL normalization."""
import importlib.machinery
import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BROWSER_PATH = ROOT / "stage-katoy/03-tools/files/katoy-browser"
loader = importlib.machinery.SourceFileLoader("katoy_browser", str(BROWSER_PATH))
spec = importlib.util.spec_from_loader(loader.name, loader)
browser = importlib.util.module_from_spec(spec)
loader.exec_module(browser)


class NormalizeUrlTests(unittest.TestCase):
    normalize = staticmethod(browser.BrowserWindow.normalize_url)

    def test_existing_http_and_https_urls_are_preserved(self):
        self.assertEqual(self.normalize(None, "https://example.com/a"), "https://example.com/a")
        self.assertEqual(self.normalize(None, "http://example.com"), "http://example.com")

    def test_localhost_and_loopback_get_http_scheme(self):
        self.assertEqual(self.normalize(None, "localhost:8080"), "http://localhost:8080")
        self.assertEqual(self.normalize(None, "127.0.0.1:5000"), "http://127.0.0.1:5000")

    def test_absolute_file_path_becomes_file_uri(self):
        path = Path("/tmp/katoy browser test").as_uri()
        self.assertEqual(self.normalize(None, "/tmp/katoy browser test"), path)

    def test_file_uri_is_normalized(self):
        self.assertEqual(self.normalize(None, "file:///tmp/katoy%20browser"), "file:///tmp/katoy%20browser")

    def test_domain_and_ipv4_get_https_scheme(self):
        self.assertEqual(self.normalize(None, "example.com/path"), "https://example.com/path")
        self.assertEqual(self.normalize(None, "192.168.1.20:8080"), "https://192.168.1.20:8080")

    def test_search_query_is_encoded(self):
        result = self.normalize(None, "katoy os raspberry pi")
        self.assertIn("q=katoy%20os%20raspberry%20pi", result)

    def test_blank_input_is_ignored(self):
        self.assertIsNone(self.normalize(None, "   "))


if __name__ == "__main__":
    unittest.main()

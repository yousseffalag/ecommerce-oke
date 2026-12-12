"""Check the public React entry point and the three protected API routes."""

import argparse
from html.parser import HTMLParser
from urllib.error import HTTPError
from urllib.parse import urljoin, urlsplit
from urllib.request import urlopen


class Scripts(HTMLParser):
    def __init__(self):
        super().__init__()
        self.sources = []

    def handle_starttag(self, tag, attrs):
        attributes = dict(attrs)
        if tag == "script" and attributes.get("type") == "module" and attributes.get("src"):
            self.sources.append(attributes["src"])


def check(url, expected, types=()):
    try:
        response = urlopen(url, timeout=15)
    except HTTPError as error:
        response = error
    with response:
        if response.status != expected or response.geturl() != url:
            raise ValueError(f"{url} expected HTTP {expected}, got {response.status} at {response.geturl()}")
        if types and response.headers.get_content_type() not in types:
            raise ValueError(f"{url} returned an unexpected content type")
        print(f"HTTP {expected} {url}")
        return response.read() if types else b""


def verify(origin):
    page = Scripts()
    page.feed(check(origin + "/", 200, ("text/html",)).decode("utf-8"))
    if not page.sources:
        raise ValueError("React entry page has no module script")
    for source in page.sources:
        url = urljoin(origin + "/", source)
        if urlsplit(url)[:2] != urlsplit(origin)[:2]:
            raise ValueError("Expected the app bundle to be served from the release origin")
        if not check(url, 200, ("text/javascript", "application/javascript")).strip():
            raise ValueError("React bundle is empty")
    for path in ("/api/customers", "/api/products", "/bills/1"):
        check(origin + path, 401)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("origin", help="Public HTTPS origin of the deployed app")
    origin = parser.parse_args().origin.rstrip("/")
    parts = urlsplit(origin)
    if parts.scheme != "https" or not parts.hostname or parts.username or parts.path or parts.query or parts.fragment:
        parser.error("Supply an HTTPS origin without a path, credentials, query or fragment")
    try:
        verify(origin)
    except (OSError, ValueError) as error:
        parser.exit(1, f"Release check failed: {error}\n")

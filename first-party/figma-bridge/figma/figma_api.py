"""Reading a person's Figma designs from Figma's REST API with their own token.

The token stays on the person's computer: it is read from the system's own
password store (the Mac's Keychain, Windows' Credential Manager or Linux's
Secret Service) or from a file only they can read, never from a tool's input
or the plugin's files, and it is taken out of every message this module
gives. Requests go only to api.figma.com, and the pictures Figma hands back
are fetched only from Figma's own picture hosts.

Standard library only, for Python 3.9 and later.
"""

import json
import os
import re
import socket
import ssl
import stat
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.figma.com"
TIMEOUT = 20
# The most a picture from Figma may weigh before it is left out.
MOST_PICTURE = 4 * 1024 * 1024
# The most a node tree from Figma may weigh.
MOST_JSON = 24 * 1024 * 1024
KEYCHAIN_SERVICE = "Cashel Figma"
SECRET_SERVICE = "cashel-figma"
TOKEN_FILE = "figma-token"
FILE_KEY = re.compile(r"^[A-Za-z0-9]{10,64}$")
NODE_ID = re.compile(r"^(?:I?\d+[:-]\d+)(?:;\d+[:-]\d+)*$")
TOKEN = re.compile(r"^[A-Za-z0-9_\-.:]{20,256}$")
PICTURE_HOSTS = (".figma.com", ".figmausercontent.com")
# Older picture addresses are in Figma's own buckets on Amazon S3.
PICTURE_BUCKET = re.compile(r"^figma-alpha-api\.s3(?:[.-][a-z0-9-]+)*\.amazonaws\.com$")


class FigmaError(Exception):
    """Something Figma or the network refused, in words for the person."""


def token_steps():
    """How to give the plugin a Figma token, for this computer's system."""
    make = ("Make a personal access token in Figma (Settings, Security, Personal access tokens) "
            "with read access to file content and file metadata. ")
    if sys.platform == "darwin":
        return make + ("Then keep it in your Keychain: in Terminal, run "
                       "`security add-generic-password -a \"$USER\" -s \"Cashel Figma\" -w` "
                       "and paste the token when it asks. Never paste it into a chat.")
    if os.name == "nt":
        return make + ("Then keep it in Windows' Credential Manager: in a Command Prompt, run "
                       "`cmdkey /generic:\"Cashel Figma\" /user:figma /pass` and paste the token "
                       "when it asks. Never paste it into a chat.")
    return make + ("Then keep it in your keyring with "
                   "`secret-tool store --label=\"Cashel Figma\" service cashel-figma`, pasting the "
                   "token when it asks, or in the file ~/.config/cashel/figma-token that only you "
                   "can read (chmod 600). Never paste it into a chat.")


def _clean(token):
    token = (token or "").strip()
    return token if TOKEN.match(token) else None


def _run(command):
    try:
        done = subprocess.run(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL, timeout=10, check=False)
    except (OSError, subprocess.SubprocessError):
        return None
    if done.returncode != 0:
        return None
    return done.stdout.decode("utf-8", "replace")


def _windows_credential(target):
    """A generic credential's secret from Windows' Credential Manager."""
    try:
        import ctypes
        from ctypes import wintypes
    except ImportError:
        return None

    class FILETIME(ctypes.Structure):
        _fields_ = [("low", wintypes.DWORD), ("high", wintypes.DWORD)]

    class CREDENTIAL(ctypes.Structure):
        _fields_ = [("Flags", wintypes.DWORD), ("Type", wintypes.DWORD),
                    ("TargetName", wintypes.LPWSTR), ("Comment", wintypes.LPWSTR),
                    ("LastWritten", FILETIME), ("CredentialBlobSize", wintypes.DWORD),
                    ("CredentialBlob", ctypes.POINTER(ctypes.c_ubyte)),
                    ("Persist", wintypes.DWORD), ("AttributeCount", wintypes.DWORD),
                    ("Attributes", ctypes.c_void_p), ("TargetAlias", wintypes.LPWSTR),
                    ("UserName", wintypes.LPWSTR)]

    try:
        advapi = ctypes.WinDLL("advapi32", use_last_error=True)
    except (OSError, AttributeError):
        return None
    pointer = ctypes.POINTER(CREDENTIAL)()
    if not advapi.CredReadW(target, 1, 0, ctypes.byref(pointer)):
        return None
    try:
        size = pointer.contents.CredentialBlobSize
        blob = bytes(bytearray(pointer.contents.CredentialBlob[i] for i in range(size)))
    finally:
        advapi.CredFree(pointer)
    for encoding in ("utf-16-le", "utf-8"):
        try:
            text = blob.decode(encoding)
        except UnicodeDecodeError:
            continue
        if _clean(text):
            return text
    return None


def _token_file():
    if os.name == "nt":
        base = os.environ.get("APPDATA") or os.path.join(os.path.expanduser("~"), "AppData", "Roaming")
        return os.path.join(base, "Cashel", TOKEN_FILE)
    return os.path.join(os.path.expanduser("~"), ".config", "cashel", TOKEN_FILE)


def _from_file(path):
    try:
        info = os.stat(path)
    except OSError:
        return None
    # On Windows the file sits in the person's own %APPDATA%, which only they
    # and the computer's administrators can open.
    if os.name != "nt" and hasattr(os, "getuid") and info.st_uid != os.getuid():
        raise FigmaError("The token file %s belongs to someone else on this computer, so it wasn't "
                         "used. Make it again as yourself." % path)
    if os.name != "nt" and info.st_mode & (stat.S_IRWXG | stat.S_IRWXO):
        raise FigmaError("The token file %s can be read by other people on this computer, so it "
                         "wasn't used. Run `chmod 600 %s` and try again." % (path, path))
    if info.st_size > 4096:
        return None
    try:
        with open(path, "r", encoding="utf-8") as handle:
            return handle.read()
    except (OSError, UnicodeDecodeError):
        return None


def read_token():
    """The person's Figma token, from the first place that has one."""
    found = None
    if sys.platform == "darwin":
        found = _run(["/usr/bin/security", "find-generic-password", "-s", KEYCHAIN_SERVICE, "-w"])
    elif os.name == "nt":
        found = _windows_credential(KEYCHAIN_SERVICE)
    else:
        found = _run(["secret-tool", "lookup", "service", SECRET_SERVICE])
    token = _clean(found)
    if token:
        return token
    token = _clean(_from_file(_token_file()))
    if token:
        return token
    raise FigmaError("There is no Figma token on this computer yet. " + token_steps())


def parse_link(link, node=None):
    """A Figma link or file key, and a frame's id, as (file key, node id or None).

    Takes figma.com/design/<key>/..., /file/<key>/..., /proto/<key>/... and
    branch links (/design/<key>/branch/<branch key>/...), with the frame in
    `?node-id=1-2`, or a bare file key. A `node` given apart wins."""
    link = (link or "").strip()
    key, found = None, None
    if FILE_KEY.match(link):
        key = link
    else:
        try:
            parts = urllib.parse.urlsplit(link if "://" in link else "https://" + link)
        except ValueError:
            parts = None
        host = (parts.hostname or "").lower() if parts else ""
        if not parts or not (host == "figma.com" or host.endswith(".figma.com")):
            raise FigmaError("That isn't a Figma link: copy the frame's link in Figma "
                             "(right-click the frame, Copy/Paste as, Copy link to selection).")
        segments = [s for s in parts.path.split("/") if s]
        if len(segments) >= 2 and segments[0] in ("design", "file", "proto", "board", "deck"):
            key = segments[1]
            if len(segments) >= 4 and segments[2] == "branch":
                key = segments[3]
        query = urllib.parse.parse_qs(parts.query)
        if query.get("node-id"):
            found = query["node-id"][0]
    if not key or not FILE_KEY.match(key):
        raise FigmaError("That Figma link has no file in it: copy the frame's link in Figma.")
    node = (node or found or "").strip() or None
    if node is not None:
        if not NODE_ID.match(node):
            raise FigmaError("`%s` isn't a Figma layer id: they look like 12:34." % node[:40])
        node = node.replace("-", ":")
    return key, node


def figma_link(key, node):
    return "https://www.figma.com/design/%s/?node-id=%s" % (key, (node or "").replace(":", "-"))


def _context():
    context = ssl.create_default_context()
    try:
        if not context.cert_store_stats().get("x509_ca") and os.path.exists("/etc/ssl/cert.pem"):
            context.load_verify_locations("/etc/ssl/cert.pem")
    except (ssl.SSLError, OSError):
        pass
    return context


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


class Figma:
    """A small client of Figma's REST API. `opener` is replaced in tests."""

    def __init__(self, token=None, opener=None):
        self._token = token
        self._opener = opener
        self.calls = []

    @property
    def token(self):
        if self._token is None:
            self._token = read_token()
        return self._token

    def redact(self, text):
        text = str(text)
        if self._token:
            text = text.replace(self._token, "[token]")
        return re.sub(r"figd_[A-Za-z0-9_\-]+", "[token]", text)

    def _open(self, url, headers, most):
        opener = self._opener
        if opener is None:
            opener = urllib.request.build_opener(urllib.request.HTTPSHandler(context=_context()),
                                                 _NoRedirect(), urllib.request.ProxyHandler({}))
        request = urllib.request.Request(url, headers=headers)
        try:
            with opener.open(request, timeout=TIMEOUT) as answer:
                body = answer.read(most + 1)
                headers = dict(answer.headers.items()) if getattr(answer, "headers", None) else {}
                return answer.status if hasattr(answer, "status") else 200, body, headers
        except urllib.error.HTTPError as error:
            try:
                body = error.read(65536)
            except OSError:
                body = b""
            return error.code, body, dict(error.headers.items()) if error.headers else {}
        except ssl.SSLError as error:
            raise FigmaError("This computer's Python couldn't check Figma's certificate (%s). On a Mac "
                             "with Python from python.org, run its Install Certificates command once."
                             % self.redact(error))
        except (urllib.error.URLError, socket.timeout, OSError) as error:
            reason = getattr(error, "reason", error)
            raise FigmaError("Couldn't reach Figma: %s. Check this computer is online." % self.redact(reason))

    def get(self, path, query=None, kind="api"):
        """GET a path of Figma's API, as parsed JSON."""
        url = API + path
        if query:
            url += "?" + urllib.parse.urlencode({k: v for k, v in query.items() if v is not None})
        self.calls.append(path)
        status, body, headers = self._open(url, {"X-Figma-Token": self.token,
                                                 "Accept": "application/json",
                                                 "User-Agent": "cashel-figma-bridge"}, MOST_JSON)
        if len(body) > MOST_JSON:
            raise FigmaError("Figma's answer for this frame is over 24 MB, too big to turn into a screen. "
                             "Link a smaller frame.")
        if status == 200:
            try:
                return json.loads(body.decode("utf-8"))
            except (UnicodeDecodeError, ValueError):
                raise FigmaError("Figma answered with something that isn't JSON.")
        raise FigmaError(self._why(status, body, headers))

    def _why(self, status, body, headers):
        said = ""
        try:
            data = json.loads(body.decode("utf-8"))
            said = str(data.get("err") or data.get("message") or "")
        except (UnicodeDecodeError, ValueError, AttributeError):
            pass
        said = self.redact(said)[:200]
        lower = {k.lower(): v for k, v in headers.items()}
        if status == 403:
            return ("Figma refused the token (%s). Check it is still valid, has read access to file "
                    "content and metadata, and that your Figma account can open this file. %s"
                    % (said or "403", token_steps()))
        if status == 404:
            return "Figma has no such file or frame, or your account can't open it (%s)." % (said or "404")
        if status == 429:
            wait = lower.get("retry-after", "")
            low = lower.get("x-figma-rate-limit-type", "") == "low"
            words = "Figma says too many requests were made"
            if wait.isdigit():
                seconds = int(wait)
                words += "; it can be tried again in %s" % (
                    "%d minutes" % ((seconds + 59) // 60) if seconds >= 120 else "%d seconds" % seconds)
            words += "."
            if low:
                words += (" Your Figma seat is a View or Collab seat, which Figma lets read a file's "
                          "layers only a few times a month; a Dev or Full seat reads them many times "
                          "a minute.")
            return words
        if status >= 500:
            return "Figma had a problem of its own (%d); try again in a moment." % status
        return "Figma refused the request (%d%s)." % (status, ": " + said if said else "")

    def nodes(self, key, ids, version=None):
        """The node trees of `ids` in file `key`, with their outlines."""
        data = self.get("/v1/files/%s/nodes" % key, {"ids": ",".join(ids), "geometry": "paths",
                                                     "version": version})
        if data.get("err"):
            raise FigmaError("Figma couldn't read those layers: %s" % self.redact(data["err"])[:200])
        return data

    def meta(self, key):
        """A file's name, version and when it last changed."""
        data = self.get("/v1/files/%s/meta" % key)
        return data.get("file") or {}

    def frames(self, key):
        """A file's pages and the frames on each, two levels deep."""
        return self.get("/v1/files/%s" % key, {"depth": 2})

    def image_fills(self, key):
        """Every image fill's own picture in the file, as image ref to address."""
        data = self.get("/v1/files/%s/images" % key)
        return ((data.get("meta") or {}).get("images")) or data.get("images") or {}

    def render(self, key, ids, scale=1, form="png", version=None):
        """Pictures of layers drawn by Figma, as node id to address."""
        data = self.get("/v1/images/%s" % key, {"ids": ",".join(ids), "scale": scale, "format": form,
                                                "use_absolute_bounds": "true", "version": version})
        if data.get("err"):
            raise FigmaError("Figma couldn't draw those layers: %s" % self.redact(data["err"])[:200])
        return data.get("images") or {}

    def download(self, url, most=MOST_PICTURE):
        """A picture Figma handed out, from one of its picture hosts only."""
        parts = urllib.parse.urlsplit(url or "")
        host = (parts.hostname or "").lower()
        ours = host.endswith(PICTURE_HOSTS) or bool(PICTURE_BUCKET.match(host))
        if parts.scheme != "https" or not ours or parts.username or parts.port:
            raise FigmaError("Figma handed out a picture address that isn't one of its own, so it was left out.")
        self.calls.append("picture")
        status, body, headers = self._open(url, {"User-Agent": "cashel-figma-bridge"}, most)
        if status != 200:
            raise FigmaError("A picture from Figma couldn't be fetched (%d)." % status)
        if len(body) > most:
            return None
        return body, (dict((k.lower(), v) for k, v in headers.items()).get("content-type") or "")

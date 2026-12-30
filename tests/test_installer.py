#!/usr/bin/env python3
"""Integration tests for reclip-installer.

Runs install.sh / update.sh / uninstall.sh against stubbed system
commands (docker, apt-get, systemctl, nginx, curl, git) in a temp
directory. Nothing touches a real server. Run with:

    python3 -m unittest discover -s tests -v
"""
import os
import shutil
import stat
import subprocess
import sys
import tempfile
import textwrap
import threading
import time
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent

STUBS = {
    "apt-get": "#!/bin/sh\nexit 0\n",
    "systemctl": "#!/bin/sh\nexit 0\n",
    "nginx": "#!/bin/sh\nexit 0\n",
    "certbot": "#!/bin/sh\nexit 0\n",
    "dpkg": "#!/bin/sh\necho amd64\n",
    "lsb_release": "#!/bin/sh\necho noble\n",
    "ip": "#!/bin/sh\necho 'default via 192.0.2.1 dev eth0'\n",
    "docker": textwrap.dedent("""\
        #!/bin/sh
        echo "docker $*" >> "$STUB_LOG"
        case "$1" in
          --version) echo "Docker version 27.0.0" ;;
          compose)
            case "$*" in
              *version*) echo "Docker Compose version v2.30.0" ;;
            esac ;;
          ps) : ;;
          inspect)
            case "$*" in
              *State.Running*) echo "true" ;;
              *) echo "Image=reclip:production Memory=3221225472 NanoCPUs=1800000000 Pids=128" ;;
            esac ;;
          exec)
            case "$*" in
              *cdn-cgi/trace*) echo "warp=on" ;;
              *) echo "deno 2.9.9"; echo "2026.12.01" ;;
            esac ;;
          images) : ;;
        esac
        exit 0
        """),
    "curl": textwrap.dedent("""\
        #!/bin/sh
        echo "curl $*" >> "$STUB_LOG"
        case "$*" in
          *ips-v4*) echo "173.245.48.0/20" ;;
          *ips-v6*) echo "2400:cb00::/32" ;;
          *"/health"*) echo '{"status":"ok","service":"reclip","max_concurrent_downloads":2}' ;;
          *) echo "<html>reclip</html>" ;;
        esac
        exit 0
        """),
    "git": textwrap.dedent("""\
        #!/bin/sh
        echo "git $*" >> "$STUB_LOG"
        if [ "$1" = "clone" ]; then
          for last; do :; done
          mkdir -p "$last/templates" "$last/.git/info"
          printf 'from flask import Flask\\napp = Flask(__name__)\\njobs = {}\\n' > "$last/app.py"
          printf 'flask\\nyt-dlp\\n' > "$last/requirements.txt"
          printf 'FROM python:3.12-slim\\n' > "$last/Dockerfile"
          printf '#!/bin/sh\\nexec "$@"\\n' > "$last/docker-entrypoint.sh"
          printf 'services: {}\\n' > "$last/docker-compose.yml"
          printf '.git\\n' > "$last/.dockerignore"
          printf '<html></html>\\n' > "$last/templates/index.html"
        fi
        exit 0
        """),
}


class InstallerTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="reclip-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        self.stub_bin = self.tmp / "bin"
        self.stub_bin.mkdir()
        for name, body in STUBS.items():
            path = self.stub_bin / name
            path.write_text(body)
            path.chmod(0o755)
        self.stub_log = self.tmp / "stub.log"
        self.stub_log.touch()
        self.cookies = self.tmp / "cookies.txt"
        self.cookies.write_text(
            "# Netscape HTTP Cookie File\n.youtube.com\tTRUE\t/\tTRUE\t0\tSID\ttest\n"
        )
        self.env = {
            **os.environ,
            "PATH": f"{self.stub_bin}:{os.environ['PATH']}",
            "STUB_LOG": str(self.stub_log),
            "RECLIP_TEST_MODE": "1",
            "RECLIP_APP_DIR": str(self.tmp / "opt/reclip"),
            "RECLIP_CONFIG_DIR": str(self.tmp / "opt/reclip-config"),
            "RECLIP_SECRETS_DIR": str(self.tmp / "opt/reclip-secrets"),
            "RECLIP_BACKUP_DIR": str(self.tmp / "opt/reclip-backups"),
            "RECLIP_LOG_FILE": str(self.tmp / "installer.log"),
            "RECLIP_NGINX_DIR": str(self.tmp / "nginx"),
            "RECLIP_WWW_DIR": str(self.tmp / "www"),
            "RECLIP_CLEANUP_BIN": str(self.tmp / "bin/reclip-cleanup"),
            "RECLIP_CRON_FILE": str(self.tmp / "cron.d/reclip-cleanup"),
            "RECLIP_WATCHDOG_BIN": str(self.tmp / "bin/reclip-warp-watchdog"),
            "RECLIP_FORCE_IPV4": "1",
            "RECLIP_LETSENCRYPT_DIR": str(self.tmp / "letsencrypt"),
        }
        self.app_dir = Path(self.env["RECLIP_APP_DIR"])
        self.config_dir = Path(self.env["RECLIP_CONFIG_DIR"])
        self.secrets_dir = Path(self.env["RECLIP_SECRETS_DIR"])

    def run_script(self, script, *args, extra_env=None):
        env = dict(self.env)
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            ["bash", str(REPO / script), *args],
            env=env, capture_output=True, text=True, timeout=120,
        )

    def install(self, extra_env=None):
        result = self.run_script("install.sh", "reclip.example.com", extra_env=extra_env)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def test_scripts_syntax(self):
        for script in ("install.sh", "update.sh", "uninstall.sh"):
            result = subprocess.run(["bash", "-n", str(REPO / script)],
                                    capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, f"{script}: {result.stderr}")

    def test_invalid_inputs_fail(self):
        for args, extra in [
            (("install.sh", "not a domain"), None),
            (("install.sh", "../etc/passwd"), None),
            (("install.sh", "-evil.example.com"), None),
            (("install.sh", "reclip.example.com"), {"RECLIP_PROXY": "ftp://host:21"}),
            (("install.sh", "reclip.example.com"), {"RECLIP_COOKIES_FILE": "/nonexistent/cookies.txt"}),
            (("install.sh", "reclip.example.com"), {"RECLIP_MAX_CONCURRENT_DOWNLOADS": "0"}),
        ]:
            result = self.run_script(*args, extra_env=extra)
            self.assertNotEqual(result.returncode, 0, f"{args} {extra} should fail")

    def test_install_generates_youtube_ready_setup(self):
        self.install({
            "RECLIP_COOKIES_FILE": str(self.cookies),
            "RECLIP_PROXY": "socks5://user:secretpass@proxy.example.com:1080",
        })

        compose = (self.app_dir / "docker-compose.production.yml").read_text()
        dockerfile = (self.app_dir / "Dockerfile.production").read_text()
        entrypoint = (self.app_dir / "docker-entrypoint.production.sh").read_text()
        ytdlp_conf = (self.config_dir / "yt-dlp.conf").read_text()
        nginx_site = (Path(self.env["RECLIP_NGINX_DIR"]) / "sites-available/reclip.example.com").read_text()
        cf_conf = (Path(self.env["RECLIP_NGINX_DIR"]) / "conf.d/reclip-cloudflare.conf").read_text()

        # YouTube: Deno + EJS + pinned PO-token provider, internal only.
        self.assertIn("denoland/deno:bin-", dockerfile)
        self.assertIn("yt-dlp[default]", dockerfile)
        self.assertIn("bgutil-ytdlp-pot-provider==", dockerfile)
        plugin_version = dockerfile.split("bgutil-ytdlp-pot-provider==")[1].split('"')[0]
        self.assertIn(f"brainicism/bgutil-ytdlp-pot-provider:{plugin_version}", compose)
        self.assertIn("bgutil-provider:", compose)
        self.assertIn('expose:\n      - "4416"', compose)
        self.assertNotIn("4416:4416", compose)  # never published to the host
        self.assertIn("127.0.0.1:8899:8899", compose)
        self.assertIn("yt-dlp[default]", entrypoint)

        # yt-dlp config wired for every app call.
        self.assertIn("--js-runtimes deno:/usr/local/bin/deno", ytdlp_conf)
        self.assertIn("player_client=default,tv_downgraded,web_embedded,mweb,android_vr", ytdlp_conf)
        self.assertIn("youtubepot-bgutilhttp:base_url=http://bgutil-provider:4416", ytdlp_conf)
        self.assertIn("--cookies /run/secrets/reclip/cookies.txt", ytdlp_conf)
        self.assertIn("--proxy socks5://user:secretpass@proxy.example.com:1080", ytdlp_conf)
        self.assertIn("--force-ipv4", ytdlp_conf)

        # Secrets stay out of the build context / app directory.
        for path in self.app_dir.rglob("*"):
            if path.is_file():
                self.assertNotIn("secretpass", path.read_text(errors="ignore"),
                                 f"proxy secret leaked into {path}")
        self.assertEqual(stat.S_IMODE((self.config_dir / "yt-dlp.conf").stat().st_mode), 0o640)
        self.assertEqual(stat.S_IMODE((self.secrets_dir / "cookies.txt").stat().st_mode), 0o600)

        # Health, rate limits, cleanup.
        self.assertIn("proxy_pass http://127.0.0.1:8899/health;", nginx_site)
        self.assertIn("location = /api/playlist", nginx_site)
        self.assertIn("zone=reclip_playlist", cf_conf)
        self.assertIn("set_real_ip_from 173.245.48.0/20;", cf_conf)
        self.assertTrue(Path(self.env["RECLIP_CLEANUP_BIN"]).exists())
        self.assertTrue(Path(self.env["RECLIP_CRON_FILE"]).exists())
        self.assertTrue((self.app_dir / "production_app.py").exists())

        log = self.stub_log.read_text()
        self.assertIn("compose -f docker-compose.production.yml build", log)
        self.assertIn("compose -f docker-compose.production.yml up", log)
        # Build/pull happen before the running service is stopped.
        self.assertLess(log.index("build --pull"), log.index("down --remove-orphans"))

        try:
            import yaml
        except ImportError:
            yaml = None
        if yaml:
            parsed = yaml.safe_load(compose)
            self.assertEqual(set(parsed["services"]), {"reclip", "bgutil-provider"})
            self.assertNotIn("ports", parsed["services"]["bgutil-provider"])
            self.assertEqual(parsed["services"]["reclip"]["environment"]
                             ["RECLIP_MAX_CONCURRENT_DOWNLOADS"], "2")

    def test_reinstall_preserves_cookies_and_proxy_then_can_remove_proxy(self):
        self.install({
            "RECLIP_COOKIES_FILE": str(self.cookies),
            "RECLIP_PROXY": "socks5://proxy.example.com:1080",
        })
        # Update path: no env given, settings must survive.
        result = self.run_script("update.sh", "reclip.example.com")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        conf = (self.config_dir / "yt-dlp.conf").read_text()
        self.assertIn("--proxy socks5://proxy.example.com:1080", conf)
        self.assertIn("--cookies", conf)
        # Explicit empty proxy removes it; cookies stay.
        self.install({"RECLIP_PROXY": ""})
        conf = (self.config_dir / "yt-dlp.conf").read_text()
        self.assertNotIn("--proxy", conf)
        self.assertIn("--cookies", conf)

    def test_uninstall_keeps_backups_and_secrets_by_default(self):
        self.install({"RECLIP_COOKIES_FILE": str(self.cookies)})
        result = self.run_script("uninstall.sh", "reclip.example.com", "--yes")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(self.app_dir.exists())
        self.assertFalse(self.config_dir.exists())
        self.assertTrue((self.secrets_dir / "cookies.txt").exists())
        self.assertTrue(Path(self.env["RECLIP_BACKUP_DIR"]).exists())
        nginx = Path(self.env["RECLIP_NGINX_DIR"])
        self.assertFalse((nginx / "sites-available/reclip.example.com").exists())
        self.assertFalse(Path(self.env["RECLIP_CLEANUP_BIN"]).exists())
        self.assertFalse(Path(self.env["RECLIP_CRON_FILE"]).exists())

        result = self.run_script("uninstall.sh", "reclip.example.com", "--yes",
                                 "--purge-secrets", "--purge-backups")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(self.secrets_dir.exists())
        self.assertFalse(Path(self.env["RECLIP_BACKUP_DIR"]).exists())

    def test_update_without_email_keeps_letsencrypt_https(self):
        live = Path(self.env["RECLIP_LETSENCRYPT_DIR"]) / "live/reclip.example.com"
        live.mkdir(parents=True)
        (live / "fullchain.pem").write_text("cert")
        (live / "privkey.pem").write_text("key")
        self.install()
        site = (Path(self.env["RECLIP_NGINX_DIR"])
                / "sites-available/reclip.example.com").read_text()
        self.assertIn("listen 443 ssl;", site)
        self.assertIn(str(live / "fullchain.pem"), site)

    def test_warp_egress_internal_only_and_preserved(self):
        self.install({"RECLIP_WARP": "1"})
        compose = (self.app_dir / "docker-compose.production.yml").read_text()
        conf = (self.config_dir / "yt-dlp.conf").read_text()
        self.assertIn("--proxy socks5h://warp:1080", conf)
        self.assertIn("warp:", compose)
        self.assertIn("caomingjun/warp:", compose)
        self.assertIn("NET_ADMIN", compose)
        self.assertIn("reclip-warp-data:/var/lib/cloudflare-warp", compose)
        self.assertNotIn("1080:1080", compose)  # never published
        # Watchdog installed and scheduled while WARP is on.
        watchdog = Path(self.env["RECLIP_WATCHDOG_BIN"])
        self.assertTrue(watchdog.exists())
        self.assertIn("docker restart reclip-warp", watchdog.read_text())
        self.assertIn("reclip-warp-watchdog",
                      Path(self.env["RECLIP_CRON_FILE"]).read_text())
        try:
            import yaml
        except ImportError:
            yaml = None
        if yaml:
            parsed = yaml.safe_load(compose)
            self.assertIn("warp", parsed["services"])
            self.assertNotIn("ports", parsed["services"]["warp"])
            self.assertIn("warp", parsed["services"]["reclip"]["depends_on"])
        # Preserved on update without env, removed with RECLIP_WARP=0.
        result = self.run_script("update.sh", "reclip.example.com")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("--proxy socks5h://warp:1080",
                      (self.config_dir / "yt-dlp.conf").read_text())
        self.install({"RECLIP_WARP": "0"})
        self.assertNotIn("--proxy", (self.config_dir / "yt-dlp.conf").read_text())
        self.assertNotIn("caomingjun/warp",
                         (self.app_dir / "docker-compose.production.yml").read_text())
        # Watchdog removed when WARP is disabled.
        self.assertFalse(Path(self.env["RECLIP_WATCHDOG_BIN"]).exists())
        self.assertNotIn("reclip-warp-watchdog",
                         Path(self.env["RECLIP_CRON_FILE"]).read_text())

    def test_custom_ui_mounted_and_can_be_disabled(self):
        self.install()
        compose = (self.app_dir / "docker-compose.production.yml").read_text()
        self.assertIn("ui-index.html:/app/templates/index.html:ro", compose)
        ui = (self.config_dir / "ui-index.html").read_text()
        self.assertIn("AbadanVpn", ui)
        self.assertIn("/api/info", ui)
        self.assertIn("/api/download", ui)
        self.install({"RECLIP_CUSTOM_UI": "0"})
        compose = (self.app_dir / "docker-compose.production.yml").read_text()
        self.assertNotIn("ui-index.html", compose)

    def test_readme_claims_exist(self):
        readme = (REPO / "README.md").read_text()
        for script in ("install.sh", "update.sh", "uninstall.sh"):
            self.assertTrue((REPO / script).exists(), script)
            self.assertIn(script, readme)


class ProductionAppTest(unittest.TestCase):
    """Unit-test the generated wrapper with a stub Flask + upstream app."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="reclip-app-test-"))
        self.addCleanup(shutil.rmtree, self.tmp, True)
        # Generate production_app.py through the installer stubs would be
        # slow; extract it from install.sh heredoc instead.
        install = (REPO / "install.sh").read_text()
        start = install.index("cat > \"${APP_DIR}/production_app.py\" <<'PYEOF'\n") + \
            len("cat > \"${APP_DIR}/production_app.py\" <<'PYEOF'\n")
        end = install.index("\nPYEOF\n", start)
        (self.tmp / "production_app.py").write_text(install[start:end] + "\n")

        (self.tmp / "flask.py").write_text(textwrap.dedent("""\
            class _Rule:
                def __init__(self, rule): self.rule = rule
            class _UrlMap:
                def __init__(self, rules): self._rules = rules
                def iter_rules(self): return list(self._rules)
            class Flask:
                def __init__(self, name):
                    self.routes = {}
                    self.before = []
                    self.url_map = _UrlMap([])
                def route(self, rule):
                    def deco(fn):
                        self.routes[rule] = fn
                        self.url_map._rules.append(_Rule(rule))
                        return fn
                    return deco
                def before_request(self, fn):
                    self.before.append(fn)
                    return fn
            class _Request:
                method = "GET"
                path = "/"
                def get_json(self, silent=False): return {}
            request = _Request()
            def jsonify(payload): return payload
            """))
        (self.tmp / "app.py").write_text(textwrap.dedent("""\
            import threading, time
            from flask import Flask
            app = Flask(__name__)
            jobs = {}
            lock = threading.Lock()
            state = {"active": 0, "peak": 0}
            def run_download(job_id, url, format_choice, format_id):
                with lock:
                    state["active"] += 1
                    state["peak"] = max(state["peak"], state["active"])
                time.sleep(0.15)
                with lock:
                    state["active"] -= 1
                jobs[job_id]["status"] = "done"
            """))
        self._saved_path = list(sys.path)
        self._saved_env = dict(os.environ)
        os.environ["RECLIP_MAX_CONCURRENT_DOWNLOADS"] = "1"
        os.environ["RECLIP_POT_BASE_URL"] = "http://bgutil-provider:4416"
        sys.path.insert(0, str(self.tmp))
        for mod in ("production_app", "app", "flask"):
            sys.modules.pop(mod, None)
        import production_app
        self.prod = production_app

    def tearDown(self):
        sys.path[:] = self._saved_path
        os.environ.clear()
        os.environ.update(self._saved_env)
        for mod in ("production_app", "app", "flask"):
            sys.modules.pop(mod, None)

    def test_health(self):
        health = self.prod.app.routes["/health"]()
        self.assertEqual(health["status"], "ok")
        self.assertEqual(health["max_concurrent_downloads"], 1)
        self.assertTrue(health["po_token_provider_configured"])

    def test_url_guard(self):
        blocked = self.prod._url_is_blocked
        self.assertTrue(blocked("http://127.0.0.1:8899/"))
        self.assertTrue(blocked("http://10.0.0.5/video"))
        self.assertTrue(blocked("http://[::1]/"))
        self.assertTrue(blocked("http://localhost/admin"))
        self.assertTrue(blocked("file:///etc/passwd"))
        original = self.prod.socket.getaddrinfo
        try:
            self.prod.socket.getaddrinfo = lambda host, *a, **k: [
                (2, 1, 6, "", ("93.184.216.34", 0))]
            self.assertFalse(blocked("https://www.youtube.com/watch?v=x"))
            self.prod.socket.getaddrinfo = lambda host, *a, **k: [
                (2, 1, 6, "", ("192.168.1.10", 0))]
            self.assertTrue(blocked("https://evil.example.com/video"))
        finally:
            self.prod.socket.getaddrinfo = original

    def test_concurrent_limit_enforced(self):
        import app as upstream
        upstream.jobs.update({f"job{i}": {"status": "downloading"} for i in range(3)})
        threads = [threading.Thread(target=upstream.run_download,
                                     args=(f"job{i}", "https://example.com/v", "video", None))
                   for i in range(3)]
        for t in threads:
            t.start()
        for t in threads:
            t.join(timeout=10)
        self.assertEqual(upstream.state["peak"], 1)
        self.assertTrue(all(j["status"] == "done" for j in upstream.jobs.values()))


if __name__ == "__main__":
    unittest.main()

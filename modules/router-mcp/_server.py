"""MCP server for the home router's web interface: read status, manage port forwards.

The router has no API; this drives the same CGI forms as its web UI. Writes ask the human to
confirm through MCP elicitation, so a model cannot approve its own changes.
"""

import asyncio
import html
import ipaddress
import json
import os
import re
import time
import urllib.error
import urllib.parse
import urllib.request
import zlib
from pathlib import Path

from mcp.server.mcpserver import Context, MCPServer
from mcp.server.mcpserver.exceptions import ToolError
from mcp_types import ClientCapabilities, ElicitationCapability, ToolAnnotations
from pydantic import BaseModel, Field

BASE = os.environ.get("ROUTER_URL", "http://192.168.0.1").rstrip("/")
USER = os.environ.get("ROUTER_USER", "admin")
PASSWORD_FILE = os.environ.get("ROUTER_PASSWORD_FILE", "/run/secrets/ROUTER_ADMIN_PASSWORD")
LAN = ipaddress.ip_network(os.environ.get("ROUTER_LAN", "192.168.0.0/24"))
ROUTER_IP = ipaddress.ip_address(urllib.parse.urlsplit(BASE).hostname)
PREFIX = "mcp-"
# Ports the router itself listens on from the WAN side (web admin, HTTPS admin, TR-069).
RESERVED_PORTS = {88, 20655, 7547}
MAX_RULES = 50
COOLDOWN_FILE = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "router-mcp-login-failed"
COOLDOWN = 120

mcp = MCPServer(
    "router",
    instructions=(
        "Reads the home router's status, connected devices, Wi-Fi networks and port forwards, "
        "and adds or deletes port forwards. Every change asks the user to confirm. Port "
        "forwards made here are named with the 'mcp-' prefix, and only those can be deleted. "
        "The router allows one admin session at a time, so tools fail while someone is logged "
        "in to its web interface."
    ),
)
_lock = asyncio.Lock()
READ = ToolAnnotations(readOnlyHint=True, openWorldHint=False)
WRITE = ToolAnnotations(readOnlyHint=False, destructiveHint=True, openWorldHint=False)


def _quote(value):
    # jQuery's serialize() uses encodeURIComponent; the router does not decode %2A and friends.
    return urllib.parse.quote(value, safe="-_.!~*'()")


def _encode(fields):
    return "&".join(f"{_quote(k)}={_quote(v)}" for k, v in fields).encode()


def _eboo(fields):
    """Checksum cookie the router requires on form posts (util.js setEBooValueCookie)."""
    joined = "".join(k + v for k, v in fields)
    return format(zlib.crc32(joined.encode("utf-8")), "x")


class Session:
    """One login, used for a single task and always logged out afterwards."""

    def __init__(self):
        self.token = None

    def _request(self, path, data=None, cookies=None, referer="/cgi-bin/content.asp"):
        headers = {
            "Referer": BASE + referer,
            "Origin": BASE,
            "X-Requested-With": "XMLHttpRequest",
        }
        jar = dict(cookies or {})
        if self.token:
            jar["ecntToken"] = self.token
        if jar:
            headers["Cookie"] = "; ".join(f"{k}={v}" for k, v in jar.items())
        if data is not None:
            headers["Content-Type"] = "application/x-www-form-urlencoded; charset=UTF-8"
        req = urllib.request.Request(BASE + path, data=data, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=20) as resp:
                return resp.read().decode("utf-8", errors="replace")
        except urllib.error.URLError as err:
            raise ToolError(f"router unreachable: {err.reason}") from None

    def __enter__(self):
        if COOLDOWN_FILE.exists() and time.time() - COOLDOWN_FILE.stat().st_mtime < COOLDOWN:
            raise ToolError(
                "a login failed recently; not retrying, to stay clear of the router's lockout. "
                "Check the password secret before trying again."
            )
        try:
            password = Path(PASSWORD_FILE).read_text().strip()
        except OSError:
            raise ToolError(f"cannot read the router password from {PASSWORD_FILE}") from None
        body = _encode([
            ("username", USER), ("password", password), ("Language_Flag", "2"),
            ("changeflag", "0"), ("highContrast_h", "N/A"), ("contrastChangeFlag_h", "0"),
            ("selectLanguage", "English"),
        ])
        # Mirrors the login page's request, including the cookie its script sets first.
        result = json.loads(self._request(
            "/cgi-bin/check_auth.json", body, {"loginTimes": "0"}, "/cgi-bin/login.asp"
        ))
        if result.get("Locked") == "1":
            raise ToolError("the router's login is locked after failed attempts; wait a minute")
        if result.get("Logged") in ("1", "2"):
            raise ToolError(
                "another session is logged in to the router; log out of its web interface "
                "(or wait for that session to time out) and try again"
            )
        if result.get("Privilege") not in ("1", "2") or not result.get("ecntToken"):
            COOLDOWN_FILE.touch()
            raise ToolError("the router rejected the login; not retrying")
        COOLDOWN_FILE.unlink(missing_ok=True)
        self.token = result["ecntToken"]
        return self

    def __exit__(self, *exc):
        try:
            self._request("/cgi-bin/logout.cgi")
        except ToolError:
            pass
        self.token = None

    def page(self, name):
        text = self._request("/cgi-bin/" + name)
        if "/cgi-bin/login.asp" in text and len(text) < 1000:
            raise ToolError("the router ended the session unexpectedly")
        return text

    def post(self, name, fields):
        self._request("/cgi-bin/" + name, _encode(fields), {"EBOOVALUE": _eboo(fields)})


# Parsing: the router renders its state into inline JavaScript.

def _split(value):
    items = value.split(",")
    return items[:-1] if items and items[-1] == "" else items


def _arrays(text, var="vArrayStr"):
    """Map `X = <var>.split(',')` targets to their lists."""
    pattern = (
        rf'{var}\s*=\s*"([^"]*)";\s*(?:{var}\s*\+=\s*"([^"]*)";\s*)?'
        rf'(?:var\s+)?(\w+)\s*=\s*{var}\.split'
    )
    return {m[2]: _split(m[0] + m[1]) for m in re.findall(pattern, text)}


def _last_int(text, name):
    found = re.findall(rf"\b{name}\s*=\s*(\d+)\s*;", text)
    return int(found[-1]) if found else None


def _string(text, name):
    m = re.search(rf"""\b{name}\s*=\s*["']([^"']*)["']""", text)
    return m[1] if m else None


def _port_forwards(text):
    a = _arrays(text)
    rules = []
    for slot, active in enumerate(a.get("vNatActive", [])):
        if active not in ("Yes", "No"):
            continue
        rules.append({
            "slot": slot,
            "name": a["vNatMapName"][slot],
            "enabled": active == "Yes",
            "protocol": a["vNatProtocal"][slot],
            "external_port": a["vNatSTARTPORT"][slot],
            "external_port_end": a["vNatENDPORT"][slot],
            "internal_port": a["vNatINTERNALPORT"][slot],
            "internal_ip": a["vNatLOCALIP"][slot],
            "remote_host": a["vNatSrcIP"][slot],
            "nat_loopback": a["vNatLOOPBACK"][slot],
        })
    free = next(
        (i for i, v in enumerate(a.get("vNatActive", [])) if v not in ("Yes", "No")), None
    )
    return rules, free


def _ports(rule):
    start = int(rule["external_port"])
    end = int(rule["external_port_end"]) if rule["external_port_end"].isdigit() else start
    return range(start, end + 1)


def _protocols(protocol):
    return {"TCP", "UDP"} if protocol == "TCP/UDP" else {protocol}


async def _confirm(ctx, message):
    caps = ClientCapabilities(elicitation=ElicitationCapability())
    if not ctx.session.check_client_capability(caps):
        raise ToolError(
            "this MCP client cannot ask the user for confirmation (elicitation), so router "
            "changes are refused; make the change in the router's web interface instead"
        )

    class Confirm(BaseModel):
        apply: bool = Field(description="Apply this change to the router")

    result = await ctx.elicit(message, Confirm)
    if result.action != "accept" or not result.data.apply:
        raise ToolError("the user did not approve the change; nothing was changed")


async def _run(fn, *args):
    async with _lock:
        return await asyncio.to_thread(fn, *args)


# Read tools.

def _status():
    with Session() as s:
        device = s.page("sta-device.asp")
        network = s.page("sta-network.asp")
    info = {
        html.unescape(k.strip()): html.unescape(v)
        for k, v in re.findall(r"<td>\s*([^<:]{2,40}):\s*</td>\s*<td>\s*([^<]*?)\s*</td>", device)
        if k.strip() != "Serial Number"
    }
    info["cpu_load_percent"] = _last_int(device, "cpuLoad")
    info["memory_load_percent"] = _last_int(device, "memLoad")
    a = _arrays(network)
    wans = []
    for i, active in enumerate(a.get("Wan_Actives", [])):
        if active != "Yes":
            continue
        wans.append({
            "name": a["Wan_WanName"][i],
            "nat": a["WANEnNAT"][i] == "Enable",
            "encapsulation": a["Wan_ENCAP"][i],
            "ipv4_status": a["Wan_Status4"][i],
            "ipv4": a["Wan_IP4"][i],
            "gateway": a["Wan_GateWay4"][i],
            "dns": [d for d in (a["Wan_DNS4"][i], a["Wan_SecDNS4"][i]) if d != "N/A"],
            "ipv6_status": a["Wan_Status6"][i],
            "ipv6": a["Wan_IP6"][i],
        })
    return {"device": info, "wan": wans}


def _devices():
    with Session() as s:
        text = s.page("sta-user.asp")
    a = _arrays(text, "aryInfoTemp")
    static = re.search(r"binded_ip_tab\s*=\s*\[([^\]]*)\]", text)
    static_ips = set(re.findall(r'"([\d.]+)"', static[1])) if static else set()
    devices = []
    for i, ip in enumerate(a.get("PortIp", [])):
        devices.append({
            "ip": ip,
            "mac": a["PortMac"][i],
            "hostname": a["PortHostName"][i],
            "online": a["PortStatus"][i] == "1",
            "dhcp": a["PortDhcp"][i] == "1",
            "lease_remaining": a["PortExpireTime"][i] if a["PortExpireTime"][i] != "0" else None,
            "static_lease": ip in static_ips,
        })
    return devices


def _wifi():
    with Session() as s:
        user = s.page("sta-user.asp")
        clients = s.page("diag-wificlients.asp")
    networks = []
    for band, var in (("2.4 GHz", "WlanInfo"), ("5 GHz", "WlanacInfo")):
        for args in re.findall(rf"{var}\[\d+\]\s*=\s*new stWlan\(([^)]*)\)", user):
            f = re.findall(r'"([^"]*)"', args)
            networks.append({"band": band, "ssid": f[3], "enabled": f[1] == "1",
                             "security": f[4], "encryption": f[8]})
    names = _split(_string(clients, "HostNameTab") or "")
    bands = _split(_string(clients, "BandOperateTab") or "")
    signal = _split(_string(clients, "PowerLevelTab") or "")
    rate = _split(_string(clients, "NegoRateTab") or "")
    online = _split(_string(clients, "OnlineTimeTab") or "")
    band_names = {"1": "2.4 GHz", "2": "5 GHz"}
    wifi_clients = [
        {"hostname": names[i], "band": band_names.get(bands[i], bands[i]),
         "signal_dbm": int(signal[i]), "link_rate_mbps": int(rate[i]) // 1000,
         "connected_seconds": int(online[i])}
        for i in range(len(names))
    ]
    return {"networks": networks, "clients": wifi_clients}


def _list_forwards():
    with Session() as s:
        rules, _ = _port_forwards(s.page("app-natset.asp"))
    return rules


def _remote_access():
    with Session() as s:
        text = s.page("sec-aclfilter.asp")
    return _remote_state(text)


def _remote_state(text):
    return {
        "web_admin_from_internet": _last_int(text, "isEnabled") == 1,
        "web_admin_from_internet_ipv6": _last_int(text, "isEnabledv6") == 1,
        "http_port": _string(text, "wanPort"),
        "https_admin_from_internet": _last_int(text, "isHttpsAccessEnabled") == 1,
        "https_port": _string(text, "wanHttpsPort"),
        "ip_whitelist_enabled": _last_int(text, "isACLEnabled") == 1,
        "web_admin_from_lan": _last_int(text, "isLANEnabled") == 1,
    }


@mcp.tool(annotations=READ)
async def status() -> dict:
    """Router model, firmware, uptime, load and the state of each active WAN connection."""
    return await _run(_status)


@mcp.tool(annotations=READ)
async def list_devices() -> list[dict]:
    """Devices the router knows on the LAN: IP, MAC, hostname, online state and DHCP lease."""
    return await _run(_devices)


@mcp.tool(annotations=READ)
async def wifi_status() -> dict:
    """Wi-Fi networks (name, band, enabled, security) and connected Wi-Fi clients."""
    return await _run(_wifi)


@mcp.tool(annotations=READ)
async def list_port_forwards() -> list[dict]:
    """All port forwarding rules on the router."""
    return await _run(_list_forwards)


@mcp.tool(annotations=READ)
async def remote_access_status() -> dict:
    """Whether the router's admin interface can be reached from the internet."""
    return await _run(_remote_access)


# Write tools.

def _validate_forward(name, protocol, external_port, external_port_end, internal_port, ip):
    if not re.fullmatch(r"[A-Za-z0-9_-]{1,27}", name):
        raise ToolError("name must be 1-27 characters of letters, digits, '-' or '_'")
    if protocol not in ("TCP", "UDP", "TCP/UDP"):
        raise ToolError("protocol must be TCP, UDP or TCP/UDP")
    end = external_port_end or external_port
    for port in (external_port, end, internal_port):
        if not 1 <= port <= 65535:
            raise ToolError("ports must be between 1 and 65535")
    if end < external_port:
        raise ToolError("external_port_end must not be below external_port")
    if end - external_port >= 100:
        raise ToolError("a port range may cover at most 100 ports")
    if internal_port + (end - external_port) > 65535:
        raise ToolError("the internal port range runs past 65535")
    reserved = RESERVED_PORTS.intersection(range(external_port, end + 1))
    if reserved:
        raise ToolError(f"external port {min(reserved)} is used by the router itself")
    try:
        addr = ipaddress.ip_address(ip)
    except ValueError:
        raise ToolError("internal_ip must be an IPv4 address") from None
    if addr not in LAN or addr in (LAN.network_address, LAN.broadcast_address, ROUTER_IP):
        raise ToolError(f"internal_ip must be a device address in {LAN}, not the router")
    return end


def _add_forward(name, protocol, ext, ext_end, internal_port, ip):
    with Session() as s:
        rules, free = _port_forwards(s.page("app-natset.asp"))
        if free is None or len(rules) >= MAX_RULES:
            raise ToolError("the router's port forwarding table is full")
        if any(r["name"] == name for r in rules):
            raise ToolError(f"a rule named {name} already exists")
        wanted = range(ext, ext_end + 1)
        for r in rules:
            if _protocols(r["protocol"]) & _protocols(protocol) and set(_ports(r)) & set(wanted):
                raise ToolError(f"external port overlaps the existing rule {r['name']}")
        fields = [
            ("VirServer_Flag", "1"), ("EnableVirServer_Flag", "Yes"),
            ("VirServEntryCurIndex", "999"), ("VirServCurIndex", str(free)),
            *[(f"hVirServEntry{i}", "99") for i in range(MAX_RULES)],
            ("vDelEntry", "0"),
            *[(f"vEnableEntry{i}", "N/A") for i in range(MAX_RULES)],
            ("PortMappingInterface", "999"), ("radiosrv", ""), ("PortMappingEnabled", "1"),
            ("PortMappingProtocol", protocol), ("RemoteHost", ""),
            ("ExternalPort", str(ext)), ("ExternalPortEnd", str(ext_end)),
            ("InternalPort", str(internal_port)), ("InternalClient", ip),
            ("PortMappingDescription", name), ("NatLoopbackConf", "No"),
        ]
        s.post("app-natset.asp", fields)
        after, _ = _port_forwards(s.page("app-natset.asp"))
    added = [r for r in after if r["name"] == name]
    if not added:
        raise ToolError("the router did not save the rule")
    return added[0]


def _delete_forward(name):
    with Session() as s:
        rules, _ = _port_forwards(s.page("app-natset.asp"))
        rows = [i for i, r in enumerate(rules) if r["name"] == name]
        if not rows:
            raise ToolError(f"no rule named {name}")
        entries = ["99"] * MAX_RULES
        entries[rows[0]] = str(rules[rows[0]]["slot"])
        fields = [
            ("VirServer_Flag", "2"), ("EnableVirServer_Flag", "Yes"),
            ("VirServEntryCurIndex", "999"), ("VirServCurIndex", str(len(rules))),
            *[(f"hVirServEntry{i}", v) for i, v in enumerate(entries)],
            ("vDelEntry", "0"),
            *[(f"vEnableEntry{i}", "N/A") for i in range(MAX_RULES)],
            ("PortMappingInterface", "999"), ("radiosrv", ""), ("PortMappingEnabled", "1"),
            ("PortMappingProtocol", "TCP"), ("RemoteHost", ""), ("ExternalPort", ""),
            ("ExternalPortEnd", ""), ("InternalPort", ""), ("InternalClient", ""),
            ("PortMappingDescription", ""), ("NatLoopbackConf", "No"),
        ]
        s.post("app-natset.asp", fields)
        after, _ = _port_forwards(s.page("app-natset.asp"))
    if any(r["name"] == name for r in after):
        raise ToolError("the router did not delete the rule")
    return after


@mcp.tool(annotations=WRITE)
async def add_port_forward(
    ctx: Context,
    name: str,
    external_port: int,
    internal_ip: str,
    internal_port: int,
    protocol: str = "TCP",
    external_port_end: int | None = None,
) -> dict:
    """Forward an external port (or range of up to 100 ports) to a device on the LAN.

    The rule is named 'mcp-<name>'. The user must confirm before the router is changed.
    """
    full = PREFIX + name.removeprefix(PREFIX)
    end = _validate_forward(full, protocol, external_port, external_port_end,
                            internal_port, internal_ip)
    ports = str(external_port) if end == external_port else f"{external_port}-{end}"
    await _confirm(ctx, (
        f"Open {protocol} port {ports} on the internet side of the router and forward it to "
        f"{internal_ip}:{internal_port} (rule {full})? Anyone on the internet will be able to "
        "reach that device on this port."
    ))
    return await _run(_add_forward, full, protocol, external_port, end, internal_port,
                      internal_ip)


@mcp.tool(annotations=WRITE)
async def delete_port_forward(ctx: Context, name: str) -> list[dict]:
    """Delete a port forward created by this server (name starting with 'mcp-').

    The user must confirm. Returns the remaining rules.
    """
    if not name.startswith(PREFIX):
        raise ToolError(
            f"only rules named '{PREFIX}...' can be deleted here; delete other rules in the "
            "router's web interface"
        )
    await _confirm(ctx, f"Delete the router port forward {name}?")
    return await _run(_delete_forward, name)


if __name__ == "__main__":
    mcp.run()

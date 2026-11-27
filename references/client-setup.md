# Client Handover Guide (Shadowrocket & Maintenance)

When Phase 4 finishes, compute the two import URIs from `DEPLOYMENT_INFO_START`..`DEPLOYMENT_INFO_END` and the VM's external IP:

1. **Direct Endpoint (`gemini-free-relay-直连`, VLESS + Reality, Port 443)**:
   ```text
   vless://<UUID>@<EXTERNAL_IP>:443?encryption=none&flow=xtls-rprx-vision&security=reality&sni=www.apple.com&fp=chrome&pbk=<PUB_KEY>&sid=<SHORT_ID>&type=tcp#gemini-free-relay-%E7%9B%B4%E8%BF%9E
   ```

2. **Relayed Endpoint (`gemini-free-relay-中转`, Shadowsocks-2022, Port 8443)**:
   - Compute `BASE64 = base64("2022-blake3-aes-128-gcm:<SS_PASS>")`:
   ```text
   ss://<BASE64>@<EXTERNAL_IP>:8443#gemini-free-relay-%E4%B8%AD%E8%BD%AC
   ```
   - Why a separate Shadowsocks-2022 inbound? Shadowrocket's `VLESS` edit UI hides `Proxy` (`Proxy Through`), whereas `Shadowsocks` exposes `Proxy` (`Proxy Through`) directly so the user can select a fast hop in front of it.

## User Instructions to Include in Final Reply

1. **Import Both Nodes**:
   - Import the `vless://` node as `gemini-free-relay-直连` (standalone direct fallback).
   - Import the `ss://` node as `gemini-free-relay-中转`, open its `i` settings, tap `Proxy` / `Proxy Through`, and pick a fast intermediate node if desired.
2. **Optional Split-Routing (Recommended to Save 200 GiB Quota)**:
   - Duplicate `default.conf` in Shadowrocket **Config** tab (e.g. `my-ai-relay.conf`) so the original config stays intact as a 1-click fallback.
   - Paste `templates/shadowrocket-rules.conf` right under `[Rule]` in the duplicated config, enable it, and set **Global Routing** to `Config`.
3. **Daily Maintenance Commands**:
   - Connect via IAP:
     `gcloud compute ssh gemini-free-relay --project=<PROJECT_ID> --zone=us-west1-b --tunnel-through-iap`
   - Check monthly outbound usage (`tx` column): `vnstat -m`
   - Check guard logs: `tail -n 20 /var/log/traffic-guard.log`
   - Check circuit-breaker lock: `ls -l /etc/traffic-guard/TRIPPED.lock`
4. **Ephemeral IP Note**:
   - Because no static IP is reserved (to avoid `$0.01/hr` idle charges), the external IP changes if the VM is stopped and restarted next month. Update only the `Address` field in both client nodes when that happens.

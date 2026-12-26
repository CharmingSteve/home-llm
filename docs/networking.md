# LAN networking

The request travels through four layers:

```text
LAN client -> Windows firewall -> WSL2 mirrored networking -> Docker -> vLLM
```

## Working configuration

- Docker publishes the GPU service on host port 8000.
- The CPU service publishes only on `127.0.0.1:8001`; it is not a LAN listener.
- `C:\Users\rabis\.wslconfig` uses `networkingMode=mirrored`.
- `[experimental] hostAddressLoopback=true` allows the mirrored WSL listener to
  receive traffic addressed to the Windows LAN IP.
- Windows Defender Firewall allows inbound TCP 8000 on the Private profile.
- The Hyper-V firewall allows WSL TCP 8000 on the Private profile.
- The LAN interface is currently categorized Private.

The host address is currently `192.168.88.218`. Reserve this address in the
router's DHCP configuration if clients must use a stable IP. A stable DNS name
such as `xps` is preferable, but depends on router or local DNS configuration.

The CPU 4B abliterated endpoint intentionally has reduced refusal behavior and no
authentication at the vLLM layer. Keeping it on loopback limits it to local
WSL/Windows clients. Add authentication and a reviewed firewall rule before
changing its Compose bind for a LAN client.

## Rules installed

These are deliberately named:

- `Copilot-vLLM-LAN-8000`
- `Copilot-vLLM-LAN-HyperV-8000`

Review them with:

```powershell
Get-NetFirewallRule -Name Copilot-vLLM-LAN-8000
Get-NetFirewallHyperVRule -Name Copilot-vLLM-LAN-HyperV-8000
Get-NetConnectionProfile
```

Do not disable the Windows firewall to solve access problems. If the network
profile becomes Public, port 8000 should remain blocked until the profile is
corrected or the risk is accepted explicitly.

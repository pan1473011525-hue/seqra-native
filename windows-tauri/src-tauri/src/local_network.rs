use serde::Serialize;
use std::os::windows::process::CommandExt;
use std::process::Command;

const DEFAULT_SERVER_PORT: u16 = 3101;
const CREATE_NO_WINDOW: u32 = 0x08000000;

#[derive(Serialize, Clone)]
#[serde(rename_all = "camelCase")]
pub struct LocalNetworkInfo {
    pub interface_name: String,
    pub interface_type: String,
    pub address: String,
    pub port: u16,
    pub resolved_server_url: String,
}

#[derive(Clone)]
struct Candidate {
    interface_name: String,
    interface_type: &'static str,
    address: String,
    priority: u8,
}

pub fn discover_local_network(port: Option<u16>) -> Result<LocalNetworkInfo, String> {
    let port = port.unwrap_or(DEFAULT_SERVER_PORT);
    let output = Command::new("cmd")
        .args(["/C", "chcp 65001 > nul && ipconfig"])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|_| "无法获取局域网地址，请检查网络连接".to_string())?;
    if !output.status.success() {
        return Err("无法获取局域网地址，请检查网络连接".to_string());
    }

    let report = String::from_utf8_lossy(&output.stdout);
    parse_ipconfig(&report, port)
        .ok_or_else(|| "无法获取局域网地址，请检查网络连接".to_string())
}

fn parse_ipconfig(report: &str, port: u16) -> Option<LocalNetworkInfo> {
    let mut current_interface: Option<String> = None;
    let mut candidates = Vec::new();
    let mut logs = vec!["[SeqraLAN] Detected interfaces:".to_string()];

    for raw_line in report.lines() {
        let line = raw_line.trim();
        if let Some(interface_name) = adapter_name(line) {
            current_interface = Some(interface_name.to_string());
            continue;
        }

        if !is_ipv4_line(line) {
            continue;
        }
        let Some(address) = extract_ipv4(line) else { continue };
        let Some(interface_name) = current_interface.as_deref() else {
            logs.push(format!("unknown: {} ignored: missing-adapter", address));
            continue;
        };

        if is_ignored_interface(interface_name) {
            logs.push(format!("{}: {} ignored: virtual/vpn/loopback", interface_name, address));
        } else if !is_private_lan_ipv4(&address) {
            logs.push(format!("{}: {} ignored: not-private-lan", interface_name, address));
        } else if let Some((interface_type, priority)) = interface_priority(interface_name) {
            logs.push(format!("{}: {} priority: {}", interface_name, address, interface_type));
            candidates.push(Candidate {
                interface_name: interface_name.to_string(),
                interface_type,
                address,
                priority,
            });
        } else {
            logs.push(format!("{}: {} ignored: not-wifi-or-ethernet", interface_name, address));
        }
    }

    candidates.sort_by(|left, right| {
        left.priority
            .cmp(&right.priority)
            .then_with(|| left.interface_name.cmp(&right.interface_name))
            .then_with(|| left.address.cmp(&right.address))
    });
    let selected = candidates.into_iter().next();
    logs.push(match &selected {
        Some(candidate) => format!(
            "Selected: {} {} priority: {}",
            candidate.interface_name, candidate.address, candidate.interface_type
        ),
        None => "Selected: none".to_string(),
    });
    eprintln!("{}", logs.join("\n"));

    selected.map(|candidate| LocalNetworkInfo {
        resolved_server_url: format!("https://{}:{}", candidate.address, port),
        interface_name: candidate.interface_name,
        interface_type: candidate.interface_type.to_string(),
        address: candidate.address,
        port,
    })
}

fn adapter_name(line: &str) -> Option<&str> {
    if !line.ends_with(':') {
        return None;
    }
    let lower = line.to_ascii_lowercase();
    if lower.contains("adapter") || line.contains("适配器") {
        return line.rsplit_once(':').map(|(name, _)| name.trim());
    }
    None
}

fn is_ipv4_line(line: &str) -> bool {
    line.to_ascii_lowercase().contains("ipv4")
}

fn extract_ipv4(line: &str) -> Option<String> {
    let mut token = String::new();
    for ch in line.chars() {
        if ch.is_ascii_digit() || ch == '.' {
            token.push(ch);
        } else if token.contains('.') {
            if is_private_lan_ipv4(&token) || is_ipv4(&token) {
                return Some(token);
            }
            token.clear();
        } else {
            token.clear();
        }
    }
    is_ipv4(&token).then_some(token)
}

fn is_ipv4(value: &str) -> bool {
    let parts: Vec<u8> = value.split('.').filter_map(|part| part.parse::<u8>().ok()).collect();
    parts.len() == 4 && value.split('.').count() == 4
}

fn is_private_lan_ipv4(value: &str) -> bool {
    let parts: Vec<u8> = value.split('.').filter_map(|part| part.parse::<u8>().ok()).collect();
    if parts.len() != 4 {
        return false;
    }
    match (parts[0], parts[1]) {
        (10, _) => true,
        (172, second) if (16..=31).contains(&second) => true,
        (192, 168) => true,
        _ => false,
    }
}

fn is_ignored_interface(name: &str) -> bool {
    let normalized = name.to_ascii_lowercase();
    [
        "loopback", "vpn", "utun", "docker", "vmware", "vmnet", "virtualbox", "vbox",
        "hyper-v", "hyperv", "wsl", "tap", "tun", "ppp", "ipsec", "bridge",
    ]
    .iter()
    .any(|needle| normalized.contains(needle))
}

fn interface_priority(name: &str) -> Option<(&'static str, u8)> {
    let normalized = name.to_ascii_lowercase();
    if ["wi-fi", "wifi", "wireless", "wlan", "无线"].iter().any(|needle| normalized.contains(needle)) {
        return Some(("wifi", 0));
    }
    if ["ethernet", "以太网"].iter().any(|needle| normalized.contains(needle)) {
        return Some(("ethernet", 1));
    }
    None
}

#[cfg(test)]
mod tests {
    use super::parse_ipconfig;

    #[test]
    fn prefers_wifi_and_ignores_vpn() {
        let report = r#"
Ethernet adapter VPN Connection:
   IPv4 Address. . . . . . . . . . . : 10.100.29.115

Wireless LAN adapter Wi-Fi:
   IPv4 Address. . . . . . . . . . . : 192.168.3.174

Ethernet adapter Ethernet:
   IPv4 Address. . . . . . . . . . . : 192.168.3.9
"#;
        let selected = parse_ipconfig(report, 3100).expect("expected a LAN address");
        assert_eq!(selected.address, "192.168.3.174");
        assert_eq!(selected.resolved_server_url, "https://192.168.3.174:3100");
    }

    #[test]
    fn ignores_virtual_and_link_local_interfaces() {
        let report = r#"
Ethernet adapter DockerNAT:
   IPv4 Address. . . . . . . . . . . : 172.20.0.1

Ethernet adapter Hyper-V Virtual Ethernet Adapter:
   IPv4 Address. . . . . . . . . . . : 192.168.56.1

Wireless LAN adapter Wi-Fi:
   IPv4 Address. . . . . . . . . . . : 169.254.12.1
"#;
        assert!(parse_ipconfig(report, 3100).is_none());
    }
}

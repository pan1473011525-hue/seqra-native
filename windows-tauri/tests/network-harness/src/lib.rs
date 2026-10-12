#![allow(dead_code)]
#[path = "../../../src-tauri/src/identity.rs"]
mod identity;
#[path = "../../../src-tauri/src/secure_network.rs"]
mod secure_network;

#[cfg(test)]
mod tests {
    use super::*;
    use std::{path::PathBuf, process::{Child, Command, Stdio}, time::Duration};
    struct Fixture { child: Child, directory: PathBuf }
    impl Drop for Fixture { fn drop(&mut self) { let _=self.child.kill();let _=self.child.wait();let _=std::fs::remove_dir_all(&self.directory); } }
    #[tokio::test]
    async fn tls_pin_is_checked_before_request_and_signature_is_server_compatible() {
        let _default_client = reqwest::Client::builder().build().expect("reqwest explicitly selects AWS-LC with ring also enabled");
        let dir = std::env::temp_dir().join(format!("seqra-native-tls-{}",uuid::Uuid::new_v4()));
        std::fs::create_dir_all(&dir).unwrap();
        std::env::set_var("APPDATA", &dir);
        let script = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("server.cjs");
        let child = Command::new(std::env::var("NODE_TEST_BINARY").unwrap_or_else(|_|"node".into())).arg(script)
            .env("SEQRA_DATA_DIR", &dir).env("PATH", "").stdout(Stdio::null()).spawn().unwrap();
        let fixture = Fixture {child,directory:dir.clone()};
        let ready_path = dir.join("ready.json");
        for _ in 0..100 { if ready_path.exists(){break;}tokio::time::sleep(Duration::from_millis(50)).await; }
        let ready: serde_json::Value = serde_json::from_slice(&std::fs::read(ready_path).unwrap()).unwrap();
        let url = format!("https://127.0.0.1:{}/api/v1/probe?encoded=%E4%BB%BB%E5%8A%A1",ready["port"]);
        let identity = identity::get_or_create_identity().unwrap();
        std::fs::write(dir.join("public.json"),serde_json::to_vec(&identity).unwrap()).unwrap();
        let request = |pin: String| secure_network::SeqraHttpRequest {url:url.clone(),method:"POST".into(),body:"{\"note\":\"中文跨端\"}".into(),device_id:Some(identity.device_id.clone()),certificate_sha256:Some(pin)};
        let wrong = secure_network::seqra_http_request(request("AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=".into())).await;
        assert!(wrong.is_err(),"untrusted TLS must fail");
        assert!(!dir.join("requests").exists(),"no HTTP or signature sent before pin validates");
        let response = secure_network::seqra_http_request(request(ready["pin"].as_str().unwrap().into())).await.unwrap();
        assert_eq!(response.status,200);
        let body: serde_json::Value=serde_json::from_str(&response.body).unwrap();
        assert_eq!(body["validSignature"],true,"Rust signs exactly the canonical bytes expected by Node server");
        let redirect = secure_network::seqra_http_request(secure_network::SeqraHttpRequest {url:format!("https://127.0.0.1:{}/api/v1/redirect",ready["port"]),method:"GET".into(),body:String::new(),device_id:None,certificate_sha256:Some(ready["pin"].as_str().unwrap().into())}).await.unwrap();
        assert_eq!(redirect.status,302,"redirects must never forward device headers");
        assert!(secure_network::validate_endpoint(&reqwest::Url::parse("http://192.168.1.2:3100/api/v1/tasks").unwrap()).is_err());
        assert!(secure_network::validate_endpoint(&reqwest::Url::parse("http://0.0.0.0:3100/api/v1/tasks").unwrap()).is_err());
        assert!(secure_network::validate_endpoint(&reqwest::Url::parse("http://127.0.0.1:3101/api/v1/tasks").unwrap()).is_err());
        assert!(secure_network::validate_endpoint(&reqwest::Url::parse("https://user:pass@host/api/v1/tasks").unwrap()).is_err());
        assert_eq!(identity::get_or_create_identity().unwrap().device_id,identity.device_id);
        drop(fixture);
    }
}

#![allow(dead_code)]
#[path = "../../../src-tauri/src/summary.rs"]
mod summary;

#[test]
fn summary_endpoint_and_version_storage_contract() {
    use summary::*;
    for endpoint in ["http://example.test", "https://user:secret@example.test", "https://example.test/?key=secret", "https://example.test/#secret", "https://example.test/chat/completions/"] {
        assert!(normalize_configuration(Configuration { endpoint:endpoint.into(),model:"model".into() }).is_err(), "must reject {endpoint}");
    }
    assert!(normalize_configuration(Configuration {endpoint:"https://example.test".into(),model:" ".into()}).is_err());
    let config = normalize_configuration(Configuration {endpoint:"  https://example.test/v1/ ".into(),model:" model ".into()}).unwrap();
    assert_eq!(config.endpoint,"https://example.test/v1"); assert_eq!(config.model,"model");
    let root = std::env::temp_dir().join(format!("seqra-summary-test-{}", uuid::Uuid::new_v4()));
    std::fs::create_dir_all(&root).unwrap(); std::env::set_var("APPDATA",&root);
    let id = uuid::Uuid::new_v4().to_string();
    let raw = serde_json::json!({"id":id,"period":"本周工作总结","start":"2026-10-12","end":"2026-10-18","createdAt":"2026-10-12T00:00:00Z","updatedAt":"2026-10-12T00:00:00Z","source":"本地","concise":false,"saved":{"text":"原始总结","facts":[],"summary":null}});
    summary_history_add(serde_json::from_value(raw.clone()).unwrap()).unwrap();
    assert!(summary_history_add(serde_json::from_value(raw).unwrap()).is_err(),"duplicate generation must not silently replace version");
    summary_history_edit(id.clone(),"已编辑的总结".into()).unwrap();
    let history = serde_json::to_value(summary_history().unwrap()).unwrap();
    assert_eq!(history[0]["saved"]["text"],"已编辑的总结");
    assert_eq!(history[0]["createdAt"],"2026-10-12T00:00:00Z");
    assert!(summary_history_edit("absent".into(),"cannot insert".into()).is_err());
    summary_history_delete(id).unwrap(); assert!(summary_history().unwrap().is_empty());
    std::fs::remove_dir_all(root).unwrap();
}

#[test]
fn native_model_transport_enforces_tls_redirect_and_response_contract() {
    use std::{process::{Command,Stdio},time::Duration};
    struct Fixture { child:std::process::Child, root:std::path::PathBuf }
    impl Drop for Fixture { fn drop(&mut self) { let _=self.child.kill(); let _=self.child.wait(); let _=std::fs::remove_dir_all(&self.root); } }
    let root=std::env::temp_dir().join(format!("seqra-summary-tls-{}",uuid::Uuid::new_v4()));
    std::fs::create_dir_all(&root).unwrap();
    let config=root.join("openssl.cnf"); let cert=root.join("cert.pem"); let key=root.join("key.pem"); let port=root.join("port");
    std::fs::write(&config,"[req]\ndistinguished_name=dn\nx509_extensions=v3\nprompt=no\n[dn]\nCN=localhost\n[v3]\nsubjectAltName=IP:127.0.0.1\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature,keyEncipherment\nextendedKeyUsage=serverAuth\n").unwrap();
    assert!(Command::new("openssl").args(["req","-x509","-newkey","rsa:2048","-nodes","-days","1","-config"]).arg(config).arg("-keyout").arg(&key).arg("-out").arg(&cert).stdout(Stdio::null()).stderr(Stdio::null()).status().unwrap().success());
    let child=Command::new("node").arg(std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("tls-server.mjs")).args([&cert,&key,&port]).stdout(Stdio::null()).stderr(Stdio::null()).spawn().unwrap();
    let fixture=Fixture{child,root};
    for _ in 0..100 {if port.exists(){break;}std::thread::sleep(Duration::from_millis(20));}
    let port=std::fs::read_to_string(&port).unwrap();
    let runtime=tokio::runtime::Builder::new_current_thread().enable_all().build().unwrap();
    let trust=reqwest::Certificate::from_pem(&std::fs::read(cert).unwrap()).unwrap();
    let request=|name:&str,trusted:bool| {
        let client=if trusted { summary::summary_http_client().add_root_certificate(trust.clone()).build().unwrap() } else {summary::summary_http_client().build().unwrap()};
        runtime.block_on(summary::completion_with_client(summary::Configuration{endpoint:format!("https://127.0.0.1:{port}/{name}"),model:"mock-model".into()},"mock-private-key".into(),vec![serde_json::from_value(serde_json::json!({"role":"user","content":"仅回复 OK"})).unwrap()],client))
    };
    assert_eq!(request("ok",true).unwrap(),"安全模型响应");
    assert!(request("ok",false).unwrap_err().contains("HTTPS"),"untrusted certificates fail closed");
    assert!(request("redirect",true).unwrap_err().contains("重定向"));
    assert!(!fixture.root.join("port.leaked").exists(),"credentials must not follow redirects");
    assert!(request("unauthorized",true).unwrap_err().contains("密钥无效"));
    assert!(request("rate",true).unwrap_err().contains("额度受限"));
    assert!(request("truncated",true).unwrap_err().contains("截断"));
    assert!(request("empty",true).unwrap_err().contains("没有返回文字"));
    assert!(request("large",true).unwrap_err().contains("响应过长"));
}

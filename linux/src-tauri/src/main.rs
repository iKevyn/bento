// Casca leve do Bento no Ubuntu: janela WebKitGTK + o backend em Node (linux/host.js) como filho.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]
use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;
use std::process::{ChildStdin, Command, Stdio};
use std::sync::Mutex;
use tauri::{Emitter, Manager};

struct Host(Mutex<ChildStdin>);

#[tauri::command]
fn envia(linha: String, host: tauri::State<Host>) -> Result<(), String> {
    let mut s = host.0.lock().map_err(|e| e.to_string())?;
    writeln!(s, "{}", linha).map_err(|e| e.to_string())
}

/// pasta do app (com src/, ponte/, linux/): BENTO_APP, ou ~/.local/share/bento-app
fn pasta() -> PathBuf {
    std::env::var_os("BENTO_APP").map(PathBuf::from).unwrap_or_else(|| {
        PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".local/share/bento-app")
    })
}

fn main() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![envia])
        .setup(|app| {
            let raiz = pasta();
            let proprio = raiz.join("deps/node/bin/node");
            let node = if proprio.exists() { proprio } else { PathBuf::from("node") };
            let mut filho = Command::new(node)
                .arg(raiz.join("linux/host.js"))
                .stdin(Stdio::piped())
                .stdout(Stdio::piped())
                .spawn()?;
            app.manage(Host(Mutex::new(filho.stdin.take().ok_or("sem stdin")?)));
            let saida = filho.stdout.take().ok_or("sem stdout")?;
            let h = app.handle().clone();
            std::thread::spawn(move || {
                for linha in BufReader::new(saida).lines().map_while(Result::ok) {
                    let _ = h.emit("bento", linha);
                }
                let _ = filho.wait();
                h.exit(0);
            });
            if std::env::var_os("BENTO_ESCONDIDO").is_some() {
                #[cfg(target_os = "macos")]
                app.set_activation_policy(tauri::ActivationPolicy::Prohibited);
                if let Some(w) = app.get_webview_window("main") {
                    w.hide()?;
                }
            }
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("erro ao abrir o Bento");
}

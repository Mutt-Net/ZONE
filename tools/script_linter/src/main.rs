//! script_linter — mechanical enforcement of ZONE_architecture.md §5.
//!
//! Rules:
//!   R1 (§5.1) every `zone_*.script` declares its own namespace
//!             (`zone_x = zone_x or {}` matching the filename) and defines
//!             no bare global functions other than the whitelisted engine
//!             entry point `on_game_start`.
//!   R2 (§5.3) only `zone_events.script` calls `RegisterScriptCallback`.
//!             DXML exemption: `on_xml_read` registrations are allowed
//!             anywhere (dxml dispatch is separate). Adopted-legacy
//!             exemption: files in ADOPTED keep their engine callback
//!             registrations until normalised through zone_events
//!             (adopt-and-trim track, Phase 7 re-scope 2026-06-11).
//!   R3 (§5.2) every `zone_*` script (except `zone_manifest` itself) is
//!             registered as a module id in `zone_manifest.script`'s
//!             ZONE_MODULES table — unless it is a sub-file of a module
//!             (named `<module>_*` for a registered `<module>`), which the
//!             module loads itself and which stays out of the manifest.
//!
//! Usage: script_linter <path-to-gamedata/scripts>
//! Exit code 0 = clean, 1 = violations, 2 = usage/IO error.

use std::fs;
use std::path::{Path, PathBuf};
use std::process::ExitCode;

/// Adopted legacy files (each carries a provenance header). R2 does not
/// apply until their callbacks are normalised through zone_events.
const ADOPTED: &[&str] = &["ui_inventory", "ui_pda_taskboard_tab", "ui_workshop", "death_manager"];

struct Violation {
    file: String,
    line: usize,
    rule: &'static str,
    msg: String,
}

fn main() -> ExitCode {
    let arg = match std::env::args().nth(1) {
        Some(a) => a,
        None => {
            eprintln!("usage: script_linter <path-to-gamedata/scripts>");
            return ExitCode::from(2);
        }
    };
    let root = PathBuf::from(&arg);
    if !root.is_dir() {
        eprintln!("script_linter: not a directory: {}", root.display());
        return ExitCode::from(2);
    }

    let scripts = collect_scripts(&root);
    let manifest_ids = manifest_module_ids(&root);

    let mut violations: Vec<Violation> = Vec::new();
    for path in &scripts {
        check_file(path, &manifest_ids, &mut violations);
    }

    if violations.is_empty() {
        println!(
            "script_linter: {} script(s) checked, 0 violations",
            scripts.len()
        );
        ExitCode::SUCCESS
    } else {
        for v in &violations {
            println!("{}:{}: [{}] {}", v.file, v.line, v.rule, v.msg);
        }
        println!(
            "script_linter: {} script(s) checked, {} violation(s)",
            scripts.len(),
            violations.len()
        );
        ExitCode::from(1)
    }
}

fn collect_scripts(root: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    let mut stack = vec![root.to_path_buf()];
    while let Some(dir) = stack.pop() {
        let entries = match fs::read_dir(&dir) {
            Ok(e) => e,
            Err(_) => continue,
        };
        for entry in entries.flatten() {
            let p = entry.path();
            if p.is_dir() {
                stack.push(p);
            } else if p.extension().is_some_and(|e| e == "script") {
                out.push(p);
            }
        }
    }
    out.sort();
    out
}

/// Pull module ids out of the ZONE_MODULES table in zone_manifest.script.
fn manifest_module_ids(root: &Path) -> Vec<String> {
    let manifest = root.join("zone_manifest.script");
    let Ok(text) = fs::read_to_string(&manifest) else {
        return Vec::new();
    };
    let mut ids = Vec::new();
    for line in text.lines() {
        // matches: { id = "zone_x", ... }
        if let Some(pos) = line.find("id = \"") {
            let rest = &line[pos + 6..];
            if let Some(end) = rest.find('"') {
                ids.push(rest[..end].to_string());
            }
        }
    }
    ids
}

fn stem_of(path: &Path) -> String {
    path.file_stem()
        .and_then(|s| s.to_str())
        .unwrap_or_default()
        .to_string()
}

fn strip_comment(line: &str) -> &str {
    match line.find("--") {
        Some(pos) => &line[..pos],
        None => line,
    }
}

fn check_file(path: &Path, manifest_ids: &[String], violations: &mut Vec<Violation>) {
    let stem = stem_of(path);
    let display = path.display().to_string();
    let Ok(text) = fs::read_to_string(path) else {
        violations.push(Violation {
            file: display,
            line: 0,
            rule: "IO",
            msg: "unreadable file".into(),
        });
        return;
    };

    let is_zone_script = stem.starts_with("zone_");
    let is_events = stem == "zone_events";
    let is_manifest = stem == "zone_manifest";
    let is_adopted = ADOPTED.contains(&stem.as_str());

    let mut declares_namespace = false;
    let namespace_decl = format!("{stem} = {stem} or {{}}");

    for (i, raw) in text.lines().enumerate() {
        let line = strip_comment(raw);
        let lineno = i + 1;

        if line.contains(&namespace_decl) {
            declares_namespace = true;
        }

        // R2: engine callback registration only inside zone_events.script.
        if line.contains("RegisterScriptCallback") && !is_events && !is_adopted {
            let dxml_exempt = line.contains("on_xml_read");
            if !dxml_exempt {
                violations.push(Violation {
                    file: display.clone(),
                    line: lineno,
                    rule: "R2",
                    msg: "RegisterScriptCallback outside zone_events.script (subscribe via zone_events.subscribe)".into(),
                });
            }
        }

        // R1: bare global function definitions. `function foo.bar(...)` and
        // `local function ...` are fine; `function on_game_start()` is the
        // whitelisted engine entry point.
        let trimmed = line.trim_start();
        if let Some(rest) = trimmed.strip_prefix("function ") {
            let name: String = rest
                .chars()
                .take_while(|c| c.is_alphanumeric() || *c == '_' || *c == '.' || *c == ':')
                .collect();
            let is_method = name.contains('.') || name.contains(':');
            let whitelisted = name == "on_game_start";
            if is_zone_script && !is_method && !whitelisted {
                violations.push(Violation {
                    file: display.clone(),
                    line: lineno,
                    rule: "R1",
                    msg: format!("bare global function '{name}' (use {stem}.{name})"),
                });
            }
        }
    }

    if is_zone_script && !declares_namespace {
        violations.push(Violation {
            file: display.clone(),
            line: 1,
            rule: "R1",
            msg: format!("missing namespace declaration '{namespace_decl}'"),
        });
    }

    // R3: zone_* scripts must be manifest modules or sub-files of one.
    if is_zone_script && !is_manifest && !manifest_ids.is_empty() {
        let registered = manifest_ids.iter().any(|id| id == &stem);
        let is_subfile = manifest_ids
            .iter()
            .any(|id| stem.starts_with(&format!("{id}_")));
        if !registered && !is_subfile {
            violations.push(Violation {
                file: display,
                line: 1,
                rule: "R3",
                msg: format!("'{stem}' is neither a ZONE_MODULES id nor a sub-file of one"),
            });
        }
    }
}

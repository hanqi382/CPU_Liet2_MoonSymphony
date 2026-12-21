use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

const BUILTIN_HEADERS: &[(&str, &str)] = &[(
    "stdio.h",
    "// builtin stdio: printf/puts/putchar are compiler intrinsics\n\
     int printf(char *fmt);\n\
     int puts(char *s);\n\
     int putchar(int c);\n",
)];

fn builtin_header(name: &str) -> Option<&'static str> {
    BUILTIN_HEADERS
        .iter()
        .find(|(n, _)| *n == name)
        .map(|(_, c)| *c)
}

#[derive(Debug, Clone)]
enum Macro {
    Simple(String),
    FunctionLike { args: Vec<String>, body: String },
}

pub fn preprocess(src: &str, src_path: &Path, include_dirs: &[PathBuf]) -> Result<String, String> {
    let mut out = String::new();
    let mut stack: Vec<PathBuf> = Vec::new();
    let mut macros: HashMap<String, Macro> = HashMap::new();
    // Builtin macro: identifies the ccliet compiler. Headers use #ifndef __CCLIET__ to
    // detect the IDE (standard compiler) environment and declare intrinsic prototypes.
    macros.insert("__CCLIET__".to_string(), Macro::Simple("1".to_string()));
    let base_dir = src_path
        .parent()
        .map(|p| p.to_path_buf())
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| PathBuf::from("."));
    expand(src, &base_dir, include_dirs, &mut out, &mut stack, &mut macros)?;
    Ok(out)
}

fn expand(
    src: &str,
    dir: &Path,
    include_dirs: &[PathBuf],
    out: &mut String,
    stack: &mut Vec<PathBuf>,
    macros: &mut HashMap<String, Macro>,
) -> Result<(), String> {
    let cond_stack: Vec<ConditionalState> = Vec::new();
    expand_inner(src, dir, include_dirs, out, stack, macros, &cond_stack)
}

#[derive(Debug, Clone)]
struct ConditionalState {
    active: bool,
    parent_active: bool,
    has_else: bool,
}

fn expand_inner(
    src: &str,
    dir: &Path,
    include_dirs: &[PathBuf],
    out: &mut String,
    stack: &mut Vec<PathBuf>,
    macros: &mut HashMap<String, Macro>,
    conditionals: &[ConditionalState],
) -> Result<(), String> {
    let parent_depth = conditionals.len();
    let mut cond_stack: Vec<ConditionalState> = conditionals.to_vec();
    let mut lines = src.lines().peekable();

    while let Some(line) = lines.next() {
        let trimmed = line.trim_start();
        let in_active_block = cond_stack.iter().all(|c| c.active);


        if let Some(rest) = try_strip_directive(trimmed, "include") {
            if !in_active_block { continue; }
            let (name, angled) = parse_include_rest(rest)
                .ok_or_else(|| format!("invalid #include: {}", trimmed))?;
            let path = match resolve_include(&name, angled, dir, include_dirs) {
                Ok(p) => p,
                Err(e) => match builtin_header(&name) {
                    Some(content) => { out.push_str(content); continue; }
                    None => return Err(e),
                },
            };
            let canon = fs::canonicalize(&path).unwrap_or_else(|_| path.clone());
            if stack.contains(&canon) {
                return Err(format!("circular #include: {}", path.display()));
            }
            let content = fs::read_to_string(&path)
                .map_err(|e| format!("read #include file {} failed: {}", path.display(), e))?;
            let sub_dir = path.parent()
                .map(|p| p.to_path_buf())
                .filter(|p| !p.as_os_str().is_empty())
                .unwrap_or_else(|| dir.to_path_buf());
            stack.push(canon);
            expand_inner(&content, &sub_dir, include_dirs, out, stack, macros, &cond_stack)?;
            stack.pop();
            continue;
        }

        if let Some(rest) = try_strip_directive(trimmed, "define") {
            let should_process = in_active_block;
            let next_line = consume_logical_line(rest, &mut lines);
            if should_process { process_define(&next_line, macros)?; }
            continue;
        }

        if let Some(rest) = try_strip_directive(trimmed, "undef") {
            if in_active_block { macros.remove(rest.trim()); }
            continue;
        }

        if let Some(rest) = try_strip_directive(trimmed, "ifdef") {
            let name = rest.trim();
            let parent_active = in_active_block;
            let is_defined = macros.contains_key(name);
            cond_stack.push(ConditionalState {
                active: parent_active && is_defined,
                parent_active,
                has_else: false,
            });
            continue;
        }

        if let Some(rest) = try_strip_directive(trimmed, "ifndef") {
            let name = rest.trim();
            let parent_active = in_active_block;
            let is_defined = macros.contains_key(name);
            cond_stack.push(ConditionalState {
                active: parent_active && !is_defined,
                parent_active,
                has_else: false,
            });
            continue;
        }

        if try_strip_directive(trimmed, "else").is_some() {
            if let Some(c) = cond_stack.last_mut() {
                if !c.parent_active {
                    c.active = false;
                } else if c.has_else {
                    return Err("duplicate #else".into());
                } else {
                    c.active = !c.active;
                    c.has_else = true;
                }
            } else {
                return Err("#else without #if/#ifdef/#ifndef".into());
            }
            continue;
        }

        if try_strip_directive(trimmed, "endif").is_some() {
            if cond_stack.is_empty() {
                return Err("#endif without #if/#ifdef/#ifndef".into());
            }
            cond_stack.pop();
            continue;
        }

        if try_strip_directive(trimmed, "pragma").is_some() { continue; }
        if try_strip_directive(trimmed, "error").is_some() && in_active_block {
            return Err(format!("#error: {}", line));
        }

        if trimmed.starts_with('#') {
            return Err(format!("unknown preprocessor directive: {}", trimmed));
        }

        if in_active_block {
            let expanded = expand_line(line, macros);
            out.push_str(&expanded);
            out.push('\n');
        }
    }

    if cond_stack.len() != parent_depth {
        return Err(format!("missing #endif, stack depth={} but started at={}", cond_stack.len(), parent_depth));
    }
    Ok(())
}

fn try_strip_directive<'a>(line: &'a str, name: &str) -> Option<&'a str> {
    let rest = line.strip_prefix('#')?.trim_start();
    let directive_end = rest.find(|c: char| c.is_whitespace()).unwrap_or(rest.len());
    let directive = &rest[..directive_end];
    if directive == name { Some(rest[directive_end..].trim_start()) } else { None }
}

fn consume_logical_line<'a>(first: &'a str, lines: &mut std::iter::Peekable<std::str::Lines<'a>>) -> String {
    let mut result = first.to_string();
    while result.ends_with('\\') {
        result.pop();
        result.push(' ');
        if let Some(next) = lines.next() { result.push_str(next.trim_start()); } else { break; }
    }
    result
}

fn process_define(line: &str, macros: &mut HashMap<String, Macro>) -> Result<(), String> {
    let line = line.trim();
    if line.is_empty() { return Err("#define missing name".into()); }
    let bytes = line.as_bytes();
    let mut ne = 0;
    while ne < bytes.len() {
        let c = bytes[ne];
        if c.is_ascii_alphanumeric() || c == b'_' { ne += 1; } else { break; }
    }
    if ne == 0 { return Err("#define invalid name".into()); }
    let name = line[..ne].to_string();
    let rest = line[ne..].trim_start();

    if rest.starts_with('(') {
        let pe = rest.find(')').ok_or("#define params missing ')'")?;
        let args_str = &rest[1..pe];
        let args: Vec<String> = if args_str.trim().is_empty() {
            Vec::new()
        } else {
            args_str.split(',').map(|a| a.trim().to_string())
                .filter(|a| !a.is_empty()).collect()
        };
        let body = rest[pe + 1..].trim().to_string();
        macros.insert(name, Macro::FunctionLike { args, body });
    } else {
        macros.insert(name, Macro::Simple(rest.to_string()));
    }
    Ok(())
}

fn parse_include_rest(rest: &str) -> Option<(String, bool)> {
    let rest = rest.trim();
    if let Some(r) = rest.strip_prefix('"') {
        let end = r.find('"')?;
        return Some((r[..end].to_string(), false));
    }
    if let Some(r) = rest.strip_prefix('<') {
        let end = r.find('>')?;
        return Some((r[..end].to_string(), true));
    }
    None
}

fn expand_line(line: &str, macros: &HashMap<String, Macro>) -> String {
    let mut result = String::new();
    let chars: Vec<char> = line.chars().collect();
    let mut i = 0;
    let mut in_s = false;
    let mut in_c = false;

    while i < chars.len() {
        if in_s {
            result.push(chars[i]);
            if chars[i] == '"' { in_s = false; }
            i += 1; continue;
        }
        if in_c {
            result.push(chars[i]);
            if chars[i] == '\'' { in_c = false; }
            i += 1; continue;
        }
        if chars[i] == '"' { in_s = true; result.push('"'); i += 1; continue; }
        if chars[i] == '\'' { in_c = true; result.push('\''); i += 1; continue; }

        if chars[i].is_ascii_alphabetic() || chars[i] == '_' {
            let start = i;
            while i < chars.len() && (chars[i].is_ascii_alphanumeric() || chars[i] == '_') { i += 1; }
            let ident: String = chars[start..i].iter().collect();
            if let Some(mac) = macros.get(&ident) {
                match mac {
                    Macro::Simple(value) => { result.push_str(value); }
                    Macro::FunctionLike { args: ma, body } => {
                        let rest: String = chars[i..].iter().collect();
                        let trimmed = rest.trim_start();
                        if trimmed.starts_with('(') {
                            let (ca, consumed) = parse_call_args(&rest);
                            if ca.len() == ma.len() {
                                let expanded = substitute_params(body, ma, &ca);
                                result.push_str(&expanded);
                                let lws = rest.len() - trimmed.len();
                                i += consumed + lws;
                            } else { result.push_str(&ident); }
                        } else { result.push_str(&ident); }
                    }
                }
            } else { result.push_str(&ident); }
        } else { result.push(chars[i]); i += 1; }
    }
    result
}

fn parse_call_args(rest: &str) -> (Vec<String>, usize) {
    let bytes = rest.as_bytes();
    let mut i = 0;
    while i < bytes.len() && bytes[i] != b'(' { i += 1; }
    if i >= bytes.len() || bytes[i] != b'(' { return (Vec::new(), 0); }
    i += 1;
    let mut args: Vec<String> = Vec::new();
    let mut current = String::new();
    let mut depth = 1;
    let mut in_str = false;
    let mut in_ch = false;
    while i < bytes.len() && depth > 0 {
        let c = bytes[i];
        if in_str {
            current.push(c as char);
            if c == b'"' { in_str = false; }
            i += 1; continue;
        }
        if in_ch {
            current.push(c as char);
            if c == b'\'' { in_ch = false; }
            i += 1; continue;
        }
        match c {
            b'"' => { in_str = true; current.push('"'); }
            b'\'' => { in_ch = true; current.push('\''); }
            b'(' | b'[' => { depth += 1; current.push(c as char); }
            b')' => { depth -= 1; if depth == 0 { break; } current.push(')'); }
            b']' => { depth -= 1; current.push(c as char); }
            b',' => { if depth == 1 { args.push(current.trim().to_string()); current.clear(); } else { current.push(','); } }
            _ => current.push(c as char),
        }
        i += 1;
    }
    if !current.trim().is_empty() { args.push(current.trim().to_string()); }
    if args.len() == 1 && args[0].is_empty() { args.clear(); }
    (args, i + 1)
}

fn substitute_params(body: &str, params: &[String], args: &[String]) -> String {
    let mut result = String::new();
    let chars: Vec<char> = body.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        if chars[i].is_ascii_alphabetic() || chars[i] == '_' {
            let start = i;
            while i < chars.len() && (chars[i].is_ascii_alphanumeric() || chars[i] == '_') { i += 1; }
            let ident: String = chars[start..i].iter().collect();
            let mut found = None;
            for (idx, p) in params.iter().enumerate() {
                if p == &ident { found = Some(idx); break; }
            }
            if let Some(idx) = found { result.push_str(&args[idx]); }
            else { result.push_str(&ident); }
        } else { result.push(chars[i]); i += 1; }
    }
    result
}

fn resolve_include(name: &str, angled: bool, dir: &Path, include_dirs: &[PathBuf]) -> Result<PathBuf, String> {
    let rel = Path::new(name);
    let mut candidates: Vec<PathBuf> = Vec::new();
    if angled {
        for d in include_dirs { candidates.push(d.join(rel)); }
        candidates.push(dir.join(rel));
    } else {
        candidates.push(dir.join(rel));
        for d in include_dirs { candidates.push(d.join(rel)); }
    }
    for c in &candidates { if c.is_file() { return Ok(c.clone()); } }
    Err(format!("cannot find #include file \"{}\" (searched: {})", name,
        candidates.iter().map(|p| p.display().to_string())
        .collect::<Vec<_>>().join(", ")))
}

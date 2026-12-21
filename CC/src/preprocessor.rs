// 预处理：#include 展开。
// 兼容 C/CMake 风格：
//   #include "xxx.h"   优先在当前文件所在目录查找（相对路径包含）
//   #include <xxx.h>   优先在 -I 指定的搜索目录查找
// 相对路径包含会递归展开，并检测循环包含。

use std::fs;
use std::path::{Path, PathBuf};

// 内置标准库头文件：外部文件找不到时回退到此处，用户无需 -I 即可 #include。
// 内容仅含函数原型声明（parser 会忽略），printf/puts/putchar 实为编译器内建。
const BUILTIN_HEADERS: &[(&str, &str)] = &[(
    "stdio.h",
    "// 内置标准输入输出：输出映射到 HDMI 屏幕。\n\
     // printf/puts/putchar 为编译器内建函数（编译期展开），原型仅供文档参考。\n\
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

pub fn preprocess(src: &str, src_path: &Path, include_dirs: &[PathBuf]) -> Result<String, String> {
    let mut out = String::new();
    let mut stack: Vec<PathBuf> = Vec::new();
    let base_dir = src_path
        .parent()
        .map(|p| p.to_path_buf())
        .filter(|p| !p.as_os_str().is_empty())
        .unwrap_or_else(|| PathBuf::from("."));
    expand(src, &base_dir, include_dirs, &mut out, &mut stack)?;
    Ok(out)
}

fn expand(
    src: &str,
    dir: &Path,
    include_dirs: &[PathBuf],
    out: &mut String,
    stack: &mut Vec<PathBuf>,
) -> Result<(), String> {
    for line in src.lines() {
        let t = line.trim_start();
        if let Some((name, angled)) = parse_include(t) {
            let path = match resolve_include(&name, angled, dir, include_dirs) {
                Ok(p) => p,
                Err(e) => match builtin_header(&name) {
                    Some(content) => {
                        out.push_str(content);
                        continue;
                    }
                    None => return Err(e),
                },
            };
            let canon = fs::canonicalize(&path).unwrap_or_else(|_| path.clone());
            if stack.contains(&canon) {
                return Err(format!("循环 #include: {}", path.display()));
            }
            let content = fs::read_to_string(&path)
                .map_err(|e| format!("读取 #include 文件 {} 失败: {}", path.display(), e))?;
            let sub_dir = path
                .parent()
                .map(|p| p.to_path_buf())
                .filter(|p| !p.as_os_str().is_empty())
                .unwrap_or_else(|| dir.to_path_buf());
            stack.push(canon);
            expand(&content, &sub_dir, include_dirs, out, stack)?;
            stack.pop();
        } else {
            out.push_str(line);
            out.push('\n');
        }
    }
    Ok(())
}

// 解析 #include "..." 或 #include <...>，返回 (文件名, 是否尖括号形式)
fn parse_include(t: &str) -> Option<(String, bool)> {
    let rest = t.strip_prefix("#include")?.trim_start();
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

fn resolve_include(
    name: &str,
    angled: bool,
    dir: &Path,
    include_dirs: &[PathBuf],
) -> Result<PathBuf, String> {
    let rel = Path::new(name);
    // "..." 优先当前目录；<...> 优先 -I 搜索目录
    let mut candidates: Vec<PathBuf> = Vec::new();
    if angled {
        for d in include_dirs {
            candidates.push(d.join(rel));
        }
        candidates.push(dir.join(rel));
    } else {
        candidates.push(dir.join(rel));
        for d in include_dirs {
            candidates.push(d.join(rel));
        }
    }
    for c in &candidates {
        if c.is_file() {
            return Ok(c.clone());
        }
    }
    Err(format!(
        "找不到 #include 文件 \"{}\"（已搜索: {}）",
        name,
        candidates
            .iter()
            .map(|p| p.display().to_string())
            .collect::<Vec<_>>()
            .join(", ")
    ))
}